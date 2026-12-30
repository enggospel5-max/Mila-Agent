import 'package:flutter/foundation.dart' show ValueKey;
import 'package:material_3_expressive/material_3_expressive.dart' show M3EListItem;
import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter/widgets.dart' as flutter_widgets;
import 'package:material_ui/material_ui.dart' show AppBar, ListView, NavigationBar, ReorderableListView, SingleChildScrollView;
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
    // The target may live in a nested scroll view inside a reorderable row.
    // Reveal it through its actual ancestor scrollables after positioning the
    // list, then assert the control is genuinely hit-testable before tapping.
    await tester.ensureVisible(target.last);
    await tester.pumpAndSettle();
    expect(target.hitTestable(), findsOneWidget);
  }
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

  testWidgets('Home is overview-only and exposes exactly the four product tabs', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsWidgets);
    expect(find.text('Automation'), findsWidgets);
    expect(find.text('AI Chat'), findsWidgets);
    expect(find.text('Settings'), findsWidgets);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);

    expect(find.text('Start now'), findsNothing);
    expect(find.text('Record'), findsNothing);
    expect(find.text('Auto Clicker'), findsNothing);
    expect(find.text('Add task'), findsNothing);
  });

  testWidgets('Contextual help walks through steps and closes', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Guide'));
    await tester.pumpAndSettle();
    expect(find.text('Check access'), findsOneWidget);
    expect(find.text('1 / 3'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Open a task'), findsOneWidget);
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Review activity'), findsOneWidget);
    expect(find.text('3 / 3'), findsOneWidget);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Check access'), findsNothing);
  });

  testWidgets('Automation owns task creation in the unified task list', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Automation').last);
    await tester.pumpAndSettle();

    expect(find.byTooltip('Search'), findsOneWidget);
    await tester.tap(find.byTooltip('Search'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('automation-search')), findsOneWidget);
    expect(find.byTooltip('Add task'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Favourites'), findsOneWidget);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Folders'), findsOneWidget);
    expect(find.text('Import / export'), findsOneWidget);
    expect(find.text('Name A–Z'), findsOneWidget);
    expect(find.text('Priority'), findsOneWidget);

    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Execution history'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
  });

  testWidgets('Task editor keeps action settings inline with friendly defaults', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Automation').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();

    expect(find.text('Add a step'), findsOneWidget);
    expect(find.text('Task details'), findsNothing);
    expect(find.text('Task configuration'), findsNothing);
    expect(find.textContaining('Maximum runtime'), findsNothing);
    expect(find.byTooltip('More editor actions'), findsOneWidget);

    await tester.tap(find.text('Add action').last);
    await tester.pumpAndSettle();
    expect(find.text('Search actions'), findsOneWidget);
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey<String>('action-library-search')), matching: find.byType(EditableText)),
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

    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Automation').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add action').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('action-library-search')),
      'Run another automation',
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Run another automation'),
      findsNWidgets(2),
    );
    await tester.tap(find.text('Run another automation').last);
    await tester.pumpAndSettle();

    expect(find.text('Choose automation'), findsOneWidget);
    await tester.tap(find.text('Choose automation'));
    await tester.pumpAndSettle();
    expect(find.text('Child automation'), findsOneWidget);
    await tester.tap(
      find.widgetWithText(M3EListItem, 'Child automation'),
    );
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

  testWidgets('Pick asks for Accessibility permission instead of silently failing', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Automation').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add action'));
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
    expect(find.text('Pick'), findsOneWidget);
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

  testWidgets('AI wait actions are available and require screen-sharing consent', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automation').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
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
    expect(find.text('Search the full screen'), findsOneWidget);
    expect(find.text('Pick area'), findsOneWidget);
    expect(find.text('Pick'), findsNothing);
  });

  testWidgets('AI find and tap exposes one search-area picker', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automation').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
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
    expect(find.text('Pick area'), findsOneWidget);
    expect(find.text('Pick'), findsNothing);
  });

  testWidgets('Input actions expose the live Accessibility field picker', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automation').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add action').last);
    await tester.pumpAndSettle();

    final search = find.descendant(
      of: find.byKey(const ValueKey<String>('action-library-search')),
      matching: find.byType(EditableText),
    );
    await tester.enterText(search, 'Wait for input');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wait for input').last);
    await tester.pumpAndSettle();

    final actionList = tester.widget<ReorderableListView>(
      find.byKey(const ValueKey<String>('automation-action-list')),
    );
    await _scrollControllerToEnd(tester, actionList.scrollController!);
    final actionForm = tester.widget<SingleChildScrollView>(
      find.byKey(const ValueKey<String>('action-editor-form-scroll')),
    );
    await _scrollControllerToEnd(tester, actionForm.controller!, target: find.text('Pick'));
    expect(find.text('Pick input field'), findsOneWidget);
    expect(find.text('Pick'), findsOneWidget);
  });

  testWidgets('Scroll actions expose a drawn direction picker', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automation').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add action').last);
    await tester.pumpAndSettle();

    final search = find.descendant(
      of: find.byKey(const ValueKey<String>('action-library-search')),
      matching: find.byType(EditableText),
    );
    await tester.enterText(search, 'Scroll');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scroll').last);
    await tester.pumpAndSettle();

    final actionList = tester.widget<ReorderableListView>(
      find.byKey(const ValueKey<String>('automation-action-list')),
    );
    await _scrollControllerToEnd(tester, actionList.scrollController!);
    final actionForm = tester.widget<SingleChildScrollView>(
      find.byKey(const ValueKey<String>('action-editor-form-scroll')),
    );
    await _scrollControllerToEnd(tester, actionForm.controller!, target: find.text('Pick'));
    expect(find.text('Draw a scroll path'), findsOneWidget);
    expect(find.text('Pick'), findsOneWidget);
  });

  testWidgets('AI scroll actions are available in the shared action editor', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Automation').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add task'));
    await tester.pumpAndSettle();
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
    expect(find.text('Search the full screen'), findsOneWidget);
    expect(find.text('Pick area'), findsOneWidget);
  });

  testWidgets('AI Chat has an explicit unconfigured state rather than a fake response', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('AI Chat').last);
    await tester.pumpAndSettle();

    expect(find.text('Build with Mila'), findsOneWidget);
    expect(find.text('Connect your AI model'), findsOneWidget);
    expect(find.byTooltip('AI settings'), findsOneWidget);
    expect(find.byTooltip('Include one screenshot in next prompt'), findsOneWidget);

    await tester.tap(find.byTooltip('Include one screenshot in next prompt'));
    await tester.pumpAndSettle();
    expect(find.text('Share one screen image?'), findsOneWidget);
    expect(find.text('Android will ask for screen-capture permission if it is not already active.'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Share one screen image?'), findsNothing);
  });

  testWidgets('Settings keeps Android permissions and About information', (tester) async {
    await tester.pumpWidget(const MilaApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();

    final settingsList = tester.widget<ListView>(
      find.byKey(const ValueKey<String>('settings-page-list')),
    );
    await _scrollControllerToEnd(tester, settingsList.controller!);
    expect(find.text('Permissions'), findsOneWidget);
    expect(find.text('About Mila').hitTestable(), findsOneWidget);
    await tester.tap(find.text('About Mila'));
    await tester.pumpAndSettle();

    expect(find.text('Mila Agent'), findsWidgets);
    expect(find.text('User-controlled automation runs locally after Android permissions are granted.'), findsOneWidget);
  });
}
