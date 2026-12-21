import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/main.dart';

void main() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('mila.agent/native'),
    (call) async {
      if (call.method == 'getDashboard') {
        return <String, Object?>{
          'tasks': <Object?>[],
          'history': <Object?>[],
          'accessibilityEnabled': false,
          'totalExecutions': 0,
          'totalRuntimeMs': 0,
          'pendingCount': 0,
        };
      }
      return null;
    },
  );

  testWidgets('Mila Flutter shell renders the main workspace', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Mila Agent'), findsOneWidget);
    expect(find.text('Your automation workspace'), findsOneWidget);
    expect(find.text('Your automations'), findsOneWidget);
    expect(find.text('Record'), findsOneWidget);
  });
}
