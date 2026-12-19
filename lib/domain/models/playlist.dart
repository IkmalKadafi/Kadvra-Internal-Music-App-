class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    this.description = '',
    required this.createdAt,
    this.trackCount = 0,
  });

  final String id;
  final String name;
  final String description;
  final DateTime createdAt;
  final int trackCount;

  Playlist copyWith({
    String? id,
    String? name,
    String? description,
    DateTime? createdAt,
    int? trackCount,
  }) {
    return Playlist(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      createdAt: createdAt ?? this.createdAt,
      trackCount: trackCount ?? this.trackCount,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Playlist &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            name == other.name &&
            description == other.description &&
            createdAt == other.createdAt &&
            trackCount == other.trackCount;
  }

  @override
  int get hashCode => Object.hash(id, name, description, createdAt, trackCount);
}
