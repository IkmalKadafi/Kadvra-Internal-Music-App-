import 'package:kadvra/data/repositories/settings_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/piped_api_service.dart';
import 'package:kadvra/data/services/youtube_stream_source.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:kadvra/domain/models/track.dart';

class StreamResolutionException implements Exception {
  const StreamResolutionException(this.message);
  final String message;

  @override
  String toString() => 'StreamResolutionException: $message';
}

abstract class StreamResolver {
  Future<ResolvedAudioStream> resolveForTrack(Track track);
  Future<ResolvedAudioStream> resolveBySourceId(String sourceId);
}

class StreamResolverService implements StreamResolver {
  StreamResolverService({
    required YoutubeStreamSource youtubeSource,
    required PipedApiService pipedService,
    required SettingsRepository settingsRepository,
    required TrackRepository trackRepository,
  }) : _youtubeSource = youtubeSource,
       _pipedService = pipedService,
       _settingsRepository = settingsRepository,
       _trackRepository = trackRepository;

  static const int maxDurationDeltaMs = 7000;

  final YoutubeStreamSource _youtubeSource;
  final PipedApiService _pipedService;
  final SettingsRepository _settingsRepository;
  final TrackRepository _trackRepository;

  String _extractRawVideoId(String sourceId) {
    final trimmed = sourceId.trim();
    if (trimmed.startsWith('yt:')) return trimmed.substring(3);
    if (trimmed.startsWith('piped:')) return trimmed.substring(6);
    return trimmed;
  }

  StreamSearchCandidate? _pickBestCandidate(
    List<StreamSearchCandidate> candidates,
    int targetDurationMs,
  ) {
    final matching = candidates.where((c) {
      if (targetDurationMs <= 0) return c.durationMs > 0;
      return (c.durationMs - targetDurationMs).abs() < maxDurationDeltaMs;
    }).toList();

    if (matching.isEmpty) return null;

    matching.sort((a, b) {
      // Official Audio / - Topic candidates win priority within the <7s window.
      if (a.isOfficialOrTopic != b.isOfficialOrTopic) {
        return a.isOfficialOrTopic ? -1 : 1;
      }
      final diffA = (a.durationMs - targetDurationMs).abs();
      final diffB = (b.durationMs - targetDurationMs).abs();
      return diffA.compareTo(diffB);
    });

    return matching.first;
  }

  @override
  Future<ResolvedAudioStream> resolveForTrack(Track track) async {
    final query = '${track.artist} ${track.title} Official Audio'.trim();

    // 1. Primary: youtube_explode_dart just-in-time extraction
    try {
      final candidates = await _youtubeSource.search(query);
      final best = _pickBestCandidate(candidates, track.durationMs);
      if (best != null) {
        final stream = await _youtubeSource.extractBestAudioStream(
          best.videoId,
        );
        await _trackRepository.updateResolvedSourceId(
          track.id,
          stream.sourceId,
        );
        return stream;
      }
    } catch (_) {
      // Fall through to Piped API fallback instances.
    }

    // 2. Fallback: iterate configured Piped public instances with User-Agent.
    final instances = await _settingsRepository.getPipedInstances();
    final userAgent = await _settingsRepository.getUserAgent();

    for (final instance in instances) {
      try {
        final candidates = await _pipedService.search(
          instanceUrl: instance,
          query: query,
          userAgent: userAgent,
        );
        final best = _pickBestCandidate(candidates, track.durationMs);
        if (best == null) continue;

        final stream = await _pipedService.fetchAudioStream(
          instanceUrl: instance,
          videoId: best.videoId,
          userAgent: userAgent,
        );
        await _trackRepository.updateResolvedSourceId(
          track.id,
          stream.sourceId,
        );
        return stream;
      } catch (_) {
        continue;
      }
    }

    throw StreamResolutionException(
      'Unable to resolve audio stream for "${track.title}" by ${track.artist}',
    );
  }

  @override
  Future<ResolvedAudioStream> resolveBySourceId(String sourceId) async {
    final videoId = _extractRawVideoId(sourceId);
    if (videoId.isEmpty) {
      throw StreamResolutionException('Empty sourceId: $sourceId');
    }

    try {
      return await _youtubeSource.extractBestAudioStream(videoId);
    } catch (_) {
      // Fall back to Piped API instances.
    }

    final instances = await _settingsRepository.getPipedInstances();
    final userAgent = await _settingsRepository.getUserAgent();
    for (final instance in instances) {
      try {
        return await _pipedService.fetchAudioStream(
          instanceUrl: instance,
          videoId: videoId,
          userAgent: userAgent,
        );
      } catch (_) {
        continue;
      }
    }

    throw StreamResolutionException(
      'Unable to resolve stream for sourceId $sourceId',
    );
  }
}
