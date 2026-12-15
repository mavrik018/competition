# AGENTS.md — rules for AI coding agents (Gemini, Claude, Codex…)

This repository is a **library of tested Flutter building blocks**, not an app. On competition day you assemble a new app from these blocks. Your job is to **find the right blocks fast, copy them, wire them, and verify** — not to explore or rewrite.

**Priority: REUSE → ADAPT → COMBINE → CREATE ONLY WHEN NECESSARY.**

## Read in this order (stop as soon as you know enough)

1. [QUICK_START.md](QUICK_START.md) — the competition-day procedure (2 minutes).
2. [RECIPES.md](RECIPES.md) — find the recipe closest to the problem (auth, CRUD, booking, expense, chatbot, OCR, QR, maps, roles, offline, Supabase, FastAPI…). It lists the exact files.
3. [CATALOG.md](CATALOG.md) — search it for keywords (`booking`, `chart`, `ocr`, `role`, `chat`…). Machine-readable: [COMPONENT_INDEX.json](COMPONENT_INDEX.json) (fields: `paths`, `keywords`, `dependencies`, `integration`, `readiness`, `related`).
4. [INTEGRATION_GUIDE.md](INTEGRATION_GUIDE.md) — how blocks connect (main.dart bootstrap, providers to override, errors, AI, theming / replacing UI).
5. The folder README (`lib/NN_*/README.md`) and the source file's header comment for the block you use. Headers contain a working example.

Only if needed: [ARCHITECTURE.md](ARCHITECTURE.md), [DEPENDENCIES.md](DEPENDENCIES.md), `docs/CATALOG_DETAILED.md` (full cards), `docs/` (background, interview prep).

## Do NOT read or explore

`.claude/` (old worktrees, ~175 MB of duplicate code), `build/` and example/build, `docs_viewer/`, `server.py`, `OPEN_DOCS.bat`, `nascon_setup/` (unrelated event scripts), `*.lock`, `docs/INVENTORY_AND_PLAN.md`, `docs/INTERVIEW_PREP.md`. Do not grep the whole repo — search `CATALOG.md` / `COMPONENT_INDEX.json` first.

## Hard rules

1. **Reuse before writing.** Before creating any widget, controller, validator, repository, service or AI helper, search the catalog. If a block covers ≥ 70 % of the need, use it and adapt; do not write a parallel version.
2. **Copy, don't depend — and copy only what the problem needs.** This repo is a source of code, not a package. Create the app with `dart run tool/create_app.dart <app> --with <component,...>` and add more later with `dart run tool/add_component.dart --app <app> <folder|file> ...`; both physically copy the named files **plus only the toolkit files they import** into the app's `lib/toolkit/`, rewrite imports to `package:<app>/toolkit/…`, copy their tests and add only their pub packages. The finished app must have **no** path/git dependency, symlink or import pointing at this repo and must build with this repo deleted (`grep -r competition_toolkit <app>/lib <app>/pubspec.yaml` → nothing). Copied files are the app's own code: edit them freely; the toolkit stays unchanged. Don't use `--all` for a competition app (it copies every block).
3. **App code lives in `lib/features/<feature>/`**; generic blocks stay in `lib/toolkit/`. Change a toolkit file only to fix it or add a parameter — keep its public API.
4. **No secrets in code.** Never hardcode or commit API keys, passwords or tokens. Model keys stay on a server (`backend_snippets/ai_proxy_fastapi`, `supabase/functions/ai-complete`) or come from `--dart-define` for a local demo only. Supabase anon key is public by design; the service-role key never goes in the app.
5. **Every async UI state is handled:** loading, empty, error (with retry), success, disabled while submitting. Use `03_feedback` views, `ActionController`/`CrudController`, `AppException.from(e).message` for user text. Never show raw exception text.
6. **Validate every input** with `05_forms/validators.dart` (`Validators`, `DateRules`) and re-check on the server (uniqueness, double booking, permissions).
7. **AI output is labelled and has a fallback.** Use `AiAssistant` / `generateJsonObject` / `ChatController`, never parse model text by hand. Never let model output trigger a destructive action without user confirmation.
8. **Do not upgrade packages or Flutter** on competition day. Add only packages listed in `DEPENDENCIES.md` for the files you copied.
9. **Do not refactor working blocks** for style. Do not add architecture layers (no clean-architecture use-case classes, no DI frameworks, no code generation) — Riverpod providers + repositories are the architecture.
10. **Verify before claiming done:** `flutter analyze` (0 issues) and `flutter test` in the app. Say plainly what was not run (device features, live backend, live AI).

## Conventions in this code

* Riverpod 3: `Notifier` / `AsyncNotifier` only; check `ref.mounted` after `await`; no `state =` in `build()`.
* Widgets check `mounted` after `await` before `setState` / using `context`.
* I/O behind interfaces with fakes (`FakeAiTextClient`, `FakeMediaPicker`, `InMemoryRepository`, `InMemoryTokenStore`…) — use fakes in tests and offline demos, and label them; never present a fake as real.
* Storage: everything reads `Repository<T>`; swap `InMemoryRepository` / `PrefsRepository` / `SqfliteRepository` / `RestRepository` / `SupabaseRepository` in one provider.
* Errors: repositories/clients throw (`ApiException`, `AiFailure`, Postgrest errors); UI shows `AppException.from(e).message`.
* Theme: `AppTheme.build(AppPalette(...), brightness)`; widgets read `Theme.of(context)` and `Gap`/`Insets`/`Radii` tokens — no hardcoded colours.

## Readiness labels (from the catalog)

✅ tested, no setup · 🟡 logic tested, part needs a device · 🔌 needs a backend or keys · 🟡🔌 both. A 🔌 block works only after its setup (listed under **Wire** in the catalog) — tell the user what setup is pending.

## Verification commands (toolkit repo)

```bash
flutter analyze
flutter test
python tool/build_catalog.py --check      # catalog matches code
python tool/check_docs.py                 # docs mention only real files/types
deno test supabase/functions/ai-complete/
python -m pytest backend_snippets/ai_proxy_fastapi
```
After changing a component: update its block in `tool/catalog/*.txt`, run `python tool/build_catalog.py` (regenerates `CATALOG.md`, `COMPONENT_INDEX.json`, `docs/CATALOG_DETAILED.md`).
