import mongomock
import pytest
from pymongo.errors import ConnectionFailure
import app


@pytest.fixture
def client():
    app.jobs = mongomock.MongoClient().printdrill.jobs
    return app.app.test_client()


@pytest.mark.parametrize("pages", [0, 21, True, "3", None, 1.5])
def test_validation(client, pages):
    assert client.post("/jobs", json={"pages": pages}).status_code == 400
    assert app.jobs.count_documents({}) == 0


def test_drain(client):
    for n in [1, 20]:
        assert client.post("/jobs", json={"pages": n}).status_code == 202
    assert "printdrill_queued 2" in client.get("/metrics").text
    assert app.print_one() and app.print_one()
    assert not app.print_one()
    assert client.get("/stats").json == {"queued": 0, "printed": 2}
    assert "Campus print desk" in client.get("/").text


def test_db_failure(client, monkeypatch):
    def fail(*args):
        raise ConnectionFailure()
    monkeypatch.setattr(app.jobs.database, "command", fail)
    assert client.get("/ready").status_code == 503
    assert client.get("/live").status_code == 200
