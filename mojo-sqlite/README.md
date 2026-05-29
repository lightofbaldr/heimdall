# mojo-sqlite

Pure-Mojo FFI binding to **libsqlite3**. `external_call` to the C API, opaque
handles modeled as `Int`, C strings as NUL-terminated `List[UInt8]`. The
persistence half of the Light-of-Baldr stack — what heimdall's collector writes to.

## Critical: AOT link required
libsqlite3 is not auto-linked and the JIT (`mojo run`) cannot resolve its
symbols. Always build ahead-of-time:
```bash
mojo build -Xlinker -lsqlite3 src/sqlite.mojo -o build/sqlite
```
The pixi `test` task already builds-then-runs (it does not use `mojo run`).

## API
```mojo
from sqlite import Db
var db = Db(String("/mnt/data/heimdall.db"))
db.exec(String("CREATE TABLE hosts(id INTEGER PRIMARY KEY, name TEXT);"))
var ins = db.prepare(String("INSERT INTO hosts(name) VALUES(?);"))
ins.bind_text(1, String("host-a")); _ = ins.step(); ins.finalize()
var q = db.prepare(String("SELECT id, name FROM hosts;"))
while q.step():
    print(q.col_int(0), q.col_text(1))
q.finalize(); db.close()
```

| layer | symbols |
|---|---|
| typed | `Db(path)`, `.exec`, `.prepare`, `.last_rowid`, `.close`; `Stmt.bind_text/bind_int/step/col_int/col_text/finalize` |
| low-level FFI | `sqlite_open/exec/prepare/step/bind_text/bind_int64/column_int64/column_text_str/finalize/close/last_insert_rowid` |
| helper | `cbytes(String) -> List[UInt8]` |

## Run tests
```bash
pixi run test     # builds + runs; expect 18/18
```

## Validation
| case | result |
|---|---|
| cbytes / open / close | pass |
| exec (create+insert, bad-sql error) | pass |
| prepare/step/column readback (host-a,host-b) | pass |
| bind_text/bind_int64 round-trip (host-a, 4242) | pass |
| typed Db/Stmt wrapper (alpha, 7) | pass |
| total | 18/18 |

## Limits (v0)
- Handles are raw `Int`; no automatic close on drop (call `.close()`/`.finalize()`).
- Text columns only via `col_text`; BLOB and REAL not wrapped yet.
- Single connection, no connection pool, no thread-safety guarantees.

`failures.jsonl`: Mojo 1.0.0b2 FFI gotchas found while building (corpus).
