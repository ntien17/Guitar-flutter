import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/lesson_service.dart';
import '../../../core/network/api_client.dart';

class LessonImage extends ConsumerWidget {
  const LessonImage(
      {super.key,
      required this.mediaId,
      required this.userId,
      this.height = 220,
      this.fit = BoxFit.cover});
  final String? mediaId;
  final String userId;
  final double height;
  final BoxFit fit;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget placeholder(Widget child) => Container(
        height: height,
        width: double.infinity,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Center(child: child));
    if (mediaId == null) {
      return placeholder(const Icon(Icons.music_note_outlined, size: 40));
    }
    final key = (userId: userId, id: mediaId!);
    return ref.watch(lessonImageProvider(key)).when(
        loading: () => placeholder(const CircularProgressIndicator()),
        error: (error, stack) =>
            placeholder(Column(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                  child: Text(apiErrorMessage(error),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis)),
              TextButton.icon(
                  onPressed: () => ref.invalidate(lessonImageProvider(key)),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tải lại ảnh')),
            ])),
        data: (bytes) => Image.memory(bytes,
            height: height,
            width: double.infinity,
            fit: fit,
            cacheWidth: height < 150 ? 300 : 1200,
            errorBuilder: (context, error, stack) =>
                placeholder(Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Chưa hiển thị được ảnh.'),
                  TextButton.icon(
                      onPressed: () => ref.invalidate(lessonImageProvider(key)),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tải lại ảnh')),
                ]))));
  }
}
