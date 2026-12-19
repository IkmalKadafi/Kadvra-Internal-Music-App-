import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/repositories/playlist_repository.dart';
import 'package:kadvra/data/repositories/settings_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/domain/models/track.dart';

void main() {
  late AppDatabase db;
  late TrackRepository trackRepo;
  late PlaylistRepository playlistRepo;
  late SettingsRepository settingsRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    trackRepo = TrackRepository(db);
    playlistRepo = PlaylistRepository(db);
    settingsRepo = SettingsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Track sampleTrack(String id, {int? itunesId, String title = 'Test Song'}) {
    return Track(
      id: id,
      itunesId: itunesId,
      title: title,
      artist: 'Test Artist',
      album: 'Test Album',
      durationMs: 210000,
      artworkUrl: 'https://example.com/600x600bb.jpg',
    );
  }

  group('TrackRepository', () {
    test('upserts track metadata and persists resolved source id', () async {
      await trackRepo.upsertTrack(sampleTrack('itunes:101', itunesId: 101));
      await trackRepo.updateResolvedSourceId('itunes:101', 'yt:abc123');

      final loaded = await trackRepo.getTrackById('itunes:101');
      expect(loaded, isNotNull);
      expect(loaded!.itunesId, 101);
      expect(loaded.resolvedSourceId, 'yt:abc123');
      expect(loaded.playCount, 0);
    });

    test('rejects raw http/https stream URLs in resolvedSourceId', () async {
      await trackRepo.upsertTrack(sampleTrack('itunes:102', itunesId: 102));

      expect(
        () => trackRepo.updateResolvedSourceId(
          'itunes:102',
          'https://rr1---sn.googlevideo.com/videoplayback?expire=123',
        ),
        throwsArgumentError,
      );
      expect(
        () => trackRepo.updateResolvedSourceId(
          'itunes:102',
          'http://pipedproxy.example/stream',
        ),
        throwsArgumentError,
      );
      expect(
        () => trackRepo.upsertTrack(
          sampleTrack('itunes:103').copyWith(
            resolvedSourceId: 'https://rr1---sn.googlevideo.com/expired',
          ),
        ),
        throwsArgumentError,
      );
    });

    test('increments playCount and updates lastPlayedAt', () async {
      await trackRepo.upsertTrack(sampleTrack('t1'));
      final t1 = DateTime.utc(2026, 12, 19, 10, 0);
      final t2 = DateTime.utc(2026, 12, 19, 11, 0);

      final count1 = await trackRepo.recordPlay('t1', playedAt: t1);
      final count2 = await trackRepo.recordPlay('t1', playedAt: t2);

      expect(count1, 1);
      expect(count2, 2);

      final loaded = await trackRepo.getTrackById('t1');
      expect(loaded!.playCount, 2);
      expect(loaded.lastPlayedAt, t2);
    });

    test(
      'returns LRU eviction candidates excluding permanent downloads',
      () async {
        await trackRepo.upsertTrack(sampleTrack('old-cache'));
        await trackRepo.upsertTrack(sampleTrack('new-cache'));
        await trackRepo.upsertTrack(sampleTrack('oldest-perm'));

        await trackRepo.updateLocalStorage(
          'old-cache',
          localFilePath: '/cache/old.m4a',
          isPermanentDownload: false,
          cacheSizeBytes: 5000,
        );
        await trackRepo.recordPlay(
          'old-cache',
          playedAt: DateTime.utc(2026, 12, 10),
        );

        await trackRepo.updateLocalStorage(
          'new-cache',
          localFilePath: '/cache/new.m4a',
          isPermanentDownload: false,
          cacheSizeBytes: 6000,
        );
        await trackRepo.recordPlay(
          'new-cache',
          playedAt: DateTime.utc(2026, 12, 18),
        );

        await trackRepo.updateLocalStorage(
          'oldest-perm',
          localFilePath: '/Music/Kadvra/perm.m4a',
          isPermanentDownload: true,
          cacheSizeBytes: 9000,
        );
        await trackRepo.recordPlay(
          'oldest-perm',
          playedAt: DateTime.utc(2026, 12, 1),
        );

        final evictable = await trackRepo.getEvictableCachedTracksLru();
        expect(evictable.map((t) => t.id).toList(), ['old-cache', 'new-cache']);
        expect(await trackRepo.getTotalCacheBytes(), 11000);
      },
    );
  });

  group('PlaylistRepository', () {
    test(
      'creates playlist, preserves insertion order, and supports reorder',
      () async {
        await trackRepo.upsertTrack(sampleTrack('t1', title: 'One'));
        await trackRepo.upsertTrack(sampleTrack('t2', title: 'Two'));
        await trackRepo.upsertTrack(sampleTrack('t3', title: 'Three'));

        final pl = await playlistRepo.createPlaylist(
          'Favourites',
          description: 'Top',
        );
        await playlistRepo.addTrackToPlaylist(pl.id, 't1');
        await playlistRepo.addTrackToPlaylist(pl.id, 't2');
        await playlistRepo.addTrackToPlaylist(pl.id, 't3');

        var ordered = await playlistRepo.getPlaylistTracks(pl.id);
        expect(ordered.map((t) => t.id).toList(), ['t1', 't2', 't3']);

        await playlistRepo.reorderTrack(pl.id, 2, 0);
        ordered = await playlistRepo.getPlaylistTracks(pl.id);
        expect(ordered.map((t) => t.id).toList(), ['t3', 't1', 't2']);

        final playlists = await playlistRepo.getAllPlaylists();
        expect(playlists.single.trackCount, 3);
      },
    );
  });

  group('Lyrics cache table', () {
    test('saves and retrieves bilingual lyrics cache by track id', () async {
      await trackRepo.upsertTrack(sampleTrack('t1'));
      await db.upsertLyricsCache(
        trackId: 't1',
        originalLrc: '[00:01.00]Hello',
        translatedLrc: '[00:01.00]Halo',
        sourceLang: 'en',
      );

      final cached = await db.getLyricsCache('t1');
      expect(cached, isNotNull);
      expect(cached!.originalLrc, '[00:01.00]Hello');
      expect(cached.translatedLrc, '[00:01.00]Halo');
      expect(cached.sourceLang, 'en');
    });
  });

  group('SettingsRepository', () {
    test(
      'returns defaults and persists Piped instances, User-Agent, and quota',
      () async {
        final defaults = await settingsRepo.getPipedInstances();
        expect(defaults, isNotEmpty);

        final defaultQuota = await settingsRepo.getCacheQuotaBytes();
        expect(defaultQuota, SettingsRepository.quota1Gb);

        await settingsRepo.setPipedInstances([
          'https://pipedapi.kavin.rocks',
          'https://custom-piped.example.org/',
        ]);
        expect(await settingsRepo.getPipedInstances(), [
          'https://pipedapi.kavin.rocks',
          'https://custom-piped.example.org',
        ]);

        await settingsRepo.setUserAgent('KadvraTest/1.0');
        expect(await settingsRepo.getUserAgent(), 'KadvraTest/1.0');

        await settingsRepo.setCacheQuotaBytes(SettingsRepository.quota500Mb);
        expect(
          await settingsRepo.getCacheQuotaBytes(),
          SettingsRepository.quota500Mb,
        );
      },
    );
  });
}
