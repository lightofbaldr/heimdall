"""ingest — parse an agent report JSON and INSERT it into the SQLite store."""

from sqlite import Db
from baldr.json import JsonValue, parse


def _upsert_host(db: Db, host_id: String, ts: Int) raises:
    """Insert the host on first sight; always bump last_seen (SQLite UPSERT)."""
    var s = db.prepare(String(
        "INSERT INTO hosts(host_id, first_seen, last_seen) VALUES(?, ?, ?) "
        "ON CONFLICT(host_id) DO UPDATE SET last_seen=excluded.last_seen;"))
    s.bind_text(1, host_id)
    s.bind_int(2, ts)
    s.bind_int(3, ts)
    _ = s.step()
    s.finalize()


def ingest_report(db: Db, json_str: String) raises -> Int:
    """Parse a report; insert processes, connections, hits; upsert the host.
    Returns the number of process rows inserted."""
    var report = parse(json_str)
    var host_id = report.get(String("host_id")).string_val
    var ts = Int(report.get(String("ts")).number_val)

    _upsert_host(db, host_id, ts)

    var procs = report.get(String("processes"))
    var np = procs.array_len()
    for i in range(np):
        var p = procs.array_at(i)
        var s = db.prepare(String(
            "INSERT INTO process_samples(host_id, ts, pid, ppid, uid, comm, cmdline, rss_kb, state) "
            "VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?);"))
        s.bind_text(1, host_id)
        s.bind_int(2, ts)
        s.bind_int(3, Int(p.get(String("pid")).number_val))
        s.bind_int(4, Int(p.get(String("ppid")).number_val))
        s.bind_int(5, Int(p.get(String("uid")).number_val))
        s.bind_text(6, p.get(String("comm")).string_val)
        s.bind_text(7, p.get(String("cmdline")).string_val)
        s.bind_int(8, Int(p.get(String("rss_kb")).number_val))
        s.bind_text(9, p.get(String("state")).string_val)
        _ = s.step()
        s.finalize()

    var conns = report.get(String("connections"))
    for i in range(conns.array_len()):
        var c = conns.array_at(i)
        var s = db.prepare(String(
            "INSERT INTO conn_samples(host_id, ts, proto, laddr, lport, raddr, rport, state, pid) "
            "VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?);"))
        s.bind_text(1, host_id)
        s.bind_int(2, ts)
        s.bind_text(3, c.get(String("proto")).string_val)
        s.bind_text(4, c.get(String("laddr")).string_val)
        s.bind_int(5, Int(c.get(String("lport")).number_val))
        s.bind_text(6, c.get(String("raddr")).string_val)
        s.bind_int(7, Int(c.get(String("rport")).number_val))
        s.bind_text(8, c.get(String("state")).string_val)
        s.bind_int(9, 0)
        _ = s.step()
        s.finalize()

    var hits = report.get(String("hits"))
    for i in range(hits.array_len()):
        var h = hits.array_at(i)
        var s = db.prepare(String(
            "INSERT INTO watchlist_hits(host_id, ts, pattern, severity, matched) "
            "VALUES(?, ?, ?, ?, ?);"))
        s.bind_text(1, host_id)
        s.bind_int(2, ts)
        s.bind_text(3, h.get(String("pattern")).string_val)
        s.bind_text(4, h.get(String("severity")).string_val)
        s.bind_text(5, h.get(String("matched")).string_val)
        _ = s.step()
        s.finalize()

    return np
