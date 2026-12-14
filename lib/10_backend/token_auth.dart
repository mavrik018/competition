/// Email/password auth against **your own REST backend** (FastAPI, Express,
/// Django, a provided API) with JWT access tokens: sign in / sign up /
/// sign out, the session persisted across restarts, expiry detection,
/// optional refresh, and a user-id stream for `SessionGate` (07).
///
/// The Supabase equivalent is `auth_service.dart`; use this one when the
/// backend is not Supabase.
///
/// ```dart
/// // main.dart
/// late final TokenAuthService auth;
/// final api = ApiClient(
///   baseUrl: const String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8000'),
///   authToken: () => auth.accessToken(),          // adds "Authorization: Bearer …"
///   onUnauthorized: () => auth.handleUnauthorized(), // 401 → signed out
/// );
/// auth = TokenAuthService(api: api, endpoints: const AuthEndpoints(formLogin: true));
/// await auth.restore();
///
/// ProviderScope(overrides: [
///   sessionSourceProvider.overrideWithValue(SessionSource(
///     userIds: auth.userIds,
///     currentUserId: () => auth.currentUserId,
///   )),
/// ], child: const App());
///
/// // Sign-in button (with ActionController for loading/error/double-tap):
/// await auth.signIn(email: email, password: password);
/// ```
///
/// **Response shapes understood** (or pass [TokenAuthService.parseSession]):
/// `{"access_token" | "accessToken" | "token": "…", "refresh_token"?,
/// "expires_in"?, "user"?: {"id", "email", "role", "name"}}`. The user id
/// falls back to the JWT's `sub` claim; expiry to its `exp` claim.
///
/// **Token storage:** [PrefsTokenStore] (shared preferences) is fine for a
/// competition; for production use `flutter_secure_storage` behind the
/// same [TokenStore] interface.
library;

import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'app_exception.dart';

// ── Session ─────────────────────────────────────────────────────────────────

class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.userId,
    this.refreshToken,
    this.expiresAt,
    this.email,
    this.name,
    this.role,
  });

  final String accessToken;
  final String userId;
  final String? refreshToken;
  final DateTime? expiresAt;
  final String? email;
  final String? name;

  /// For role-based access (`role_access.dart`, 07).
  final String? role;

  /// Expired, or expiring within [leeway] (clock skew, slow requests).
  bool isExpired(
    DateTime now, {
    Duration leeway = const Duration(seconds: 30),
  }) => expiresAt != null && !now.add(leeway).isBefore(expiresAt!);

  Map<String, Object?> toJson() => {
    'accessToken': accessToken,
    'userId': userId,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt?.toIso8601String(),
    'email': email,
    'name': name,
    'role': role,
  };

  factory AuthSession.fromJson(Map<String, Object?> json) => AuthSession(
    accessToken: json['accessToken']! as String,
    userId: json['userId']! as String,
    refreshToken: json['refreshToken'] as String?,
    expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? ''),
    email: json['email'] as String?,
    name: json['name'] as String?,
    role: json['role'] as String?,
  );
}

/// The claims of a JWT (unverified — the server verifies signatures; the
/// app only reads them), or null when [token] is not a JWT.
Map<String, Object?>? jwtClaims(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return null;
  try {
    final decoded = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    );
    return decoded is Map<String, Object?> ? decoded : null;
  } catch (_) {
    return null;
  }
}

/// The `exp` claim of a JWT as a UTC time, or null.
DateTime? jwtExpiry(String token) {
  final exp = jwtClaims(token)?['exp'];
  return exp is num
      ? DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000, isUtc: true)
      : null;
}

/// Reads the common login/refresh response shapes. Throws
/// [FormatException] when there is no token or no user id.
AuthSession parseAuthResponse(
  Object? body, {
  DateTime? now,
  AuthSession? previous,
}) {
  final json = body is Map
      ? body.cast<String, Object?>()
      : const <String, Object?>{};
  final data = json['data'] is Map
      ? (json['data']! as Map).cast<String, Object?>()
      : json;
  final token =
      data['access_token'] ??
      data['accessToken'] ??
      data['token'] ??
      data['jwt'];
  if (token is! String || token.isEmpty) {
    throw FormatException('No access token in the response', body);
  }
  final user = data['user'] is Map
      ? (data['user']! as Map).cast<String, Object?>()
      : const <String, Object?>{};
  final claims = jwtClaims(token) ?? const {};
  final id =
      user['id'] ??
      data['user_id'] ??
      data['userId'] ??
      claims['sub'] ??
      claims['user_id'] ??
      previous?.userId;
  if (id == null) throw FormatException('No user id in the response', body);
  final expiresIn = data['expires_in'] ?? data['expiresIn'];
  final expiresAt = expiresIn is num
      ? (now ?? DateTime.now()).toUtc().add(
          Duration(seconds: expiresIn.toInt()),
        )
      : jwtExpiry(token);
  String? str(Object? v) => v is String && v.isNotEmpty ? v : null;
  return AuthSession(
    accessToken: token,
    userId: '$id',
    refreshToken:
        str(data['refresh_token']) ??
        str(data['refreshToken']) ??
        previous?.refreshToken,
    expiresAt: expiresAt,
    email: str(user['email']) ?? str(claims['email']) ?? previous?.email,
    name: str(user['name']) ?? str(user['full_name']) ?? previous?.name,
    role:
        str(user['role']) ??
        str(data['role']) ??
        str(claims['role']) ??
        previous?.role,
  );
}

// ── Storage ─────────────────────────────────────────────────────────────────

abstract interface class TokenStore {
  Future<String?> read();

  /// Null deletes.
  Future<void> write(String? value);
}

class PrefsTokenStore implements TokenStore {
  PrefsTokenStore({this.key = 'auth_session', SharedPreferencesAsync? prefs})
    : _prefs = prefs ?? SharedPreferencesAsync();

  final String key;
  final SharedPreferencesAsync _prefs;

  @override
  Future<String?> read() => _prefs.getString(key);

  @override
  Future<void> write(String? value) =>
      value == null ? _prefs.remove(key) : _prefs.setString(key, value);
}

class InMemoryTokenStore implements TokenStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? value) async => this.value = value;
}

// ── Service ─────────────────────────────────────────────────────────────────

class AuthEndpoints {
  const AuthEndpoints({
    this.signIn = '/auth/login',
    this.signUp = '/auth/register',
    this.signOut,
    this.refresh,
    this.formLogin = false,
    this.usernameField = 'username',
  });

  final String signIn;
  final String signUp;

  /// Optional server-side logout (token revocation).
  final String? signOut;

  /// Optional `POST {refresh_token}` → new tokens.
  final String? refresh;

  /// True for OAuth2 password form login (`username` + `password` as
  /// `x-www-form-urlencoded`, FastAPI's `OAuth2PasswordRequestForm`).
  final bool formLogin;
  final String usernameField;
}

class TokenAuthService {
  TokenAuthService({
    required this.api,
    TokenStore? store,
    this.endpoints = const AuthEndpoints(),
    AuthSession Function(Object? body, AuthSession? previous)? parseSession,
    DateTime Function()? clock,
  }) : _store = store ?? PrefsTokenStore(),
       _parse =
           parseSession ??
           ((body, previous) => parseAuthResponse(
             body,
             previous: previous,
             now: (clock ?? DateTime.now)(),
           )),
       _now = clock ?? DateTime.now;

  final ApiClient api;
  final AuthEndpoints endpoints;
  final TokenStore _store;
  final AuthSession Function(Object? body, AuthSession? previous) _parse;
  final DateTime Function() _now;

  final _changes = StreamController<AuthSession?>.broadcast();
  AuthSession? _session;
  Future<String?>? _refreshing;

  AuthSession? get currentSession => _session;
  String? get currentUserId => _session?.userId;
  String? get currentRole => _session?.role;
  bool get isSignedIn => _session != null;

  /// Every session change (sign-in, refresh, sign-out).
  Stream<AuthSession?> get sessions => _changes.stream;

  /// The signed-in user id on every change; null when signed out. For
  /// `SessionSource.userIds` (07) and `UserProviderScope`.
  Stream<String?> get userIds =>
      _changes.stream.map((s) => s?.userId).distinct();

  /// Loads the saved session at launch. An expired session without a
  /// refresh token is discarded. Corrupt data is treated as signed out.
  Future<AuthSession?> restore() async {
    try {
      final raw = await _store.read();
      if (raw == null) return null;
      final session = AuthSession.fromJson(
        (jsonDecode(raw) as Map).cast<String, Object?>(),
      );
      if (session.isExpired(_now()) && session.refreshToken == null) {
        await _store.write(null);
        return null;
      }
      _session = session;
      return session;
    } catch (_) {
      await _store.write(null);
      return null;
    }
  }

  /// A valid access token, refreshing it first when expired (if a refresh
  /// endpoint is configured). Null when signed out or the session ended.
  Future<String?> accessToken() async {
    // The refresh call itself goes through the same ApiClient: send it
    // without the expired token instead of waiting on ourselves.
    if (Zone.current[_refreshZoneKey] == true) return null;
    final session = _session;
    if (session == null) return null;
    if (!session.isExpired(_now())) return session.accessToken;
    final pending = _refreshing;
    if (pending != null) return pending;
    final refresh = runZoned(_refresh, zoneValues: {_refreshZoneKey: true});
    _refreshing = refresh;
    try {
      return await refresh;
    } finally {
      _refreshing = null;
    }
  }

  static final _refreshZoneKey = Object();

  Future<String?> _refresh() async {
    final session = _session;
    final path = endpoints.refresh;
    if (session?.refreshToken == null || path == null) {
      await _setSession(null);
      return null;
    }
    try {
      final body = await api.post(
        path,
        body: {'refresh_token': session!.refreshToken},
      );
      final next = _parse(body, session);
      await _setSession(next);
      return next.accessToken;
    } catch (_) {
      await _setSession(null);
      return null;
    }
  }

  Future<AuthSession> signIn({
    required String email,
    required String password,
  }) async {
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || password.isEmpty) {
      throw const AppException(
        'Enter your email and password.',
        kind: AppErrorKind.validation,
      );
    }
    final body = endpoints.formLogin
        ? await api.postForm(
            endpoints.signIn,
            fields: {endpoints.usernameField: cleanEmail, 'password': password},
          )
        : await api.post(
            endpoints.signIn,
            body: {'email': cleanEmail, 'password': password},
          );
    return _accept(body, email: cleanEmail);
  }

  /// Registers, then signs in if the response carries no token.
  Future<AuthSession> signUp({
    required String email,
    required String password,
    String? name,
    Map<String, Object?> extra = const {},
  }) async {
    final cleanEmail = email.trim();
    final body = await api.post(
      endpoints.signUp,
      body: {
        'email': cleanEmail,
        'password': password,
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
        ...extra,
      },
    );
    try {
      return await _accept(body, email: cleanEmail);
    } on AppException {
      return signIn(email: cleanEmail, password: password);
    }
  }

  Future<AuthSession> _accept(Object? body, {String? email}) async {
    final AuthSession parsed;
    try {
      parsed = _parse(body, null);
    } on FormatException catch (e) {
      throw AppException(
        'The server sent an unexpected sign-in response.',
        kind: AppErrorKind.server,
        cause: e,
      );
    }
    final session = parsed.email == null && email != null
        ? AuthSession(
            accessToken: parsed.accessToken,
            userId: parsed.userId,
            refreshToken: parsed.refreshToken,
            expiresAt: parsed.expiresAt,
            email: email,
            name: parsed.name,
            role: parsed.role,
          )
        : parsed;
    await _setSession(session);
    return session;
  }

  /// Signs out locally (always) and on the server (best-effort).
  /// [beforeSignOut] clears caches so the next account never sees this
  /// one's data.
  Future<void> signOut({Future<void> Function()? beforeSignOut}) async {
    final path = endpoints.signOut;
    if (path != null && _session != null) {
      try {
        await api.post(path);
      } catch (_) {
        // The local session is dropped anyway.
      }
    }
    try {
      await beforeSignOut?.call();
    } catch (_) {}
    await _setSession(null);
  }

  /// The server rejected the token (401): drop the session so the app
  /// returns to sign-in. Pass to `ApiClient(onUnauthorized: …)`.
  void handleUnauthorized() {
    if (_session != null) unawaited(_setSession(null));
  }

  Future<void> _setSession(AuthSession? session) async {
    _session = session;
    _changes.add(session);
    await _store.write(session == null ? null : jsonEncode(session.toJson()));
  }

  Future<void> dispose() => _changes.close();
}
