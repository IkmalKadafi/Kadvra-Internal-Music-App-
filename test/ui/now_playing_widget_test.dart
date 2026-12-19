import 'dart:async';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/repositories/bilingual_lyrics_repository.dart';
import 'package:kadvra/data/repositories/offline_storage_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/kadvra_audio_handler.dart';
import 'package:kadvra/data/services/stream_resolver_service.dart';
import 'package:kadvra/data/services/version_finder_service.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:kadvra/domain/models/synced_lyrics.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';
import 'package:kadvra/ui/features/player/views/now_playing_screen.dart';

class _TestEngine implements AudioEngine {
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
    _dur.add(const Duration(minutes: 4));
    _pos.add(const Duration(seconds: 20));
    _idx.add(initialIndex);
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

class _TestResolver implements StreamResolver {
  @override
  Future<ResolvedAudioStream> resolveForTrack(Track track) async =>
      ResolvedAudioStream(
        url: 'https://audio.example/a.m4a',
        container: 'm4a',
        bitrateBps: 128000,
        sourceId: 'yt:orig',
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

class _TestOffline implements AutoCacheHook {
  @override
  Future<bool> checkAndAutoCache(String trackId) async => false;
  @override
  Future<String> downloadPermanently(Track track) async =>
      '/Music/Kadvra/song.m4a';
}

class _TestVersions implements VersionLookup {
  @override
  Future<List<AudioVersionCandidate>> findVersions(Track track) async => const [
    AudioVersionCandidate(
      sourceId: 'yt:ac1',
      title: 'Fix You (Acoustic)',
      author: 'Coldplay',
      durationMs: 280000,
      versionType: VersionType.acoustic,
    ),
  ];
}

class _TestLyrics implements LyricsLoader {
  @override
  Future<BilingualLyrics?> loadLyrics(
    Track track, {
    required Future<bool> Function(String sourceLang) confirmModelDownload,
  }) async {
    final ok = await confirmModelDownload('en');
    return BilingualLyrics(
      trackId: track.id,
      originalLrc: '[00:10.00]Lights will guide you home',
      translatedLrc: ok ? '[00:10.00]Cahaya akan menuntunmu pulang' : null,
      sourceLang: 'en',
      originalLines: const [
        LrcLine(
          timestamp: Duration(seconds: 10),
          text: 'Lights will guide you home',
        ),
      ],
      translatedLines: ok
          ? const [
              LrcLine(
                timestamp: Duration(seconds: 10),
                text: 'Cahaya akan menuntunmu pulang',
              ),
            ]
          : const [],
      translationDeclined: !ok,
    );
  }
}

void main() {
  testWidgets(
    'NowPlaying supports Versions, DSP Reset, Loop A-B, and ~30MB Lyrics confirm',
    (WidgetTester tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final trackRepo = TrackRepository(db);
      final vm = PlayerViewModel(
        audioEngine: _TestEngine(),
        trackRepository: trackRepo,
        streamResolver: _TestResolver(),
        offlineHook: _TestOffline(),
        versionLookup: _TestVersions(),
        lyricsLoader: _TestLyrics(),
      );

      const track = Track(
        id: 't1',
        title: 'Fix You',
        artist: 'Coldplay',
        album: 'X&Y',
        durationMs: 240000,
      );
      await vm.playTrack(track, queue: [track]);

      addTearDown(() async {
        vm.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: KadvraTheme.buildTheme(),
          home: NowPlayingScreen(viewModel: vm),
        ),
      );
      await tester.pumpAndSettle();

      // Verify mockup elements: Tempo/Pitch pills, inline lyrics card, and Save Open File
      expect(find.text('Tempo: 1.00x'), findsOneWidget);
      expect(find.text('Pitch: 0st'), findsOneWidget);
      expect(find.textContaining('LYRICS ('), findsOneWidget);
      expect(find.textContaining('Save Open File'), findsOneWidget);

      // Set Loop A & Clear
      expect(find.text('Set A'), findsOneWidget);
      await tester.tap(find.text('Set A'));
      await tester.pump();
      expect(vm.abLoop.pointA, isNotNull);

      // Open Versions sheet and pick Acoustic
      await tester.tap(find.text('Versions'));
      await tester.pumpAndSettle();
      expect(find.text('Fix You (Acoustic)'), findsOneWidget);
      await tester.tap(find.text('Fix You (Acoustic)'));
      await tester.pumpAndSettle();
      expect(vm.activeVersion?.versionType, VersionType.acoustic);

      // Open DSP sheet, adjust pitch/tempo, reset
      await tester.tap(find.text('DSP'));
      await tester.pumpAndSettle();
      expect(find.text('Tempo & Pitch'), findsOneWidget);
      await vm.setTempo(1.25);
      await vm.setPitchSemitones(3);
      await tester.pump();
      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(vm.dspSettings.isFlat, isTrue);
      Navigator.of(tester.element(find.text('Tempo & Pitch'))).pop();
      await tester.pumpAndSettle();

      // Open Lyrics sheet -> confirm ~30MB translation download dialog
      await tester.tap(find.text('Lyrics'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(find.textContaining('30 MB'), findsOneWidget);
      await tester.tap(find.text('Unduh & Terjemahkan'));
      await tester.pumpAndSettle();
      expect(find.text('Lights will guide you home'), findsWidgets);
      expect(find.text('Cahaya akan menuntunmu pulang'), findsWidgets);
    },
  );
}
