import 'dart:async';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kadvra/data/database/app_database.dart';
import 'package:kadvra/data/repositories/bilingual_lyrics_repository.dart';
import 'package:kadvra/data/repositories/offline_storage_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/kadvra_audio_handler.dart';
import 'package:kadvra/data/services/stream_resolver_service.dart';
import 'package:kadvra/data/services/version_finder_service.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:kadvra/domain/models/dsp_settings.dart';
import 'package:kadvra/domain/models/synced_lyrics.dart';
import 'package:kadvra/domain/models/track.dart';
import 'package:kadvra/ui/features/player/view_models/player_view_model.dart';

class _FakeAudioEngine implements AudioEngine {
  final _posController = StreamController<Duration>.broadcast();
  final _durController = StreamController<Duration>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _indexController = StreamController<int?>.broadcast();
  final _completedController = StreamController<void>.broadcast();

  void emitCompleted() => _completedController.add(null);

  final List<AudioQueueEntry> loadedEntries = [];
  int? lastInitialIndex;
  Duration? lastSeek;
  double lastSpeed = 1.0;
  double lastPitch = 1.0;
  bool lastShuffle = false;
  KadvraRepeatMode lastRepeat = KadvraRepeatMode.off;
  bool playing = false;

  @override
  Stream<Duration> get positionStream => _posController.stream;
  @override
  Stream<Duration> get durationStream => _durController.stream;
  @override
  Stream<bool> get playingStream => _playingController.stream;
  @override
  Stream<int?> get currentIndexStream => _indexController.stream;
  @override
  Stream<void> get completedStream => _completedController.stream;

  @override
  Future<void> loadQueue(
    List<AudioQueueEntry> entries, {
    int initialIndex = 0,
    Duration initialPosition = Duration.zero,
  }) async {
    loadedEntries
      ..clear()
      ..addAll(entries);
    lastInitialIndex = initialIndex;
    lastSeek = initialPosition;
    playing = true;
    _playingController.add(true);
    _indexController.add(initialIndex);
  }

  @override
  Future<void> play() async {
    playing = true;
    _playingController.add(true);
  }

  @override
  Future<void> pause() async {
    playing = false;
    _playingController.add(false);
  }

  @override
  Future<void> seek(Duration position) async {
    lastSeek = position;
    _posController.add(position);
  }

  @override
  Future<void> skipToNext() async {}
  @override
  Future<void> skipToPrevious() async {}
  @override
  Future<void> setSpeed(double speed) async => lastSpeed = speed;
  @override
  Future<void> setPitch(double pitch) async => lastPitch = pitch;
  @override
  Future<void> setShuffleMode(bool enabled) async => lastShuffle = enabled;
  @override
  Future<void> setRepeatMode(KadvraRepeatMode mode) async => lastRepeat = mode;
  @override
  Future<void> moveQueueItem(int oldIndex, int newIndex) async {}
  @override
  Future<void> dispose() async {
    await _posController.close();
    await _durController.close();
    await _playingController.close();
    await _indexController.close();
    await _completedController.close();
  }
}

class _FakeResolver implements StreamResolver {
  int resolveTrackCalls = 0;
  int resolveByIdCalls = 0;
  String? lastSourceId;

  @override
  Future<ResolvedAudioStream> resolveForTrack(Track track) async {
    resolveTrackCalls++;
    return ResolvedAudioStream(
      url: 'https://stream.example/${track.id}.m4a',
      container: 'm4a',
      bitrateBps: 128000,
      sourceId: 'yt:${track.id}',
      provider: 'youtube_explode',
      durationMs: track.durationMs,
    );
  }

  @override
  Future<ResolvedAudioStream> resolveBySourceId(String sourceId) async {
    resolveByIdCalls++;
    lastSourceId = sourceId;
    return ResolvedAudioStream(
      url: 'https://stream.example/$sourceId.m4a',
      container: 'm4a',
      bitrateBps: 128000,
      sourceId: sourceId,
      provider: 'youtube_explode',
    );
  }
}

class _FakeOfflineHook implements AutoCacheHook {
  final List<String> checkedTrackIds = [];
  @override
  Future<bool> checkAndAutoCache(String trackId) async {
    checkedTrackIds.add(trackId);
    return false;
  }

  @override
  Future<String> downloadPermanently(Track track) async =>
      '/Music/Kadvra/${track.title}.m4a';
}

class _FakeVersionFinder implements VersionLookup {
  @override
  Future<List<AudioVersionCandidate>> findVersions(Track track) async => const [
    AudioVersionCandidate(
      sourceId: 'yt:live99',
      title: 'Song (Live)',
      author: 'Artist',
      durationMs: 210000,
      versionType: VersionType.live,
    ),
  ];
}

class _FakeLyricsLoader implements LyricsLoader {
  @override
  Future<BilingualLyrics?> loadLyrics(
    Track track, {
    required Future<bool> Function(String sourceLang) confirmModelDownload,
  }) async => null;
}

void main() {
  late AppDatabase db;
  late TrackRepository trackRepo;
  late _FakeAudioEngine engine;
  late _FakeResolver resolver;
  late _FakeOfflineHook offlineHook;
  late PlayerViewModel vm;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    trackRepo = TrackRepository(db);
    engine = _FakeAudioEngine();
    resolver = _FakeResolver();
    offlineHook = _FakeOfflineHook();

    vm = PlayerViewModel(
      audioEngine: engine,
      trackRepository: trackRepo,
      streamResolver: resolver,
      offlineHook: offlineHook,
      versionLookup: _FakeVersionFinder(),
      lyricsLoader: _FakeLyricsLoader(),
    );
  });

  tearDown(() async {
    vm.dispose();
    await db.close();
  });

  const t1 = Track(
    id: 't1',
    title: 'Alpha',
    artist: 'A',
    album: 'Alb',
    durationMs: 180000,
  );
  const t2 = Track(
    id: 't2',
    title: 'Beta',
    artist: 'B',
    album: 'Alb',
    durationMs: 200000,
  );

  test(
    'plays local file directly offline without calling StreamResolver',
    () async {
      final tmp = await File(
        '${Directory.systemTemp.path}/kadvra_local_test.m4a',
      ).create();
      addTearDown(() async {
        if (tmp.existsSync()) await tmp.delete();
      });
      final offlineTrack = t1.copyWith(
        localFilePath: tmp.path,
        isPermanentDownload: true,
      );

      await vm.playTrack(offlineTrack, queue: [offlineTrack, t2]);

      expect(resolver.resolveTrackCalls, 0);
      expect(engine.loadedEntries.first.isLocalFile, isTrue);
      expect(engine.loadedEntries.first.uri, tmp.path);
      expect(offlineHook.checkedTrackIds, ['t1']);
      expect((await trackRepo.getTrackById('t1'))!.playCount, 1);
    },
  );

  test('manages queue reorder, shuffle, and repeat cycle', () async {
    await vm.playTrack(t1, queue: [t1, t2]);

    vm.reorderQueue(1, 0);
    expect(vm.queue.map((t) => t.id).toList(), ['t2', 't1']);

    await vm.toggleShuffle();
    expect(vm.shuffleEnabled, isTrue);
    expect(engine.lastShuffle, isTrue);

    await vm.cycleRepeatMode();
    expect(vm.repeatMode, KadvraRepeatMode.all);
    await vm.cycleRepeatMode();
    expect(vm.repeatMode, KadvraRepeatMode.one);
    await vm.cycleRepeatMode();
    expect(vm.repeatMode, KadvraRepeatMode.off);
  });

  test(
    'applies DSP tempo (0.75-1.50 step 0.05) and pitch (-6..+6 semitones) with reset',
    () async {
      await vm.setTempo(1.23); // snaps to 1.25
      expect(vm.dspSettings.tempo, 1.25);
      expect(engine.lastSpeed, 1.25);

      await vm.setTempo(2.0); // clamps to 1.50
      expect(vm.dspSettings.tempo, 1.50);

      await vm.setPitchSemitones(9); // clamps to +6
      expect(vm.dspSettings.pitchSemitones, 6);
      expect(
        engine.lastPitch,
        closeTo(DspSettings(pitchSemitones: 6).pitchFactor, 0.0001),
      );

      await vm.resetDsp();
      expect(vm.dspSettings, DspSettings.flat);
      expect(engine.lastSpeed, 1.0);
      expect(engine.lastPitch, 1.0);
    },
  );

  test(
    'switches active version candidate seamlessly via resolveBySourceId',
    () async {
      await vm.playTrack(t1, queue: [t1]);
      await vm.loadVersionsForCurrentTrack();
      expect(vm.versions, hasLength(1));

      await vm.switchToVersion(vm.versions.single);
      expect(resolver.resolveByIdCalls, 1);
      expect(resolver.lastSourceId, 'yt:live99');
      expect(vm.activeVersion?.versionType, VersionType.live);
    },
  );

  test('does not copy current track URI onto un-cached queue tracks', () async {
    final tmp = await File(
      '${Directory.systemTemp.path}/kadvra_q_reg.m4a',
    ).create();
    addTearDown(() async {
      if (tmp.existsSync()) await tmp.delete();
    });
    final offlineTrack = t1.copyWith(
      localFilePath: tmp.path,
      isPermanentDownload: true,
    );

    await vm.playTrack(offlineTrack, queue: [offlineTrack, t2]);

    expect(engine.loadedEntries, hasLength(1));
    expect(engine.loadedEntries.single.track.id, 't1');
    expect(vm.queue.map((t) => t.id).toList(), ['t1', 't2']);
  });

  test('recognizes Android content:// URI as offline local playback', () async {
    final contentTrack = t1.copyWith(
      localFilePath: 'content://media/external/audio/media/42',
      isPermanentDownload: true,
    );

    await vm.playTrack(contentTrack, queue: [contentTrack]);

    expect(resolver.resolveTrackCalls, 0);
    expect(engine.loadedEntries.single.isLocalFile, isTrue);
    expect(
      engine.loadedEntries.single.uri,
      'content://media/external/audio/media/42',
    );
  });

  test(
    'switchToVersion on queue index > 0 preserves currentIndex and clears loop',
    () async {
      await vm.playTrack(t2, queue: [t1, t2]);
      expect(vm.currentIndex, 1);

      vm.setLoopA();
      await vm.loadVersionsForCurrentTrack();
      await vm.switchToVersion(vm.versions.single);

      expect(vm.currentIndex, 1);
      expect(vm.currentTrack?.id, 't2');
      expect(vm.queue.map((t) => t.id).toList(), ['t1', 't2']);
      expect(vm.abLoop.pointA, isNull);
    },
  );

  test(
    'auto-advances to next un-cached track via JIT resolver when current track completes',
    () async {
      await vm.playTrack(t1, queue: [t1, t2]);
      expect(vm.currentIndex, 0);
      expect(resolver.resolveTrackCalls, 1);

      engine.emitCompleted();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      expect(vm.currentIndex, 1);
      expect(vm.currentTrack?.id, 't2');
      expect(resolver.resolveTrackCalls, 2);
    },
  );
}
