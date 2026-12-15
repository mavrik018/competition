/// The generic [Repository] over a **REST collection** (`GET /items`,
/// `GET /items/{id}`, `PUT /items/{id}`, `DELETE /items/{id}`), so
/// `CrudController`, `CrudListScreen` and `OfflineFirstRepository` work
/// unchanged against your own backend (FastAPI, Express, a provided API).
///
/// ```dart
/// final bookings = RestRepository<Booking>(
///   api: api,                                  // ApiClient with the auth token
///   path: '/bookings',
///   idOf: (b) => b.id,
///   toJson: (b) => b.toJson(),
///   fromJson: Booking.fromJson,
/// );
/// ```
///
/// * **Save** sends `PUT /path/{id}` (upsert with a client id from
///   `generateLocalId`). If the server answers 404/405 (it only creates
///   with POST), it falls back to `POST /path` — set [saveMode] to skip
///   the first attempt.
/// * **Lists** may be a bare array or wrapped (`{"data": [...]}`,
///   `{"items": [...]}`, `{"results": [...]}`); items may be wrapped in
///   `{"data": {...}}`.
/// * [watchAll] emits the last fetched list and every local change (no
///   server push — call `getAll` / `CrudController.reload` to refresh).
/// * Errors are [ApiException]s; `AppException.from(e).message` is user-safe.
library;

import 'dart:async';

import '../09_persistence/repository.dart';
import 'api_client.dart';

enum RestSaveMode {
  /// PUT /path/{id}; on 404/405 POST /path.
  putThenPost,

  /// Always PUT /path/{id}.
  put,

  /// POST /path for new ids (not in the last fetched list), else PUT.
  postNewPutExisting,
}

class RestRepository<T> implements Repository<T> {
  RestRepository({
    required this.api,
    required this.path,
    required this.idOf,
    required this.toJson,
    required this.fromJson,
    this.saveMode = RestSaveMode.putThenPost,
    this.query,
  });

  final ApiClient api;

  /// Collection path, e.g. `/bookings`.
  final String path;
  final String Function(T item) idOf;
  final Map<String, Object?> Function(T item) toJson;
  final T Function(Map<String, Object?> json) fromJson;
  final RestSaveMode saveMode;

  /// Extra query parameters for the list call (filters, `mine=true`).
  final Map<String, Object?>? query;

  final _changes = StreamController<List<T>>.broadcast();
  final Map<String, T> _cache = {};
  bool _loaded = false;

  String _itemPath(String id) => '$path/${Uri.encodeComponent(id)}';

  @override
  Future<List<T>> getAll() async {
    final body = await api.get(path, query: query);
    final items = [for (final json in unwrapList(body)) fromJson(json)];
    _cache
      ..clear()
      ..addEntries(items.map((i) => MapEntry(idOf(i), i)));
    _loaded = true;
    return List.unmodifiable(items);
  }

  @override
  Future<T?> getById(String id) async {
    try {
      final body = await api.get(_itemPath(id));
      final json = unwrapItem(body);
      return json == null ? null : fromJson(json);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.notFound) return null;
      rethrow;
    }
  }

  @override
  /// Starts with the last fetched list (no second GET once [getAll] ran),
  /// then every change made through this repository.
  Stream<List<T>> watchAll() => watchList(
    _changes,
    () async => _loaded ? List.unmodifiable(_cache.values) : getAll(),
  );

  @override
  Future<void> save(T item) async {
    final id = idOf(item);
    final body = toJson(item);
    Object? response;
    switch (saveMode) {
      case RestSaveMode.put:
        response = await api.put(_itemPath(id), body: body);
      case RestSaveMode.postNewPutExisting:
        response = _cache.containsKey(id)
            ? await api.put(_itemPath(id), body: body)
            : await api.post(path, body: body);
      case RestSaveMode.putThenPost:
        try {
          response = await api.put(_itemPath(id), body: body);
        } on ApiException catch (e) {
          final unsupported =
              e.kind == ApiErrorKind.notFound || e.statusCode == 405;
          if (!unsupported) rethrow;
          response = await api.post(path, body: body);
        }
    }
    // Prefer the server's version (it may add ids or timestamps).
    final returned = unwrapItem(response);
    T saved = item;
    if (returned != null) {
      try {
        saved = fromJson(returned);
      } catch (_) {}
    }
    _cache
      ..remove(id)
      ..[idOf(saved)] = saved;
    _changes.add(List.unmodifiable(_cache.values));
  }

  @override
  Future<void> delete(String id) async {
    try {
      await api.delete(_itemPath(id));
    } on ApiException catch (e) {
      // Already gone is what the caller wanted.
      if (e.kind != ApiErrorKind.notFound) rethrow;
    }
    _cache.remove(id);
    _changes.add(List.unmodifiable(_cache.values));
  }

  Future<void> dispose() => _changes.close();
}

/// A list from `[...]` or `{"data"|"items"|"results"|"records": [...]}`.
/// Non-object entries are skipped.
List<Map<String, Object?>> unwrapList(Object? body) {
  Object? list = body;
  if (body is Map) {
    list = body['data'] ?? body['items'] ?? body['results'] ?? body['records'];
  }
  if (list is! List) return const [];
  return [
    for (final e in list)
      if (e is Map) e.cast<String, Object?>(),
  ];
}

/// An object from `{...}` or `{"data": {...}}`; null for anything else.
Map<String, Object?>? unwrapItem(Object? body) {
  if (body is! Map) return null;
  final data = body['data'];
  if (data is Map) return data.cast<String, Object?>();
  return body.cast<String, Object?>();
}
