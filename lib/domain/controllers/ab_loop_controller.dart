import 'dart:async';

class AbLoopController {
  AbLoopController({
    required Stream<Duration> positionStream,
    required Future<void> Function(Duration target) onSeek,
  }) : _onSeek = onSeek {
    _subscription = positionStream.listen(_handlePosition);
  }

  final Future<void> Function(Duration target) _onSeek;
  StreamSubscription<Duration>? _subscription;

  Duration? _pointA;
  Duration? _pointB;
  bool _seekingBack = false;

  Duration? get pointA => _pointA;
  Duration? get pointB => _pointB;

  bool get isActive =>
      _pointA != null && _pointB != null && _pointB! > _pointA!;

  void setA(Duration position) {
    _pointA = position;
    if (_pointB != null && _pointB! <= position) {
      _pointB = null;
    }
    _seekingBack = false;
  }

  /// Sets loop end point B. Returns false if A is unset or B <= A.
  bool setB(Duration position) {
    final a = _pointA;
    if (a == null || position <= a) {
      return false;
    }
    _pointB = position;
    _seekingBack = false;
    return true;
  }

  void clearLoop() {
    _pointA = null;
    _pointB = null;
    _seekingBack = false;
  }

  void _handlePosition(Duration position) {
    if (!isActive) return;
    final a = _pointA!;
    final b = _pointB!;

    if (position < b) {
      _seekingBack = false;
      return;
    }

    if (_seekingBack) return;
    _seekingBack = true;
    unawaited(_onSeek(a));
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}
