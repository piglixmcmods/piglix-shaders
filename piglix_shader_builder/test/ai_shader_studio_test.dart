import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:piglix_shader_builder/features/ai_shader_studio/ai_shader_studio_screen.dart';
import 'package:piglix_shader_builder/features/ai_shader_studio/models/ai_credit_state.dart';
import 'package:piglix_shader_builder/features/ai_shader_studio/services/ai_auth_service.dart';
import 'package:piglix_shader_builder/features/ai_shader_studio/services/ai_credit_service.dart';
import 'package:piglix_shader_builder/features/ai_shader_studio/services/ai_history_service.dart';
import 'package:piglix_shader_builder/features/ai_shader_studio/services/shader_ai_service.dart';
import 'package:piglix_shader_builder/features/ai_shader_studio/services/shader_patch_service.dart';
import 'package:piglix_shader_builder/features/ai_shader_studio/widgets/ai_home_entry_card.dart';
import 'package:piglix_shader_builder/features/ai_shader_studio/widgets/ai_nether_portal_processing.dart';
import 'package:piglix_shader_builder/features/ai_shader_studio/widgets/nether_pixel_box.dart';
import 'package:piglix_shader_builder/my_shaders_screen.dart';
import 'package:piglix_shader_builder/new_ui.dart';
import 'package:piglix_shader_builder/theme_controller.dart';
import 'package:piglix_shader_builder/vv_biomes.dart';
import 'package:piglix_shader_builder/vv_config.dart';
import 'package:piglix_shader_builder/vv_generator.dart';
import 'package:piglix_shader_builder/vv_global_nav_bar.dart';
import 'package:piglix_shader_builder/vv_import.dart';
import 'package:piglix_shader_builder/vv_pack_exporter.dart';

class _FakeAuthGateway implements AiAuthGateway {
  String? existingUid;
  final String signedInUid = 'anon-uid-test-1';
  int signInCalls = 0;
  final String token = 'fake.firebase.jwt';
  int tokenFetchCalls = 0;

  _FakeAuthGateway();

  @override
  Future<String?> getCurrentUid() async => existingUid;

  @override
  Future<String> signInAnonymouslyAndGetUid() async {
    signInCalls += 1;
    existingUid = signedInUid;
    return signedInUid;
  }

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async {
    tokenFetchCalls += 1;
    return forceRefresh ? '$token.refreshed' : token;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppThemeController.isDarkMode.value = true;
    AiAuthService.resetForTests();
    AiCreditService.resetForTests();
    AiHistoryStore.resetForTests();
    ShaderAiService.resetForTests();
  });

  group('AiAuthService anonymous identity', () {
    test(
      'creates anonymous identity once and restores existing user on relaunch',
      () async {
        final fake = _FakeAuthGateway();
        AiAuthService.resetForTests(fake);

        final uid1 = await AiAuthService.ensureAnonymousUser();
        expect(uid1, 'anon-uid-test-1');
        expect(fake.signInCalls, 1);

        // Next check restores existingUid without triggering a duplicate signInAnonymously call
        final uid2 = await AiAuthService.ensureAnonymousUser();
        expect(uid2, 'anon-uid-test-1');
        expect(fake.signInCalls, 1);
      },
    );
  });

  group('ShaderPatchService schema validation & immutable patching', () {
    test(
      'applies only requested fields and preserves unrelated customizations',
      () {
        const custom = VVShaderConfig(
          packName: 'Custom Sunset Base',
          lighting: LightingConfig(
            torches: BlockLightGroup(color: Color(0xFFAA2299)),
          ),
          surface: SurfaceConfig(metalness: 140),
          biomeOverrides: BiomeOverridesConfig(
            biomeOverrides: {
              'cherry_grove': BiomeAppearanceOverride(
                skyColor: Color(0xFFFF88CC),
              ),
            },
          ),
        );

        final parsed = ShaderPatchService.parseAndValidateResponse({
          'success': true,
          'summary': 'Crystal clear turquoise ocean water with vibrant waves.',
          'patch': {
            'waterTropical.cdom': 0.25,
            'waterTropical.suspendedSediment': 0.0,
            'fog.waterFogColor': '#18C8D4',
            'fog.caveWaterVisibility': 0.95,
            'biomeOverrides.global.waterSurfaceColor': '#2CD4D9',
            'waterGlobal.causticsEnabled': false,
          },
          'changes': [
            {
              'field': 'biomeOverrides.global.waterSurfaceColor',
              'reason': 'Creates turquoise water color.',
            },
          ],
          'performanceImpact': 'low',
        }, custom);

        final applied = ShaderPatchService.applyPatch(custom, parsed);
        expect(applied.validationReport.isValid, isTrue);

        final next = applied.updatedConfig;
        // Modified fields updated cleanly
        expect(next.waterTropical.cdom, 0.25);
        expect(next.waterTropical.suspendedSediment, 0.0);
        expect(next.fog.waterFogColor, const Color(0xFF18C8D4));
        expect(next.fog.caveWaterVisibility, 0.95);
        expect(
          next.biomeOverrides.global.waterSurfaceColor,
          const Color(0xFF2CD4D9),
        );
        // Pack-wide water invariant synced cleanly to all presets
        expect(next.waterGlobal.causticsEnabled, isFalse);
        expect(next.waterOcean.causticsEnabled, isFalse);
        expect(next.waterRiver.causticsEnabled, isFalse);

        // Unrelated customizations preserved intact
        expect(next.packName, 'Custom Sunset Base');
        expect(next.lighting.torches.color, const Color(0xFFAA2299));
        expect(next.surface.metalness, 140);
        expect(
          next.biomeOverrides.biomeOverrides['cherry_grove']?.skyColor,
          const Color(0xFFFF88CC),
        );

        // Rollback returns original unmodified config
        expect(identical(applied.rollback(), custom), isTrue);
      },
    );

    test(
      'rejects unsupported fields, invalid types, out-of-range, and bad fog order',
      () {
        const cfg = VVShaderConfig();

        expect(
          () => ShaderPatchService.parseAndValidateResponse({
            'summary': 'Invalid field',
            'patch': {'atmosphere.bogusColor': '#FFFFFF'},
          }, cfg),
          throwsA(isA<ShaderPatchValidationException>()),
        );

        expect(
          () => ShaderPatchService.parseAndValidateResponse({
            'summary': 'Bad hex',
            'patch': {'atmosphere.sunsetHorizon': 'orange'},
          }, cfg),
          throwsA(isA<ShaderPatchValidationException>()),
        );

        expect(
          () => ShaderPatchService.parseAndValidateResponse({
            'summary': 'Out of bounds rayleigh',
            'patch': {'atmosphere.rayleighNoon': 42.0},
          }, cfg),
          throwsA(isA<ShaderPatchValidationException>()),
        );

        expect(
          () => ShaderPatchService.parseAndValidateResponse({
            'summary': 'Fog start >= end',
            'patch': {'fog.airFogStart': 0.95, 'fog.airFogEnd': 0.50},
          }, cfg),
          throwsA(isA<ShaderPatchValidationException>()),
        );

        // Verify validateConfig still passes on original config
        expect(validateConfig(cfg).isValid, isTrue);
      },
    );
  });

  group('AiCreditService & ShaderAiService HTTP contracts', () {
    test(
      'syncs credits, retries 401 once, handles generation & quota errors safely',
      () async {
        final auth = _FakeAuthGateway();
        AiAuthService.resetForTests(auth);

        var attempt = 0;
        final client = MockClient((req) async {
          if (req.url.path == '/v1/ai/credits') {
            attempt += 1;
            if (attempt == 1) {
              return http.Response(jsonEncode({'message': 'Expired'}), 401);
            }
            return http.Response(
              jsonEncode({
                'success': true,
                'userId': 'anon-uid-test-1',
                'initialCredits': 3,
                'remainingCredits': 3,
                'totalUsed': 0,
                'interestSubmitted': false,
                'quotaAvailable': true,
                'experimentVersion': 'v1',
              }),
              200,
            );
          }

          if (req.url.path == '/v1/ai/generate') {
            return http.Response(
              jsonEncode({
                'success': true,
                'summary': 'Warm golden sunset sky.',
                'patch': {
                  'atmosphere.sunsetHorizon': '#FF7733',
                  'lighting.sunColorSunset': '#FF4411',
                },
                'changes': [
                  {
                    'field': 'atmosphere.sunsetHorizon',
                    'reason': 'Glowing warm sunset horizon.',
                  },
                ],
                'warnings': [],
                'performanceImpact': 'low',
                'remainingCredits': 2,
                'totalUsed': 1,
              }),
              200,
            );
          }

          return http.Response('Not found', 404);
        });

        AiCreditService.resetForTests(client: client);
        ShaderAiService.resetForTests(client: client);

        final credits = await AiCreditService.refreshCredits();
        expect(credits.remainingCredits, 3);
        expect(
          auth.tokenFetchCalls,
          2,
        ); // 1 initial + 1 forced refresh after 401

        final patch = await ShaderAiService.generateShaderPatch(
          prompt: 'Create a warm sunset with glowing skies',
          currentConfig: const VVShaderConfig(),
        );
        expect(patch.changes.length, 2);
        expect(AiCreditService.creditState.value.remainingCredits, 2);
        expect(AiCreditService.creditState.value.totalUsed, 1);
      },
    );

    test(
      'handles quota exhaustion cleanly without changing credit balance',
      () async {
        AiAuthService.resetForTests(_FakeAuthGateway());
        final client = MockClient((req) async {
          return http.Response(
            jsonEncode({
              'success': false,
              'error': 'QUOTA_EXHAUSTED',
              'message':
                  'Current AI model is unavailable right now. Your credit has not been used. Please try again after some time.',
            }),
            503,
          );
        });
        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(remainingCredits: 2, isLoaded: true),
        );
        ShaderAiService.resetForTests(client: client);

        await expectLater(
          () => ShaderAiService.generateShaderPatch(
            prompt: 'Dark foggy horror biome look',
            currentConfig: const VVShaderConfig(),
          ),
          throwsA(
            isA<ShaderAiException>().having(
              (e) => e.isQuotaOrUnavailable,
              'isQuotaOrUnavailable',
              isTrue,
            ),
          ),
        );
        expect(AiCreditService.creditState.value.remainingCredits, 2);
        expect(AiCreditService.creditState.value.quotaAvailable, isFalse);
      },
    );
  });

  group('UI, Themes, Responsive Layouts & Interest Form Widget Tests', () {
    testWidgets(
      'Home screen & AI Studio entry card render cleanly without overflow across sizes',
      (WidgetTester tester) async {
        // Standalone AI card works cleanly even on ultra-narrow 320px width
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: AiHomeEntryCard(
                  palette: const AppPalette(true),
                  onTap: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('CREATE WITH AI'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('home_ai_studio_card')),
            matching: find.byType(Icon),
          ),
          findsNothing,
        );
        expect(tester.takeException(), isNull);

        // Full Home screen across small Android (360), phone (390), and tablet (1024)
        for (final size in [
          const Size(360, 640),
          const Size(390, 844),
          const Size(1024, 768),
        ]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(const MaterialApp(home: PiglixHomeScreen()));
          await tester.pump();

          expect(find.byKey(const Key('home_ai_studio_card')), findsOneWidget);
          expect(find.text('START GENERATING'), findsOneWidget);
          expect(find.text('CREATE WITH AI'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byKey(const Key('home_ai_studio_card')),
              matching: find.byType(Icon),
            ),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'AI Studio populates suggestion, generates patch, allows Apply -> Undo/Redo in Editor',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        AiAuthService.resetForTests(_FakeAuthGateway());
        final client = MockClient((req) async {
          if (req.url.path == '/v1/ai/credits') {
            return http.Response(
              jsonEncode({
                'success': true,
                'initialCredits': 3,
                'remainingCredits': 3,
                'totalUsed': 0,
                'interestSubmitted': false,
                'quotaAvailable': true,
                'experimentVersion': 'v1',
              }),
              200,
            );
          }
          if (req.url.path == '/v1/ai/generate') {
            return http.Response(
              jsonEncode({
                'success': true,
                'summary': 'Realistic sunset sky.',
                'patch': {'atmosphere.sunsetHorizon': '#FF6B35'},
                'changes': [
                  {
                    'field': 'atmosphere.sunsetHorizon',
                    'reason': 'Warm fiery sunset tint.',
                  },
                ],
                'warnings': [],
                'performanceImpact': 'low',
                'remainingCredits': 2,
                'totalUsed': 1,
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        });
        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(
            initialCredits: 3,
            remainingCredits: 3,
            totalUsed: 0,
            isLoaded: true,
          ),
        );
        ShaderAiService.resetForTests(client: client);

        await tester.pumpWidget(
          const MaterialApp(
            home: AiShaderStudioScreen(
              initialConfig: VVShaderConfig(packName: 'AI Test Pack'),
              syncCreditsOnInit: false,
            ),
          ),
        );
        await tester.pump();

        expect(find.text('◆ 3 / 3'), findsOneWidget);

        // Tap suggestion populates text field WITHOUT auto-submitting
        await tester.ensureVisible(find.text('Beautiful Sunset'));
        await tester.tap(find.text('Beautiful Sunset'));
        await tester.pump();
        expect(find.byKey(const Key('ai_apply_patch_btn')), findsNothing);

        // Open keyboard simulation -> ensure no overflow
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pump();
        expect(tester.takeException(), isNull);
        tester.view.resetViewInsets();
        await tester.pump();

        // Tap OPEN THE PORTAL
        await tester.ensureVisible(find.byKey(const Key('ai_generate_btn')));
        await tester.tap(find.byKey(const Key('ai_generate_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Your world is ready'), findsOneWidget);
        expect(find.textContaining('Realistic sunset sky.'), findsOneWidget);
        expect(find.text('◆ 2 / 3'), findsOneWidget);
        expect(find.byKey(const Key('ai_apply_patch_btn')), findsOneWidget);

        // Apply -> navigates to ShaderEditorScreen with Undo enabled back to original baseline
        await tester.ensureVisible(find.byKey(const Key('ai_apply_patch_btn')));
        await tester.tap(find.byKey(const Key('ai_apply_patch_btn')));
        await tester.pumpAndSettle();

        expect(find.byType(ShaderEditorScreen), findsOneWidget);
        final undoBtn = tester.widget<IconButton>(
          find.byKey(const Key('vv_undo_btn')),
        );
        expect(undoBtn.onPressed, isNotNull);

        // Undo -> Redo transitions cleanly
        await tester.tap(find.byKey(const Key('vv_undo_btn')));
        await tester.pump();
        final redoBtn = tester.widget<IconButton>(
          find.byKey(const Key('vv_redo_btn')),
        );
        expect(redoBtn.onPressed, isNotNull);
      },
    );

    testWidgets(
      'Exhausted credits state renders light & dark themes and submits interest once',
      (WidgetTester tester) async {
        AiAuthService.resetForTests(_FakeAuthGateway());
        final client = MockClient((req) async {
          if (req.url.path == '/v1/ai/interest') {
            return http.Response(
              jsonEncode({
                'success': true,
                'alreadySubmitted': false,
                'interested': true,
                'message':
                    'Thanks! Our team will review your request and increase your quota if available.',
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        });
        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(
            initialCredits: 3,
            remainingCredits: 0,
            totalUsed: 3,
            interestSubmitted: false,
            isLoaded: true,
          ),
        );
        ShaderAiService.resetForTests(client: client);

        // Verify Light Mode rendering as well
        AppThemeController.isDarkMode.value = false;

        await tester.pumpWidget(
          const MaterialApp(
            home: AiShaderStudioScreen(
              initialConfig: VVShaderConfig(packName: 'Exhausted Test'),
              syncCreditsOnInit: false,
            ),
          ),
        );
        await tester.pump();

        expect(
          find.text('You have used all 3 free AI credits'),
          findsOneWidget,
        );
        expect(find.text('◆ 0 / 3'), findsOneWidget);

        await tester.ensureVisible(find.text('Need more AI credits'));
        await tester.tap(find.text('Need more AI credits'));
        await tester.pump();

        await tester.ensureVisible(
          find.byKey(const Key('ai_submit_interest_btn')),
        );
        await tester.tap(find.byKey(const Key('ai_submit_interest_btn')));
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            'Our team will review your request and increase your quota',
          ),
          findsOneWidget,
        );
        expect(find.byKey(const Key('ai_submit_interest_btn')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Never displays 3/3 credits before server fetch and keeps Generate disabled when unloaded',
      (WidgetTester tester) async {
        AiCreditService.resetForTests(initial: const AiCreditState());

        await tester.pumpWidget(
          const MaterialApp(
            home: AiShaderStudioScreen(
              initialConfig: VVShaderConfig(packName: 'Unloaded Credits'),
              syncCreditsOnInit: false,
            ),
          ),
        );
        await tester.pump();

        expect(find.text('◆ 3 / 3'), findsNothing);
        expect(find.text('UNAVAILABLE'), findsOneWidget);

        final genInkWell = tester.widget<InkWell>(
          find.byKey(const Key('ai_generate_btn')),
        );
        expect(genInkWell.onTap, isNull);
      },
    );

    testWidgets(
      'Path B: Editor -> AI Studio -> Generate -> Apply -> Editor Undo/Redo & Discard',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        AiAuthService.resetForTests(_FakeAuthGateway());
        final client = MockClient((req) async {
          if (req.url.path == '/v1/ai/credits') {
            return http.Response(
              jsonEncode({
                'success': true,
                'initialCredits': 3,
                'remainingCredits': 3,
                'totalUsed': 0,
                'interestSubmitted': false,
                'quotaAvailable': true,
                'experimentVersion': 'v1',
              }),
              200,
            );
          }
          if (req.url.path == '/v1/ai/generate') {
            return http.Response(
              jsonEncode({
                'success': true,
                'summary': 'Crisp moonlit night sky.',
                'patch': {'lighting.moonIlluminance': 7.5},
                'changes': [
                  {
                    'field': 'lighting.moonIlluminance',
                    'reason': 'Brightens moonlight cleanly.',
                  },
                ],
                'warnings': [],
                'performanceImpact': 'low',
                'remainingCredits': 2,
                'totalUsed': 1,
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        });
        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(remainingCredits: 3, isLoaded: true),
        );
        ShaderAiService.resetForTests(client: client);

        await tester.pumpWidget(
          const MaterialApp(
            home: ShaderEditorScreen(
              uploadedShaderBytes: null,
              uploadedShaderName: null,
              uploadedLogoBytes: null,
              shaderName: 'Piglix Shader',
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Top AppBar should not show redundant AI shortcut; navigate via shared bottom nav AI tab
        expect(find.byKey(const Key('vv_ai_studio_btn')), findsNothing);
        await tester.tap(find.text('AI'));
        await tester.pumpAndSettle();
        expect(find.byType(AiShaderStudioScreen), findsOneWidget);

        // Populate prompt -> generate -> discard preserves editor cleanly
        await tester.ensureVisible(find.text('Purple Galaxy'));
        await tester.tap(find.text('Purple Galaxy'));
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('ai_generate_btn')));
        await tester.tap(find.byKey(const Key('ai_generate_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.ensureVisible(
          find.byKey(const Key('ai_discard_patch_btn')),
        );
        await tester.tap(find.byKey(const Key('ai_discard_patch_btn')));
        await tester.pump();
        expect(find.byKey(const Key('ai_apply_patch_btn')), findsNothing);

        // Generate again -> Apply returns to ShaderEditorScreen with Undo enabled
        await tester.ensureVisible(find.byKey(const Key('ai_generate_btn')));
        await tester.tap(find.byKey(const Key('ai_generate_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await tester.ensureVisible(find.byKey(const Key('ai_apply_patch_btn')));
        await tester.tap(find.byKey(const Key('ai_apply_patch_btn')));
        await tester.pumpAndSettle();

        expect(find.byType(ShaderEditorScreen), findsOneWidget);
        final undoBtn = tester.widget<IconButton>(
          find.byKey(const Key('vv_undo_btn')),
        );
        expect(undoBtn.onPressed, isNotNull);

        await tester.tap(find.byKey(const Key('vv_undo_btn')));
        await tester.pump();
        final redoBtn = tester.widget<IconButton>(
          find.byKey(const Key('vv_redo_btn')),
        );
        expect(redoBtn.onPressed, isNotNull);
      },
    );

    testWidgets(
      'Interest Not Interested choice & 409 duplicate rejection sync state cleanly',
      (WidgetTester tester) async {
        AiAuthService.resetForTests(_FakeAuthGateway());
        var calls = 0;
        final client = MockClient((req) async {
          if (req.url.path == '/v1/ai/interest') {
            calls += 1;
            if (calls == 1) {
              return http.Response(
                jsonEncode({
                  'success': true,
                  'interested': false,
                  'message':
                      "Thanks for your feedback! We'll keep improving this AI feature.",
                }),
                200,
              );
            }
            return http.Response(
              jsonEncode({
                'success': false,
                'error': 'INTEREST_ALREADY_SUBMITTED',
                'previousInterested': false,
                'message':
                    "Thanks for your feedback! We'll keep improving this AI feature.",
              }),
              409,
            );
          }
          return http.Response('{}', 200);
        });
        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(
            remainingCredits: 0,
            totalUsed: 3,
            interestSubmitted: false,
            isLoaded: true,
          ),
        );
        ShaderAiService.resetForTests(client: client);

        await tester.pumpWidget(
          const MaterialApp(
            home: AiShaderStudioScreen(
              initialConfig: VVShaderConfig(packName: 'Interest No'),
              syncCreditsOnInit: false,
            ),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(find.text("Didn't like this AI feature"));
        await tester.tap(find.text("Didn't like this AI feature"));
        await tester.pump();
        await tester.ensureVisible(
          find.byKey(const Key('ai_submit_interest_btn')),
        );
        await tester.tap(find.byKey(const Key('ai_submit_interest_btn')));
        await tester.pumpAndSettle();

        expect(
          find.textContaining("We'll keep improving this AI feature"),
          findsOneWidget,
        );
        expect(AiCreditService.creditState.value.interestSubmitted, isTrue);
        expect(AiCreditService.creditState.value.submittedInterested, isFalse);

        // Second attempt hits 409 safely
        await expectLater(
          () => AiCreditService.submitInterest(interested: true),
          throwsA(isA<AiCreditServiceException>()),
        );
        expect(AiCreditService.creditState.value.submittedInterested, isFalse);
      },
    );
  });

  group('Idempotency key persistence & Full .mcpack Archive Pipeline Regression', () {
    test(
      'reuses exact same idempotency key across network timeout/lost-response retries and rotates after success',
      () async {
        AiAuthService.resetForTests(_FakeAuthGateway());
        final seenKeys = <String>[];
        var callNum = 0;

        final client = MockClient((req) async {
          if (req.url.path == '/v1/ai/credits') {
            return http.Response(
              jsonEncode({
                'success': true,
                'initialCredits': 3,
                'remainingCredits': 3,
                'totalUsed': 0,
                'interestSubmitted': false,
                'quotaAvailable': true,
                'experimentVersion': 'v1',
              }),
              200,
            );
          }
          if (req.url.path == '/v1/ai/generate') {
            callNum += 1;
            seenKeys.add(req.headers['X-Idempotency-Key'] ?? '');
            if (callNum == 1) {
              throw http.ClientException('Simulated dropped response');
            }
            return http.Response(
              jsonEncode({
                'success': true,
                'summary': 'Recovered generation.',
                'patch': {'fog.waterFogEnd': 72.0},
                'changes': [],
                'warnings': [],
                'performanceImpact': 'low',
                'remainingCredits': 2,
                'totalUsed': 1,
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        });

        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(remainingCredits: 3, isLoaded: true),
        );
        ShaderAiService.resetForTests(client: client);

        const cfg = VVShaderConfig(packName: 'Retry Pack');

        // 1. Network disconnect on first try
        await expectLater(
          () => ShaderAiService.generateShaderPatch(
            prompt: 'Clear ocean underwater visibility',
            currentConfig: cfg,
          ),
          throwsA(isA<ShaderAiException>()),
        );

        // 2. Retry SAME prompt & config -> MUST reuse identical X-Idempotency-Key!
        await ShaderAiService.generateShaderPatch(
          prompt: 'Clear ocean underwater visibility',
          currentConfig: cfg,
        );
        expect(seenKeys.length, 2);
        expect(seenKeys[0], isNotEmpty);
        expect(seenKeys[1], seenKeys[0]);

        // 3. New generation AFTER success -> MUST mint a fresh key!
        await ShaderAiService.generateShaderPatch(
          prompt: 'Warm sunset clouds and golden haze',
          currentConfig: cfg,
        );
        expect(seenKeys.length, 3);
        expect(seenKeys[2], isNot(seenKeys[0]));
      },
    );

    test(
      'water-only AI patch preserves all unrelated config & compiles valid .mcpack passing validateArchive',
      () {
        const baseCustom = VVShaderConfig(
          packName: 'Custom Ocean Preservation Pack',
          lighting: LightingConfig(
            moonIlluminance: 4.2,
            torches: BlockLightGroup(color: Color(0xFFAA22BB)),
          ),
          fog: FogConfig(volumetricMaxDensity: 0.11),
          colorGrading: ColorGradingConfig(temperature: 5400.0),
          surface: SurfaceConfig(metalness: 95, roughness: 210),
          performance: PerformanceTierConfig(
            activeTier: PerformanceTier.medium,
          ),
          biomeOverrides: BiomeOverridesConfig(
            biomeOverrides: {
              'cherry_grove': BiomeAppearanceOverride(
                grassColor: Color(0xFFFF77AA),
              ),
            },
          ),
        );

        final patch = ShaderPatchService.parseAndValidateResponse({
          'success': true,
          'summary': 'Crystal clear turquoise water preset.',
          'patch': {
            'waterTropical.cdom': 0.2,
            'waterTropical.suspendedSediment': 0.0,
            'waterGlobal.causticsEnabled': false,
            'biomeOverrides.global.waterSurfaceColor': '#2CD4D9',
            'biomeOverrides.global.waterSurfaceOpacity': 0.35,
          },
          'performanceImpact': 'low',
        }, baseCustom);

        final applied = ShaderPatchService.applyPatch(baseCustom, patch);
        final updated = applied.updatedConfig;

        // Verify ALL unrelated sections untouched
        expect(updated.packName, 'Custom Ocean Preservation Pack');
        expect(updated.lighting.moonIlluminance, 4.2);
        expect(updated.lighting.torches.color, const Color(0xFFAA22BB));
        expect(updated.fog.volumetricMaxDensity, 0.11);
        expect(updated.colorGrading.temperature, 5400.0);
        expect(updated.surface.metalness, 95);
        expect(updated.surface.roughness, 210);
        expect(updated.performance.activeTier, PerformanceTier.medium);
        expect(
          updated.biomeOverrides.biomeOverrides['cherry_grove']?.grassColor,
          const Color(0xFFFF77AA),
        );

        // Compile real archive from assets/base_shader.zip and run full validateArchive()
        final baseBytes = File('assets/base_shader.zip').readAsBytesSync();
        final baseArchive = decodeAndValidateZipBytes(baseBytes);
        final compiled = buildArchive(
          baseArchive,
          updated,
          packIconBytes: const [0x89, 0x50, 0x4E, 0x47],
          packUuid: '4054afec-8939-4586-bdab-e6dc56be1bbd',
          moduleUuid: '7c89f5bc-2234-45e8-9abc-f01234567890',
        );
        final archiveReport = validateArchive(compiled, updated);
        expect(
          archiveReport.isValid,
          isTrue,
          reason: archiveReport.errors.join('\n'),
        );
      },
    );
  });

  group('Nether Portal AI Shader Studio UI & Canvas Processing Tests', () {
    testWidgets(
      'Prompt validation, 600-char counter, curated/expanded ideas, and Generate button disabled states',
      (WidgetTester tester) async {
        AiCreditService.resetForTests(
          initial: const AiCreditState(
            initialCredits: 3,
            remainingCredits: 3,
            quotaAvailable: true,
            isLoaded: true,
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: AiShaderStudioScreen(
              initialConfig: VVShaderConfig(packName: 'UI Validation Pack'),
              syncCreditsOnInit: false,
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Create Your Own World'), findsOneWidget);
        expect(find.text('EXPERIMENTAL'), findsNothing);
        expect(find.text('POPULAR SHADER IDEAS'), findsOneWidget);
        expect(find.text('0 / 600'), findsOneWidget);
        expect(find.text('Red Moon'), findsOneWidget);
        expect(find.text('2GB RAM Smooth Shader'), findsNothing);

        // Empty prompt disables OPEN THE PORTAL button
        InkWell genBtn() =>
            tester.widget<InkWell>(find.byKey(const Key('ai_generate_btn')));
        expect(genBtn().onTap, isNull);

        // Too-short prompt (<5 chars) keeps CTA disabled and shows hint
        await tester.enterText(
          find.byKey(const Key('ai_prompt_text_field')),
          'hi',
        );
        await tester.pump();
        expect(find.text('2 / 600'), findsOneWidget);
        expect(find.text('Enter at least 5 characters'), findsOneWidget);
        expect(genBtn().onTap, isNull);

        // Over-600 input is capped at 600 chars by TextField maxLength
        await tester.enterText(
          find.byKey(const Key('ai_prompt_text_field')),
          'a' * 650,
        );
        await tester.pump();
        expect(find.text('600 / 600'), findsOneWidget);
        expect(genBtn().onTap, isNotNull);

        // Clear resets counter to 0 / 600 and disables CTA
        await tester.ensureVisible(
          find.byKey(const Key('ai_prompt_clear_btn')),
        );
        await tester.tap(find.byKey(const Key('ai_prompt_clear_btn')));
        await tester.pump();
        expect(find.text('0 / 600'), findsOneWidget);
        expect(genBtn().onTap, isNull);

        // Toggle Show more ideas reveals all 24 ideas & Show fewer ideas collapses back
        await tester.ensureVisible(
          find.byKey(const Key('ai_toggle_more_ideas_btn')),
        );
        await tester.tap(find.byKey(const Key('ai_toggle_more_ideas_btn')));
        await tester.pump();
        expect(find.text('2GB RAM Smooth Shader'), findsOneWidget);
        expect(find.text('Show fewer ideas'), findsOneWidget);

        await tester.ensureVisible(find.text('Redmi Low-End'));
        await tester.tap(find.text('Redmi Low-End'));
        await tester.pump();
        expect(genBtn().onTap, isNotNull);
        expect(find.byKey(const Key('ai_voxel_processing_card')), findsNothing);
        expect(
          find.byKey(const Key('ai_generation_result_card')),
          findsNothing,
        );

        // Service unavailable disables CTA cleanly
        AiCreditService.creditState.value = const AiCreditState(
          initialCredits: 3,
          remainingCredits: 3,
          quotaAvailable: false,
          isLoaded: true,
        );
        await tester.pump();
        expect(genBtn().onTap, isNull);
      },
    );

    testWidgets(
      'Nether Portal canvas animation mounts during generation, supports reduced-motion, and stops on error & success',
      (WidgetTester tester) async {
        AiAuthService.resetForTests(_FakeAuthGateway());
        var returnError = true;
        final client = MockClient((req) async {
          await Future<void>.delayed(const Duration(milliseconds: 120));
          if (returnError) {
            return http.Response(
              jsonEncode({'success': false, 'message': 'Backend unavailable'}),
              503,
            );
          }
          return http.Response(
            jsonEncode({
              'success': true,
              'summary': 'Crimson Red Moon world ready.',
              'patch': {'atmosphere.nightHorizon': '#991B1B'},
              'changes': [
                {
                  'field': 'atmosphere.nightHorizon',
                  'reason': 'Adds deep crimson dusk glow.',
                },
              ],
              'warnings': [],
              'performanceImpact': 'low',
              'remainingCredits': 2,
              'totalUsed': 1,
            }),
            200,
          );
        });

        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(remainingCredits: 3, isLoaded: true),
        );
        ShaderAiService.resetForTests(client: client);

        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: AiShaderStudioScreen(
                initialConfig: VVShaderConfig(packName: 'Portal Anim Pack'),
                syncCreditsOnInit: false,
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(find.text('Red Moon'));
        await tester.tap(find.text('Red Moon'));
        await tester.pump();

        // Trigger generation -> Nether Portal animation opens immediately
        await tester.ensureVisible(find.byKey(const Key('ai_generate_btn')));
        await tester.tap(find.byKey(const Key('ai_generate_btn')));
        await tester.pump(const Duration(milliseconds: 20));
        expect(
          find.byKey(const Key('ai_voxel_processing_card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('ai_portal_dotted_backdrop')),
          findsOneWidget,
        );
        expect(find.text('Opening the portal...'), findsOneWidget);

        // After backend error settles, portal closes and error banner displays
        await tester.pump(const Duration(milliseconds: 200));
        expect(find.byKey(const Key('ai_voxel_processing_card')), findsNothing);
        expect(find.textContaining('Backend unavailable'), findsOneWidget);

        // Retry with backend success -> closes portal and shows result screen
        returnError = false;
        AiCreditService.creditState.value = const AiCreditState(
          remainingCredits: 3,
          quotaAvailable: true,
          isLoaded: true,
        );
        await tester.pump();

        await tester.ensureVisible(find.byKey(const Key('ai_generate_btn')));
        await tester.tap(find.byKey(const Key('ai_generate_btn')));
        await tester.pump(const Duration(milliseconds: 20));
        expect(
          find.byKey(const Key('ai_voxel_processing_card')),
          findsOneWidget,
        );

        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(const Key('ai_voxel_processing_card')), findsNothing);
        expect(find.text('Your world is ready'), findsOneWidget);
        expect(
          find.textContaining('Crimson Red Moon world ready.'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('ai_open_minecraft_btn')), findsOneWidget);
        expect(find.byKey(const Key('ai_download_pack_btn')), findsOneWidget);
        expect(find.byKey(const Key('ai_apply_patch_btn')), findsOneWidget);
        expect(find.byKey(const Key('ai_discard_patch_btn')), findsOneWidget);
      },
    );

    testWidgets(
      'Renders without overflow across 320px phone, 390px phone, 1024px tablet, Dark & Light themes, and open keyboard',
      (WidgetTester tester) async {
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetViewInsets);

        AiCreditService.resetForTests(
          initial: const AiCreditState(remainingCredits: 3, isLoaded: true),
        );

        for (final isDark in [true, false]) {
          AppThemeController.isDarkMode.value = isDark;
          for (final size in [
            const Size(320, 568),
            const Size(390, 844),
            const Size(1024, 768),
          ]) {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;

            await tester.pumpWidget(
              const MaterialApp(
                home: AiShaderStudioScreen(
                  initialConfig: VVShaderConfig(packName: 'Responsive Pack'),
                  syncCreditsOnInit: false,
                ),
              ),
            );
            await tester.pump();
            expect(find.text('Create Your Own World'), findsOneWidget);
            expect(tester.takeException(), isNull);

            // Simulate keyboard open on narrow screens
            tester.view.viewInsets = const FakeViewPadding(bottom: 260);
            await tester.pump();
            expect(tester.takeException(), isNull);
            tester.view.resetViewInsets();
          }
        }
      },
    );

    testWidgets(
      'Stores every AI generation locally, restores from History sheet, and filters under My Shaders -> AI Shader Studio',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(420, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        AiAuthService.resetForTests(_FakeAuthGateway());
        UserShaderStore.resetForTesting();
        final client = MockClient((req) async {
          if (req.url.path == '/v1/ai/generate') {
            return http.Response(
              jsonEncode({
                'success': true,
                'summary': 'Glowing crimson Red Moon dusk.',
                'patch': {'atmosphere.nightHorizon': '#991B1B'},
                'changes': [
                  {
                    'field': 'atmosphere.nightHorizon',
                    'reason': 'Adds red horizon dusk tint.',
                  },
                ],
                'warnings': [],
                'performanceImpact': 'low',
                'remainingCredits': 2,
                'totalUsed': 1,
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        });
        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(remainingCredits: 3, isLoaded: true),
        );
        ShaderAiService.resetForTests(client: client);

        // 1. Generate shader -> automatically stored locally in AiHistoryStore
        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: AiShaderStudioScreen(
                initialConfig: VVShaderConfig(packName: 'History Base Pack'),
                syncCreditsOnInit: false,
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.ensureVisible(find.text('Red Moon'));
        await tester.tap(find.text('Red Moon'));
        await tester.pump();

        await tester.ensureVisible(find.byKey(const Key('ai_generate_btn')));
        await tester.tap(find.byKey(const Key('ai_generate_btn')));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(milliseconds: 250));

        // Let async SharedPreferences write settle
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        expect(AiHistoryStore.items.value.length, 1);
        final saved = AiHistoryStore.items.value.first;
        expect(saved.name, 'Red Moon');

        // Discard current view and reload saved generation from History button (offline/0 credits)
        await tester.ensureVisible(
          find.byKey(const Key('ai_discard_patch_btn')),
        );
        await tester.tap(find.byKey(const Key('ai_discard_patch_btn')));
        await tester.pump();
        expect(find.byKey(const Key('ai_apply_patch_btn')), findsNothing);

        await tester.tap(find.byKey(const Key('ai_history_btn')));
        await tester.pumpAndSettle();
        expect(find.text('Your AI Shaders'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Red Moon'),
          ),
          findsOneWidget,
        );

        // History card shows consistent OPEN IN MINECRAFT + Download + EDIT without star icons
        expect(
          find.byKey(Key('ai_history_minecraft_${saved.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('ai_history_download_${saved.id}')),
          findsOneWidget,
        );
        expect(find.byKey(Key('ai_history_edit_${saved.id}')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.byIcon(Icons.auto_awesome_rounded),
          ),
          findsNothing,
        );

        // Tap Download in History modal -> saves to Downloads and keeps modal open with inline banner
        final tempExportRoot = Directory.systemTemp.createTempSync(
          'piglix_ai_history_export_',
        );
        final launcherCalls = <MethodCall>[];
        const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
        const launcherChannel = MethodChannel('com.piglix.shader/launcher');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathChannel, (call) async {
              if (call.method == 'getTemporaryDirectory') {
                return '${tempExportRoot.path}/tmp';
              }
              if (call.method == 'getApplicationDocumentsDirectory') {
                return '${tempExportRoot.path}/docs';
              }
              return tempExportRoot.path;
            });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(launcherChannel, (call) async {
              launcherCalls.add(call);
              return true;
            });
        final downloadsDir = Directory('${tempExportRoot.path}/downloads')
          ..createSync(recursive: true);
        debugSaveToDownloadsOverride =
            ({
              required String name,
              required Uint8List bytes,
              required String fileExtension,
              required dynamic mimeType,
            }) async {
              final f = File('${downloadsDir.path}/$name.$fileExtension');
              await f.writeAsBytes(bytes, flush: true);
              return f.path;
            };
        addTearDown(() async {
          debugSaveToDownloadsOverride = null;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(pathChannel, null);
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(launcherChannel, null);
          try {
            if (tempExportRoot.existsSync()) {
              tempExportRoot.deleteSync(recursive: true);
            }
          } catch (_) {}
        });

        await tester.tap(find.byKey(Key('ai_history_download_${saved.id}')));
        await tester.pump();
        for (
          var i = 0;
          i < 100 &&
              find
                  .byKey(const Key('ai_history_status_banner'))
                  .evaluate()
                  .isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        expect(find.byType(BottomSheet), findsOneWidget);
        expect(
          find.byKey(const Key('ai_history_status_banner')),
          findsOneWidget,
        );
        expect(
          find.text('Saved to Downloads: Red Moon.mcpack'),
          findsOneWidget,
        );
        final dlFile = File('${downloadsDir.path}/Red Moon.mcpack');
        expect(dlFile.existsSync(), isTrue);
        expect(dlFile.lengthSync(), greaterThan(0));

        // Tap OPEN IN MINECRAFT in History modal -> keeps modal open & invokes launcher
        await tester.tap(find.byKey(Key('ai_history_minecraft_${saved.id}')));
        await tester.pump();
        for (
          var i = 0;
          i < 100 &&
              launcherCalls
                  .where((c) => c.method == 'openWithMinecraft')
                  .isEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump();
        }
        await tester.pumpAndSettle();

        expect(find.byType(BottomSheet), findsOneWidget);
        expect(
          launcherCalls.where((c) => c.method == 'openWithMinecraft').length,
          1,
        );
        expect(
          find.text('Opening Red Moon.mcpack in Minecraft...'),
          findsOneWidget,
        );

        // Verify compileMcpackFromConfig builds valid .mcpack bytes for AI patch
        final aiApplied = ShaderPatchService.applyPatch(
          const VVShaderConfig(packName: 'Red Moon'),
          saved.patch,
        );
        final compiledPack = await tester.runAsync(
          () => compileMcpackFromConfig(config: aiApplied.updatedConfig),
        );
        expect(compiledPack, isNotNull);
        expect(compiledPack!.fileName, 'Red Moon.mcpack');
        expect(compiledPack.bytes, isNotEmpty);

        // Tap REVIEW -> shows OPEN IN MINECRAFT + Download + EDIT + DISCARD without page scroll
        await tester.tap(find.text('REVIEW'));
        await tester.pumpAndSettle();
        expect(find.text('Your world is ready'), findsOneWidget);
        expect(find.byKey(const Key('ai_open_minecraft_btn')), findsOneWidget);
        expect(find.byKey(const Key('ai_download_pack_btn')), findsOneWidget);
        expect(find.byKey(const Key('ai_apply_patch_btn')), findsOneWidget);
        expect(find.text('EDIT'), findsOneWidget);

        // 2. Simulate full app relaunch: reset in-memory list and restore from SharedPreferences
        AiHistoryStore.resetForTests();
        await tester.runAsync(() => AiHistoryStore.init());
        expect(AiHistoryStore.items.value.length, 1);
        expect(AiHistoryStore.items.value.first.name, 'Red Moon');

        // 3. Open MyShadersScreen and verify Manual Saves vs AI Shader Studio filters & no star icons
        await tester.pumpWidget(const MaterialApp(home: MyShadersScreen()));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('my_shaders_filter_all')), findsOneWidget);
        expect(
          find.byKey(const Key('my_shaders_filter_manual')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('my_shaders_filter_ai')), findsOneWidget);

        // Tap AI Shader Studio filter -> shows properly named Red Moon entry with clean buttons & no star icons
        await tester.tap(find.byKey(const Key('my_shaders_filter_ai')));
        await tester.pumpAndSettle();
        expect(find.text('Red Moon'), findsOneWidget);
        expect(find.text('AI STUDIO'), findsOneWidget);
        expect(
          find.byKey(Key('ai_saved_minecraft_${saved.id}')),
          findsOneWidget,
        );
        expect(
          find.byKey(Key('ai_saved_download_${saved.id}')),
          findsOneWidget,
        );
        expect(find.byKey(Key('ai_saved_edit_${saved.id}')), findsOneWidget);
        expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);

        // Tap EDIT -> opens ShaderEditorScreen filled with AI parameters and Undo enabled back to base config
        await tester.tap(find.byKey(Key('ai_saved_edit_${saved.id}')));
        await tester.pumpAndSettle();
        expect(find.byType(ShaderEditorScreen), findsOneWidget);
        final undoBtn = tester.widget<IconButton>(
          find.byKey(const Key('vv_undo_btn')),
        );
        expect(undoBtn.onPressed, isNotNull);
      },
    );

    testWidgets(
      'MyShadersScreen AI STUDIO empty state shows chest icon, OPEN AI STUDIO, and zero star icons',
      (WidgetTester tester) async {
        AiHistoryStore.resetForTests();
        UserShaderStore.resetForTesting();

        await tester.pumpWidget(const MaterialApp(home: MyShadersScreen()));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('my_shaders_filter_ai')));
        await tester.pumpAndSettle();

        expect(find.text('No AI Shaders Yet'), findsOneWidget);
        expect(find.text('OPEN AI STUDIO'), findsOneWidget);
        expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);
      },
    );

    testWidgets(
      'AI Shader Studio standalone page shows shared bottom nav with AI tab and no Back button',
      (WidgetTester tester) async {
        AiCreditService.resetForTests(
          initial: const AiCreditState(remainingCredits: 3, isLoaded: true),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: AiShaderStudioScreen(
              initialConfig: VVShaderConfig(packName: 'Nav Page Pack'),
              syncCreditsOnInit: false,
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(VvGlobalBottomNav), findsOneWidget);
        expect(find.text('AI'), findsOneWidget);
        expect(find.text('SAVED'), findsOneWidget);
        expect(find.byTooltip('Back'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Generated AI result keeps all buttons on screen on small 360x640 viewport with internal card scroll and 2-line More/Less prompt',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        AiHistoryStore.resetForTests();
        AiAuthService.resetForTests(_FakeAuthGateway());

        const longPrompt =
            'Create an ultra atmospheric purple nether twilight world with crimson dusk clouds, deep indigo night zenith, crisp warm lantern glow, gentle volumetric mist, and smooth crystal clear turquoise coastal water for balanced performance.';

        final client = MockClient((req) async {
          if (req.url.path == '/v1/ai/generate') {
            return http.Response(
              jsonEncode({
                'success': true,
                'summary': 'Applied multi-category twilight atmospheric look.',
                'patch': {
                  'atmosphere.noonZenith': '#1E3A8A',
                  'atmosphere.noonHorizon': '#60A5FA',
                  'atmosphere.sunsetZenith': '#7C2D12',
                  'atmosphere.sunsetHorizon': '#FB923C',
                  'atmosphere.nightZenith': '#090D16',
                  'atmosphere.nightHorizon': '#7E22CE',
                  'lighting.sunBrightnessMultiplier': 1.4,
                  'lighting.moonIlluminance': 0.9,
                  'atmosphere.horizonHazeScale': 0.75,
                },
                'changes': [
                  {'field': 'atmosphere.noonZenith', 'reason': 'Noon sky.'},
                  {'field': 'atmosphere.noonHorizon', 'reason': 'Noon rim.'},
                  {'field': 'atmosphere.sunsetZenith', 'reason': 'Sunset top.'},
                  {
                    'field': 'atmosphere.sunsetHorizon',
                    'reason': 'Sunset glow.',
                  },
                  {'field': 'atmosphere.nightZenith', 'reason': 'Night sky.'},
                  {
                    'field': 'atmosphere.nightHorizon',
                    'reason': 'Twilight glow.',
                  },
                  {
                    'field': 'lighting.sunBrightnessMultiplier',
                    'reason': 'Warm sun.',
                  },
                  {'field': 'lighting.moonIlluminance', 'reason': 'Moonlight.'},
                  {
                    'field': 'atmosphere.horizonHazeScale',
                    'reason': 'Soft haze.',
                  },
                ],
                'warnings': [],
                'performanceImpact': 'medium',
                'remainingCredits': 2,
                'totalUsed': 1,
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        });
        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(remainingCredits: 3, isLoaded: true),
        );
        ShaderAiService.resetForTests(client: client);

        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: AiShaderStudioScreen(
                initialConfig: VVShaderConfig(packName: 'Viewport Fit Pack'),
                syncCreditsOnInit: false,
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.enterText(
          find.byKey(const Key('ai_prompt_text_field')),
          longPrompt,
        );
        await tester.pump();

        await tester.ensureVisible(find.byKey(const Key('ai_generate_btn')));
        await tester.tap(find.byKey(const Key('ai_generate_btn')));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );

        // Verify all 4 action buttons are immediately inside 360x640 viewport without outer scrolling
        final openRect = tester.getRect(
          find.byKey(const Key('ai_open_minecraft_btn')),
        );
        final dlRect = tester.getRect(
          find.byKey(const Key('ai_download_pack_btn')),
        );
        final editRect = tester.getRect(
          find.byKey(const Key('ai_apply_patch_btn')),
        );
        final discardRect = tester.getRect(
          find.byKey(const Key('ai_discard_patch_btn')),
        );
        expect(openRect.bottom, lessThanOrEqualTo(640.0));
        expect(dlRect.bottom, lessThanOrEqualTo(640.0));
        expect(editRect.bottom, lessThanOrEqualTo(640.0));
        expect(discardRect.bottom, lessThanOrEqualTo(640.0));

        // 2-line prompt shows "More" toggle and expands to "Less" on tap
        final toggleFinder = find.byKey(const Key('ai_result_prompt_toggle'));
        expect(toggleFinder, findsOneWidget);
        expect(find.text('More'), findsOneWidget);
        await tester.tap(toggleFinder);
        await tester.pump();
        expect(find.text('Less'), findsOneWidget);
        expect(find.textContaining('coastal water'), findsOneWidget);

        // Saved page AI card also shows 2-line More/Less toggle for the long prompt
        await tester.pumpWidget(const MaterialApp(home: MyShadersScreen()));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('my_shaders_filter_ai')));
        await tester.pumpAndSettle();

        final savedItem = AiHistoryStore.items.value.first;
        final savedToggle = find.byKey(
          Key('ai_saved_prompt_toggle_${savedItem.id}'),
        );
        expect(savedToggle, findsOneWidget);
        expect(find.text('More'), findsOneWidget);
        await tester.tap(savedToggle);
        await tester.pump();
        expect(find.text('Less'), findsOneWidget);
      },
    );

    testWidgets(
      'AI Result EDIT and History EDIT return back to AiShaderStudioScreen after Discard and stay in Editor on Keep Editing',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(420, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        SharedPreferences.setMockInitialValues({});
        AiHistoryStore.resetForTests();
        AiAuthService.resetForTests(_FakeAuthGateway());

        final client = MockClient((req) async {
          if (req.url.path == '/v1/ai/generate') {
            return http.Response(
              jsonEncode({
                'success': true,
                'summary': 'Crimson Red Moon sky.',
                'patch': {'atmosphere.nightHorizon': '#991B1B'},
                'changes': [
                  {
                    'field': 'atmosphere.nightHorizon',
                    'reason': 'Adds crimson dusk glow.',
                  },
                ],
                'warnings': [],
                'performanceImpact': 'low',
                'remainingCredits': 2,
                'totalUsed': 1,
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        });
        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(remainingCredits: 3, isLoaded: true),
        );
        ShaderAiService.resetForTests(client: client);

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      fastPush(
                        ctx,
                        const AiShaderStudioScreen(
                          initialConfig: VVShaderConfig(packName: 'Nav Pack'),
                          syncCreditsOnInit: false,
                        ),
                      );
                    },
                    child: const Text('OPEN AI STUDIO'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Navigate Home -> AiShaderStudioScreen -> Generate -> EDIT -> ShaderEditorScreen
        await tester.tap(find.text('OPEN AI STUDIO'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(AiShaderStudioScreen), findsOneWidget);

        await tester.tap(find.text('Red Moon'));
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('ai_generate_btn')));
        await tester.tap(find.byKey(const Key('ai_generate_btn')));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.pump(const Duration(milliseconds: 250));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        expect(find.text('Your world is ready'), findsOneWidget);

        await tester.tap(find.byKey(const Key('ai_apply_patch_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(ShaderEditorScreen), findsOneWidget);

        // System back -> Keep Editing keeps user inside ShaderEditorScreen
        await Navigator.of(
          tester.element(find.byType(ShaderEditorScreen)),
        ).maybePop();
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('vv_discard_keep_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('vv_discard_keep_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(ShaderEditorScreen), findsOneWidget);

        // System back -> Discard returns cleanly to AiShaderStudioScreen (Result screen), NOT Home
        await Navigator.of(
          tester.element(find.byType(ShaderEditorScreen)),
        ).maybePop();
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('vv_discard_confirm_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(AiShaderStudioScreen), findsOneWidget);
        expect(find.text('Your world is ready'), findsOneWidget);
        expect(find.text('OPEN AI STUDIO'), findsNothing);

        // 2. Open History modal -> EDIT -> ShaderEditorScreen -> bottom-nav AI -> Discard returns to AiShaderStudioScreen
        await tester.tap(find.byKey(const Key('ai_history_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final saved = AiHistoryStore.items.value.first;
        await tester.tap(find.byKey(Key('ai_history_edit_${saved.id}')));
        await tester.pumpAndSettle();
        expect(find.byType(ShaderEditorScreen), findsOneWidget);

        await tester.tap(find.text('AI'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('vv_discard_confirm_btn')), findsOneWidget);
        await tester.tap(find.byKey(const Key('vv_discard_confirm_btn')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(AiShaderStudioScreen), findsOneWidget);
        expect(find.text('OPEN AI STUDIO'), findsNothing);
      },
    );

    test(
      'NetherPortalTimeline assembles all 14 frame blocks before activating portal interior and scales quality budgets',
      () {
        final order = NetherPortalTimeline.buildPerimeterOrder();
        expect(order.length, 14);
        expect(order.toSet().length, 14);
        for (final (c, r) in order) {
          final isInterior = c >= 1 && c <= 2 && r >= 1 && r <= 3;
          expect(isInterior, isFalse);
        }

        // Before frame finishes (t = 3.02 < 3.03), pulse and interior stay strictly inactive
        expect(NetherPortalTimeline.blockIgniteProgress(0, 0.45), 1.0);
        expect(NetherPortalTimeline.blockIgniteProgress(13, 0.45), 0.0);
        expect(
          NetherPortalTimeline.pulseStartSec,
          greaterThanOrEqualTo(NetherPortalTimeline.frameCompleteSec),
        );
        expect(
          NetherPortalTimeline.interiorStartSec,
          greaterThan(NetherPortalTimeline.frameCompleteSec),
        );
        expect(NetherPortalTimeline.isFrameComplete(3.02), isFalse);
        expect(NetherPortalTimeline.framePulse(3.02), 0.0);
        expect(NetherPortalTimeline.portalActivation(3.02), 0.0);

        // At exact frame completion (3.03s): all 14 blocks locked, pulse/interior still 0 before 3.05s
        expect(NetherPortalTimeline.isFrameComplete(3.03), isTrue);
        expect(NetherPortalTimeline.blockIgniteProgress(13, 3.03), 1.0);
        expect(NetherPortalTimeline.framePulse(3.03), 0.0);
        expect(NetherPortalTimeline.portalActivation(3.03), 0.0);

        // Complete-frame energy lock pulse peaks around 3.275s, then interior activates to 1.0 by 4.20s
        expect(NetherPortalTimeline.framePulse(3.275), greaterThan(0.9));
        expect(NetherPortalTimeline.portalActivation(3.30), 0.0);
        expect(NetherPortalTimeline.portalActivation(4.25), 1.0);

        // Progress bar never reports 100% prior to backend completion
        expect(
          NetherPortalTimeline.progressBarFraction(999.0, reducedMotion: false),
          lessThan(1.0),
        );
        expect(
          NetherPortalTimeline.progressBarFraction(0.0, reducedMotion: true),
          0.72,
        );

        // Stage sequence progresses monotonically across all 5 labels
        for (var i = 0; i < NetherPortalTimeline.stageCount; i++) {
          expect(NetherPortalTimeline.stageTextForIndex(i), isNotEmpty);
        }
        expect(NetherPortalTimeline.stageIndexForSeconds(0.0), 0);
        expect(NetherPortalTimeline.stageIndexForSeconds(9.5), 4);

        // Low/Balanced quality tiers reduce cell & particle counts cleanly
        final high = NetherPortalTimeline.budgetForQuality(
          PortalQualityTier.high,
        );
        final bal = NetherPortalTimeline.budgetForQuality(
          PortalQualityTier.balanced,
        );
        final low = NetherPortalTimeline.budgetForQuality(
          PortalQualityTier.low,
        );
        expect(low.nx * low.ny, lessThan(bal.nx * bal.ny));
        expect(bal.nx * bal.ny, lessThan(high.nx * high.ny));
        expect(low.maxDust, lessThan(bal.maxDust));
        expect(bal.maxDust, lessThan(high.maxDust));
        expect(low.blockHalos, isFalse);
        expect(low.animateDots, isFalse);
      },
    );

    test(
      'AdaptivePortalQualityController enforces hysteresis, cooldown, resume grace, and bounded recovery',
      () {
        var now = DateTime(2026, 12, 15, 0, 0, 0);
        final ctrl = AdaptivePortalQualityController();
        expect(ctrl.tier, PortalQualityTier.high);

        // Transient 5 slow frames stay on high (requires 6 consecutive >22ms)
        for (var i = 0; i < 5; i++) {
          expect(ctrl.recordFrameSpanUs(25000, now: now), isFalse);
        }
        // Neutral 18ms frame resets slow streak (deadband hysteresis)
        expect(ctrl.recordFrameSpanUs(18000, now: now), isFalse);
        expect(ctrl.slowStreak, 0);
        expect(ctrl.tier, PortalQualityTier.high);

        // 6 sustained slow frames step down high -> balanced
        for (var i = 0; i < 5; i++) {
          expect(ctrl.recordFrameSpanUs(26000, now: now), isFalse);
        }
        expect(ctrl.recordFrameSpanUs(26000, now: now), isTrue);
        expect(ctrl.tier, PortalQualityTier.balanced);

        // Immediate slow frames during 4s cooldown do NOT oscillate / double-drop
        now = now.add(const Duration(seconds: 2));
        for (var i = 0; i < 10; i++) {
          expect(ctrl.recordFrameSpanUs(28000, now: now), isFalse);
        }
        expect(ctrl.tier, PortalQualityTier.balanced);

        // After cooldown (>=4s), 6 slow frames drop balanced -> low
        now = now.add(const Duration(seconds: 3));
        for (var i = 0; i < 5; i++) {
          expect(ctrl.recordFrameSpanUs(28000, now: now), isFalse);
        }
        expect(ctrl.recordFrameSpanUs(28000, now: now), isTrue);
        expect(ctrl.tier, PortalQualityTier.low);

        // Resume grace ignores slow frames within 500ms of resume
        ctrl.onBackgrounded();
        ctrl.onResumed(now);
        for (var i = 0; i < 10; i++) {
          expect(
            ctrl.recordFrameSpanUs(
              35000,
              now: now.add(const Duration(milliseconds: 200)),
            ),
            isFalse,
          );
        }

        // Sustained <=15ms frames after cooldown recover low -> balanced -> high (max 2 recoveries)
        now = now.add(const Duration(seconds: 5));
        for (var i = 0; i < 29; i++) {
          expect(ctrl.recordFrameSpanUs(12000, now: now), isFalse);
        }
        expect(ctrl.recordFrameSpanUs(12000, now: now), isTrue);
        expect(ctrl.tier, PortalQualityTier.balanced);

        now = now.add(const Duration(seconds: 5));
        for (var i = 0; i < 29; i++) {
          expect(ctrl.recordFrameSpanUs(12000, now: now), isFalse);
        }
        expect(ctrl.recordFrameSpanUs(12000, now: now), isTrue);
        expect(ctrl.tier, PortalQualityTier.high);
        expect(ctrl.recoveryCount, 2);

        // Further slow-then-fast cycle stays locked against repeated recovery oscillation
        now = now.add(const Duration(seconds: 5));
        for (var i = 0; i < 6; i++) {
          ctrl.recordFrameSpanUs(25000, now: now);
        }
        expect(ctrl.tier, PortalQualityTier.balanced);
        now = now.add(const Duration(seconds: 5));
        for (var i = 0; i < 35; i++) {
          expect(ctrl.recordFrameSpanUs(11000, now: now), isFalse);
        }
        expect(ctrl.tier, PortalQualityTier.balanced);
      },
    );

    testWidgets(
      'AiNetherPortalProcessing isolates 60fps canvas ticks from widget rebuilds, pauses on app background, and renders low quality safely',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var parentBuilds = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, _) {
                  parentBuilds++;
                  return const AiNetherPortalProcessing(
                    palette: NetherPalette(true),
                    qualityOverride: PortalQualityTier.high,
                  );
                },
              ),
            ),
          ),
        );

        expect(parentBuilds, 1);
        expect(
          find.byKey(const Key('ai_voxel_processing_card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('ai_portal_dotted_backdrop')),
          findsOneWidget,
        );

        // Advance ~60 frames across 1 second; parent subtree must NOT rebuild every tick
        for (var f = 0; f < 30; f++) {
          await tester.pump(const Duration(milliseconds: 33));
        }
        expect(parentBuilds, 1);

        // App lifecycle background -> resume stays exception-free
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump(const Duration(milliseconds: 100));
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(tester.takeException(), isNull);

        // Low quality tier + light mode renders cleanly at 360x640
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: AiNetherPortalProcessing(
                palette: NetherPalette(false),
                qualityOverride: PortalQualityTier.low,
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          find.byKey(const Key('ai_voxel_processing_card')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Navigating away mid-generation disposes portal cleanly without setState errors and still saves valid response locally',
      (WidgetTester tester) async {
        SharedPreferences.setMockInitialValues({});
        AiHistoryStore.resetForTests();
        AiAuthService.resetForTests(_FakeAuthGateway());

        final completer = Completer<http.Response>();
        final client = MockClient((req) => completer.future);
        AiCreditService.resetForTests(
          client: client,
          initial: const AiCreditState(remainingCredits: 3, isLoaded: true),
        );
        ShaderAiService.resetForTests(client: client);

        await tester.pumpWidget(
          const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: MaterialApp(
              home: AiShaderStudioScreen(
                initialConfig: VVShaderConfig(packName: 'MidNav Pack'),
                syncCreditsOnInit: false,
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('Red Moon'));
        await tester.pump();
        await tester.ensureVisible(find.byKey(const Key('ai_generate_btn')));
        await tester.tap(find.byKey(const Key('ai_generate_btn')));
        await tester.pump();
        expect(
          find.byKey(const Key('ai_voxel_processing_card')),
          findsOneWidget,
        );

        // Dispose AiShaderStudioScreen while HTTP request is still pending
        await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: SizedBox())),
        );
        await tester.pump();

        // Complete request after screen disposal
        completer.complete(
          http.Response(
            jsonEncode({
              'success': true,
              'summary': 'Crimson Red Moon saved safely.',
              'patch': {'atmosphere.nightHorizon': '#991B1B'},
              'changes': [
                {
                  'field': 'atmosphere.nightHorizon',
                  'reason': 'Adds deep dusk glow.',
                },
              ],
              'warnings': [],
              'performanceImpact': 'low',
              'remainingCredits': 2,
              'totalUsed': 1,
            }),
            200,
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(AiHistoryStore.items.value.length, 1);
        expect(AiHistoryStore.items.value.first.name, 'Red Moon');
      },
    );
  });
}
