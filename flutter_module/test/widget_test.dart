import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/main.dart';

void main() {
  testWidgets('Mila Flutter shell renders the main workspace', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    expect(find.text('Mila Agent'), findsOneWidget);
    expect(find.text('Your automation workspace'), findsOneWidget);
    expect(find.text('Your automations'), findsOneWidget);
    expect(find.text('Record'), findsOneWidget);
  });
}
