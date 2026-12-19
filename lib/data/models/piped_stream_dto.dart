class PipedSearchItemDto {
  const PipedSearchItemDto({
    required this.videoId,
    required this.title,
    required this.uploaderName,
    required this.durationSeconds,
  });

  final String videoId;
  final String title;
  final String uploaderName;
  final int durationSeconds;

  static String extractVideoId(String url) {
    final uri = Uri.tryParse(url);
    final vParam = uri?.queryParameters['v'];
    if (vParam != null && vParam.isNotEmpty) return vParam;
    if (url.contains('/watch?v=')) {
      return url.split('/watch?v=').last.split('&').first;
    }
    return '';
  }

  factory PipedSearchItemDto.fromJson(Map<String, dynamic> json) {
    final rawUrl = (json['url'] as String?) ?? '';
    return PipedSearchItemDto(
      videoId: extractVideoId(rawUrl),
      title: (json['title'] as String?)?.trim() ?? '',
      uploaderName: (json['uploaderName'] as String?)?.trim() ?? '',
      durationSeconds: (json['duration'] as num?)?.toInt() ?? 0,
    );
  }
}

class PipedAudioStreamDto {
  const PipedAudioStreamDto({
    required this.url,
    required this.mimeType,
    required this.bitrate,
  });

  final String url;
  final String mimeType;
  final int bitrate;

  String get container {
    final lower = mimeType.toLowerCase();
    if (lower.contains('webm') || lower.contains('opus')) return 'opus';
    return 'm4a';
  }

  factory PipedAudioStreamDto.fromJson(Map<String, dynamic> json) {
    return PipedAudioStreamDto(
      url: (json['url'] as String?) ?? '',
      mimeType: (json['mimeType'] as String?) ?? '',
      bitrate: (json['bitrate'] as num?)?.toInt() ?? 0,
    );
  }
}
