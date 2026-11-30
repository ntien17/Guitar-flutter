enum BeatAccent { accent, normal, mute }

enum MetronomeSound { click, wood, hat }

enum Subdivision {
  quarter(1, '1/4'),
  eighth(2, '1/8'),
  triplet(3, '1/8T'),
  sixteenth(4, '1/16');

  const Subdivision(this.parts, this.label);
  final int parts;
  final String label;
}

enum RhythmMode { normal, polyrhythm, polymeter }

class TimeSignature {
  const TimeSignature(this.beats, this.unit);
  final int beats, unit;
  String get label => '$beats/$unit';
  static const values = [
    TimeSignature(2, 4),
    TimeSignature(3, 4),
    TimeSignature(4, 4),
    TimeSignature(5, 4),
    TimeSignature(6, 8),
    TimeSignature(7, 8)
  ];
  String get grouping => beats == 6 && unit == 8
      ? '3 + 3'
      : beats == 7 && unit == 8
          ? '2 + 2 + 3'
          : '$beats';
}

class MetronomeSettings {
  MetronomeSettings(
      {int bpm = 120,
      this.signatureIndex = 2,
      this.subdivision = Subdivision.quarter,
      this.sound = MetronomeSound.click,
      double volume = .7,
      this.muted = false,
      this.mode = RhythmMode.normal,
      this.ratioIndex = 0,
      this.layerA = true,
      this.layerB = true,
      List<int> meters = const [3, 4],
      Map<String, List<BeatAccent>> accents = const {}})
      : bpm = bpm.clamp(20, 300),
        volume = volume.clamp(0, 1),
        meters = List.unmodifiable(meters),
        accents = Map.unmodifiable(accents
            .map((k, v) => MapEntry(k, List<BeatAccent>.unmodifiable(v))));
  final int bpm, signatureIndex, ratioIndex;
  final Subdivision subdivision;
  final MetronomeSound sound;
  final double volume;
  final bool muted, layerA, layerB;
  final RhythmMode mode;
  final List<int> meters;
  final Map<String, List<BeatAccent>> accents;
  TimeSignature get signature => TimeSignature.values[signatureIndex];
  List<BeatAccent> get beatAccents =>
      accents[signature.label] ??
      List.generate(signature.beats,
          (i) => i == 0 ? BeatAccent.accent : BeatAccent.normal);
  MetronomeSettings copyWith(
          {int? bpm,
          int? signatureIndex,
          Subdivision? subdivision,
          MetronomeSound? sound,
          double? volume,
          bool? muted,
          RhythmMode? mode,
          int? ratioIndex,
          bool? layerA,
          bool? layerB,
          List<int>? meters,
          Map<String, List<BeatAccent>>? accents}) =>
      MetronomeSettings(
          bpm: bpm ?? this.bpm,
          signatureIndex: signatureIndex ?? this.signatureIndex,
          subdivision: subdivision ?? this.subdivision,
          sound: sound ?? this.sound,
          volume: volume ?? this.volume,
          muted: muted ?? this.muted,
          mode: mode ?? this.mode,
          ratioIndex: ratioIndex ?? this.ratioIndex,
          layerA: layerA ?? this.layerA,
          layerB: layerB ?? this.layerB,
          meters: meters ?? this.meters,
          accents: accents ?? this.accents);
  MetronomeSettings cycleAccent(int index) {
    final beats = [...beatAccents];
    beats[index] = BeatAccent.values[(beats[index].index + 1) % 3];
    return copyWith(accents: {...accents, signature.label: beats});
  }

  Map<String, Object> toJson() => {
        'bpm': bpm,
        'signature': signatureIndex,
        'subdivision': subdivision.index,
        'sound': sound.index,
        'volume': volume,
        'muted': muted,
        'mode': mode.index,
        'ratio': ratioIndex,
        'layerA': layerA,
        'layerB': layerB,
        'meters': meters,
        'accents':
            accents.map((k, v) => MapEntry(k, v.map((a) => a.index).toList()))
      };
  static MetronomeSettings fromJson(Map<String, dynamic> data) {
    final signature = data['signature'] as int;
    final ratio = data['ratio'] as int;
    final meters = List<int>.from(data['meters'] as List);
    if (signature < 0 ||
        signature >= TimeSignature.values.length ||
        ratio < 0 ||
        ratio > 3 ||
        meters.length < 2 ||
        meters.length > 4 ||
        meters.any((m) => m < 2 || m > 9)) {
      throw const FormatException('Invalid metronome settings');
    }
    final accents = <String, List<BeatAccent>>{};
    for (final sig in TimeSignature.values) {
      final raw = (data['accents'] as Map)[sig.label];
      if (raw is List && raw.length == sig.beats) {
        accents[sig.label] =
            raw.map((v) => BeatAccent.values[v as int]).toList();
      }
    }
    return MetronomeSettings(
        bpm: data['bpm'] as int,
        signatureIndex: signature,
        subdivision: Subdivision.values[data['subdivision'] as int],
        sound: MetronomeSound.values[data['sound'] as int],
        volume: (data['volume'] as num).toDouble(),
        muted: data['muted'] as bool,
        mode: RhythmMode.values[data['mode'] as int],
        ratioIndex: ratio,
        layerA: data['layerA'] as bool,
        layerB: data['layerB'] as bool,
        meters: meters,
        accents: accents);
  }
}

class TapTempo {
  final _taps = <double>[];
  int? tap(double seconds) {
    if (_taps.isNotEmpty && (seconds - _taps.last > 2 || seconds <= _taps.last)) {
      _taps.clear();
    }
    _taps.add(seconds);
    if (_taps.length > 7) _taps.removeAt(0);
    if (_taps.length < 2) return null;
    final intervals = [
      for (var i = 1; i < _taps.length; i++) _taps[i] - _taps[i - 1]
    ]..sort();
    final mid = intervals.length ~/ 2;
    final median = intervals.length.isOdd
        ? intervals[mid]
        : (intervals[mid - 1] + intervals[mid]) / 2;
    return (60 / median).round().clamp(20, 300);
  }
}

class PolyrhythmController {
  static const ratios = [(3, 2), (3, 4), (5, 4), (7, 4)];
  static List<double> offsets(int pulses, int cycleBeats, int beat) => [
        for (var i = 0; i < pulses; i++)
          if ((i * cycleBeats / pulses).floor() == beat)
            i * cycleBeats / pulses - beat,
      ];
}

class PolymeterController {
  static int alignment(List<int> meters) =>
      meters.reduce((a, b) => a ~/ a.gcd(b) * b);
}

class GenreTempos {
  static const values = {
    'Dub': 72,
    'Hip-hop': 90,
    'Reggaeton': 95,
    'Cumbia': 96,
    'House': 124,
    'Minimal': 127,
    'Techno': 132,
    'DnB': 174
  };
}
