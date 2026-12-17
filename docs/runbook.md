# Runbook

## Deploy

Push to `main`. The app's workflow runs its tests, rsyncs to the server, installs dependencies,
restarts the service and polls `/healthz` through the public URL. A red run means the site may be
down: open the run log first.

## Roll back code

```bash
git revert <bad-commit> && git push origin main
```

This redeploys the previous code through the same pipeline. Do **not** restore a database
snapshot to undo a code change: the snapshot also discards every order, signup and edit made
since it was taken.

## Change production data by hand

1. Snapshot exactly the tables you will touch:
   `scripts/backup-tables.sh ~/app <label> <table> ...`
   It refuses to run on a nearly full disk, checks that the dump can be read back, and prints the
   restore command.
2. Run the change as a dry run first: report the counts it *would* change, and compare them
   with what you expect.
3. Apply in one transaction. Read the counts back.
4. Check the page a user would see, not just the table.

## Something is down

```bash
scripts/host-report.sh                       # disk, memory, services, local /healthz
journalctl -u app -n 200 --no-pager          # recent logs for one service
sudo systemctl restart app                   # after reading the logs, not before
```

- **`/healthz` returns 503:** the app is up but the database is not answering. Check
  `systemctl status postgresql` and the free disk space.
- **The site times out but `/healthz` on 127.0.0.1 is fine:** look at nginx, TLS or the CDN.
- **A worker keeps restarting:** check `NRestarts` in the host report; a worker at its `MemoryMax`
  is killed and restarted by systemd. Find the job that grows rather than raising the limit.

## Static files

- `rsync --delete` makes the server match the repo. Files that exist only on the server are
  deleted on the next deploy unless they are excluded or live outside the app directory.
- Give changed assets a new name or a `?v=` query. The CDN keeps the old copy otherwise.
