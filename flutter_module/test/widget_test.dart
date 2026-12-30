import 'package:flutter/foundation.dart' show ValueKey;
import 'package:material_3_expressive/material_3_expressive.dart' show M3EListItem;
import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter/widgets.dart' as flutter_widgets;
import 'package:material_ui/material_ui.dart' show ListView, NavigationBar, ReorderableListView, SingleChildScrollView;
import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/main.dart';
import 'package:mila_flutter_module/mila_database.dart';
import 'package:mila_flutter_module/mila_runtime.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _scrollControllerToEnd(
  WidgetTester tester,
  flutter_widgets.ScrollController controller, {
  Finder? target,
}) async {
  expect(controller.hasClients, isTrue);
  controller.jumpTo(controller.position.maxScrollExtent);
  await tester.pumpAndSettle();
  if (target != null) {
    await tester.ensureVisible(target.last);
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
  }
}

Future<void> _pumpFloatingWorkspace(WidgetTester tester) async {
  MilaNative.markRunningInsideFloatingOverlay();
  await tester.pumpWidget(const MilaApp(floatingOnly: true));
  await tester.pumpAndSettle();
}

Future<void> _openNewAutomation(WidgetTester tester) async {
  await tester.tap(find.text('New'));
  await tester.pumpAndSettle();
  expect(find.text('Add a step'), findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    await MilaNative.configureDatabaseForTesting(
      MilaDatabase(
        factory: databaseFactoryFfiNoIsolate,
        databasePath: inMemoryDatabasePath,
      ),
    );
  });

  testWidgets('Launcher is only the Android permission gate', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    expect(find.text('Mila'), findsOneWidget);
    expect(find.text('Required'), findsOneWidget);
    expect(find.text('Display over other apps'), findsOneWidget);
    expect(find.text('Accessibility'), findsOneWidget);
    expect(find.text('Background reliability'), findsOneWidget);
    expect(find.text('Unrestricted battery'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    // Exact alarms are shown only on Android 12+ and remain optional.
    expect(find.text('Open floating workspace'), findsOneWidget);

    expect(find.byType(ListView), findsOneWidget);
    expect(find.byType(ReorderableListView), findsNothing);
    expect(find.text('Home'), findsNothing);
    expect(find.text('Automation'), findsNothing);
    expect(find.text('AI Chat'), findsNothing);
    expect(find.byTooltip('Guide'), findsNothing);
  });

  testWidgets('Floating workspace owns the automation interface', (tester) async {
    await _pumpFloatingWorkspace(tester);

    expect(find.text('Mila'), findsOneWidget);
    expect(find.text('Automation'), findsOneWidget);
    expect(find.text('Create your first automation'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
    expect(find.byTooltip('Open app'), findsOneWidget);
    expect(find.text('Pick'), findsNothing);
    expect(find.byKey(const ValueKey<String>('floating-tools-button')), findsOneWidget);
    expect(find.byTooltip('Minimize'), findsOneWidget);
    expect(find.byType(ReorderableListView), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Home'), findsNothing);
    expect(find.text('AI Chat'), findsNothing);
  });

  testWidgets('New automation opens the shared ordered editor in the floating workspace', (tester) async {
    await _pumpFloatingWorkspace(tester);
    await _openNewAutomation(tester);

    expect(find.text('Task details'), findsNothing);
    expect(find.text('Task configuration'), findsNothing);
    expect(find.textContaining('Maximum runtime'), findsNothing);
    expect(find.byTooltip('More editor actions'), findsOneWidget);

    await tester.tap(find.text('Add action').last);
    await tester.pumpAndSettle();
    expect(find.text('Search actions'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('action-library-search')),
        matching: find.byType(EditableText),
      ),
      'Wait',
    );
    await tester.pumpAndSettle();
    expect(find.text('Wait'), findsNWidgets(2));
    await tester.tap(find.text('Wait').last);
    await tester.pumpAndSettle();

    expect(find.text('Pick'), findsNothing);
    expect(find.text('More'), findsNothing);
    expect(find.text('On success / failure'), findsOneWidget);

    final actionList = tester.widget<ReorderableListView>(
      find.byKey(const ValueKey<String>('automation-action-list')),
    );
    await _scrollControllerToEnd(
      tester,
      actionList.scrollController!,
      target: find.text('Done'),
    );
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    expect(find.text('1 step'), findsOneWidget);
  });

  testWidgets('Run another automation picks an existing saved task', (tester) async {
    await MilaNative.saveTask(<String, dynamic>{
      'id': 'child-automation',
      'name': 'Child automation',
      'enabled': true,
      'steps': <dynamic>[
        <String, dynamic>{'id': 'child-wait', 'type': 'wait', 'duration_ms': 100},
      ],
    });

    await _pumpFloatingWorkspace(tester);
    await _openNewAutomation(tester);
    await tester.tap(find.text('Add action').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('action-library-search')),
      'Run another automation',
    );
    await tester.pumpAndSettle();
    expect(find.text('Run another automation'), findsNWidgets(2));
    await tester.tap(find.text('Run another automation').last);
    await tester.pumpAndSettle();

    expect(find.text('Choose automation'), findsOneWidget);
    await tester.tap(find.text('Choose automation'));
    await tester.pumpAndSettle();
    expect(find.text('Child automation'), findsOneWidget);
    await tester.tap(find.widgetWithText(M3EListItem, 'Child automation'));
    await tester.pumpAndSettle();
    expect(find.text('Child automation'), findsOneWidget);

    final actionList = tester.widget<ReorderableListView>(
      find.byKey(const ValueKey<String>('automation-action-list')),
    );
    await _scrollControllerToEnd(
      tester,
      actionList.scrollController!,
      target: find.text('Done'),
    );
    await tester.tap(find.text('Done').last);
    await tester.pumpAndSettle();
    expect(find.text('1 step'), findsOneWidget);
  });

  testWidgets('Pick explains the Accessibility requirement before opening Android settings', (tester) async {
    await _pumpFloatingWorkspace(tester);
    await _openNewAutomation(tester);
    await tester.tap(find.text('Add action').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tap').last);
    await tester.pumpAndSettle();

    final actionList = tester.widget<ReorderableListView>(
      find.byKey(const ValueKey<String>('automation-action-list')),
    );
    await _scrollControllerToEnd(tester, actionList.scrollController!);
    final actionForm = tester.widget<SingleChildScrollView>(
      find.byKey(const ValueKey<String>('action-editor-form-scroll')),
    );
    await _scrollControllerToEnd(
      tester,
      actionForm.controller!,
      target: find.text('Pick'),
    );
    await tester.tap(find.text('Pick').last);
    await tester.pumpAndSettle();

    expect(find.text('Enable Accessibility'), findsOneWidget);
    expect(find.text('Mila needs this to pick controls and run your steps.'), findsOneWidget);
    expect(find.text('Enable'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(find.text('Enable Accessibility'), findsNothing);
  });

  testWidgets('AI wait actions are available in the shared floating editor', (tester) async {
    await _pumpFloatingWorkspace(tester);
    await _openNewAutomation(tester);
    await tester.tap(find.text('Add action').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('action-library-search')),
        matching: find.byType(EditableText),
      ),
      'AI wait until visible',
    );
    await tester.pumpAndSettle();
    expect(find.text('AI wait until visible'), findsWidgets);
    await tester.tap(find.text('AI wait until visible').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('ai-screen-prompt')), findsOneWidget);
    expect(find.text('Share screen with AI'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('ai-search-area-picker')), findsOneWidget);
    expect(find.text('Pick'), findsNothing);
  });

  testWidgets('AI find and tap exposes one search-area picker', (tester) async {
    await _pumpFloatingWorkspace(tester);
    await _openNewAutomation(tester);
    await tester.tap(find.text('Add action').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey<String>('action-library-search')),
        matching: find.byType(EditableText),
      ),
      'AI find and tap',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('AI find and tap').last);
    await tester.pumpAndSettle();

    expect(find.text('What should AI look for?'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('ai-search-area-picker')), findsOneWidget);
    expect(find.text('Pick'), findsNothing);
  });

  testWidgets('AI scroll actions remain in the same task editor', (tester) async {
    await _pumpFloatingWorkspace(tester);
    await _openNewAutomation(tester);
    await tester.tap(find.text('Add action').last);
    await tester.pumpAndSettle();

    final search = find.descendant(
      of: find.byKey(const ValueKey<String>('action-library-search')),
      matching: find.byType(EditableText),
    );
    await tester.enterText(search, 'AI find and scroll down');
    await tester.pumpAndSettle();
    expect(find.text('AI find and scroll down'), findsWidgets);
    await tester.tap(find.text('AI find and scroll down').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('ai-screen-prompt')), findsOneWidget);
    expect(find.text('Share screen with AI'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('ai-search-area-picker')), findsOneWidget);
  });

  testWidgets('AI opens from the floating controller and shows an unconfigured state', (tester) async {
    await MilaNative.saveTask(<String, dynamic>{
      'id': 'ai-task',
      'name': 'AI task',
      'enabled': true,
      'steps': <dynamic>[],
    });
    await _pumpFloatingWorkspace(tester);

    await tester.tap(find.text('AI'));
    await tester.pumpAndSettle();
    expect(find.text('Mila AI'), findsOneWidget);
    expect(find.text('Build with Mila'), findsOneWidget);
    expect(find.text('Connect your AI model'), findsOneWidget);
    expect(find.byTooltip('AI settings'), findsOneWidget);
  });

  testWidgets('Floating settings show system permissions without duplicate navigation', (tester) async {
    await _pumpFloatingWorkspace(tester);
    await tester.tap(find.byKey(const ValueKey<String>('floating-tools-button')));
    await tester.pumpAndSettle();
    expect(find.text('More'), findsOneWidget);
    final toolsList = find.byType(flutter_widgets.Scrollable).last;
    for (final label in <String>[
      'Permissions',
      'History',
      'Variables',
      'Text lists',
      'Recognition',
      'Schedules',
      'Daily list',
      'Backup',
    ]) {
      await tester.scrollUntilVisible(
        find.text(label),
        180,
        scrollable: toolsList,
      );
      expect(find.text(label), findsOneWidget);
    }
    await tester.drag(toolsList, const Offset(0, 1800));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Permissions'));
    await tester.pumpAndSettle();

    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('Display over other apps'), findsOneWidget);
    expect(find.text('Accessibility'), findsOneWidget);
    expect(find.text('Unrestricted battery'), findsOneWidget);
    expect(find.text('Screen recognition'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('App preferences'), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });
}
