# Dependencies

Flutter ≥ 3.38 / Dart ≥ 3.10 (verified on Flutter 3.47.2, Dart 3.13.2). Versions are in `pubspec.yaml`; do not upgrade them blindly on competition day.

**Copying rule:** `tool/create_app.dart` / `tool/add_component.dart` add only the packages the copied files import. If you copy files by hand, add exactly the packages in the table for those files — nothing else. A folder not listed below needs Flutter only.

## Packages → files that import them

| Package | Used by (lib/…) | Platform setup | Web |
|---|---|---|---|
| `flutter_riverpod` | state everywhere (01 theme mode, 03, 06 crud list, 07, 08, 09 prefs/favourites, 10, 12 providers, 13 voice, 14 chat/speech/client) | — | ✅ |
| `shared_preferences` | 01 theme mode, 09 `prefs_store`, `prefs_repository`, `favorites`, 10 `token_auth` | — | ✅ |
| `http` | 10 `api_client`, 14 `ai_providers`, `ai_embeddings` | Android release: `<uses-permission android:name="android.permission.INTERNET"/>` (debug has it) | ✅ (server needs CORS) |
| `sqflite` | 09 `sqflite_repository`, `offline_queue`, `json_cache` | — | ❌ use `PrefsRepository` / `InMemoryRepository` |
| `supabase_flutter` | 10 `supabase_bootstrap`, `supabase_errors`, `auth_service`, `edge_function_client`, `storage_uploader`, `realtime_presence`, `supabase_repository`; 13 `realtime_collaboration` | `--dart-define=SUPABASE_URL` + `SUPABASE_PUBLISHABLE_KEY` (legacy `SUPABASE_ANON_KEY` also accepted); deep-link redirect for OAuth | ✅ |
| `crypto`, `sign_in_with_apple` | 10 `auth_service` | Apple capability + Services ID | partial |
| `connectivity_plus` | 10 `connectivity` | — | ✅ |
| `purchases_flutter` | 10 `purchases_gateway` | RevenueCat project + store products | ❌ |
| `flutter_local_notifications`, `timezone`, `flutter_timezone` | 12 `reminder_scheduler` | **Android: core library desugaring** (added by `create_app`); Android 13+ / iOS notification permission | ❌ |
| `permission_handler` | 12 `permission_helper` | usage strings per permission | partial |
| `image_picker`, `file_picker` | 12 `media_picker` | iOS `NSCameraUsageDescription`, `NSPhotoLibraryUsageDescription` | ✅ |
| `mobile_scanner`, `pretty_qr_code` | 12 `qr_code` (scan / render) | iOS `NSCameraUsageDescription` | rendering ✅, scanning partial |
| `google_mlkit_text_recognition` | 12 `ocr` | Android minSdk 21+, iOS 15.5+ | ❌ (use AI vision 14 or a server) |
| `geolocator` | 12 `location_service` (also pulled in by `map_view` for `GeoPoint`) | Android `ACCESS_FINE_LOCATION`/`ACCESS_COARSE_LOCATION`; iOS `NSLocationWhenInUseUsageDescription` | ✅ |
| `flutter_map`, `latlong2` | 12 `map_view` | none (OpenStreetMap, no key); set `userAgentPackageName` | ✅ |
| `share_plus` | 12 `share_service` | — | ✅ |
| `pdf` | 12 `data_export` (PDF) | — | ✅ |
| `speech_to_text` | 13 `voice_input` | Android `RECORD_AUDIO` + `<queries>` for `android.speech.RecognitionService`; iOS `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription` | partial |
| `flutter_tts` | 14 `ai_speech` | Android 11+: `<queries><intent><action android:name="android.intent.action.TTS_SERVICE"/></intent></queries>` | ✅ |
| `cupertino_icons` | icons in 02, 04, 05 | — | ✅ |

Dev: `flutter_lints`, `sqflite_common_ffi` (SQLite tests on desktop), `shared_preferences_platform_interface` (in-memory prefs in tests), `fake_async`.

## Dependency-light choices

| Need | Lightest option |
|---|---|
| Storage that works everywhere incl. web | `09/prefs_repository.dart` (shared_preferences) |
| REST backend | `10/api_client.dart` + `rest_repository.dart` + `token_auth.dart` (http + shared_preferences only) |
| AI | `14/ai_text_client.dart` (no deps) + `ai_providers.dart` (http) |
| Charts | `02` charts are pure Flutter (no chart package) |
| Maps | `12/map_view.dart` (flutter_map, no key) |

## Servers (not Flutter)

| Path | Runtime | Needs |
|---|---|---|
| `supabase/functions/ai-complete/` | Deno (Supabase Edge) | `GEMINI_API_KEY` secret; `deno test` for tests |
| `backend_snippets/ai_proxy_fastapi/` | Python 3.10+, `fastapi`, `httpx` (`pytest` for tests) | `GEMINI_API_KEY` env |

## Android build note (this machine)

Gradle on this Windows machine needs `JAVA_TOOL_OPTIONS=-Djdk.net.unixdomain.tmpdir=C:\Users\Administrator\.gradle\uds` set for the build command (Unix-domain socket temp path). Not needed elsewhere.
