import 'music_constants.dart';
export 'music_constants.dart';

int pitchMod(int n) => (n % 12 + 12) % 12;
const _natural = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11};
int _pitch(String n) => pitchMod(_natural[n[0]]! +
    (n.endsWith('#')
        ? 1
        : n.endsWith('b')
            ? -1
            : 0));

class ChordIdentity {
  ChordIdentity(this.name, this.root, this.quality, this.bass, this.notes);
  final String name, quality;
  final int root;
  final int? bass;
  final List<String> notes;
  String get key => '$root:$quality:${bass ?? ''}';
  List<int> get pitchClasses =>
      chordQualities[quality]!.map((n) => pitchMod(root + n)).toList();
  static ChordIdentity? parse(String value) {
    final input = value.trim().replaceAll('♯', '#').replaceAll('♭', 'b');
    final m = RegExp(
            r'^([A-G][#b]?)(maj7|m7|dim7|dim|aug|sus2|sus4|add9|m6|m|7|5|6|9|M7|\+|o7|o)?(?:/([A-G][#b]?))?$')
        .firstMatch(input);
    if (m == null) return null;
    final q = {'M7': 'maj7', '+': 'aug', 'o': 'dim', 'o7': 'dim7'}[m[2]] ??
        m[2] ??
        '';
    final root = _pitch(m[1]!), bass = m[3] == null ? null : _pitch(m[3]!);
    final intervals = chordQualities[q]!;
    final degrees = q == 'sus2'
        ? [1, 2, 5]
        : q == 'sus4'
            ? [1, 4, 5]
            : q == '5'
                ? [1, 5]
                : ['6', 'm6'].contains(q)
                    ? [1, 3, 5, 6]
                    : q == 'add9'
                        ? [1, 3, 5, 9]
                        : q == '9'
                            ? [1, 3, 5, 7, 9]
                            : intervals.length == 4
                                ? [1, 3, 5, 7]
                                : [1, 3, 5];
    const letters = 'CDEFGAB';
    final notes = <String>[];
    for (var i = 0; i < intervals.length; i++) {
      final letter = letters[(letters.indexOf(m[1]![0]) + degrees[i] - 1) % 7];
      var delta = pitchMod(root + intervals[i] - _natural[letter]!);
      if (delta > 6) delta -= 12;
      notes.add(
          letter + List.filled(delta.abs(), delta >= 0 ? '#' : 'b').join());
    }
    return ChordIdentity(
        m[1]! + q + (m[3] == null ? '' : '/${m[3]}'), root, q, bass, notes);
  }

  String transpose(int semitones, {bool? preferFlats}) {
    if (pitchMod(semitones) == 0) return name;
    final labels = (preferFlats ?? name.contains('b')) ? flatNotes : sharpNotes;
    return '${labels[pitchMod(root + semitones)]}$quality${bass == null ? '' : '/${labels[pitchMod(bass! + semitones)]}'}';
  }
}

class Barre {
  const Barre(this.fret, this.fromString, this.toStringNumber, this.finger);
  final int fret, fromString, toStringNumber, finger;
  factory Barre.fromJson(Map<String, dynamic> v) => Barre(v['fret'] as int,
      v['from_string'] as int, v['to_string'] as int, v['finger'] as int);
}

List<Barre> inferBarres(List<int> frets, List<int> fingers) {
  final result = <Barre>[];
  for (var finger = 1; finger <= 4; finger++) {
    final indices = [
      for (var i = 0; i < 6; i++)
        if (fingers[i] == finger && frets[i] > 0) i
    ];
    if (indices.length > 1 &&
        indices.every((i) => frets[i] == frets[indices.first])) {
      result.add(Barre(
          frets[indices.first], 6 - indices.first, 6 - indices.last, finger));
    }
  }
  return result;
}

class ChordVoicing {
  ChordVoicing(
      {required this.frets,
      required this.fingers,
      required this.baseFret,
      this.id = '',
      this.chordId = '',
      this.difficulty = 'basic',
      this.position = 0,
      this.isDefault = false,
      this.notes = '',
      List<Barre>? barres})
      : barres = barres ??
            (frets.length == 6 && fingers.length == 6
                ? inferBarres(frets, fingers)
                : []);
  final List<int> frets, fingers;
  final int baseFret, position;
  final String id, chordId, difficulty, notes;
  final bool isDefault;
  final List<Barre> barres;
  factory ChordVoicing.fromJson(Map<String, dynamic> v) => ChordVoicing(
      id: '${v['id'] ?? ''}',
      chordId: '${v['chord_id'] ?? v['id'] ?? ''}',
      frets: List<int>.from(v['frets'] ?? v['positions'] ?? []),
      fingers: List<int>.from(v['fingers'] ?? []),
      baseFret: v['base_fret'] as int? ?? 1,
      difficulty: '${v['difficulty'] ?? v['level'] ?? 'basic'}',
      position: v['position'] as int? ?? 0,
      isDefault: v['is_default'] == true,
      notes: '${v['notes'] ?? ''}',
      barres: (v['barres'] as List?)
          ?.map((b) => Barre.fromJson(Map<String, dynamic>.from(b)))
          .toList());
  List<String> validate(String name) {
    final chord = ChordIdentity.parse(name), errors = <String>[];
    if (chord == null) return ['Tên hợp âm chưa được hỗ trợ.'];
    if (frets.length != 6 ||
        frets.any((f) => f < -1 || f > 24) ||
        fingers.length != 6 ||
        fingers.any((f) => f < 0 || f > 4) ||
        baseFret < 1 ||
        baseFret > 20) {
      return ['Thế bấm cần 6 dây và ngón hợp lệ.'];
    }
    const midi = [40, 45, 50, 55, 59, 64];
    final played = <int>[];
    for (var i = 0; i < 6; i++) {
      final f = frets[i];
      if (f > 0 && (f < baseFret || f > baseFret + 4)) {
        errors.add('Phím nằm ngoài cửa sổ 5 ngăn.');
      }
      if (f <= 0 ? fingers[i] != 0 : fingers[i] == 0) {
        errors.add('Ngón tay không khớp dây bấm.');
      }
      if (f >= 0) played.add(midi[i] + f);
    }
    final pcs = played.map(pitchMod).toSet();
    if (played.isEmpty) errors.add('Cần dây phát âm.');
    if (played.any((n) =>
        !chord.pitchClasses.contains(pitchMod(n)) &&
        pitchMod(n) != chord.bass)) {
      errors.add('Có nốt không thuộc hợp âm.');
    }
    if (chord.pitchClasses.any((n) => !pcs.contains(n))) {
      errors.add('Thế bấm thiếu nốt cấu thành.');
    }
    if (chord.bass != null &&
        played.isNotEmpty &&
        pitchMod(played.reduce((a, b) => a < b ? a : b)) != chord.bass) {
      errors.add('Nốt trầm nhất không đúng slash bass.');
    }
    for (var finger = 1; finger <= 4; finger++) {
      final indices = [
        for (var i = 0; i < 6; i++)
          if (fingers[i] == finger && frets[i] > 0) i
      ];
      if (indices.length > 1 &&
          !barres.any((b) =>
              b.finger == finger &&
              indices.every((i) =>
                  b.fret == frets[i] &&
                  6 - i <= b.fromString &&
                  6 - i >= b.toStringNumber))) {
        errors.add('Ngón lặp cần barre hợp lệ.');
      }
    }
    for (final b in barres) {
      if (b.fret < baseFret ||
          b.fret > baseFret + 4 ||
          b.finger < 1 ||
          b.finger > 4 ||
          b.toStringNumber < 1 ||
          b.fromString > 6 ||
          b.fromString <= b.toStringNumber) {
        errors.add('Barre không hợp lệ.');
        continue;
      }
      if ([6 - b.fromString, 6 - b.toStringNumber]
          .any((i) => frets[i] != b.fret || fingers[i] != b.finger)) {
        errors.add('Hai đầu barre phải đúng phím và ngón chặn.');
      }
      for (var i = 6 - b.fromString; i <= 6 - b.toStringNumber; i++) {
        if (frets[i] >= 0 && frets[i] < b.fret) {
          errors.add('Barre đi qua dây buông/phím thấp.');
        }
      }
    }
    return errors.toSet().toList();
  }
}
