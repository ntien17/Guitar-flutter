class PracticeSessionResult {
  const PracticeSessionResult(
      {required this.sequence,
      required this.elapsedMilliseconds,
      required this.expected,
      required this.successful,
      required this.beatsPerChord,
      required this.bpm});
  final List<String> sequence;
  final int elapsedMilliseconds, expected, successful, beatsPerChord, bpm;
  int get missed => (expected - successful).clamp(0, expected);
  Map<String, Object> toJson() => {
        'version': 1,
        'sequence': sequence,
        'elapsed_milliseconds': elapsedMilliseconds,
        'expected_changes': expected,
        'successful_changes': successful,
        'missed_changes': missed,
        'beats_per_chord': beatsPerChord,
        'bpm': bpm,
        'confirmation': 'manual'
      };
}
