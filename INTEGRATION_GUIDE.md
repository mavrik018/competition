# Integration guide — how the blocks connect

Imports below use `package:competition_toolkit/…`; in a generated app they are `package:<app>/toolkit/…`. Numbers in brackets are catalog cards.

## 1. The wiring in one picture

```
main.dart ── ProviderScope(overrides: [...])            ← choose implementations ONCE here
   ├─ storage:  Repository<T> provider  (Prefs | Rest | Supabase | Sqflite | InMemory)   [97 129 131 99]
   ├─ session:  sessionSourceProvider   (TokenAuthService | Supabase AuthService)        [40 130 55]
   ├─ AI:       aiTextClientProvider    (aiClientFromEnvironment | EdgeFunction | Fake)   [126 137]
   └─ device:   mediaPickerProvider, locationServiceProvider, … (device impl | Fake)      [101 104]
App ── MaterialApp(theme: AppTheme.build(palette))                                       [4]
   └─ SessionGate → signed out: AuthFormScreen | ready: TabShell(features…)             [40 37 39]
feature screen ── ref.watch(controller) → AsyncValue → LoadingView / ErrorView / EmptyView / data
             └─ user action → controller.save/delete (optimistic, rolls back, rethrows) → SnackBar
```

Rules: screens never call HTTP/DB directly; they read a controller (`CrudController`, your `AsyncNotifier`) that reads a repository/client provider. Swapping storage/backend/AI is a one-line override.

## 2. `main.dart` bootstraps

### a) Local only (offline demo, no backend)
The generated starter already does this: `PrefsRepository` behind `itemRepositoryProvider`, no session.

### b) Your REST / FastAPI backend (recommended when a backend is required)
```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://10.0.2.2:8000'); // Android emulator → host
  late final TokenAuthService auth;
  final api = ApiClient(
    baseUrl: apiUrl,
    authToken: () => auth.accessToken(),             // Bearer token on every call
    onUnauthorized: () => auth.handleUnauthorized(), // 401 → back to sign-in
  );
  auth = TokenAuthService(api: api, endpoints: const AuthEndpoints(formLogin: true)); // FastAPI OAuth2
  await auth.restore();

  runApp(ProviderScope(overrides: [
    apiClientProvider.overrideWithValue(api),       // your own Provider<ApiClient>
    authProvider.overrideWithValue(auth),           // your own Provider<TokenAuthService>
    sessionSourceProvider.overrideWithValue(SessionSource(
      userIds: auth.userIds,
      currentUserId: () => auth.currentUserId,
    )),
    aiTextClientProvider.overrideWithValue(aiClientFromEnvironment(
      authToken: auth.accessToken,              // AI_PROVIDER=proxy: user's token, refreshed per call
      onUnauthorized: auth.handleUnauthorized,  // proxy 401 → back to sign-in
    )),
  ], child: const App()));
}
```
Repositories: `RestRepository<T>(api: ref.watch(apiClientProvider), path: '/appointments', …)` [131]. Sign-in screen: `AuthFormScreen` [37] calling `auth.signIn` inside `ActionController.run` [45]. Web: the API must send CORS headers.

### c) Supabase
```dart
final startupError = await initializeSupabase();          // --dart-define SUPABASE_URL + SUPABASE_PUBLISHABLE_KEY (or legacy SUPABASE_ANON_KEY)
final client = Supabase.instance.client;
// overrides: sessionSourceProvider → SessionSource(userIds: userIdChanges(client), currentUserId: () => client.auth.currentUser?.id)
//            repositories → SupabaseRepository(table: 'appointments', …)   AI → EdgeFunctionAiClient(EdgeFunctionClient.supabase(client))
```
Per-user state reset on account switch: wrap in `UserProviderScope` [44]. RLS policies are required (see `lib/10_backend/README.md`).

## 3. State and errors

| Situation | Use |
|---|---|
| List + add/edit/delete | `CrudController<T>` (optimistic, rolls back, rethrows for the SnackBar) [95] |
| One button action (submit, sign in, book) | `ActionController.run(() async {...})` — ignores double taps, exposes loading/error [45] |
| Search / filter / sort a loaded list | `ListQuery` + `applyListQuery` [96], `SearchFilterBar` [88] |
| Paging | `PaginationController` [46] |
| Any `AsyncValue` | `AsyncValueView` or `.when(loading: LoadingView, error: ErrorView(onRetry), data: …)` [21 22] |
| Error text for users | `AppException.from(error).message` [54] — keeps the wording of `ApiException` (translator registered by `ApiClient`), Supabase/Postgres errors (registered by `initializeSupabase()`), and any `UserFacingError` (`AiFailure`, `EdgeFunctionFailure`, `LocationException`, your own); timeouts/connection errors → offline; anything else → a generic message |

Server rules (unique slot, permission, balance) are enforced by the server; show its 4xx message (ApiClient shows 4xx text, hides 5xx text).

## 4. Forms

`DynamicForm(fields: [...], onSubmit:, errorMessage: (e) => AppException.from(e).message)` [82] for data-entry screens, or `TextFormField` + `Validators`/`DateRules` [32 83 135] for custom layouts. Booking: `generateDaySlots` + `TimeSlotPicker` [134]. Duplicate submissions: `DynamicForm` and `ActionController` both ignore a second submit while one runs.

## 5. AI

`aiTextClientProvider` → `AiAssistant(ref.read(aiTextClientProvider))` for one-shot features [127], `generateJsonObject` for your own JSON shapes [138], `ChatController` + `AiChatView` for chat [139], `SemanticIndex` for search by meaning [140]. Context-aware assistant: `ChatConfig(contextBuilder: (ref) async => summaryOf(await ref.read(itemsProvider.future)))`. Keys: see `lib/14_ai/README.md` (proxy for anything distributed).

## 6. Replacing the UI with your own design

The toolkit separates **behaviour** (controllers, repositories, validators, services — keep) from **presentation** (widgets — replace freely).

1. **Global look first (5 min):** `AppPalette(primary: …, secondary: …)` and fonts in `app_typography.dart`; `AppTheme.build` derives light/dark schemes, buttons, inputs, cards, chips. Most toolkit widgets then match the design with no edits.
2. **Screen by screen:** keep the `ref.watch(...)` / `ref.read(...notifier)` lines and callbacks; replace the widget tree with the design's layout (Stitch/Mobbin export → Flutter widgets). Keep the four states (loading/empty/error/data) and the disabled-while-submitting button.
3. **Template screens** (`DashboardTemplate`, `CrudListScreen`, `ProfileTemplate`, `SettingsTemplate`, `AiChatView`…) take per-part callbacks (`CrudListScreen`: `titleOf`, `subtitleOf`, `leadingOf`, `trailingOf`; `AiChatView`: `bubbleBuilder`, `inputLeading`) — use those before rewriting the whole template.
4. Don't hardcode colours or sizes in new widgets: `Theme.of(context).colorScheme`, `Gap`, `Insets`, `Radii` [1].
5. Keep semantics: labels on icon buttons, `liveRegion` on errors (toolkit widgets already do this).

## 7. Device features

Each has an interface + device implementation + fake behind a provider (`mediaPickerProvider`, `locationServiceProvider`, `shareServiceProvider`, `speechInputProvider`, `textToSpeechProvider`; OCR: pass a `TextRecognizerService` / `FakeTextRecognizer`). Use the fake in tests and on platforms without the plugin. Permissions and platform files: [DEPENDENCIES.md](DEPENDENCIES.md).

## 8. Testing an assembled app

* Override providers with fakes: `InMemoryRepository`, `FakeAiTextClient`, `InMemoryTokenStore`, `MockClient` (package:http/testing) for REST.
* Shared preferences in tests: `SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();` in `setUp`.
* Widget tests that hit async I/O through `MockClient`: wrap the awaiting part in `tester.runAsync(...)`, then `pumpAndSettle()`.
* Copy the pattern from `templates/starter/test/app_test.dart` (empty state, invalid input, valid add, persistence, error state).
