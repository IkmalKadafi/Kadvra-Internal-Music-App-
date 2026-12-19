import 'dart:async';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/app.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/repositories/bilingual_lyrics_repository.dart';
import 'package:kadvra/data/repositories/offline_storage_repository.dart';
import 'package:kadvra/data/repositories/playlist_repository.dart';
import 'package:kadvra/data/repositories/settings_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/itunes_catalog_service.dart';
import 'package:kadvra/data/services/kadvra_audio_handler.dart';
import 'package:kadvra/data/services/playlist_importer_service.dart';
import 'package:kadvra/data/services/stream_resolver_service.dart';
import 'package:kadvra/data/services/version_finder_service.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:kadvra/domain/models/import_progress.dart';
import 'package:kadvra/domain/models/synced_lyrics.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/features/home/view_models/home_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/library_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/playlist_import_view_model.dart';
import 'package:kadvra/ui/features/library/view_models/settings_view_model.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';
import 'package:kadvra/ui/features/search/view_models/search_view_model.dart';

class _StubAudioEngine implements AudioEngine {
  final _pos = StreamController<Duration>.broadcast();
  final _dur = StreamController<Duration>.broadcast();
  final _playing = StreamController<bool>.broadcast();
  final _idx = StreamController<int?>.broadcast();

  @override
  Stream<Duration> get positionStream => _pos.stream;
  @override
  Stream<Duration> get durationStream => _dur.stream;
  @override
  Stream<bool> get playingStream => _playing.stream;
  @override
  Stream<int?> get currentIndexStream => _idx.stream;
  @override
  Stream<void> get completedStream => const Stream<void>.empty();

  @override
  Future<void> loadQueue(
    List<AudioQueueEntry> entries, {
    int initialIndex = 0,
    Duration initialPosition = Duration.zero,
  }) async {
    _playing.add(true);
    _idx.add(initialIndex);
    _dur.add(const Duration(minutes: 3, seconds: 30));
  }

  @override
  Future<void> play() async => _playing.add(true);
  @override
  Future<void> pause() async => _playing.add(false);
  @override
  Future<void> seek(Duration position) async => _pos.add(position);
  @override
  Future<void> skipToNext() async {}
  @override
  Future<void> skipToPrevious() async {}
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> setPitch(double pitch) async {}
  @override
  Future<void> setShuffleMode(bool enabled) async {}
  @override
  Future<void> setRepeatMode(KadvraRepeatMode mode) async {}
  @override
  Future<void> moveQueueItem(int oldIndex, int newIndex) async {}
  @override
  Future<void> dispose() async {
    await _pos.close();
    await _dur.close();
    await _playing.close();
    await _idx.close();
  }
}

class _StubResolver implements StreamResolver {
  @override
  Future<ResolvedAudioStream> resolveForTrack(Track track) async =>
      ResolvedAudioStream(
        url: 'https://audio.example/${track.id}.m4a',
        container: 'm4a',
        bitrateBps: 128000,
        sourceId: 'yt:${track.id}',
        provider: 'youtube_explode',
      );
  @override
  Future<ResolvedAudioStream> resolveBySourceId(String sourceId) async =>
      ResolvedAudioStream(
        url: 'https://audio.example/$sourceId.m4a',
        container: 'm4a',
        bitrateBps: 128000,
        sourceId: sourceId,
        provider: 'youtube_explode',
      );
}

class _StubOffline implements AutoCacheHook {
  @override
  Future<bool> checkAndAutoCache(String trackId) async => false;
  @override
  Future<String> downloadPermanently(Track track) async =>
      '/Music/Kadvra/a.m4a';
}

class _StubVersions implements VersionLookup {
  @override
  Future<List<AudioVersionCandidate>> findVersions(Track track) async =>
      const [];
}

class _StubLyrics implements LyricsLoader {
  @override
  Future<BilingualLyrics?> loadLyrics(
    Track track, {
    required Future<bool> Function(String sourceLang) confirmModelDownload,
  }) async => null;
}

class _StubCatalog implements ItunesCatalog {
  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async =>
      const [
        Track(
          id: 'itunes:1',
          itunesId: 1,
          title: 'Starlight',
          artist: 'Muse',
          album: 'Black Holes',
          durationMs: 240000,
        ),
      ];
}

class _StubImporter implements PlaylistImporter {
  @override
  Future<ImportResultSummary> importFromText({
    required String playlistName,
    required String rawText,
    void Function(PlaylistImportProgress progress)? onProgress,
  }) async => const ImportResultSummary(
    playlistId: 'p1',
    playlistName: 'Test',
    matchedCount: 1,
    failedQueries: [],
  );

  @override
  Future<ImportResultSummary> importFromYouTubeUrl({
    required String playlistUrl,
    String? customName,
    void Function(PlaylistImportProgress progress)? onProgress,
  }) async => const ImportResultSummary(
    playlistId: 'p1',
    playlistName: 'YT',
    matchedCount: 1,
    failedQueries: [],
  );
}

void main() {
  testWidgets(
    'renders 3 tabs, switches cleanly, shows mini-player, and opens Now Playing',
    (WidgetTester tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final trackRepo = TrackRepository(db);
      final playlistRepo = PlaylistRepository(db);
      final settingsRepo = SettingsRepository(db);
      final playerVm = PlayerViewModel(
        audioEngine: _StubAudioEngine(),
        trackRepository: trackRepo,
        streamResolver: _StubResolver(),
        offlineHook: _StubOffline(),
        versionLookup: _StubVersions(),
        lyricsLoader: _StubLyrics(),
      );
      final homeVm = HomeViewModel(trackRepository: trackRepo);
      final searchVm = SearchViewModel(catalog: _StubCatalog());
      final libraryVm = LibraryViewModel(
        playlistRepository: playlistRepo,
        trackRepository: trackRepo,
        settingsRepository: settingsRepo,
      );
      final importVm = PlaylistImportViewModel(importer: _StubImporter());
      final settingsVm = SettingsViewModel(settingsRepository: settingsRepo);

      addTearDown(() async {
        playerVm.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        KadvraApp(
          playerViewModel: playerVm,
          homeViewModel: homeVm,
          searchViewModel: searchVm,
          libraryViewModel: libraryVm,
          importViewModel: importVm,
          settingsViewModel: settingsVm,
        ),
      );
      await tester.pumpAndSettle();

      // 4 bottom navigation destinations matching mockup
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Search'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('KADVRA'), findsOneWidget);
      expect(find.text('QUICK CATEGORIES'), findsOneWidget);

      // Switch to Search tab & check Import / Browse Versions mockup blocks
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(find.text('Import YouTube / Text Playlist'), findsOneWidget);
      expect(find.text('BROWSE VERSIONS'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Starlight');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      final starlightTile = find.descendant(
        of: find.byType(ListTile),
        matching: find.text('Starlight'),
      );
      expect(starlightTile, findsOneWidget);
      await tester.tap(starlightTile);
      await tester.pumpAndSettle();

      // Persistent mini-player appears
      expect(find.byKey(const Key('mini_player_bar')), findsOneWidget);

      // Switch to Library tab -> mockup segments visible & mini-player persists
      await tester.tap(find.text('Library'));
      await tester.pumpAndSettle();
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Offline Only'), findsOneWidget);
      expect(find.text('Playlists'), findsOneWidget);
      expect(find.byKey(const Key('mini_player_bar')), findsOneWidget);

      // Tapping mini-player opens Now Playing
      await tester.tap(
        find
            .descendant(
              of: find.byKey(const Key('mini_player_bar')),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('now_playing_screen')), findsOneWidget);
    },
  );
}
