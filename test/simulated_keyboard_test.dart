import 'package:flutter/material.dart';
import 'package:flutter_scenario_recorder/testing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'SimulatedKeyboardOverlay animates insets and switches between text, numeric, and decimal layouts',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewInsets();
      });

      final controller = SimulatedKeyboardController()..install();
      addTearDown(() {
        controller.uninstall();
        controller.dispose();
      });

      double lastInset = 0;

      await tester.pumpWidget(
        SimulatedKeyboardOverlay(
          controller: controller,
          locale: SimulatedKeyboardLocale.korean,
          keyboardHeight: 280,
          onInsetChanged: (inset) {
            lastInset = inset;
            tester.view.viewInsets = FakeViewPadding(bottom: inset);
          },
          child: const MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  TextField(key: Key('name'), autofocus: true),
                  TextField(
                    key: Key('amount'),
                    keyboardType: TextInputType.number,
                  ),
                  TextField(
                    key: Key('rate'),
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(controller.visible, isTrue);
      expect(controller.layout, SimulatedKeyboardLayout.text);
      expect(lastInset, closeTo(280, 0.5));
      expect(find.text('스페이스'), findsOneWidget);

      await tester.tap(find.byKey(const Key('amount')));
      await tester.pumpAndSettle();
      expect(controller.layout, SimulatedKeyboardLayout.numeric);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('.'), findsNothing);

      await tester.tap(find.byKey(const Key('rate')));
      await tester.pumpAndSettle();
      expect(controller.layout, SimulatedKeyboardLayout.decimal);
      expect(find.text('.'), findsOneWidget);

      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(controller.visible, isFalse);
      expect(lastInset, closeTo(0, 0.5));
    },
  );
}
