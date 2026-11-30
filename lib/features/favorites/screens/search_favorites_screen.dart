import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/learning_repository.dart';
import '../../../shared/widgets/learning_ui.dart';
import '../../../shared/widgets/page_content.dart';

class SearchFavoritesScreen extends StatelessWidget {
  const SearchFavoritesScreen({super.key});
  @override
  Widget build(BuildContext context) => LearningData(
      path: '/me/favorites',
      builder: (context, ref, uid, raw) => PageContent(children: [
            Text('Góc yêu thích',
                style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 12),
            const Text('Những bài học và giai điệu bạn muốn quay lại.'),
            const SizedBox(height: 24),
            if ((raw as List).isEmpty) ...[
              const Icon(Icons.favorite_outline, size: 64),
              const Text('Chưa có mục yêu thích.', textAlign: TextAlign.center),
              TextButton(
                  onPressed: () => context.push('/lessons'),
                  child: const Text('Khám phá bài học'))
            ],
            for (final item in raw)
              Card(
                  child: ListTile(
                      title: Text('${item['title']}'),
                      subtitle: Text('${item['item_type_label']}'),
                      onTap: () => context.push(item['path']),
                      trailing: IconButton(
                          tooltip: 'Bỏ yêu thích',
                          icon: const Icon(Icons.favorite),
                          onPressed: () => runLearningAction(context, () async {
                                await ref.read(learningRepositoryProvider).send(
                                    '/me/favorites/${item['id']}', uid,
                                    method: 'DELETE');
                                ref.invalidate(learningDataProvider(
                                    (userId: uid, path: '/me/favorites')));
                              }, success: 'Đã bỏ yêu thích.'))))
          ]));
}
