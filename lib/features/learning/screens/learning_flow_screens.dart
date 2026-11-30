import 'dart:math';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/learning_repository.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/page_content.dart';

class ExerciseScreen extends ConsumerStatefulWidget {
  const ExerciseScreen({super.key, this.lessonId});
  final String? lessonId;
  @override
  ConsumerState<ExerciseScreen> createState() => _ExerciseState();
}

class _ExerciseState extends ConsumerState<ExerciseScreen> {
  String? _owner;
  final _audio = AudioPlayer();
  @override
  void dispose() {
    _audio.dispose();
    super.dispose();
  }

  int _index = 0, _correct = 0;
  String? _answer, _requestId;
  dynamic _result;
  bool _busy = false;
  String _uuid() {
    final r = Random.secure();
    final b = List.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 15) | 64;
    b[8] = (b[8] & 63) | 128;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  @override
  Widget build(BuildContext context) => LearningScaffold(
      title: 'Luyện tập kiến thức',
      child: LearningData(
          path:
              '/exercises?page_size=50${widget.lessonId == null ? '' : '&lesson_id=${widget.lessonId}'}',
          builder: (context, ref, uid, raw) {
            if (_owner != uid) {
              _owner = uid;
              _index = 0;
              _correct = 0;
              _answer = null;
              _requestId = null;
              _result = null;
              _busy = false;
            }
            final questions = raw as List;
            if (questions.isEmpty) {
              return const PageContent(children: [
                Icon(Icons.auto_stories_outlined, size: 60),
                SizedBox(height: 20),
                Text('Chưa có câu hỏi được xuất bản cho nội dung này.')
              ]);
            }
            if (_index >= questions.length) {
              return PageContent(children: [
                const Icon(Icons.emoji_events_rounded,
                    size: 80, color: Colors.amber),
                const SizedBox(height: 24),
                Text('Bạn đã hoàn thành!',
                    style: Theme.of(context).textTheme.headlineMedium),
                Text(
                    '$_correct/${questions.length} câu đúng · ${(_correct * 100 / questions.length).round()}%'),
                const Text(
                    'Kết quả từng câu đã được chấm và lưu trên máy chủ.'),
                const SizedBox(height: 24),
                FilledButton(
                    onPressed: () => context.push('/statistics'),
                    child: const Text('Xem tiến độ')),
                TextButton(
                    onPressed: () => setState(() {
                          _index = 0;
                          _correct = 0;
                          _result = null;
                          _answer = null;
                          _requestId = null;
                        }),
                    child: const Text('Luyện lại'))
              ]);
            }
            final q = questions[_index];
            final options = q['options'];
            if (options is! List || options.length < 2) {
              return const PageContent(children: [
                Text(
                    'Câu hỏi này chưa đủ đáp án. Admin cần kiểm tra nội dung trước khi xuất bản.')
              ]);
            }
            return PageContent(children: [
              LinearProgressIndicator(value: (_index + 1) / questions.length),
              const SizedBox(height: 12),
              Text('Câu ${_index + 1}/${questions.length}'),
              const SizedBox(height: 24),
              Text('${q['question_text']}',
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 16),
              if (q['from_chord'] != null)
                Text(
                    'Chuyển hợp âm: ${q['from_chord']} → ${q['to_chord'] ?? ''}'),
              if (q['audio_url'] is String &&
                  q['audio_url'].startsWith('https://'))
                TextButton.icon(
                    onPressed: () => runLearningAction(
                        context, () => _audio.play(UrlSource(q['audio_url'])),
                        success: 'Đang phát âm thanh.'),
                    icon: const Icon(Icons.volume_up),
                    label: const Text('Nghe mẫu')),
              for (final option in options)
                Card(
                    child: ListTile(
                        leading: Icon(_answer == option
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off),
                        title: Text('$option'),
                        selected: _answer == option,
                        onTap: _result != null || _busy
                            ? null
                            : () => setState(() {
                                  _answer = '$option';
                                  _requestId = null;
                                }))),
              const SizedBox(height: 20),
              if (_result == null)
                FilledButton(
                    onPressed: _answer == null || _busy
                        ? null
                        : () async {
                            setState(() {
                              _busy = true;
                              _requestId ??= _uuid();
                            });
                            await runLearningAction(context, () async {
                              final response = await ref
                                  .read(learningRepositoryProvider)
                                  .send('/exercises/${q['id']}/answer', uid,
                                      body: {
                                    'answer': _answer,
                                    'request_id': _requestId
                                  });
                              if (!mounted) return;
                              setState(() {
                                _result = response;
                                if (response['is_correct'] == true) _correct++;
                              });
                              ref.invalidate(learningDataProvider(
                                  (userId: uid, path: '/me/progress')));
                              ref.invalidate(learningDataProvider(
                                  (userId: uid, path: '/me/overview')));
                            }, success: 'Đã chấm điểm.');
                            if (mounted) setState(() => _busy = false);
                          },
                    child: Text(_busy ? 'Đang chấm…' : 'Kiểm tra đáp án')),
              if (_result != null) ...[
                Card(
                    color: _result['is_correct'] == true
                        ? Colors.green.shade50
                        : Colors.orange.shade50,
                    child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  _result['is_correct'] == true
                                      ? 'Chính xác!'
                                      : 'Cùng ghi nhớ nhé',
                                  style:
                                      Theme.of(context).textTheme.titleLarge),
                              Text('Đáp án: ${_result['correct_answer']}'),
                              Text('${_result['explanation'] ?? ''}')
                            ]))),
                FilledButton(
                    onPressed: () => setState(() {
                          _index++;
                          _answer = null;
                          _requestId = null;
                          _result = null;
                        }),
                    child: Text(_index == questions.length - 1
                        ? 'Xem kết quả'
                        : 'Câu tiếp theo'))
              ]
            ]);
          }));
}

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});
  @override
  Widget build(BuildContext context) => LearningScaffold(
      title: 'Hành trình của bạn',
      child: LearningData(
          path: '/me/progress',
          builder: (context, ref, uid, d) => PageContent(children: [
                Text('Từng bước nhỏ, tiến bộ mỗi ngày',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 20),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  MetricCard(
                      label: 'Bài đã học',
                      value: '${d['completed_lessons']}/${d['total_lessons']}',
                      icon: Icons.school),
                  MetricCard(
                      label: 'Phút luyện',
                      value: '${d['practice_minutes']}',
                      icon: Icons.timer),
                  MetricCard(
                      label: 'Điểm bài tập',
                      value: '${d['average_score']}%',
                      icon: Icons.star)
                ]),
                const SectionHeading('Bài học của bạn'),
                if ((d['lessons'] as List).isEmpty)
                  const Text('Chưa có bài học được xuất bản.'),
                for (final l in d['lessons'])
                  Card(
                      child: ListTile(
                          leading: Icon(l['is_completed'] == true
                              ? Icons.check_circle
                              : Icons.play_circle_outline),
                          title: Text('${l['title']}'),
                          subtitle: Text(l['is_completed'] == true
                              ? 'Đã hoàn thành'
                              : 'Tiếp tục học'),
                          onTap: () => context
                              .push('/lessons/${l['lesson_id']}/learn'))),
                const SectionHeading('Kết quả bài tập'),
                if ((d['attempts'] as List).isEmpty)
                  const Text('Chưa có kết quả. Hãy thử một bài tập nhé.'),
                for (final a in (d['attempts'] as List).take(20))
                  ListTile(
                      leading: Icon(
                          a['is_correct'] == true ? Icons.check : Icons.close),
                      title: Text('${a['score']} điểm'),
                      subtitle: Text('${a['created_at']}')),
                const SectionHeading('Lịch sử luyện tập'),
                if ((d['practice'] as List).isEmpty)
                  const Text('Chưa có phiên luyện tập.'),
                for (final s in (d['practice'] as List).take(20))
                  ListTile(
                      leading: const Icon(Icons.music_note),
                      title: Text('${s['notes'] ?? s['exercise_type']}'),
                      subtitle: Text(
                          '${s['duration_seconds']} giây · ${s['practiced_at']}')),
                const SizedBox(height: 16),
                const Text(
                    'Thống kê thời gian và điểm dựa trên tối đa 1.000 bản ghi gần nhất.')
              ])));
}
