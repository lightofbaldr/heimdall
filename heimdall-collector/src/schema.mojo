"""schema — create the heimdall SQLite tables (time-series + audit inventory)."""

from sqlite import Db


def init_schema(db: Db) raises:
    """Create all tables if absent. Idempotent (IF NOT EXISTS)."""
    db.exec(String(
        "CREATE TABLE IF NOT EXISTS hosts("
        "host_id TEXT PRIMARY KEY, hostname TEXT, first_seen INTEGER,"
        "last_seen INTEGER, agent_version TEXT);"))
    db.exec(String(
        "CREATE TABLE IF NOT EXISTS process_samples("
        "id INTEGER PRIMARY KEY, host_id TEXT, ts INTEGER, pid INTEGER,"
        "ppid INTEGER, uid INTEGER, comm TEXT, cmdline TEXT, rss_kb INTEGER,"
        "state TEXT);"))
    db.exec(String(
        "CREATE TABLE IF NOT EXISTS conn_samples("
        "id INTEGER PRIMARY KEY, host_id TEXT, ts INTEGER, proto TEXT,"
        "laddr TEXT, lport INTEGER, raddr TEXT, rport INTEGER, state TEXT, pid INTEGER);"))
    db.exec(String(
        "CREATE TABLE IF NOT EXISTS watchlist_hits("
        "id INTEGER PRIMARY KEY, host_id TEXT, ts INTEGER, pattern TEXT,"
        "severity TEXT, matched TEXT);"))
    db.exec(String(
        "CREATE TABLE IF NOT EXISTS inv_hosts("
        "host_id TEXT PRIMARY KEY, name TEXT, primary_ip TEXT, role TEXT,"
        "location TEXT, notes TEXT, updated INTEGER);"))
