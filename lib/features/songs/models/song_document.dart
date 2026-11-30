import '../../chords/models/chord_identity.dart';

class SongToken {
  const SongToken(this.type, this.value, this.offset);
  final String type, value;
  final int offset;
}

class SongLine {
  const SongLine(this.kind, this.tokens, this.ending);
  final String kind, ending;
  final List<SongToken> tokens;
}

class SongDocument {
  SongDocument(this.lines, this.chords, this.errors);
  final List<SongLine> lines;
  final List<String> chords;
  final List<Map<String, dynamic>> errors;
  static SongDocument parse(String source) {
    final lines = <SongLine>[],
        errors = <Map<String, dynamic>>[],
        chords = <String, String>{};
    var offset = 0;
    for (final match
        in RegExp(r'[^\r\n]*(?:\r\n|\r|\n|$)').allMatches(source)) {
      final raw = match[0]!;
      if (raw.isEmpty) continue;
      final ending = RegExp(r'(?:\r\n|\r|\n)$').firstMatch(raw)?[0] ?? '',
          body = raw.substring(0, raw.length - ending.length);
      final section = RegExp(
                  r'^\s*\[(Intro|Verse(?:\s+\d+)?|Chorus|Bridge|Outro|Điệp khúc)\]\s*$',
                  caseSensitive: false)
              .hasMatch(body) ||
          RegExp(r'^\s*\{(?:start_of_|end_of_)(?:chorus|verse|bridge).*\}\s*$')
              .hasMatch(body);
      final tokens = <SongToken>[];
      var cursor = 0;
      if (!section) {
        var open = -1;
        void bracketError(int at, String value) => errors.add({
              'line': lines.length + 1,
              'column': at + 1,
              'offset': offset + at,
              'value': value,
            });
        for (var i = 0; i < body.length; i++) {
          if (body[i] == '[') {
            if (open >= 0) bracketError(open, '[');
            open = i;
          } else if (body[i] == ']') {
            if (open < 0) bracketError(i, ']');
            open = -1;
          }
        }
        if (open >= 0) bracketError(open, '[');
      }
      if (section) {
        tokens.add(SongToken('text', body, offset));
      } else {
        for (final m in RegExp(r'\[([^\]\r\n]*)\]').allMatches(body)) {
          if (m.start > cursor) {
            tokens.add(SongToken(
                'text', body.substring(cursor, m.start), offset + cursor));
          }
          final chord = ChordIdentity.parse(m[1]!);
          if (chord != null) {
            tokens.add(SongToken('chord', m[1]!, offset + m.start));
            chords.putIfAbsent(chord.key, () => chord.name);
          } else {
            tokens.add(SongToken('text', m[0]!, offset + m.start));
            errors.add({
              'line': lines.length + 1,
              'column': m.start + 1,
              'offset': offset + m.start,
              'value': m[1]!
            });
          }
          cursor = m.end;
        }
        if (cursor < body.length) {
          tokens
              .add(SongToken('text', body.substring(cursor), offset + cursor));
        }
      }
      lines.add(SongLine(section ? 'section' : 'line', tokens, ending));
      offset += raw.length;
    }
    return SongDocument(lines, chords.values.toList(), errors);
  }
}
