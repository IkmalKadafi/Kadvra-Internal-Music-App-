import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/repositories/playlist_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/itunes_catalog_service.dart';
import 'package:kadvra/data/services/playlist_importer_service.dart';
import 'package:kadvra/domain/models/import_progress.dart';
import 'package:kadvra/domain/models/track.dart';

class _FakeItunesCatalog implements ItunesCatalog {
  _FakeItunesCatalog(this.map);
  final Map<String, Track> map;

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    final q = query.toLowerCase();
    for (final entry in map.entries) {
      if (q.contains(entry.key.toLowerCase())) {
        return [entry.value];
      }
    }
    return const [];
  }
}

class _FakeYoutubePlaylistSource implements YoutubePlaylistSource {
  _FakeYoutubePlaylistSource(this.entries);
  final YoutubePlaylistPayload entries;

  @override
  Future<YoutubePlaylistPayload> fetchPlaylist(String url) async => entries;
}

void main() {
  late AppDatabase db;
  late TrackRepository trackRepo;
  late PlaylistRepository playlistRepo;
  late List<Duration> delaysRecorded;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    trackRepo = TrackRepository(db);
    playlistRepo = PlaylistRepository(db);
    delaysRecorded = [];
  });

  tearDown(() async {
    await db.close();
  });

  group('PlaylistImporterService', () {
    test(
      'imports "Judul - Artis" lines with ~400ms rate limit and reports failures',
      () async {
        final catalog = _FakeItunesCatalog({
          'yellow': const Track(
            id: 'itunes:1',
            itunesId: 1,
            title: 'Yellow',
            artist: 'Coldplay',
            album: 'Parachutes',
            durationMs: 266000,
          ),
          'hymn': const Track(
            id: 'itunes:2',
            itunesId: 2,
            title: 'Hymn for the Weekend',
            artist: 'Coldplay',
            album: 'A Head Full of Dreams',
            durationMs: 258000,
          ),
        });

        final importer = PlaylistImporterService(
          itunesCatalog: catalog,
          playlistSource: _FakeYoutubePlaylistSource(
            const YoutubePlaylistPayload(title: 'YT', items: []),
          ),
          trackRepository: trackRepo,
          playlistRepository: playlistRepo,
          delayFn: (d) async => delaysRecorded.add(d),
        );

        final progressEvents = <PlaylistImportProgress>[];
        final summary = await importer.importFromText(
          playlistName: 'Migrated Text',
          rawText: '''
1. Yellow - Coldplay
Invalid line without separator
Hymn for the Weekend – Coldplay
Unknown Song - Nobody
''',
          onProgress: progressEvents.add,
        );

        expect(summary.matchedCount, 2);
        expect(summary.failedQueries, [
          'Invalid line without separator',
          'Unknown Song - Nobody',
        ]);
        expect(progressEvents, isNotEmpty);
        expect(progressEvents.last.isFinished, isTrue);
        // Rate limit ~400ms applied between lookups.
        expect(
          delaysRecorded.every((d) => d == const Duration(milliseconds: 400)),
          isTrue,
        );
        expect(delaysRecorded.length, greaterThanOrEqualTo(2));

        final tracks = await playlistRepo.getPlaylistTracks(summary.playlistId);
        expect(tracks.map((t) => t.id).toList(), ['itunes:1', 'itunes:2']);
      },
    );

    test(
      'imports public YouTube playlist URL and strips video noise tags',
      () async {
        final catalog = _FakeItunesCatalog({
          'fix you': const Track(
            id: 'itunes:9',
            itunesId: 9,
            title: 'Fix You',
            artist: 'Coldplay',
            album: 'X&Y',
            durationMs: 295000,
          ),
        });

        final importer = PlaylistImporterService(
          itunesCatalog: catalog,
          playlistSource: _FakeYoutubePlaylistSource(
            const YoutubePlaylistPayload(
              title: 'My YT Mix',
              items: [
                YoutubePlaylistItem(
                  title: 'Coldplay - Fix You (Official Video)',
                  author: 'Coldplay - Topic',
                ),
              ],
            ),
          ),
          trackRepository: trackRepo,
          playlistRepository: playlistRepo,
          delayFn: (d) async => delaysRecorded.add(d),
        );

        final summary = await importer.importFromYouTubeUrl(
          playlistUrl: 'https://www.youtube.com/playlist?list=PL123456',
        );

        expect(summary.playlistName, 'My YT Mix');
        expect(summary.matchedCount, 1);
        expect(summary.failedQueries, isEmpty);
        final tracks = await playlistRepo.getPlaylistTracks(summary.playlistId);
        expect(tracks.single.id, 'itunes:9');
      },
    );
  });
}
