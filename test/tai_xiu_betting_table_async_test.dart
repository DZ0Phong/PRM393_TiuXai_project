import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tai_xiu_realtime/features/game/presentation/widgets/tai_xiu_betting_table.dart';

void main() {
  testWidgets('old round completion cannot clear a new round draft', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final pending = Completer<void>();
    final calls = <String>[];
    Future<void> place(String side, int amount) {
      calls.add('$side:$amount');
      return calls.length == 1 ? pending.future : Future.value();
    }

    Future<void> show(String round) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TaiXiuBettingTable(
              roundId: round,
              status: 'open',
              secondsLeft: 30,
              balance: 50000,
              enabled: true,
              onPlaceBet: place,
            ),
          ),
        ),
      ),
    );

    await show('one');
    await tester.ensureVisible(find.text('10K'));
    await tester.tap(find.text('10K'));
    await tester.ensureVisible(find.text('XỈU'));
    await tester.tap(find.text('XỈU'));
    await tester.pump();
    final submit = find.widgetWithText(FilledButton, 'ĐẶT CƯỢC');
    await tester.ensureVisible(submit.first);
    await tester.tap(submit.first);
    expect(calls, ['xiu:10000']);

    await show('two');
    await tester.ensureVisible(find.text('10K'));
    await tester.tap(find.text('10K'));
    await tester.ensureVisible(find.text('TÀI'));
    await tester.tap(find.text('TÀI'));
    await tester.pump();
    expect(find.text('Bạn cược: 10.000 VNĐ'), findsOneWidget);
    pending.complete();
    await tester.pump();
    expect(find.text('Bạn cược: 10.000 VNĐ'), findsOneWidget);
    await tester.ensureVisible(submit.last);
    await tester.tap(submit.last);
    await tester.pump();
    expect(calls, ['xiu:10000', 'tai:10000']);
  });
  testWidgets('accepted bet reserves wallet and round limit before snapshots', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final calls = <int>[];
    Future<void> place(String side, int amount) async => calls.add(amount);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TaiXiuBettingTable(
              roundId: 'one',
              status: 'open',
              secondsLeft: 30,
              balance: 50000,
              enabled: true,
              onPlaceBet: place,
            ),
          ),
        ),
      ),
    );
    await tester.ensureVisible(find.text('10K'));
    await tester.tap(find.text('10K'));
    await tester.ensureVisible(find.text('TÀI'));
    await tester.tap(find.text('TÀI'));
    await tester.pump();
    final submit = find.widgetWithText(FilledButton, 'ĐẶT CƯỢC');
    await tester.ensureVisible(submit.last);
    await tester.tap(submit.last);
    await tester.pump();
    expect(calls, [10000]);
    expect(find.text('Số dư: 40.000 VNĐ'), findsOneWidget);
    expect(find.text('ALL IN • 40.000 VNĐ'), findsOneWidget);
  });
}
