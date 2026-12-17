# Incidents

Short write-ups of things that went wrong on the shared server and what changed because of them.
Blameless and specific: what users saw, why it happened, the fix, and the guard that stops a repeat.

---

## 1. A supplier block marked the whole catalog as sold

**App:** Garments Parliament (Flask, Celery) · **Found:** December 2026, by visiting the site

**What users saw.** An empty catalog: every item showed as sold.

**Cause.** A scheduled job checked each item against the supplier's site and treated any
non-200 response as "sold". The supplier started returning `403` to our server. Every check
"succeeded", and every item was marked sold.

**Fix.**
- Only two answers now mean sold: a redirect to the supplier's "item gone" page, or `404`/`410`.
- A `403`, a `5xx` or a timeout means *unknown*, and the item is left as it was.
- Data repair, after a table backup:
  - 1,034 wrongly sold items relisted;
  - 2,185 items restored from an older export, with prices recomputed and the date reset;
  - 3,219 items for sale afterwards.
- Because stock can't be checked automatically while the block lasts, item pages now say
  availability is confirmed after ordering, with a full refund if the piece is gone.

**Guard.** A test of the sold check covers `403`, `5xx`, `404` and the redirect. `/healthz`
reports `items_for_sale`, so a catalog that empties out shows up in the number, not only on the page.

> An error from someone else's server is not an answer. Treat it as "unknown".

---

## 2. A server migration emptied lesson images and answer keys

**App:** NewEd (FastAPI) · **Found:** December 2026, by visiting the site

**What users saw.**
- Lessons with blank backgrounds.
- Some lessons where no answer was accepted.

**Cause.** After a July 2026 server migration:
- 1,899 of 1,902 lessons had no image path.
- Some lessons kept their HTML but lost their separately stored answer key.

**Fix.**
- 159 lesson images and 17 block covers restored from local copies. They are now served from the
  server instead of the external generator they first came from.
- Lessons that still have no image are left out of courses: navigation skips them, and their
  URLs return 404.
- Answer keys rebuilt from the lesson HTML, which still marked the correct options. The rebuilt
  keys matched an old export exactly.

**Guard.** The answer key is derived from the content rather than stored beside it. See
[lesson-tasks](https://github.com/ssstouss/lesson-tasks).

---

## 3. A missing video stopped students from finishing tasks

**App:** NewEd · **Found:** December 2026

**What users saw.** On desktop, the guide character never appeared in tasks, and finishing a
task did nothing.

**Cause.** Desktop used pre-rendered video clips of the character. The files had been renamed,
so every clip returned `404`. Task completion waited for the clip's `ended` event, which never fired.

**Fix.**
- The 3D character is used on every device.
- Progress no longer waits on animation.
- Each clip has a time limit.

**Guard.** Progress and animation are separate modules; the animation side only listens.

---

## 4. A fixed file stayed broken for visitors

**App:** NewEd · **Found:** December 2026, while verifying another fix

**What users saw.** After a deploy that fixed the character's stretched limbs, some visitors
still saw the old behaviour.

**Cause.** The script that loads the model was served at an unversioned URL, and the CDN in
front of the server cached it for hours.

**Fix.** Versioned asset URLs (`webgl.js?v=20261217`, `Panda_actions_v2.glb`).

**Guard.** Static assets that change get a new name or version. Nothing is overwritten in place.

---

## 5. Audit: editor routes open to anyone

**App:** NewEd · **Found:** December 2026, in a route-by-route review

**Problem.** Anyone could call these, without an attack:
- Content-management endpoints: create and reorder lessons, import from CSV, and the builders.
  Some needed no login; others accepted any logged-in user.
- The progress endpoint wrote progress for whatever `user_id` the request body named.
- A profile route set arbitrary attributes on the current user.

**Fix.**
- One `require_admin` dependency on every editor route.
- The CSV import and attribute-setting routes deleted.
- Progress written for the session user only.

Verified with 55 read-only checks against a staged copy using the production database. Those
checks also found that invalid progress requests crashed with a 500, because of a missing
import; they now return 400.

**Guard.** Not automated yet. The checks live in a script that is rerun after routing changes; the next step is moving them into the app's test suite so CI runs them.

---

## Common thread

Incidents 1 to 4 were all found by a person visiting the site, sometimes long after they started. Now there are:

- **`/healthz` on each app.** The database must answer, and the response includes one count
  that would expose silent data loss.
- **An uptime workflow.** It probes every site from outside every 15 minutes, opens a GitHub issue
  on failure, and closes it on recovery. See [`monitoring/uptime.yml`](../monitoring/uptime.yml).
