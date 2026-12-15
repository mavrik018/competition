# Competition Toolkit

A library of **142 tested Flutter building blocks** (Flutter 3.47 / Dart 3.13, Riverpod 3, Material 3), a one-command app generator, an AI toolkit with secure server proxies, and short docs written so an AI agent (Gemini, Claude) can assemble a competition app without exploring the repo.

**AI agents: start with [AGENTS.md](AGENTS.md).** Humans: [QUICK_START.md](QUICK_START.md).

| Doc | Use it for |
|---|---|
| [AGENTS.md](AGENTS.md) | Rules + reading order for AI agents (REUSE → ADAPT → COMBINE → CREATE) |
| [QUICK_START.md](QUICK_START.md) | Competition-day procedure (generate → map → rename → storage → features → verify) |
| [RECIPES.md](RECIPES.md) | 16 ready feature recipes (auth, CRUD, dashboard, booking, expenses, chatbot, context assistant, voice, OCR, search, roles, offline, QR, maps, Supabase, profile) |
| [CATALOG.md](CATALOG.md) | Compact searchable cards for all components (path, keywords, deps, wiring, limits, readiness) |
| [COMPONENT_INDEX.json](COMPONENT_INDEX.json) | The same, machine-readable |
| [INTEGRATION_GUIDE.md](INTEGRATION_GUIDE.md) | How blocks connect: `main.dart` bootstraps (local / REST-FastAPI / Supabase), state, errors, AI, replacing the UI |
| [ARCHITECTURE.md](ARCHITECTURE.md) | The (small) recommended architecture and app folder layout |
| [DEPENDENCIES.md](DEPENDENCIES.md) | Package → files, platform setup, web support |
| `lib/NN_*/README.md` | Per-folder details; every source file starts with a usage example |
| [docs/](docs/) | Background: full catalog cards, verification report, starter walkthrough, architecture handbook, playbook, interview prep |

## Status

* `flutter analyze`: no issues. `flutter test`: **484 tests pass** (no network). Deno: 8 edge-function tests. pytest: 5 FastAPI-proxy tests. A freshly generated app with a booking feature built from the blocks: analyze clean, 493 tests pass. Details and what was **not** verified: [docs/VERIFICATION_REPORT.md](docs/VERIFICATION_REPORT.md).
* Each component has a readiness label: ✅ tested, no setup · 🟡 logic tested, part needs a device · 🔌 needs a backend/keys.
* No secrets in the repo. AI keys stay on a server (`backend_snippets/ai_proxy_fastapi`, `supabase/functions/ai-complete`); `--dart-define` keys are for local demos only.

## Structure

```
lib/
  01_design_system/       tokens · palette · typography · AppTheme.build · theme-mode controller
  02_ui_elements/         buttons · chips · inputs · cards · charts (bar, line, donut, sparkline, heatmap) · gauges · animations · MarkdownView
  03_feedback/            snackbars · Loading/Empty/ErrorView · AsyncValueView · offline/pending banners · loading overlay
  04_dialogs_and_sheets/  confirm/alert/prompt dialogs · picker sheet · bottom sheet
  05_forms/               validators + DateRules · DynamicForm (JSON forms, date/time fields) · booking time slots · calendar/date field
  06_screen_templates/    onboarding · auth · OTP · dashboard · CRUD list + search/filter · list/detail · agenda · analytics · profile · settings
  07_navigation/          TabShell · SessionGate · route guard · role-based access · deep links · per-user scope
  08_state_management/    ActionController · CrudController · ListQuery · pagination · countdown · debouncer
  09_persistence/         Repository<T> (in-memory, prefs, SQLite) · PrefsStore · favourites · offline queue · JSON cache
  10_backend/             ApiClient · TokenAuthService (REST/JWT) · RestRepository · AppException · Supabase (auth, repo, storage, realtime, functions)
  11_utilities/           dates · numbers · geo · markdown · streaks · SM-2 · collections · logger
  12_common_features/     media picker · OCR · QR · location · maps · reminders · permissions · sharing · CSV/JSON/PDF export
  13_smart_features/      rule-based: matching · recommendations · priority/risk scoring · trends · predictions · insights · automation · scheduling · gamification · voice commands · offline-first sync · realtime CRDT
  14_ai/                  provider-agnostic AI client · Gemini/OpenAI-compatible/Anthropic/proxy clients · JSON output · assistant features · chat · embeddings · text to speech
backend_snippets/ai_proxy_fastapi/  FastAPI AI proxy (server-held key) + tests
supabase/functions/ai-complete/     Supabase Edge Function AI proxy + Deno tests
templates/starter/        the app tool/create_app.dart generates (3 tabs, persisted CRUD, dashboard, settings, tests)
tool/                     create_app.dart · add_component.dart · build_catalog.py (+ catalog/ data) · check_docs.py · module_graph.py
example/                  runnable gallery of components + 3 mini-apps
test/                     mirrors lib/
```

## Using it

**Generate a self-contained app.** This repo is a source of code, not a dependency: the generator copies only the selected blocks (plus the toolkit files they import, their tests and packages) into the app's `lib/toolkit/` and rewrites imports, so the app builds with this folder deleted:
```bash
dart run tool/create_app.dart my_app --dir .. --title "My App" --with time_slot_picker,14_ai
dart run tool/add_component.dart --app ../my_app favorites qr_code   # copy more later
```
(`example/` depends on the toolkit by path only because it is the toolkit's own showcase — competition apps never do.)

## Commands

```bash
flutter analyze
flutter test
deno test supabase/functions/ai-complete/
python -m pytest backend_snippets/ai_proxy_fastapi
python tool/build_catalog.py        # regenerate CATALOG.md, COMPONENT_INDEX.json, docs/CATALOG_DETAILED.md (and verify)
python tool/check_docs.py           # every path/type mentioned in the docs exists
```
`example/` has its own tests (`flutter test` inside it). Tests use in-memory SQLite (`sqflite_common_ffi`), `fake_async`, `MockClient` and fakes — nothing touches the network or a paid API.

## Bugs fixed while extracting

These were found by the tests written for the toolkit. The fixes live only here; the source apps are unchanged.

| Component | Problem in the source | Fix |
|---|---|---|
| `SpinWheel` (Cookly roulette) | Every spin after the first stopped on a different slice from the one reported | End angle computed from the resting angle; 50-spin test |
| Debounced search (TaskFlow) | `build()` returned the raw query, so nothing was debounced | Return the previous value until the timer fires; test |
| `SessionGate` (Couple) | A failed profile check at launch left the app on the splash screen until the next auth event | `SessionCheckFailed` state with retry; test |
| `scaleQuantity` (Cookly) | `"1/0 cup"` became `"2/0 cup"` | Malformed fractions returned unchanged; test |
| Reminder ids (Couple) | Derived from `String.hashCode`, which is not guaranteed stable between runs | FNV-1a hash that is also exact on the web |
| `AuthService.deleteAccount` (Couple variant) | Signed the user out even when deletion failed | Stays signed in and throws |
| `AppException` (Cookly) | Imported `dart:io`, which breaks web builds | Connection errors recognised by text |

Found by the phase-2 tests, in new code:

| Component | Problem | Fix |
|---|---|---|
| `Repository.watchAll` | A write made right after `listen` was missed, because changes were subscribed only after the first load | Subscribe immediately; drop a stale initial load |
| `SettingsChoice` | Choosing a value crashed: `(String) => void` is not a subtype of `(dynamic) => void` | Picker logic moved into the generic item (`choose()`) |
| `OfflineFirstRepository.sync` | A sync requested while an offline check was running returned that run's stale "skipped" result | Overlapping calls queue one follow-up run |
| Icon font | `CupertinoIcons` were used in 02, 04 and 05 without depending on `cupertino_icons`, so they rendered as empty boxes in apps without it (found by the web build) | Added `cupertino_icons` to the toolkit's dependencies |
| `Repository<T>` coupling | The interface file also held the SQLite implementation, so anything using the interface pulled in sqflite (not available on the web) | Split into `repository.dart` (no dependencies) and `sqflite_repository.dart` |
| Unused dependencies | `path`, `cross_file` and `path_provider` were declared but never imported | Removed |
| Android builds | `flutter_local_notifications` requires core library desugaring; the APK build failed without it | Example configured; `create_app.dart` adds it automatically |
| Docs vs code | The forms README said single-choice fields render as chips (they are dropdowns); showcase cards passed `delta: 12` (shows +1200%) instead of `0.12` | Fixed; `tool/check_docs.py` and `tool/build_catalog.py` now verify docs against code |
| `Matcher`, `Badge` | Names clashed with `package:matcher` (exported by `flutter_test`) and Material's `Badge` | Renamed `SmartMatcher` and `AchievementBadge` |

Found in the round-3 audit:

| Component | Problem | Fix |
|---|---|---|
| `PrefsRepository` | Two saves at startup both loaded the empty list; the second write dropped the first item | Shared first load, serialised writes; regression test |
| `TokenAuthService` (new) | Refresh request re-entered `accessToken()` for its own header; injected clock ignored for `expires_in` | Refresh runs in a marked zone without the expired token; parser uses the service clock |
| AI layer | Hard-wired to Supabase; text-only; invalid JSON just failed | Provider-agnostic `AiTextClient`, real HTTP providers + proxy, history/images, JSON repair round |
| `DynamicForm` | An exception in `onSubmit` escaped to the zone; no time field | Error shown above the button, `submit()` returns false; `TimeFieldSpec`, date validators |
| `ApiClient` / `AppException` | `ApiException` was not translated (generic message); FastAPI `detail` lists not read | Translator registered; `"field: msg"` from 422 details; `postForm`, `onUnauthorized` |
| `EdgeFunctionClient`, `SupabaseRepository` | No timeouts — a hung request spun forever | 60 s / 15 s timeouts |
| `VoiceInputButton`, `CrudController.reload` | `setState`/state set after dispose | `mounted` / `ref.mounted` checks |
| `AuthService` nonce | Alphabet missing a letter | Fixed |
| `ai-complete` function | Ignored chat history and images; returned "thought" parts | Accepts and validates both; skips thoughts |
| `create_app.dart` | Newer Flutter adds `build/**` to `analysis_options.yaml`; the rewrite left invalid YAML in generated apps | Line-based rewrite that keeps other excludes |
| Catalog #104 example | `nearestPlaces(…, from: here)` — `from` is positional | Fixed |
| `LocalHashEmbedding` | 31-bit hash + stop-words caused false matches | 32-bit FNV, stop-words, 2048 buckets |

## Conventions

* **Riverpod 3:** `Notifier`/`AsyncNotifier` only; never set `state` in `build()`; check `ref.mounted` after `await` (widgets: `mounted`).
* **Errors:** repositories/clients throw; UI shows `AppException.from(e).message`; raw exception text never reaches the screen (5xx server text is hidden too).
* **I/O behind seams:** clocks, HTTP clients, databases, plugins and AI are constructor arguments or providers with labelled fakes.
* **Accessibility:** semantic labels on custom controls, live regions for loading/errors, reduce-motion respected, chart summaries.
* **Honest intelligence:** rule-based features are labelled as such; AI output is validated, labelled and has a fallback; demo mode says so.
