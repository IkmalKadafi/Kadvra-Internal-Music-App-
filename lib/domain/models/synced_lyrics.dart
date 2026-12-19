class LrcLine {
  const LrcLine({
    required this.timestamp,
    required this.text,
  });

  final Duration timestamp;
  final String text;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is LrcLine &&
            runtimeType == other.runtimeType &&
            timestamp == other.timestamp &&
            text == other.text;
  }

  @override
  int get hashCode => Object.hash(timestamp, text);
}

class BilingualLyrics {
  const BilingualLyrics({
    required this.trackId,
    required this.originalLrc,
    this.translatedLrc,
    required this.sourceLang,
    required this.originalLines,
    this.translatedLines = const <LrcLine>[],
    this.isFromCache = false,
    this.translationDeclined = false,
  });

  final String trackId;
  final String originalLrc;
  final String? translatedLrc;
  final String sourceLang;
  final List<LrcLine> originalLines;
  final List<LrcLine> translatedLines;
  final bool isFromCache;
  final bool translationDeclined;

  bool get hasTranslation =>
      translatedLines.isNotEmpty && translatedLrc != null;

  bool get isIndonesian => sourceLang.toLowerCase().startsWith('id');
}
