import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:kadvra/domain/models/track.dart';

class LrclibService {
  LrclibService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const Map<String, String> _headers = {
    'Accept': 'application/json',
    'User-Agent': 'Kadvra/1.0 (Android; Personal Music Player)',
  };

  Future<String?> fetchSyncedLyrics(Track track) async {
    final durationSec = (track.durationMs / 1000).round();

    final getUri = Uri.https('lrclib.net', '/api/get', {
      'track_name': track.title,
      'artist_name': track.artist,
      'album_name': track.album,
      'duration': durationSec.toString(),
    });

    final getRes = await _client
        .get(getUri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (getRes.statusCode == 200) {
      final decoded = jsonDecode(getRes.body);
      if (decoded is Map<String, dynamic>) {
        final synced = decoded['syncedLyrics'] as String?;
        if (synced != null && synced.trim().isNotEmpty) {
          return synced;
        }
      }
    }

    // Fallback search selecting the closest duration match.
    final searchUri = Uri.https('lrclib.net', '/api/search', {
      'track_name': track.title,
      'artist_name': track.artist,
    });
    final searchRes = await _client
        .get(searchUri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    if (searchRes.statusCode != 200) return null;

    final list = jsonDecode(searchRes.body);
    if (list is! List) return null;

    final candidates = list.whereType<Map<String, dynamic>>().where((m) {
      final lrc = m['syncedLyrics'];
      return lrc is String && lrc.trim().isNotEmpty;
    }).toList();

    if (candidates.isEmpty) return null;

    candidates.sort((a, b) {
      final dA = ((a['duration'] as num?)?.toDouble() ?? 0) - durationSec;
      final dB = ((b['duration'] as num?)?.toDouble() ?? 0) - durationSec;
      return dA.abs().compareTo(dB.abs());
    });

    final bestDelta =
        (((candidates.first['duration'] as num?)?.toDouble() ?? 0) -
                durationSec)
            .abs();
    if (bestDelta > 15) return null;

    return candidates.first['syncedLyrics'] as String;
  }
}
