import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/design_tokens.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/learning_repository.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/page_content.dart';
import '../../../shared/widgets/loading_view.dart';
import '../../../shared/widgets/error_view.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chords/models/chord_identity.dart';
import '../../chords/widgets/chord_lookup.dart';
import '../../learning/models/lesson_content.dart';
import '../models/song_document.dart';
import '../services/song_service.dart';

class SongCatalogScreen extends ConsumerStatefulWidget {
  const SongCatalogScreen({super.key, this.id});
  final String? id;
  @override
  ConsumerState<SongCatalogScreen> createState() => _SongState();
}

class _SongState extends ConsumerState<SongCatalogScreen> {
  Timer? debounce;
  String query = '',
      genre = '',
      rhythm = '',
      keyFilter = '',
      difficulty = '',
      chordFilter = '',
      sort = 'title';
  int page = 1, transpose = 0;
  double fontSize = 18;
  final selected = <String>{};
  final chosen = <String, ChordVoicing>{};
  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SongCatalogScreen old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) {
      transpose = 0;
      selected.clear();
      chosen.clear();
      fontSize = 18;
    }
  }

  String shifted(String n) => ChordIdentity.parse(n)?.transpose(transpose) ?? n;
  void practice() {
    final values = selected.map(shifted).toList();
    context.push(
        '/metronome?${Uri(queryParameters: {
              'practice': 'true',
              'chords': values.join(',')
            }).query}',
        extra: [
          for (final source in selected)
            if (chosen[source] != null &&
                chosen[source]!.validate(shifted(source)).isEmpty)
              ChordLessonBlock(
                  chosen[source]!.chordId,
                  0,
                  shifted(source),
                  chosen[source]!.frets,
                  chosen[source]!.fingers,
                  chosen[source]!.baseFret,
                  '')
        ]);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.id != null) {
      return LearningScaffold(
          title: 'Cùng chơi một bài hát',
          child: LearningData(
              path: '/songs/${widget.id}',
              builder: (context, ref, uid, data) =>
                  detail(Map<String, dynamic>.from(data))));
    }
    final auth = ref.watch(authControllerProvider), uid = auth.userId;
    if (uid == null) {
      return LearningScaffold(
          title: 'Bài hát',
          child: PageContent(children: [
            const Text('Đăng nhập để xem các bài đã xuất bản.'),
            FilledButton(
                onPressed: () => context.push('/login?next=/songs'),
                child: const Text('Đăng nhập'))
          ]));
    }
    final args = {
      'page': '$page',
      'page_size': '12',
      'q': query,
      'sort': sort,
      if (genre.isNotEmpty) 'genre_id': genre,
      if (rhythm.isNotEmpty) 'rhythm_id': rhythm,
      if (keyFilter.isNotEmpty) 'key': keyFilter,
      if (difficulty.isNotEmpty) 'difficulty': difficulty,
      if (chordFilter.isNotEmpty) 'chords': chordFilter
    };
    final key =
        (userId: uid, path: '/songs?${Uri(queryParameters: args).query}');
    final data = ref.watch(songPageProvider(key));
    Widget taxonomy(
        String table, String label, String value, ValueChanged<String> change) {
      final k = (userId: uid, path: '/library/$table'),
          v = ref.watch(learningDataProvider(k));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DropdownButtonFormField<String>(
            key: ValueKey('$table-$value'),
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: [
              const DropdownMenuItem(value: '', child: Text('Tất cả')),
              for (final row in v.asData?.value as List? ?? [])
                DropdownMenuItem(
                    value: '${row['id']}', child: Text('${row['name']}'))
            ],
            onChanged: (s) => setState(() {
                  change(s ?? '');
                  page = 1;
                })),
        if (v.hasError)
          TextButton(
              onPressed: () => ref.invalidate(learningDataProvider(k)),
              child: Text('Tải lại $label')),
      ]);
    }

    return LearningScaffold(
        title: 'Thư viện bài hát',
        child: PageContent(children: [
          Text('Tìm một bài hát để cùng chơi',
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: DesignSpace.lg),
          TextField(
              maxLength: 100,
              decoration: const InputDecoration(
                  labelText: 'Tìm tên bài, ca sĩ, nhạc sĩ (không dấu)',
                  prefixIcon: Icon(Icons.search)),
              onChanged: (v) {
                debounce?.cancel();
                debounce = Timer(const Duration(milliseconds: 300), () {
                  if (mounted) {
                    setState(() {
                      query = v;
                      page = 1;
                    });
                  }
                });
              }),
          ExpansionTile(title: const Text('Bộ lọc bài hát'), children: [
            taxonomy('genres', 'Thể loại', genre, (v) => genre = v),
            const SizedBox(height: DesignSpace.lg),
            taxonomy('rhythms', 'Điệu đệm', rhythm, (v) => rhythm = v),
            const SizedBox(height: DesignSpace.lg),
            DropdownButtonFormField<String>(
                initialValue: '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Tone bản phối'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Tất cả')),
                  for (final n in sharpNotes)
                    for (final q in ['', 'm'])
                      DropdownMenuItem(value: n + q, child: Text(n + q))
                ],
                onChanged: (v) => setState(() {
                      keyFilter = v ?? '';
                      page = 1;
                    })),
            DropdownButtonFormField<String>(
                initialValue: '',
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Độ khó'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('Tất cả')),
                  for (final n in ['basic', 'intermediate', 'advanced'])
                    DropdownMenuItem(value: n, child: Text(n))
                ],
                onChanged: (v) => setState(() {
                      difficulty = v ?? '';
                      page = 1;
                    })),
            TextFormField(
                decoration:
                    const InputDecoration(labelText: 'Hợp âm cần có (C,Am,F)'),
                onFieldSubmitted: (v) => setState(() {
                      chordFilter = v.trim();
                      page = 1;
                    })),
          ]),
          const SizedBox(height: DesignSpace.lg),
          DropdownButtonFormField<String>(
              initialValue: sort,
              decoration: const InputDecoration(labelText: 'Sắp xếp'),
              items: const [
                DropdownMenuItem(value: 'title', child: Text('Tên A–Z')),
                DropdownMenuItem(value: 'updated', child: Text('Mới cập nhật'))
              ],
              onChanged: (v) => setState(() {
                    sort = v!;
                    page = 1;
                  })),
          const SizedBox(height: DesignSpace.xl),
          data.when(
              loading: () => const LoadingView(),
              error: (e, _) => ErrorView(
                  message: apiErrorMessage(e),
                  onRetry: () => ref.invalidate(songPageProvider(key))),
              data: (result) {
                final rows = result['data'] as List,
                    meta = result['meta'] as Map;
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (rows.isEmpty)
                        const Text('Chưa có bài hát phù hợp đã xuất bản.'),
                      for (final song in rows)
                        Card(
                            child: ListTile(
                                leading:
                                    const Icon(Icons.library_music_outlined),
                                title: Text('${song['title']}'),
                                subtitle: Text(
                                    '${song['artist']} · ${song['composer']}\n${song['arrangement_key']} · Capo ${song['default_capo']} · ${song['difficulty']}'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () =>
                                    context.push('/songs/${song['id']}'))),
                      Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TextButton(
                                onPressed: page <= 1
                                    ? null
                                    : () => setState(() => page--),
                                child: const Text('Trang trước')),
                            Text('Trang $page · ${meta['total']} bài'),
                            TextButton(
                                onPressed: page * 12 >= (meta['total'] as num)
                                    ? null
                                    : () => setState(() => page++),
                                child: const Text('Trang sau'))
                          ]),
                    ]);
              }),
        ]));
  }

  Widget detail(Map<String, dynamic> data) {
    final document = SongDocument.parse(data['content_raw'] as String? ?? ''),
        baseKey = ChordIdentity.parse('${data['arrangement_key']}');
    final names = document.chords.map(shifted).toList();
    return PageContent(children: [
      Text('${data['title']}',
          style: Theme.of(context).textTheme.headlineLarge),
      Text('Nhạc sĩ: ${data['composer']} · Ca sĩ: ${data['artist']}'),
      Text(
          'Tone bản thu: ${data['original_key']} · Bản phối mặc định: ${data['arrangement_key']} · Capo ${data['default_capo']}'),
      Text(
          'Điệu: ${data['rhythms']?['name'] ?? 'Chưa ghi'} · Thể loại: ${(data['song_genres'] as List? ?? []).map((g) => g['genres']?['name'] ?? '').join(', ')}'),
      if ('${data['description'] ?? ''}'.isNotEmpty)
        Text('${data['description']}'),
      const SizedBox(height: DesignSpace.xl),
      Text(
          'Tone đang hiển thị: ${baseKey?.transpose(transpose) ?? data['arrangement_key']}',
          key: const Key('song-current-key'),
          style: Theme.of(context).textTheme.titleLarge),
      Wrap(
          spacing: DesignSpace.sm,
          runSpacing: DesignSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton(
                onPressed: () => setState(() => transpose--),
                child: const Text('−1 nửa cung')),
            OutlinedButton(
                onPressed: () => setState(() => transpose++),
                child: const Text('+1 nửa cung')),
            TextButton(
                onPressed: () => setState(() {
                      transpose = 0;
                      selected.clear();
                    }),
                child: const Text('Reset tone')),
            IconButton(
                tooltip: 'Giảm cỡ chữ',
                onPressed:
                    fontSize <= 14 ? null : () => setState(() => fontSize -= 2),
                icon: const Icon(Icons.text_decrease)),
            IconButton(
                tooltip: 'Tăng cỡ chữ',
                onPressed:
                    fontSize >= 30 ? null : () => setState(() => fontSize += 2),
                icon: const Icon(Icons.text_increase)),
          ]),
      if (baseKey != null)
        DropdownButtonFormField<int>(
            key: ValueKey(transpose),
            initialValue: pitchMod(baseKey.root + transpose),
            decoration: const InputDecoration(labelText: 'Chọn tone hiển thị'),
            items: [
              for (var i = 0; i < 12; i++)
                DropdownMenuItem(
                    value: i, child: Text('${sharpNotes[i]}${baseKey.quality}'))
            ],
            onChanged: (v) => setState(() => transpose = v! - baseKey.root)),
      const Text(
          'Chuyển tone chỉ trong phiên xem, không đổi lời, bản phối lưu hoặc capo.'),
      ExpansionTile(title: const Text('Hợp âm guitar sử dụng'), children: [
        Wrap(spacing: DesignSpace.sm, runSpacing: DesignSpace.sm, children: [
          for (var i = 0; i < names.length; i++)
            FilterChip(
                label: Text(names[i]),
                selected: selected.contains(document.chords[i]),
                onSelected: (on) => setState(() {
                      if (on) {
                        selected.add(document.chords[i]);
                      } else {
                        selected.remove(document.chords[i]);
                      }
                    }))
        ]),
        Wrap(spacing: DesignSpace.md, runSpacing: DesignSpace.md, children: [
          for (var i = 0; i < names.length; i++)
            SizedBox(
                width: 260,
                child: Card(
                    child: ChordLookup(
                        key: ValueKey(names[i]),
                        name: names[i],
                        embedded: true,
                        preferredVoicingIds:
                            List<String>.from(data['voicing_ids'] ?? []),
                        onSelected: (name, v) => setState(() {
                              selected.add(document.chords[i]);
                              chosen[document.chords[i]] = v;
                            }))))
        ]),
        FilledButton.icon(
            onPressed: selected.length < 2 ? null : practice,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Luyện các hợp âm này')),
        const Text(
            'Chọn ít nhất hai hợp âm để luyện chuyển; nếu chưa có thế bấm trong thư viện, ứng dụng sẽ báo rõ.'),
      ]),
      const SizedBox(height: DesignSpace.xl),
      if (document.errors.isNotEmpty)
        const Text(
            'Nội dung có ký hiệu chưa được hỗ trợ; phần lời vẫn được giữ nguyên.'),
      for (final line in document.lines)
        Padding(
            padding: EdgeInsets.only(
                top: line.kind == 'section' ? DesignSpace.xl : DesignSpace.sm),
            child: LayoutBuilder(
                builder: (context, c) => Text.rich(TextSpan(
                        style: TextStyle(
                            fontSize: fontSize,
                            height: 1.7,
                            color: Theme.of(context).colorScheme.onSurface),
                        children: [
                          for (var i = 0; i < line.tokens.length; i++)
                            if (line.tokens[i].type == 'chord')
                              WidgetSpan(
                                  alignment: PlaceholderAlignment.bottom,
                                  child: ConstrainedBox(
                                      constraints:
                                          BoxConstraints(maxWidth: c.maxWidth),
                                      child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            TextButton(
                                                style: TextButton.styleFrom(
                                                    padding: EdgeInsets.zero),
                                                onPressed: () => showChordSheet(
                                                    context,
                                                    name: shifted(
                                                        line.tokens[i].value)),
                                                child: Text(
                                                    shifted(
                                                        line.tokens[i].value),
                                                    style: TextStyle(
                                                        fontSize: fontSize,
                                                        fontWeight:
                                                            FontWeight.bold))),
                                            Text(
                                                i + 1 < line.tokens.length &&
                                                        line.tokens[i + 1]
                                                                .type ==
                                                            'text'
                                                    ? line.tokens[i + 1].value
                                                    : ' ',
                                                style: TextStyle(
                                                    fontSize: fontSize,
                                                    height: 1.7)),
                                          ])))
                            else if (i == 0 ||
                                line.tokens[i - 1].type != 'chord')
                              TextSpan(
                                  text: line.tokens[i].value,
                                  style: line.kind == 'section'
                                      ? const TextStyle(
                                          fontWeight: FontWeight.bold)
                                      : null),
                          if (line.tokens.isEmpty) const TextSpan(text: ' '),
                        ])))),
      if ('${data['attribution'] ?? ''}'.isNotEmpty) ...[
        const SizedBox(height: DesignSpace.xl),
        Text('Ghi công: ${data['attribution']}')
      ],
    ]);
  }
}
