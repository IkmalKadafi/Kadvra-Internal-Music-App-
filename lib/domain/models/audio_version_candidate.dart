enum VersionType {
  studio('Studio'),
  live('Live'),
  acoustic('Acoustic'),
  remixCover('Remix/Cover');

  const VersionType(this.label);
  final String label;
}

class AudioVersionCandidate {
  const AudioVersionCandidate({
    required this.sourceId,
    required this.title,
    required this.author,
    required this.durationMs,
    required this.versionType,
    this.isOfficialOrTopic = false,
  });

  final String sourceId;
  final String title;
  final String author;
  final int durationMs;
  final VersionType versionType;
  final bool isOfficialOrTopic;

  Duration get duration => Duration(milliseconds: durationMs);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AudioVersionCandidate &&
            runtimeType == other.runtimeType &&
            sourceId == other.sourceId &&
            title == other.title &&
            author == other.author &&
            durationMs == other.durationMs &&
            versionType == other.versionType &&
            isOfficialOrTopic == other.isOfficialOrTopic;
  }

  @override
  int get hashCode => Object.hash(
        sourceId,
        title,
        author,
        durationMs,
        versionType,
        isOfficialOrTopic,
      );
}

class ResolvedAudioStream {
  const ResolvedAudioStream({
    required this.url,
    required this.container,
    required this.bitrateBps,
    required this.sourceId,
    required this.provider,
    this.durationMs,
  });

  final String url;
  final String container; // e.g. 'm4a' or 'opus'
  final int bitrateBps;
  final String sourceId; // e.g. 'yt:dQw4w9WgXcQ' or 'piped:dQw4w9WgXcQ'
  final String provider; // 'youtube_explode' or 'piped:<host>'
  final int? durationMs;
}
