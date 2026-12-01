import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/screens/auth/login_screen.dart';
import 'package:thaqwa_hive/services/auth_service.dart';
import 'package:thaqwa_hive/widgets/thaqwa_logo.dart';

class _Auth implements AuthService {
  final pending = Completer<void>();
  final calls = <(String, String)>[];
  int signUps = 0;
  (String, String, String, String)? registered;

  @override
  Future<void> login(String email, String password) {
    calls.add((email, password));
    return pending.future;
  }

  @override
  Future<void> signUp(
    String email,
    String password, {
    required String name,
    required String phone,
  }) async {
    signUps++;
    registered = (email, password, name, phone);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'registration requires matching passwords and saves staff details',
    (tester) async {
      final auth = _Auth();
      await tester.pumpWidget(MaterialApp(home: LoginScreen(auth: auth)));
      expect(find.byType(ThaqwaLogo), findsOneWidget);
      expect(find.text('Branch Ops'), findsNothing);
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();
      expect(find.text('Create staff account'), findsOneWidget);
      expect(find.byType(ThaqwaLogo), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Full name'),
        'Aisha',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'aisha@example.test',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Phone number'),
        '0123456789',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'secret1',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm password'),
        'wrong',
      );
      await tester.ensureVisible(find.text('Create account'));
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(auth.signUps, 0);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Confirm password'),
        'secret1',
      );
      await tester.ensureVisible(find.text('Create account'));
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(auth.registered, (
        'aisha@example.test',
        'secret1',
        'Aisha',
        '0123456789',
      ));
    },
  );
  for (final index in [0, 1]) {
    testWidgets(
      'Enter submits login from ${index == 0 ? 'email' : 'password'} field',
      (tester) async {
        final auth = _Auth();
        await tester.pumpWidget(MaterialApp(home: LoginScreen(auth: auth)));
        final fields = find.byType(TextField);
        await tester.enterText(fields.first, '  user@example.com  ');
        await tester.enterText(fields.last, 'secret');
        await tester.tap(fields.at(index));
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(auth.calls, [('user@example.com', 'secret')]);
        expect(auth.signUps, 0);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(auth.calls, hasLength(1));
        auth.pending.complete();
        await tester.pumpAndSettle();
      },
    );
    for (final key in [
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.numpadEnter,
    ]) {
      testWidgets('Physical ${key.keyLabel} submits from field $index', (
        tester,
      ) async {
        final auth = _Auth();
        await tester.pumpWidget(MaterialApp(home: LoginScreen(auth: auth)));
        final fields = find.byType(TextField);
        await tester.enterText(fields.first, 'user@example.com');
        await tester.enterText(fields.last, 'secret');
        await tester.tap(fields.at(index));
        await tester.sendKeyEvent(key);
        await tester.pump();
        expect(auth.calls, [('user@example.com', 'secret')]);
        expect(auth.signUps, 0);
        auth.pending.complete();
        await tester.pumpAndSettle();
      });
    }
  }
}
