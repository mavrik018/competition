# QUICK START — competition day

Goal: a working, tested app skeleton in **15 minutes**, then features from recipes. Rules: [AGENTS.md](AGENTS.md).

## 0. Before the clock (prep, once)
```bash
flutter --version          # Flutter ≥ 3.38 (verified 3.47.2). Do not upgrade on the day.
flutter test               # in this repo: all green
```
Read the problem statement → list **entities** (e.g. Doctor, Appointment), **roles**, **screens**, **"smart"/AI feature**, **backend rule** (local / REST-FastAPI / Supabase).

## 1. Generate the app (2 min) — copy only what you need
Pick the blocks from the recipes first (step 2), then:
```bash
dart run tool/create_app.dart clinic_app --dir .. --title "Clinic" --platforms android,web --with token_auth,rest_repository,time_slot_picker,role_access,ai_chat,ai_providers
dart run tool/add_component.dart --app ../clinic_app favorites   # more blocks later (run from this repo)
cd ../clinic_app && flutter test
```
You get a 3-tab app (Home dashboard · Items CRUD · Settings) whose `lib/toolkit/` holds **only** the starter's files, the blocks you named and what they import (with their tests in `test/toolkit/` and only their packages). The app is independent: no dependency on this repo, imports are `package:clinic_app/toolkit/…`, and the copied code is yours to edit. `--with` and `add_component` accept a folder (`14_ai`), a file name (`time_slot_picker`) or a path.

## 2. Map the problem to blocks (3 min)
Find the closest recipe in [RECIPES.md](RECIPES.md); for anything else search [CATALOG.md](CATALOG.md) by keyword.

| Problem says… | Start from |
|---|---|
| login / register / roles | R1 Auth (REST or Supabase) · R11 Roles |
| list / add / edit / delete X | R2 CRUD (the starter already is one) |
| dashboard, stats, charts | R3 Dashboard |
| book / appointment / reserve | R4 Booking |
| expenses / budget / receipts | R5 Expense (+ R9 OCR) |
| chatbot / assistant / tutor | R6 Chatbot · R7 Context-aware assistant · R8 Voice |
| scan / photo / document | R9 Image & OCR · R13 QR |
| search / filter / nearby / map | R10 Search · R14 Maps & location |
| offline / sync | R12 Offline |
| events / RSVP / tickets | R2 + R13 QR + R14 + R11 (see "Whole apps" in RECIPES) |
| learning / quiz / flashcards / tutor | R6 + AI quiz → `QuizSession` (see "Whole apps" in RECIPES) |
| profile / settings / theme | R16 |

## 3. Rename the starter's record into your entity (5 min)
`lib/features/items/` → `lib/features/<entity>/`: rename `Item` (IDE rename), add fields to the class + `toJson`/`fromJson` + form specs in `item_form.dart` (`TextFieldSpec`, `NumberFieldSpec`, `ChoiceFieldSpec`, `DateFieldSpec`, `TimeFieldSpec`…). Validation: `Validators.*`, `DateRules.*`.

## 4. Pick storage — ONE provider (`items_providers.dart`)
| Backend rule | Repository |
|---|---|
| none / offline demo | `PrefsRepository` (default, works on web) |
| own REST / FastAPI | `RestRepository` + `TokenAuthService` (R1, R2) |
| Supabase | `SupabaseRepository` + `AuthService` (R15) |
| tests | `InMemoryRepository` |

## 5. Add features from recipes, one at a time
After each: `flutter analyze && flutter test`. Every screen: loading / empty / error+retry / disabled-while-submitting (use `03_feedback`, `CrudController`, `ActionController`).

## 6. AI feature (if any) — 10 min
```dart
// main.dart
ProviderScope(overrides: [aiTextClientProvider.overrideWithValue(aiClientFromEnvironment(
  authToken: auth.accessToken,              // proxy with login: the session token, read per request
  onUnauthorized: auth.handleUnauthorized,  // (omit both when there is no login)
))], child: const App())
```
```bash
flutter run --dart-define=AI_PROVIDER=proxy --dart-define=AI_BASE_URL=http://10.0.2.2:8000/ai/complete   # key on server
flutter run --dart-define=AI_PROVIDER=gemini --dart-define=AI_API_KEY=$KEY                               # local demo only
```
No key → the app still runs in a labelled demo mode. Server side: `backend_snippets/ai_proxy_fastapi` (FastAPI) or `supabase/functions/ai-complete`.

## 7. UI from designs (Stitch / Mobbin / GPT)
Keep providers, controllers and repositories; replace only widget trees. Restyle globally first: `AppTheme.build(AppPalette(primary: Color(0xFF…)), …)` in `app.dart`. See [INTEGRATION_GUIDE.md §6](INTEGRATION_GUIDE.md#6-replacing-the-ui-with-your-own-design).

## 8. Before the demo
```bash
flutter analyze            # 0 issues
flutter test               # all green
flutter build apk --debug  # or: flutter build web
```
Demo the error paths too (airplane mode, wrong password, invalid input). Say which parts are fakes/demo mode.

Detailed walkthrough of the starter: [docs/STARTER_GUIDE.md](docs/STARTER_GUIDE.md).
