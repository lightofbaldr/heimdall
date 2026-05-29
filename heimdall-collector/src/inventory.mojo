"""inventory — a durable, hand-seedable network-audit map (host name -> IP /
role). Lets the collector answer lookups like 'what is host-a's IP?' from
operator-supplied data rather than from observed traffic."""

from sqlite import Db


def inv_upsert_host(db: Db, name: String, ip: String, role: String) raises:
    """Insert or update an inventory host keyed by name (used as host_id here)."""
    var s = db.prepare(String(
        "INSERT INTO inv_hosts(host_id, name, primary_ip, role) VALUES(?, ?, ?, ?) "
        "ON CONFLICT(host_id) DO UPDATE SET primary_ip=excluded.primary_ip, role=excluded.role;"))
    s.bind_text(1, name)
    s.bind_text(2, name)
    s.bind_text(3, ip)
    s.bind_text(4, role)
    _ = s.step()
    s.finalize()


def inv_lookup_ip(db: Db, name: String) raises -> String:
    """Return the primary_ip for an inventory host, or '' if absent."""
    var s = db.prepare(String("SELECT primary_ip FROM inv_hosts WHERE name=?;"))
    s.bind_text(1, name)
    var ip = String("")
    if s.step():
        ip = s.col_text(0)
    s.finalize()
    return ip
