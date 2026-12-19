import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';

/// Interactive waveform seek bar with deterministic amplitude bars derived from
/// [trackId], played progress in white, and active A–B loop span in acid-lime.
class WaveformSeekBar extends StatelessWidget {
  const WaveformSeekBar({
    super.key,
    required this.trackId,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.loopStart,
    this.loopEnd,
    this.height = 42,
    this.barCount = 48,
  });

  final String trackId;
  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;
  final Duration? loopStart;
  final Duration? loopEnd;
  final double height;
  final int barCount;

  String _fmt(Duration d) {
    final mins = d.inMinutes.toString().padLeft(2, '0');
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  List<double> _generateBars() {
    var seed = trackId.hashCode & 0x7FFFFFFF;
    if (seed == 0) seed = 1337;
    final rand = math.Random(seed);
    return List<double>.generate(barCount, (index) {
      final envelope = math.sin((index / (barCount - 1)) * math.pi);
      final raw = 0.22 + rand.nextDouble() * 0.78;
      return (raw * (0.45 + envelope * 0.55)).clamp(0.16, 1.0);
    });
  }

  void _seekFromDx(double dx, double width) {
    if (width <= 0 || duration.inMilliseconds <= 0) return;
    final ratio = (dx / width).clamp(0.0, 1.0);
    final ms = (duration.inMilliseconds * ratio).round();
    onSeek(Duration(milliseconds: ms));
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = duration.inMilliseconds;
    final progress = totalMs > 0
        ? (position.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final loopStartFrac = (loopStart != null && totalMs > 0)
        ? (loopStart!.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : null;
    final loopEndFrac = (loopEnd != null && totalMs > 0)
        ? (loopEnd!.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : null;

    final step = const Duration(seconds: 5);
    final incPos = position + step > duration ? duration : position + step;
    final decPos = position - step < Duration.zero
        ? Duration.zero
        : position - step;

    return Semantics(
      slider: true,
      label: 'Posisi putar',
      value: '${_fmt(position)} dari ${_fmt(duration)}',
      increasedValue: _fmt(incPos),
      decreasedValue: _fmt(decPos),
      onIncrease: () => onSeek(incPos),
      onDecrease: () => onSeek(decPos),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final bars = _generateBars();
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _seekFromDx(d.localPosition.dx, width),
            onHorizontalDragUpdate: (d) =>
                _seekFromDx(d.localPosition.dx, width),
            child: SizedBox(
              width: double.infinity,
              height: height,
              child: CustomPaint(
                painter: _WaveformPainter(
                  bars: bars,
                  progress: progress,
                  loopStartFrac: loopStartFrac,
                  loopEndFrac: loopEndFrac,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.bars,
    required this.progress,
    this.loopStartFrac,
    this.loopEndFrac,
  });

  final List<double> bars;
  final double progress;
  final double? loopStartFrac;
  final double? loopEndFrac;

  @override
  void paint(Canvas canvas, Size size) {
    if (bars.isEmpty) return;
    final slotWidth = size.width / bars.length;
    final barWidth = math.max(2.0, slotWidth * 0.48);
    final centerY = size.height / 2;
    final radius = Radius.circular(barWidth);

    final playedPaint = Paint()..color = const Color(0xFFF3F4F6);
    final unplayedPaint = Paint()..color = const Color(0xFF3A3F4B);
    final loopPaint = Paint()..color = KadvraTheme.acidLime;

    final hasLoop =
        loopStartFrac != null &&
        loopEndFrac != null &&
        loopEndFrac! > loopStartFrac!;

    for (var i = 0; i < bars.length; i++) {
      final frac = i / bars.length;
      final barHeight = bars[i] * (size.height - 6);
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(left + barWidth / 2, centerY),
          width: barWidth,
          height: barHeight,
        ),
        radius,
      );

      final inLoop = hasLoop && frac >= loopStartFrac! && frac <= loopEndFrac!;
      if (inLoop) {
        canvas.drawRRect(rect, loopPaint);
      } else if (frac <= progress) {
        canvas.drawRRect(rect, playedPaint);
      } else {
        canvas.drawRRect(rect, unplayedPaint);
      }
    }

    // Playhead indicator dot/line
    final playX = (progress * size.width).clamp(1.0, size.width - 1.0);
    canvas.drawLine(
      Offset(playX, 2),
      Offset(playX, size.height - 2),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.loopStartFrac != loopStartFrac ||
        oldDelegate.loopEndFrac != loopEndFrac ||
        oldDelegate.bars.length != bars.length;
  }
}
