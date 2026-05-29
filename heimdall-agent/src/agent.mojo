"""heimdall-agent — collect /proc process + network state, SIMD-scan against a
watchlist, assemble a JSON report, and POST it to the collector.

Env config:
  HEIMDALL_COLLECTOR_IP    (if unset -> dry run, prints report instead of POST)
  HEIMDALL_COLLECTOR_PORT  (default 8000)
  HEIMDALL_COLLECTOR_HOST  (default "collector")"""

from std.ffi import external_call
from std.os.env import getenv
from std.pathlib import Path
from baldr.json import JsonValue, dumps
from client import http_post

from proc import enumerate_pids, read_process
from net import parse_tcp_table
from watchlist import WatchPattern, scan_texts_parallel


def now_epoch() -> Int:
    """Wall-clock epoch seconds via libc time(NULL). libc auto-links."""
    return Int(external_call["time", Int, Int](0))


def host_id() -> String:
    """Stable per-machine id: /etc/machine-id, else 'unknown-host'."""
    try:
        var mid = String(Path("/etc/machine-id").read_text().strip())
        if mid.byte_length() > 0:
            return mid
    except:
        pass
    return String("unknown-host")


def default_watchlist() -> List[WatchPattern]:
    var p = List[WatchPattern]()
    p.append(WatchPattern(String("nc -e"), String("high")))
    p.append(WatchPattern(String("/dev/tcp/"), String("high")))
    p.append(WatchPattern(String("mimikatz"), String("high")))
    p.append(WatchPattern(String("base64 -d"), String("medium")))
    return p^


def build_report(hid: String, ts: Int) raises -> String:
    var doc = JsonValue.from_object()
    doc.set(String("host_id"), JsonValue.from_string(hid))
    doc.set(String("ts"), JsonValue.from_int(ts))

    var procs = JsonValue.from_array(List[JsonValue]())
    var cmdlines = List[String]()
    var pids = enumerate_pids()
    for i in range(len(pids)):
        var rec = read_process(pids[i])
        if rec.comm == "":
            continue
        var o = JsonValue.from_object()
        o.set(String("pid"), JsonValue.from_int(rec.pid))
        o.set(String("ppid"), JsonValue.from_int(rec.ppid))
        o.set(String("uid"), JsonValue.from_int(rec.uid))
        o.set(String("comm"), JsonValue.from_string(rec.comm))
        o.set(String("cmdline"), JsonValue.from_string(rec.cmdline))
        o.set(String("rss_kb"), JsonValue.from_int(rec.rss_kb))
        o.set(String("state"), JsonValue.from_string(rec.state))
        procs.array_push(o^)
        if rec.cmdline.byte_length() > 0:
            cmdlines.append(rec.cmdline)
    doc.set(String("processes"), procs^)

    var conns = JsonValue.from_array(List[JsonValue]())
    try:
        var tcp = Path("/proc/net/tcp").read_text()
        var crecs = parse_tcp_table(tcp, String("tcp"))
        for i in range(len(crecs)):
            var c = crecs[i].copy()
            var co = JsonValue.from_object()
            co.set(String("proto"), JsonValue.from_string(c.proto))
            co.set(String("laddr"), JsonValue.from_string(c.laddr))
            co.set(String("lport"), JsonValue.from_int(c.lport))
            co.set(String("raddr"), JsonValue.from_string(c.raddr))
            co.set(String("rport"), JsonValue.from_int(c.rport))
            co.set(String("state"), JsonValue.from_string(c.state))
            conns.array_push(co^)
    except:
        pass
    doc.set(String("connections"), conns^)

    var hitsj = JsonValue.from_array(List[JsonValue]())
    var hits = scan_texts_parallel(default_watchlist(), cmdlines)
    for i in range(len(hits)):
        var h = hits[i].copy()
        var ho = JsonValue.from_object()
        ho.set(String("pattern"), JsonValue.from_string(h.pattern))
        ho.set(String("severity"), JsonValue.from_string(h.severity))
        ho.set(String("matched"), JsonValue.from_string(h.matched))
        hitsj.array_push(ho^)
    doc.set(String("hits"), hitsj^)

    return dumps(doc)


def main() raises:
    var hid = host_id()
    var ts = now_epoch()
    var report = build_report(hid, ts)

    var ip = getenv("HEIMDALL_COLLECTOR_IP")
    if ip.byte_length() == 0:
        print("[heimdall-agent] dry run (set HEIMDALL_COLLECTOR_IP to POST)")
        print(report)
        return

    var port_s = getenv("HEIMDALL_COLLECTOR_PORT")
    var port = 8000
    if port_s.byte_length() > 0:
        port = atol(port_s)
    var chost = getenv("HEIMDALL_COLLECTOR_HOST")
    if chost.byte_length() == 0:
        chost = String("collector")

    var resp = http_post(ip, port, chost, String("/report"), report)
    print("[heimdall-agent] POST /report ->", resp.status)
