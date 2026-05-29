"""mojo-sqlite — pure-Mojo FFI binding to libsqlite3 (external_call + AOT link)."""

from std.ffi import external_call, c_int
from std.memory import UnsafePointer

comptime SQLITE_OK: Int = 0
comptime SQLITE_ROW: Int = 100
comptime SQLITE_DONE: Int = 101


def cbytes(s: String) -> List[UInt8]:
    """NUL-terminated byte buffer for passing a Mojo String as a C string.
    (Passing String.unsafe_ptr() directly triggers an origin-mismatch error.)"""
    var b = s.as_bytes()
    var out = List[UInt8](capacity=len(b) + 1)
    for i in range(len(b)):
        out.append(b[i])
    out.append(0)
    return out^


def sqlite_open(path: String) -> Int:
    """Open (or create) a database file. Returns the db handle as an Int
    (pointer-sized; 0 means the open failed). Opaque sqlite3* is modeled as Int."""
    var p = cbytes(path)
    var db: Int = 0
    var rc = external_call["sqlite3_open", c_int,
        UnsafePointer[UInt8, origin_of(p)], UnsafePointer[Int, origin_of(db)]](
        p.unsafe_ptr(), UnsafePointer(to=db))
    if Int(rc) != SQLITE_OK:
        return 0
    return db


def sqlite_close(db: Int) -> Int:
    return Int(external_call["sqlite3_close", c_int, Int](db))


def sqlite_exec(db: Int, sql: String) -> Int:
    """Run one or more semicolon-separated statements. Returns the SQLite
    return code (0 == SQLITE_OK). No row results (use prepare/step for those)."""
    var s = cbytes(sql)
    var errp: Int = 0
    return Int(external_call["sqlite3_exec", c_int,
        Int, UnsafePointer[UInt8, origin_of(s)], Int, Int, UnsafePointer[Int, origin_of(errp)]](
        db, s.unsafe_ptr(), 0, 0, UnsafePointer(to=errp)))


def sqlite_prepare(db: Int, sql: String) -> Int:
    """Compile a SQL statement. Returns the stmt handle as Int (0 on failure)."""
    var s = cbytes(sql)
    var stmt: Int = 0
    var tail: Int = 0
    var rc = external_call["sqlite3_prepare_v2", c_int,
        Int, UnsafePointer[UInt8, origin_of(s)], c_int,
        UnsafePointer[Int, origin_of(stmt)], UnsafePointer[Int, origin_of(tail)]](
        db, s.unsafe_ptr(), c_int(-1), UnsafePointer(to=stmt), UnsafePointer(to=tail))
    if Int(rc) != SQLITE_OK:
        return 0
    return stmt


def sqlite_step(stmt: Int) -> Int:
    """Advance the statement. Returns SQLITE_ROW (100) when a row is ready,
    SQLITE_DONE (101) when finished, or an error code."""
    return Int(external_call["sqlite3_step", c_int, Int](stmt))


def sqlite_column_int64(stmt: Int, col: Int) -> Int:
    return Int(external_call["sqlite3_column_int64", Int64, Int, c_int](stmt, c_int(col)))


def sqlite_column_text_str(stmt: Int, col: Int) -> String:
    """Read a TEXT column as a Mojo String. The C call returns a pointer to
    NUL-terminated UTF-8; walk it byte-by-byte. Empty string if NULL column."""
    var p = external_call["sqlite3_column_text", UnsafePointer[UInt8, MutExternalOrigin], Int, c_int](stmt, c_int(col))
    var out = String()
    if Int(p) == 0:
        return out^
    var i = 0
    while p[i] != 0:
        out += chr(Int(p[i]))
        i += 1
    return out^


def sqlite_finalize(stmt: Int) -> Int:
    return Int(external_call["sqlite3_finalize", c_int, Int](stmt))


def sqlite_last_insert_rowid(db: Int) -> Int:
    return Int(external_call["sqlite3_last_insert_rowid", Int64, Int](db))


comptime SQLITE_TRANSIENT: Int = -1  # tell SQLite to copy the bound bytes


def sqlite_bind_text(stmt: Int, idx: Int, value: String) -> Int:
    """Bind a TEXT parameter (1-based index). SQLITE_TRANSIENT makes SQLite
    copy the bytes, so our buffer can be freed after this call."""
    var v = cbytes(value)
    # nbyte = -1 lets SQLite measure up to the NUL terminator.
    return Int(external_call["sqlite3_bind_text", c_int,
        Int, c_int, UnsafePointer[UInt8, origin_of(v)], c_int, Int](
        stmt, c_int(idx), v.unsafe_ptr(), c_int(-1), SQLITE_TRANSIENT))


def sqlite_bind_int64(stmt: Int, idx: Int, value: Int) -> Int:
    return Int(external_call["sqlite3_bind_int64", c_int, Int, c_int, Int64](
        stmt, c_int(idx), Int64(value)))


struct Stmt(Copyable, Movable):
    """A prepared statement. Thin typed wrapper over the Int stmt handle."""
    var handle: Int

    def __init__(out self, handle: Int):
        self.handle = handle

    def bind_text(self, idx: Int, value: String):
        _ = sqlite_bind_text(self.handle, idx, value)

    def bind_int(self, idx: Int, value: Int):
        _ = sqlite_bind_int64(self.handle, idx, value)

    def step(self) -> Bool:
        """True when a row is available (SQLITE_ROW); False on DONE/error."""
        return sqlite_step(self.handle) == SQLITE_ROW

    def col_int(self, col: Int) -> Int:
        return sqlite_column_int64(self.handle, col)

    def col_text(self, col: Int) -> String:
        return sqlite_column_text_str(self.handle, col)

    def finalize(self):
        _ = sqlite_finalize(self.handle)


struct Db(Copyable, Movable):
    """A SQLite database connection. Typed handle the collector uses directly."""
    var handle: Int

    def __init__(out self, path: String):
        self.handle = sqlite_open(path)

    def is_open(self) -> Bool:
        return self.handle != 0

    def exec(self, sql: String) raises:
        var rc = sqlite_exec(self.handle, sql)
        if rc != SQLITE_OK:
            raise Error("sqlite exec failed, rc=" + String(rc))

    def prepare(self, sql: String) -> Stmt:
        return Stmt(sqlite_prepare(self.handle, sql))

    def last_rowid(self) -> Int:
        return sqlite_last_insert_rowid(self.handle)

    def close(self):
        _ = sqlite_close(self.handle)


def main() raises:
    print("mojo-sqlite v0.1.0")
