"""Application entry point for the FastAPI sample."""

from fastapi import FastAPI

app = FastAPI(title="FastAPI Agent Workflow Starter")


@app.get("/health", tags=["health"])
def health() -> dict[str, str]:
    """Return a small liveness response."""
    return {"status": "ok"}
