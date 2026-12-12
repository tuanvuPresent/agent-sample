"""Application entry point for the FastAPI sample."""

from fastapi import FastAPI

from app.schemas import PingResponse

app = FastAPI(title="FastAPI Agent Workflow Starter")


@app.get("/health", tags=["health"])
def health() -> dict[str, str]:
    """Return a small liveness response."""
    return {"status": "ok"}


@app.get("/ping", tags=["health"], response_model=PingResponse)
def ping() -> PingResponse:
    """Return a pong response."""
    return PingResponse(status=True, msg="pong")
