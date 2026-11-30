import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/learning_repository.dart';

// Preserve page metadata. LearningRepository.get intentionally returns only data.
final songPageProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, LearningResource>((ref, key) => ref
        .watch(apiClientProvider)
        .request('GET', '/api/v1${key.path}', expectedUserId: key.userId));
