import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/network/api_client.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../practice/models/practice_session_result.dart';

enum ProgressSyncState { saved, saving, pending, failed }

String operationUuid() {
  final r = Random.secure();
  final b = List.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 15) | 64;
  b[8] = (b[8] & 63) | 128;
  final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

abstract interface class ProgressQueueStore {
  Future<List<Map<String, dynamic>>> load(String uid);
  Future<void> save(String uid, List<Map<String, dynamic>> queue);
}

class PreferencesProgressQueue implements ProgressQueueStore {
  String key(String uid) => 'learning.sync.v1.$uid';
  @override
  Future<List<Map<String, dynamic>>> load(String uid) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(key(uid));
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  @override
  Future<void> save(String uid, List<Map<String, dynamic>> queue) async {
    final p = await SharedPreferences.getInstance();
    if (!await p.setString(key(uid), jsonEncode(queue))) {
      throw StateError('Local persistence failed');
    }
  }
}

typedef ProgressRequest = Future<dynamic> Function(
    String method, String path, String uid, Map<String, dynamic>? body);

class ProgressService extends ChangeNotifier {
  ProgressService(this.request, this.store);
  final ProgressRequest request;
  final ProgressQueueStore store;
  String? userId;
  ProgressSyncState state = ProgressSyncState.saved;
  String? error;
  bool offlineTime = false;
  Future<void> _serial = Future.value();
  Future<void> _networkSerial = Future.value();
  bool _disposed = false;
  void _emit() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _lock(Future<void> Function() fn) {
    final next = _serial.then((_) => fn());
    _serial = next.catchError((Object _) {});
    return next;
  }

  Future<void> switchUser(String? uid) async {
    userId = uid;
    error = null;
    state = ProgressSyncState.saved;
    offlineTime = false;
    // Invalidate ownership immediately, but notify only after the Riverpod
    // lifecycle provider has finished initializing. A newer switch wins.
    await Future<void>.value();
    if (_disposed || userId != uid) return;
    _emit();
    if (uid != null) await sync();
  }

  Future<String> begin(String kind, String? lessonId) async {
    final id = operationUuid(), uid = userId;
    if (uid != null) {
      try {
        await request('POST', '/api/v1/progress/clock', uid,
            {'operation_id': id, 'kind': kind, 'lesson_id': lessonId});
      } catch (_) {
        /* Offline events remain valid, but receive no server time credit. */
      }
    }
    return id;
  }

  Future<void> enqueue(String uid, String path, Map<String, dynamic> body,
      {String method = 'POST'}) async {
    // Persist the owner captured at operation creation. Never reassign to the
    // current account if logout/account switching happens during a network wait.
    try {
      await _lock(() async {
        final queue = await store.load(uid);
        if (queue.length >= 1000) throw StateError('Sync queue full');
        final existing = queue
            .where((e) => e['body']['operation_id'] == body['operation_id']);
        if (existing.isNotEmpty &&
            jsonEncode(existing.first['body']) != jsonEncode(body)) {
          throw const ApiException('PROGRESS_CONFLICT', status: 409);
        }
        if (!queue
            .any((e) => e['body']['operation_id'] == body['operation_id'])) {
          queue.add({
            'path': path,
            'method': method,
            'body': jsonDecode(jsonEncode(body))
          });
          await store.save(uid, queue);
        }
        if (userId == uid) {
          state = ProgressSyncState.pending;
          _emit();
        }
      });
    } catch (e) {
      if (userId == uid) {
        state = ProgressSyncState.failed;
        error = 'Không lưu được hàng đợi trên thiết bị. Hãy thử lưu lại.';
        _emit();
      }
      rethrow;
    }
    await sync();
  }

  Future<void> saveLesson(String uid, String lessonId, Set<String> blocks,
          int elapsedMs, String operationId) =>
      enqueue(
          uid,
          '/api/v1/progress/lessons/$lessonId',
          {
            'operation_id': operationId,
            'completed_block_ids': blocks.toList()..sort(),
            'elapsed_ms': elapsedMs.clamp(0, 14400000)
          },
          method: 'PUT');
  Future<void> savePractice(String uid, PracticeSessionResult result, String id,
          {String? lessonId, String? blockId}) =>
      enqueue(uid, '/api/v1/progress/practice-sessions', {
        'operation_id': id,
        'lesson_id': lessonId,
        'practice_block_id': blockId,
        'chord_sequence': result.sequence,
        'bpm': result.bpm,
        'beats_per_chord': result.beatsPerChord,
        'elapsed_ms': result.elapsedMilliseconds,
        'expected_changes': result.expected,
        'successful_changes': result.successful,
        'missed_changes': result.missed,
        'confirmation': 'manual'
      });
  Future<void> sync() {
    final uid = userId;
    final next = _networkSerial.then((_) async {
      if (userId != uid) return;
      if (uid == null) return;
      try {
        var queue = <Map<String, dynamic>>[];
        await _lock(() async {
          queue = await store.load(uid);
        });
        while (queue.isNotEmpty && userId == uid) {
          state = ProgressSyncState.saving;
          error = null;
          _emit();
          final op = queue.first;
          final response = await request(
              op['method'] as String,
              op['path'] as String,
              uid,
              Map<String, dynamic>.from(op['body'] as Map));
          if (userId != uid) {
            return; // Retry acknowledgment safely under original owner later.
          }
          if (response is! Map || response['credited_ms'] is! num) {
            throw const ApiException('INVALID_PROGRESS_ACK', status: 503);
          }
          if (response['credited_ms'] == 0 &&
              (op['body']['elapsed_ms'] as num) > 0) {
            offlineTime = true;
          }
          await _lock(() async {
            // Enqueues can persist while the network is slow. Reload before
            // acknowledging so a stale snapshot cannot erase newer events.
            queue = await store.load(uid);
            queue.removeWhere((entry) =>
                entry['body']['operation_id'] == op['body']['operation_id']);
            await store.save(uid, queue);
          }); // Saved requires both server receipt and durable dequeue.
        }
        if (userId == uid) {
          state = queue.isEmpty
              ? ProgressSyncState.saved
              : ProgressSyncState.pending;
          _emit();
        }
      } catch (e) {
        if (userId == uid) {
          error = apiErrorMessage(e);
          state = e is ApiException && [403, 409, 422].contains(e.status)
              ? ProgressSyncState.failed
              : ProgressSyncState.pending;
          _emit();
        }
      }
    });
    _networkSerial = next.catchError((Object _) {});
    return next;
  }

  Future<dynamic> get(String resource) async {
    final uid = userId;
    if (uid == null) throw const ApiException('UNAUTHENTICATED', status: 401);
    final r = await request('GET', '/api/v1/progress/$resource', uid, null);
    if (userId != uid) throw const ApiException('SESSION_CHANGED', status: 401);
    return r;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

final progressServiceProvider = ChangeNotifierProvider<ProgressService>((ref) {
  final api = ref.watch(apiClientProvider);
  return ProgressService(
      (method, path, uid, body) async => (await api.request(method, path,
          expectedUserId: uid, body: body))['data'],
      PreferencesProgressQueue());
});
final progressLifecycleProvider = Provider<void>((ref) {
  final service = ref.watch(progressServiceProvider.notifier);
  ref.listen(
      authControllerProvider
          .select((s) => s.status == AuthStatus.signedIn ? s.userId : null),
      (_, uid) => unawaited(service.switchUser(uid)),
      fireImmediately: true);
  final timer = Timer.periodic(
      const Duration(seconds: 15), (_) => unawaited(service.sync()));
  ref.onDispose(timer.cancel);
});
