import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:kadvra/data/repositories/bilingual_lyrics_repository.dart';
import 'package:kadvra/data/repositories/offline_storage_repository.dart';
import 'package:kadvra/data/repositories/track_repository.dart';
import 'package:kadvra/data/services/kadvra_audio_handler.dart';
import 'package:kadvra/data/services/stream_resolver_service.dart';
import 'package:kadvra/data/services/version_finder_service.dart';
import 'package:kadvra/domain/controllers/ab_loop_controller.dart';
import 'package:kadvra/domain/models/audio_version_candidate.dart';
import 'package:kadvra/domain/models/dsp_settings.dart';
import 'package:kadvra/domain/models/synced_lyrics.dart';
import 'package:kadvra/domain/models/track.dart';

class PlayerViewModel extends ChangeNotifier {
  PlayerViewModel({
    required AudioEngine audioEngine,
    required TrackRepository trackRepository,
    required StreamResolver streamResolver,
    required AutoCacheHook offlineHook,
    required VersionLookup versionLookup,
    required LyricsLoader lyricsLoader,
  }) : _audioEngine = audioEngine,
       _trackRepository = trackRepository,
       _streamResolver = streamResolver,
       _offlineHook = offlineHook,
       _versionLookup = versionLookup,
       _lyricsLoader = lyricsLoader {
    abLoop = AbLoopController(
      positionStream: _audioEngine.positionStream,
      onSeek: (target) => _audioEngine.seek(target),
    );
    _subs.add(
      _audioEngine.positionStream.listen((pos) {
        _position = pos;
        notifyListeners();
      }),
    );
    _subs.add(
      _audioEngine.durationStream.listen((dur) {
        _duration = dur;
        notifyListeners();
      }),
    );
    _subs.add(
      _audioEngine.playingStream.listen((playing) {
        _isPlaying = playing;
        notifyListeners();
      }),
    );
    _subs.add(
      _audioEngine.currentIndexStream.listen((engineIdx) {
        if (engineIdx == null ||
            engineIdx < 0 ||
            engineIdx >= _loadedQueueIndices.length) {
          return;
        }
        final mappedIdx = _loadedQueueIndices[engineIdx];
        if (mappedIdx >= 0 &&
            mappedIdx < _queue.length &&
            mappedIdx != _currentIndex) {
          _currentIndex = mappedIdx;
          abLoop.clearLoop();
          _versions = const [];
          _activeVersion = null;
          _lyrics = null;
          notifyListeners();
        }
      }),
    );
    _subs.add(
      _audioEngine.completedStream.listen((_) {
        if (_isLoading || _queue.isEmpty) return;
        if (_repeatMode == KadvraRepeatMode.one) {
          unawaited(seek(Duration.zero).then((_) => _audioEngine.play()));
        } else if (_currentIndex + 1 < _queue.length) {
          unawaited(skipToNext());
        } else if (_repeatMode == KadvraRepeatMode.all) {
          unawaited(playTrack(_queue.first, queue: _queue));
        }
      }),
    );
  }

  final AudioEngine _audioEngine;
  final TrackRepository _trackRepository;
  final StreamResolver _streamResolver;
  final AutoCacheHook _offlineHook;
  final VersionLookup _versionLookup;
  final LyricsLoader _lyricsLoader;
  final List<StreamSubscription<Object?>> _subs = [];

  late final AbLoopController abLoop;

  int _playRequestId = 0;
  List<int> _loadedQueueIndices = const [];

  List<Track> _queue = const [];
  List<Track> get queue => List.unmodifiable(_queue);

  int _currentIndex = 0;
  int get currentIndex => _currentIndex;

  Track? get currentTrack =>
      _queue.isNotEmpty && _currentIndex >= 0 && _currentIndex < _queue.length
      ? _queue[_currentIndex]
      : null;

  bool _isPlaying = false;
  bool get isPlaying => _isPlaying;

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  bool _isDownloading = false;
  bool get isDownloading => _isDownloading;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  Duration _position = Duration.zero;
  Duration get position => _position;

  Duration _duration = Duration.zero;
  Duration get duration => _duration;

  bool _shuffleEnabled = false;
  bool get shuffleEnabled => _shuffleEnabled;

  KadvraRepeatMode _repeatMode = KadvraRepeatMode.off;
  KadvraRepeatMode get repeatMode => _repeatMode;

  DspSettings _dspSettings = DspSettings.flat;
  DspSettings get dspSettings => _dspSettings;

  List<AudioVersionCandidate> _versions = const [];
  List<AudioVersionCandidate> get versions => List.unmodifiable(_versions);

  bool _isLoadingVersions = false;
  bool get isLoadingVersions => _isLoadingVersions;

  AudioVersionCandidate? _activeVersion;
  AudioVersionCandidate? get activeVersion => _activeVersion;

  BilingualLyrics? _lyrics;
  BilingualLyrics? get lyrics => _lyrics;

  bool _isLoadingLyrics = false;
  bool get isLoadingLyrics => _isLoadingLyrics;

  static bool _isLocalPlayable(String? path) {
    if (path == null || path.isEmpty) return false;
    if (path.startsWith('content://')) return true;
    return File(path).existsSync();
  }

  Future<AudioQueueEntry> _resolveEntry(Track track) async {
    final localPath = track.localFilePath;
    if (_isLocalPlayable(localPath)) {
      return AudioQueueEntry(track: track, uri: localPath!, isLocalFile: true);
    }

    final resolved = track.resolvedSourceId != null
        ? await _streamResolver.resolveBySourceId(track.resolvedSourceId!)
        : await _streamResolver.resolveForTrack(track);
    return AudioQueueEntry(track: track, uri: resolved.url, isLocalFile: false);
  }

  Future<void> playTrack(Track track, {List<Track>? queue}) async {
    final reqId = ++_playRequestId;
    _isLoading = true;
    _errorMessage = null;
    abLoop.clearLoop();
    _versions = const [];
    _activeVersion = null;
    _lyrics = null;
    notifyListeners();

    try {
      await _trackRepository.upsertTrack(track);
      final persisted = await _trackRepository.getTrackById(track.id) ?? track;
      if (reqId != _playRequestId) return;

      final activeTrack = persisted.hasLocalFile
          ? persisted
          : track.copyWith(
              playCount: persisted.playCount,
              resolvedSourceId:
                  persisted.resolvedSourceId ?? track.resolvedSourceId,
            );

      final nextQueue = queue != null && queue.isNotEmpty
          ? List<Track>.of(queue)
          : <Track>[activeTrack];

      var idx = nextQueue.indexWhere((t) => t.id == activeTrack.id);
      if (idx == -1) {
        nextQueue.insert(0, activeTrack);
        idx = 0;
      } else {
        nextQueue[idx] = activeTrack;
      }

      final activeEntry = await _resolveEntry(activeTrack);
      if (reqId != _playRequestId) return;

      _queue = nextQueue;
      _currentIndex = idx;
      _duration = activeTrack.duration;

      // Load only genuinely local/resolved tracks into the audio engine so
      // un-cached siblings never inherit the active track's URI.
      final entries = <AudioQueueEntry>[];
      final indexMap = <int>[];
      for (var i = 0; i < _queue.length; i++) {
        if (i == idx) {
          entries.add(activeEntry);
          indexMap.add(i);
        } else {
          final other = _queue[i];
          if (_isLocalPlayable(other.localFilePath)) {
            entries.add(
              AudioQueueEntry(
                track: other,
                uri: other.localFilePath!,
                isLocalFile: true,
              ),
            );
            indexMap.add(i);
          }
        }
      }

      _loadedQueueIndices = indexMap;
      final engineInitialIdx = indexMap.indexOf(idx);

      await _audioEngine.loadQueue(
        entries,
        initialIndex: engineInitialIdx >= 0 ? engineInitialIdx : 0,
      );
      if (reqId != _playRequestId) return;
      await _trackRepository.recordPlay(activeTrack.id);
      unawaited(_offlineHook.checkAndAutoCache(activeTrack.id));
    } catch (e) {
      if (reqId == _playRequestId) {
        _errorMessage = e.toString();
      }
    } finally {
      if (reqId == _playRequestId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> togglePlayPause() async {
    if (_isPlaying) {
      await _audioEngine.pause();
    } else {
      await _audioEngine.play();
    }
  }

  Future<void> seek(Duration position) async {
    await _audioEngine.seek(position);
  }

  Future<void> skipToNext() async {
    if (_queue.isEmpty) return;
    if (_currentIndex + 1 < _queue.length) {
      await playTrack(_queue[_currentIndex + 1], queue: _queue);
    } else if (_repeatMode == KadvraRepeatMode.all) {
      await playTrack(_queue.first, queue: _queue);
    }
  }

  Future<void> skipToPrevious() async {
    if (_queue.isEmpty) return;
    if (_position > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    if (_currentIndex > 0) {
      await playTrack(_queue[_currentIndex - 1], queue: _queue);
    } else {
      await seek(Duration.zero);
    }
  }

  void addToQueue(Track track) {
    _queue = [..._queue, track];
    notifyListeners();
  }

  void removeFromQueue(int index) {
    if (index < 0 || index >= _queue.length) return;
    final activeId = currentTrack?.id;
    final mutable = List<Track>.of(_queue)..removeAt(index);
    _queue = mutable;
    if (activeId != null) {
      final found = _queue.indexWhere((t) => t.id == activeId);
      if (found != -1) {
        _currentIndex = found;
      } else if (_queue.isNotEmpty) {
        _currentIndex = _currentIndex.clamp(0, _queue.length - 1);
      }
    }
    notifyListeners();
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _queue.length ||
        newIndex < 0 ||
        newIndex >= _queue.length) {
      return;
    }
    final activeId = currentTrack?.id;
    final mutable = List<Track>.of(_queue);
    final moved = mutable.removeAt(oldIndex);
    mutable.insert(newIndex, moved);
    _queue = mutable;
    if (activeId != null) {
      final found = _queue.indexWhere((t) => t.id == activeId);
      if (found != -1) _currentIndex = found;
    }
    final oldEngineIdx = _loadedQueueIndices.indexOf(oldIndex);
    final newEngineIdx = _loadedQueueIndices.indexOf(newIndex);
    if (oldEngineIdx != -1 && newEngineIdx != -1) {
      unawaited(_audioEngine.moveQueueItem(oldEngineIdx, newEngineIdx));
    }
    notifyListeners();
  }

  Future<void> toggleShuffle() async {
    _shuffleEnabled = !_shuffleEnabled;
    await _audioEngine.setShuffleMode(_shuffleEnabled);
    notifyListeners();
  }

  Future<void> cycleRepeatMode() async {
    _repeatMode = switch (_repeatMode) {
      KadvraRepeatMode.off => KadvraRepeatMode.all,
      KadvraRepeatMode.all => KadvraRepeatMode.one,
      KadvraRepeatMode.one => KadvraRepeatMode.off,
    };
    await _audioEngine.setRepeatMode(_repeatMode);
    notifyListeners();
  }

  Future<void> setTempo(double tempo) async {
    _dspSettings = _dspSettings.copyWith(tempo: tempo);
    await _audioEngine.setSpeed(_dspSettings.tempo);
    notifyListeners();
  }

  Future<void> setPitchSemitones(int semitones) async {
    _dspSettings = _dspSettings.copyWith(pitchSemitones: semitones);
    await _audioEngine.setPitch(_dspSettings.pitchFactor);
    notifyListeners();
  }

  Future<void> resetDsp() async {
    _dspSettings = DspSettings.flat;
    await _audioEngine.setSpeed(1.0);
    await _audioEngine.setPitch(1.0);
    notifyListeners();
  }

  void setLoopA() {
    abLoop.setA(_position);
    notifyListeners();
  }

  bool setLoopB() {
    final ok = abLoop.setB(_position);
    notifyListeners();
    return ok;
  }

  void clearLoop() {
    abLoop.clearLoop();
    notifyListeners();
  }

  Future<void> loadVersionsForCurrentTrack() async {
    final track = currentTrack;
    if (track == null) return;
    final targetId = track.id;
    _isLoadingVersions = true;
    notifyListeners();
    try {
      final fetched = await _versionLookup.findVersions(track);
      if (currentTrack?.id == targetId) {
        _versions = fetched;
      }
    } finally {
      _isLoadingVersions = false;
      notifyListeners();
    }
  }

  Future<void> switchToVersion(AudioVersionCandidate candidate) async {
    final track = currentTrack;
    if (track == null) return;
    final reqId = ++_playRequestId;
    final targetIdx = _currentIndex;

    _isLoading = true;
    _errorMessage = null;
    abLoop.clearLoop();
    _lyrics = null;
    notifyListeners();

    try {
      final stream = await _streamResolver.resolveBySourceId(
        candidate.sourceId,
      );
      if (reqId != _playRequestId) return;

      final updatedTrack = track.copyWith(
        resolvedSourceId: candidate.sourceId,
        durationMs: candidate.durationMs,
      );
      _loadedQueueIndices = [targetIdx];
      await _audioEngine.loadQueue([
        AudioQueueEntry(
          track: updatedTrack,
          uri: stream.url,
          isLocalFile: false,
        ),
      ], initialIndex: 0);
      if (reqId != _playRequestId) return;
      _activeVersion = candidate;
      _duration = candidate.duration;
    } catch (e) {
      if (reqId == _playRequestId) {
        _errorMessage = e.toString();
      }
    } finally {
      if (reqId == _playRequestId) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<String?> downloadCurrentTrackPermanently() async {
    final track = currentTrack;
    if (track == null || _isDownloading) return null;
    _isDownloading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final saved = await _offlineHook.downloadPermanently(track);
      final idx = _queue.indexWhere((t) => t.id == track.id);
      if (idx != -1) {
        final updated = _queue[idx].copyWith(
          localFilePath: saved,
          isPermanentDownload: true,
        );
        final mutable = List<Track>.of(_queue);
        mutable[idx] = updated;
        _queue = mutable;
      }
      return saved;
    } catch (e) {
      _errorMessage = e.toString();
      return null;
    } finally {
      _isDownloading = false;
      notifyListeners();
    }
  }

  Future<void> loadLyricsForCurrentTrack({
    required Future<bool> Function(String sourceLang) confirmModelDownload,
  }) async {
    final track = currentTrack;
    if (track == null) return;
    final targetId = track.id;
    _isLoadingLyrics = true;
    notifyListeners();
    try {
      final loaded = await _lyricsLoader.loadLyrics(
        track,
        confirmModelDownload: confirmModelDownload,
      );
      if (currentTrack?.id == targetId) {
        _lyrics = loaded;
      }
    } catch (e) {
      if (currentTrack?.id == targetId) {
        _errorMessage = e.toString();
      }
    } finally {
      _isLoadingLyrics = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    unawaited(abLoop.dispose());
    super.dispose();
  }
}
