import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'overlay.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = MilaStore();
  await store.initialize();
  runApp(MilaApp(store: store));
}

@pragma('vm:entry-point')
void floatingMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const FloatingControllerApp());
}

@pragma('vm:entry-point')
void pickerMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AccessibilityPickerApp());
}
