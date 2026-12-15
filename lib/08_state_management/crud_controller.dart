/// A Riverpod controller for a list of entities stored in any [Repository]:
/// load, create/update, delete with undo, and reload — with optimistic
/// updates that roll back when the repository throws.
///
/// Newly written. Each source app had a hand-written controller per entity
/// (`PantryController`, `TasksProvider`, `NoteNotifier`…) repeating this
/// logic, some optimistic and some not.
///
/// ```dart
/// final tasksProvider = AsyncNotifierProvider<CrudController<Task>, List<Task>>(
///   () => CrudController(
///     (ref) => ref.watch(taskRepositoryProvider),
///     idOf: (t) => t.id,
///     sort: (a, b) => a.due.compareTo(b.due),
///   ),
/// );
///
/// await ref.read(tasksProvider.notifier).save(task);          // add or edit
/// final removed = await ref.read(tasksProvider.notifier).delete(task.id);
/// // Undo:
/// if (removed != null) await ref.read(tasksProvider.notifier).save(removed);
/// ```
///
/// **Stays in sync with the repository.** After the first load the
/// controller follows `repository.watchAll()`, so the list always shows what
/// the repository holds: the server's copy after a REST save (server ids,
/// timestamps), items pulled by `OfflineFirstRepository.sync()`, and writes
/// made through the same repository elsewhere. Updates that arrive while a
/// save/delete is in flight are applied when it finishes. Pass
/// `watch: false` for the old load-once behaviour (then call [reload]).
/// With `SupabaseRepository`, watching uses Supabase Realtime; without
/// Realtime enabled on the table you get the first snapshot only.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../09_persistence/repository.dart';

class CrudController<T> extends AsyncNotifier<List<T>> {
  CrudController(
    this._repositoryOf, {
    required this.idOf,
    this.sort,
    this.watch = true,
  });

  final Repository<T> Function(Ref ref) _repositoryOf;
  final String Function(T item) idOf;

  /// Keeps the list ordered after every change. Null keeps repository order.
  final int Function(T a, T b)? sort;

  /// Follow `repository.watchAll()` after the first load (see above).
  final bool watch;

  late Repository<T> _repository;
  int _inFlight = 0;
  List<T>? _deferred;

  @override
  Future<List<T>> build() async {
    _repository = _repositoryOf(ref);
    final repository = _repository;
    final loaded = _sorted(await repository.getAll());
    if (watch && ref.mounted) {
      // The first emission repeats the list just loaded; skip it so a slow
      // snapshot can never overwrite a write made in the meantime.
      var first = true;
      final subscription = repository.watchAll().listen(
        (items) {
          if (first) {
            first = false;
            return;
          }
          _onRepositoryChanged(items);
        },
        // A failing watch (e.g. Realtime off) keeps the loaded list; reload
        // and the next successful write still work.
        onError: (Object _) {},
      );
      ref.onDispose(subscription.cancel);
    }
    return loaded;
  }

  void _onRepositoryChanged(List<T> items) {
    if (!ref.mounted) return;
    if (_inFlight > 0) {
      _deferred = items;
      return;
    }
    state = AsyncData(_sorted(items));
  }

  /// Runs a write. Repository updates that arrive meanwhile are held back
  /// and the newest one is applied when the last write finishes, so the
  /// list ends up exactly as the repository stores it.
  Future<R> _track<R>(Future<R> Function() action) async {
    _inFlight++;
    try {
      return await action();
    } finally {
      if (watch) await _settle();
      _inFlight--;
      final pending = _deferred;
      if (_inFlight == 0 && pending != null) {
        _deferred = null;
        if (ref.mounted) state = AsyncData(_sorted(pending));
      }
    }
  }

  /// Local repositories emit the change for a write a few microtasks after
  /// it completes; wait for it so `await save(...)` returns with the
  /// repository's version in [state]. (Network echoes, e.g. Supabase
  /// Realtime, arrive later and are applied when they come.)
  static Future<void> _settle() async {
    for (var i = 0; i < 8; i++) {
      await Future<void>.microtask(() {});
    }
  }

  List<T> get _current => state.value ?? const [];

  List<T> _sorted(List<T> items) {
    final copy = List<T>.of(items);
    if (sort != null) copy.sort(sort);
    return copy;
  }

  /// Adds or replaces [item]. The list updates immediately; if saving
  /// fails, the previous list is restored and the error is rethrown so the
  /// screen can show it. When the repository stores a different version
  /// (e.g. a server-assigned id), that version replaces the optimistic one.
  Future<void> save(T item) => _track(() => _save(item));

  Future<void> _save(T item) async {
    final before = _current;
    final id = idOf(item);
    final exists = before.any((e) => idOf(e) == id);
    state = AsyncData(
      _sorted(
        exists
            ? [for (final e in before) idOf(e) == id ? item : e]
            : [...before, item],
      ),
    );
    try {
      await _repository.save(item);
    } catch (_) {
      if (ref.mounted) state = AsyncData(before);
      rethrow;
    }
  }

  /// Removes the item with [id] and returns it (for an Undo snackbar), or
  /// null if it was not in the list. Rolls back and rethrows on failure.
  Future<T?> delete(String id) => _track(() => _delete(id));

  Future<T?> _delete(String id) async {
    final before = _current;
    final index = before.indexWhere((e) => idOf(e) == id);
    if (index < 0) return null;
    final removed = before[index];
    state = AsyncData([...before]..removeAt(index));
    try {
      await _repository.delete(id);
      return removed;
    } catch (_) {
      if (ref.mounted) state = AsyncData(before);
      rethrow;
    }
  }

  /// Re-reads everything from the repository (pull to refresh). Keeps the
  /// current list visible while loading.
  Future<void> reload() async {
    final next = await AsyncValue.guard(
      () async => _sorted(await _repository.getAll()),
    );
    if (ref.mounted) state = next;
  }
}
