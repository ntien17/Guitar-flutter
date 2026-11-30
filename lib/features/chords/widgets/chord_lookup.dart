import 'package:flutter/material.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../core/theme/design_tokens.dart';
import '../models/chord_identity.dart';
import 'chord_diagram.dart';

Future<void> showChordSheet(BuildContext context,
        {String? id,
        required String name,
        void Function(String, ChordVoicing)? onSelected}) =>
    showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => FractionallySizedBox(
            heightFactor: .85,
            child: ChordLookup(id: id, name: name, onSelected: onSelected)));

class ChordLookup extends StatefulWidget {
  const ChordLookup(
      {super.key,
      this.id,
      required this.name,
      this.onSelected,
      this.embedded = false,
      this.preferredVoicingIds = const []});
  final String? id;
  final String name;
  final bool embedded;
  final List<String> preferredVoicingIds;
  final void Function(String, ChordVoicing)? onSelected;
  @override
  State<ChordLookup> createState() => _LookupState();
}

class _LookupState extends State<ChordLookup> {
  int? voice;
  @override
  void didUpdateWidget(covariant ChordLookup old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id || old.name != widget.name) voice = null;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.id == null) {
      return LearningData(
          path: '/chords',
          builder: (context, ref, uid, data) {
            final key = ChordIdentity.parse(widget.name)?.key;
            final rows = (data as List).where((row) =>
                key != null &&
                ChordIdentity.parse('${row['name']}')?.key == key);
            if (rows.isEmpty) {
              return Center(
                  child:
                      Text('Chưa có thế bấm ${widget.name} trong thư viện.'));
            }
            return ChordLookup(
                id: '${rows.first['id']}',
                name: widget.name,
                onSelected: widget.onSelected,
                embedded: widget.embedded,
                preferredVoicingIds: widget.preferredVoicingIds);
          });
    }
    return LearningData(
        path: '/chords/${widget.id}',
        builder: (context, ref, uid, data) {
          final rows = (data['voicings'] as List)
              .where((v) =>
                  '${v['id']}'.startsWith('legacy:') ||
                  v['is_published'] == true)
              .map((v) => ChordVoicing.fromJson(Map<String, dynamic>.from(v)))
              .toList();
          final identity = ChordIdentity.parse(widget.name),
              preferred = rows
                  .indexWhere((v) => widget.preferredVoicingIds.contains(v.id));
          final index = (voice ?? (preferred < 0 ? 0 : preferred))
              .clamp(0, rows.isEmpty ? 0 : rows.length - 1);
          final selected = rows.isEmpty ? null : rows[index];
          final content = Padding(
              padding: const EdgeInsets.all(DesignSpace.lg),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                          child: Text(widget.name,
                              style: Theme.of(context).textTheme.titleLarge)),
                      if (!widget.embedded)
                        IconButton(
                            tooltip: 'Đóng',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close))
                    ]),
                    Text(
                        'Nốt: ${identity?.notes.join(' · ') ?? 'Chưa hỗ trợ'}'),
                    if (data['extensions_available'] == false)
                      const Text(
                          'Hiện có default cũ. Voicing khác chờ schema Stage 7.'),
                    if (selected == null)
                      const Text('Chưa có thế bấm được xác minh')
                    else ...[
                      ChordDiagram(
                          name: widget.name,
                          voicing: selected,
                          full: !widget.embedded,
                          height: widget.embedded ? 210 : 260),
                      const Text(
                          'E A D G B e · X không đánh · O dây buông · barre: chặn nhiều dây.'),
                      DropdownButtonFormField<int>(
                          key: ValueKey(index),
                          initialValue: index,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Thế bấm'),
                          items: [
                            for (var i = 0; i < rows.length; i++)
                              DropdownMenuItem(
                                  value: i,
                                  child: Text(
                                      '${i + 1}. Ngăn ${rows[i].baseFret} · ${rows[i].difficulty}${rows[i].isDefault ? ' · default' : ''}',
                                      overflow: TextOverflow.ellipsis))
                          ],
                          onChanged: (v) => setState(() => voice = v)),
                      if (selected.notes.isNotEmpty) Text(selected.notes),
                      if (widget.onSelected != null)
                        FilledButton(
                            onPressed: selected.validate(widget.name).isEmpty
                                ? () {
                                    widget.onSelected!(widget.name, selected);
                                    if (!widget.embedded) {
                                      Navigator.pop(context);
                                    }
                                  }
                                : null,
                            child: const Text('Chọn thế bấm để luyện')),
                    ],
                  ]));
          return widget.embedded
              ? content
              : SingleChildScrollView(child: content);
        });
  }
}
