import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:kadvra/data/models/piped_stream_dto.dart';
import 'package:kadvra/data/services/youtube_stream_source.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';

class PipedApiService {
  PipedApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<List<StreamSearchCandidate>> search({
    required String instanceUrl,
    required String query,
    required String userAgent,
  }) async {
    final base = instanceUrl.endsWith('/')
        ? instanceUrl.substring(0, instanceUrl.length - 1)
        : instanceUrl;
    final uri = Uri.parse(
      '$base/search',
    ).replace(queryParameters: {'q': query, 'filter': 'music_songs'});

    final response = await _client
        .get(
          uri,
          headers: {'User-Agent': userAgent, 'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 6));

    if (response.statusCode != 200) {
      throw Exception('Piped search failed (${response.statusCode}) on $base');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid Piped search payload from $base');
    }

    final items = decoded['items'];
    if (items is! List) return const [];

    final out = <StreamSearchCandidate>[];
    for (final raw in items) {
      if (raw is! Map<String, dynamic>) continue;
      final dto = PipedSearchItemDto.fromJson(raw);
      if (dto.videoId.isEmpty || dto.durationSeconds <= 0) continue;
      out.add(
        StreamSearchCandidate(
          videoId: dto.videoId,
          title: dto.title,
          author: dto.uploaderName,
          durationMs: dto.durationSeconds * 1000,
        ),
      );
    }
    return out;
  }

  Future<ResolvedAudioStream> fetchAudioStream({
    required String instanceUrl,
    required String videoId,
    required String userAgent,
  }) async {
    final base = instanceUrl.endsWith('/')
        ? instanceUrl.substring(0, instanceUrl.length - 1)
        : instanceUrl;
    final uri = Uri.parse('$base/streams/$videoId');

    final response = await _client
        .get(
          uri,
          headers: {'User-Agent': userAgent, 'Accept': 'application/json'},
        )
        .timeout(const Duration(seconds: 6));

    if (response.statusCode != 200) {
      throw Exception('Piped streams failed (${response.statusCode}) on $base');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Invalid Piped stream payload from $base');
    }

    final rawAudio = decoded['audioStreams'];
    if (rawAudio is! List || rawAudio.isEmpty) {
      throw Exception('No audioStreams returned by Piped $base for $videoId');
    }

    final streams =
        rawAudio
            .whereType<Map<String, dynamic>>()
            .map(PipedAudioStreamDto.fromJson)
            .where((s) => s.url.isNotEmpty)
            .toList()
          ..sort((a, b) {
            final aM4a = a.container == 'm4a';
            final bM4a = b.container == 'm4a';
            if (aM4a != bM4a) return aM4a ? -1 : 1;
            return b.bitrate.compareTo(a.bitrate);
          });

    if (streams.isEmpty) {
      throw Exception('No playable audio stream URL from Piped $base');
    }

    final best = streams.first;
    final host = Uri.tryParse(base)?.host ?? base;
    final durationSec = (decoded['duration'] as num?)?.toInt();

    return ResolvedAudioStream(
      url: best.url,
      container: best.container,
      bitrateBps: best.bitrate,
      sourceId: 'yt:$videoId',
      provider: 'piped:$host',
      durationMs: durationSec == null ? null : durationSec * 1000,
    );
  }
}
