import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:kadvra/data/models/itunes_track_dto.dart';
import 'package:kadvra/domain/models/track.dart';

class ItunesApiException implements Exception {
  const ItunesApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => 'ItunesApiException($statusCode): $message';
}

abstract class ItunesCatalog {
  Future<List<Track>> searchTracks(String query, {int limit = 20});
}

class ItunesCatalogService implements ItunesCatalog {
  ItunesCatalogService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': trimmed,
      'entity': 'song',
      'media': 'music',
      'limit': limit.toString(),
    });

    final response = await _client
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 10));

    if (response.statusCode != 200) {
      throw ItunesApiException(
        'iTunes Search API request failed',
        statusCode: response.statusCode,
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const ItunesApiException('Unexpected iTunes response format');
    }

    final rawResults = decoded['results'];
    if (rawResults is! List) return const [];

    final tracks = <Track>[];
    for (final item in rawResults) {
      if (item is! Map<String, dynamic>) continue;
      final dto = ItunesTrackDto.fromJson(item);
      if (dto.trackId <= 0 ||
          dto.trackName.isEmpty ||
          dto.trackTimeMillis <= 0) {
        continue;
      }
      tracks.add(dto.toDomain());
    }
    return tracks;
  }
}
