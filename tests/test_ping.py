from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_ping_returns_pong() -> None:
    response = client.get("/ping")

    assert response.status_code == 200
    assert response.json() == {"status": True, "msg": "pong"}
