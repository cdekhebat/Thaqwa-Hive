import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/main.dart';
import 'package:thaqwa_hive/widgets/thaqwa_logo.dart';

void main() {
  testWidgets('startup displays the brand and keeps the loading indicator', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: StartupStatus(title: 'Thaqwa Hive', message: 'Starting app...'),
      ),
    );
    expect(find.byType(ThaqwaLogo), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Starting app...'), findsOneWidget);
  });
}
