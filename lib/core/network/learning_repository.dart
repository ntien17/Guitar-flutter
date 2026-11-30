import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api_client.dart';

final learningRepositoryProvider =
    Provider((ref) => LearningRepository(ref.watch(apiClientProvider)));
typedef LearningResource = ({String userId, String path});
final learningDataProvider = FutureProvider.autoDispose
    .family<dynamic, LearningResource>((ref, resource) => ref
        .watch(learningRepositoryProvider)
        .get(resource.path, resource.userId));

class LearningRepository {
  LearningRepository(this.api);
  final ApiClient api;
  Future<dynamic> get(String path, String userId) async => (await api
      .request('GET', '/api/v1$path', expectedUserId: userId))['data'];
  Future<dynamic> send(String path, String userId,
          {String method = 'POST', Map<String, dynamic>? body}) async =>
      (await api.request(method, '/api/v1$path',
          body: body, expectedUserId: userId))['data'];
}
