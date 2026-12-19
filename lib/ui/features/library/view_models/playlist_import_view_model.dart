import 'package:flutter/foundation.dart';
import 'package:kadvra/data/services/playlist_importer_service.dart';
import 'package:kadvra/domain/models/import_progress.dart';

class PlaylistImportViewModel extends ChangeNotifier {
  PlaylistImportViewModel({required PlaylistImporter importer})
    : _importer = importer;

  final PlaylistImporter _importer;

  bool _isImporting = false;
  bool get isImporting => _isImporting;

  PlaylistImportProgress? _progress;
  PlaylistImportProgress? get progress => _progress;

  ImportResultSummary? _lastSummary;
  ImportResultSummary? get lastSummary => _lastSummary;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  static bool isYouTubePlaylistUrl(String input) {
    final lower = input.trim().toLowerCase();
    return (lower.contains('youtube.com/') || lower.contains('youtu.be/')) &&
        lower.contains('list=');
  }

  Future<ImportResultSummary?> startImport({
    required String playlistName,
    required String rawInput,
  }) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty || _isImporting) return null;

    _isImporting = true;
    _errorMessage = null;
    _lastSummary = null;
    _progress = null;
    notifyListeners();

    try {
      final summary = isYouTubePlaylistUrl(trimmed)
          ? await _importer.importFromYouTubeUrl(
              playlistUrl: trimmed,
              customName: playlistName.trim().isEmpty
                  ? null
                  : playlistName.trim(),
              onProgress: (p) {
                _progress = p;
                notifyListeners();
              },
            )
          : await _importer.importFromText(
              playlistName: playlistName.trim().isEmpty
                  ? 'Imported Playlist'
                  : playlistName.trim(),
              rawText: trimmed,
              onProgress: (p) {
                _progress = p;
                notifyListeners();
              },
            );

      _lastSummary = summary;
      return summary;
    } catch (e) {
      _errorMessage = e.toString();
      return null;
    } finally {
      _isImporting = false;
      notifyListeners();
    }
  }

  void clearStatus() {
    _progress = null;
    _lastSummary = null;
    _errorMessage = null;
    notifyListeners();
  }
}
