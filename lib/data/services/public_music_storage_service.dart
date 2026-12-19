import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

abstract class PublicMusicStorageService {
  Future<String> saveToPublicMusic({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  });
}

class AndroidMediaStoreStorageService implements PublicMusicStorageService {
  static const MethodChannel _channel = MethodChannel(
    'com.kadvra.kadvra/media_store',
  );

  static Future<void> requestRuntimePermissions() async {
    try {
      await _channel.invokeMethod<bool>('requestAppPermissions');
    } on MissingPluginException {
      // Ignore on non-Android platforms or tests.
    } on PlatformException {
      // Non-fatal: playback still works without optional notification permission.
    }
  }

  @override
  Future<String> saveToPublicMusic({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    File? tempFile;
    try {
      final tempDir = await getTemporaryDirectory();
      final sanitized = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._\- ]'), '_');
      tempFile = File(p.join(tempDir.path, 'kadvra_stage_$sanitized'));
      await tempFile.writeAsBytes(bytes, flush: true);

      final result = await _channel.invokeMethod<String>(
        'saveToPublicMusic',
        <String, Object>{
          'fileName': fileName,
          'mimeType': mimeType,
          'filePath': tempFile.path,
        },
      );
      if (result != null && result.isNotEmpty) {
        return result;
      }
      throw PlatformException(
        code: 'EMPTY_RESULT',
        message: 'MediaStore did not return a saved file location',
      );
    } on MissingPluginException {
      if (Platform.isAndroid) rethrow;
      // Fallback for non-Android hosts (tests/desktop).
      final baseDir = await getApplicationDocumentsDirectory();
      final targetDir = Directory(p.join(baseDir.path, 'Music', 'Kadvra'));
      if (!targetDir.existsSync()) {
        await targetDir.create(recursive: true);
      }
      final sanitized = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._\- ]'), '_');
      final file = File(p.join(targetDir.path, sanitized));
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } finally {
      if (tempFile != null && tempFile.existsSync()) {
        await tempFile.delete();
      }
    }
  }
}
