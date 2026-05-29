# heimdall-agent

The heimdall monitor agent — pure Mojo. Reads process state from `/proc/[pid]/*`
and TCP connections from `/proc/net/tcp`, SIMD-scans collected command lines
against a watchlist (baldr `CpuQueue`), assembles a JSON report, and POSTs it to
the collector (`mojo-http-client`).

## Run
```bash
pixi run build
# dry run (prints the JSON report from this host):
./build/heimdall-agent
# send to a collector:
HEIMDALL_COLLECTOR_IP=192.0.2.20 HEIMDALL_COLLECTOR_PORT=8000 ./build/heimdall-agent
```

## Report shape
`{ host_id, ts, processes[{pid,ppid,uid,comm,cmdline,rss_kb,state}],
   connections[{proto,laddr,lport,raddr,rport,state}], hits[{pattern,severity,matched}] }`

## Modules
| module | responsibility |
|---|---|
| `proc` | enumerate PIDs, parse stat/cmdline/status → ProcessRecord |
| `net` | parse /proc/net/tcp hex → ConnRecord |
| `watchlist` | SIMD substring scan (baldr CpuQueue) → WatchHit |
| `agent` | host_id, epoch ts, JSON report assembly, POST |

## Tests
```bash
pixi run test-net         # hex/state parse + table  (12/12)
pixi run test-proc        # stat parse + pid enum    (11/11)
pixi run test-watchlist   # SIMD watchlist           (5/5)
```

## Validation
| suite | result |
|---|---|
| net | 12/12 |
| proc | 11/11 |
| watchlist | 5/5 |
| dry-run vs real /proc | emits host_id + processes/connections/hits JSON |

## Limits (v0)
- `fd_count` and socket-inode→pid mapping deferred (connection `pid` is 0).
- TCP only (tcp6/udp not yet parsed).
- Watchlist scans command lines; remote-IP/path watch kinds are future.
- Depends on baldr + mojo-http-client via `-I` paths (see pixi.toml).

`failures.jsonl`: Mojo 1.0.0b2 gotchas found while building (corpus).
