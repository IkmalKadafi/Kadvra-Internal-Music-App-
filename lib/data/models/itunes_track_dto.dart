import 'package:kadvra/domain/models/track.dart';

class ItunesTrackDto {
  const ItunesTrackDto({
    required this.trackId,
    required this.trackName,
    required this.artistName,
    required this.collectionName,
    required this.trackTimeMillis,
    this.artworkUrl100,
  });

  final int trackId;
  final String trackName;
  final String artistName;
  final String collectionName;
  final int trackTimeMillis;
  final String? artworkUrl100;

  factory ItunesTrackDto.fromJson(Map<String, dynamic> json) {
    return ItunesTrackDto(
      trackId: (json['trackId'] as num?)?.toInt() ?? 0,
      trackName: (json['trackName'] as String?)?.trim() ?? '',
      artistName: (json['artistName'] as String?)?.trim() ?? '',
      collectionName: (json['collectionName'] as String?)?.trim() ?? '',
      trackTimeMillis: (json['trackTimeMillis'] as num?)?.toInt() ?? 0,
      artworkUrl100: json['artworkUrl100'] as String?,
    );
  }

  static String? upgradeArtworkUrl(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    return raw.replaceAll(
      RegExp(r'\d+x\d+bb\.(jpg|jpeg|png)$'),
      '600x600bb.jpg',
    );
  }

  Track toDomain() {
    return Track(
      id: 'itunes:$trackId',
      itunesId: trackId,
      title: trackName,
      artist: artistName,
      album: collectionName,
      durationMs: trackTimeMillis,
      artworkUrl: upgradeArtworkUrl(artworkUrl100),
    );
  }
}
