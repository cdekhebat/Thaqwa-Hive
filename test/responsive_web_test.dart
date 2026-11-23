import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/responsive.dart';

void main() {
  testWidgets('app viewport fills mobile screens', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: AppViewport(child: ColoredBox(color: Colors.red)),
      ),
    );

    expect(tester.getSize(find.byType(ColoredBox).last).width, 390);
  });

  testWidgets('desktop workspace remains readable', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ResponsiveContent(
            child: ColoredBox(key: Key('content'), color: Colors.red),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byKey(const Key('content'))).width,
      AppBreakpoints.workspace,
    );
  });
}
