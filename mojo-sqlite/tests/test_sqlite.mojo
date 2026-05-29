"""mojo-sqlite tests — Light-of-Baldr Runner convention. Built+run (not mojo run)."""

from sqlite import cbytes, sqlite_open, sqlite_close, sqlite_exec, sqlite_prepare, sqlite_step, sqlite_column_int64, sqlite_column_text_str, sqlite_finalize, sqlite_last_insert_rowid, sqlite_bind_text, sqlite_bind_int64, SQLITE_ROW, SQLITE_DONE, Db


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


def test_cbytes(mut r: Runner) raises:
    var b = cbytes(String("hi"))
    r.check(String("cbytes NUL-terminated"), len(b) == 3 and b[0] == 104 and b[1] == 105 and b[2] == 0)


def test_open_close(mut r: Runner) raises:
    var db = sqlite_open(String("/tmp/mojo-sqlite-test-open.db"))
    r.check(String("open returns nonzero handle"), db != 0)
    var rc = sqlite_close(db)
    r.check(String("close rc == 0"), rc == 0)


def test_exec(mut r: Runner) raises:
    var db = sqlite_open(String("/tmp/mojo-sqlite-test-exec.db"))
    var rc = sqlite_exec(db,
        String("CREATE TABLE IF NOT EXISTS t(id INTEGER PRIMARY KEY, name TEXT); DELETE FROM t; INSERT INTO t(name) VALUES('host-a'),('host-b');"))
    r.check(String("exec rc == 0"), rc == 0)
    var bad = sqlite_exec(db, String("THIS IS NOT SQL;"))
    r.check(String("bad sql rc != 0"), bad != 0)
    _ = sqlite_close(db)


def test_query(mut r: Runner) raises:
    var db = sqlite_open(String("/tmp/mojo-sqlite-test-query.db"))
    _ = sqlite_exec(db, String("CREATE TABLE IF NOT EXISTS t(id INTEGER PRIMARY KEY, name TEXT); DELETE FROM t; INSERT INTO t(name) VALUES('host-a'),('host-b');"))
    r.check(String("last rowid == 2"), sqlite_last_insert_rowid(db) == 2)

    var stmt = sqlite_prepare(db, String("SELECT id, name FROM t ORDER BY id;"))
    r.check(String("prepare returns nonzero stmt"), stmt != 0)

    var ids = List[Int]()
    var names = List[String]()
    while sqlite_step(stmt) == SQLITE_ROW:
        ids.append(sqlite_column_int64(stmt, 0))
        names.append(sqlite_column_text_str(stmt, 1))
    _ = sqlite_finalize(stmt)
    _ = sqlite_close(db)

    r.check(String("two rows"), len(ids) == 2)
    r.check(String("ids 1,2"), len(ids) == 2 and ids[0] == 1 and ids[1] == 2)
    r.check(String("names host-a,host-b"), len(names) == 2 and names[0] == "host-a" and names[1] == "host-b")


def test_bind(mut r: Runner) raises:
    var db = sqlite_open(String("/tmp/mojo-sqlite-test-bind.db"))
    _ = sqlite_exec(db, String("CREATE TABLE IF NOT EXISTS m(id INTEGER PRIMARY KEY, host TEXT, pid INTEGER); DELETE FROM m;"))

    var ins = sqlite_prepare(db, String("INSERT INTO m(host, pid) VALUES(?, ?);"))
    _ = sqlite_bind_text(ins, 1, String("host-a"))
    _ = sqlite_bind_int64(ins, 2, 4242)
    var sr = sqlite_step(ins)
    r.check(String("insert step == DONE"), sr == SQLITE_DONE)
    _ = sqlite_finalize(ins)

    var sel = sqlite_prepare(db, String("SELECT host, pid FROM m;"))
    var host = String()
    var pid = 0
    if sqlite_step(sel) == SQLITE_ROW:
        host = sqlite_column_text_str(sel, 0)
        pid = sqlite_column_int64(sel, 1)
    _ = sqlite_finalize(sel)
    _ = sqlite_close(db)

    r.check(String("bound host round-trips"), host == "host-a")
    r.check(String("bound pid round-trips"), pid == 4242)


def test_db_wrapper(mut r: Runner) raises:
    var db = Db(String("/tmp/mojo-sqlite-test-wrapper.db"))
    r.check(String("Db opened"), db.is_open())
    db.exec(String("CREATE TABLE IF NOT EXISTS w(id INTEGER PRIMARY KEY, k TEXT, v INTEGER); DELETE FROM w;"))

    var ins = db.prepare(String("INSERT INTO w(k, v) VALUES(?, ?);"))
    ins.bind_text(1, String("alpha"))
    ins.bind_int(2, 7)
    r.check(String("insert done"), not ins.step())  # step() False when DONE (no row)
    ins.finalize()
    r.check(String("rowid 1"), db.last_rowid() == 1)

    var sel = db.prepare(String("SELECT k, v FROM w;"))
    var got_k = String()
    var got_v = 0
    if sel.step():  # True when a row is available
        got_k = sel.col_text(0)
        got_v = sel.col_int(1)
    sel.finalize()
    db.close()

    r.check(String("wrapper k round-trips"), got_k == "alpha")
    r.check(String("wrapper v round-trips"), got_v == 7)


def main() raises:
    var r = Runner()
    test_cbytes(r)
    test_open_close(r)
    test_exec(r)
    test_query(r)
    test_bind(r)
    test_db_wrapper(r)
    r.summary()
