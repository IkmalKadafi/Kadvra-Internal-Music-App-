import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class StreamSearchCandidate {
  const StreamSearchCandidate({
    required this.videoId,
    required this.title,
    required this.author,
    required this.durationMs,
  });

  final String videoId;
  final String title;
  final String author;
  final int durationMs;

  bool get isOfficialOrTopic {
    final t = title.toLowerCase();
    final a = author.toLowerCase();
    return a.contains('- topic') ||
        a.endsWith('topic') ||
        t.contains('official audio') ||
        t.contains('official music video') ||
        t.contains('official lyric');
  }
}

abstract class YoutubeStreamSource {
  Future<List<StreamSearchCandidate>> search(String query);
  Future<ResolvedAudioStream> extractBestAudioStream(String videoId);
}

class YoutubeExplodeStreamSource implements YoutubeStreamSource {
  YoutubeExplodeStreamSource({YoutubeExplode? yt})
    : _yt = yt ?? YoutubeExplode();

  final YoutubeExplode _yt;

  @override
  Future<List<StreamSearchCandidate>> search(String query) async {
    final results = await _yt.search.search(query);
    return results
        .where((v) => v.duration != null)
        .map(
          (v) => StreamSearchCandidate(
            videoId: v.id.value,
            title: v.title,
            author: v.author,
            durationMs: v.duration!.inMilliseconds,
          ),
        )
        .toList();
  }

  @override
  Future<ResolvedAudioStream> extractBestAudioStream(String videoId) async {
    final manifest = await _yt.videos.streamsClient.getManifest(videoId);
    final audioStreams = manifest.audioOnly.toList();
    if (audioStreams.isEmpty) {
      throw StateError('No audio-only streams found for $videoId');
    }

    audioStreams.sort((a, b) {
      // Prefer genuine MP4/M4A containers so offline ISO-BMFF tagging works reliably.
      final aMp4 = a.container.name.toLowerCase().contains('mp4');
      final bMp4 = b.container.name.toLowerCase().contains('mp4');
      if (aMp4 != bMp4) return aMp4 ? -1 : 1;
      return b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond);
    });

    final best = audioStreams.first;
    final rawContainer = best.container.name.toLowerCase();
    final container = rawContainer.contains('webm') ? 'opus' : 'm4a';

    return ResolvedAudioStream(
      url: best.url.toString(),
      container: container,
      bitrateBps: best.bitrate.bitsPerSecond,
      sourceId: 'yt:$videoId',
      provider: 'youtube_explode',
    );
  }

  void dispose() => _yt.close();
}
