from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_sample_returns_message() -> None:
    response = client.get("/sample")

    assert response.status_code == 200
    assert response.json() == {"message": "sample"}
