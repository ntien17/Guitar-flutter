import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../models/user_profile_model.dart';

final profileServiceProvider = Provider<ProfileService>(
    (ref) => ProfileService(ref.watch(apiClientProvider)));
final ownProfileProvider = FutureProvider.autoDispose
    .family<UserProfileModel?, String>(
        (ref, userId) => ref.watch(profileServiceProvider).get(userId: userId));

class ProfileService {
  ProfileService(this.api);
  final ApiClient api;
  Future<UserProfileModel?> get({String? userId}) async {
    final result =
        await api.request('GET', '/api/v1/me/profile', expectedUserId: userId);
    return result['data'] == null
        ? null
        : UserProfileModel.fromJson(result['data'] as Map<String, dynamic>);
  }

  Future<UserProfileModel> ensure({String? userId}) async =>
      UserProfileModel.fromJson((await api.request(
          'POST', '/api/v1/me/profile/ensure',
          expectedUserId: userId))['data'] as Map<String, dynamic>);
  Future<UserProfileModel> update(
          {required String userId,
          required String fullName,
          String? avatarUrl}) async =>
      UserProfileModel.fromJson((await api.request(
          'PATCH', '/api/v1/me/profile',
          expectedUserId: userId,
          body: {
            'full_name': fullName.trim(),
            'avatar_url': avatarUrl,
          }))['data'] as Map<String, dynamic>);
}
