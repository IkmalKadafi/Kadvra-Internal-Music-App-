import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/repositories/settings_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/piped_api_service.dart';
import 'package:kadvra/data/services/stream_resolver_service.dart';
import 'package:kadvra/data/services/youtube_stream_source.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:kadvra/domain/models/track.dart';

class _FakeYoutubeStreamSource implements YoutubeStreamSource {
  _FakeYoutubeStreamSource({
    this.searchResults = const [],
    this.shouldThrow = false,
    this.streamById = const {},
  });

  List<StreamSearchCandidate> searchResults;
  bool shouldThrow;
  Map<String, ResolvedAudioStream> streamById;

  @override
  Future<List<StreamSearchCandidate>> search(String query) async {
    if (shouldThrow) throw Exception('youtube blocked');
    return searchResults;
  }

  @override
  Future<ResolvedAudioStream> extractBestAudioStream(String videoId) async {
    if (shouldThrow) throw Exception('extract failed');
    final found = streamById[videoId];
    if (found == null) throw Exception('missing stream for $videoId');
    return found;
  }
}

class _FakePipedApiService implements PipedApiService {
  _FakePipedApiService({this.searchHandler, this.streamHandler});

  final Future<List<StreamSearchCandidate>> Function(
    String instanceUrl,
    String query,
    String userAgent,
  )?
  searchHandler;
  final Future<ResolvedAudioStream> Function(
    String instanceUrl,
    String videoId,
    String userAgent,
  )?
  streamHandler;

  final List<String> triedInstances = [];
  final List<String> usedUserAgents = [];

  @override
  Future<List<StreamSearchCandidate>> search({
    required String instanceUrl,
    required String query,
    required String userAgent,
  }) async {
    triedInstances.add(instanceUrl);
    usedUserAgents.add(userAgent);
    if (searchHandler == null) return const [];
    return searchHandler!(instanceUrl, query, userAgent);
  }

  @override
  Future<ResolvedAudioStream> fetchAudioStream({
    required String instanceUrl,
    required String videoId,
    required String userAgent,
  }) async {
    if (streamHandler == null) throw Exception('no piped stream handler');
    return streamHandler!(instanceUrl, videoId, userAgent);
  }
}

void main() {
  late AppDatabase db;
  late TrackRepository trackRepo;
  late SettingsRepository settingsRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    trackRepo = TrackRepository(db);
    settingsRepo = SettingsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  const targetTrack = Track(
    id: 'itunes:1',
    itunesId: 1,
    title: 'Fix You',
    artist: 'Coldplay',
    album: 'X&Y',
    durationMs: 295000,
  );

  group('StreamResolverService', () {
    test(
      'filters candidates strictly within 7s and prefers Official Audio / Topic',
      () async {
        await trackRepo.upsertTrack(targetTrack);

        final yt = _FakeYoutubeStreamSource(
          searchResults: const [
            StreamSearchCandidate(
              videoId: 'wrong_len',
              title: 'Coldplay - Fix You (Official Audio)',
              author: 'Coldplay - Topic',
              durationMs:
                  295000 + 7000, // exactly 7s -> MUST be excluded (< 7000ms)
            ),
            StreamSearchCandidate(
              videoId: 'fan_upload',
              title: 'Fix You Coldplay lyrics',
              author: 'Random Channel',
              durationMs: 295200,
            ),
            StreamSearchCandidate(
              videoId: 'topic_exact',
              title: 'Fix You',
              author: 'Coldplay - Topic',
              durationMs:
                  298000, // 3s diff, still < 7s, Official/Topic priority
            ),
          ],
          streamById: const {
            'topic_exact': ResolvedAudioStream(
              url: 'https://rr1.googlevideo.com/ephemeral?token=abc',
              container: 'm4a',
              bitrateBps: 128000,
              sourceId: 'yt:topic_exact',
              provider: 'youtube_explode',
              durationMs: 298000,
            ),
          },
        );

        final piped = _FakePipedApiService();
        final resolver = StreamResolverService(
          youtubeSource: yt,
          pipedService: piped,
          settingsRepository: settingsRepo,
          trackRepository: trackRepo,
        );

        final resolved = await resolver.resolveForTrack(targetTrack);
        expect(resolved.sourceId, 'yt:topic_exact');
        expect(resolved.url, contains('ephemeral'));

        final persisted = await trackRepo.getTrackById('itunes:1');
        expect(persisted!.resolvedSourceId, 'yt:topic_exact');
        expect(piped.triedInstances, isEmpty);
      },
    );

    test(
      'falls back to configured Piped instances with custom User-Agent when YouTube fails',
      () async {
        await trackRepo.upsertTrack(targetTrack);
        await settingsRepo.setPipedInstances([
          'https://dead-piped.example',
          'https://live-piped.example',
        ]);
        await settingsRepo.setUserAgent('KadvraCustomUA/1.0');

        final yt = _FakeYoutubeStreamSource(shouldThrow: true);
        final piped = _FakePipedApiService(
          searchHandler: (instance, query, ua) async {
            if (instance.contains('dead')) throw Exception('502');
            return const [
              StreamSearchCandidate(
                videoId: 'piped_vid_1',
                title: 'Fix You (Official Audio)',
                author: 'Coldplay',
                durationMs: 296000,
              ),
            ];
          },
          streamHandler: (instance, videoId, ua) async => ResolvedAudioStream(
            url: 'https://live-piped.example/stream/$videoId',
            container: 'opus',
            bitrateBps: 160000,
            sourceId: 'yt:$videoId',
            provider: 'piped:live-piped.example',
            durationMs: 296000,
          ),
        );

        final resolver = StreamResolverService(
          youtubeSource: yt,
          pipedService: piped,
          settingsRepository: settingsRepo,
          trackRepository: trackRepo,
        );

        final resolved = await resolver.resolveForTrack(targetTrack);
        expect(resolved.sourceId, 'yt:piped_vid_1');
        expect(resolved.provider, 'piped:live-piped.example');
        expect(piped.triedInstances, [
          'https://dead-piped.example',
          'https://live-piped.example',
        ]);
        expect(
          piped.usedUserAgents.every((ua) => ua == 'KadvraCustomUA/1.0'),
          isTrue,
        );

        final persisted = await trackRepo.getTrackById('itunes:1');
        expect(persisted!.resolvedSourceId, 'yt:piped_vid_1');
      },
    );

    test(
      'falls back to Piped when YouTube returns only candidates outside 7s tolerance',
      () async {
        await trackRepo.upsertTrack(targetTrack);
        await settingsRepo.setPipedInstances(['https://live-piped.example']);

        final yt = _FakeYoutubeStreamSource(
          searchResults: const [
            StreamSearchCandidate(
              videoId: 'too_long',
              title: 'Fix You Live 10 min',
              author: 'Coldplay',
              durationMs: 600000,
            ),
          ],
        );
        final piped = _FakePipedApiService(
          searchHandler: (_, _, _) async => const [
            StreamSearchCandidate(
              videoId: 'piped_match',
              title: 'Fix You',
              author: 'Coldplay - Topic',
              durationMs: 294000,
            ),
          ],
          streamHandler: (_, videoId, _) async => ResolvedAudioStream(
            url: 'https://live-piped.example/$videoId',
            container: 'm4a',
            bitrateBps: 128000,
            sourceId: 'yt:$videoId',
            provider: 'piped:live-piped.example',
            durationMs: 294000,
          ),
        );

        final resolver = StreamResolverService(
          youtubeSource: yt,
          pipedService: piped,
          settingsRepository: settingsRepo,
          trackRepository: trackRepo,
        );

        final resolved = await resolver.resolveForTrack(targetTrack);
        expect(resolved.sourceId, 'yt:piped_match');
      },
    );
  });
}
