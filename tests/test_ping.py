from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


class TestPing:
    def test_ping_returns_pong(self) -> None:
        response = client.get("/ping")

        assert response.status_code == 200
        assert response.json() == {"status": True, "msg": "pong"}

    def test_ping_openapi_response_schema(self) -> None:
        schema = client.get("/openapi.json").json()
        response_schema = schema["paths"]["/ping"]["get"]["responses"]["200"]["content"]["application/json"]["schema"]

        assert response_schema["$ref"].endswith("/PingResponse")
        ping_response = schema["components"]["schemas"]["PingResponse"]
        assert ping_response["properties"]["status"]["type"] == "boolean"
        assert ping_response["properties"]["msg"]["type"] == "string"

    def test_ping_response_model_is_in_common_response_module(self) -> None:
        ping_route = next(route for route in app.routes if getattr(route, "path", None) == "/ping")

        assert ping_route.response_model.__module__ == "app.schemas.common_response"
