import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/repositories/bilingual_lyrics_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/lrclib_service.dart';
import 'package:kadvra/data/services/mlkit_translation_gateway.dart';
import 'package:kadvra/domain/models/track.dart';

class _FakeLrclibService implements LrclibService {
  _FakeLrclibService({this.lrcToReturn});
  String? lrcToReturn;
  int fetchCount = 0;

  @override
  Future<String?> fetchSyncedLyrics(Track track) async {
    fetchCount++;
    return lrcToReturn;
  }
}

class _FakeTranslationGateway implements LanguageTranslationGateway {
  _FakeTranslationGateway({
    this.detectedLang = 'en',
    this.modelDownloaded = false,
    this.prefix = 'ID:',
  });

  String detectedLang;
  bool modelDownloaded;
  String prefix;
  int downloadModelCalls = 0;

  @override
  Future<String> identifyLanguage(String text) async => detectedLang;

  @override
  Future<bool> isIndonesianModelDownloaded(String sourceLang) async =>
      modelDownloaded;

  @override
  Future<void> downloadIndonesianModel(String sourceLang) async {
    downloadModelCalls++;
    modelDownloaded = true;
  }

  @override
  Future<List<String>> translateLinesToIndonesian({
    required List<String> lines,
    required String sourceLang,
  }) async {
    return lines.map((line) => '$prefix $line').toList();
  }
}

void main() {
  late AppDatabase db;
  late TrackRepository trackRepo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    trackRepo = TrackRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  const track = Track(
    id: 't1',
    title: 'Fix You',
    artist: 'Coldplay',
    album: 'X&Y',
    durationMs: 295000,
  );

  group('BilingualLyricsRepository', () {
    test(
      'returns cached bilingual lyrics offline without hitting network',
      () async {
        await trackRepo.upsertTrack(track);
        await db.upsertLyricsCache(
          trackId: 't1',
          originalLrc: '[00:01.00]Lights will guide you home',
          translatedLrc: '[00:01.00]Cahaya akan menuntunmu pulang',
          sourceLang: 'en',
        );

        final lrclib = _FakeLrclibService(lrcToReturn: null);
        final gateway = _FakeTranslationGateway();
        final repo = BilingualLyricsRepository(
          database: db,
          lrclibService: lrclib,
          translationGateway: gateway,
        );

        final result = await repo.loadLyrics(
          track,
          confirmModelDownload: (_) async => false,
        );

        expect(result, isNotNull);
        expect(result!.isFromCache, isTrue);
        expect(result.hasTranslation, isTrue);
        expect(
          result.translatedLines.first.text,
          'Cahaya akan menuntunmu pulang',
        );
        expect(lrclib.fetchCount, 0);
      },
    );

    test(
      'skips translation and model download when detected language is Indonesian',
      () async {
        await trackRepo.upsertTrack(track);
        final lrclib = _FakeLrclibService(
          lrcToReturn: '[00:02.00]Selamat pagi dunia',
        );
        final gateway = _FakeTranslationGateway(detectedLang: 'id');
        final repo = BilingualLyricsRepository(
          database: db,
          lrclibService: lrclib,
          translationGateway: gateway,
        );

        var promptShown = false;
        final result = await repo.loadLyrics(
          track,
          confirmModelDownload: (_) async {
            promptShown = true;
            return true;
          },
        );

        expect(promptShown, isFalse);
        expect(gateway.downloadModelCalls, 0);
        expect(result!.isIndonesian, isTrue);
        expect(result.hasTranslation, isFalse);
      },
    );

    test(
      'asks ~30MB confirmation before downloading model and respects decline',
      () async {
        await trackRepo.upsertTrack(track);
        final lrclib = _FakeLrclibService(
          lrcToReturn: '[00:02.00]When you try your best',
        );
        final gateway = _FakeTranslationGateway(
          detectedLang: 'en',
          modelDownloaded: false,
        );
        final repo = BilingualLyricsRepository(
          database: db,
          lrclibService: lrclib,
          translationGateway: gateway,
        );

        String? askedLang;
        final result = await repo.loadLyrics(
          track,
          confirmModelDownload: (lang) async {
            askedLang = lang;
            return false;
          },
        );

        expect(askedLang, 'en');
        expect(gateway.downloadModelCalls, 0);
        expect(result!.translationDeclined, isTrue);
        expect(result.hasTranslation, isFalse);
        expect(result.originalLines.single.text, 'When you try your best');
      },
    );

    test(
      'downloads model after confirm, translates, and saves to SQLite cache',
      () async {
        await trackRepo.upsertTrack(track);
        final lrclib = _FakeLrclibService(
          lrcToReturn:
              '[00:02.00]When you try your best\n[00:05.00]And do not succeed',
        );
        final gateway = _FakeTranslationGateway(
          detectedLang: 'en',
          modelDownloaded: false,
          prefix: 'ID',
        );
        final repo = BilingualLyricsRepository(
          database: db,
          lrclibService: lrclib,
          translationGateway: gateway,
        );

        final result = await repo.loadLyrics(
          track,
          confirmModelDownload: (_) async => true,
        );

        expect(gateway.downloadModelCalls, 1);
        expect(result!.hasTranslation, isTrue);
        expect(
          result.translatedLines.first.timestamp,
          const Duration(seconds: 2),
        );
        expect(result.translatedLines.first.text, 'ID When you try your best');

        final cached = await db.getLyricsCache('t1');
        expect(cached, isNotNull);
        expect(cached!.translatedLrc, contains('ID When you try your best'));
      },
    );
  });
}
