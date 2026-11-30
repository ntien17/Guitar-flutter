import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_learning/features/chords/models/chord_identity.dart';
import 'package:guitar_learning/features/songs/models/song_document.dart';

void main() {
  final fixture =
      jsonDecode(File('test/fixtures/music_contract.json').readAsStringSync())
          as Map;
  test('Dart identity/enharmonic/theory matches shared JS contract', () {
    for (final row in fixture['identities']) {
      final chord = ChordIdentity.parse(row['input'])!;
      expect(chord.name, row['name']);
      expect(chord.key, row['key']);
      expect(chord.notes, row['notes']);
      expect(chord.pitchClasses, row['pitchClasses']);
    }
    expect(ChordIdentity.parse('Bb')!.key, ChordIdentity.parse('A#')!.key);
    expect(ChordIdentity.parse('Cdim7')!.notes, ['C', 'Eb', 'Gb', 'Bbb']);
    expect(ChordIdentity.parse('C13unknown'), isNull);
  });
  test('Transpose preserves quality and slash bass at +/-1, +/-2 and octave',
      () {
    for (final row in fixture['transposes']) {
      expect(ChordIdentity.parse(row['name'])!.transpose(row['by']),
          row['result']);
    }
  });
  test(
      'Parser preserves Unicode, whitespace, CRLF, sections and error positions',
      () {
    final document = SongDocument.parse(fixture['source']);
    expect(document.chords, fixture['document']['chords']);
    for (final malformed in ['[Am lyric', 'lyric ]', '[[Am] lyric']) {
      expect(SongDocument.parse(malformed).errors, isNotEmpty);
    }
    expect(document.errors, fixture['document']['errors']);
    final raw = document.lines
        .map((l) =>
            l.tokens
                .map((t) => t.type == 'chord' ? '[${t.value}]' : t.value)
                .join() +
            l.ending)
        .join();
    expect(raw, fixture['source']);
    expect(
        document.lines
            .map((l) => {
                  'kind': l.kind,
                  'tokens': l.tokens
                      .map((t) => {
                            'type': t.type,
                            'value': t.value,
                            'offset': t.offset
                          })
                      .toList(),
                  'ending': l.ending
                })
            .toList(),
        fixture['document']['lines']);
  });
  test('Voicings validate pitch classes, slash bass, fingers, barre and window',
      () {
    final c = ChordVoicing(
        frets: [-1, 3, 2, 0, 1, 0], fingers: [0, 3, 2, 0, 1, 0], baseFret: 1);
    expect(c.validate('C'), isEmpty);
    expect(c.validate('Cm'), isNotEmpty);
    expect(c.validate('C/E'), isNotEmpty);
    final f = ChordVoicing(
        frets: [1, 3, 3, 2, 1, 1], fingers: [1, 3, 4, 2, 1, 1], baseFret: 1);
    expect(f.barres.length, 1);
    expect(f.validate('F'), isEmpty);
    expect(
        ChordVoicing(
                frets: [0, 3, 2, 0, 1, 0],
                fingers: [0, 3, 2, 0, 1, 0],
                baseFret: 1)
            .validate('C/E'),
        isEmpty);
  });
}
