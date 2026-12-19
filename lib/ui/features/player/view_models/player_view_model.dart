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
  })  : _audioEngine = audioEngine,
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
      _audioEngine.currentIndexStream.listen((idx) {
        if (idx != null && idx >= 0 && idx < _queue.length) {
          _currentIndex = idx;
          notifyListeners();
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

  Future<AudioQueueEntry> _resolveEntry(Track track) async {
    final localPath = track.localFilePath;
    if (localPath != null &&
        localPath.isNotEmpty &&
        File(localPath).existsSync()) {
      return AudioQueueEntry(
        track: track,
        uri: localPath,
        isLocalFile: true,
      );
    }

    final resolved = track.resolvedSourceId != null
        ? await _streamResolver.resolveBySourceId(track.resolvedSourceId!)
        : await _streamResolver.resolveForTrack(track);
    return AudioQueueEntry(
      track: track,
      uri: resolved.url,
      isLocalFile: false,
    );
  }

  Future<void> playTrack(Track track, {List<Track>? queue}) async {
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
      final activeTrack =
          persisted.hasLocalFile ? persisted : track.copyWith(playCount: persisted.playCount);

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

      _queue = nextQueue;
      _currentIndex = idx;
      _duration = activeTrack.duration;

      final entry = await _resolveEntry(activeTrack);
      final entries = <AudioQueueEntry>[];
      for (var i = 0; i < _queue.length; i++) {
        if (i == idx) {
          entries.add(entry);
        } else {
          final other = _queue[i];
          if (other.hasLocalFile && File(other.localFilePath!).existsSync()) {
            entries.add(AudioQueueEntry(
              track: other,
              uri: other.localFilePath!,
              isLocalFile: true,
            ));
          } else {
            entries.add(AudioQueueEntry(
              track: other,
              uri: entry.uri,
              isLocalFile: entry.isLocalFile,
            ));
          }
        }
      }

      await _audioEngine.loadQueue(entries, initialIndex: idx);
      await _trackRepository.recordPlay(activeTrack.id);
      unawaited(_offlineHook.checkAndAutoCache(activeTrack.id));
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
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
    final mutable = List<Track>.of(_queue)..removeAt(index);
    _queue = mutable;
    if (_currentIndex >= _queue.length && _queue.isNotEmpty) {
      _currentIndex = _queue.length - 1;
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
    unawaited(_audioEngine.moveQueueItem(oldIndex, newIndex));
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
    _isLoadingVersions = true;
    notifyListeners();
    try {
      _versions = await _versionLookup.findVersions(track);
    } finally {
      _isLoadingVersions = false;
      notifyListeners();
    }
  }

  Future<void> switchToVersion(AudioVersionCandidate candidate) async {
    final track = currentTrack;
    if (track == null) return;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final stream = await _streamResolver.resolveBySourceId(candidate.sourceId);
      final updatedTrack = track.copyWith(
        resolvedSourceId: candidate.sourceId,
        durationMs: candidate.durationMs,
      );
      await _audioEngine.loadQueue(
        [
          AudioQueueEntry(
            track: updatedTrack,
            uri: stream.url,
            isLocalFile: false,
          ),
        ],
        initialIndex: 0,
      );
      _activeVersion = candidate;
      _duration = candidate.duration;
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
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
      final updated = track.copyWith(
        localFilePath: saved,
        isPermanentDownload: true,
      );
      final mutable = List<Track>.of(_queue);
      mutable[_currentIndex] = updated;
      _queue = mutable;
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
    _isLoadingLyrics = true;
    notifyListeners();
    try {
      _lyrics = await _lyricsLoader.loadLyrics(
        track,
        confirmModelDownload: confirmModelDownload,
      );
    } catch (e) {
      _errorMessage = e.toString();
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
