"""Health endpoint for a FastAPI app.

`/healthz` answers 200 only when the process is serving *and* the database
answers a query. It also returns one number that would show a silent data
problem (here: how many items are visible to users). An empty catalog with a
healthy database is the failure a plain "is it up" check misses.

Keep it cheap, unauthenticated and free of anything sensitive: it is polled
from outside every few minutes.
"""

from collections.abc import Callable, Iterator

from fastapi import Depends, FastAPI
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.orm import Session


def add_health_route(
    app: FastAPI,
    get_db: Callable[[], Iterator[Session]],
    visible_count: Callable[[Session], int],
    field: str = "visible_items",
) -> None:
    @app.get("/healthz", include_in_schema=False)
    def healthz(db: Session = Depends(get_db)):
        try:
            db.execute(text("SELECT 1"))
            count = visible_count(db)
        except Exception:
            # No error text in the body: this endpoint is public.
            return JSONResponse({"status": "error", "db": False}, status_code=503)
        return {"status": "ok", "db": True, field: count}
