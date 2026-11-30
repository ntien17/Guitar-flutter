// Contract tests only; fixtures are not production assets or Development data.
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_learning/features/learning/models/lesson_content.dart';
import 'package:guitar_learning/features/learning/models/lesson_model.dart';

Map<String, dynamic> author() =>
    jsonDecode(File('test/fixtures/lesson_content.v1.json').readAsStringSync())
        as Map<String, dynamic>;
Map<String, dynamic> publishedContent() {
  final doc = author();
  for (final block in doc['blocks'] as List) {
    if (block['type'] == 'quiz') {
      (block['data'] as Map).remove('correct_option_id');
      (block['data'] as Map).remove('explanation');
    }
  }
  return doc;
}

void main() {
  test('Public contract decodes all five typed blocks in stable order', () {
    final doc = LessonContent.fromJson(publishedContent());
    expect(doc.version, 1);
    expect(doc.blocks.map((b) => b.type), [
      LessonBlockType.text,
      LessonBlockType.image,
      LessonBlockType.chord,
      LessonBlockType.quiz,
      LessonBlockType.practice
    ]);
    expect((doc.blocks[0] as TextLessonBlock).title, 'Tư thế tập');
    expect((doc.blocks[1] as ImageLessonBlock).mediaId,
        '88888888-8888-4888-8888-888888888888');
    expect((doc.blocks[2] as ChordLessonBlock).positions, [-1, 3, 2, 0, 1, 0]);
    expect((doc.blocks[3] as QuizLessonBlock).options.length, 2);
    expect((doc.blocks[4] as PracticeLessonBlock).durationSeconds, 60);
    expect(() => doc.blocks.clear(), throwsUnsupportedError);
  });
  test('Public DTO refuses author-only quiz fields', () {
    expect(() => LessonContent.fromJson(author()), throwsFormatException);
  });
  test('Duplicate IDs, invalid order and empty document rejected', () {
    final duplicate = publishedContent();
    duplicate['blocks'][1]['id'] = duplicate['blocks'][0]['id'];
    expect(() => LessonContent.fromJson(duplicate), throwsFormatException);
    final order = publishedContent();
    order['blocks'][0]['order'] = 4;
    expect(() => LessonContent.fromJson(order), throwsFormatException);
    expect(() => LessonContent.fromJson({'version': 1, 'blocks': []}),
        throwsFormatException);
  });
  test(
      'Lesson model retains legacy Markdown and optionally attaches content DTO',
      () {
    final lesson = <String, dynamic>{
      'id': 'lesson',
      'title': 'Title',
      'topic': 'Chords',
      'level': 'basic',
      'duration_minutes': 15,
      'order_index': 0,
      'description': 'Description',
      'status': 'published',
      'content_markdown': 'Legacy instructions'
    };
    expect(LessonModel.fromJson(lesson).content, isNull);
    final model =
        LessonModel.fromJson({...lesson, 'content': publishedContent()});
    expect(model.contentMarkdown, 'Legacy instructions');
    expect(model.content!.blocks.length, 5);
  });
}
