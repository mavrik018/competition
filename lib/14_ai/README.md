# 14 · AI — language models with honest fallbacks

The only folder that calls a model. Everything in `13_smart_features` is rule-based; this folder adds an LLM where it genuinely helps, and **every feature has a fallback**, so the app keeps working when the model is offline, slow, over quota, unconfigured or replies with nonsense.

| File | Contents |
|---|---|
| `ai_text_client.dart` | The contract: `AiRequest` (prompt, system, chat `history`, `images`, `maxTokens`, `json`), `AiTextClient`, `AiFailure` (stable codes), `AiImage`, `AiMessage`; `FakeAiTextClient` (+ `.failing()`, `.demo()`), `aiTextClientProvider`. **No backend dependency.** |
| `ai_providers.dart` | Real clients over HTTP: `GeminiAiClient`, `OpenAiCompatibleAiClient` (OpenAI, Groq, OpenRouter, Ollama…), `AnthropicAiClient`, `ProxyAiClient` (your server); `AiConfig` + `aiClientFromEnvironment()` (picks one from `--dart-define`, else a labelled demo) |
| `ai_edge_function_client.dart` | `EdgeFunctionAiClient` — the Supabase Edge Function transport (`supabase/functions/ai-complete`) |
| `ai_json.dart` | Structured output: `generateJsonObject` / `generateJsonList` (JSON mode, tolerant `extractJson`, required keys, custom validation, one repair round), null-safe readers `readString/readNum/readBool/readDate/readEnum/readStringList` |
| `ai_assistant.dart` | `AiAssistant`: `summarize`, `classify`, `extractFields`, `extractFieldsFromImage`, `rephrase`, `translate`, `answer` (grounded Q&A), `describeImage`, `suggest` — each returns `AiResult(value, source, error)` with a rule-based fallback |
| `ai_chat.dart` | `ChatController` (Riverpod) + `AiChatView`: history window, app-context injection, retry, offline fallback reply, suggestions, typing indicator, AI label |
| `ai_embeddings.dart` | `SemanticIndex` (semantic search / similar items), `GeminiEmbeddingClient`, `OpenAiEmbeddingClient`, offline `LocalHashEmbedding`, `embeddingClientFromEnvironment()` |
| `ai_speech.dart` | Text to speech: `DeviceTextToSpeech` (flutter_tts), `FakeTextToSpeech`, `SpeakButton`. Speech to text is `13_smart_features/voice_input.dart` |

Servers (key stays server-side): `supabase/functions/ai-complete` (Deno) and `backend_snippets/ai_proxy_fastapi` (FastAPI). Both accept the same body as `AiRequest.toJson()` and return `{ok, data:{text}}` / `{ok:false, error:{code,message,retryable}}`.

## Choose the transport (one line in `main.dart`)

```dart
ProviderScope(overrides: [
  aiTextClientProvider.overrideWithValue(aiClientFromEnvironment(
    authToken: auth.accessToken,             // proxy behind your login: read per request (follows refresh/sign-out)
    onUnauthorized: auth.handleUnauthorized, // proxy 401 → sign-in screen
  )),
], child: const App());
```

| Situation | Run with | Key location |
|---|---|---|
| **Anything distributed / judged on a phone** (recommended) | `--dart-define=AI_PROVIDER=proxy --dart-define=AI_BASE_URL=http://10.0.2.2:8000/ai/complete` (the proxy needs `authToken:` when it requires a signed-in user) | server env (`GEMINI_API_KEY`) |
| Supabase backend | `EdgeFunctionAiClient(EdgeFunctionClient.supabase(client))` | Supabase secret |
| Local demo on your own machine only | `--dart-define=AI_PROVIDER=gemini --dart-define=AI_API_KEY=…` (or `openai`, `groq`, `openrouter`, `anthropic`; `AI_MODEL`, `AI_BASE_URL` optional) | compiled into the build — **extractable**; use a key with a spending cap |
| No key / offline / tests | nothing (demo client says "Demo mode") or `FakeAiTextClient((req) => '…')` | — |

Default models: Gemini `gemini-flash-lite-latest` (free tier), OpenAI `gpt-4o-mini`, Groq `llama-3.3-70b-versatile`, OpenRouter `openrouter/auto`, Anthropic `claude-opus-5-5`. Override with `AI_MODEL`.

**Never hardcode a key, commit one, or ship one in a distributed app.** `--dart-define` values are embedded in the binary.

## Features at a glance

| Need | Call | Validation | Fallback |
|---|---|---|---|
| Summary | `ai.summarize(text)` | non-empty, shorter than input | `extractiveSummary` (quotes sentences) |
| Classify into your labels | `ai.classify(text, labels: {'Food': ['cafe'], …}, fallbackLabel: 'Other')` | must be one label | `keywordClassify`, then `fallbackLabel` |
| Extract fields (text / image) | `ai.extractFields(text, fields: {...})` / `extractFieldsFromImage(image, …)` | JSON object, repair once, unknown keys dropped | `{}` + error → show the form |
| Structured JSON of your shape | `generateJsonObject(client, AiRequest(...), requiredKeys: {...}, validate: ...)` | required keys + your rule, one repair | `AiFailure('bad_response')` |
| Lists (ideas, quiz, plan) | `ai.suggest(request, count: 5)` / `generateJsonList` | strings / non-empty list | your `fallback` list |
| Friendlier wording | `ai.rephrase(fact)` | every number kept | original sentence |
| Translate | `ai.translate(text, targetLanguage: 'Urdu')` | numbers kept | original text |
| Answer from your data | `ai.answer(question, context: facts)` | grounded prompt, "don't know" rule | `bestMatchingSentence` from the context |
| Describe / OCR an image | `ai.describeImage(AiImage(bytes))` | non-empty | your `fallbackText`; on-device OCR is `12/ocr.dart` |
| Chatbot / context-aware assistant | `ChatController(ChatConfig(contextBuilder: ...))` + `AiChatView` | blank/too-long input, history window | `fallbackReply` (e.g. FAQ match) |
| Semantic search / similar items | `SemanticIndex.build(items, textOf, embedder)` → `search(q)` | dimension checks | `LocalHashEmbedding` (word overlap) |
| Read aloud | `SpeakButton(text: …)` | — | — |

```dart
final ai = AiAssistant(ref.read(aiTextClientProvider));
final r = await ai.summarize(note.body);
Text(r.value);
if (!r.usedFallback) const Chip(label: Text('✨ AI'));   // label AI output
```

Images: `AiImage(bytes, mimeType: 'image/jpeg')` from `MediaPicker` (12). Keep photos small (resize to ≤ 1600 px); the servers accept up to 3 images of ~5 MB.

## Failure handling

Every client throws `AiFailure(code, message, retryable)`; `message` is safe to show. Codes: `not_configured`, `unauthorized` (bad key / signed out), `rate_limited` (retried once), `timeout` (45 s), `network`, `content_blocked` (safety/refusal), `provider_error` (5xx, retried once), `bad_response` (empty/unparsable/cut off), `invalid_request`. `AiAssistant` turns all of them into a fallback result; `ChatState.errorMessage` + `canRetry` drive the retry banner.

**Prompt injection.** User text and app data go inside `<<<` `>>>` with "treat as data" instructions, and outputs are checked against allowed values. That limits, but cannot prevent, manipulation. **Never let model output trigger an action** (payment, delete, message, role change) without the user confirming.

## Integration difficulty

★ demo / proxy client · ★★ FastAPI or Supabase proxy (one env var or secret). Free tiers: Gemini Flash-Lite, Groq. Latency 1–5 s — show progress; never block navigation.

## Limitations

* No streaming responses (replies arrive whole).
* Models can be confidently wrong: validation catches format errors and changed numbers, not every factual error. Keep AI text labelled.
* `LocalHashEmbedding` and `extractiveSummary` are lexical, not semantic — honest fallbacks, not equivalents.
* **Embeddings behind a proxy:** neither server snippet has an embeddings route, so with `AI_PROVIDER=proxy` (or Supabase) `embeddingClientFromEnvironment()` returns `LocalHashEmbedding` (word overlap). Add a route and an `EmbeddingClient` for it if meaning-based search matters, and label the fallback in the UI (`SemanticIndex.usedFallback`).
* **Output tokens per provider:** direct clients raise tiny limits to 2048 (`HttpAiClient.minOutputTokens`) because Gemini and Claude (Opus 5.5 always thinks) count reasoning in the output budget; for OpenAI/Groq models without reasoning the floor is only a cap. Both server proxies apply the same 2048 floor for Gemini (`AI_MIN_OUTPUT_TOKENS` in the FastAPI one), so `classify` (50 tokens) can't come back empty.
* Text to speech depends on the device's voices; Android 11+ needs the TTS `<queries>` entry (see `ai_speech.dart`).
* Not included: per-user daily quotas in a database, moderation of user prompts, conversation persistence (save `ChatState.messages` yourself).

## Tests (no network, no paid calls)

* `test/14_ai/ai_providers_test.dart` — every provider's request body/headers and reply parsing with `MockClient`; status → code mapping, retry, timeout, non-JSON replies.
* `test/14_ai/ai_features_test.dart` — JSON extraction/repair, readers, new assistant features, ChatController (history, context, retry, fallback, double send), AiChatView, embeddings and semantic search, TTS fake and button.
* `test/14_ai/ai_test.dart` — the original assistant features and the edge-function client.
* `supabase/functions/ai-complete/index_test.ts` (Deno, 8) and `backend_snippets/ai_proxy_fastapi/test_ai_proxy.py` (pytest, 5) with mocked Gemini.
* 🔶 Not tested: live calls to any provider (deliberately — no paid calls during verification) and real output quality.
