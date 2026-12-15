// Regression tests: CrudController follows the repository (server-assigned
// ids from a REST save, items pulled by OfflineFirstRepository.sync, writes
// made elsewhere) instead of keeping a stale optimistic copy.

import 'dart:convert';

import 'package:competition_toolkit/08_state_management/crud_controller.dart';
import 'package:competition_toolkit/09_persistence/offline_queue.dart';
import 'package:competition_toolkit/09_persistence/repository.dart';
import 'package:competition_toolkit/10_backend/api_client.dart';
import 'package:competition_toolkit/10_backend/rest_repository.dart';
import 'package:competition_toolkit/13_smart_features/offline_first_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

typedef Item = ({String id, String title, DateTime updatedAt});

Item item(String id, String title, [DateTime? at]) =>
    (id: id, title: title, updatedAt: at ?? DateTime(2026));

Map<String, Object?> toJson(Item i) => {
  'id': i.id,
  'title': i.title,
  'updatedAt': i.updatedAt.toIso8601String(),
};

Item fromJson(Map<String, Object?> j) => item(
  j['id']! as String,
  j['title']! as String,
  DateTime.parse(j['updatedAt']! as String),
);

AsyncNotifierProvider<CrudController<Item>, List<Item>> controllerFor(
  Repository<Item> repo, {
  bool watch = true,
}) => AsyncNotifierProvider<CrudController<Item>, List<Item>>(
  () => CrudController((_) => repo, idOf: (i) => i.id, watch: watch),
);

Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  test('REST save: the server-assigned id replaces the temporary one, and '
      'the next edit goes to the server id', () async {
    final calls = <String>[];
    var nextId = 1;
    final repo = RestRepository<Item>(
      api: ApiClient(
        baseUrl: 'https://api.test',
        wait: (_) async {},
        client: MockClient((req) async {
          calls.add('${req.method} ${req.url.path}');
          if (req.method == 'GET') return http.Response('[]', 200);
          final body = jsonDecode(req.body) as Map<String, Object?>;
          if (req.method == 'POST') body['id'] = 'srv-${nextId++}';
          return http.Response(jsonEncode(body), 200);
        }),
      ),
      path: '/items',
      idOf: (i) => i.id,
      toJson: toJson,
      fromJson: fromJson,
      saveMode: RestSaveMode.postNewPutExisting,
    );
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final provider = controllerFor(repo);
    await c.read(provider.future);

    await c.read(provider.notifier).save(item('tmp-1', 'Draft'));
    expect(c.read(provider).value!.map((i) => i.id), ['srv-1']);

    await c.read(provider.notifier).save(item('srv-1', 'Final'));
    expect(c.read(provider).value!.single.title, 'Final');
    expect(calls, ['GET /items', 'POST /items', 'PUT /items/srv-1']);
  });

  test('offline-first: items pulled by sync() appear without reload()',
      () async {
    final db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        singleInstance: false,
        onCreate: (db, _) => OfflineQueue.createTable(db),
      ),
    );
    addTearDown(db.close);
    final remote = InMemoryRepository<Item>(
      idOf: (i) => i.id,
      initial: [item('r1', 'From server', DateTime(2026, 2))],
    );
    final repo = OfflineFirstRepository<Item>(
      name: 'items',
      local: InMemoryRepository<Item>(idOf: (i) => i.id),
      remote: remote,
      queue: OfflineQueue(db),
      idOf: (i) => i.id,
      updatedAtOf: (i) => i.updatedAt,
      toJson: toJson,
      fromJson: fromJson,
      isOnline: () => true,
    );
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final provider = controllerFor(repo);
    expect(await c.read(provider.future), isEmpty);

    final report = await repo.sync();
    expect(report.pulled, 1);
    await settle();
    expect(c.read(provider).value!.map((i) => i.title), ['From server']);
  });

  test('writes made through the repository elsewhere are followed; '
      'watch: false keeps the load-once behaviour', () async {
    final repo = InMemoryRepository<Item>(idOf: (i) => i.id);
    final watching = controllerFor(repo);
    final loadOnce = controllerFor(repo, watch: false);
    final c = ProviderContainer();
    addTearDown(c.dispose);
    await c.read(watching.future);
    await c.read(loadOnce.future);

    await repo.save(item('x', 'Added elsewhere'));
    await settle();
    expect(c.read(watching).value!.length, 1);
    expect(c.read(loadOnce).value, isEmpty);
    await c.read(loadOnce.notifier).reload();
    expect(c.read(loadOnce).value!.length, 1);
  });

  test('a change arriving during a failed save leaves the repository version',
      () async {
    final repo = _FailOnce(idOf: (i) => i.id, initial: [item('a', 'A')]);
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final provider = controllerFor(repo);
    await c.read(provider.future);

    repo.onSave = () => repo.saveQuietly(item('b', 'Synced meanwhile'));
    await expectLater(
      c.read(provider.notifier).save(item('c', 'Will fail')),
      throwsStateError,
    );
    expect(c.read(provider).value!.map((i) => i.id), ['a', 'b']);
  });
}

class _FailOnce extends InMemoryRepository<Item> {
  _FailOnce({required super.idOf, super.initial});
  Future<void> Function()? onSave;

  Future<void> saveQuietly(Item i) => super.save(i);

  @override
  Future<void> save(Item item) async {
    final hook = onSave;
    if (hook != null) {
      onSave = null;
      await hook();
      throw StateError('offline');
    }
    return super.save(item);
  }
}
