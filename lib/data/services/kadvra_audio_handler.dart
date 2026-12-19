import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:kadvra/domain/models/track.dart';

enum KadvraRepeatMode { off, all, one }

class AudioQueueEntry {
  const AudioQueueEntry({
    required this.track,
    required this.uri,
    required this.isLocalFile,
  });

  final Track track;
  final String uri;
  final bool isLocalFile;
}

abstract class AudioEngine {
  Stream<Duration> get positionStream;
  Stream<Duration> get durationStream;
  Stream<bool> get playingStream;
  Stream<int?> get currentIndexStream;
  Stream<void> get completedStream;

  Future<void> loadQueue(
    List<AudioQueueEntry> entries, {
    int initialIndex = 0,
    Duration initialPosition = Duration.zero,
  });
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> skipToNext();
  Future<void> skipToPrevious();
  Future<void> setSpeed(double speed);
  Future<void> setPitch(double pitch);
  Future<void> setShuffleMode(bool enabled);
  Future<void> setRepeatMode(KadvraRepeatMode mode);
  Future<void> moveQueueItem(int oldIndex, int newIndex);
  Future<void> dispose();
}

/// Android Foreground Service (`mediaPlayback`) handler backed by `just_audio`.
class KadvraAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  KadvraAudioHandler({
    AudioPlayer? player,
    this.onSkipToNext,
    this.onSkipToPrevious,
  }) : _player = player ?? AudioPlayer() {
    unawaited(_configureSession());
    _player.playbackEventStream.map(_transformEvent).pipe(playbackState);
    _player.currentIndexStream.listen((index) {
      final items = queue.value;
      if (index != null && index >= 0 && index < items.length) {
        mediaItem.add(items[index]);
      }
    });
  }

  final AudioPlayer _player;
  Future<void> Function()? onSkipToNext;
  Future<void> Function()? onSkipToPrevious;

  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration> get durationStream =>
      _player.durationStream.where((d) => d != null).cast<Duration>();
  Stream<bool> get playingStream => _player.playingStream;
  Stream<int?> get currentIndexStream => _player.currentIndexStream;
  Stream<void> get completedStream => _player.processingStateStream
      .where((state) => state == ProcessingState.completed)
      .map((_) {});

  Future<void> _configureSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
  }

  MediaItem _toMediaItem(Track track) {
    return MediaItem(
      id: track.id,
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration: track.duration,
      artUri: track.artworkUrl != null ? Uri.tryParse(track.artworkUrl!) : null,
    );
  }

  AudioSource _toAudioSource(AudioQueueEntry entry) {
    final uri = (entry.isLocalFile && !entry.uri.startsWith('content://'))
        ? Uri.file(entry.uri)
        : Uri.parse(entry.uri);
    return AudioSource.uri(uri, tag: _toMediaItem(entry.track));
  }

  PlaybackState _transformEvent(PlaybackEvent event) {
    return PlaybackState(
      controls: [
        MediaControl.skipToPrevious,
        if (_player.playing) MediaControl.pause else MediaControl.play,
        MediaControl.stop,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 3],
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[_player.processingState]!,
      playing: _player.playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: event.currentIndex,
    );
  }

  Future<void> loadQueue(
    List<AudioQueueEntry> entries, {
    int initialIndex = 0,
    Duration initialPosition = Duration.zero,
  }) async {
    final items = entries.map((e) => _toMediaItem(e.track)).toList();
    final sources = entries.map(_toAudioSource).toList();
    queue.add(items);
    if (items.isNotEmpty) {
      final safeIdx = initialIndex.clamp(0, items.length - 1);
      mediaItem.add(items[safeIdx]);
      await _player.setAudioSources(
        sources,
        initialIndex: safeIdx,
        initialPosition: initialPosition,
      );
      await _player.play();
    }
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() =>
      onSkipToNext != null ? onSkipToNext!() : _player.seekToNext();

  @override
  Future<void> skipToPrevious() =>
      onSkipToPrevious != null ? onSkipToPrevious!() : _player.seekToPrevious();

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  Future<void> setPitch(double pitch) => _player.setPitch(pitch);

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    await _player.setShuffleModeEnabled(
      shuffleMode != AudioServiceShuffleMode.none,
    );
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final loopMode = switch (repeatMode) {
      AudioServiceRepeatMode.none => LoopMode.off,
      AudioServiceRepeatMode.one => LoopMode.one,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group => LoopMode.all,
    };
    await _player.setLoopMode(loopMode);
  }

  Future<void> moveQueueItem(int oldIndex, int newIndex) async {
    final items = List<MediaItem>.of(queue.value);
    if (oldIndex < 0 ||
        oldIndex >= items.length ||
        newIndex < 0 ||
        newIndex >= items.length) {
      return;
    }
    await _player.moveAudioSource(oldIndex, newIndex);
    final moved = items.removeAt(oldIndex);
    items.insert(newIndex, moved);
    queue.add(items);
  }

  Future<void> dispose() => _player.dispose();
}

/// Adapts [KadvraAudioHandler] to the domain-facing [AudioEngine] contract.
class KadvraAudioEngine implements AudioEngine {
  KadvraAudioEngine(this._handler);

  final KadvraAudioHandler _handler;

  @override
  Stream<Duration> get positionStream => _handler.positionStream;

  @override
  Stream<Duration> get durationStream => _handler.durationStream;

  @override
  Stream<bool> get playingStream => _handler.playingStream;

  @override
  Stream<int?> get currentIndexStream => _handler.currentIndexStream;

  @override
  Stream<void> get completedStream => _handler.completedStream;

  @override
  Future<void> loadQueue(
    List<AudioQueueEntry> entries, {
    int initialIndex = 0,
    Duration initialPosition = Duration.zero,
  }) => _handler.loadQueue(
    entries,
    initialIndex: initialIndex,
    initialPosition: initialPosition,
  );

  @override
  Future<void> play() => _handler.play();

  @override
  Future<void> pause() => _handler.pause();

  @override
  Future<void> seek(Duration position) => _handler.seek(position);

  @override
  Future<void> skipToNext() => _handler.skipToNext();

  @override
  Future<void> skipToPrevious() => _handler.skipToPrevious();

  @override
  Future<void> setSpeed(double speed) => _handler.setSpeed(speed);

  @override
  Future<void> setPitch(double pitch) => _handler.setPitch(pitch);

  @override
  Future<void> setShuffleMode(bool enabled) => _handler.setShuffleMode(
    enabled ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none,
  );

  @override
  Future<void> setRepeatMode(KadvraRepeatMode mode) {
    final mapped = switch (mode) {
      KadvraRepeatMode.off => AudioServiceRepeatMode.none,
      KadvraRepeatMode.all => AudioServiceRepeatMode.all,
      KadvraRepeatMode.one => AudioServiceRepeatMode.one,
    };
    return _handler.setRepeatMode(mapped);
  }

  @override
  Future<void> moveQueueItem(int oldIndex, int newIndex) =>
      _handler.moveQueueItem(oldIndex, newIndex);

  @override
  Future<void> dispose() => _handler.dispose();
}
