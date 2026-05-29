"""heimdall-collector — baldr HTTP server. Routes:
  POST /report             ingest an agent report into SQLite
  GET  /                   HTML page shell (SPA root)
  GET  /fleet              fleet summary fragment
  GET  /host/<id>          per-host detail fragment
  GET  /host/<id>/procs    process table fragment (?q=&sort=)
  GET  /host/<id>/hits     hits table fragment (?severity=)
  GET  /static/*           static files (JS, CSS, …)
  GET  /api/hosts          JSON list of host_ids
  GET  /api/host/<n>       JSON {name, ip} from the audit inventory

Env: HEIMDALL_DB (default /tmp/heimdall.db), HEIMDALL_HOST (0.0.0.0),
HEIMDALL_PORT (8000), HEIMDALL_STATIC (dir holding static assets; default 'static')."""

from std.os.env import getenv
from std.pathlib import Path
from baldr.app import App, DispatchHandler
from baldr.request import Request
from baldr.response import Response, Header
from baldr.json import JsonValue, dumps
from sqlite import Db

from schema import init_schema
from ingest import ingest_report
from inventory import inv_lookup_ip
from views import render_page, render_fleet, render_host_detail, render_proc_table, render_hits_table


@fieldwise_init
struct CollectorApp(DispatchHandler, Movable):
    var db: Db
    var static_dir: String

    def _api_hosts(mut self) raises -> Response:
        var arr = JsonValue.from_array(List[JsonValue]())
        var s = self.db.prepare(String("SELECT host_id FROM hosts ORDER BY host_id;"))
        while s.step():
            arr.array_push(JsonValue.from_string(s.col_text(0)))
        s.finalize()
        return Response.json(arr^, 200)

    def _api_host(mut self, path: String) raises -> Response:
        var prefix = String("/api/host/")
        var name = String(path[byte=prefix.byte_length():path.byte_length()])
        var ip = inv_lookup_ip(self.db, name)
        var o = JsonValue.from_object()
        o.set(String("name"), JsonValue.from_string(name))
        o.set(String("ip"), JsonValue.from_string(ip))
        return Response.json(o^, 200)

    def _qparam(self, path: String, name: String) -> String:
        """Extract a single query-param value from '/x?q=foo&sort=rss'."""
        var qpos = path.find(String("?"))
        if qpos < 0:
            return String("")
        var qs = String(path[byte=qpos+1:path.byte_length()])
        var parts = qs.split(String("&"))
        for p in parts:
            var ps = String(p)
            var eq = ps.find(String("="))
            if eq > 0 and String(ps[byte=0:eq]) == name:
                return String(ps[byte=eq+1:ps.byte_length()])
        return String("")

    def _host_route(mut self, req: Request) raises -> Response:
        # /host/<id> | /host/<id>/procs?... | /host/<id>/hits?...
        var path = req.path
        var qpos = path.find(String("?"))
        var base: String
        if qpos >= 0:
            base = String(path[byte=0:qpos])
        else:
            base = path
        var rest = String(base[byte=6:base.byte_length()])  # strip '/host/'
        var slash = rest.find(String("/"))
        if slash < 0:
            return Response.html(render_host_detail(self.db, rest))
        var hid = String(rest[byte=0:slash])
        var sub = String(rest[byte=slash+1:rest.byte_length()])
        if sub == "procs":
            return Response.html(render_proc_table(self.db, hid, self._qparam(path, String("q")), self._qparam(path, String("sort"))))
        if sub == "hits":
            return Response.html(render_hits_table(self.db, hid, self._qparam(path, String("severity"))))
        return Response.html(render_host_detail(self.db, hid))

    def _static_route(self, path: String) raises -> Response:
        var name = String(path[byte=8:path.byte_length()])  # strip '/static/'
        if name.find(String("..")) >= 0:
            return Response.text(String("403\n"), 403)
        var ct = String("application/octet-stream")
        if name.find(String(".css")) >= 0:
            ct = String("text/css; charset=utf-8")
        elif name.find(String(".js")) >= 0:
            ct = String("application/javascript; charset=utf-8")
        try:
            var content = Path(self.static_dir + "/" + name).read_text()
            var b = content.as_bytes()
            var body = List[UInt8](capacity=len(b))
            for i in range(len(b)):
                body.append(b[i])
            var hdrs = List[Header]()
            hdrs.append(Header(String("Content-Type"), ct))
            return Response(200, body^, hdrs^)
        except:
            return Response.text(String("404 ") + name + "\n", 404)

    def __call__(mut self, req: Request) raises -> Response:
        if req.method == "POST" and req.path == "/report":
            var n = ingest_report(self.db, req.body)
            var o = JsonValue.from_object()
            o.set(String("ok"), JsonValue.from_bool(True))
            o.set(String("processes"), JsonValue.from_int(n))
            return Response.json(o^, 200)
        if req.method == "GET" and req.path == "/":
            return Response.html(render_page(self.db))
        if req.method == "GET" and req.path == "/fleet":
            return Response.html(render_fleet(self.db))
        if req.method == "GET" and req.path.find(String("/host/")) == 0:
            return self._host_route(req)
        if req.method == "GET" and req.path.find(String("/static/")) == 0:
            return self._static_route(req.path)
        if req.method == "GET" and req.path == "/api/hosts":
            return self._api_hosts()
        if req.method == "GET" and req.path.find(String("/api/host/")) == 0:
            return self._api_host(req.path)
        return Response.text(String("404 not found\n"), 404)


def main() raises:
    var dbpath = getenv("HEIMDALL_DB")
    if dbpath.byte_length() == 0:
        dbpath = String("/tmp/heimdall.db")
    var host = getenv("HEIMDALL_HOST")
    if host.byte_length() == 0:
        host = String("0.0.0.0")
    var port_s = getenv("HEIMDALL_PORT")
    var port = 8000
    if port_s.byte_length() > 0:
        port = atol(port_s)
    var static_dir = getenv("HEIMDALL_STATIC")
    if static_dir.byte_length() == 0:
        static_dir = String("static")

    var db = Db(dbpath)
    init_schema(db)
    print("[heimdall-collector] db", dbpath, "static", static_dir, "listening", host, port)
    var app = App()
    var st = CollectorApp(db^, static_dir)
    app.run(st^, host=host, port=port)
