import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kadvra/data/services/lrc_parser.dart';
import 'package:kadvra/data/services/lrclib_service.dart';
import 'package:kadvra/domain/models/synced_lyrics.dart';
import 'package:kadvra/domain/models/track.dart';

void main() {
  group('LrcParser', () {
    test(
      'parses mm:ss.xx, mm:ss.xxx, multi-timestamps, and locates active index',
      () {
        const raw = '''
[ar:Test]
[00:10.50]First line
[00:15.250][00:45.000]Chorus line
[00:25.00]Second line
''';

        final lines = LrcParser.parse(raw);
        expect(lines.map((l) => l.text).toList(), [
          'First line',
          'Chorus line',
          'Second line',
          'Chorus line',
        ]);
        expect(
          lines.first.timestamp,
          const Duration(seconds: 10, milliseconds: 500),
        );
        expect(
          lines[1].timestamp,
          const Duration(seconds: 15, milliseconds: 250),
        );
        expect(lines[3].timestamp, const Duration(seconds: 45));

        expect(
          LrcParser.findActiveIndex(lines, const Duration(seconds: 5)),
          -1,
        );
        expect(
          LrcParser.findActiveIndex(lines, const Duration(seconds: 12)),
          0,
        );
        expect(
          LrcParser.findActiveIndex(lines, const Duration(seconds: 16)),
          1,
        );
        expect(
          LrcParser.findActiveIndex(lines, const Duration(seconds: 50)),
          3,
        );

        final formatted = LrcParser.format(const [
          LrcLine(
            timestamp: Duration(minutes: 1, seconds: 2, milliseconds: 340),
            text: 'Test',
          ),
        ]);
        expect(formatted, '[01:02.34]Test');
      },
    );
  });

  group('LrclibService', () {
    test(
      'queries lrclib.net with track metadata and duration seconds',
      () async {
        Uri? captured;
        final client = MockClient((req) async {
          captured = req.url;
          return http.Response(
            jsonEncode({'syncedLyrics': '[00:05.00]Line A\n[00:10.00]Line B'}),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        final service = LrclibService(client: client);
        const track = Track(
          id: 't1',
          title: 'Yellow',
          artist: 'Coldplay',
          album: 'Parachutes',
          durationMs: 266000,
        );

        final lrc = await service.fetchSyncedLyrics(track);
        expect(captured?.host, 'lrclib.net');
        expect(captured?.path, '/api/get');
        expect(captured?.queryParameters['track_name'], 'Yellow');
        expect(captured?.queryParameters['artist_name'], 'Coldplay');
        expect(captured?.queryParameters['duration'], '266');
        expect(lrc, contains('[00:05.00]Line A'));
      },
    );

    test(
      'falls back to /api/search picking closest duration match when /api/get returns 404',
      () async {
        final client = MockClient((req) async {
          if (req.url.path == '/api/get') {
            return http.Response('not found', 404);
          }
          return http.Response(
            jsonEncode([
              {'duration': 400, 'syncedLyrics': '[00:01.00]Wrong version'},
              {'duration': 265, 'syncedLyrics': '[00:01.00]Matched version'},
            ]),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        final service = LrclibService(client: client);
        const track = Track(
          id: 't1',
          title: 'Yellow',
          artist: 'Coldplay',
          album: 'Parachutes',
          durationMs: 266000,
        );

        final lrc = await service.fetchSyncedLyrics(track);
        expect(lrc, '[00:01.00]Matched version');
      },
    );
  });
}
