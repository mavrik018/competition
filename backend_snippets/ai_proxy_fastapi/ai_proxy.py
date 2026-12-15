"""AI proxy for a FastAPI backend — the server half of `ProxyAiClient` (lib/14_ai).

The model API key stays on the server (env var); the Flutter app only sends
the signed-in user's token. Same request/response contract as the Supabase
`ai-complete` function, so the Flutter side does not change:

    POST /ai/complete   Authorization: Bearer <user token>
    { "prompt": "...", "system"?: "...",
      "history"?: [{"role": "user"|"assistant", "text": "..."}],
      "images"?: [{"mimeType": "image/jpeg", "data": "<base64>"}],
      "maxTokens"?: 1024, "json"?: false }
    -> 200 {"ok": true, "data": {"text": "..."}}
    -> 4xx/5xx {"ok": false, "error": {"code", "message", "retryable"}}

Wire it into an existing app (reuse YOUR auth dependency):

    from ai_proxy import build_ai_router
    app.include_router(build_ai_router(require_user=get_current_user))

Env: GEMINI_API_KEY (required), GEMINI_MODEL (default gemini-flash-lite-latest),
AI_RATE_PER_MINUTE (default 20 per user).

Only dependencies: fastapi, httpx (both already in a typical FastAPI stack).
"""

from __future__ import annotations

import os
import time
from collections import defaultdict, deque
from typing import Any, Awaitable, Callable, Literal

import httpx
from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field, ValidationError

GEMINI_URL = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
IMAGE_TYPES = {"image/jpeg", "image/png", "image/webp", "image/heic"}
MAX_OUTPUT_TOKENS = 4096
# Gemini's thinking models count their reasoning against maxOutputTokens, so
# a tiny client limit (a 50-token label) could leave no room for the answer.
# Requests are raised to this floor; the model still stops when it is done.
MIN_OUTPUT_TOKENS = int(os.environ.get("AI_MIN_OUTPUT_TOKENS", "2048"))


class Turn(BaseModel):
    role: Literal["user", "assistant"]
    text: str = Field(max_length=8_000)


class Image(BaseModel):
    mimeType: str
    data: str = Field(min_length=1, max_length=7_000_000)  # ≈ 5 MB decoded


class AiRequest(BaseModel):
    prompt: str = Field(min_length=1, max_length=12_000)
    system: str | None = Field(default=None, max_length=4_000)
    history: list[Turn] = Field(default_factory=list, max_length=40)
    images: list[Image] = Field(default_factory=list, max_length=3)
    maxTokens: int = 1024
    json_: bool = Field(default=False, alias="json")


class AiError(Exception):
    def __init__(self, code: str, message: str, status: int, retryable: bool = False):
        super().__init__(message)
        self.code, self.message, self.status, self.retryable = code, message, status, retryable


def envelope_error(e: AiError) -> JSONResponse:
    return JSONResponse(
        {"ok": False, "error": {"code": e.code, "message": e.message, "retryable": e.retryable}},
        status_code=e.status,
    )


def gemini_body(req: AiRequest) -> dict[str, Any]:
    """Gemini generateContent body: history turns, then images + prompt."""
    contents: list[dict[str, Any]] = []
    for turn in req.history[-24:]:
        role = "model" if turn.role == "assistant" else "user"
        if contents and contents[-1]["role"] == role:
            contents[-1]["parts"].append({"text": turn.text})  # keep roles alternating
        else:
            contents.append({"role": role, "parts": [{"text": turn.text}]})
    parts = [{"inlineData": {"mimeType": i.mimeType, "data": i.data}} for i in req.images]
    parts.append({"text": req.prompt})
    if contents and contents[-1]["role"] == "user":
        contents[-1]["parts"].extend(parts)
    else:
        contents.append({"role": "user", "parts": parts})
    tokens = min(MAX_OUTPUT_TOKENS, max(req.maxTokens, MIN_OUTPUT_TOKENS, 1))
    config: dict[str, Any] = {"maxOutputTokens": tokens}
    if req.json_:
        config["responseMimeType"] = "application/json"
    body: dict[str, Any] = {"contents": contents, "generationConfig": config}
    if req.system:
        body["systemInstruction"] = {"parts": [{"text": req.system}]}
    return body


def parse_gemini(data: Any) -> str:
    candidate = (data.get("candidates") or [{}])[0] if isinstance(data, dict) else {}
    if (isinstance(data, dict) and (data.get("promptFeedback") or {}).get("blockReason")) or (
        candidate.get("finishReason") in {"SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST"}
    ):
        raise AiError("content_blocked", "That request can't be answered.", 422)
    parts = (candidate.get("content") or {}).get("parts") or []
    text = "".join(p.get("text", "") for p in parts if not p.get("thought")).strip()
    if not text:
        raise AiError("provider_error", "The AI returned nothing. Try again.", 502, True)
    return text


async def call_gemini(req: AiRequest, client: httpx.AsyncClient) -> str:
    key = os.environ.get("GEMINI_API_KEY")
    if not key:
        raise AiError("not_configured", "This AI feature isn't set up yet.", 500)
    model = os.environ.get("GEMINI_MODEL", "gemini-flash-lite-latest")
    try:
        res = await client.post(
            GEMINI_URL.format(model=model),
            headers={"x-goog-api-key": key},
            json=gemini_body(req),
            timeout=30,
        )
    except httpx.TimeoutException:
        raise AiError("timeout", "The AI took too long.", 504, True)
    except httpx.HTTPError:
        raise AiError("provider_error", "The AI service is unavailable.", 502, True)
    if res.status_code == 429:
        raise AiError("rate_limited", "Too many requests. Try again soon.", 429, True)
    if res.status_code >= 400:
        print("gemini error", res.status_code, res.text[:500])  # server log only
        raise AiError("provider_error", "The AI service is unavailable.", 502, True)
    try:
        return parse_gemini(res.json())
    except ValueError:
        raise AiError("provider_error", "The AI service is unavailable.", 502, True)


class RateLimiter:
    """In-memory sliding window per user (fine for one server process)."""

    def __init__(self, per_minute: int):
        self.per_minute = per_minute
        self.hits: dict[str, deque[float]] = defaultdict(deque)

    def check(self, user: str) -> None:
        now = time.monotonic()
        window = self.hits[user]
        while window and now - window[0] > 60:
            window.popleft()
        if len(window) >= self.per_minute:
            raise AiError("rate_limited", "You're sending messages too fast. Wait a minute.", 429, True)
        window.append(now)


def build_ai_router(
    require_user: Callable[..., Any],
    *,
    complete: Callable[[AiRequest, httpx.AsyncClient], Awaitable[str]] = call_gemini,
    rate_per_minute: int | None = None,
) -> APIRouter:
    """`require_user` is your auth dependency; it must raise 401 for anonymous
    callers and return the user (anything with an id, or a string)."""
    router = APIRouter()
    limiter = RateLimiter(rate_per_minute or int(os.environ.get("AI_RATE_PER_MINUTE", "20")))
    client = httpx.AsyncClient()

    @router.post("/ai/complete")
    async def ai_complete(request: Request, user: Any = Depends(require_user)):
        try:
            try:
                body = AiRequest.model_validate(await request.json())
            except (ValidationError, ValueError) as e:
                first = e.errors()[0] if isinstance(e, ValidationError) else None
                where = ".".join(str(p) for p in first["loc"]) if first else "body"
                raise AiError("invalid_request", f"Invalid {where}.", 400)
            if any(i.mimeType not in IMAGE_TYPES for i in body.images):
                raise AiError("invalid_request", "Unsupported image type.", 400)
            user_id = str(getattr(user, "id", None) or (user.get("id") if isinstance(user, dict) else user))
            limiter.check(user_id)
            text = await complete(body, client)
            return {"ok": True, "data": {"text": text}}
        except AiError as e:
            return envelope_error(e)

    return router
