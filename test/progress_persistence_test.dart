import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:guitar_learning/core/network/api_client.dart';
import 'package:guitar_learning/features/progress/services/progress_service.dart';
import 'package:guitar_learning/features/practice/models/practice_session_result.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
      'Account switch invalidates ownership synchronously, notifies after initialization',
      () async {
    final service =
        ProgressService((m, p, u, b) async => null, PreferencesProgressQueue());
    final notifications = <String?>[];
    service.addListener(() => notifications.add(service.userId));
    final first = service.switchUser('A');
    expect(service.userId, 'A');
    expect(notifications, isEmpty);
    final logout = service.switchUser(null);
    expect(service.userId, isNull);
    await Future.wait([first, logout]);
    expect(notifications, [null]);
    service.dispose();
  });
  test(
      'Slow network does not block durable enqueue or erase newly queued events',
      () async {
    final entered = Completer<void>(), response = Completer<dynamic>();
    var calls = 0;
    final ids = <String>[];
    final store = PreferencesProgressQueue();
    final service = ProgressService((m, p, u, b) async {
      calls++;
      ids.add(b!['operation_id'] as String);
      if (calls == 1) {
        entered.complete();
        return response.future;
      }
      return {'credited_ms': 0};
    }, store);
    await service.switchUser('A');
    final firstId = operationUuid(), secondId = operationUuid();
    final first = service.saveLesson('A', 'lesson', {'first'}, 0, firstId);
    await entered.future;
    final second = service.saveLesson('A', 'lesson', {'second'}, 0, secondId);
    // Wait for the local write, without releasing the pending HTTP response.
    for (var i = 0; i < 20 && (await store.load('A')).length < 2; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect((await store.load('A')).length, 2);
    response.complete({'credited_ms': 0});
    await first;
    await second;
    expect(ids, [firstId, secondId]);
    expect(await store.load('A'), isEmpty);
    service.dispose();
  });
  test('An empty success response cannot dequeue data or claim Saved',
      () async {
    final service =
        ProgressService((m, p, u, b) async => null, PreferencesProgressQueue());
    await service.switchUser('A');
    await service.saveLesson('A', 'lesson', {'a'}, 0, operationUuid());
    expect(service.state, ProgressSyncState.pending);
    expect((await PreferencesProgressQueue().load('A')).length, 1);
    service.dispose();
  });
  test(
      'Offline queue survives restart and retries the same UUID/body without token storage',
      () async {
    var online = false;
    final sent = <String>[];
    Future<dynamic> request(
        String m, String p, String uid, Map<String, dynamic>? body) async {
      if (!online) throw const ApiException('NETWORK_ERROR');
      sent.add(jsonEncode(body));
      return {'credited_ms': 0};
    }

    final first = ProgressService(request, PreferencesProgressQueue());
    await first.switchUser('A');
    final id = await first.begin('lesson', 'lesson');
    await first.saveLesson('A', 'lesson', {'block'}, 100, id);
    expect(first.state, ProgressSyncState.pending);
    final stored = await PreferencesProgressQueue().load('A');
    expect(stored.length, 1);
    expect(jsonEncode(stored), isNot(contains('access_token')));
    first.dispose();
    online = true;
    final restored = ProgressService(request, PreferencesProgressQueue());
    await restored.switchUser('A');
    expect(restored.state, ProgressSyncState.saved);
    expect(jsonDecode(sent.single)['operation_id'], id);
    expect(await PreferencesProgressQueue().load('A'), isEmpty);
    expect(restored.offlineTime, true);
    restored.dispose();
  });
  test('Logout and account switch never send another owner queue', () async {
    var online = false;
    final owners = <String>[];
    final service = ProgressService((m, p, u, b) async {
      if (!online) throw const ApiException('NETWORK_ERROR');
      owners.add(u);
      return {'credited_ms': 0};
    }, PreferencesProgressQueue());
    await service.switchUser('A');
    await service.saveLesson('A', 'lesson', {'a'}, 0, operationUuid());
    await service.switchUser(null);
    online = true;
    await service.sync();
    expect(owners, isEmpty);
    await service.switchUser('B');
    expect(owners, isEmpty);
    expect((await PreferencesProgressQueue().load('A')).length, 1);
    await service.switchUser('A');
    expect(owners, ['A']);
    service.dispose();
  });
  test(
      'Late acknowledgment during account switch stays under original owner for idempotent retry',
      () async {
    final response = Completer<dynamic>(), entered = Completer<void>();
    var first = true;
    final owners = <String>[];
    final service = ProgressService((m, p, u, b) async {
      owners.add(u);
      if (first) {
        first = false;
        entered.complete();
        return response.future;
      }
      return {'credited_ms': 0};
    }, PreferencesProgressQueue());
    await service.switchUser('A');
    final save = service.saveLesson('A', 'lesson', {'a'}, 0, operationUuid());
    await entered.future;
    final switched = service.switchUser('B');
    response.complete({'credited_ms': 0});
    await save;
    await switched;
    expect((await PreferencesProgressQueue().load('A')).length, 1);
    await service.switchUser('A');
    expect(owners, ['A', 'A']);
    service.dispose();
  });
  test(
      'Permanent conflict remains Failed and is never acknowledged or discarded',
      () async {
    final service = ProgressService(
        (m, p, u, b) async =>
            throw const ApiException('PROGRESS_CONFLICT', status: 409),
        PreferencesProgressQueue());
    await service.switchUser('A');
    await service.saveLesson('A', 'lesson', {'a'}, 0, operationUuid());
    expect(service.state, ProgressSyncState.failed);
    expect((await PreferencesProgressQueue().load('A')).length, 1);
    service.dispose();
  });
  test(
      'Practice result keeps manual semantics, active elapsed and stable operation UUID',
      () async {
    Map<String, dynamic>? saved;
    final service = ProgressService((m, p, u, b) async {
      saved = b;
      return {'credited_ms': 10000};
    }, PreferencesProgressQueue());
    await service.switchUser('A');
    final id = operationUuid();
    await service.savePractice(
        'A',
        const PracticeSessionResult(
            sequence: ['C', 'G'],
            elapsedMilliseconds: 10000,
            expected: 5,
            successful: 3,
            beatsPerChord: 4,
            bpm: 120),
        id);
    expect(saved!['operation_id'], id);
    expect(saved!['confirmation'], 'manual');
    expect(saved!['missed_changes'], 2);
    expect(saved!['elapsed_ms'], 10000);
    service.dispose();
  });
}
