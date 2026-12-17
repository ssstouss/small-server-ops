import sys
from pathlib import Path

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient
from flask import Flask
from flask_sqlalchemy import SQLAlchemy
from sqlalchemy import Column, Integer, create_engine
from sqlalchemy.orm import declarative_base, sessionmaker
from sqlalchemy.pool import StaticPool

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "health"))
from fastapi_health import add_health_route  # noqa: E402
from flask_health import health_blueprint  # noqa: E402

Base = declarative_base()


class Item(Base):
    __tablename__ = "items"
    id = Column(Integer, primary_key=True)
    status = Column(Integer)


def fastapi_app(broken: bool = False):
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    Base.metadata.create_all(engine)
    Session = sessionmaker(bind=engine)
    with Session() as s:
        s.add_all([Item(status=1), Item(status=1), Item(status=3)])
        s.commit()
    if broken:
        engine.dispose()
        Base.metadata.drop_all(engine)

    def get_db():
        db = Session()
        try:
            yield db
        finally:
            db.close()

    app = FastAPI()
    add_health_route(app, get_db, lambda db: db.query(Item).filter(Item.status == 1).count(), "items_for_sale")
    return TestClient(app)


def test_fastapi_ok():
    r = fastapi_app().get("/healthz")
    assert r.status_code == 200
    assert r.json() == {"status": "ok", "db": True, "items_for_sale": 2}


def test_fastapi_db_failure_is_503_without_details():
    r = fastapi_app(broken=True).get("/healthz")
    assert r.status_code == 503
    assert r.json() == {"status": "error", "db": False}


@pytest.fixture
def flask_client():
    app = Flask(__name__)
    app.config["SQLALCHEMY_DATABASE_URI"] = "sqlite://"
    db = SQLAlchemy(app)

    class Product(db.Model):
        id = db.Column(db.Integer, primary_key=True)
        status = db.Column(db.Integer)

    with app.app_context():
        db.create_all()
        db.session.add_all([Product(status=1), Product(status=0)])
        db.session.commit()

    state = {"fail": False}

    def count():
        if state["fail"]:
            raise RuntimeError("connection refused")
        return Product.query.filter_by(status=1).count()

    app.register_blueprint(health_blueprint(db, count, "items_for_sale"))
    return app.test_client(), state


def test_flask_ok(flask_client):
    client, _ = flask_client
    r = client.get("/healthz")
    assert r.status_code == 200
    assert r.get_json() == {"status": "ok", "db": True, "items_for_sale": 1}


def test_flask_failure(flask_client):
    client, state = flask_client
    state["fail"] = True
    r = client.get("/healthz")
    assert r.status_code == 503
    assert "connection refused" not in r.get_data(as_text=True)
