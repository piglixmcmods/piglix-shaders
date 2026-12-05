import 'package:flutter_test/flutter_test.dart';
import 'package:piglix_shader_builder/analytics_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AnalyticsService safety tests', () {
    test(
      'init() degrades gracefully when Firebase is not configured',
      () async {
        await AnalyticsService.init();
        expect(AnalyticsService.isInitialized, isFalse);
        expect(AnalyticsService.observer, isNull);
      },
    );

    test('event helpers do not throw when Firebase is uninitialized', () async {
      expect(AnalyticsService.isInitialized, isFalse);

      await AnalyticsService.logShaderExport(
        packName: 'Test.mcpack',
        format: 'mcpack',
        byteSize: 2048,
      );
      await AnalyticsService.logShaderExport(
        packName: 'NoSize.mcpack',
        format: 'mcpack',
      );
      await AnalyticsService.logPresetApplied(
        presetName: 'Prizma',
        presetId: 'prizma_visuals',
      );
      await AnalyticsService.logPresetApplied(presetName: 'Default');
      await AnalyticsService.logGuideOpened(source: 'home');
      await AnalyticsService.logGuideOpened();
      await AnalyticsService.logOpenWithMinecraft(packName: 'Test.mcpack');
      await AnalyticsService.logEvent(
        name: 'custom_event',
        parameters: {'step': 1},
      );
      await AnalyticsService.logEvent(name: 'minimal_event');
    });
  });
}
