"""Application entry point for the FastAPI sample."""

from fastapi import FastAPI

app = FastAPI(title="FastAPI Agent Workflow Starter")


@app.get("/health", tags=["health"])
def health() -> dict[str, str]:
    """Return a small liveness response."""
    return {"status": "ok"}


@app.get("/sample", tags=["sample"])
def sample() -> dict[str, str]:
    """Return the sample response."""
    return {"message": "sample"}
