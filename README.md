# heimdall

A pure-[Mojo](https://www.modular.com/mojo) host/fleet monitor — an agent that
samples process and network state, a SIMD watchlist that hunts for suspicious
command lines, and a collector that persists to SQLite and serves a live
[HTMX](https://htmx.org) + [Tailwind v4](https://tailwindcss.com) dashboard. No
Python runtime, no Node at runtime — compiled Mojo binaries built on the
[baldr](https://github.com/lightofbaldr/baldr) web stack.

> Built as an exploration of an out-of-distribution stack: Mojo for systems +
> web, libc/libsqlite3 over FFI, HTMX fragments rendered from Mojo, and Tailwind's
> JIT scanning Mojo source for class names.

## The suite

Four small projects, each independently testable:

| project | what it is | depends on |
|---|---|---|
| **mojo-http-client** | Minimal HTTP/1.1 client over libc sockets (FFI). | libc |
| **mojo-sqlite** | FFI binding to libsqlite3 + a typed `Db`/`Stmt` wrapper. | libsqlite3 |
| **heimdall-agent** | Reads `/proc/[pid]/*` + `/proc/net/tcp`, runs a SIMD watchlist scan (baldr `CpuQueue`), POSTs a JSON report. | mojo-http-client, baldr |
| **heimdall-collector** | baldr HTTP server: ingests reports → SQLite, serves the HTMX/Tailwind fleet dashboard. | mojo-sqlite, baldr |

```
agent (/proc, /proc/net) ──SIMD watchlist──▶ JSON ──HTTP POST /report──▶
    collector ──▶ SQLite ──▶ fleet dashboard (HTMX + Tailwind)
```

## Requirements

- [Mojo](https://docs.modular.com/mojo/) 1.0.0b1+ and [pixi](https://pixi.sh)
  (each project pins its toolchain in `pixi.toml`).
- `libsqlite3` (system library) — for `mojo-sqlite` / the collector.
- [baldr](https://github.com/lightofbaldr/baldr) — the pure-Mojo web stack the
  agent and collector build on. The `pixi.toml` build tasks expect baldr cloned
  **adjacent to this suite** (they reference `../../baldr/src`):

  ```
  parent/
  ├── baldr/            # git clone https://github.com/lightofbaldr/baldr
  └── heimdall/         # this repo
      ├── heimdall-agent/
      ├── heimdall-collector/
      ├── mojo-http-client/
      └── mojo-sqlite/
  ```

  If you put baldr elsewhere, adjust the `-I ../../baldr/src` paths in each
  project's `pixi.toml`.
- [bun](https://bun.sh) — **build-time only**, to compile the Tailwind CSS. The
  committed `static/app.css` means the running collector needs no Node/Tailwind.

## Build & run

Each project is a pixi workspace. Typical flow:

```bash
# libraries
cd mojo-sqlite       && pixi run test     # build-then-run tests
cd ../mojo-http-client && pixi run test

# the monitor
cd ../heimdall-agent && pixi run test-net && pixi run test-proc && pixi run test-watchlist
cd ../heimdall-collector && pixi run test-schema && pixi run test-ingest \
                         && pixi run test-inventory && pixi run test-views

# build the dashboard CSS (Tailwind v4 JIT scans src/*.mojo) and the binaries
cd heimdall-collector && pixi run css && pixi run build
cd ../heimdall-agent && pixi run build
```

Run the collector, then point an agent at it:

```bash
HEIMDALL_DB=/var/lib/heimdall.db HEIMDALL_PORT=8000 \
  HEIMDALL_STATIC="$PWD/static" ./heimdall-collector/build/heimdall-collector &

HEIMDALL_COLLECTOR_IP=127.0.0.1 HEIMDALL_COLLECTOR_PORT=8000 \
  ./heimdall-agent/build/heimdall-agent
```

Open `http://localhost:8000/` — a fleet grid of host cards; click one to drill
into its top processes (live search + sort), listening sockets, and watchlist
hits. The dashboard refreshes in place via HTMX (no full-page reload).

## The collector's routes

| route | purpose |
|---|---|
| `POST /report` | ingest an agent report → SQLite (`{ok, processes}`) |
| `GET /` | the dashboard page shell |
| `GET /fleet` | host-cards fragment (HTMX-polled) |
| `GET /host/<id>` | per-host detail fragment |
| `GET /host/<id>/procs?q=&sort=` | filtered/sorted process table fragment |
| `GET /host/<id>/hits?severity=` | filtered hits fragment |
| `GET /static/<file>` | vendored assets (htmx.min.js, app.css) |

Query inputs are safe: `q`/`severity`/`host_id` are bound SQL parameters;
`sort` is whitelisted to known columns.

## Design notes

- **Watchlist engine** — collected command lines are SIMD-scanned (baldr's
  `CpuQueue.find_str`) against patterns like `nc -e`, `/dev/tcp/`, `mimikatz`.
- **Two parallelism axes that compose** — SIMD scans *within* a core, and
  `scan_texts_parallel` fans the per-command-line scans *across* cores via
  `algorithm.parallelize` (one work item per cmdline, race-free private result
  buckets). Each worker thread runs its own SIMD scan. `pixi run bench-watchlist`
  measures it: ~16× over the serial scan on a 128-thread host, identical hits.
- **Latest-snapshot views** — the collector keeps all report history; dashboard
  tables show each host's most recent snapshot (`ts = max(ts)`).
- **Tailwind JIT on Mojo** — `styles/input.css` uses `@source "../src/*.mojo"`,
  so Tailwind scans the Mojo string literals for class names and emits only the
  utilities used. The built `static/app.css` is committed.

## Tests

Tests use a small `Runner` struct and are **built then run** (libsqlite3 needs
ahead-of-time linking, so `mojo build -Xlinker -lsqlite3 ... && ./binary`, not
`mojo run`). See each project's `pixi.toml` for the exact `test*` tasks.

## License

Apache-2.0 · Light of Baldr LLC
