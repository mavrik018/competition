// Regression tests: CrudListScreen filters/sorts without a search field and
// a failing Undo; TabShell when its destinations shrink; ThemeModeController
// disposed before the saved mode loads.

import 'package:competition_toolkit/01_design_system/theme_mode_controller.dart';
import 'package:competition_toolkit/06_screen_templates/crud_list_screen.dart';
import 'package:competition_toolkit/07_navigation/tab_shell.dart';
import 'package:competition_toolkit/08_state_management/list_query.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers.dart';

typedef Row = ({String id, String name, bool done});

void main() {
  Widget list({
    Future<void> Function(Row)? onRestore,
    String? Function(Row)? searchable,
  }) => wrap(
    CrudListScreen<Row>(
      title: 'Rows',
      items: const AsyncData([
        (id: '1', name: 'Open row', done: false),
        (id: '2', name: 'Done row', done: true),
      ]),
      idOf: (r) => r.id,
      titleOf: (r) => r.name,
      filters: [FilterOption<Row>('done', 'Done', (r) => r.done)],
      onDelete: (_) async {},
      onRestore: onRestore,
    ),
  );

  testWidgets('filters work without searchableText (no search field)',
      (tester) async {
    await tester.pumpWidget(list());
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Open row'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Open row'), findsNothing);
    expect(find.text('Done row'), findsOneWidget);
  });

  testWidgets('a failing Undo shows an error instead of throwing',
      (tester) async {
    await tester.pumpWidget(
      list(onRestore: (_) async => throw StateError('offline')),
    );
    await tester.drag(find.text('Open row'), const Offset(-150, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't restore it. Please try again."), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TabShell keeps a valid tab when destinations shrink',
      (tester) async {
    TabDestination tab(String label) => TabDestination(
      label: label,
      icon: Icons.circle,
      builder: (_) => Center(child: Text('$label page')),
    );
    Widget shell(List<String> labels) =>
        wrap(TabShell(destinations: [for (final l in labels) tab(l)]));

    await tester.pumpWidget(shell(['Home', 'Bookings', 'Admin']));
    await tester.tap(find.text('Admin'));
    await tester.pumpAndSettle();
    expect(find.text('Admin page'), findsOneWidget);

    // Role changed: the admin tab disappears.
    await tester.pumpWidget(shell(['Home', 'Bookings']));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Bookings page'), findsOneWidget);
  });

  test('ThemeModeController disposed before the saved mode loads', () async {
    SharedPreferences.setMockInitialValues({
      ThemeModeController.storageKey: 'dark',
    });
    final container = ProviderContainer();
    expect(container.read(themeModeProvider), ThemeMode.system);
    container.dispose(); // before _load finishes
    await Future<void>.delayed(Duration.zero); // would throw if it set state
  });
}
