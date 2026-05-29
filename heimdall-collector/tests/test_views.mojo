"""heimdall-collector views tests — Runner convention, built+run."""

from querydash import sort_column
from views import render_proc_table, render_conn_table, render_hits_table, render_fleet, render_host_detail, render_page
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


def test_sort_column(mut r: Runner) raises:
    r.check(String("rss -> rss_kb"), sort_column(String("rss")) == "rss_kb")
    r.check(String("pid -> pid"), sort_column(String("pid")) == "pid")
    r.check(String("comm -> comm"), sort_column(String("comm")) == "comm")
    r.check(String("junk -> rss_kb default"), sort_column(String("rss_kb; DROP TABLE x")) == "rss_kb")
    r.check(String("empty -> rss_kb default"), sort_column(String("")) == "rss_kb")


def _seed(mut db: Db) raises:
    init_schema(db)
    db.exec(String("DELETE FROM hosts; DELETE FROM process_samples; DELETE FROM conn_samples; DELETE FROM watchlist_hits;"))
    _ = ingest_report(db, String('{"host_id":"h1","ts":100,')
        + '"processes":['
        + '{"pid":1,"ppid":0,"uid":0,"comm":"systemd","cmdline":"/sbin/init","rss_kb":5000,"state":"S"},'
        + '{"pid":42,"ppid":1,"uid":1000,"comm":"bash","cmdline":"-bash","rss_kb":9000,"state":"S"},'
        + '{"pid":99,"ppid":1,"uid":1000,"comm":"python3","cmdline":"python3 app.py","rss_kb":2000,"state":"R"}],'
        + '"connections":[{"proto":"tcp","laddr":"0.0.0.0","lport":8421,"raddr":"0.0.0.0","rport":0,"state":"LISTEN"}],'
        + '"hits":[{"pattern":"nc -e","severity":"high","matched":"/usr/bin/nc -e"}]}')


def test_proc_table(mut r: Runner) raises:
    var db = Db(String("/tmp/heimdall-test-views.db"))
    _seed(db)
    var all = render_proc_table(db, String("h1"), String(""), String("rss"))
    r.check(String("all shows bash"), all.find(String("bash")) >= 0)
    r.check(String("all shows systemd"), all.find(String("systemd")) >= 0)
    r.check(String("all shows python3"), all.find(String("python3")) >= 0)
    r.check(String("rss sort: bash before systemd"),
        all.find(String("bash")) < all.find(String("systemd")))
    r.check(String("rss sort: systemd before python3"),
        all.find(String("systemd")) < all.find(String("python3")))
    var filtered = render_proc_table(db, String("h1"), String("bash"), String("rss"))
    r.check(String("filter shows bash"), filtered.find(String("bash")) >= 0)
    r.check(String("filter hides systemd"), filtered.find(String("systemd")) < 0)
    var bycomm = render_proc_table(db, String("h1"), String(""), String("comm"))
    r.check(String("comm sort: bash before python3"),
        bycomm.find(String("bash")) < bycomm.find(String("python3")))
    db.close()


def test_conn_and_hits(mut r: Runner) raises:
    var db = Db(String("/tmp/heimdall-test-views2.db"))
    _seed(db)
    var conns = render_conn_table(db, String("h1"))
    r.check(String("listener shown"), conns.find(String("0.0.0.0:8421")) >= 0)
    var hi = render_hits_table(db, String("h1"), String("high"))
    r.check(String("high hit shown"), hi.find(String("nc -e")) >= 0)
    var med = render_hits_table(db, String("h1"), String("medium"))
    r.check(String("medium filter hides high hit"), med.find(String("nc -e")) < 0)
    var allh = render_hits_table(db, String("h1"), String(""))
    r.check(String("no filter shows hit"), allh.find(String("nc -e")) >= 0)
    db.close()


def test_fleet_and_detail(mut r: Runner) raises:
    var db = Db(String("/tmp/heimdall-test-views3.db"))
    _seed(db)
    var fleet = render_fleet(db)
    r.check(String("fleet shows host"), fleet.find(String("h1")) >= 0)
    r.check(String("fleet card links to host"), fleet.find(String("/host/h1")) >= 0)
    r.check(String("fleet shows hit badge"), fleet.find(String("hit")) >= 0)
    r.check(String("fleet shows proc count"), fleet.find(String("procs:")) >= 0)
    var detail = render_host_detail(db, String("h1"))
    r.check(String("detail has proc search"), detail.find(String("/host/h1/procs")) >= 0)
    r.check(String("detail back to fleet"), detail.find(String("/fleet")) >= 0)
    var missing = render_host_detail(db, String("nope"))
    r.check(String("unknown host -> not found"), missing.find(String("not found")) >= 0)
    var page = render_page(db)
    r.check(String("page links app.css"), page.find(String("/static/app.css")) >= 0)
    r.check(String("page links htmx"), page.find(String("/static/htmx.min.js")) >= 0)
    r.check(String("page has #main"), page.find(String("id='main'")) >= 0)
    db.close()


def main() raises:
    var r = Runner()
    test_sort_column(r)
    test_proc_table(r)
    test_conn_and_hits(r)
    test_fleet_and_detail(r)
    r.summary()
