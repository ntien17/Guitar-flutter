/// Same physical mapping as shared/fretboard.mjs; verified with shared fixtures.
class FretboardGeometry {
  const FretboardGeometry(this.width, this.height,
      {this.start = 1, this.count = 5, this.flipped = false});
  final double width, height;
  final int start, count;
  final bool flipped;
  double get left => 16;
  double get right => width - 16;
  double get top => 28;
  double get bottom => height - 36;
  double get cell => (right - left) / count;
  double x(int fret) =>
      left +
      ((flipped ? fret - start : count - 1 - (fret - start)) + .5) * cell;
  double y(int index) => top + index * (bottom - top) / 5;
  double get nut => flipped ? left : right;
  ({int string, int fret})? hit(double px, double py) {
    final visual = ((px - left) / cell).floor(),
        index = ((py - top) / ((bottom - top) / 5)).round();
    if (px < left ||
        px >= right ||
        py < top - 24 ||
        py > bottom + 24 ||
        index < 0 ||
        index > 5) {
      return null;
    }
    return (
      string: 6 - index,
      fret: start + (flipped ? visual : count - 1 - visual)
    );
  }
}

const guitarStringLabels = [
  'E (6)',
  'A (5)',
  'D (4)',
  'G (3)',
  'B (2)',
  'e (1)'
];
