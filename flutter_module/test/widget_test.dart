import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Scrollable;
import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('mila.agent/native'),
    (call) async {
      if (call.method == 'getDashboard') {
        return <String, Object?>{
          'tasks': <Object?>[],
          'history': <Object?>[],
          'variables': <Object?>[],
          'folders': <Object?>[],
          'textGroups': <Object?>[],
          'recognitionAssets': <Object?>[],
          'assetGroups': <Object?>['Default'],
          'actionGroupTemplates': <Object?>[],
          'actionCatalog': <Object?>[],
          'applicationSettings': <String, Object?>{},
          'appearanceSettings': <String, Object?>{},
          'paletteOptions': <Object?>[],
          'accessibilityEnabled': false,
          'notificationListenerEnabled': false,
          'screenCaptureRunning': false,
          'totalExecutions': 0,
          'totalRuntimeMs': 0,
          'pendingCount': 0,
        };
      }
      if (call.method == 'getAiChatSettings') {
        return <String, Object?>{
          'configured': false,
          'endpoint': '',
          'model': '',
          'tokenConfigured': false,
        };
      }
      return null;
    },
  );

  testWidgets('Home is overview-only and exposes exactly the four product tabs', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsWidgets);
    expect(find.text('Automation'), findsWidgets);
    expect(find.text('AI Chat'), findsOneWidget);
    expect(find.text('Settings'), findsWidgets);

    expect(find.text('Start now'), findsNothing);
    expect(find.text('Record'), findsNothing);
    expect(find.text('Auto Clicker'), findsNothing);
  });

  testWidgets('Automation owns task creation and the quick-clicker entry', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Automation').last);
    await tester.pumpAndSettle();

    expect(find.text('Search automations'), findsOneWidget);
    expect(find.text('Create task'), findsOneWidget);
    expect(find.text('Quick clicker'), findsOneWidget);
  });

  testWidgets('AI Chat has an explicit unconfigured state rather than a fake response', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('AI Chat').last);
    await tester.pumpAndSettle();

    expect(find.text('Describe an automation'), findsOneWidget);
    expect(find.text('Connect an AI model'), findsOneWidget);
    expect(find.text('Set up'), findsOneWidget);
  });

  testWidgets('Settings keeps Android permissions and About information', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Android permissions'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Android permissions'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('About Mila'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('About Mila'));
    await tester.pumpAndSettle();

    expect(find.text('Mila Agent'), findsWidgets);
    expect(find.text('User-controlled automation runs locally after Android permissions are granted.'), findsOneWidget);
  });
}
