import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piglix_shader_builder/vv_tab_previews.dart';

void main() {
  testWidgets('VVPixelBox golden renders identical stepped pixel geometry', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 420);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: Color(0xFF080D14),
          body: RepaintBoundary(
            key: Key('vv_pixel_box_golden_root'),
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  VVPixelBox(
                    fillColor: Color(0xFF0E1722),
                    borderColor: Color(0xFF1E293B),
                    borderWidth: 1.4,
                    step: 3.5,
                    hasShadow: true,
                    padding: EdgeInsets.all(14),
                    child: SizedBox(
                      height: 36,
                      child: ColoredBox(color: Color(0xFF141F2D)),
                    ),
                  ),
                  SizedBox(height: 14),
                  VVPixelBox(
                    fillColor: Color(0xFF0E1722),
                    borderColor: Color(0xFF22C55E),
                    borderWidth: 1.5,
                    step: 3.0,
                    hasShadow: true,
                    child: SizedBox(
                      height: 90,
                      width: double.infinity,
                      child: ColoredBox(color: Color(0xFF16A34A)),
                    ),
                  ),
                  SizedBox(height: 14),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: VVPixelBox(
                      fillColor: Color(0xFF141F2D),
                      borderColor: Color(0xFF22C55E),
                      borderWidth: 1.5,
                      step: 2.0,
                      hasShadow: false,
                      padding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: SizedBox(
                        width: 60,
                        height: 14,
                        child: ColoredBox(color: Color(0xFF22C55E)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byKey(const Key('vv_pixel_box_golden_root')),
      matchesGoldenFile('goldens/vv_pixel_box.png'),
    );
  });
}
