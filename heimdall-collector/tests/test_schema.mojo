"""heimdall-collector schema tests — Runner convention, built+run."""

from sqlite import Db
from schema import init_schema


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


def _count_tables(mut db: Db) raises -> Int:
    var s = db.prepare(String("SELECT count(*) FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%';"))
    var n = 0
    if s.step():
        n = s.col_int(0)
    s.finalize()
    return n


def test_init_schema(mut r: Runner) raises:
    var db = Db(String("/tmp/heimdall-test-schema.db"))
    init_schema(db)
    init_schema(db)
    r.check(String("db open"), db.is_open())
    r.check(String("5 tables created"), _count_tables(db) == 5)
    db.exec(String("SELECT 1 FROM hosts LIMIT 1;"))
    db.exec(String("SELECT 1 FROM process_samples LIMIT 1;"))
    db.exec(String("SELECT 1 FROM conn_samples LIMIT 1;"))
    db.exec(String("SELECT 1 FROM watchlist_hits LIMIT 1;"))
    db.exec(String("SELECT 1 FROM inv_hosts LIMIT 1;"))
    r.check(String("all tables selectable"), True)
    db.close()


def main() raises:
    var r = Runner()
    test_init_schema(r)
    r.summary()
