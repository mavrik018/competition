# AI proxy for FastAPI

Server half of `ProxyAiClient` (`lib/14_ai/ai_providers.dart`). Use it when the
backend is FastAPI (not Supabase) and the app must not hold the model key.

| File | Purpose |
|---|---|
| `ai_proxy.py` | `build_ai_router(require_user)` — `POST /ai/complete`, validation, per-user rate limit, Gemini call, error envelope |
| `main.py` | Stand-alone demo (`uvicorn main:app`); its `require_user` accepts any bearer token — **demo only** |
| `test_ai_proxy.py` | 5 tests, Gemini mocked (`python -m pytest`) — no network, no cost |

## Use in an existing FastAPI app

```python
from ai_proxy import build_ai_router
app.include_router(build_ai_router(require_user=get_current_user))  # your auth dependency
```

```bash
export GEMINI_API_KEY=...            # server env only — never in Flutter code
export GEMINI_MODEL=gemini-flash-lite-latest   # optional
export AI_MIN_OUTPUT_TOKENS=2048     # optional floor (see Limits)
```

## Flutter side

```dart
// --dart-define=AI_PROVIDER=proxy --dart-define=AI_BASE_URL=$apiUrl/ai/complete
final ai = aiClientFromEnvironment(
  authToken: auth.accessToken,              // read before every request (refresh/sign-out followed)
  onUnauthorized: auth.handleUnauthorized,  // 401 → sign out
);
// ProviderScope(overrides: [aiTextClientProvider.overrideWithValue(ai)])
```

Contract (same as `supabase/functions/ai-complete`): request
`{prompt, system?, history?, images?, maxTokens?, json?}` →
`{"ok": true, "data": {"text"}}` or `{"ok": false, "error": {"code", "message", "retryable"}}`.

Limits: prompt 12k chars, 40 history turns (last 24 sent), 3 images ≤ ~5 MB,
output 2048–4096 tokens (small `maxTokens` such as classify's 50 are raised to
`AI_MIN_OUTPUT_TOKENS`, because Gemini's thinking counts against the limit and
would otherwise leave an empty answer), 20 requests/min/user (in-memory: one process only).
