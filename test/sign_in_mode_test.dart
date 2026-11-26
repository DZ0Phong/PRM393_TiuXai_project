import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tai_xiu_realtime/features/auth/sign_in_screen.dart';

void main() {
  testWidgets('Demo Admin is only offered for local emulator mode', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SignInScreen()));
    expect(find.text('Demo Admin'), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(home: SignInScreen(showDemoAdmin: true)),
    );
    expect(find.text('Demo Admin'), findsOneWidget);
  });

  testWidgets('Live sign-in rejects a nickname before contacting Firebase', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SignInScreen()));
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'someNickname');
    await tester.enterText(fields.at(1), 'password123');
    final login = find.text('ĐĂNG NHẬP NGAY');
    await tester.ensureVisible(login);
    await tester.tap(login);
    await tester.pump();
    expect(find.text('Vui lòng nhập email đã đăng ký.'), findsOneWidget);
  });

  testWidgets('Registration does not suggest a shared password', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: SignInScreen(initialRegisterTab: true)),
    );
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(
      fields.take(3).map((field) => field.controller?.text),
      everyElement(isEmpty),
    );
    expect(find.text('EMAIL CỦA BẠN'), findsOneWidget);
    expect(find.text('TẶNG CODE 100K CHO TÂN THỦ'), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(
        home: SignInScreen(initialRegisterTab: true, showDemoAdmin: true),
      ),
    );
    expect(find.text('TÊN ĐĂNG NHẬP (NICKNAME)'), findsOneWidget);
  });
}
