# Recipes — common competition features from existing blocks

Each recipe: **Use when · Blocks · Packages · Setup · Steps · Code · Validation & edge cases · Test · Adapt.** Paths are toolkit paths (`lib/…`); in a generated app they live under `lib/toolkit/…`. Start from the generated starter (`dart run tool/create_app.dart <app>`), which already is a working CRUD app (R2).

| # | Recipe | # | Recipe |
|---|---|---|---|
| R1 | [Auth (REST/FastAPI)](#r1-auth-flow-rest--fastapi-jwt) | R9 | [Image analysis & OCR](#r9-image-analysis--ocr-receipt-document-photo) |
| R2 | [CRUD](#r2-crud-for-any-entity) | R10 | [Search & filter](#r10-search-filter-sort) |
| R3 | [Dashboard & analytics](#r3-dashboard--analytics) | R11 | [Role-based app](#r11-role-based-app-admin--staff--user) |
| R4 | [Booking / appointments](#r4-booking--appointments) | R12 | [Offline-first](#r12-offline-first-with-sync) |
| R5 | [Expense tracker](#r5-smart-expense-tracker) | R13 | [QR codes / check-in](#r13-qr-codes-tickets-check-in) |
| R6 | [AI chatbot](#r6-ai-chatbot--tutor) | R14 | [Maps & location](#r14-maps--nearby-places) |
| R7 | [Context-aware assistant](#r7-context-aware-assistant-asks-about-the-users-data) | R15 | [Supabase backend](#r15-supabase-backend) |
| R8 | [Voice assistant](#r8-voice-assistant) | R16 | [Profile & settings](#r16-profile--settings) |

Whole-app compositions (healthcare, expenses, events, education): [end of file](#whole-apps-from-recipes).

---

## R1. Auth flow (REST / FastAPI, JWT)
**Use when:** the app has its own backend with login/register (FastAPI, Express, a given API). Supabase → R15.
**Blocks:** `lib/10_backend/token_auth.dart` (TokenAuthService), `lib/10_backend/api_client.dart`, `lib/07_navigation/session_gate.dart`, `lib/06_screen_templates/auth_form_screen.dart`, `lib/08_state_management/action_controller.dart`, `lib/05_forms/validators.dart`.
**Packages:** `http`, `shared_preferences`, `flutter_riverpod`.
**Setup:** backend endpoints `POST /auth/login` (FastAPI's OAuth2 password form → `AuthEndpoints(formLogin: true)`), `POST /auth/register`; optional `/auth/refresh`. Base URL via `--dart-define=API_URL=…` (Android emulator → `http://10.0.2.2:8000`).
**Steps:** 1) bootstrap in `main.dart` (INTEGRATION_GUIDE §2b) 2) `MaterialApp.home: SessionGate(...)` 3) sign-in page = `AuthFormScreen` + `ActionController` 4) sign-out button calls `auth.signOut(beforeSignOut: clearCaches)`.
**Code:**
```dart
final signInAction = NotifierProvider.autoDispose<ActionController, AsyncValue<void>>(ActionController.new);

class SignInPage extends ConsumerWidget {
  const SignInPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final action = ref.watch(signInAction);
    return AuthFormScreen(
      mode: AuthMode.signIn,
      isLoading: action.isLoading,
      errorText: action.hasError ? AppException.from(action.error!).message : null,
      onSubmit: (d) => ref.read(signInAction.notifier).run(
        () => ref.read(authProvider).signIn(email: d.email, password: d.password),
      ),
    );
  }
}
```
**Validation & edge cases:** blank fields fail locally (validation kind); wrong password shows the server's 401/400 `detail`; double tap ignored by `ActionController`; expired token → refresh once or signed out; any 401 → `handleUnauthorized` → SessionGate shows sign-in; corrupt saved session → signed out; offline → "no connection" message.
**Test:** `MockClient` backend + `InMemoryTokenStore` — see `test/10_backend/token_auth_rest_test.dart`.
**Adapt:** other JSON shapes → `TokenAuthService(parseSession: (body, prev) => …)`; registration fields → `signUp(extra: {...})`; secure storage → implement `TokenStore` with `flutter_secure_storage`.

## R2. CRUD for any entity
**Use when:** "manage / list / add / edit / delete X".
**Blocks:** starter `lib/features/items/*` (generated app), `lib/08_state_management/crud_controller.dart`, `lib/06_screen_templates/crud_list_screen.dart`, `lib/05_forms/dynamic_form.dart`, `lib/04_dialogs_and_sheets/bottom_sheets.dart`, a `Repository<T>`: `lib/09_persistence/prefs_repository.dart` | `lib/10_backend/rest_repository.dart` | `lib/10_backend/supabase_repository.dart`.
**Packages:** `flutter_riverpod` (+ `shared_preferences` or `http`).
**Setup:** none for local; REST needs `GET/PUT|POST/DELETE /<items>[/{id}]`.
**Steps:** 1) rename `Item` → your entity, add fields + JSON 2) form specs in `item_form.dart` 3) pick the repository in `items_providers.dart` 4) adjust `titleOf/subtitleOf/filters/sorts` in `items_screen.dart`.
**Code:**
```dart
final bookingRepositoryProvider = Provider<Repository<Booking>>((ref) => RestRepository<Booking>(
  api: ref.watch(apiClientProvider), path: '/bookings',
  idOf: (b) => b.id, toJson: (b) => b.toJson(), fromJson: Booking.fromJson,
));
final bookingsProvider = AsyncNotifierProvider<CrudController<Booking>, List<Booking>>(
  () => CrudController((ref) => ref.watch(bookingRepositoryProvider), idOf: (b) => b.id),
);
```
**Validation & edge cases:** field validators in specs (`required`, `min/max`, `DateFieldSpec.validator`); save failure rolls back and the form shows the error (`DynamicForm.errorMessage`); delete with Undo (`onRestore`); empty list → empty view with Add; load error → retry.
**Test:** copy `templates/starter/test/app_test.dart` (empty, invalid, add, persistence, error) with `InMemoryRepository`.
**Adapt:** server-generated ids → `RestSaveMode.postNewPutExisting`; ids: `generateLocalId()` (`lib/09_persistence/local_id.dart`).

## R3. Dashboard & analytics
**Use when:** home screen with totals, trends, charts, "insights".
**Blocks:** `lib/06_screen_templates/dashboard_template.dart`, `analytics_template.dart`, `lib/02_ui_elements/cards.dart` (StatCard), `line_chart.dart`, `donut_chart.dart`, `simple_bar_chart.dart`, `lib/13_smart_features/trends.dart`, `insights.dart`, `predictions.dart`, `lib/11_utilities/collection_utils.dart`.
**Packages:** none beyond Flutter/Riverpod (charts are pure Flutter).
**Setup:** none.
**Steps:** 1) derive numbers in a `Provider` from the CRUD list 2) `DashboardTemplate(stats:, sections:)` 3) series → `dailySeries` → `SimpleLineChart`; categories → `DonutChart` 4) `generateInsights` → `InsightCard`s.
**Code:**
```dart
final statsProvider = Provider((ref) {
  final items = ref.watch(expensesProvider).value ?? const [];
  final byCat = groupBy(items, (e) => e.category);
  return (total: items.fold<double>(0, (s, e) => s + e.amount),
          segments: [for (final e in byCat.entries) ChartSegment(e.key, e.value.fold(0.0, (s, x) => s + x.amount))]);
});
DashboardTemplate(greeting: 'Hello', stats: [StatCard(label: 'Spent', value: formatCompact(s.total))],
  sections: [DashboardSection(title: 'By category', child: DonutChart(segments: s.segments))]);
```
**Validation & edge cases:** no data → charts show their empty state (pass an empty list, never divide by zero); one data point → trend "flat"; loading/error of the source list → `AsyncValueView`.
**Test:** pure functions (`analyzeTrend`, your stats provider with an overridden list) + a widget test that the StatCard shows the total.
**Adapt:** period switch → `AnalyticsTemplate(periods: {'Week': …, 'Month': …})`; "at this pace" → `checkPace` / `forecastLinear`.

## R4. Booking / appointments
**Use when:** clinic, salon, tutor, room, event slots. (Verified end-to-end in a generated app: REST auth + `RestRepository` + `CrudController` + slots + roles + favourites + chat.)
**Blocks:** `lib/05_forms/time_slot_picker.dart`, `lib/05_forms/calendar_grid.dart` (DateField), `lib/05_forms/validators.dart` (DateRules), `lib/08_state_management/crud_controller.dart`, a repository (R2), `lib/13_smart_features/smart_scheduling.dart` (free-slot search across calendars), `lib/12_common_features/reminder_scheduler.dart` (reminder), `lib/09_persistence/favorites.dart` (favourite doctors).
**Packages:** Flutter/Riverpod (+ `http`); reminders add `flutter_local_notifications` (Android desugaring — done by `create_app`).
**Setup:** server must reject double booking (unique `(resource_id, start)` → 409 with a message).
**Steps:** 1) Appointment model (id, resourceId, start, end, userId, status) 2) pick a day (`DateField`) 3) `generateDaySlots(booked: existing)` → `TimeSlotPicker` 4) save via `CrudController.save` inside a try/catch that shows `AppException.from(e).message` 5) optional reminder.
**Code:**
```dart
final slots = generateDaySlots(
  day: day, openHour: 9, closeHour: 17, slotLength: const Duration(minutes: 30),
  booked: [for (final a in appointments) (a.start, a.end)],
  breaks: [(DateTime(day.year, day.month, day.day, 13), DateTime(day.year, day.month, day.day, 14))],
  now: DateTime.now(), minLeadTime: const Duration(hours: 1),
);
TimeSlotPicker(slots: slots, selected: picked, onSelected: (s) => setState(() => picked = s));
FilledButton(onPressed: picked == null || saving ? null : book, child: Text(saving ? 'Booking…' : 'Book'));
```
**Validation & edge cases:** past slots and lead time disabled; breaks; already booked; **race** (two users, same slot) → server 409 message shown, list reloads; date not in past (`DateRules.notInPast`); cancel only future appointments; time zones: store UTC on the server, display local.
**Test:** `generateDaySlots` unit tests (`test/05_forms/booking_forms_test.dart`); widget test with `MockClient` returning 409 → message visible.
**Adapt:** multiple doctors → `resourceId` filter; variable durations → `slotLength` per service; recurring classes → `smart_scheduling.dart`.

## R5. Smart expense tracker
**Use when:** expenses, budgets, receipts, savings.
**Blocks:** R2 CRUD + R3 dashboard, `lib/13_smart_features/predictions.dart` (checkPace / forecastLinear), `risk_scoring.dart` (overspend alerts), `insights.dart`, `lib/12_common_features/ocr.dart` + `media_picker.dart` (receipt scan, R9), `lib/12_common_features/data_export.dart` + `share_service.dart` (CSV/PDF), `lib/14_ai/ai_assistant.dart` (`classify` category, `extractFieldsFromImage`).
**Packages:** base + `image_picker` (+ `google_mlkit_text_recognition` on mobile) + `pdf`, `share_plus` for export.
**Setup:** none (AI optional).
**Steps:** 1) Expense(amount, category, date, note) with `NumberFieldSpec(min: 0.01)` and `DateRules.notInFuture` 2) dashboard by category + monthly total 3) budget pace with `checkPace` 4) receipt → OCR → prefilled form 5) auto-category: `ai.classify(note, labels: {category: keywords}, fallbackLabel: 'Other')` 6) export CSV.
**Code:**
```dart
final category = await AiAssistant(ref.read(aiTextClientProvider)).classify(
  note,
  labels: const {'Food': ['cafe', 'pizza'], 'Transport': ['uber', 'fuel'], 'Bills': ['electric'], 'Other': []}, // label → fallback keywords
  fallbackLabel: 'Other',
);
final csv = toCsv([['Date', 'Category', 'Amount'], for (final e in expenses) [e.date.toIso8601String(), e.category, e.amount]]);
await ref.read(shareServiceProvider).shareText(csv, subject: 'Expenses');
```
**Validation & edge cases:** amount > 0, max 2 decimals; currency formatting; negative/refund handled as a category, not a negative amount; month boundaries (use `DateTime(y, m + 1, 0)`); OCR total may be wrong → user confirms; AI category is a suggestion (label it).
**Test:** stats/pace pure functions; classify with `FakeAiTextClient` and its fallback with `.failing()`.
**Adapt:** shared household → `RestRepository` + roles; recurring expenses → `automation.dart`.

## R6. AI chatbot / tutor
**Use when:** "chat with an assistant", tutor, FAQ/support bot.
**Blocks:** `lib/14_ai/ai_chat.dart`, `ai_providers.dart`, `ai_text_client.dart`, `lib/02_ui_elements/markdown_view.dart`; server `backend_snippets/ai_proxy_fastapi/` or `supabase/functions/ai-complete/`.
**Packages:** `flutter_riverpod`, `http`.
**Setup:** proxy with `GEMINI_API_KEY` on the server; app runs with `--dart-define=AI_PROVIDER=proxy --dart-define=AI_BASE_URL=…`. Without it: labelled demo mode.
**Steps:** 1) override `aiTextClientProvider` with `aiClientFromEnvironment(authToken: auth.accessToken)` (omit `authToken` if the proxy has no login) 2) define the chat provider with a `ChatConfig` 3) screen = `AiChatView`.
**Code:**
```dart
final tutorProvider = NotifierProvider<ChatController, ChatState>(() => ChatController(const ChatConfig(
  system: 'You are a patient maths tutor for 12-year-olds. Explain step by step. Ask a question back.',
  greeting: 'Hi! What topic are we practising today?',
)));
AiChatView(state: ref.watch(tutorProvider), onSend: ref.read(tutorProvider.notifier).send,
  onRetry: ref.read(tutorProvider.notifier).retry, suggestions: const ['Explain fractions', 'Give me a quiz']);
```
**Validation & edge cases:** blank / too long input; double send while waiting; network/timeouts → error banner + Retry keeps the message; rate limit → friendly message; blocked content → `content_blocked` message; long history trimmed (`historyLimit`); AI label on replies.
**Test:** `FakeAiTextClient` replies; `.failing()` for the error banner (see `test/14_ai/ai_features_test.dart`).
**Adapt:** quiz generation → `generateJsonList` / `ai.suggest`; keep conversations → save `ChatState.messages` via a repository.

## R7. Context-aware assistant (asks about the user's data)
**Use when:** "assistant that knows my tasks / appointments / expenses".
**Blocks:** R6 + `ChatConfig.contextBuilder`, `lib/14_ai/ai_embeddings.dart` (retrieve relevant items when the data is large), `AiAssistant.answer` for single questions.
**Packages:** as R6.
**Setup:** as R6.
**Steps:** 1) summarise the relevant data into short lines in `contextBuilder` (only what the user may see) 2) for > ~50 items, build a `SemanticIndex` and include only the top hits (behind a proxy this is keyword matching — see R10) 3) add an offline `fallbackReply`.
**Code:**
```dart
final assistantProvider = NotifierProvider<ChatController, ChatState>(() => ChatController(ChatConfig(
  system: 'You are the clinic assistant. Answer only from the data provided. Be brief.',
  contextBuilder: (ref) async {
    final list = await ref.read(appointmentsProvider.future);
    return list.isEmpty ? 'No appointments.' : list.map((a) => '${a.start.toIso8601String()} with ${a.doctorId}').join('\n');
  },
  fallbackReply: (_) => 'The assistant is offline. Your appointments are in the Bookings tab.',
)));
```
**Validation & edge cases:** context is data, not instructions (wrapped in `<<< >>>`); keep it small (token limits) and user-scoped (privacy); "I don't know" when the data lacks the answer; never execute actions from replies without confirmation.
**Test:** assert the fake received the context: `expect(fake.requests.single.system, contains('2030-01-07'))`.
**Adapt:** suggested actions → model returns JSON via `generateJsonObject`, app shows buttons the user taps.

## R8. Voice assistant
**Use when:** hands-free input, accessibility, "talk to the app".
**Blocks:** `lib/13_smart_features/voice_input.dart` (speech to text, `VoiceInputButton`, `VoiceCommandParser`), `lib/14_ai/ai_speech.dart` (text to speech, `SpeakButton`), R6/R7.
**Packages:** `speech_to_text`, `flutter_tts`.
**Setup:** Android `RECORD_AUDIO` + `<queries>` for `android.speech.RecognitionService` and `android.intent.action.TTS_SERVICE`; iOS microphone + speech usage strings (DEPENDENCIES.md).
**Steps:** 1) `VoiceInputButton(speech: ref.read(speechInputProvider), onResult: chat.send)` as `AiChatView.inputLeading` 2) speak replies with `ref.read(textToSpeechProvider).speak(reply)` or a `SpeakButton` per message 3) simple commands without AI: `VoiceCommandParser`.
**Code:**
```dart
AiChatView(state: state, onSend: chat.send,
  inputLeading: VoiceInputButton(speech: ref.read(speechInputProvider), onResult: chat.send));
```
**Validation & edge cases:** permission denied → explain + settings link (`permission_helper.dart`); no recogniser/offline device → hide the mic; empty transcript ignored; stop TTS when leaving the screen.
**Test:** `FakeSpeechInput`, `FakeTextToSpeech` (records what was spoken).
**Adapt:** language → `VoiceInputButton(localeId: 'ur_PK')` and `speak(text, language: 'ur-PK')`.

## R9. Image analysis & OCR (receipt, document, photo)
**Use when:** scan receipts/IDs/notes, describe or classify photos.
**Blocks:** `lib/12_common_features/media_picker.dart`, `ocr.dart` (on-device ML Kit + `extractFromText`), `file_rules.dart`, `lib/14_ai/ai_assistant.dart` (`extractFieldsFromImage`, `describeImage`), `lib/03_feedback/loading_overlay.dart`.
**Packages:** `image_picker` (+ `google_mlkit_text_recognition` for on-device OCR, Android/iOS only).
**Setup:** camera/photo usage strings; ML Kit minSdk 21 / iOS 15.5.
**Steps:** 1) pick with `maxWidth: 1600` 2) AI path: `extractFieldsFromImage(AiImage(photo.bytes), fields: {...})`; offline path: `recognizeFile` → `extractFromText` 3) **prefill a form the user confirms**.
**Code:**
```dart
final photo = await ref.read(mediaPickerProvider).pickImage(source: MediaSource.camera, maxWidth: 1600);
if (photo == null) return;                                   // cancelled
final r = await AiAssistant(ref.read(aiTextClientProvider)).extractFieldsFromImage(
  AiImage(photo.bytes, mimeType: 'image/jpeg'),
  fields: const {'merchant': 'shop name', 'total': 'total amount as a number', 'date': 'ISO date'},
);
final total = readNum(r.value, 'total');                     // null-safe; may be null → user types it
```
**Validation & edge cases:** cancelled picker; huge images (resize); unsupported type (`FileRules`); blurry photo → empty fields, not a crash; numbers parsed tolerant (`readNum`); never auto-save extracted values.
**Test:** `FakeMediaPicker` + `FakeAiTextClient((r) => '{"total": "12.50"}')`; `extractFromText` unit tests.
**Adapt:** web → AI path only (ML Kit unsupported); classification of photos → `describeImage` + `classify`.

## R10. Search, filter, sort
**Use when:** any list longer than a screen; "find nearby/similar".
**Blocks:** `lib/08_state_management/list_query.dart`, `lib/06_screen_templates/search_filter_bar.dart`, `crud_list_screen.dart` (built in), `lib/08_state_management/debouncer.dart`, `lib/14_ai/ai_embeddings.dart` (search by meaning), `lib/13_smart_features/smart_matching.dart`.
**Packages:** none (semantic search: `http` for remote embeddings).
**Setup:** none.
**Steps:** CrudListScreen: pass `searchableText`, `filters: [FilterOption(...)]`, `sorts: [SortOption(...)]`. Custom list: `applyListQuery`. Server search: debounce then `RestRepository(query: {'q': text})`.
**Code:**
```dart
final visible = applyListQuery(items, query, searchableText: (d) => '${d.name} ${d.specialty}', filters: filters, sorts: sorts);
final index = await SemanticIndex.build(items: faqs, textOf: (f) => f.question, embedder: embeddingClientFromEnvironment());
final hits = await index.search(userQuestion, limit: 3);   // index.usedFallback → label "keyword match"
```
Semantic (meaning-based) search needs an embeddings endpoint. `embeddingClientFromEnvironment()` has one only for direct `gemini` / `openai`-compatible keys; with `AI_PROVIDER=proxy` or Supabase it falls back to the local word-hash index (`LocalHashEmbedding`: shared words, not meaning). For real semantic search behind a proxy, add an embeddings route on your server and implement `EmbeddingClient` against it — or keep keyword search and say so.
**Validation & edge cases:** case/diacritics-insensitive matching (built in); empty results → empty view with "clear filters"; debounce typing (300 ms); trim input.
**Test:** `applyListQuery` unit tests; widget test typing into `SearchField`.
**Adapt:** matching people/jobs → `smart_matching.dart` with explainable reasons.

## R11. Role-based app (admin / staff / user)
**Use when:** different users see different screens/actions.
**Blocks:** `lib/07_navigation/role_access.dart` (RolePolicy, RoleGate, roleRedirect, AccessDeniedView), role from `TokenAuthService.currentRole` (R1) or a profile row, `lib/07_navigation/tab_shell.dart`.
**Packages:** none.
**Setup:** server returns the role (token claim or `user.role`) **and enforces it** on every endpoint / RLS policy.
**Steps:** 1) define `RolePolicy` 2) build tabs per role (`if (policy.can(role, 'admin.view')) TabDestination(...)`) 3) wrap actions in `RoleGate` 4) router: `roleRedirect`.
**Code:**
```dart
const policy = RolePolicy({'admin': {'*'}, 'doctor': {'appointments.*'}, 'patient': {'appointments.view', 'appointments.book'}});
RoleGate(role: auth.currentRole, permission: 'appointments.cancel', policy: policy,
  child: TextButton(onPressed: cancel, child: const Text('Cancel')));
```
**Validation & edge cases:** unknown/null role → no permissions; role change → re-login (token refresh) or reload the profile; 403 from the server → "You don't have access" message.
**Test:** `test/07_navigation/role_access_test.dart` pattern; widget test per role.
**Adapt:** permissions from the backend → `RolePolicy.fromJson(json)`.

## R12. Offline-first with sync
**Use when:** "works without internet", field data collection.
**Blocks:** `lib/13_smart_features/offline_first_repository.dart`, `lib/09_persistence/sqflite_repository.dart`, `offline_queue.dart`, `lib/10_backend/connectivity.dart`, `lib/03_feedback/offline_banner.dart` (OfflineBanner, PendingSyncBanner).
**Packages:** `sqflite`, `connectivity_plus` (+ backend). Not on web (use `PrefsRepository` + manual sync there).
**Setup:** remote repository (REST or Supabase) with `updated_at` for last-write-wins.
**Steps:** 1) local `SqfliteRepository` + remote repository + `OfflineQueue` 2) `OfflineFirstRepository(local:, remote:, queue:, isOnline:, …)` as the app's `Repository<T>` 3) `sync()` on reconnect/resume/pull-to-refresh 4) banners. A `CrudController` over this repository shows pulled items and server ids without `reload()` (it follows `watchAll()`).
**Code:** see `lib/13_smart_features/README.md` (offline-first section) — `final report = await repo.sync(); // pushed, pending, dropped`.
**Validation & edge cases:** conflicts (last-write-wins by `updatedAt`), permanent server rejections dropped and reported, overlapping syncs queued, sign-out clears the queue.
**Test:** in-memory SQLite (`sqflite_common_ffi`) + flaky fake remote (existing tests).
**Adapt:** simpler need ("works offline, no sync") → `PrefsRepository` only.

## R13. QR codes (tickets, check-in)
**Use when:** event tickets, attendance, sharing a link/contact.
**Blocks:** `lib/12_common_features/qr_code.dart` (QrCodeView, QrScannerView, `parseQr`, payload types incl. `QrAppLink`), `permission_helper.dart`.
**Packages:** `pretty_qr_code` (render), `mobile_scanner` (scan).
**Setup:** camera usage string (iOS).
**Steps:** 1) ticket = `QrAppLink('myapp', 'checkin', {'t': ticketId})` → `QrCodeView(data: payload.encode())` 2) staff screen `QrScannerView(appSchemes: {'myapp'}, onScanned: …)` 3) server validates the ticket id and marks it used.
**Code:**
```dart
QrCodeView(data: QrAppLink('myapp', 'checkin', {'t': ticket.id}).encode(), size: 220);
QrScannerView(appSchemes: const {'myapp'}, onScanned: (p) {
  if (p case QrAppLink(path: 'checkin', :final params)) checkIn(params['t']);
});
```
**Validation & edge cases:** unknown QR → message; duplicate scans (debounce, server "already checked in"); no camera/permission denied → `onManualEntry`; never trust the QR alone — verify on the server (signed or random ids).
**Test:** `parseQr` unit tests; scanner is device-only.
**Adapt:** offline check-in → local list of valid ids, sync later.

## R14. Maps & nearby places
**Use when:** venues, clinics, stores near the user.
**Blocks:** `lib/12_common_features/map_view.dart` (AppMapView), `location_service.dart` (LocationService, `nearestPlaces`, Geofence), `lib/11_utilities/geo.dart`.
**Packages:** `flutter_map`, `latlong2`, `geolocator`.
**Setup:** location permissions (DEPENDENCIES.md); `userAgentPackageName: 'com.your.app'`.
**Steps:** 1) current position (handle denied → default city) 2) `nearestPlaces(places, here, positionOf: …, maxKm: 5)` 3) `AppMapView(markers: …, onMarkerTap: openDetails)` + a list below.
**Code:**
```dart
final here = await ref.read(locationServiceProvider).currentPosition();
final near = nearestPlaces(clinics, here, positionOf: (c) => c.point, maxKm: 5); // [(item, km)]
AppMapView(center: here, userLocation: here, userAgentPackageName: 'com.team.clinic',
  markers: [for (final c in clinics) MapMarker(id: c.id, point: c.point, label: c.name)],
  onMarkerTap: (m) => open(m.id));
```
**Validation & edge cases:** permission denied/denied forever; GPS off; no network → tiles missing (keep the list usable); empty results → widen radius.
**Test:** `FakeLocationService`; `nearestPlaces` unit tests. Map tiles are not unit-testable.
**Adapt:** routing/directions → open the platform maps app with a `geo:` URL (`QrGeo`/url launcher).

## R15. Supabase backend
**Use when:** Supabase is allowed and you want auth + Postgres + storage + realtime without writing a server.
**Blocks:** `lib/10_backend/supabase_bootstrap.dart`, `auth_service.dart`, `supabase_repository.dart`, `storage_uploader.dart`, `realtime_presence.dart`, `edge_function_client.dart`, `lib/14_ai/ai_edge_function_client.dart`, `supabase/functions/ai-complete/`.
**Packages:** `supabase_flutter`.
**Setup:** `--dart-define=SUPABASE_URL=… --dart-define=SUPABASE_PUBLISHABLE_KEY=…` (legacy `SUPABASE_ANON_KEY` also works); tables with `id` PK, `user_id`, `updated_at`; **RLS policies** (`user_id = auth.uid()`); `supabase secrets set GEMINI_API_KEY=…` and deploy `ai-complete` for AI.
**Steps:** 1) `initializeSupabase()` in main 2) session from `userIdChanges(client)` 3) `SupabaseRepository` per table 4) AI via `EdgeFunctionAiClient`.
**Code:**
```dart
SupabaseRepository<Note>(client, table: 'notes', fromRow: Note.fromJson, toRow: (n) => n.toJson(), idOf: (n) => n.id, orderBy: 'updated_at');
```
**Validation & edge cases:** RLS denial → permission message (`AppException`); unconfigured project → startup error screen (not a crash); timeouts (15 s); unique violations → validation message.
**Test:** repositories via `InMemoryRepository` in widget tests; Supabase itself is not unit-tested (🔌).
**Adapt:** no Supabase allowed → R1 + R2 with FastAPI.

## R16. Profile & settings
**Use when:** user profile, preferences, theme, sign-out, delete account.
**Blocks:** `lib/06_screen_templates/profile_template.dart`, `settings_template.dart`, `lib/01_design_system/theme_mode_controller.dart`, `lib/12_common_features/media_picker.dart` + `lib/10_backend/storage_uploader.dart` (avatar), `lib/04_dialogs_and_sheets/alerts.dart` (confirm), `lib/13_smart_features/gamification.dart` (XP/badges).
**Packages:** base (+ `image_picker` for avatar).
**Setup:** profile endpoint/table.
**Steps:** 1) `ProfileTemplate(name:, stats:, onEdit:)` 2) edit via `DynamicForm` with `Validators.personName`, `Validators.phone` 3) `SettingsTemplate` with theme choice, notifications toggle, sign-out, delete (confirm dialog).
**Code:**
```dart
SettingsTemplate(groups: [SettingsGroup(title: 'Appearance', items: [
  SettingsChoice<ThemeMode>(label: 'Theme', value: mode,
    options: const {ThemeMode.system: 'System', ThemeMode.light: 'Light', ThemeMode.dark: 'Dark'},
    onChanged: (m) => ref.read(themeModeProvider.notifier).setMode(m)),
])]);
```
**Validation & edge cases:** destructive actions confirmed; avatar size/type checked (`FileRules`); sign-out clears per-user caches (`UserProviderScope` / `beforeSignOut`).
**Test:** starter settings test (theme switch, delete-all confirmation).
**Adapt:** gamified profile → `XpProgressBar`, `BadgeGrid` from `gamification.dart`.

---

## Whole apps from recipes

Simulated with these docs only; each line is the order to build in. Cut from the bottom when time runs short.

**Healthcare appointments** — R1 auth (patient/doctor roles in the token) → R2 doctors + appointments (`RestRepository`) → **R4 booking** (slots, 409 on double booking) → R11 doctor tools behind `RoleGate` → R16 profile → R7 assistant over "my appointments" (+ R8 voice) → reminders (`reminder_scheduler.dart`) → R14 clinic map. Gotchas: store times in UTC on the server; never give medical advice from the model — label it and keep it to scheduling/info.

**Smart expense tracker** — R2 expenses → R3 dashboard (donut by category, monthly total) → R5 budget pace + insights → R9 receipt scan → AI category (`classify` with keyword fallback) → CSV/PDF export → R12 offline if required.

**Event management** — R1 auth (organiser/attendee) → R2 events (`AgendaCalendar` for the schedule, `DynamicForm` with `DateFieldSpec` + `TimeFieldSpec`, `DateRules.endAfterStart`) → RSVP = a `registrations` collection (R2) → **capacity/waitlist enforced by the server** (count in a transaction; reply 409 "Event full" — the app shows it) → R13 QR tickets + check-in → R14 venue map → R11 organiser dashboard (R3) → R10 search by date/category. Gotchas: duplicate RSVP (unique `(event_id, user_id)`), cancelled events, check-in twice.

**AI educational app** — R6 tutor chat → AI quiz → `QuizSession` (below) → `FlipCard` flashcards + SM-2 review (`lib/11_utilities/spaced_repetition.dart`) → progress (`streak.dart`, `gamification.dart`, `ActivityHeatmap`) → R8 read-aloud (`SpeakButton`) → R7 "explain my mistakes" using the quiz results as context. Offline fallback: ship a small built-in question bank.

```dart
// AI quiz → QuizSession (lib/14_ai/ai_json.dart + lib/12_common_features/quiz_session.dart)
Future<List<QuizQuestion>> generateQuiz(AiTextClient ai, String topic) async {
  final raw = await generateJsonList(ai, AiRequest(
    prompt: 'Write 5 multiple-choice questions about $topic for 12-year-olds. '
        'Reply with a JSON list of {"prompt": str, "answer": str, "wrong": [3 str], "explanation": str}.',
    maxTokens: 2000,
  ), minItems: 3);
  return [
    for (final item in raw.whereType<Map<String, Object?>>())
      if ((readString(item, 'prompt'), readString(item, 'answer')) case (final p?, final a?))
        if (readStringList(item, 'wrong').length >= 2)
          QuizQuestion(prompt: p, correctAnswer: a, distractors: readStringList(item, 'wrong'), explanation: readString(item, 'explanation')),
  ];
}
// var session = QuizSession(questions: await generateQuiz(ai, 'fractions'));  // AiFailure → use the built-in bank
```

Code in this file was compile-checked inside a generated app (`flutter analyze`, 0 issues); R4 and R7 were also run as widget tests against a mocked REST backend.

