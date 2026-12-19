class PlaylistImportProgress {
  const PlaylistImportProgress({
    required this.completed,
    required this.total,
    required this.currentItemLabel,
    required this.matchedCount,
    required this.failedCount,
    this.isFinished = false,
  });

  final int completed;
  final int total;
  final String currentItemLabel;
  final int matchedCount;
  final int failedCount;
  final bool isFinished;

  double get fraction => total <= 0 ? 0.0 : (completed / total).clamp(0.0, 1.0);
}

class ImportResultSummary {
  const ImportResultSummary({
    required this.playlistId,
    required this.playlistName,
    required this.matchedCount,
    required this.failedQueries,
  });

  final String playlistId;
  final String playlistName;
  final int matchedCount;
  final List<String> failedQueries;

  int get totalAttempted => matchedCount + failedQueries.length;
}
