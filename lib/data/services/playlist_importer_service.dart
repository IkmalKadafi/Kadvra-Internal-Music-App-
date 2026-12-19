import 'package:kadvra/data/repositories/playlist_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/itunes_catalog_service.dart';
import 'package:kadvra/domain/models/import_progress.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class YoutubePlaylistItem {
  const YoutubePlaylistItem({required this.title, required this.author});

  final String title;
  final String author;
}

class YoutubePlaylistPayload {
  const YoutubePlaylistPayload({required this.title, required this.items});

  final String title;
  final List<YoutubePlaylistItem> items;
}

abstract class YoutubePlaylistSource {
  Future<YoutubePlaylistPayload> fetchPlaylist(String url);
}

class YoutubeExplodePlaylistSource implements YoutubePlaylistSource {
  YoutubeExplodePlaylistSource({YoutubeExplode? yt})
    : _yt = yt ?? YoutubeExplode();

  final YoutubeExplode _yt;

  @override
  Future<YoutubePlaylistPayload> fetchPlaylist(String url) async {
    final playlist = await _yt.playlists.get(url);
    final videos = <YoutubePlaylistItem>[];
    await for (final video in _yt.playlists.getVideos(playlist.id)) {
      videos.add(YoutubePlaylistItem(title: video.title, author: video.author));
    }
    return YoutubePlaylistPayload(title: playlist.title, items: videos);
  }

  void dispose() => _yt.close();
}

abstract class PlaylistImporter {
  Future<ImportResultSummary> importFromText({
    required String playlistName,
    required String rawText,
    void Function(PlaylistImportProgress progress)? onProgress,
  });

  Future<ImportResultSummary> importFromYouTubeUrl({
    required String playlistUrl,
    String? customName,
    void Function(PlaylistImportProgress progress)? onProgress,
  });
}

class PlaylistImporterService implements PlaylistImporter {
  PlaylistImporterService({
    required ItunesCatalog itunesCatalog,
    required YoutubePlaylistSource playlistSource,
    required TrackRepository trackRepository,
    required PlaylistRepository playlistRepository,
    Future<void> Function(Duration delay)? delayFn,
    Duration rateLimitDelay = const Duration(milliseconds: 400),
  }) : _itunesCatalog = itunesCatalog,
       _playlistSource = playlistSource,
       _trackRepository = trackRepository,
       _playlistRepository = playlistRepository,
       _delayFn = delayFn ?? Future<void>.delayed,
       _rateLimitDelay = rateLimitDelay;

  final ItunesCatalog _itunesCatalog;
  final YoutubePlaylistSource _playlistSource;
  final TrackRepository _trackRepository;
  final PlaylistRepository _playlistRepository;
  final Future<void> Function(Duration delay) _delayFn;
  final Duration _rateLimitDelay;

  static final RegExp _leadingIndexPattern = RegExp(r'^\s*\d+[\.\)]\s*');
  static final RegExp _dashSeparatorPattern = RegExp(r'\s+[-–—]\s+');
  static final RegExp _videoNoisePattern = RegExp(
    r'\s*[\(\[](?:official\s*(?:music\s*)?(?:video|audio|lyric(?:s)?|visualizer|mv)|hd|4k|lyrics?|audio|topic)[\)\]]\s*',
    caseSensitive: false,
  );

  String _cleanTitle(String raw) {
    return raw
        .replaceAll(_videoNoisePattern, ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  (String, String)? _parseTitleArtistLine(String rawLine) {
    final withoutIndex = rawLine.replaceFirst(_leadingIndexPattern, '').trim();
    if (withoutIndex.isEmpty) return null;
    final parts = withoutIndex.split(_dashSeparatorPattern);
    if (parts.length < 2) return null;
    final left = _cleanTitle(parts.first);
    final right = _cleanTitle(parts.sublist(1).join(' - '));
    if (left.isEmpty || right.isEmpty) return null;
    return (left, right);
  }

  Future<ImportResultSummary> _runBatchImport({
    required String playlistName,
    required List<({String label, String? query})> entries,
    void Function(PlaylistImportProgress progress)? onProgress,
  }) async {
    final playlist = await _playlistRepository.createPlaylist(
      playlistName.trim().isEmpty ? 'Imported Playlist' : playlistName.trim(),
    );

    var matched = 0;
    final failed = <String>[];
    final total = entries.length;

    for (var i = 0; i < total; i++) {
      final entry = entries[i];
      if (i > 0) {
        await _delayFn(_rateLimitDelay);
      }

      if (entry.query == null || entry.query!.trim().isEmpty) {
        failed.add(entry.label);
      } else {
        try {
          final results = await _itunesCatalog.searchTracks(
            entry.query!,
            limit: 5,
          );
          if (results.isEmpty) {
            failed.add(entry.label);
          } else {
            final best = results.first;
            await _trackRepository.upsertTrack(best);
            await _playlistRepository.addTrackToPlaylist(playlist.id, best.id);
            matched++;
          }
        } catch (_) {
          failed.add(entry.label);
        }
      }

      onProgress?.call(
        PlaylistImportProgress(
          completed: i + 1,
          total: total,
          currentItemLabel: entry.label,
          matchedCount: matched,
          failedCount: failed.length,
          isFinished: i + 1 == total,
        ),
      );
    }

    if (total == 0) {
      onProgress?.call(
        const PlaylistImportProgress(
          completed: 0,
          total: 0,
          currentItemLabel: '',
          matchedCount: 0,
          failedCount: 0,
          isFinished: true,
        ),
      );
    }

    return ImportResultSummary(
      playlistId: playlist.id,
      playlistName: playlist.name,
      matchedCount: matched,
      failedQueries: failed,
    );
  }

  @override
  Future<ImportResultSummary> importFromText({
    required String playlistName,
    required String rawText,
    void Function(PlaylistImportProgress progress)? onProgress,
  }) async {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final entries = <({String label, String? query})>[];
    for (final line in lines) {
      final parsed = _parseTitleArtistLine(line);
      if (parsed == null) {
        entries.add((label: line, query: null));
      } else {
        entries.add((label: line, query: '${parsed.$1} ${parsed.$2}'));
      }
    }

    return _runBatchImport(
      playlistName: playlistName,
      entries: entries,
      onProgress: onProgress,
    );
  }

  @override
  Future<ImportResultSummary> importFromYouTubeUrl({
    required String playlistUrl,
    String? customName,
    void Function(PlaylistImportProgress progress)? onProgress,
  }) async {
    final payload = await _playlistSource.fetchPlaylist(playlistUrl.trim());
    final entries = payload.items.map((item) {
      final cleanedTitle = _cleanTitle(item.title);
      final cleanedAuthor = item.author
          .replaceAll(RegExp(r'\s*-\s*Topic$', caseSensitive: false), '')
          .trim();
      final query = cleanedTitle.contains(' - ')
          ? cleanedTitle
          : '$cleanedTitle $cleanedAuthor'.trim();
      return (label: item.title, query: query.isEmpty ? null : query);
    }).toList();

    final name = (customName != null && customName.trim().isNotEmpty)
        ? customName.trim()
        : payload.title;

    return _runBatchImport(
      playlistName: name,
      entries: entries,
      onProgress: onProgress,
    );
  }
}
