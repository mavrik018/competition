<img src="docs/readme/hero.png" width="100%" alt="Flutter competition toolkit: 142 building blocks for shipping an app fast. Shown with screens from the example app.">

# Flutter competition toolkit

142 tested Flutter building blocks for making a good app against the clock. One command generates a new app and copies in only the parts you pick, so the result doesn't depend on this repo.

```bash
dart run tool/create_app.dart my_app --dir .. --title "My App" --with time_slot_picker,14_ai
```

<p>
  <img src="docs/screens/1-gallery.png" width="24%" alt="Example app listing the demos">
  <img src="docs/screens/2-dashboard.png" width="24%" alt="Dashboard demo with stat cards and recent activity">
  <img src="docs/screens/3-charts.png" width="24%" alt="Line, donut and gauge charts">
  <img src="docs/screens/4-spending.png" width="24%" alt="Spending demo with a trend line and breakdown">
</p>

It covers the interface, forms, storage, sign-in, offline sync and AI features, using Flutter 3.47, Riverpod 3 and Material 3. The docs are also written for AI coding assistants, so one can put an app together without reading the whole repo.

**New here?** Start with [QUICK_START.md](QUICK_START.md). **AI agents:** start with [AGENTS.md](AGENTS.md).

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

The bugs found and fixed along the way are listed in [docs/BUGS_FIXED.md](docs/BUGS_FIXED.md).

## Conventions

* **Riverpod 3:** `Notifier`/`AsyncNotifier` only; never set `state` in `build()`; check `ref.mounted` after `await` (widgets: `mounted`).
* **Errors:** repositories/clients throw; UI shows `AppException.from(e).message`; raw exception text never reaches the screen (5xx server text is hidden too).
* **I/O behind seams:** clocks, HTTP clients, databases, plugins and AI are constructor arguments or providers with labelled fakes.
* **Accessibility:** semantic labels on custom controls, live regions for loading/errors, reduce-motion respected, chart summaries.
* **Honest intelligence:** rule-based features are labelled as such; AI output is validated, labelled and has a fallback; demo mode says so.
