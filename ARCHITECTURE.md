# Architecture — small on purpose

The recommended architecture for a 4–5 hour competition app is **feature folders + Riverpod providers + repositories behind interfaces**. No use-case classes, no DI container, no code generation, no BLoC: each adds files and explanation time without adding behaviour at this size. (Long-form decision records with alternatives and trade-offs: [docs/ARCHITECTURE_HANDBOOK.md](docs/ARCHITECTURE_HANDBOOK.md).)

## Layers

```
UI (widgets)            lib/features/<feature>/*_screen.dart, toolkit 02–06 widgets
  │ ref.watch / ref.read(...notifier)
State (controllers)     Notifier / AsyncNotifier: CrudController, ActionController, ChatController, your own
  │ calls
Data (interfaces)       Repository<T> · AiTextClient · TokenAuthService · MediaPicker · LocationService …
  │ implemented by
Adapters                PrefsRepository · RestRepository · SupabaseRepository · SqfliteRepository · InMemoryRepository
                        GeminiAiClient · ProxyAiClient · FakeAiTextClient · Device*/Fake* services
External                REST/FastAPI · Supabase · model providers · device plugins
```
Dependencies point down only. Widgets never import `http`, `supabase_flutter` or plugins; they read providers. Implementations are chosen in `main.dart` via `ProviderScope(overrides: …)` — that is the whole "DI".

Rule-based logic (`11_utilities`, `13_smart_features`) is pure Dart with `now`/inputs passed in, so it is unit-tested without Flutter.

## How a new app is organised

```
lib/
  main.dart                    bootstrap: backend/auth/AI choice, ProviderScope overrides
  app.dart                     theme (AppPalette), SessionGate, TabShell / router
  features/
    <entity>/                  one folder per thing the app manages
      <entity>.dart            model: fields, copyWith, toJson/fromJson (with defaults)
      <entity>_providers.dart  Repository<T> provider + CrudController provider (+ derived providers)
      <entity>_screen.dart     list/detail screens (CrudListScreen, DashboardTemplate…)
      <entity>_form.dart       DynamicForm specs or a custom form with Validators
    auth/                      sign-in screen wrapping AuthFormScreen (if auth)
    assistant/                 ChatConfig + AiChatView screen (if AI)
  toolkit/                     copied blocks (generic, reusable) — 01_design_system … 14_ai
test/
  app_test.dart                feature tests with fakes (InMemoryRepository, FakeAiTextClient, MockClient)
  toolkit/                     the toolkit's own tests for the copied files
```
Put a thing in `features/` if it knows your domain words (Appointment, Expense); in `toolkit/` if it would work in any app.

## Data flow for one action

```
tap "Book" → ActionController.run / CrudController.save(item)
  → state updates optimistically → Repository.save → ApiClient.put/post (Bearer token)
  → success: server copy replaces local · failure: rollback + rethrow → SnackBar(AppException.from(e).message)
```

## Folder dependency rules (toolkit)

* 01 design system depends on nothing; 02–06 widgets depend on 01 (and each other sparingly).
* 08 state depends on 09 `Repository`; 09 has no backend imports; 10 backend depends on 09 interfaces.
* 11 utilities and most of 13 are pure Dart; 12 wraps plugins behind interfaces with fakes.
* `10_backend/app_exception.dart` is pure Dart (no packages) and is the one shared error type: failures written for users (`AiFailure`, `EdgeFunctionFailure`, `LocationException`) implement its `UserFacingError`, so copying them also copies this small file.
* 14 AI: `ai_text_client.dart` has no backend dependency (only the pure-Dart `app_exception.dart`); transports (`ai_providers.dart` → http, `ai_edge_function_client.dart` → 10/Supabase) are separate files, so an app without Supabase never imports it.
* Every file can be copied with only the files it imports (`tool/add_component.dart` resolves them).

## Security model

* Secrets never in the app: model keys on a server (FastAPI proxy / Edge Function); Supabase service-role key never in Flutter; `--dart-define` keys only for local demos.
* Authorization is server-side (RLS / endpoint checks); `RoleGate` only hides UI.
* Tokens: `PrefsTokenStore` (plain prefs) for the competition; `flutter_secure_storage` behind `TokenStore` for production.
* User and app data sent to a model is wrapped as data (`<<< >>>`); model output never triggers actions without confirmation.

## What is deliberately not here

Streaming AI responses, push notifications (FCM), payments beyond RevenueCat wrappers, background sync services, localisation files, code generation (freezed/json_serializable), navigation-package lock-in (works with Navigator or go_router).
