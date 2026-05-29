# heimdall-collector

The heimdall collector — pure-Mojo baldr HTTP server. Receives agent reports at
`POST /report`, persists them to SQLite (`mojo-sqlite`), serves a read-only HTML
dashboard at `GET /`, and exposes the SQLite store as a queryable network-audit
inventory. Closes the system: **agent → collector → SQLite → dashboard**.

## Run
```bash
pixi run build
HEIMDALL_DB=/var/lib/heimdall.db HEIMDALL_PORT=8000 ./build/heimdall-collector
```

## Dashboard (HTMX + Tailwind v4)
`GET /` serves a Tailwind-styled fleet grid; click a host card to drill into its
processes (live search + sort), listening sockets, and watchlist hits. HTMX polls
fragments in place (no full reload). CSS is built with `pixi run css` (Tailwind v4
JIT scanning src/*.mojo) into the committed `static/app.css`; the running server
needs no node/Tailwind.

Routes: `/`, `/fleet`, `/host/<id>`, `/host/<id>/procs?q=&sort=`,
`/host/<id>/hits?severity=`, `/static/<file>`, plus `POST /report`, `/api/*`.

Tests: `pixi run test-schema|test-ingest|test-inventory|test-views`.

## Routes
| route | purpose |
|---|---|
| `POST /report` | ingest an agent report → SQLite; returns `{ok, processes}` |
| `GET /` | HTML fleet dashboard (Tailwind + HTMX, no full reload) |
| `GET /fleet` | HTMX fragment: host card grid |
| `GET /host/<id>` | Host detail page (procs, sockets, watchlist hits) |
| `GET /host/<id>/procs?q=&sort=` | HTMX fragment: filtered/sorted process table |
| `GET /host/<id>/hits?severity=` | HTMX fragment: watchlist hits |
| `GET /static/<file>` | Static assets (app.css, htmx.min.js) |
| `GET /api/hosts` | JSON array of host_ids |
| `GET /api/host/<name>` | JSON `{name, ip}` from the audit inventory |

## Schema
`hosts`, `process_samples`, `conn_samples`, `watchlist_hits`, `inv_hosts`
(the durable audit/inventory table — the memory-research substrate).

## Tests
```bash
pixi run test-schema      # 3/3
pixi run test-ingest      # 8/8
pixi run test-inventory   # 5/5
pixi run test-views       # 27/27
```

## Validation
| suite | result |
|---|---|
| schema / ingest / inventory / views | 3/3, 8/8, 5/5, 27/27 |
| end-to-end (real agent → collector) | agent POST -> 200, rows persisted, dashboard nonzero |
| research test | `/api/host/host-a` → 192.0.2.10 (verify by ping) |

## Limits (v0)
- inv_interfaces/services/links deferred (research test needs only inv_hosts).
- No inventory write API; seed inv_hosts out-of-band (sqlite3 / migration).
- No auth (LAN/colo-internal trust boundary). Single SQLite file, single process.
- baldr `read_request` uses a single 4096-byte `recv()` call; large agent payloads
  (~314 KB on a busy host) exceed this and get truncated, causing a JSON parse 500.
  Fix: baldr `http.mojo` `read_request` must loop recv() until Content-Length bytes
  are consumed. Small synthetic payloads (tests, curl) work fine.

`failures.jsonl`: Mojo gotchas found while building (corpus).
