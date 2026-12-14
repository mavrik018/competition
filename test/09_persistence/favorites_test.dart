import 'package:competition_toolkit/09_persistence/favorites.dart';
import 'package:competition_toolkit/09_persistence/prefs_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers.dart';

final favoritesProvider = NotifierProvider<FavoritesController, Set<String>>(
  FavoritesController.new,
);

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('favorites persist and reload', () async {
    final first = ProviderContainer();
    await first.read(favoritesProvider.notifier).toggle('a');
    await first.read(favoritesProvider.notifier).toggle('b');
    expect(await first.read(favoritesProvider.notifier).toggle('a'), isFalse);
    first.dispose();

    final second = ProviderContainer();
    addTearDown(second.dispose);
    second.read(favoritesProvider);
    await pumpEventQueue();
    expect(second.read(favoritesProvider), {'b'});
  });

  test('a toggle during the initial load is not overwritten', () async {
    await SharedPreferencesAsync().setStringList('favorites', ['old']);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(favoritesProvider);
    await container.read(favoritesProvider.notifier).toggle('new');
    await pumpEventQueue();
    expect(container.read(favoritesProvider), {'new'});
  });

  testWidgets('FavoriteButton exposes its state', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      wrap(FavoriteButton(isFavorite: true, onToggle: () => taps++)),
    );
    await tester.tap(find.byType(IconButton));
    expect(taps, 1);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
  });

  test(
    'PrefsRepository: concurrent first saves are all kept (regression)',
    () async {
      final repo = PrefsRepository<({String id})>(
        key: 'race',
        idOf: (n) => n.id,
        toJson: (n) => {'id': n.id},
        fromJson: (j) => (id: j['id']! as String),
      );
      await Future.wait([
        for (final id in ['a', 'b', 'c', 'd']) repo.save((id: id)),
      ]);
      final reopened = PrefsRepository<({String id})>(
        key: 'race',
        idOf: (n) => n.id,
        toJson: (n) => {'id': n.id},
        fromJson: (j) => (id: j['id']! as String),
      );
      expect(
        [for (final n in await reopened.getAll()) n.id],
        ['a', 'b', 'c', 'd'],
      );
    },
  );
}
