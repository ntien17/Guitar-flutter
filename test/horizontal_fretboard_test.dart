import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_learning/features/chords/models/chord_identity.dart';
import 'package:guitar_learning/features/chords/models/fretboard_geometry.dart';
import 'package:guitar_learning/features/chords/widgets/chord_diagram.dart';
import 'package:guitar_learning/features/chords/widgets/chord_diagram_painter.dart';

void main() {
  test(
      'Shared JS/Dart coordinates match for every string/fret, both directions, full and compact',
      () {
    final rows = jsonDecode(
            File('test/fixtures/fretboard_coordinates.json').readAsStringSync())
        as List;
    for (final row in rows) {
      final g = FretboardGeometry(
          (row['width'] as num).toDouble(), (row['height'] as num).toDouble(),
          start: row['start'], count: row['count'], flipped: row['flipped']);
      expect(g.nut, row['nut']);
      for (final p in row['points']) {
        expect(g.x(p['fret']), closeTo(p['x'], .00001));
        expect(g.y(p['index']), closeTo(p['y'], .00001));
        expect(g.hit((p['x'] as num).toDouble(), (p['y'] as num).toDouble()),
            (string: p['string'] as int, fret: p['fret'] as int));
      }
    }
  });
  for (final width in [360.0, 390.0, 768.0, 1200.0]) {
    testWidgets(
        'Horizontal labels pinned right, E6 on top; flip preserves physical data at $width',
        (t) async {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final v = ChordVoicing(
          frets: [-1, 3, 2, 0, 1, 0], fingers: [0, 3, 2, 0, 1, 0], baseFret: 1);
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: ChordDiagram(
                      name: 'C', voicing: v, full: true, height: 260)))));
      await t.pumpAndSettle();
      final paint = find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is ChordDiagramPainter);
      var painter =
          (t.widget<CustomPaint>(paint).painter as ChordDiagramPainter);
      expect(painter.numFrets, 12);
      expect(painter.baseFret, 1);
      expect(painter.flipped, false);
      final labelX = t.getTopLeft(find.text('E (6)')).dx;
      expect(labelX, greaterThan(t.getTopLeft(paint).dx));
      expect(t.getTopLeft(find.text('E (6)')).dy,
          lessThan(t.getTopLeft(find.text('e (1)')).dy));
      expect(t.getBottomRight(find.text('E (6)')).dx, lessThanOrEqualTo(width));
      await t.tap(find.text('Lật hướng'));
      await t.pumpAndSettle();
      painter = t.widget<CustomPaint>(paint).painter as ChordDiagramPainter;
      expect(painter.flipped, true);
      expect(painter.positions, [-1, 3, 2, 0, 1, 0]);
      expect(t.getTopLeft(find.text('E (6)')).dx, labelX);
      await t.tap(find.text('Lật hướng'));
      await t.pumpAndSettle();
      expect(
          (t.widget<CustomPaint>(paint).painter as ChordDiagramPainter).flipped,
          false);
      expect(v.frets, [-1, 3, 2, 0, 1, 0]);
      expect(t.takeException(), isNull);
    });
  }
}
