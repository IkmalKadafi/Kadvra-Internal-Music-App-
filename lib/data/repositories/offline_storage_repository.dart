import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:kadvra/data/repositories/settings_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/audio_metadata_embedder.dart';
import 'package:kadvra/data/services/public_music_storage_service.dart';
import 'package:kadvra/data/services/stream_resolver_service.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

abstract class AutoCacheHook {
  Future<bool> checkAndAutoCache(String trackId);
  Future<String> downloadPermanently(Track track);
}

class OfflineStorageRepository implements AutoCacheHook {
  OfflineStorageRepository({
    required TrackRepository trackRepository,
    required SettingsRepository settingsRepository,
    required StreamResolver streamResolver,
    required AudioMetadataEmbedder metadataEmbedder,
    required PublicMusicStorageService publicStorageService,
    http.Client? httpClient,
    Future<Directory> Function()? cacheDirectoryProvider,
  }) : _trackRepository = trackRepository,
       _settingsRepository = settingsRepository,
       _streamResolver = streamResolver,
       _metadataEmbedder = metadataEmbedder,
       _publicStorageService = publicStorageService,
       _httpClient = httpClient ?? http.Client(),
       _cacheDirectoryProvider =
           cacheDirectoryProvider ??
           (() async {
             final support = await getApplicationSupportDirectory();
             final dir = Directory(p.join(support.path, 'smart_cache'));
             if (!dir.existsSync()) {
               await dir.create(recursive: true);
             }
             return dir;
           });

  static const int autoCachePlayThreshold = 2;

  final TrackRepository _trackRepository;
  final SettingsRepository _settingsRepository;
  final StreamResolver _streamResolver;
  final AudioMetadataEmbedder _metadataEmbedder;
  final PublicMusicStorageService _publicStorageService;
  final http.Client _httpClient;
  final Future<Directory> Function() _cacheDirectoryProvider;
  final Set<String> _inFlightAutoCaches = <String>{};

  String _sanitizeFilename(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^a-zA-Z0-9._\- ]'), '_').trim();
    return cleaned.isEmpty ? 'kadvra_track' : cleaned;
  }

  Future<Uint8List> _downloadBytes(String url, String userAgent) async {
    final res = await _httpClient
        .get(Uri.parse(url), headers: {'User-Agent': userAgent})
        .timeout(const Duration(seconds: 30));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('Download failed with HTTP ${res.statusCode}');
    }
    return res.bodyBytes;
  }

  Future<(Uint8List?, String)> _fetchArtwork(
    String? artworkUrl,
    String userAgent,
  ) async {
    if (artworkUrl == null || artworkUrl.isEmpty) {
      return (null, 'image/jpeg');
    }
    try {
      final res = await _httpClient.get(
        Uri.parse(artworkUrl),
        headers: {'User-Agent': userAgent},
      );
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        final ct = res.headers['content-type'] ?? 'image/jpeg';
        return (res.bodyBytes, ct.contains('png') ? 'image/png' : 'image/jpeg');
      }
    } catch (_) {
      // Embedding proceeds cleanly without cover art if image download fails.
    }
    return (null, 'image/jpeg');
  }

  @override
  Future<String> downloadPermanently(Track track) async {
    await _trackRepository.upsertTrack(track);
    final resolved = track.resolvedSourceId != null
        ? await _streamResolver.resolveBySourceId(track.resolvedSourceId!)
        : await _streamResolver.resolveForTrack(track);

    final userAgent = await _settingsRepository.getUserAgent();
    final rawAudio = await _downloadBytes(resolved.url, userAgent);
    final (coverBytes, coverMime) = await _fetchArtwork(
      track.artworkUrl,
      userAgent,
    );

    final ext = resolved.container == 'opus' ? 'opus' : 'm4a';
    final mime = ext == 'opus' ? 'audio/opus' : 'audio/mp4';

    final tagged = _metadataEmbedder.embedMetadata(
      audioBytes: rawAudio,
      container: ext,
      title: track.title,
      artist: track.artist,
      album: track.album,
      coverArtBytes: coverBytes,
      coverArtMime: coverMime,
    );

    final fileName =
        '${_sanitizeFilename(track.artist)} - ${_sanitizeFilename(track.title)}.$ext';
    final savedLocation = await _publicStorageService.saveToPublicMusic(
      fileName: fileName,
      mimeType: mime,
      bytes: tagged,
    );

    await _trackRepository.updateLocalStorage(
      track.id,
      localFilePath: savedLocation,
      isPermanentDownload: true,
      cacheSizeBytes: tagged.length,
    );
    return savedLocation;
  }

  @override
  Future<bool> checkAndAutoCache(String trackId) async {
    if (_inFlightAutoCaches.contains(trackId)) return false;
    final track = await _trackRepository.getTrackById(trackId);
    if (track == null) return false;
    if (track.playCount <= autoCachePlayThreshold) return false;

    if (track.isPermanentDownload) return false;
    final existingPath = track.localFilePath;
    if (existingPath != null &&
        existingPath.isNotEmpty &&
        (existingPath.startsWith('content://') ||
            File(existingPath).existsSync())) {
      return false;
    }

    _inFlightAutoCaches.add(trackId);
    try {
      final resolved = track.resolvedSourceId != null
          ? await _streamResolver.resolveBySourceId(track.resolvedSourceId!)
          : await _streamResolver.resolveForTrack(track);

      final userAgent = await _settingsRepository.getUserAgent();
      final rawAudio = await _downloadBytes(resolved.url, userAgent);
      final ext = resolved.container == 'opus' ? 'opus' : 'm4a';
      final cacheDir = await _cacheDirectoryProvider();
      final filePath = p.join(
        cacheDir.path,
        '${_sanitizeFilename(track.id)}.$ext',
      );
      final tmpFile = File('$filePath.tmp');
      await tmpFile.writeAsBytes(rawAudio, flush: true);
      await tmpFile.rename(filePath);

      await _trackRepository.updateLocalStorage(
        track.id,
        localFilePath: filePath,
        isPermanentDownload: false,
        cacheSizeBytes: rawAudio.length,
      );

      await enforceCacheQuota();
      return true;
    } finally {
      _inFlightAutoCaches.remove(trackId);
    }
  }

  Future<int> enforceCacheQuota() async {
    final quota = await _settingsRepository.getCacheQuotaBytes();
    var totalBytes = await _trackRepository.getTotalCacheBytes();
    if (totalBytes <= quota) return 0;

    final candidates = await _trackRepository.getEvictableCachedTracksLru();
    var evictedCount = 0;

    for (final track in candidates) {
      if (totalBytes <= quota) break;
      if (track.isPermanentDownload) continue;

      final path = track.localFilePath;
      if (path != null) {
        final file = File(path);
        if (file.existsSync()) {
          await file.delete();
        }
      }

      await _trackRepository.clearCachedFile(track.id);
      totalBytes -= track.cacheSizeBytes;
      evictedCount++;
    }
    return evictedCount;
  }
}
