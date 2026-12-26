import pytest

from app.main import create_app


@pytest.fixture
def client():
    return create_app().test_client()


def test_health_is_ok(client):
    assert client.get("/health").get_json() == {"status": "ok"}


def test_health_reports_a_broken_release(client, monkeypatch):
    monkeypatch.setenv("FAIL_HEALTH", "true")
    assert client.get("/health").status_code == 503


def test_version_comes_from_the_build(client, monkeypatch):
    monkeypatch.setenv("APP_VERSION", "abc123")
    assert client.get("/version").get_json() == {"version": "abc123"}


def test_added_task_is_listed(client):
    reply = client.post("/tasks", json={"title": "  Ship it  "})
    assert reply.status_code == 201
    assert client.get("/tasks").get_json() == [{"id": 1, "title": "Ship it"}]


@pytest.mark.parametrize("body", [None, {}, [], {"title": " "}, {"title": 5}])
def test_task_without_a_title_is_refused(client, body):
    assert client.post("/tasks", json=body).status_code == 400
