import 'package:google_mlkit_language_id/google_mlkit_language_id.dart';
import 'package:google_mlkit_translation/google_mlkit_translation.dart';

abstract class LanguageTranslationGateway {
  Future<String> identifyLanguage(String text);
  Future<bool> isIndonesianModelDownloaded(String sourceLang);
  Future<void> downloadIndonesianModel(String sourceLang);
  Future<List<String>> translateLinesToIndonesian({
    required List<String> lines,
    required String sourceLang,
  });
}

class MlKitLanguageTranslationGateway implements LanguageTranslationGateway {
  final OnDeviceTranslatorModelManager _modelManager =
      OnDeviceTranslatorModelManager();

  TranslateLanguage? _resolveSource(String sourceLang) {
    final code = sourceLang.toLowerCase().split(RegExp(r'[-_]')).first;
    return BCP47Code.fromRawValue(code);
  }

  @override
  Future<String> identifyLanguage(String text) async {
    final identifier = LanguageIdentifier(confidenceThreshold: 0.5);
    try {
      final detected = await identifier.identifyLanguage(text);
      return detected;
    } finally {
      await identifier.close();
    }
  }

  @override
  Future<bool> isIndonesianModelDownloaded(String sourceLang) async {
    final source = _resolveSource(sourceLang);
    if (source == null) return false;
    final srcReady = await _modelManager.isModelDownloaded(source.bcpCode);
    final idReady = await _modelManager.isModelDownloaded(
      TranslateLanguage.indonesian.bcpCode,
    );
    return srcReady && idReady;
  }

  @override
  Future<void> downloadIndonesianModel(String sourceLang) async {
    final source = _resolveSource(sourceLang);
    if (source == null) {
      throw UnsupportedError('Unsupported ML Kit source language: $sourceLang');
    }
    if (!await _modelManager.isModelDownloaded(source.bcpCode)) {
      final ok = await _modelManager.downloadModel(
        source.bcpCode,
        isWifiRequired: false,
      );
      if (!ok) {
        throw StateError('Failed to download ML Kit model for $sourceLang');
      }
    }
    if (!await _modelManager.isModelDownloaded(
      TranslateLanguage.indonesian.bcpCode,
    )) {
      final ok = await _modelManager.downloadModel(
        TranslateLanguage.indonesian.bcpCode,
        isWifiRequired: false,
      );
      if (!ok) {
        throw StateError('Failed to download ML Kit Indonesian model');
      }
    }
  }

  @override
  Future<List<String>> translateLinesToIndonesian({
    required List<String> lines,
    required String sourceLang,
  }) async {
    final source = _resolveSource(sourceLang);
    if (source == null) return List<String>.of(lines);

    final translator = OnDeviceTranslator(
      sourceLanguage: source,
      targetLanguage: TranslateLanguage.indonesian,
    );
    try {
      final translated = <String>[];
      for (final line in lines) {
        if (line.trim().isEmpty) {
          translated.add('');
        } else {
          translated.add(await translator.translateText(line));
        }
      }
      return translated;
    } finally {
      await translator.close();
    }
  }
}
