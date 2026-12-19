import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kadvra/data/services/itunes_catalog_service.dart';

void main() {
  group('ItunesCatalogService', () {
    test(
      'encodes query, parses tracks, and upgrades artwork to 600x600bb.jpg',
      () async {
        Uri? capturedUri;
        final client = MockClient((request) async {
          capturedUri = request.url;
          return http.Response(
            jsonEncode({
              'resultCount': 1,
              'results': [
                {
                  'trackId': 1440857781,
                  'trackName': 'Bohemian Rhapsody',
                  'artistName': 'Queen',
                  'collectionName': 'A Night at the Opera',
                  'trackTimeMillis': 354947,
                  'artworkUrl100':
                      'https://is1-ssl.mzstatic.com/image/thumb/Music115/100x100bb.jpg',
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        });

        final service = ItunesCatalogService(client: client);
        final results = await service.searchTracks('Bohemian Rhapsody Queen');

        expect(capturedUri?.host, 'itunes.apple.com');
        expect(capturedUri?.path, '/search');
        expect(capturedUri?.queryParameters['term'], 'Bohemian Rhapsody Queen');
        expect(capturedUri?.queryParameters['entity'], 'song');

        expect(results, hasLength(1));
        final track = results.single;
        expect(track.id, 'itunes:1440857781');
        expect(track.itunesId, 1440857781);
        expect(track.title, 'Bohemian Rhapsody');
        expect(track.artist, 'Queen');
        expect(track.album, 'A Night at the Opera');
        expect(track.durationMs, 354947);
        expect(
          track.artworkUrl,
          'https://is1-ssl.mzstatic.com/image/thumb/Music115/600x600bb.jpg',
        );
      },
    );

    test('throws ItunesApiException on non-200 HTTP response', () async {
      final client = MockClient((_) async => http.Response('rate limit', 429));
      final service = ItunesCatalogService(client: client);

      expect(
        () => service.searchTracks('test'),
        throwsA(isA<ItunesApiException>()),
      );
    });
  });
}
