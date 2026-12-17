# small-server-ops

How I run four web apps on one small VPS without a platform team: deploys, health checks,
uptime alerts, backups before manual changes, and the incidents that shaped each of them.

The write-up: [Four apps, one server](https://ssstouss.com/notes/one-server)

## The box

One 2-vCPU, 4 GB VM running Ubuntu 24.04, with Cloudflare in front of every site.

| Process | What it is | Bound to | Limit |
|---|---|---|---|
| nginx | TLS and routing by host name, static files | :80, :443 | — |
| NewEd | FastAPI (uvicorn), online courses | 127.0.0.1 | — |
| NewEd worker | Celery, content generation | — | 550 MB, 1 task at a time |
| Garments Parliament | Flask (gunicorn), a resale shop | unix socket | — |
| Parliament worker | Celery, catalog imports and stock checks | — | 550 MB, 1 task at a time |
| two small apps | FastAPI and Flask | 127.0.0.1 | — |
| PostgreSQL 16 | one cluster, one database per app | 127.0.0.1 | — |
| Redis, RabbitMQ | cache and job broker | 127.0.0.1 | — |

Only nginx and SSH are reachable from outside. Each app has its own directory, virtualenv,
`.env` and systemd unit, and the database-backed apps each have their own database.

## What is in here

| Path | What |
|---|---|
| [`deploy/deploy.yml`](deploy/deploy.yml) | Push-to-deploy: tests, rsync with explicit excludes, restart, then poll the public `/healthz` |
| [`monitoring/uptime.yml`](monitoring/uptime.yml) | Scheduled outside-in probe of every site. Opens one GitHub issue on failure and closes it on recovery. Only the built-in token |
| [`health/`](health/) | `/healthz` for FastAPI and Flask: the database must answer, and the body includes one count that exposes silent data loss |
| [`scripts/backup-tables.sh`](scripts/backup-tables.sh) | Snapshot the tables you are about to change. Checks free disk and that the dump reads back |
| [`scripts/host-report.sh`](scripts/host-report.sh) | Disk, memory, service states and restart counts, local health, all on one screen |
| [`systemd/`](systemd/), [`nginx/`](nginx/) | The unit and server-block patterns used for every app |
| [`docs/incidents.md`](docs/incidents.md) | Five incidents: cause, fix and the guard added |
| [`docs/runbook.md`](docs/runbook.md) | Deploy, roll back, change data by hand, and what to check when something is down |

## Principles that came out of the incidents

- **An error from another system is "unknown", not "no".** A supplier's `403` once marked
  a whole catalog as sold.
- **Health means data, not just a process.** An empty catalog with a healthy database returns 200
  everywhere, so `/healthz` also reports the number of items for sale.
- **Nothing waits on decoration.** A missing animation file once stopped students from finishing
  lessons.
- **Back up the tables, then dry-run, then apply.** Never restore a snapshot to undo code.
- **Rename what changes.** A CDN served a fixed file in its broken version for hours.

## Tests

```bash
pip install -r requirements-dev.txt
pytest                         # health endpoints against SQLite, both frameworks
shellcheck scripts/*.sh
```

CI also lints every workflow file with actionlint.

MIT licensed.
