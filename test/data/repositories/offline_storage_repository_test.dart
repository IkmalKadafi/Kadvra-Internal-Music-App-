import 'dart:io';
import 'dart:typed_data';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/repositories/offline_storage_repository.dart';
import 'package:kadvra/data/repositories/settings_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/audio_metadata_embedder.dart';
import 'package:kadvra/data/services/public_music_storage_service.dart';
import 'package:kadvra/data/services/stream_resolver_service.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:path/path.dart' as p;

class _FakeStreamResolver implements StreamResolver {
  _FakeStreamResolver({required this.streamUrl});
  final String streamUrl;
  int calls = 0;

  @override
  Future<ResolvedAudioStream> resolveForTrack(Track track) async {
    calls++;
    return ResolvedAudioStream(
      url: streamUrl,
      container: 'm4a',
      bitrateBps: 128000,
      sourceId: 'yt:fake123',
      provider: 'youtube_explode',
      durationMs: track.durationMs,
    );
  }

  @override
  Future<ResolvedAudioStream> resolveBySourceId(String sourceId) async {
    calls++;
    return ResolvedAudioStream(
      url: streamUrl,
      container: 'm4a',
      bitrateBps: 128000,
      sourceId: sourceId,
      provider: 'youtube_explode',
    );
  }
}

class _TempPublicMusicStorage implements PublicMusicStorageService {
  _TempPublicMusicStorage(this.dir);
  final Directory dir;
  final List<String> savedNames = [];

  @override
  Future<String> saveToPublicMusic({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    savedNames.add(fileName);
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }
}

void main() {
  late Directory tempDir;
  late Directory cacheDir;
  late Directory publicMusicDir;
  late AppDatabase db;
  late TrackRepository trackRepo;
  late SettingsRepository settingsRepo;
  late _FakeStreamResolver resolver;
  late OfflineStorageRepository offlineRepo;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('kadvra_offline_test_');
    cacheDir = await Directory(p.join(tempDir.path, 'cache')).create();
    publicMusicDir = await Directory(
      p.join(tempDir.path, 'Music', 'Kadvra'),
    ).create(recursive: true);

    db = AppDatabase.forTesting(NativeDatabase.memory());
    trackRepo = TrackRepository(db);
    settingsRepo = SettingsRepository(db);
    resolver = _FakeStreamResolver(streamUrl: 'https://audio.example/song.m4a');

    final fakePayload = Uint8List.fromList(List<int>.filled(400, 7));
    final client = MockClient((req) async {
      if (req.url.toString().contains('cover')) {
        return http.Response.bytes([0xFF, 0xD8, 0xFF, 0xD9], 200);
      }
      return http.Response.bytes(fakePayload, 200);
    });

    offlineRepo = OfflineStorageRepository(
      trackRepository: trackRepo,
      settingsRepository: settingsRepo,
      streamResolver: resolver,
      metadataEmbedder: const AudioMetadataEmbedder(),
      publicStorageService: _TempPublicMusicStorage(publicMusicDir),
      httpClient: client,
      cacheDirectoryProvider: () async => cacheDir,
    );
  });

  tearDown(() async {
    await db.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  Track mkTrack(String id, String title) => Track(
    id: id,
    title: title,
    artist: 'Artist',
    album: 'Album',
    durationMs: 200000,
    artworkUrl: 'https://img.example/cover.jpg',
  );

  group('OfflineStorageRepository', () {
    test(
      'downloads permanently to Music/Kadvra with isPermanentDownload=true',
      () async {
        final track = mkTrack('t1', 'My Song');
        await trackRepo.upsertTrack(track);

        final savedPath = await offlineRepo.downloadPermanently(track);
        expect(savedPath, endsWith('.m4a'));
        expect(File(savedPath).existsSync(), isTrue);

        final stored = await trackRepo.getTrackById('t1');
        expect(stored!.isPermanentDownload, isTrue);
        expect(stored.localFilePath, savedPath);
      },
    );

    test('smart auto-cache triggers only after playCount > 2', () async {
      final track = mkTrack('t2', 'Replay Me');
      await trackRepo.upsertTrack(track);

      await trackRepo.recordPlay('t2');
      expect(await offlineRepo.checkAndAutoCache('t2'), isFalse);

      await trackRepo.recordPlay('t2');
      expect(await offlineRepo.checkAndAutoCache('t2'), isFalse);

      await trackRepo.recordPlay('t2'); // 3rd play -> playCount == 3 > 2
      expect(await offlineRepo.checkAndAutoCache('t2'), isTrue);

      final stored = await trackRepo.getTrackById('t2');
      expect(stored!.isPermanentDownload, isFalse);
      expect(stored.hasLocalFile, isTrue);
      expect(File(stored.localFilePath!).existsSync(), isTrue);
    });

    test(
      'LRU eviction deletes oldest auto-cached tracks and preserves permanent downloads',
      () async {
        await settingsRepo.setCacheQuotaBytes(700);

        final permFile = File(p.join(publicMusicDir.path, 'perm.m4a'))
          ..writeAsBytesSync(List<int>.filled(500, 1));
        final oldCache = File(p.join(cacheDir.path, 'old.m4a'))
          ..writeAsBytesSync(List<int>.filled(400, 2));
        final midCache = File(p.join(cacheDir.path, 'mid.m4a'))
          ..writeAsBytesSync(List<int>.filled(400, 3));
        final newCache = File(p.join(cacheDir.path, 'new.m4a'))
          ..writeAsBytesSync(List<int>.filled(300, 4));

        await trackRepo.upsertTrack(mkTrack('perm', 'Permanent'));
        await trackRepo.updateLocalStorage(
          'perm',
          localFilePath: permFile.path,
          isPermanentDownload: true,
          cacheSizeBytes: 500,
        );
        await trackRepo.recordPlay('perm', playedAt: DateTime.utc(2026, 1, 1));

        await trackRepo.upsertTrack(mkTrack('old', 'Old Cache'));
        await trackRepo.updateLocalStorage(
          'old',
          localFilePath: oldCache.path,
          isPermanentDownload: false,
          cacheSizeBytes: 400,
        );
        await trackRepo.recordPlay('old', playedAt: DateTime.utc(2026, 1, 2));

        await trackRepo.upsertTrack(mkTrack('mid', 'Mid Cache'));
        await trackRepo.updateLocalStorage(
          'mid',
          localFilePath: midCache.path,
          isPermanentDownload: false,
          cacheSizeBytes: 400,
        );
        await trackRepo.recordPlay('mid', playedAt: DateTime.utc(2026, 1, 3));

        await trackRepo.upsertTrack(mkTrack('new', 'New Cache'));
        await trackRepo.updateLocalStorage(
          'new',
          localFilePath: newCache.path,
          isPermanentDownload: false,
          cacheSizeBytes: 300,
        );
        await trackRepo.recordPlay('new', playedAt: DateTime.utc(2026, 1, 4));

        // Total auto-cache = 1100 > quota 700 -> evict 'old' (400), leaving mid (400) + new (300) = 700
        final evictedCount = await offlineRepo.enforceCacheQuota();
        expect(evictedCount, 1);

        expect(oldCache.existsSync(), isFalse);
        expect(midCache.existsSync(), isTrue);
        expect(newCache.existsSync(), isTrue);
        expect(permFile.existsSync(), isTrue);

        expect((await trackRepo.getTrackById('old'))!.localFilePath, isNull);
        expect(
          (await trackRepo.getTrackById('perm'))!.isPermanentDownload,
          isTrue,
        );
      },
    );
  });
}
