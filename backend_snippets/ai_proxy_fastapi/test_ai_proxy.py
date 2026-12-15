"""Run: python -m pytest backend_snippets/ai_proxy_fastapi  (no network, no paid calls).

Gemini is replaced by httpx.MockTransport; nothing leaves the machine.
"""

import httpx
import pytest
from fastapi import FastAPI, Header, HTTPException
from fastapi.testclient import TestClient

import ai_proxy
from ai_proxy import AiRequest, build_ai_router, gemini_body, parse_gemini


def require_user(authorization: str | None = Header(default=None)) -> str:
    if not authorization:
        raise HTTPException(401, "Please sign in first.")
    return authorization.removeprefix("Bearer ")


def make_client(complete, rate=100) -> TestClient:
    app = FastAPI()
    app.include_router(build_ai_router(require_user, complete=complete, rate_per_minute=rate))
    return TestClient(app)


AUTH = {"Authorization": "Bearer user-1"}


def test_happy_path_and_envelope():
    seen = {}

    async def fake(req: AiRequest, _client):
        seen["req"] = req
        return "Hello"

    res = make_client(fake).post("/ai/complete", headers=AUTH, json={"prompt": "Hi", "json": True})
    assert res.status_code == 200
    assert res.json() == {"ok": True, "data": {"text": "Hello"}}
    assert seen["req"].json_ is True


def test_requires_auth_and_validates():
    async def fake(req, _client):
        raise AssertionError("must not be called")

    client = make_client(fake)
    assert client.post("/ai/complete", json={"prompt": "Hi"}).status_code == 401
    bad = client.post("/ai/complete", headers=AUTH, json={"prompt": ""})
    assert bad.status_code == 400
    assert bad.json()["error"]["code"] == "invalid_request"
    image = client.post(
        "/ai/complete",
        headers=AUTH,
        json={"prompt": "x", "images": [{"mimeType": "application/pdf", "data": "AA"}]},
    )
    assert image.status_code == 400
    role = client.post("/ai/complete", headers=AUTH, json={"prompt": "x", "history": [{"role": "system", "text": "x"}]})
    assert role.status_code == 400
    not_json = client.post("/ai/complete", headers=AUTH, content=b"nope")
    assert not_json.status_code == 400


def test_rate_limit_per_user():
    async def fake(req, _client):
        return "ok"

    client = make_client(fake, rate=2)
    codes = [client.post("/ai/complete", headers=AUTH, json={"prompt": "Hi"}).status_code for _ in range(3)]
    assert codes == [200, 200, 429]
    other = client.post("/ai/complete", headers={"Authorization": "Bearer user-2"}, json={"prompt": "Hi"})
    assert other.status_code == 200


def test_gemini_body_and_parse():
    req = AiRequest.model_validate(
        {
            "prompt": "And this?",
            "system": "Be brief",
            "history": [{"role": "user", "text": "Hi"}, {"role": "assistant", "text": "Hello"}],
            "images": [{"mimeType": "image/png", "data": "AAAA"}],
            "maxTokens": 99999,
        }
    )
    body = gemini_body(req)
    assert [c["role"] for c in body["contents"]] == ["user", "model", "user"]
    assert body["contents"][-1]["parts"][0] == {"inlineData": {"mimeType": "image/png", "data": "AAAA"}}
    assert body["generationConfig"] == {"maxOutputTokens": 4096}
    # A tiny limit (classification) is raised so thinking tokens can't starve the answer.
    small = gemini_body(AiRequest.model_validate({"prompt": "Label?", "maxTokens": 50, "json": True}))
    assert small["generationConfig"] == {"maxOutputTokens": 2048, "responseMimeType": "application/json"}
    assert body["systemInstruction"] == {"parts": [{"text": "Be brief"}]}
    assert parse_gemini({"candidates": [{"content": {"parts": [{"text": "t", "thought": True}, {"text": " A "}]}}]}) == "A"
    with pytest.raises(ai_proxy.AiError) as blocked:
        parse_gemini({"promptFeedback": {"blockReason": "SAFETY"}})
    assert blocked.value.code == "content_blocked"


@pytest.mark.anyio
async def test_call_gemini_maps_provider_errors(monkeypatch):
    monkeypatch.setenv("GEMINI_API_KEY", "test-key")
    req = AiRequest.model_validate({"prompt": "Hi"})

    async def run(handler):
        async with httpx.AsyncClient(transport=httpx.MockTransport(handler)) as client:
            return await ai_proxy.call_gemini(req, client)

    def ok(request: httpx.Request):
        assert request.headers["x-goog-api-key"] == "test-key"
        return httpx.Response(200, json={"candidates": [{"content": {"parts": [{"text": "Hi!"}]}}]})

    assert await run(ok) == "Hi!"
    for status, code in [(429, "rate_limited"), (500, "provider_error")]:
        with pytest.raises(ai_proxy.AiError) as e:
            await run(lambda _r, s=status: httpx.Response(s, text="boom"))
        assert e.value.code == code

    def timeout(_r):
        raise httpx.ReadTimeout("slow")

    with pytest.raises(ai_proxy.AiError) as e:
        await run(timeout)
    assert e.value.code == "timeout"

    monkeypatch.delenv("GEMINI_API_KEY")
    with pytest.raises(ai_proxy.AiError) as e:
        await run(ok)
    assert e.value.code == "not_configured"


@pytest.fixture
def anyio_backend():
    return "asyncio"
