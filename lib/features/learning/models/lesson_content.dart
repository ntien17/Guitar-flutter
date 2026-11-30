// Public DTO only. Quiz answer keys/explanations are server/Admin-only.
enum LessonBlockType { text, image, chord, quiz, practice, unsupported }

class LessonContent {
  const LessonContent({required this.version, required this.blocks});
  final int version;
  final List<LessonContentBlock> blocks;
  factory LessonContent.fromJson(Map<String, dynamic> json) {
    final blocks = (json['blocks'] as List)
        .map((b) =>
            LessonContentBlock.fromJson(Map<String, dynamic>.from(b as Map)))
        .toList(growable: false);
    if (blocks.isEmpty ||
        blocks.length > 50 ||
        blocks.map((b) => b.id).toSet().length != blocks.length ||
        blocks.asMap().entries.any((e) => e.value.order != e.key)) {
      throw const FormatException('Invalid lesson block order/IDs');
    }
    return LessonContent(
        version: json['version'] as int, blocks: List.unmodifiable(blocks));
  }
}

sealed class LessonContentBlock {
  const LessonContentBlock(this.id, this.order, this.type);
  final String id;
  final int order;
  final LessonBlockType type;
  factory LessonContentBlock.fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String, order = json['order'] as int;
    final data = Map<String, dynamic>.from(json['data'] as Map);
    switch (json['type']) {
      case 'text':
        return TextLessonBlock(
            id, order, data['title'] as String, data['text'] as String);
      case 'image':
        return ImageLessonBlock(id, order, data['media_id'] as String,
            data['alt'] as String, data['caption'] as String);
      case 'chord':
        return ChordLessonBlock(
            id,
            order,
            data['name'] as String,
            List<int>.unmodifiable(data['positions'] as List),
            List<int>.unmodifiable(data['fingers'] as List),
            data['base_fret'] as int,
            data['instructions'] as String);
      case 'quiz':
        if (data.containsKey('correct_option_id') ||
            data.containsKey('explanation')) {
          throw const FormatException(
              'Private quiz fields received in public DTO');
        }
        return QuizLessonBlock(
            id,
            order,
            data['question'] as String,
            List.unmodifiable((data['options'] as List).map(
                (o) => QuizOption(o['id'] as String, o['text'] as String))));
      case 'practice':
        return PracticeLessonBlock(
            id,
            order,
            data['title'] as String,
            data['duration_seconds'] as int,
            List<String>.unmodifiable(data['chords'] as List),
            data['target_changes'] as int,
            data['instructions'] as String);
      default:
        return UnsupportedLessonBlock(id, order);
    }
  }
}

class TextLessonBlock extends LessonContentBlock {
  const TextLessonBlock(String id, int order, this.title, this.text)
      : super(id, order, LessonBlockType.text);
  final String title, text;
}

class ImageLessonBlock extends LessonContentBlock {
  const ImageLessonBlock(
      String id, int order, this.mediaId, this.alt, this.caption)
      : super(id, order, LessonBlockType.image);
  final String mediaId, alt, caption;
}

class ChordLessonBlock extends LessonContentBlock {
  const ChordLessonBlock(String id, int order, this.name, this.positions,
      this.fingers, this.baseFret, this.instructions)
      : super(id, order, LessonBlockType.chord);
  final String name, instructions;
  final List<int> positions, fingers;
  final int baseFret;
}

class QuizOption {
  const QuizOption(this.id, this.text);
  final String id, text;
}

class QuizLessonBlock extends LessonContentBlock {
  const QuizLessonBlock(String id, int order, this.question, this.options)
      : super(id, order, LessonBlockType.quiz);
  final String question;
  final List<QuizOption> options;
}

class PracticeLessonBlock extends LessonContentBlock {
  const PracticeLessonBlock(String id, int order, this.title,
      this.durationSeconds, this.chords, this.targetChanges, this.instructions)
      : super(id, order, LessonBlockType.practice);
  final String title, instructions;
  final int durationSeconds, targetChanges;
  final List<String> chords;
}

class UnsupportedLessonBlock extends LessonContentBlock {
  const UnsupportedLessonBlock(String id, int order)
      : super(id, order, LessonBlockType.unsupported);
}
