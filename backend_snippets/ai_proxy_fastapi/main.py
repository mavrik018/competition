"""Stand-alone demo server for the AI proxy (`uvicorn main:app --reload`).

In a real app, include `build_ai_router(require_user=<your get_current_user>)`
in your existing FastAPI app instead of running this file.
"""

from fastapi import FastAPI, Header, HTTPException

from ai_proxy import build_ai_router


def require_user(authorization: str | None = Header(default=None)) -> str:
    """DEMO ONLY: accepts any bearer token. Replace with your JWT check
    (e.g. the `get_current_user` dependency of your auth module)."""
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(401, {"ok": False, "error": {"code": "unauthorized", "message": "Please sign in first.", "retryable": False}})
    return authorization[7:].strip() or "anonymous"


app = FastAPI(title="AI proxy demo")
app.include_router(build_ai_router(require_user=require_user))
