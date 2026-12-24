# Bugs fixed while extracting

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
