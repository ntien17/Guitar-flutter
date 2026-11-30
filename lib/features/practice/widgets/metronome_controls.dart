import '../../../core/theme/design_tokens.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models/metronome_settings.dart';
import '../services/metronome_service.dart';

class TempoControl extends StatelessWidget {
  const TempoControl(
      {super.key,
      required this.bpm,
      required this.onChanged,
      required this.onTap});
  final int bpm;
  final ValueChanged<int> onChanged;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('$bpm',
                            style: const TextStyle(
                                fontSize: 100,
                                fontWeight: FontWeight.w900,
                                height: 1)),
                        const Padding(
                            padding: EdgeInsets.only(bottom: 10),
                            child: Text(' BPM',
                                style: TextStyle(fontWeight: FontWeight.bold))),
                      ]))),
          const SizedBox(width: 16),
          FilledButton(
              onPressed: onTap,
              style: FilledButton.styleFrom(
                  backgroundColor: DesignColors.primary,
                  foregroundColor: DesignColors.cardBg,
                  minimumSize: const Size(92, 96),
                  shape: RoundedRectangleBorder(
                      borderRadius:
                          BorderRadius.circular(DesignRadius.control))),
              child: const Column(children: [
                Text('Tap',
                    style:
                        TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                Text('hoặc T')
              ])),
        ]),
        const SizedBox(height: DesignSpace.md),
        Slider(
            min: 20,
            max: 300,
            divisions: 280,
            value: bpm.toDouble(),
            label: '$bpm BPM',
            onChanged: (v) => onChanged(v.round())),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final delta in [-10, -1, 1, 10])
            OutlinedButton(
                onPressed: () => onChanged(bpm + delta),
                child: Text('${delta > 0 ? '+' : ''}$delta'))
        ]),
      ]);
}

class TimeSignatureSelector extends StatelessWidget {
  const TimeSignatureSelector(
      {super.key, required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => DropdownButtonFormField<int>(
      initialValue: value,
      key: ValueKey(value),
      decoration: const InputDecoration(labelText: 'Time signature'),
      items: [
        for (var i = 0; i < TimeSignature.values.length; i++)
          DropdownMenuItem(value: i, child: Text(TimeSignature.values[i].label))
      ],
      onChanged: (v) {
        if (v != null) onChanged(v);
      });
}

class RhythmConfiguration extends StatelessWidget {
  const RhythmConfiguration(
      {super.key, required this.settings, required this.onChanged});
  final MetronomeSettings settings;
  final ValueChanged<MetronomeSettings> onChanged;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 700;
        return Wrap(
            spacing: 16,
            runSpacing: 16,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                  width: wide ? 150 : constraints.maxWidth,
                  child: TimeSignatureSelector(
                      value: settings.signatureIndex,
                      onChanged: (i) =>
                          onChanged(settings.copyWith(signatureIndex: i)))),
              SizedBox(
                  width: wide ? 260 : constraints.maxWidth,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Subdivision'),
                        const SizedBox(height: DesignSpace.sm),
                        SubdivisionSelector(
                            value: settings.subdivision,
                            onChanged: (s) =>
                                onChanged(settings.copyWith(subdivision: s))),
                      ])),
              SizedBox(
                  width: wide ? 230 : constraints.maxWidth,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Sound'),
                        const SizedBox(height: DesignSpace.sm),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final sound in MetronomeSound.values)
                            ChoiceChip(
                                label: Text(sound.name),
                                selected: settings.sound == sound,
                                onSelected: (_) =>
                                    onChanged(settings.copyWith(sound: sound))),
                        ]),
                      ])),
            ]);
      });
}

class SubdivisionSelector extends StatelessWidget {
  const SubdivisionSelector(
      {super.key, required this.value, required this.onChanged});
  final Subdivision value;
  final ValueChanged<Subdivision> onChanged;
  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final sub in Subdivision.values)
          ChoiceChip(
              label: Text(sub.label),
              selected: value == sub,
              onSelected: (_) => onChanged(sub)),
      ]);
}

class BeatAccentEditor extends StatelessWidget {
  const BeatAccentEditor(
      {super.key,
      required this.settings,
      required this.current,
      required this.onTap});
  final MetronomeSettings settings;
  final int? current;
  final ValueChanged<int> onTap;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final columns = math.min(settings.signature.beats,
            math.max(1, ((constraints.maxWidth + 10) / 100).floor()));
        final width = (constraints.maxWidth - (columns - 1) * 10) / columns;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (var i = 0; i < settings.signature.beats; i++)
            Semantics(
                label: 'Phách ${i + 1}: ${settings.beatAccents[i].name}',
                button: true,
                selected: i == current,
                child: SizedBox(
                    width: width,
                    height: 88 *
                        MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.6),
                    child: OutlinedButton(
                        onPressed: () => onTap(i),
                        style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.all(DesignSpace.md),
                            backgroundColor:
                                settings.beatAccents[i] == BeatAccent.accent
                                    ? DesignColors.primaryLight
                                    : DesignColors.cardBg,
                            side: BorderSide(
                                width: i == current ? 3 : 1,
                                color: i == current
                                    ? DesignColors.primary
                                    : DesignColors.border),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                    DesignRadius.control))),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Align(
                                  alignment: Alignment.centerRight,
                                  child: Icon(
                                      settings.beatAccents[i] == BeatAccent.mute
                                          ? Icons.volume_off
                                          : Icons.circle,
                                      size: 12,
                                      color: settings.beatAccents[i] ==
                                              BeatAccent.accent
                                          ? DesignColors.accent
                                          : settings.beatAccents[i] ==
                                                  BeatAccent.normal
                                              ? DesignColors.easyGreen
                                              : DesignColors.textSecondary)),
                              Text('${i + 1}',
                                  style: const TextStyle(
                                      fontSize: 30,
                                      fontWeight: FontWeight.w900)),
                            ])))),
        ]);
      });
}

class BeatIndicator extends StatelessWidget {
  const BeatIndicator(
      {super.key, required this.controller, required this.onChanged});
  final MetronomeController controller;
  final ValueChanged<MetronomeSettings> onChanged;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<BeatFrame?>(
      valueListenable: controller.frame,
      builder: (_, frame, __) => BeatAccentEditor(
          settings: controller.requested,
          current: controller.playing ? frame?.beat : null,
          onTap: (i) => onChanged(controller.requested.cycleAccent(i))));
}

class MetronomeVisualizer extends StatefulWidget {
  const MetronomeVisualizer({super.key, required this.controller});
  final MetronomeController controller;
  @override
  State<MetronomeVisualizer> createState() => _VisualizerState();
}

class _VisualizerState extends State<MetronomeVisualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation =
      AnimationController(vsync: this, duration: const Duration(seconds: 1));
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_transport);
    _transport();
  }

  void _transport() {
    if (widget.controller.playing) {
      if (!_animation.isAnimating) _animation.repeat();
    } else {
      _animation.stop();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_transport);
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: SizedBox(
          height: 160,
          width: double.infinity,
          child: CustomPaint(
              painter: _PulsePainter(widget.controller, _animation))));
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.controller, Listenable animation)
      : super(
            repaint:
                Listenable.merge([animation, controller.frame, controller]));
  final MetronomeController controller;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(10)),
        Paint()..color = DesignColors.darkBg);
    final frame = controller.frame.value;
    final phase = frame == null
        ? 0.0
        : ((controller.now - frame.at) / frame.duration).clamp(0.0, 1.0);
    final s = frame?.settings ?? controller.settings;
    final bar = frame == null
        ? 0.0
        : (frame.beat + (controller.playing ? phase : 0)) / s.signature.beats;
    canvas.drawRect(Rect.fromLTWH(0, size.height - 6, size.width * bar, 6),
        Paint()..color = DesignColors.cardBg);
    final paint = Paint()
      ..color = DesignColors.darkSurface
      ..strokeWidth = 1;
    for (var i = 1; i < 12; i++) {
      canvas.drawLine(Offset(i * size.width / 12, 0),
          Offset(i * size.width / 12, size.height - 8), paint);
    }
    final path = Path();
    for (var x = 0.0; x <= size.width; x += 2) {
      final y = 65 +
          math.sin(x / size.width * math.pi * 8) *
              25 *
              math.exp(-phase * 7) *
              (controller.playing ? 1 : 0);
      if (x == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = DesignColors.cardBg
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    if (s.mode != RhythmMode.normal) {
      final ordinal = frame?.patternOrdinal ?? 0;
      final (a, b) = PolyrhythmController.ratios[s.ratioIndex];
      final counts = s.mode == RhythmMode.polyrhythm ? [a, b] : s.meters;
      for (var layer = 0; layer < counts.length; layer++) {
        final center =
            Offset(size.width * (layer + 1) / (counts.length + 1), 105);
        final count = counts[layer];
        canvas.drawCircle(
            center,
            25,
            Paint()
              ..color = DesignColors.border
              ..style = PaintingStyle.stroke);
        for (var i = 0; i < count; i++) {
          final angle = -math.pi / 2 + i * 2 * math.pi / count;
          canvas.drawCircle(
              center + Offset(math.cos(angle) * 25, math.sin(angle) * 25),
              3,
              Paint()
                ..color = layer.isEven
                    ? DesignColors.easyGreen
                    : DesignColors.accent);
        }
        final cycle = s.mode == RhythmMode.polyrhythm ? b : count;
        final angle =
            -math.pi / 2 + ((ordinal + phase) % cycle) / cycle * 2 * math.pi;
        canvas.drawCircle(
            center + Offset(math.cos(angle) * 25, math.sin(angle) * 25),
            5,
            Paint()..color = DesignColors.cardBg);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PulsePainter oldDelegate) =>
      oldDelegate.controller != controller;
}

class TempoPresets extends StatelessWidget {
  const TempoPresets({super.key, required this.bpm, required this.onSelected});
  final int bpm;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final width = constraints.maxWidth >= 700
            ? (constraints.maxWidth - 56) / 8
            : 100.0;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final entry in GenreTempos.values.entries)
            SizedBox(
                width: width,
                child: OutlinedButton(
                    onPressed: () => onSelected(entry.value),
                    style: OutlinedButton.styleFrom(
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(DesignRadius.control)),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        backgroundColor: bpm == entry.value
                            ? DesignColors.primaryLight
                            : DesignColors.cardBg),
                    child: Column(children: [
                      Text('${entry.value}',
                          style: const TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w900)),
                      Text(entry.key, style: const TextStyle(fontSize: 11))
                    ]))),
        ]);
      });
}
