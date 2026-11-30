import '../../../core/theme/design_tokens.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/platform/metronome_audio_engine.dart';
import '../../../core/platform/metronome_audio_factory.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/page_content.dart';
import '../../learning/models/lesson_content.dart';
import '../models/metronome_settings.dart';
import '../services/metronome_service.dart';
import '../services/metronome_settings_store.dart';
import '../widgets/metronome_controls.dart';
import '../widgets/chord_switching_practice.dart';

class MetronomeScreen extends StatefulWidget {
  const MetronomeScreen(
      {super.key,
      this.practiceBlock,
      this.diagrams = const [],
      this.audio,
      this.practiceMode = false,
      this.initialSequence = const [],
      this.initialBpm,
      this.initialBeatsPerChord});
  final List<String> initialSequence;
  final int? initialBpm, initialBeatsPerChord;
  final bool practiceMode;
  final PracticeLessonBlock? practiceBlock;
  final List<ChordLessonBlock> diagrams;
  final MetronomeAudioEngine? audio;
  @override
  State<MetronomeScreen> createState() => _StudioState();
}

class _StudioState extends State<MetronomeScreen> with WidgetsBindingObserver {
  late final MetronomeController _metro =
      MetronomeController(audio: widget.audio ?? createMetronomeAudioEngine());
  final _store = MetronomeSettingsStore();
  final _tap = TapTempo();
  final _clock = Stopwatch()..start();
  final _sequenceText = TextEditingController(text: 'C, G, Am, F');
  List<String> _sequence = const ['C', 'G', 'Am', 'F'];
  Timer? _saveTimer;
  Future<void> _saving = Future.value();
  bool _edited = false;
  String? _localError;
  @override
  void initState() {
    super.initState();
    if (widget.initialSequence.length >= 2) {
      _sequence = List.of(widget.initialSequence);
      _sequenceText.text = _sequence.join(', ');
    }
    WidgetsBinding.instance.addObserver(this);
    _metro.addListener(_changed);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final settings = await _store.load();
      if (mounted && !_edited) {
        _metro.configure(
            settings.copyWith(bpm: widget.initialBpm ?? settings.bpm));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _localError = 'Không đọc được cấu hình cục bộ.');
      }
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _configure(MetronomeSettings settings) {
    _edited = true;
    _metro.configure(settings);
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), () {
      _saving =
          _saving.then((_) => _store.save(settings)).catchError((Object _) {
        if (mounted) {
          setState(() => _localError = 'Không lưu được cấu hình cục bộ.');
        }
      });
    });
  }

  void _tapTempo() {
    final bpm = _tap.tap(_clock.elapsedMicroseconds / 1000000);
    if (bpm != null) _configure(_metro.requested.copyWith(bpm: bpm));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _metro.pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    final snapshot = _metro.requested;
    if (_edited) {
      unawaited(
          _saving.then((_) => _store.save(snapshot)).catchError((Object _) {}));
    }
    _metro.removeListener(_changed);
    _metro.dispose();
    _sequenceText.dispose();
    super.dispose();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    final focus = FocusManager.instance.primaryFocus?.context;
    if (event is! KeyDownEvent ||
        focus?.widget is EditableText ||
        focus?.findAncestorWidgetOfExactType<EditableText>() != null) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.space) {
      if (_metro.playing) {
        _metro.stop();
      } else {
        unawaited(_metro.start());
      }
    } else if (event.logicalKey == LogicalKeyboardKey.keyT) {
      _tapTempo();
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _configure(_metro.requested.copyWith(bpm: _metro.requested.bpm + 1));
    } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _configure(_metro.requested.copyWith(bpm: _metro.requested.bpm - 1));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final s = _metro.requested;
    final theme = Theme.of(context);
    return Theme(
        data: theme,
        child: LearningScaffold(
            title: 'Metronome Studio',
            child: Focus(
                autofocus: true,
                onKeyEvent: _key,
                child: PageContent(children: [
                  Text('Giữ nhịp vững, chuyển hợp âm rõ',
                      style: theme.textTheme.headlineSmall),
                  const SizedBox(height: DesignSpace.sm),
                  const Text(
                      'Bắt đầu chậm. Nghe nhịp và chỉ xác nhận những lượt bạn đã thực hiện.'),
                  const SizedBox(height: DesignSpace.xl),
                  LayoutBuilder(builder: (context, constraints) {
                    final panels = <Widget>[
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(DesignSpace.lg),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    TempoControl(
                                        bpm: s.bpm,
                                        onChanged: (bpm) =>
                                            _configure(s.copyWith(bpm: bpm)),
                                        onTap: _tapTempo),
                                    const Divider(height: 32),
                                    const SizedBox(height: DesignSpace.lg),
                                    BeatIndicator(
                                        controller: _metro,
                                        onChanged: _configure),
                                    const SizedBox(height: 10),
                                    const Text(
                                        'Accent ●  ·  Normal ●  ·  Mute □ — Chạm ô để đổi.'),
                                    const Divider(height: 32),
                                    RhythmConfiguration(
                                        settings: s, onChanged: _configure),
                                    const SizedBox(height: DesignSpace.md),
                                    Text(
                                        'BPM = nốt ${s.signature.unit == 8 ? 'móc đơn' : 'đen'} · Nhóm ${s.signature.grouping}'),
                                    const Text(
                                        'Subdivision là mẫu chia mỗi phách: 1/4 = 1, 1/8 = 2, 1/8T = 3, 1/16 = 4 tiếng. Với /8, các mẫu này chia phách móc đơn.'),
                                    const SizedBox(height: DesignSpace.md),
                                    SwitchListTile(
                                        contentPadding: EdgeInsets.zero,
                                        title: const Text('Mute toàn bộ'),
                                        value: s.muted,
                                        onChanged: (v) =>
                                            _configure(s.copyWith(muted: v))),
                                    Slider(
                                        value: s.volume,
                                        label: '${(s.volume * 100).round()}%',
                                        onChanged: (v) =>
                                            _configure(s.copyWith(volume: v))),
                                    Wrap(
                                        spacing: 10,
                                        runSpacing: 10,
                                        children: [
                                          FilledButton.icon(
                                              onPressed: _metro.transport ==
                                                      MetronomeTransport
                                                          .starting
                                                  ? null
                                                  : () {
                                                      if (_metro.playing) {
                                                        _metro.pause();
                                                      } else {
                                                        unawaited(
                                                            _metro.start());
                                                      }
                                                    },
                                              style: FilledButton.styleFrom(
                                                  backgroundColor:
                                                      DesignColors.primary,
                                                  foregroundColor:
                                                      DesignColors.cardBg),
                                              icon: Icon(_metro.playing
                                                  ? Icons.pause
                                                  : Icons.play_arrow),
                                              label: Text(_metro.playing
                                                  ? 'Tạm dừng'
                                                  : _metro.transport ==
                                                          MetronomeTransport
                                                              .paused
                                                      ? 'Tiếp tục'
                                                      : 'Bắt đầu')),
                                          OutlinedButton(
                                              onPressed: _metro.stop,
                                              child: const Text('Dừng nhịp')),
                                        ]),
                                    const SizedBox(height: DesignSpace.md),
                                    MetronomeVisualizer(controller: _metro),
                                    if (_metro.error != null)
                                      Text(_metro.error!,
                                          style: const TextStyle(
                                              color:
                                                  DesignColors.mediumOrange)),
                                    if (_metro.audio.limitation != null)
                                      Text(_metro.audio.limitation!,
                                          style: const TextStyle(fontSize: 12)),
                                    const Text(
                                        'Space: Start/Stop · T: Tap · ↑/↓: BPM. Cấu hình khi chạy áp dụng ở ranh giới phách chưa được lên lịch.'),
                                  ]))),
                      const SizedBox(height: DesignSpace.md),
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(DesignSpace.lg),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text('Gợi ý tốc độ',
                                        style: theme.textTheme.titleLarge),
                                    const SizedBox(height: DesignSpace.md),
                                    TempoPresets(
                                        bpm: s.bpm,
                                        onSelected: (bpm) =>
                                            _configure(s.copyWith(bpm: bpm))),
                                    if (_localError != null) Text(_localError!),
                                  ]))),
                      ExpansionTile(
                          title: const Text('Polyrhythm / Polymeter'),
                          initiallyExpanded: s.mode != RhythmMode.normal,
                          children: [
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              for (final mode in RhythmMode.values)
                                ChoiceChip(
                                    label: Text(switch (mode) {
                                      RhythmMode.normal => 'Off',
                                      RhythmMode.polyrhythm => 'Polyrhythm',
                                      RhythmMode.polymeter => 'Polymeter'
                                    }),
                                    selected: s.mode == mode,
                                    onSelected: (_) =>
                                        _configure(s.copyWith(mode: mode)))
                            ]),
                            Padding(
                                padding: const EdgeInsets.all(DesignSpace.lg),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const Text(
                                          'Polyrhythm: A và B tiếng trên cùng chu kỳ B phách. Polymeter: cùng độ dài phách, mỗi lớp có ô nhịp riêng. Subdivision/ô accent dùng cho Off.'),
                                      Wrap(spacing: 8, children: [
                                        for (var i = 0;
                                            i <
                                                PolyrhythmController
                                                    .ratios.length;
                                            i++)
                                          ChoiceChip(
                                              label: Text(
                                                  '${PolyrhythmController.ratios[i].$1}:${PolyrhythmController.ratios[i].$2}'),
                                              selected: s.ratioIndex == i,
                                              onSelected: (_) => _configure(
                                                  s.copyWith(
                                                      mode:
                                                          RhythmMode.polyrhythm,
                                                      ratioIndex: i)))
                                      ]),
                                      SwitchListTile(
                                          title: const Text('Lớp A'),
                                          value: s.layerA,
                                          onChanged: (v) => _configure(
                                              s.copyWith(layerA: v))),
                                      SwitchListTile(
                                          title: const Text('Lớp B'),
                                          value: s.layerB,
                                          onChanged: (v) => _configure(
                                              s.copyWith(layerB: v))),
                                      for (var i = 0; i < s.meters.length; i++)
                                        DropdownButtonFormField<int>(
                                            key: ValueKey(
                                                'meter-$i-${s.meters[i]}'),
                                            initialValue: s.meters[i],
                                            decoration: InputDecoration(
                                                labelText:
                                                    'Polymeter lớp ${i + 1}'),
                                            items: [
                                              for (var n = 2; n <= 9; n++)
                                                DropdownMenuItem(
                                                    value: n,
                                                    child: Text('$n phách'))
                                            ],
                                            onChanged: (v) {
                                              if (v != null) {
                                                final meters = [...s.meters];
                                                meters[i] = v;
                                                _configure(s.copyWith(
                                                    mode: RhythmMode.polymeter,
                                                    meters: meters));
                                              }
                                            }),
                                      Text(
                                          'Các đầu ô nhịp trùng sau ${PolymeterController.alignment(s.meters)} phách; vòng hiển thị điểm giao tại 12 giờ.'),
                                      Wrap(spacing: 8, children: [
                                        TextButton(
                                            onPressed: s.meters.length < 4
                                                ? () => _configure(s.copyWith(
                                                    mode: RhythmMode.polymeter,
                                                    meters: [...s.meters, 5]))
                                                : null,
                                            child: const Text('Thêm lớp')),
                                        TextButton(
                                            onPressed: s.meters.length > 2
                                                ? () => _configure(s.copyWith(
                                                    meters: s.meters.sublist(0,
                                                        s.meters.length - 1)))
                                                : null,
                                            child: const Text('Bớt lớp')),
                                      ]),
                                    ])),
                          ]),
                      ExpansionTile(
                          title: const Text('Guitar Practice'),
                          initiallyExpanded: widget.practiceBlock != null ||
                              widget.practiceMode,
                          maintainState: true,
                          children: [
                            Padding(
                                padding: const EdgeInsets.all(DesignSpace.lg),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (widget.practiceBlock == null) ...[
                                        TextField(
                                            controller: _sequenceText,
                                            decoration: const InputDecoration(
                                                labelText:
                                                    'Chuỗi hợp âm (phân cách bằng dấu phẩy)'),
                                            maxLength: 150),
                                        TextButton(
                                            onPressed: () {
                                              final values = _sequenceText.text
                                                  .split(',')
                                                  .map((s) => s.trim())
                                                  .where((s) => s.isNotEmpty)
                                                  .toList();
                                              if (values.length >= 2 &&
                                                  values.length <= 12) {
                                                _metro.stop();
                                                setState(
                                                    () => _sequence = values);
                                              }
                                            },
                                            child: const Text('Áp dụng chuỗi')),
                                      ],
                                      ChordSwitchingPractice(
                                          initialBeatsPerChord:
                                              widget.initialBeatsPerChord,
                                          key: ValueKey((
                                            widget.practiceBlock?.id,
                                            _sequence.join(',')
                                          )),
                                          metro: _metro,
                                          sequence:
                                              widget.practiceBlock?.chords ??
                                                  _sequence,
                                          durationSeconds: widget.practiceBlock
                                                  ?.durationSeconds ??
                                              60,
                                          diagrams: widget.diagrams,
                                          onResult: widget.practiceBlock == null
                                              ? null
                                              : (result) =>
                                                  Navigator.of(context)
                                                      .pop(result)),
                                    ])),
                          ]),
                    ];
                    if (constraints.maxWidth < 820) {
                      return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: panels);
                    }
                    return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 5, child: panels.first),
                          const SizedBox(width: DesignSpace.xl),
                          Expanded(
                              flex: 4,
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: panels.skip(2).toList())),
                        ]);
                  }),
                ]))));
  }
}
