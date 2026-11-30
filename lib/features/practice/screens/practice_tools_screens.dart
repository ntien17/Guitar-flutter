import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/learning_repository.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/page_content.dart';
import '../services/string_tone_player.dart';
import '../services/tuner_dsp_service.dart';

class TunerScreen extends StatefulWidget {
  const TunerScreen({super.key});
  @override
  State<TunerScreen> createState() => _TunerState();
}

class _TunerState extends State<TunerScreen> with WidgetsBindingObserver {
  final _dsp = TunerDspService();
  final _tonePlayer = StringTonePlayer();
  StreamSubscription<TunerResult>? _sub;
  StreamSubscription<List<double>>? _waveSub;
  // Thứ tự hiển thị từ trái sang phải: E4 (1), B3 (2), G3 (3), D3 (4), A2 (5), E2 (6)
  static final _displayStrings =
      TunerDspService.standardStrings.reversed.toList();
  bool _autoDetect = true;
  int _string = _displayStrings.length - 1; // Mặc định E2 (dây 6)
  double _toleranceHz = TunerDspService.defaultToleranceHz;
  final Set<int> _tunedStrings = {};
  List<double> _waveform = List<double>.filled(44, 0.0);
  bool _running = false, _busy = false;
  TunerResult? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = _dsp.tunerStream.listen((r) {
      if (!mounted) return;
      setState(() {
        _result = r;
        if (_autoDetect && r.stringNumber != null) {
          final idx = _displayStrings
              .indexWhere((s) => s.stringNumber == r.stringNumber);
          if (idx >= 0) _string = idx;
        }
        if (r.isInTune && r.stringNumber != null) {
          _tunedStrings.add(r.stringNumber!);
        }
      });
    }, onError: (Object e) {
      if (mounted) {
        setState(() {
          _error = 'Microphone bị gián đoạn. Hãy thử lại.';
          _running = false;
        });
        _dsp.stopListening();
      }
    });
    _waveSub = _dsp.waveformStream.listen((samples) {
      if (!mounted) return;
      setState(() => _waveform = samples);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _dsp.stopListening();
      if (mounted) {
        setState(() {
          _running = false;
          _waveform = List<double>.filled(44, 0.0);
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _waveSub?.cancel();
    _dsp.dispose();
    _tonePlayer.dispose();
    super.dispose();
  }

  Future<void> toggle() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_running) {
        await _dsp.stopListening();
      } else {
        await _dsp.startListening(
            _autoDetect ? null : _displayStrings[_string].frequency,
            _toleranceHz);
      }
      if (mounted) {
        setState(() {
          _running = !_running;
          _result = null;
          if (!_running) _waveform = List<double>.filled(44, 0.0);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Không mở được microphone. Hãy cấp quyền; trên Web dùng HTTPS hoặc localhost.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onTapString(int index) {
    final spec = _displayStrings[index];
    unawaited(_tonePlayer.playFrequency(spec.frequency));
    setState(() {
      _string = index;
      if (!_autoDetect) _result = null;
    });
    if (_running && !_autoDetect) {
      _dsp.setTargetFrequency(spec.frequency);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeSpec = _displayStrings[_string];
    final targetFreq = _result?.targetFrequency ?? activeSpec.frequency;
    final activeLabel = _result?.noteName ?? activeSpec.noteName;
    final activeNum = _result?.stringNumber ?? activeSpec.stringNumber;
    final letterOnly = activeLabel.replaceAll(RegExp(r'[0-9]'), '');
    final isInTune = _result?.isInTune == true;

    const bgColor = Color(0xFFF6F8FB);
    const inkDark = Color(0xFF1E293B);
    const inkMuted = Color(0xFF64748B);
    const brandBlue = Color(0xFF0A84FF);
    const tunedGreen = Color(0xFF16A34A);
    final accentColor = isInTune ? tunedGreen : brandBlue;

    final centsOffset = _result == null
        ? 0.0
        : (1200.0 *
                (math.log(_result!.detectedFrequency / targetFreq) / math.ln2))
            .clamp(-50.0, 50.0);
    final diffText = _result == null
        ? null
        : '${_result!.diffHz >= 0 ? '+' : ''}${_result!.diffHz.toStringAsFixed(2)} Hz';

    return LearningScaffold(
      title: 'Định âm',
      child: ColoredBox(
        color: bgColor,
        child: PageContent(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0B0F172A),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome, color: brandBlue, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Tự động dò dây',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: inkDark,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: _autoDetect,
                    activeTrackColor: const Color(0xFF60A5FA),
                    activeThumbColor: brandBlue,
                    onChanged: _busy
                        ? null
                        : (val) {
                            setState(() {
                              _autoDetect = val;
                              _result = null;
                            });
                            if (_running) {
                              _dsp.setTargetFrequency(
                                val ? null : _displayStrings[_string].frequency,
                              );
                            }
                          },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            Center(
              child: GestureDetector(
                onTap: _busy ? null : toggle,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  width: 196,
                  height: 196,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(
                      color: _running
                          ? accentColor.withValues(alpha: 0.45)
                          : const Color(0xFFE2E8F0),
                      width: _running ? 3 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color:
                            (_running ? accentColor : const Color(0xFF0F172A))
                                .withValues(alpha: _running ? 0.16 : 0.08),
                        blurRadius: 32,
                        offset: const Offset(0, 12),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$letterOnly ($activeNum)',
                        style: const TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w800,
                          color: inkDark,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _busy
                            ? 'ĐANG MỞ MICRO...'
                            : !_running
                                ? 'CHẠM ĐỂ BẮT ĐẦU'
                                : _result == null
                                    ? 'ĐANG LẮNG NGHE...'
                                    : isInTune
                                        ? 'ĐÚNG CAO ĐỘ!'
                                        : _result!.status.toUpperCase(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          letterSpacing: 1.0,
                          fontWeight: FontWeight.w600,
                          color: isInTune ? tunedGreen : inkMuted,
                        ),
                      ),
                      if (diffText != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          diffText,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isInTune ? tunedGreen : brandBlue,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: _FrequencyCard(
                    label: 'Tần số hiện tại',
                    value: _result == null
                        ? '-- Hz'
                        : '${_result!.detectedFrequency.toStringAsFixed(2)} Hz',
                    highlightColor: isInTune ? tunedGreen : inkDark,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: _FrequencyCard(
                    label: 'Tần số chuẩn',
                    value: '${targetFreq.toStringAsFixed(2)} Hz',
                    highlightColor: inkDark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 58,
              child: CustomPaint(
                size: Size.infinite,
                painter: _TuningMeterPainter(
                  cents: centsOffset,
                  hasSignal: _result != null,
                  inTune: isInTune,
                  labelColor: inkMuted,
                  trackColor: const Color(0xFFCBD5E1),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 44,
              child: CustomPaint(
                size: Size.infinite,
                painter: _OscillationWavePainter(
                  samples: _waveform,
                  color: accentColor,
                  active: _running,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < _displayStrings.length; i++)
                  _StringCircleButton(
                    spec: _displayStrings[i],
                    selected: i == _string,
                    tuned:
                        _tunedStrings.contains(_displayStrings[i].stringNumber),
                    onTap: () => _onTapString(i),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFDC2626)),
                ),
              ),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  shape: const StadiumBorder(),
                  elevation: 0,
                  backgroundColor:
                      _running ? const Color(0xFFEF4444) : brandBlue,
                ),
                onPressed: _busy ? null : toggle,
                icon: Icon(_running ? Icons.stop_rounded : Icons.mic_rounded),
                label: Text(
                  _busy
                      ? 'ĐANG MỞ...'
                      : _running
                          ? 'DỪNG LẠI'
                          : 'BẮT ĐẦU',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Đã chuẩn ${_tunedStrings.length}/6 dây',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: inkMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Row(
                  children: [
                    for (final tol in [0.5, 1.2, 2.0])
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _busy
                              ? null
                              : () {
                                  setState(() => _toleranceHz = tol);
                                  if (_running) _dsp.setToleranceHz(tol);
                                },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: _toleranceHz == tol
                                  ? brandBlue.withValues(alpha: 0.12)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '±$tol Hz',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color:
                                    _toleranceHz == tol ? brandBlue : inkMuted,
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_tunedStrings.isNotEmpty)
                      IconButton(
                        tooltip: 'Đặt lại 6 dây',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _tunedStrings.clear()),
                        icon: const Icon(Icons.refresh,
                            size: 18, color: inkMuted),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FrequencyCard extends StatelessWidget {
  const _FrequencyCard({
    required this.label,
    required this.value,
    this.highlightColor,
  });

  final String label;
  final String value;
  final Color? highlightColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x090F172A),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: highlightColor ?? const Color(0xFF1E293B),
            ),
          ),
        ],
      ),
    );
  }
}

class _StringCircleButton extends StatelessWidget {
  const _StringCircleButton({
    required this.spec,
    required this.selected,
    required this.tuned,
    required this.onTap,
  });

  final GuitarStringSpec spec;
  final bool selected;
  final bool tuned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color:
                  selected ? const Color(0xFF1E293B) : const Color(0xFFEFF2F6),
              border: tuned && !selected
                  ? Border.all(color: const Color(0xFF16A34A), width: 1.8)
                  : null,
              boxShadow: selected
                  ? const [
                      BoxShadow(
                        color: Color(0x261E293B),
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              spec.noteName,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: selected ? Colors.white : const Color(0xFF334155),
              ),
            ),
          ),
          if (tuned)
            const Positioned(
              right: -2,
              top: -2,
              child: CircleAvatar(
                radius: 8,
                backgroundColor: Color(0xFF16A34A),
                child: Icon(Icons.check, size: 11, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}

class _OscillationWavePainter extends CustomPainter {
  const _OscillationWavePainter({
    required this.samples,
    required this.color,
    required this.active,
  });

  final List<double> samples;
  final Color color;
  final bool active;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    final axisPaint = Paint()
      ..color = color.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), axisPaint);

    if (samples.isEmpty) return;

    final path = Path();
    final stepX =
        samples.length > 1 ? size.width / (samples.length - 1) : size.width;
    for (int i = 0; i < samples.length; i++) {
      final x = i * stepX;
      final amp = active ? samples[i] : 0.0;
      final y = midY - amp * (size.height * 0.44);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        final prevX = (i - 1) * stepX;
        final prevAmp = active ? samples[i - 1] : 0.0;
        final prevY = midY - prevAmp * (size.height * 0.44);
        final cx = (prevX + x) / 2;
        path.cubicTo(cx, prevY, cx, y, x, y);
      }
    }

    final wavePaint = Paint()
      ..color = active ? color : color.withValues(alpha: 0.35)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, wavePaint);
  }

  @override
  bool shouldRepaint(covariant _OscillationWavePainter oldDelegate) =>
      oldDelegate.samples != samples ||
      oldDelegate.color != color ||
      oldDelegate.active != active;
}

class _TuningMeterPainter extends CustomPainter {
  const _TuningMeterPainter({
    required this.cents,
    required this.hasSignal,
    required this.inTune,
    required this.labelColor,
    required this.trackColor,
  });

  final double cents;
  final bool hasSignal;
  final bool inTune;
  final Color labelColor;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    const padX = 14.0;
    final trackW = size.width - padX * 2;
    final baseY = size.height - 10;
    final centerX = padX + trackW / 2;

    // Vùng xanh đạt chuẩn ở giữa
    final greenZoneW = trackW * 0.12;
    final zonePaint = Paint()
      ..color = const Color(0xFF16A34A).withValues(alpha: 0.12);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(centerX, baseY - 12),
          width: greenZoneW,
          height: 30,
        ),
        const Radius.circular(6),
      ),
      zonePaint,
    );

    // Đường trục ngang
    final linePaint = Paint()
      ..color = trackColor.withValues(alpha: 0.8)
      ..strokeWidth = 1.2;
    canvas.drawLine(
        Offset(padX, baseY), Offset(padX + trackW, baseY), linePaint);

    // Các vạch chia -50 .. 0 .. +50
    for (int i = -5; i <= 5; i++) {
      final x = centerX + (i / 5) * (trackW / 2);
      final isCenter = i == 0;
      final tickH = isCenter ? 18.0 : 8.0;
      canvas.drawLine(
        Offset(x, baseY - tickH),
        Offset(x, baseY),
        Paint()
          ..color = isCenter
              ? const Color(0xFF16A34A).withValues(alpha: 0.7)
              : trackColor
          ..strokeWidth = isCenter ? 2.0 : 1.0,
      );
    }

    // Nhãn -50, 0, +50
    void drawLabel(String text, double x) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(fontSize: 11, color: labelColor),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x - tp.width / 2, 0));
    }

    drawLabel('-50', padX + 6);
    drawLabel('0', centerX);
    drawLabel('+50', padX + trackW - 6);

    // Kim chỉ thị dao động thực
    if (hasSignal) {
      final ratio = (cents / 50.0).clamp(-1.0, 1.0);
      final needleX = centerX + ratio * (trackW / 2);
      final needleColor =
          inTune ? const Color(0xFF16A34A) : const Color(0xFF1D74F5);
      canvas.drawLine(
        Offset(needleX, baseY - 24),
        Offset(needleX, baseY + 4),
        Paint()
          ..color = needleColor
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        Offset(needleX, baseY - 24),
        4.5,
        Paint()..color = needleColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TuningMeterPainter oldDelegate) =>
      oldDelegate.cents != cents ||
      oldDelegate.hasSignal != hasSignal ||
      oldDelegate.inTune != inTune;
}

class PracticeSessionScreen extends ConsumerStatefulWidget {
  const PracticeSessionScreen({super.key});
  @override
  ConsumerState<PracticeSessionScreen> createState() => _PracticeState();
}

class _PracticeState extends ConsumerState<PracticeSessionScreen> {
  final _notes = TextEditingController();
  String _kind = 'free';
  bool _busy = false;
  Timer? _ticker;
  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LearningScaffold(
      title: 'Phòng luyện tập',
      child: LearningData(
          path: '/me/practice/active',
          builder: (context, ref, uid, active) {
            final start = active == null
                ? null
                : DateTime.tryParse('${active['practiced_at']}');
            final seconds = start == null
                ? 0
                : DateTime.now().difference(start).inSeconds.clamp(0, 14400);
            return PageContent(children: [
              Text('Dành một chút thời gian cho cây đàn',
                  style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              const Text(
                  'Chọn một mục tiêu: chuyển hợp âm hoặc giữ nhịp. Tập chậm trước khi tăng tốc.'),
              const SizedBox(height: 24),
              Wrap(spacing: 12, runSpacing: 12, children: [
                for (final t in [
                  (
                    'Chuyển hợp âm',
                    '/metronome?practice=true',
                    Icons.swap_horiz
                  ),
                  ('Luyện ngón & Scale', '/practice/scales', Icons.grid_4x4),
                  ('Hợp âm', '/chords', Icons.grid_on),
                  ('Đếm nhịp', '/metronome', Icons.timer),
                  ('Chỉnh dây', '/tuner', Icons.graphic_eq)
                ])
                  OutlinedButton.icon(
                      icon: Icon(t.$3),
                      label: Text(t.$1),
                      onPressed: () => context.push(t.$2))
              ]),
              const SizedBox(height: 24),
              const Text(
                  'Gợi ý: bắt đầu ở 60 BPM, chọn hai hợp âm quen thuộc và giữ tiếng đàn rõ. Kết quả chuyển hợp âm do bạn xác nhận thủ công.'),
              const SectionHeading('Phiên luyện tự do'),
              Text(
                  '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}',
                  style: Theme.of(context).textTheme.displayLarge,
                  textAlign: TextAlign.center),
              Text(
                  active == null
                      ? 'Sẵn sàng cho phiên mới'
                      : 'Phiên đang được ghi nhận',
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              if (active == null) ...[
                DropdownButtonFormField<String>(
                    initialValue: _kind,
                    decoration:
                        const InputDecoration(labelText: 'Nội dung luyện tập'),
                    items: const [
                      DropdownMenuItem(value: 'free', child: Text('Tự do')),
                      DropdownMenuItem(
                          value: 'chord_transition',
                          child: Text('Chuyển hợp âm')),
                      DropdownMenuItem(
                          value: 'metronome', child: Text('Giữ nhịp')),
                      DropdownMenuItem(value: 'tuner', child: Text('Chỉnh dây'))
                    ],
                    onChanged: (v) => setState(() => _kind = v!)),
                const SizedBox(height: 16),
                TextField(
                    controller: _notes,
                    maxLength: 500,
                    decoration:
                        const InputDecoration(labelText: 'Mục tiêu phiên này'))
              ],
              if (active != null)
                Text('${active['notes'] ?? active['exercise_type']}'),
              const SizedBox(height: 20),
              FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          await runLearningAction(context, () async {
                            await ref.read(learningRepositoryProvider).send(
                                active == null
                                    ? '/me/practice/start'
                                    : '/me/practice/${active['id']}/finish',
                                uid,
                                body: active == null
                                    ? {
                                        'exercise_type': _kind,
                                        'notes': _notes.text.trim()
                                      }
                                    : {});
                            for (final path in [
                              '/me/practice/active',
                              '/me/progress',
                              '/me/overview'
                            ]) {
                              ref.invalidate(learningDataProvider(
                                  (userId: uid, path: path)));
                            }
                          },
                              success: active == null
                                  ? 'Đã bắt đầu phiên.'
                                  : 'Đã lưu thời gian luyện tập.');
                          if (mounted) setState(() => _busy = false);
                        },
                  icon: Icon(active == null ? Icons.play_arrow : Icons.stop),
                  label: Text(_busy
                      ? 'Đang lưu…'
                      : active == null
                          ? 'Bắt đầu phiên'
                          : 'Kết thúc và lưu')),
              const SizedBox(height: 16),
              const Text(
                  'Máy chủ tính thời lượng từ lúc bắt đầu đến khi kết thúc, tối đa 4 giờ mỗi phiên. Phiên luyện tự do không chấm điểm.'),
              TextButton(
                  onPressed: () => context.push('/statistics'),
                  child: const Text('Xem lịch sử luyện tập')),
              const SectionHeading('Luyện tập gần đây'),
              ref
                  .watch(
                      learningDataProvider((userId: uid, path: '/me/overview')))
                  .when(
                      loading: () => const LinearProgressIndicator(),
                      error: (error, stack) => TextButton(
                          onPressed: () => ref.invalidate(learningDataProvider(
                              (userId: uid, path: '/me/overview'))),
                          child: const Text('Chưa tải được lịch sử · Thử lại')),
                      data: (data) {
                        final recent =
                            (data as Map)['recent_practice'] as List? ?? [];
                        if (recent.isEmpty) {
                          return const Text('Chưa có phiên luyện tập đã lưu.');
                        }
                        return Column(children: [
                          for (final row in recent.take(3))
                            ListTile(
                                leading: const Icon(Icons.history),
                                title: Text(
                                    '${row['label'] ?? row['exercise_type']}'),
                                subtitle: Text(
                                    '${row['duration_seconds'] ?? 0} giây'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => context.push('/statistics'))
                        ]);
                      }),
            ]);
          }));
}
