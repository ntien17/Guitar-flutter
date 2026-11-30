import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../models/chord_identity.dart';
import '../models/fretboard_geometry.dart';

/// Horizontal board only. The widget pins the X/O and string-label rail right.
class ChordDiagramPainter extends CustomPainter {
  ChordDiagramPainter(
      {required this.positions,
      this.baseFret = 1,
      this.fingers,
      this.barres = const [],
      this.flipped = false,
      this.numFrets = 5,
      this.lineColor = AppColors.textSecondary,
      this.dotColor = AppColors.primary,
      this.fingerColor = Colors.white});
  final List<int> positions;
  final List<int>? fingers;
  final List<Barre> barres;
  final int baseFret, numFrets;
  final bool flipped;
  final Color lineColor, dotColor, fingerColor;
  @override
  void paint(Canvas canvas, Size size) {
    final g = FretboardGeometry(size.width, size.height,
        start: baseFret, count: numFrets, flipped: flipped);
    final line = Paint()
      ..color = lineColor
      ..strokeWidth = 1.3;
    for (var i = 0; i <= numFrets; i++) {
      final x = g.left + i * g.cell;
      canvas.drawLine(
          Offset(x, g.top),
          Offset(x, g.bottom),
          Paint()
            ..color = lineColor
            ..strokeWidth =
                (baseFret == 1 && i == (flipped ? 0 : numFrets)) ? 4 : 1.3);
    }
    for (var i = 0; i < 6; i++) {
      canvas.drawLine(Offset(g.left, g.y(i)), Offset(g.right, g.y(i)), line);
    }
    for (var f = baseFret; f < baseFret + numFrets; f++) {
      text(canvas, '$f', Offset(g.x(f), size.height - 13), lineColor);
      if ([3, 5, 7, 9, 12].contains(f)) {
        for (final k in f == 12 ? [1.5, 3.5] : [2.5]) {
          canvas.drawCircle(Offset(g.x(f), g.top + k * (g.bottom - g.top) / 5),
              3, Paint()..color = dotColor.withValues(alpha: .2));
        }
      }
    }
    final radius =
        math.min(11.0, math.min(g.cell * .32, (g.bottom - g.top) / 5 * .38));
    for (final b in barres) {
      if (b.fret < baseFret || b.fret >= baseFret + numFrets) continue;
      canvas.drawLine(
          Offset(g.x(b.fret), g.y(6 - b.fromString)),
          Offset(g.x(b.fret), g.y(6 - b.toStringNumber)),
          Paint()
            ..color = dotColor
            ..strokeWidth = radius * 1.8
            ..strokeCap = StrokeCap.round);
    }
    for (var i = 0; i < positions.length && i < 6; i++) {
      final f = positions[i];
      if (f < baseFret || f >= baseFret + numFrets) continue;
      final center = Offset(g.x(f), g.y(i));
      canvas.drawCircle(center, radius, Paint()..color = dotColor);
      if (fingers != null && i < fingers!.length && fingers![i] > 0) {
        text(canvas, '${fingers![i]}', center, fingerColor,
            fontSize: math.min(12, radius * 1.5));
      }
    }
  }

  void text(Canvas c, String value, Offset center, Color color,
      {double fontSize = 11}) {
    final p = TextPainter(
        text: TextSpan(
            text: value,
            style: TextStyle(
                fontSize: fontSize, fontWeight: FontWeight.w600, color: color)),
        textDirection: TextDirection.ltr)
      ..layout();
    p.paint(c, Offset(center.dx - p.width / 2, center.dy - p.height / 2));
  }

  @override
  bool shouldRepaint(covariant ChordDiagramPainter old) =>
      old.positions != positions ||
      old.fingers != fingers ||
      old.barres != barres ||
      old.baseFret != baseFret ||
      old.flipped != flipped ||
      old.numFrets != numFrets ||
      old.lineColor != lineColor ||
      old.dotColor != dotColor ||
      old.fingerColor != fingerColor;
}
