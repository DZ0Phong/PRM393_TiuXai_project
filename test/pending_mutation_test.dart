import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tai_xiu_realtime/core/pending_mutation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'Giữ requestId và payload khi tạo lại store; cách ly theo UID',
    () async {
      final first = PendingMutationStore();
      final intent = <String, dynamic>{
        'name': 'adjustBalance',
        'data': {
          'requestId': 'same-request-123',
          'uid': 'target',
          'delta': 100,
          'reason': 'Điều chỉnh thử nghiệm',
        },
      };
      await first.save('alice', intent);
      final reopened = PendingMutationStore();
      expect(await reopened.load('alice'), intent);
      expect(await reopened.load('bob'), isNull);
      await reopened.save('bob', {
        'name': 'adjustBalance',
        'data': {'requestId': 'bob-request-123'},
      });
      await reopened.clear('alice');
      expect(await first.load('alice'), isNull);
      expect(
        (await first.load('bob'))?['data']['requestId'],
        'bob-request-123',
      );
    },
  );
  test('Concurrent saves cannot replace the first requestId', () async {
    final first = {
      'name': 'placeBet',
      'data': {'requestId': 'first'},
    };
    final second = {
      'name': 'placeBet',
      'data': {'requestId': 'second'},
    };
    final results = await Future.wait([
      PendingMutationStore()
          .save('alice', first)
          .then<Object>((_) => 'saved', onError: (Object error) => error),
      PendingMutationStore()
          .save('alice', second)
          .then<Object>((_) => 'saved', onError: (Object error) => error),
    ]);
    expect(results, contains('saved'));
    expect(results.whereType<StateError>(), hasLength(1));
    expect(await PendingMutationStore().load('alice'), first);
  });

  test('Không ghi đè requestId chưa xác nhận khi mở lại store', () async {
    final store = PendingMutationStore();
    final first = <String, dynamic>{
      'name': 'adjustBalance',
      'data': {
        'requestId': 'first-request-123',
        'uid': 'target',
        'delta': 100,
        'reason': 'Điều chỉnh thử nghiệm',
      },
    };
    await store.save('alice', first);
    await expectLater(
      PendingMutationStore().save('alice', {
        'name': 'adjustBalance',
        'data': {
          'requestId': 'second-request-123',
          'uid': 'target',
          'delta': 100,
          'reason': 'Điều chỉnh thử nghiệm',
        },
      }),
      throwsStateError,
    );
    expect(await store.load('alice'), first);
  });
  test('Clear of an old request cannot remove a newer receipt', () async {
    final store = PendingMutationStore();
    final first = {
      'name': 'placeBet',
      'data': {'requestId': 'first'},
    };
    final next = {
      'name': 'placeBet',
      'data': {'requestId': 'next'},
    };
    await store.save('alice', first);
    expect(await store.clear('alice', requestId: 'first'), isTrue);
    await store.save('alice', next);
    expect(await store.clear('alice', requestId: 'first'), isFalse);
    expect(await store.load('alice'), next);
  });

  test('Send waits for persistence and coalesces a duplicate retry', () async {
    final store = PendingMutationStore();
    final operation = {
      'name': 'placeBet',
      'data': {'requestId': 'first'},
    };
    final gate = Completer<void>();
    var calls = 0;
    Future<void> send() async {
      calls++;
      await gate.future;
    }

    final unsaved = store.sendSaved('alice', operation, send);
    await expectLater(unsaved, throwsStateError);
    expect(calls, 0);
    await store.save('alice', operation);
    final first = store.sendSaved('alice', operation, send);
    final retry = store.sendSaved('alice', operation, send);
    await Future<void>.delayed(const Duration(milliseconds: 1));
    expect(calls, 1);
    gate.complete();
    await Future.wait([first, retry]);
    expect(calls, 1);
  });
}
