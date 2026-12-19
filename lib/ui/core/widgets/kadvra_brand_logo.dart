import 'package:material_ui/material_ui.dart';
import 'package:kadvra/ui/core/kadvra_theme.dart';

/// Geometric Kadvra brand mark (acid-lime + white diagonal slash K) paired
/// with bold uppercase tracked wordmark.
class KadvraBrandLogo extends StatelessWidget {
  const KadvraBrandLogo({
    super.key,
    this.label = 'KADVRA',
    this.compact = false,
  });

  final String label;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final markSize = compact ? 16.0 : 22.0;
    final fontSize = compact ? 12.0 : 18.0;
    final letterSpacing = compact ? 1.8 : 2.2;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          excludeSemantics: true,
          child: CustomPaint(
            size: Size(markSize, markSize),
            painter: const _KadvraMarkPainter(),
          ),
        ),
        SizedBox(width: compact ? 7 : 9),
        Text(
          label,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            letterSpacing: letterSpacing,
            color: const Color(0xFFF3F4F6),
          ),
        ),
      ],
    );
  }
}

class _KadvraMarkPainter extends CustomPainter {
  const _KadvraMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final limePaint = Paint()
      ..color = KadvraTheme.acidLime
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.14
      ..strokeCap = StrokeCap.butt;

    final whitePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.14
      ..strokeCap = StrokeCap.butt;

    // Left acid-lime vertical/diagonal accent bars matching mockup mark.
    canvas.drawLine(
      Offset(w * 0.14, h * 0.08),
      Offset(w * 0.14, h * 0.92),
      limePaint,
    );
    canvas.drawLine(
      Offset(w * 0.22, h * 0.12),
      Offset(w * 0.88, h * 0.88),
      whitePaint,
    );
    canvas.drawLine(
      Offset(w * 0.88, h * 0.12),
      Offset(w * 0.22, h * 0.88),
      whitePaint,
    );

    // Acid-lime top-left slash highlight.
    canvas.drawLine(
      Offset(w * 0.22, h * 0.12),
      Offset(w * 0.50, h * 0.44),
      limePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
