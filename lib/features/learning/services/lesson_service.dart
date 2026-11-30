import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../models/lesson_model.dart';

final lessonServiceProvider = Provider<LessonService>(
    (ref) => LessonService(ref.watch(apiClientProvider)));
final lessonLevelProvider = StateProvider<String>((ref) => '');
typedef LessonQuery = ({String userId, int page, String query});
typedef LessonIdentity = ({String userId, String id});
final lessonListProvider = FutureProvider.autoDispose
    .family<LessonPage, LessonQuery>((ref, query) => ref
        .watch(lessonServiceProvider)
        .list(
            userId: query.userId,
            page: query.page,
            query: query.query,
            level: ref.watch(lessonLevelProvider)));
final lessonDetailProvider = FutureProvider.autoDispose
    .family<LessonModel, LessonIdentity>((ref, key) => ref
        .watch(lessonServiceProvider)
        .detail(userId: key.userId, id: key.id));
final lessonImageProvider = FutureProvider.autoDispose
    .family<Uint8List, LessonIdentity>((ref, key) =>
        ref.watch(lessonServiceProvider).image(userId: key.userId, id: key.id));

class LessonService {
  LessonService(this.api);
  final ApiClient api;
  Future<LessonPage> list(
      {required String userId,
      int page = 1,
      String query = '',
      String level = ''}) async {
    final path = Uri(path: '/api/v1/lessons', queryParameters: {
      'page': '$page',
      'page_size': '12',
      'q': query,
      if (level.isNotEmpty) 'level': level
    }).toString();
    final result = await api.request('GET', path, expectedUserId: userId);
    final meta = result['meta'] as Map<String, dynamic>;
    final rows = (result['data'] as List)
        .map((row) => LessonModel.fromJson(row as Map<String, dynamic>));
    return LessonPage(
        lessons:
            List.unmodifiable(rows.where((row) => row.status == 'published')),
        page: meta['page'] as int,
        pageSize: meta['page_size'] as int,
        total: meta['total'] as int);
  }

  Future<LessonModel> detail(
      {required String userId, required String id}) async {
    final result = await api.request(
        'GET', '/api/v1/lessons/${Uri.encodeComponent(id)}',
        expectedUserId: userId);
    final row = LessonModel.fromJson(result['data'] as Map<String, dynamic>);
    if (row.status != 'published') {
      throw const ApiException('LESSON_NOT_FOUND', status: 404);
    }
    return row;
  }

  Future<Uint8List> image({required String userId, required String id}) =>
      api.image(id, expectedUserId: userId);
}
