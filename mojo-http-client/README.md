# mojo-http-client

Minimal pure-Mojo HTTP/1.1 **client**. Raw libc sockets via FFI
(`external_call`), no external Mojo libraries, no TLS. The client half of the
Light-of-Baldr web stack — companion to `mojo-http`'s server.

```mojo
from client import http_post
var resp = http_post(String("192.0.2.20"), 8000, String("collector"),
                     String("/report"), String('{"host":"host-a"}'))
print(resp.status, resp.body)
```

## API
| function | purpose |
|---|---|
| `http_get(ip, port, host, path)` | GET, returns `HttpResponse(status, body)` |
| `http_post(ip, port, host, path, body)` | POST a JSON body |
| `parse_ipv4` / `make_sockaddr_in` | dotted-quad -> connect sockaddr |
| `build_request` / `parse_status` / `split_body` | request/response codec |

## Run tests
```bash
pixi run test                              # unit tests (22/22)
# integration (needs mojo-http on :8090):
HEIMDALL_IT=1 pixi run test                # 24/24
```

## Validation
| case | result |
|---|---|
| parse_ipv4 / make_sockaddr_in | all checks pass |
| build_request / parse_status / split_body codec | all checks pass |
| GET /health round-trip vs mojo-http | status 200, body has `"status":"ok"` |
| totals | 22/22 unit, 24/24 with integration |

## Limits (v0)
- No TLS, no chunked transfer-encoding, no keep-alive (one request per connect).
- `recv` loops until peer close — relies on `Connection: close`.
- IPv4 only.

`failures.jsonl`: bug->fix atoms found while building (corpus). Empty — the
build hit no compiler failures (every task compiled first try on Mojo 1.0.0b1).
