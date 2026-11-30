import 'package:flutter/material.dart';
import '../../../core/theme/design_tokens.dart';
import '../models/lesson_model.dart';
import '../screens/lesson_image.dart';

/// Shared by the catalogue and the Home recommendations, with private API images.
class LessonCard extends StatelessWidget {
  const LessonCard(
      {super.key,
      required this.lesson,
      required this.userId,
      required this.onTap,
      this.completed = false});
  final LessonModel lesson;
  final String userId;
  final VoidCallback onTap;
  final bool completed;
  @override
  Widget build(BuildContext context) => Card(
      child: InkWell(
          onTap: onTap,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (lesson.coverMediaId != null)
              LessonImage(
                  mediaId: lesson.coverMediaId, userId: userId, height: 160),
            Padding(
                padding: const EdgeInsets.all(DesignSpace.lg),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                          spacing: DesignSpace.sm,
                          runSpacing: DesignSpace.sm,
                          children: [
                            Chip(label: Text(lesson.levelLabel)),
                            if (completed)
                              const Chip(
                                  avatar: Icon(Icons.check_circle_outline,
                                      size: DesignType.label),
                                  label: Text('Hoàn thành')),
                          ]),
                      const SizedBox(height: DesignSpace.sm),
                      Text(lesson.title,
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: DesignSpace.sm),
                      Text('${lesson.topic} · ${lesson.durationMinutes} phút'),
                      if (lesson.description.isNotEmpty) ...[
                        const SizedBox(height: DesignSpace.sm),
                        Text(lesson.description,
                            maxLines: 3, overflow: TextOverflow.ellipsis),
                      ],
                      const SizedBox(height: DesignSpace.lg),
                      Text('Xem bài học →',
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.primary)),
                    ])),
          ])));
}
