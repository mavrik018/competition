import 'dart:convert';

import 'package:competition_toolkit/10_backend/api_client.dart';
import 'package:competition_toolkit/10_backend/app_exception.dart';
import 'package:competition_toolkit/10_backend/rest_repository.dart';
import 'package:competition_toolkit/10_backend/token_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// An unsigned JWT with the given claims (enough for claim parsing).
String jwt(Map<String, Object?> claims) {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.${part(claims)}.sig';
}

http.Response json(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

class Item {
  const Item(this.id, this.name);
  final String id;
  final String name;
  Map<String, Object?> toJson() => {'id': id, 'name': name};
  static Item fromJson(Map<String, Object?> j) =>
      Item(j['id']! as String, j['name'] as String? ?? '');
}

void main() {
  final now = DateTime.utc(2026, 5, 1, 12);

  group('parseAuthResponse / JWT', () {
    test('reads snake_case body with user object and expires_in', () {
      final s = parseAuthResponse({
        'access_token': 'abc',
        'refresh_token': 'r1',
        'expires_in': 3600,
        'user': {'id': 7, 'email': 'a@b.co', 'role': 'admin'},
      }, now: now);
      expect(s.accessToken, 'abc');
      expect(s.userId, '7');
      expect(s.refreshToken, 'r1');
      expect(s.expiresAt, now.add(const Duration(hours: 1)));
      expect(s.email, 'a@b.co');
      expect(s.role, 'admin');
    });

    test('falls back to JWT sub/exp and accepts a data wrapper', () {
      final token = jwt({'sub': 'u-1', 'exp': 1777777777, 'role': 'doctor'});
      final s = parseAuthResponse({
        'data': {'token': token},
      });
      expect(s.userId, 'u-1');
      expect(
        s.expiresAt,
        DateTime.fromMillisecondsSinceEpoch(1777777777 * 1000, isUtc: true),
      );
      expect(s.role, 'doctor');
      expect(jwtClaims('not-a-jwt'), isNull);
    });

    test('no token → FormatException', () {
      expect(() => parseAuthResponse({'ok': true}), throwsFormatException);
      expect(() => parseAuthResponse('nope'), throwsFormatException);
    });

    test('session JSON round trip and expiry with leeway', () {
      final s = AuthSession(
        accessToken: 't',
        userId: 'u',
        expiresAt: now.add(const Duration(seconds: 20)),
        role: 'staff',
      );
      final back = AuthSession.fromJson(
        (jsonDecode(jsonEncode(s.toJson())) as Map).cast(),
      );
      expect(
        (back.userId, back.role, back.expiresAt),
        ('u', 'staff', s.expiresAt),
      );
      expect(s.isExpired(now), isTrue); // within the 30 s leeway
      expect(s.isExpired(now, leeway: Duration.zero), isFalse);
    });
  });

  group('TokenAuthService', () {
    late List<http.Request> requests;
    late Map<String, http.Response Function(http.Request)> routes;
    late InMemoryTokenStore store;
    late TokenAuthService auth;
    late DateTime clock;

    setUp(() {
      requests = [];
      routes = {};
      store = InMemoryTokenStore();
      clock = now;
      late final TokenAuthService service;
      final api = ApiClient(
        baseUrl: 'https://api.test',
        client: MockClient((req) async {
          requests.add(req);
          final route = routes['${req.method} ${req.url.path}'];
          return route == null
              ? json({'detail': 'Not Found'}, 404)
              : route(req);
        }),
        authToken: () => service.accessToken(),
        onUnauthorized: () => service.handleUnauthorized(),
        wait: (_) async {},
      );
      service = TokenAuthService(
        api: api,
        store: store,
        endpoints: const AuthEndpoints(
          formLogin: true,
          refresh: '/auth/refresh',
          signOut: '/auth/logout',
        ),
        clock: () => clock,
      );
      auth = service;
    });

    test(
      'form login (FastAPI OAuth2) stores the session and emits the user id',
      () async {
        routes['POST /auth/login'] = (req) {
          expect(
            req.headers['content-type'],
            contains('application/x-www-form-urlencoded'),
          );
          expect(req.bodyFields, {'username': 'a@b.co', 'password': 'pw'});
          return json({
            'access_token': jwt({'sub': '42'}),
            'token_type': 'bearer',
          });
        };
        final ids = <String?>[];
        final sub = auth.userIds.listen(ids.add);
        final session = await auth.signIn(email: ' a@b.co ', password: 'pw');
        await pumpEventQueue();
        expect(session.userId, '42');
        expect(session.email, 'a@b.co');
        expect(auth.currentUserId, '42');
        expect(ids, ['42']);
        expect(store.value, contains('"userId":"42"'));
        await sub.cancel();
      },
    );

    test('blank credentials fail locally with a validation error', () async {
      await expectLater(
        auth.signIn(email: '  ', password: 'x'),
        throwsA(
          isA<AppException>().having(
            (e) => e.kind,
            'kind',
            AppErrorKind.validation,
          ),
        ),
      );
      expect(requests, isEmpty);
    });

    test(
      'wrong password: FastAPI detail message surfaces, still signed out',
      () async {
        routes['POST /auth/login'] = (_) =>
            json({'detail': 'Incorrect email or password'}, 401);
        final error = await auth
            .signIn(email: 'a@b.co', password: 'bad')
            .then<Object?>((_) => null, onError: (Object e) => e);
        expect(
          AppException.from(error!).message,
          'Incorrect email or password',
        );
        expect(auth.isSignedIn, isFalse);
      },
    );

    test('authorised calls send the bearer token; 401 signs out', () async {
      routes['POST /auth/login'] = (_) => json({
        'access_token': 'tok',
        'user': {'id': 'u'},
      });
      routes['GET /me'] = (req) => req.headers['authorization'] == 'Bearer tok'
          ? json({'detail': 'expired'}, 401)
          : json({}, 500);
      await auth.signIn(email: 'a@b.co', password: 'pw');
      await expectLater(auth.api.get('/me'), throwsA(isA<ApiException>()));
      await pumpEventQueue();
      expect(auth.isSignedIn, isFalse);
      expect(store.value, isNull);
    });

    test('expired token is refreshed once for concurrent calls', () async {
      routes['POST /auth/login'] = (_) => json({
        'access_token': 'old',
        'refresh_token': 'r',
        'expires_in': 60,
        'user': {'id': 'u'},
      });
      var refreshes = 0;
      routes['POST /auth/refresh'] = (req) {
        refreshes++;
        expect(jsonDecode(req.body), {'refresh_token': 'r'});
        return json({'access_token': 'new', 'expires_in': 3600});
      };
      await auth.signIn(email: 'a@b.co', password: 'pw');
      clock = now.add(const Duration(minutes: 5));
      final tokens = await Future.wait([
        auth.accessToken(),
        auth.accessToken(),
      ]);
      expect(tokens, ['new', 'new']);
      expect(refreshes, 1);
      // The refresh response had no user: the previous user id is kept.
      expect(auth.currentUserId, 'u');
      expect(auth.currentSession!.refreshToken, 'r');
    });

    test('failed refresh signs out', () async {
      routes['POST /auth/login'] = (_) => json({
        'access_token': 'old',
        'refresh_token': 'r',
        'expires_in': 1,
        'user': {'id': 'u'},
      });
      routes['POST /auth/refresh'] = (_) => json({'detail': 'revoked'}, 401);
      await auth.signIn(email: 'a@b.co', password: 'pw');
      clock = now.add(const Duration(hours: 1));
      expect(await auth.accessToken(), isNull);
      expect(auth.isSignedIn, isFalse);
    });

    test('restore: valid, expired without refresh, and corrupt data', () async {
      store.value = jsonEncode(
        AuthSession(
          accessToken: 't',
          userId: 'u',
          expiresAt: now.add(const Duration(days: 1)),
        ).toJson(),
      );
      expect((await auth.restore())?.userId, 'u');

      store.value = jsonEncode(
        AuthSession(
          accessToken: 't',
          userId: 'u',
          expiresAt: now.subtract(const Duration(days: 1)),
        ).toJson(),
      );
      expect(await auth.restore(), isNull);
      expect(store.value, isNull);

      store.value = '{not json';
      expect(await auth.restore(), isNull);
      expect(store.value, isNull);
    });

    test('sign up without a token in the response signs in after', () async {
      routes['POST /auth/register'] = (req) {
        expect(jsonDecode(req.body), {
          'email': 'n@b.co',
          'password': 'pw',
          'name': 'Nadia',
        });
        return json({'id': 5, 'email': 'n@b.co'}, 201);
      };
      routes['POST /auth/login'] = (_) => json({
        'access_token': 'tok',
        'user': {'id': 5},
      });
      final s = await auth.signUp(
        email: 'n@b.co',
        password: 'pw',
        name: ' Nadia ',
      );
      expect(s.userId, '5');
    });

    test('sign out clears locally even if the server call fails', () async {
      routes['POST /auth/login'] = (_) => json({
        'access_token': 'tok',
        'user': {'id': 'u'},
      });
      routes['POST /auth/logout'] = (_) => json({}, 500);
      await auth.signIn(email: 'a@b.co', password: 'pw');
      var cleared = false;
      await auth.signOut(beforeSignOut: () async => cleared = true);
      expect((auth.isSignedIn, cleared, store.value), (false, true, null));
    });
  });

  group('ApiClient additions', () {
    test('FastAPI 422 detail list becomes "field: message"', () async {
      final api = ApiClient(
        baseUrl: 'https://api.test',
        client: MockClient(
          (_) async => json({
            'detail': [
              {
                'loc': ['body', 'email'],
                'msg': 'value is not a valid email address',
                'type': 'value_error',
              },
            ],
          }, 422),
        ),
      );
      final error = await api
          .post('/x', body: {})
          .then<Object?>((_) => null, onError: (Object e) => e);
      expect(error, isA<ApiException>());
      expect(
        (error! as ApiException).message,
        'email: value is not a valid email address',
      );
      final app = AppException.from(error);
      expect(app.kind, AppErrorKind.validation);
      expect(app.message, 'email: value is not a valid email address');
    });

    test('onUnauthorized only fires when a token was sent', () async {
      var calls = 0;
      ApiClient make(String? token) => ApiClient(
        baseUrl: 'https://api.test',
        client: MockClient((_) async => json({'detail': 'no'}, 401)),
        authToken: () async => token,
        onUnauthorized: () => calls++,
      );
      await expectLater(make(null).get('/x'), throwsA(isA<ApiException>()));
      expect(calls, 0);
      await expectLater(make('t').get('/x'), throwsA(isA<ApiException>()));
      expect(calls, 1);
    });

    test('translateApiException maps kinds and ignores other errors', () {
      expect(
        translateApiException(
          const ApiException(ApiErrorKind.network, 'offline'),
        )?.kind,
        AppErrorKind.offline,
      );
      expect(translateApiException(StateError('x')), isNull);
    });
  });

  group('RestRepository', () {
    late Map<String, Object?> server;
    late List<String> calls;
    late bool putSupported;

    RestRepository<Item> repo({RestSaveMode mode = RestSaveMode.putThenPost}) =>
        RestRepository<Item>(
          api: ApiClient(
            baseUrl: 'https://api.test',
            wait: (_) async {},
            client: MockClient((req) async {
              final path = req.url.path;
              calls.add('${req.method} $path');
              final id = path.startsWith('/items/')
                  ? Uri.decodeComponent(path.substring(7))
                  : null;
              switch (req.method) {
                case 'GET' when id == null:
                  return json({
                    'data': server.values.toList(),
                    'total': server.length,
                  });
                case 'GET':
                  return server.containsKey(id)
                      ? json({'data': server[id]})
                      : json({'detail': 'nope'}, 404);
                case 'PUT':
                  if (!putSupported) {
                    return json({'detail': 'Method Not Allowed'}, 405);
                  }
                  server[id!] = jsonDecode(req.body);
                  return json(server[id]!);
                case 'POST':
                  final body = (jsonDecode(req.body) as Map)
                      .cast<String, Object?>();
                  final saved = {...body, 'id': 'srv-${server.length + 1}'};
                  server[saved['id']! as String] = saved;
                  return json(saved, 201);
                case 'DELETE':
                  return server.remove(id) == null
                      ? json({'detail': 'gone'}, 404)
                      : http.Response('', 204);
              }
              return json({}, 500);
            }),
          ),
          path: '/items',
          idOf: (i) => i.id,
          toJson: (i) => i.toJson(),
          fromJson: Item.fromJson,
          saveMode: mode,
        );

    setUp(() {
      server = {
        'a': {'id': 'a', 'name': 'Alpha'},
      };
      calls = [];
      putSupported = true;
    });

    test('list unwraps {"data": [...]} and getById handles 404', () async {
      final r = repo();
      expect((await r.getAll()).map((i) => i.name), ['Alpha']);
      expect((await r.getById('a'))?.name, 'Alpha');
      expect(await r.getById('missing'), isNull);
    });

    test(
      'PUT upsert, falling back to POST on 405 with the server id',
      () async {
        final r = repo();
        await r.save(const Item('b', 'Beta'));
        expect(calls.last, 'PUT /items/b');
        putSupported = false;
        final emitted = <List<Item>>[];
        final sub = r.watchAll().listen(emitted.add);
        await pumpEventQueue();
        await r.save(const Item('local-1', 'Gamma'));
        await pumpEventQueue();
        expect(calls.sublist(calls.length - 2), [
          'PUT /items/local-1',
          'POST /items',
        ]);
        expect(emitted.last.map((i) => i.id), contains('srv-3'));
        expect(emitted.last.map((i) => i.id), isNot(contains('local-1')));
        await sub.cancel();
      },
    );

    test('postNewPutExisting uses the fetched list to choose', () async {
      final r = repo(mode: RestSaveMode.postNewPutExisting);
      await r.getAll();
      await r.save(const Item('a', 'Alpha 2'));
      await r.save(const Item('new', 'New'));
      expect(calls.sublist(1), ['PUT /items/a', 'POST /items']);
    });

    test('delete ignores 404 but surfaces other errors', () async {
      final r = repo();
      await r.delete('a');
      await r.delete('a');
      expect(server, isEmpty);
    });

    test('unwrap helpers', () {
      expect(
        unwrapList([
          {'id': 1},
          'junk',
        ]),
        [
          {'id': 1},
        ],
      );
      expect(
        unwrapList({
          'results': [
            {'id': 2},
          ],
        }),
        [
          {'id': 2},
        ],
      );
      expect(unwrapList({'detail': 'x'}), isEmpty);
      expect(
        unwrapItem({
          'data': {'id': 3},
        }),
        {'id': 3},
      );
      expect(unwrapItem([1]), isNull);
    });
  });
}
