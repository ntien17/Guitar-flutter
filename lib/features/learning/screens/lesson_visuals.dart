import 'dart:async';
import 'package:flutter/material.dart';
import '../../chords/widgets/chord_diagram.dart';
import '../../chords/models/chord_identity.dart';

class LessonInstructions extends StatelessWidget {
  const LessonInstructions(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final line in text.split('\n'))
          Padding(
              padding: EdgeInsets.only(bottom: line.trim().isEmpty ? 8 : 5),
              child: SelectableText(
                  line
                      .replaceFirst(RegExp(r'^#{1,4}\s+'), '')
                      .replaceAll('**', ''),
                  style: line.startsWith('#')
                      ? Theme.of(context).textTheme.titleLarge
                      : const TextStyle(fontSize: 16, height: 1.75))),
      ]);
}

class LessonDiagrams extends StatelessWidget {
  const LessonDiagrams(this.chords, {super.key});
  final List chords;
  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 16, runSpacing: 16, children: [
        for (final c in chords)
          SizedBox(
              width: 185,
              child: Card(
                  color: const Color(0xFFFFFBEB),
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(children: [
                        Text('${c['name']}',
                            style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF4F39F6))),
                        ChordDiagram(
                            name: '${c['name']}',
                            voicing: ChordVoicing.fromJson(
                                Map<String, dynamic>.from(c)),
                            height: 175),
                        Text(
                            'Ngăn ${c['base_fret'] ?? 1} · × không gảy · ○ dây buông',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall),
                      ]))))
      ]);
}

class FretboardPractice extends StatefulWidget {
  const FretboardPractice(this.pattern, {super.key});
  final Map<String, dynamic> pattern;
  @override
  State<FretboardPractice> createState() => _FretboardState();
}

class _FretboardState extends State<FretboardPractice> {
  int _note = 0, _bpm = 60;
  Timer? _timer;
  bool _done = false;
  List get notes => widget.pattern['positions'] as List;
  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  void play() {
    if (_timer != null) {
      setState(stop);
      return;
    }
    setState(() {
      _note = 0;
      _done = false;
    });
    _timer =
        Timer.periodic(Duration(milliseconds: (60000 / _bpm).round()), (_) {
      if (_note == notes.length - 1) {
        setState(() {
          stop();
          _done = true;
        });
      } else {
        setState(() => _note++);
      }
    });
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final note = notes[_note];
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${widget.pattern['title']}',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(
                      'Nốt ${_note + 1}/${notes.length}: ${note['label']} · Dây ${note['string']} · Ngăn ${note['fret']}${note['finger'] == null ? '' : ' · Ngón ${note['finger']}'}'),
                  const SizedBox(height: 12),
                  SizedBox(
                      height: 230,
                      child: LayoutBuilder(
                          builder: (context, constraints) =>
                              SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: SizedBox(
                                      width: constraints.maxWidth < 520
                                          ? 520
                                          : constraints.maxWidth,
                                      child: CustomPaint(
                                          painter: FretboardPainter(
                                              notes, _note)))))),
                  Text('Tốc độ hướng dẫn: $_bpm BPM'),
                  Slider(
                      min: 30,
                      max: 120,
                      divisions: 90,
                      value: _bpm.toDouble(),
                      onChanged: _timer != null
                          ? null
                          : (v) => setState(() => _bpm = v.round())),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton(
                        onPressed: _timer != null || _note == 0
                            ? null
                            : () => setState(() {
                                  _note--;
                                  _done = false;
                                }),
                        child: const Text('Nốt trước')),
                    FilledButton.icon(
                        onPressed: play,
                        icon: Icon(
                            _timer == null ? Icons.play_arrow : Icons.pause),
                        label:
                            Text(_timer == null ? 'Chạy hướng dẫn' : 'Dừng')),
                    OutlinedButton(
                        onPressed: _timer != null
                            ? null
                            : () => setState(() {
                                  if (_note < notes.length - 1) {
                                    _note++;
                                  } else {
                                    _done = true;
                                  }
                                }),
                        child: Text(_note == notes.length - 1
                            ? 'Đã luyện xong dãy nốt'
                            : 'Nốt tiếp'))
                  ]),
                  if (_done)
                    const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text(
                            'Đã đi hết dãy nốt. Bấm bước tiếp theo của bài học để lưu tiến độ.')),
                  const SizedBox(height: 8),
                  const Text(
                      'Bảng phím chỉ hướng dẫn vị trí. Không tự nhận diện hoặc chấm độ chính xác của tiếng đàn.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                ])));
  }
}

class FretboardPainter extends CustomPainter {
  FretboardPainter(this.notes, this.current);
  final List notes;
  final int current;
  @override
  void paint(Canvas canvas, Size size) {
    final frets = notes.map((n) => n['fret'] as int).toList();
    final min = frets.reduce((a, b) => a < b ? a : b);
    final max = frets.reduce((a, b) => a > b ? a : b);
    final start = min == 0 ? 0 : min - 1;
    final count = (max - start + 1).clamp(5, 25);
    const left = 34.0, top = 35.0;
    final gap = (size.width - left - 22) / count;
    final paint = Paint()
      ..color = const Color(0xFFA8A29E)
      ..strokeWidth = 1;
    for (var string = 1; string <= 6; string++) {
      final y = top + (string - 1) * 30;
      paint.strokeWidth = 0.6 + string * .2;
      canvas.drawLine(Offset(left, y), Offset(size.width - 22, y), paint);
      label(canvas, '$string', Offset(12, y), Colors.grey.shade600);
    }
    for (var fret = 0; fret <= count; fret++) {
      final x = left + fret * gap;
      canvas.drawLine(Offset(x, top), Offset(x, top + 150), paint);
      if (fret < count) {
        label(canvas, '${start + fret}', Offset(x + gap / 2, 15),
            Colors.grey.shade600);
      }
    }
    for (var i = 0; i < notes.length; i++) {
      final n = notes[i];
      final point = Offset(left + ((n['fret'] as int) - start + .5) * gap,
          top + ((n['string'] as int) - 1) * 30);
      canvas.drawCircle(
          point,
          i == current ? 13 : 10,
          Paint()
            ..color = i == current
                ? const Color(0xFFFF6900)
                : const Color(0xFF818CF8));
      label(canvas, '${n['label']}', point, Colors.white);
    }
  }

  void label(Canvas c, String t, Offset p, Color color) {
    final tp = TextPainter(
        text: TextSpan(
            text: t,
            style: TextStyle(
                fontSize: 11, color: color, fontWeight: FontWeight.w600)),
        textDirection: TextDirection.ltr)
      ..layout();
    tp.paint(c, Offset(p.dx - tp.width / 2, p.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant FretboardPainter oldDelegate) =>
      oldDelegate.current != current || oldDelegate.notes != notes;
}
