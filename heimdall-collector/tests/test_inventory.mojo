"""heimdall-collector inventory tests — the 'data the model can't know' substrate."""

from sqlite import Db
from schema import init_schema
from inventory import inv_upsert_host, inv_lookup_ip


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


def test_inventory(mut r: Runner) raises:
    var db = Db(String("/tmp/heimdall-test-inv.db"))
    init_schema(db)
    db.exec(String("DELETE FROM inv_hosts;"))

    inv_upsert_host(db, String("host-a"), String("192.0.2.10"), String("workstation"))
    inv_upsert_host(db, String("host-b"), String("192.0.2.20"), String("colo-pve"))
    r.check(String("host-a ip looked up"), inv_lookup_ip(db, String("host-a")) == "192.0.2.10")
    r.check(String("host-b ip looked up"), inv_lookup_ip(db, String("host-b")) == "192.0.2.20")
    r.check(String("unknown host -> empty"), inv_lookup_ip(db, String("nope")) == "")

    inv_upsert_host(db, String("host-a"), String("192.0.2.11"), String("workstation"))
    r.check(String("host-a ip updated"), inv_lookup_ip(db, String("host-a")) == "192.0.2.11")
    var s = db.prepare(String("SELECT count(*) FROM inv_hosts WHERE name='host-a';"))
    var n = 0
    if s.step():
        n = s.col_int(0)
    s.finalize()
    r.check(String("host-a not duplicated"), n == 1)
    db.close()


def main() raises:
    var r = Runner()
    test_inventory(r)
    r.summary()
