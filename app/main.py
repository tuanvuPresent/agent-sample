"""Application entry point for the FastAPI sample."""

from fastapi import FastAPI
from pydantic import BaseModel

app = FastAPI(title="FastAPI Agent Workflow Starter")


class PingResponse(BaseModel):
    status: bool
    msg: str


@app.get("/health", tags=["health"])
def health() -> dict[str, str]:
    """Return a small liveness response."""
    return {"status": "ok"}


@app.get("/ping", tags=["health"], response_model=PingResponse)
def ping() -> PingResponse:
    """Return a pong response."""
    return PingResponse(status=True, msg="pong")
