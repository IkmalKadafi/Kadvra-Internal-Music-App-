import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/services/lrc_parser.dart';
import 'package:kadvra/data/services/lrclib_service.dart';
import 'package:kadvra/data/services/mlkit_translation_gateway.dart';
import 'package:kadvra/domain/models/synced_lyrics.dart';
import 'package:kadvra/domain/models/track.dart';

abstract class LyricsLoader {
  Future<BilingualLyrics?> loadLyrics(
    Track track, {
    required Future<bool> Function(String sourceLang) confirmModelDownload,
  });
}

class BilingualLyricsRepository implements LyricsLoader {
  BilingualLyricsRepository({
    required AppDatabase database,
    required LrclibService lrclibService,
    required LanguageTranslationGateway translationGateway,
  }) : _db = database,
       _lrclibService = lrclibService,
       _translationGateway = translationGateway;

  final AppDatabase _db;
  final LrclibService _lrclibService;
  final LanguageTranslationGateway _translationGateway;

  @override
  Future<BilingualLyrics?> loadLyrics(
    Track track, {
    required Future<bool> Function(String sourceLang) confirmModelDownload,
  }) async {
    // 1. Offline-first SQLite cache check
    final cached = await _db.getLyricsCache(track.id);
    if (cached != null) {
      final origLines = LrcParser.parse(cached.originalLrc);
      final transLines = cached.translatedLrc != null
          ? LrcParser.parse(cached.translatedLrc!)
          : const <LrcLine>[];
      return BilingualLyrics(
        trackId: track.id,
        originalLrc: cached.originalLrc,
        translatedLrc: cached.translatedLrc,
        sourceLang: cached.sourceLang,
        originalLines: origLines,
        translatedLines: transLines,
        isFromCache: true,
      );
    }

    // 2. Fetch synced LRC from LRCLIB
    final rawLrc = await _lrclibService.fetchSyncedLyrics(track);
    if (rawLrc == null || rawLrc.trim().isEmpty) return null;

    final origLines = LrcParser.parse(rawLrc);
    if (origLines.isEmpty) return null;

    final sampleText = origLines
        .map((l) => l.text)
        .where((t) => t.isNotEmpty)
        .take(12)
        .join(' ');
    final detectedLang = await _translationGateway.identifyLanguage(sampleText);

    // 3. Skip translation if already Indonesian or language undetermined
    if (detectedLang.toLowerCase().startsWith('id') || detectedLang == 'und') {
      await _db.upsertLyricsCache(
        trackId: track.id,
        originalLrc: rawLrc,
        translatedLrc: null,
        sourceLang: detectedLang,
      );
      return BilingualLyrics(
        trackId: track.id,
        originalLrc: rawLrc,
        sourceLang: detectedLang,
        originalLines: origLines,
      );
    }

    // 4. Confirm ~30MB on-device ML Kit model download on first use
    final modelReady = await _translationGateway.isIndonesianModelDownloaded(
      detectedLang,
    );
    if (!modelReady) {
      final approved = await confirmModelDownload(detectedLang);
      if (!approved) {
        return BilingualLyrics(
          trackId: track.id,
          originalLrc: rawLrc,
          sourceLang: detectedLang,
          originalLines: origLines,
          translationDeclined: true,
        );
      }
      await _translationGateway.downloadIndonesianModel(detectedLang);
    }

    // 5. Translate line-by-line while preserving LRC timestamps
    final translatedTexts = await _translationGateway
        .translateLinesToIndonesian(
          lines: origLines.map((l) => l.text).toList(),
          sourceLang: detectedLang,
        );
    final translatedLines = <LrcLine>[];
    for (var i = 0; i < origLines.length; i++) {
      translatedLines.add(
        LrcLine(
          timestamp: origLines[i].timestamp,
          text: i < translatedTexts.length ? translatedTexts[i] : '',
        ),
      );
    }
    final translatedLrc = LrcParser.format(translatedLines);

    await _db.upsertLyricsCache(
      trackId: track.id,
      originalLrc: rawLrc,
      translatedLrc: translatedLrc,
      sourceLang: detectedLang,
    );

    return BilingualLyrics(
      trackId: track.id,
      originalLrc: rawLrc,
      translatedLrc: translatedLrc,
      sourceLang: detectedLang,
      originalLines: origLines,
      translatedLines: translatedLines,
    );
  }
}
