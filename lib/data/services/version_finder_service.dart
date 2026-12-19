import 'package:kadvra/data/services/youtube_stream_source.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:kadvra/domain/models/track.dart';

abstract class VersionLookup {
  Future<List<AudioVersionCandidate>> findVersions(Track track);
}

class VersionFinderService implements VersionLookup {
  VersionFinderService({required YoutubeStreamSource youtubeSource})
      : _youtubeSource = youtubeSource;

  final YoutubeStreamSource _youtubeSource;

  VersionType _classify(String title, VersionType fallback) {
    final lower = title.toLowerCase();
    if (lower.contains('acoustic') || lower.contains('unplugged')) {
      return VersionType.acoustic;
    }
    if (lower.contains('live') ||
        lower.contains('concert') ||
        lower.contains('session')) {
      return VersionType.live;
    }
    if (lower.contains('remix') ||
        lower.contains('cover') ||
        lower.contains('lofi') ||
        lower.contains('slowed')) {
      return VersionType.remixCover;
    }
    return fallback;
  }

  @override
  Future<List<AudioVersionCandidate>> findVersions(Track track) async {
    final baseQuery = '${track.artist} ${track.title}'.trim();
    final queries = <(String, VersionType)>[
      ('$baseQuery Official Audio', VersionType.studio),
      ('$baseQuery Live', VersionType.live),
      ('$baseQuery Acoustic', VersionType.acoustic),
      ('$baseQuery Cover Remix', VersionType.remixCover),
    ];

    final seenIds = <String>{};
    final results = <AudioVersionCandidate>[];

    for (final (query, expectedType) in queries) {
      try {
        final candidates = await _youtubeSource.search(query);
        for (final c in candidates.take(3)) {
          if (!seenIds.add(c.videoId)) continue;
          final versionType = _classify(c.title, expectedType);
          results.add(
            AudioVersionCandidate(
              sourceId: 'yt:${c.videoId}',
              title: c.title,
              author: c.author,
              durationMs: c.durationMs,
              versionType: versionType,
              isOfficialOrTopic: c.isOfficialOrTopic,
            ),
          );
        }
      } catch (_) {
        continue;
      }
    }

    results.sort((a, b) {
      final typeCmp = a.versionType.index.compareTo(b.versionType.index);
      if (typeCmp != 0) return typeCmp;
      if (a.isOfficialOrTopic != b.isOfficialOrTopic) {
        return a.isOfficialOrTopic ? -1 : 1;
      }
      final diffA = (a.durationMs - track.durationMs).abs();
      final diffB = (b.durationMs - track.durationMs).abs();
      return diffA.compareTo(diffB);
    });

    return results;
  }
}
