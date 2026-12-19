import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/data/services/version_finder_service.dart';
import 'package:kadvra/data/services/youtube_stream_source.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:kadvra/domain/models/track.dart';

class _FakeYoutubeSearch implements YoutubeStreamSource {
  @override
  Future<List<StreamSearchCandidate>> search(String query) async {
    final q = query.toLowerCase();
    if (q.contains('live')) {
      return const [
        StreamSearchCandidate(
          videoId: 'live1',
          title: 'Hotel California (Live at Madison Square)',
          author: 'Eagles',
          durationMs: 420000,
        ),
      ];
    }
    if (q.contains('acoustic')) {
      return const [
        StreamSearchCandidate(
          videoId: 'ac1',
          title: 'Hotel California (Acoustic Unplugged)',
          author: 'Eagles',
          durationMs: 390000,
        ),
      ];
    }
    if (q.contains('cover')) {
      return const [
        StreamSearchCandidate(
          videoId: 'cov1',
          title: 'Hotel California (Cover Remix)',
          author: 'IndieBand',
          durationMs: 380000,
        ),
      ];
    }
    return const [
      StreamSearchCandidate(
        videoId: 'std1',
        title: 'Hotel California',
        author: 'Eagles - Topic',
        durationMs: 391000,
      ),
    ];
  }

  @override
  Future<ResolvedAudioStream> extractBestAudioStream(String videoId) {
    throw UnimplementedError();
  }
}

void main() {
  test(
    'VersionFinderService collects Studio, Live, Acoustic, and Remix/Cover candidates',
    () async {
      final service = VersionFinderService(youtubeSource: _FakeYoutubeSearch());
      const track = Track(
        id: 'itunes:1',
        title: 'Hotel California',
        artist: 'Eagles',
        album: 'Hotel California',
        durationMs: 391000,
      );

      final versions = await service.findVersions(track);
      final types = versions.map((v) => v.versionType).toSet();

      expect(
        types,
        containsAll([
          VersionType.studio,
          VersionType.live,
          VersionType.acoustic,
          VersionType.remixCover,
        ]),
      );
      expect(
        versions
            .firstWhere((v) => v.versionType == VersionType.studio)
            .isOfficialOrTopic,
        isTrue,
      );
    },
  );
}
