"""proc collector — enumerate PIDs and parse /proc/[pid]/stat, cmdline, status."""

from std.os import listdir
from std.pathlib import Path


struct ProcStat(Copyable, Movable):
    var pid: Int
    var comm: String
    var state: String
    var ppid: Int
    var rss_pages: Int

    def __init__(out self, pid: Int, comm: String, state: String, ppid: Int, rss_pages: Int):
        self.pid = pid
        self.comm = comm
        self.state = state
        self.ppid = ppid
        self.rss_pages = rss_pages


struct ProcessRecord(Copyable, Movable):
    var pid: Int
    var ppid: Int
    var uid: Int
    var comm: String
    var cmdline: String
    var rss_kb: Int
    var state: String

    def __init__(out self, pid: Int, ppid: Int, uid: Int, comm: String,
                 cmdline: String, rss_kb: Int, state: String):
        self.pid = pid
        self.ppid = ppid
        self.uid = uid
        self.comm = comm
        self.cmdline = cmdline
        self.rss_kb = rss_kb
        self.state = state


def _is_numeric(s: String) -> Bool:
    var b = s.as_bytes()
    if len(b) == 0:
        return False
    for i in range(len(b)):
        if b[i] < 48 or b[i] > 57:
            return False
    return True


def _to_int(s: String) -> Int:
    var v = 0
    var b = s.as_bytes()
    for i in range(len(b)):
        if b[i] >= 48 and b[i] <= 57:
            v = v * 10 + (Int(b[i]) - 48)
    return v


def parse_uid_line(line: String) -> Int:
    """Parse a /proc/[pid]/status 'Uid:\\treal\\teff\\tsaved\\tfs' line and return
    the REAL uid (first number). Returns -1 if the line isn't a Uid: line."""
    if line.find(String("Uid:")) != 0:
        return -1
    var rest = String(line[byte=4:line.byte_length()])  # after "Uid:"
    # take the first whitespace-delimited numeric token
    var tok = String()
    var b = rest.as_bytes()
    for i in range(len(b)):
        var c = Int(b[i])
        if c >= 48 and c <= 57:
            tok += chr(c)
        elif tok.byte_length() > 0:
            break   # hit a separator after collecting the first run -> stop
    if tok.byte_length() == 0:
        return -1
    return _to_int(tok)


def parse_stat(line: String) -> ProcStat:
    """Parse /proc/[pid]/stat. comm is wrapped in parens and may contain
    spaces/parens — split on FIRST '(' and LAST ')'. After comm, fields are
    space-separated: index 0=state, 1=ppid, 21=rss(pages)."""
    var first = line.find(String("("))
    var last = line.rfind(String(")"))
    if first < 0 or last < 0 or last <= first:
        return ProcStat(0, String(""), String(""), 0, 0)
    var pid = _to_int(String(line[byte=0:first]))
    var comm = String(line[byte=first+1:last])
    var rest = String(line[byte=last+1:line.byte_length()])
    var f = List[String]()
    var cur = String()
    var b = rest.as_bytes()
    for i in range(len(b)):
        var c = Int(b[i])
        if c == 32 or c == 9:
            if cur.byte_length() > 0:
                f.append(cur)
                cur = String()
        else:
            cur += chr(c)
    if cur.byte_length() > 0:
        f.append(cur)
    var state = String("")
    var ppid = 0
    var rss = 0
    if len(f) > 0:
        state = f[0]
    if len(f) > 1:
        ppid = _to_int(f[1])
    if len(f) > 21:
        rss = _to_int(f[21])
    return ProcStat(pid, comm, state, ppid, rss)


def _is_numeric_name(name: String) -> Bool:
    return _is_numeric(name)


def enumerate_pids() -> List[Int]:
    """List numeric PID directories under /proc."""
    var out = List[Int]()
    try:
        var entries = listdir(String("/proc"))
        for e in entries:
            var name = String(e)
            if _is_numeric(name):
                out.append(_to_int(name))
    except:
        pass
    return out^


def _uid_from_status(pid: Int) -> Int:
    """Read real UID from /proc/[pid]/status 'Uid:\\t<real> ...'."""
    try:
        var text = Path(String("/proc/") + String(pid) + String("/status")).read_text()
        var lines = text.split(String("\n"))
        for li in range(len(lines)):
            var line = String(lines[li])
            if line.find(String("Uid:")) == 0:
                return parse_uid_line(line)
    except:
        pass
    return -1


def read_process(pid: Int) -> ProcessRecord:
    """Read+parse one process. Missing/racing files yield partial data
    (an exited PID returns a record with empty comm)."""
    var st = ProcStat(0, String(""), String(""), 0, 0)
    try:
        var statline = Path(String("/proc/") + String(pid) + String("/stat")).read_text()
        st = parse_stat(statline)
    except:
        pass
    var cmdline = String("")
    try:
        var raw = Path(String("/proc/") + String(pid) + String("/cmdline")).read_text()
        var b = raw.as_bytes()
        for i in range(len(b)):
            if b[i] == 0:
                cmdline += " "
            else:
                cmdline += chr(Int(b[i]))
    except:
        pass
    var uid = _uid_from_status(pid)
    return ProcessRecord(pid, st.ppid, uid, st.comm, String(cmdline.strip()), st.rss_pages * 4, st.state)
