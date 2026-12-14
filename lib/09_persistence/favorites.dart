/// Favourites / bookmarks / "saved" items: a persisted set of ids with an
/// instant toggle, plus a heart button. Works on every platform (shared
/// preferences). Store ids, not objects — look the items up from their
/// repository.
///
/// ```dart
/// final favoritesProvider = NotifierProvider<FavoritesController, Set<String>>(
///   () => FavoritesController(key: 'favorite_events'),
/// );
///
/// final favs = ref.watch(favoritesProvider);
/// FavoriteButton(
///   isFavorite: favs.contains(event.id),
///   onToggle: () => ref.read(favoritesProvider.notifier).toggle(event.id),
/// );
/// final saved = events.where((e) => favs.contains(e.id)).toList();
/// ```
///
/// Per-user favourites: include the user id in [key] (or wrap the app in
/// `UserProviderScope`, 07). For favourites shared across devices, store a
/// `favorites` table in the backend instead.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FavoritesController extends Notifier<Set<String>> {
  FavoritesController({this.key = 'favorites', SharedPreferencesAsync? prefs})
    : _prefs = prefs;

  final String key;
  final SharedPreferencesAsync? _prefs;
  SharedPreferencesAsync get _store => _prefs ?? SharedPreferencesAsync();

  /// Incremented by every change, so a slow initial load cannot overwrite
  /// a toggle made meanwhile.
  int _version = 0;

  @override
  Set<String> build() {
    final started = _version;
    unawaited(
      _store.getStringList(key).then((saved) {
        if (ref.mounted && _version == started && saved != null) {
          state = saved.toSet();
        }
      }, onError: (Object e) => debugPrint('Favorites($key): load failed: $e')),
    );
    return const {};
  }

  bool isFavorite(String id) => state.contains(id);

  /// Adds or removes [id]; the UI updates at once. Returns the new value.
  Future<bool> toggle(String id) async {
    final adding = !state.contains(id);
    await set(id, favorite: adding);
    return adding;
  }

  Future<void> set(String id, {required bool favorite}) {
    final next = {...state};
    if (favorite) {
      next.add(id);
    } else {
      next.remove(id);
    }
    return _save(next);
  }

  Future<void> clear() => _save(const {});

  Future<void> _save(Set<String> next) async {
    _version++;
    final before = state;
    state = Set.unmodifiable(next);
    try {
      await _store.setStringList(key, next.toList());
    } catch (e) {
      if (ref.mounted) state = before; // roll back
      rethrow;
    }
  }
}

/// A heart toggle with a label for screen readers.
class FavoriteButton extends StatelessWidget {
  const FavoriteButton({
    super.key,
    required this.isFavorite,
    required this.onToggle,
    this.color,
  });

  final bool isFavorite;
  final VoidCallback onToggle;
  final Color? color;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: isFavorite ? 'Remove from favourites' : 'Add to favourites',
    onPressed: onToggle,
    icon: AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
      child: Icon(
        isFavorite ? Icons.favorite : Icons.favorite_border,
        key: ValueKey(isFavorite),
        color: isFavorite ? (color ?? Colors.redAccent) : null,
      ),
    ),
  );
}
