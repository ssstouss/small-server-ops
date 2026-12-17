"""Health endpoint for a Flask app using Flask-SQLAlchemy. Same contract as fastapi_health."""

from collections.abc import Callable

from flask import Blueprint, jsonify
from sqlalchemy import text


def health_blueprint(db, visible_count: Callable[[], int], field: str = "visible_items") -> Blueprint:
    bp = Blueprint("health", __name__)

    @bp.route("/healthz")
    def healthz():
        try:
            db.session.execute(text("SELECT 1"))
            count = visible_count()
        except Exception:
            db.session.rollback()
            return jsonify(status="error", db=False), 503
        return jsonify(status="ok", db=True, **{field: count})

    return bp
