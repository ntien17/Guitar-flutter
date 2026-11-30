import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/learning_repository.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../learning/models/lesson_content.dart';
import '../models/chord_identity.dart';
import '../widgets/chord_diagram.dart';
import '../widgets/chord_lookup.dart';

class ChordLibraryScreen extends StatefulWidget {
  const ChordLibraryScreen({super.key, this.name = ''});
  final String name;
  @override
  State<ChordLibraryScreen> createState() => _ChordsState();
}

class _ChordsState extends State<ChordLibraryScreen> {
  Widget chordCard(Map<String, dynamic> row) {
    final name = row['name'] as String;
    final preview = row['preview_voicing'];
    final voice = ChordVoicing.fromJson(
        preview is Map<String, dynamic> && preview['is_published'] == true
            ? preview
            : row);
    final playable = voice.frets.isNotEmpty && voice.validate(name).isEmpty;
    return Card(
        child: Padding(
            padding: const EdgeInsets.all(DesignSpace.lg),
            child: Column(children: [
              Text(name, style: Theme.of(context).textTheme.titleLarge),
              if (playable)
                ChordDiagram(name: name, voicing: voice)
              else
                const Text('Chưa có thế bấm được xác minh'),
              OutlinedButton(
                  onPressed: () => showChordSheet(context,
                      id: row['id'] as String, name: name, onSelected: choose),
                  child: const Text('Chi tiết / thế bấm khác')),
              TextButton(
                  onPressed: playable ? () => choose(name, voice) : null,
                  child: const Text('Chọn để luyện')),
            ])));
  }

  late final _search = TextEditingController(text: widget.name);
  int? root;
  String? quality;
  int bpm = 60, beats = 4;
  final selected = <({String name, ChordVoicing voicing})>[];
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void choose(String name, ChordVoicing voice) {
    if (voice.validate(name).isNotEmpty) return;
    final key = ChordIdentity.parse(name)!.key;
    setState(() {
      selected.removeWhere((v) => ChordIdentity.parse(v.name)?.key == key);
      if (selected.length < 12) selected.add((name: name, voicing: voice));
    });
  }

  void launch() {
    final q = Uri(queryParameters: {
      'practice': 'true',
      'chords': selected.map((s) => s.name).join(','),
      'bpm': '$bpm',
      'beats': '$beats'
    }).query;
    context.push('/metronome?$q', extra: [
      for (var i = 0; i < selected.length; i++)
        ChordLessonBlock(
            selected[i].voicing.chordId,
            i,
            selected[i].name,
            selected[i].voicing.frets,
            selected[i].voicing.fingers,
            selected[i].voicing.baseFret,
            '')
    ]);
  }

  @override
  Widget build(BuildContext context) => LearningScaffold(
      title: 'Thư viện hợp âm',
      child: LearningData(
          path: '/chords',
          builder: (context, ref, uid, data) {
            final rows = data as List;
            final query = _search.text.trim(),
                parsed = ChordIdentity.parse(query);
            final visible = rows.where((row) {
              final identity = ChordIdentity.parse('${row['name']}');
              return (root == null || identity?.root == root) &&
                  (quality == null || identity?.quality == quality) &&
                  (query.isEmpty ||
                      parsed != null && identity?.key == parsed.key ||
                      '${row['name']}'
                          .toLowerCase()
                          .contains(query.toLowerCase()));
            }).toList();
            final header = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                          onPressed: () {
                            ref.invalidate(learningDataProvider(
                                (userId: uid, path: '/chords')));
                            for (final row in rows) {
                              ref.invalidate(learningDataProvider(
                                  (userId: uid, path: '/chords/${row['id']}')));
                            }
                          },
                          icon: const Icon(Icons.refresh),
                          label: const Text('Làm mới thư viện'))),
                  Text('Tìm thế bấm, luyện từng hợp âm',
                      style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: DesignSpace.sm),
                  const Text(
                      'Dây 6 → 1: E A D G B e · X không đánh · O dây buông · số 1–4 là ngón tay.'),
                  const SizedBox(height: DesignSpace.lg),
                  TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                          labelText: 'Tìm hợp âm (A# hoặc Bb)',
                          prefixIcon: Icon(Icons.search))),
                  const SizedBox(height: DesignSpace.lg),
                  Wrap(
                      spacing: DesignSpace.sm,
                      runSpacing: DesignSpace.sm,
                      children: [
                        ChoiceChip(
                            label: const Text('Mọi nốt'),
                            selected: root == null,
                            onSelected: (_) => setState(() => root = null)),
                        for (final pc in [9, 10, 11, 0, 1, 2, 3, 4, 5, 6, 7, 8])
                          ChoiceChip(
                              label: Text(sharpNotes[pc] == flatNotes[pc]
                                  ? sharpNotes[pc]
                                  : '${sharpNotes[pc]}/${flatNotes[pc]}'),
                              selected: root == pc,
                              onSelected: (_) => setState(() => root = pc)),
                      ]),
                  const SizedBox(height: DesignSpace.lg),
                  DropdownButtonFormField<String>(
                      initialValue: 'all',
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Loại hợp âm'),
                      items: [
                        const DropdownMenuItem(
                            value: 'all', child: Text('Tất cả')),
                        for (final q in chordQualities.keys)
                          DropdownMenuItem(
                              value: q,
                              child: Text(q.isEmpty
                                  ? 'Trưởng (Major)'
                                  : q == 'm'
                                      ? 'Thứ (Minor)'
                                      : q))
                      ],
                      onChanged: (v) =>
                          setState(() => quality = v == 'all' ? null : v)),
                  if (selected.isNotEmpty) ...[
                    const SectionHeading('Chuỗi luyện tập đã chọn'),
                    for (var i = 0; i < selected.length; i++)
                      ListTile(
                          title: Text('${i + 1}. ${selected[i].name}'),
                          trailing: Wrap(children: [
                            IconButton(
                                tooltip: 'Đưa lên',
                                onPressed: i == 0
                                    ? null
                                    : () {
                                        setState(() {
                                          final v = selected.removeAt(i);
                                          selected.insert(i - 1, v);
                                        });
                                      },
                                icon: const Icon(Icons.arrow_upward)),
                            IconButton(
                                tooltip: 'Bỏ hợp âm',
                                onPressed: () =>
                                    setState(() => selected.removeAt(i)),
                                icon: const Icon(Icons.close)),
                          ])),
                    Wrap(
                        spacing: DesignSpace.lg,
                        runSpacing: DesignSpace.lg,
                        children: [
                          SizedBox(
                              width: 140,
                              child: DropdownButtonFormField<int>(
                                  initialValue: bpm,
                                  decoration:
                                      const InputDecoration(labelText: 'BPM'),
                                  items: [
                                    for (final n in [40, 60, 80, 100, 120, 160])
                                      DropdownMenuItem(
                                          value: n, child: Text('$n'))
                                  ],
                                  onChanged: (v) => setState(() => bpm = v!))),
                          SizedBox(
                              width: 150,
                              child: DropdownButtonFormField<int>(
                                  initialValue: beats,
                                  decoration: const InputDecoration(
                                      labelText: 'Phách / hợp âm'),
                                  items: [
                                    for (final n in [2, 4, 8, 16])
                                      DropdownMenuItem(
                                          value: n, child: Text('$n'))
                                  ],
                                  onChanged: (v) =>
                                      setState(() => beats = v!))),
                        ]),
                    const SizedBox(height: DesignSpace.lg),
                    FilledButton.icon(
                        onPressed: selected.length < 2 ? null : launch,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Bắt đầu luyện tập')),
                    if (selected.length < 2)
                      const Text('Chọn ít nhất hai hợp âm để chuyển hợp âm.'),
                  ],
                  const SectionHeading('Hợp âm trong thư viện'),
                  if (visible.isEmpty)
                    const EmptyState(
                        title: 'Chưa có hợp âm phù hợp.',
                        message:
                            'Chỉ hiển thị dữ liệu đã có trong API; không tự sinh thế bấm.'),
                ]);
            final padding =
                MediaQuery.sizeOf(context).width < DesignLayout.compact
                    ? DesignSpace.lg
                    : DesignSpace.xl;
            return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxWidth: DesignLayout.content),
                    child: LayoutBuilder(builder: (context, constraints) {
                      final available = constraints.maxWidth - 2 * padding;
                      final columns = (available / 210).floor().clamp(1, 4);
                      final width =
                          (available - (columns - 1) * DesignSpace.md) /
                              columns;
                      return ListView.builder(
                        padding: EdgeInsets.all(padding),
                        itemCount: 1 + (visible.length / columns).ceil(),
                        itemBuilder: (context, index) {
                          if (index == 0) return header;
                          final start = (index - 1) * columns;
                          return Padding(
                              padding:
                                  const EdgeInsets.only(bottom: DesignSpace.md),
                              child: Wrap(spacing: DesignSpace.md, children: [
                                for (int i = start;
                                    i < start + columns && i < visible.length;
                                    i++)
                                  SizedBox(
                                      width: width,
                                      child: chordCard(visible[i])),
                              ]));
                        },
                      );
                    })));
          }));
}
