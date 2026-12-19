class Track {
  const Track({
    required this.id,
    this.itunesId,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    this.artworkUrl,
    this.resolvedSourceId,
    this.playCount = 0,
    this.lastPlayedAt,
    this.localFilePath,
    this.isPermanentDownload = false,
    this.cacheSizeBytes = 0,
  });

  final String id;
  final int? itunesId;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String? artworkUrl;
  final String? resolvedSourceId;
  final int playCount;
  final DateTime? lastPlayedAt;
  final String? localFilePath;
  final bool isPermanentDownload;
  final int cacheSizeBytes;

  Duration get duration => Duration(milliseconds: durationMs);

  bool get hasLocalFile => localFilePath != null && localFilePath!.isNotEmpty;

  Track copyWith({
    String? id,
    int? itunesId,
    String? title,
    String? artist,
    String? album,
    int? durationMs,
    String? artworkUrl,
    String? resolvedSourceId,
    int? playCount,
    DateTime? lastPlayedAt,
    String? localFilePath,
    bool? isPermanentDownload,
    int? cacheSizeBytes,
    bool clearLocalFilePath = false,
  }) {
    return Track(
      id: id ?? this.id,
      itunesId: itunesId ?? this.itunesId,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      resolvedSourceId: resolvedSourceId ?? this.resolvedSourceId,
      playCount: playCount ?? this.playCount,
      lastPlayedAt: lastPlayedAt ?? this.lastPlayedAt,
      localFilePath: clearLocalFilePath
          ? null
          : (localFilePath ?? this.localFilePath),
      isPermanentDownload: isPermanentDownload ?? this.isPermanentDownload,
      cacheSizeBytes: cacheSizeBytes ?? this.cacheSizeBytes,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Track &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            itunesId == other.itunesId &&
            title == other.title &&
            artist == other.artist &&
            album == other.album &&
            durationMs == other.durationMs &&
            artworkUrl == other.artworkUrl &&
            resolvedSourceId == other.resolvedSourceId &&
            playCount == other.playCount &&
            lastPlayedAt == other.lastPlayedAt &&
            localFilePath == other.localFilePath &&
            isPermanentDownload == other.isPermanentDownload &&
            cacheSizeBytes == other.cacheSizeBytes;
  }

  @override
  int get hashCode => Object.hash(
        id,
        itunesId,
        title,
        artist,
        album,
        durationMs,
        artworkUrl,
        resolvedSourceId,
        playCount,
        lastPlayedAt,
        localFilePath,
        isPermanentDownload,
        cacheSizeBytes,
      );
}
