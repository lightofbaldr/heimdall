"""heimdall-collector ingest tests — Runner convention, built+run."""

from sqlite import Db
from schema import init_schema
from ingest import ingest_report


struct Runner(Copyable, Movable):
    var total: Int
    var failures: Int
    def __init__(out self):
        self.total = 0
        self.failures = 0
    def check(mut self, label: String, cond: Bool):
        self.total += 1
        if cond:
            print("[ok]", label)
        else:
            self.failures += 1
            print("[FAIL]", label)
    def summary(self):
        print("---")
        if self.failures == 0:
            print(self.total, "/", self.total, "passed")
        else:
            print(self.failures, "of", self.total, "FAILED")


def _scalar(mut db: Db, sql: String) raises -> Int:
    var s = db.prepare(sql)
    var n = 0
    if s.step():
        n = s.col_int(0)
    s.finalize()
    return n


def _sample() -> String:
    return String('{"host_id":"h-host-a","ts":1780000000,')
        + '"processes":[{"pid":1,"ppid":0,"uid":0,"comm":"systemd","cmdline":"/sbin/init","rss_kb":10432,"state":"S"},'
        + '{"pid":42,"ppid":1,"uid":1000,"comm":"bash","cmdline":"-bash","rss_kb":2048,"state":"S"}],'
        + '"connections":[{"proto":"tcp","laddr":"0.0.0.0","lport":8421,"raddr":"0.0.0.0","rport":0,"state":"LISTEN"}],'
        + '"hits":[{"pattern":"nc -e","severity":"high","matched":"/usr/bin/nc -e /bin/sh"}]}'


def test_ingest(mut r: Runner) raises:
    var db = Db(String("/tmp/heimdall-test-ingest.db"))
    init_schema(db)
    db.exec(String("DELETE FROM hosts; DELETE FROM process_samples; DELETE FROM conn_samples; DELETE FROM watchlist_hits;"))

    var nprocs = ingest_report(db, _sample())
    r.check(String("returns 2 procs"), nprocs == 2)
    r.check(String("2 process rows"), _scalar(db, String("SELECT count(*) FROM process_samples;")) == 2)
    r.check(String("1 conn row"), _scalar(db, String("SELECT count(*) FROM conn_samples;")) == 1)
    r.check(String("1 hit row"), _scalar(db, String("SELECT count(*) FROM watchlist_hits;")) == 1)
    r.check(String("1 host upserted"), _scalar(db, String("SELECT count(*) FROM hosts;")) == 1)
    r.check(String("bash uid stored"),
        _scalar(db, String("SELECT uid FROM process_samples WHERE comm='bash';")) == 1000)
    r.check(String("listen port stored"),
        _scalar(db, String("SELECT lport FROM conn_samples WHERE state='LISTEN';")) == 8421)
    _ = ingest_report(db, _sample())
    r.check(String("host not duplicated"), _scalar(db, String("SELECT count(*) FROM hosts;")) == 1)
    db.close()


def main() raises:
    var r = Runner()
    test_ingest(r)
    r.summary()
