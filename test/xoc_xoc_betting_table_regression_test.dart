import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tai_xiu_realtime/features/game/presentation/widgets/xoc_xoc/xoc_xoc_betting_table.dart';
import 'package:tai_xiu_realtime/core/pending_mutation.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });

  Future<void> showTable(
    WidgetTester tester, {
    required Future<void> Function(Map<String, int>) onPlaceBets,
    String roundId = 'round-one',
    int? balance = 50000,
    String status = 'open',
    bool enabled = true,
    Map<String, int> confirmedBets = const {},
    int? confirmedCredit,
  }) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: XocXocBettingTable(
              roundId: roundId,
              mode: 'quick',
              status: status,
              secondsLeft: 30,
              balance: balance,
              enabled: enabled,
              result: null,
              confirmedBets: confirmedBets,
              confirmedCredit: confirmedCredit,
              onPlaceBets: onPlaceBets,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pump();
  }

  Future<void> tapGate(WidgetTester tester, String label) =>
      tap(tester, find.text(label).first);

  Future<void> confirm(WidgetTester tester) =>
      tap(tester, find.textContaining('XÁC NHẬN CƯỢC'));

  testWidgets(
    'one chip on one gate, then all-in on another uses only the remainder',
    (tester) async {
      final calls = <(String, int)>[];
      Future<void> place(Map<String, int> stakes) async =>
          calls.addAll(stakes.entries.map((e) => (e.key, e.value)));
      await showTable(tester, onPlaceBets: place);

      await tapGate(tester, 'CHẴN');
      await tap(tester, find.text('ALL IN • 40.000 VNĐ'));
      await tapGate(tester, 'LẺ');
      expect(find.text('Chưa gửi: 10.000 VNĐ'), findsOneWidget);
      expect(find.text('Chưa gửi: 40.000 VNĐ'), findsOneWidget);
      await confirm(tester);

      expect(calls, [('chan', 10000), ('le', 40000)]);
      expect(find.text('Đã cược: 10.000 VNĐ'), findsOneWidget);
      expect(find.text('Đã cược: 40.000 VNĐ'), findsOneWidget);
      expect(find.textContaining('Chưa gửi:'), findsNothing);
    },
  );

  for (var count = 1; count <= 4; count++) {
    testWidgets('$count gate submission is a single request', (tester) async {
      final pending = Completer<void>();
      final calls = <Map<String, int>>[];
      Future<void> place(Map<String, int> stakes) {
        calls.add(Map.of(stakes));
        return pending.future;
      }

      await showTable(tester, onPlaceBets: place);
      const labels = ['CHẴN', 'LẺ', '3 ĐỎ 1 TRẮNG', '3 TRẮNG 1 ĐỎ'];
      const sides = ['chan', 'le', 'red3', 'white3'];
      for (final label in labels.take(count)) {
        await tapGate(tester, label);
      }
      await confirm(tester);
      expect(calls, [
        {for (final side in sides.take(count)) side: 10000},
      ]);
      expect(find.text('ĐANG GỬI...'), findsOneWidget);
      pending.complete();
      await tester.pump();
      expect(find.text('Đã cược: 10.000 VNĐ'), findsNWidgets(count));
      expect(find.textContaining('Chưa gửi:'), findsNothing);
      await confirm(tester);
      expect(calls.length, 1);
    });
  }

  testWidgets(
    'second submission in the same round preserves the first receipt',
    (tester) async {
      final calls = <(String, int)>[];
      Future<void> place(Map<String, int> stakes) async =>
          calls.addAll(stakes.entries.map((e) => (e.key, e.value)));
      await showTable(tester, onPlaceBets: place);
      await tapGate(tester, 'CHẴN');
      await confirm(tester);
      expect(calls, [('chan', 10000)]);

      // The wallet and confirmed-bet snapshots arrive after the first call.
      await showTable(
        tester,
        onPlaceBets: place,
        balance: 40000,
        confirmedBets: const {'chan': 10000},
      );
      expect(find.text('Đã cược: 10.000 VNĐ'), findsOneWidget);
      expect(find.text('Đã cược: 20.000 VNĐ'), findsNothing);
      await tapGate(tester, 'LẺ');
      await confirm(tester);
      expect(calls, [('chan', 10000), ('le', 10000)]);
      expect(find.text('Đã cược: 10.000 VNĐ'), findsNWidgets(2));
      expect(find.textContaining('Chưa gửi:'), findsNothing);
    },
  );

  testWidgets(
    'optimistic reserve survives stale wallet, catches up, and resets next round',
    (tester) async {
      final calls = <(String, int)>[];
      Future<void> place(Map<String, int> stakes) async =>
          calls.addAll(stakes.entries.map((e) => (e.key, e.value)));
      await showTable(tester, onPlaceBets: place, balance: 50000);
      await tapGate(tester, 'CHẴN');
      await confirm(tester);
      expect(calls, [('chan', 10000)]);

      // Parent has not received the wallet snapshot yet: do not re-spend 50k.
      await showTable(tester, onPlaceBets: place, balance: 50000);
      expect(find.text('40.000 VNĐ'), findsOneWidget);
      expect(find.text('ALL IN • 40.000 VNĐ'), findsOneWidget);
      await tap(tester, find.text('ALL IN • 40.000 VNĐ'));
      await tapGate(tester, 'LẺ');
      await confirm(tester);
      expect(calls, [('chan', 10000), ('le', 40000)]);
      expect(find.text('0 VNĐ'), findsOneWidget);
      expect(find.text('ALL IN • 0 VNĐ'), findsOneWidget);
      expect(find.textContaining('Chưa gửi:'), findsNothing);

      // Matching server snapshots should not restore stale funds or double count.
      await showTable(
        tester,
        onPlaceBets: place,
        balance: 0,
        confirmedBets: const {'chan': 10000, 'le': 40000},
      );
      expect(find.text('0 VNĐ'), findsOneWidget);
      expect(find.text('Đã cược: 10.000 VNĐ'), findsOneWidget);
      expect(find.text('Đã cược: 40.000 VNĐ'), findsOneWidget);

      await showTable(tester, onPlaceBets: place, roundId: 'round-two');
      expect(find.text('50.000 VNĐ'), findsOneWidget);
      expect(find.text('ALL IN • 50.000 VNĐ'), findsOneWidget);
      expect(find.text('Đã cược: 10.000 VNĐ'), findsNothing);
      expect(find.text('Đã cược: 40.000 VNĐ'), findsNothing);
      expect(calls.length, 2);
    },
  );
  testWidgets('local persistence failure releases draft for a retry', (
    tester,
  ) async {
    var attempts = 0;
    Future<void> place(Map<String, int> stakes) async {
      attempts++;
      if (attempts == 1) {
        throw const PendingMutationNotSavedException('Không lưu được');
      }
    }

    await showTable(tester, onPlaceBets: place);
    await tapGate(tester, 'CHẴN');
    await confirm(tester);
    await tester.pump();
    expect(find.text('Chưa gửi: 10.000 VNĐ'), findsOneWidget);
    await confirm(tester);
    expect(attempts, 2);
    expect(find.text('Đã cược: 10.000 VNĐ'), findsOneWidget);
  });

  testWidgets('definite rejection releases optimistic reserve for a retry', (
    tester,
  ) async {
    final calls = <Map<String, int>>[];
    Future<void> place(Map<String, int> stakes) async {
      calls.add(Map.of(stakes));
      if (calls.length == 1) {
        throw FirebaseFunctionsException(
          code: 'invalid-argument',
          message: 'Invalid stake',
        );
      }
    }

    await showTable(tester, onPlaceBets: place);
    await tapGate(tester, 'CHẴN');
    await confirm(tester);
    await tester.pump();
    expect(find.text('50.000 VNĐ'), findsOneWidget);
    expect(find.text('Chưa gửi: 10.000 VNĐ'), findsOneWidget);
    await confirm(tester);
    expect(calls, [
      {'chan': 10000},
      {'chan': 10000},
    ]);
    expect(find.text('Đã cược: 10.000 VNĐ'), findsOneWidget);
  });

  testWidgets(
    'uncertain response cannot submit a fresh request while awaiting receipt',
    (tester) async {
      var calls = 0;
      Future<void> place(Map<String, int> stakes) async {
        calls++;
        throw FirebaseFunctionsException(
          code: 'unavailable',
          message: 'Network timeout',
        );
      }

      await showTable(tester, onPlaceBets: place);
      await tapGate(tester, 'CHẴN');
      await confirm(tester);
      await tester.pump();
      expect(calls, 1);
      expect(find.textContaining('Cược chưa xác nhận;'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(find.text('Xóa cược chưa gửi'), findsOneWidget);
      await showTable(
        tester,
        onPlaceBets: place,
        balance: 40000,
        confirmedBets: const {'chan': 10000},
      );
      expect(find.textContaining('Cược chưa xác nhận;'), findsNothing);
      expect(find.textContaining('Chưa gửi:'), findsNothing);
      expect(find.text('Đã cược: 10.000 VNĐ'), findsOneWidget);
      expect(calls, 1);
    },
  );

  testWidgets('settlement wallet replaces the optimistic debit', (
    tester,
  ) async {
    Future<void> place(Map<String, int> stakes) async {}
    await showTable(tester, onPlaceBets: place);
    await tapGate(tester, 'CHẴN');
    await confirm(tester);
    expect(find.text('40.000 VNĐ'), findsOneWidget);

    await showTable(
      tester,
      onPlaceBets: place,
      status: 'settled',
      balance: 50000,
      confirmedBets: const {'chan': 10000},
      confirmedCredit: 10000,
    );
    expect(find.text('50.000 VNĐ'), findsOneWidget);
  });

  testWidgets(
    'null wallet and pending status pause input without losing draft',
    (tester) async {
      final calls = <(String, int)>[];
      Future<void> place(Map<String, int> stakes) async =>
          calls.addAll(stakes.entries.map((e) => (e.key, e.value)));
      await showTable(tester, onPlaceBets: place);
      await tapGate(tester, 'CHẴN');

      await showTable(
        tester,
        onPlaceBets: place,
        balance: null,
        enabled: false,
      );
      expect(find.text('50.000 VNĐ'), findsOneWidget); // Last known balance.
      expect(find.text('0 VNĐ'), findsNothing);
      expect(find.text('Chưa gửi: 10.000 VNĐ'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );

      await showTable(tester, onPlaceBets: place, status: 'pending');
      expect(find.text('Chưa gửi: 10.000 VNĐ'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(calls, isEmpty);

      await showTable(tester, onPlaceBets: place);
      await confirm(tester);
      expect(calls, [('chan', 10000)]);
      expect(find.textContaining('Chưa gửi:'), findsNothing);
    },
  );
}
