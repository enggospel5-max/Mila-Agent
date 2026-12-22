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
          'accessibilityEnabled': false,
          'notificationListenerEnabled': false,
          'screenCaptureRunning': false,
          'totalExecutions': 0,
          'totalRuntimeMs': 0,
          'pendingCount': 0,
        };
      }
      return null;
    },
  );

  testWidgets('Reference navigation exposes Home, Auto, Settings and About', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsWidgets);
    expect(find.text('Record'), findsOneWidget);
    expect(find.text('Start now'), findsOneWidget);
    expect(find.text('Auto Clicker'), findsOneWidget);
    await tester.tap(find.text('Auto Clicker'));
    await tester.pumpAndSettle();
    expect(find.text('CLICK WORKSPACE'), findsOneWidget);
    expect(find.text('Choose and open target app'), findsOneWidget);
    expect(find.text('Pick point on this screen'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Tap interval'),
      240,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Tap interval'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Repeat until Stop'),
      240,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Repeat until Stop'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Task record'),
      260,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Task record'), findsOneWidget);

    await tester.tap(find.text('Auto').last);
    await tester.pumpAndSettle();
    expect(find.text('Search automations'), findsOneWidget);

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Floating panel'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Floating panel'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Android permissions'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Android permissions'), findsOneWidget);

    await tester.tap(find.text('About').last);
    await tester.pumpAndSettle();
    expect(find.text('Mila Agent'), findsOneWidget);
    expect(find.text('User-controlled automation'), findsOneWidget);
  });
}
