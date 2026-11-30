import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/chord_identity.dart';
import '../models/fretboard_geometry.dart';
import 'chord_diagram_painter.dart';

/// One horizontal renderer for library, songs, lessons and practice.
class ChordDiagram extends StatefulWidget {
  const ChordDiagram(
      {super.key,
      required this.name,
      required this.voicing,
      this.height = 210,
      this.full = false});
  final String name;
  final ChordVoicing voicing;
  final double height;
  final bool full;
  @override
  State<ChordDiagram> createState() => _DiagramState();
}

class _DiagramState extends State<ChordDiagram> {
  bool flipped = false;
  int count = 12, start = 1;
  @override
  Widget build(BuildContext context) {
    if (widget.voicing.validate(widget.name).isNotEmpty) {
      return Semantics(
          label: 'Chưa có thế bấm hợp lệ cho ${widget.name}',
          child: const Text(
              'Chưa có thế bấm hợp lệ. Không hiển thị sơ đồ chưa được kiểm chứng.',
              textAlign: TextAlign.center));
    }
    final v = widget.voicing,
        visible = widget.full ? count : 5,
        first = widget.full ? start : v.baseFret;
    final paintHeight = math.max(150.0, widget.height - 48),
        color = Theme.of(context).colorScheme;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (widget.full)
        Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final n in [4, 5, 6, 12])
                ChoiceChip(
                    label: Text(n == 12 ? 'Toàn bộ 1–12' : '$n ngăn'),
                    selected: count == n,
                    onSelected: (_) => setState(() {
                          count = n;
                          start = math.min(start, 13 - n);
                        })),
              IconButton(
                  tooltip: 'Vùng thấp hơn',
                  onPressed: start <= 1
                      ? null
                      : () =>
                          setState(() => start = math.max(1, start - count)),
                  icon: const Icon(Icons.chevron_left)),
              IconButton(
                  tooltip: 'Vùng cao hơn',
                  onPressed: start + count > 12
                      ? null
                      : () => setState(
                          () => start = math.min(13 - count, start + count)),
                  icon: const Icon(Icons.chevron_right)),
              TextButton(
                  onPressed: () => setState(() {
                        count = 5;
                        start = v.baseFret;
                      }),
                  child: const Text('Vùng thế bấm')),
            ]),
      if (widget.full && v.frets.any((f) => f > 12))
        const Text(
            'Thế bấm cũ có ngăn trên 12. Dữ liệu được giữ nguyên; chọn Vùng thế bấm để xem.'),
      LayoutBuilder(builder: (context, c) {
        final available = c.maxWidth.isFinite ? c.maxWidth : 360.0,
            board = math.max(64.0, available - 88),
            width = widget.full ? math.max(board, visible * 48.0 + 32) : board;
        final geometry = FretboardGeometry(width, paintHeight,
            start: first, count: visible, flipped: flipped);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  reverse: !flipped,
                  child: SizedBox(
                      width: width,
                      height: paintHeight,
                      child: Semantics(
                          label:
                              'Hợp âm ${widget.name}, dây E A D G B e: ${v.frets.join(', ')}; ngón ${v.fingers.join(', ')}; ngăn $first',
                          child: CustomPaint(
                              painter: ChordDiagramPainter(
                                  positions: v.frets,
                                  fingers: v.fingers,
                                  barres: v.barres,
                                  baseFret: first,
                                  numFrets: visible,
                                  flipped: flipped,
                                  lineColor: color.onSurfaceVariant,
                                  dotColor: color.primary,
                                  fingerColor: color.onPrimary)))))),
          SizedBox(
              width: 88,
              height: paintHeight,
              child: Stack(children: [
                for (var i = 0; i < 6; i++)
                  Positioned(
                      top: geometry.y(i) - 10,
                      height: 20,
                      left: 0,
                      right: 0,
                      child: Row(children: [
                        SizedBox(
                            width: 24,
                            child: Text(
                                v.frets[i] < 0
                                    ? 'X'
                                    : v.frets[i] == 0
                                        ? 'O'
                                        : '',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: v.frets[i] == 0
                                        ? color.primary
                                        : color.onSurface))),
                        Expanded(
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(guitarStringLabels[i],
                                    style: const TextStyle(fontSize: 12),
                                    maxLines: 1)))
                      ]))
              ])),
        ]);
      }),
      TextButton.icon(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => setState(() => flipped = !flipped),
          icon: const Icon(Icons.swap_horiz),
          label: const Text('Lật hướng')),
    ]);
  }
}
