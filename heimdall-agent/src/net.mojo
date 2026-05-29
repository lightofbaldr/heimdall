"""net collector — parse /proc/net/{tcp,tcp6,udp} into connection records."""


struct ConnRecord(Copyable, Movable):
    var proto: String
    var laddr: String
    var lport: Int
    var raddr: String
    var rport: Int
    var state: String
    var pid: Int   # v0: 0 (socket-inode -> pid mapping is deferred to v1)

    def __init__(out self, proto: String, laddr: String, lport: Int,
                 raddr: String, rport: Int, state: String, pid: Int):
        self.proto = proto
        self.laddr = laddr
        self.lport = lport
        self.raddr = raddr
        self.rport = rport
        self.state = state
        self.pid = pid


def _hex_nibble(c: Int) -> Int:
    if c >= 48 and c <= 57:
        return c - 48
    if c >= 65 and c <= 70:
        return c - 55   # 'A'-'F'
    if c >= 97 and c <= 102:
        return c - 87   # 'a'-'f'
    return 0


def hex_port(s: String) -> Int:
    var v = 0
    var b = s.as_bytes()
    for i in range(len(b)):
        v = v * 16 + _hex_nibble(Int(b[i]))
    return v


def hex_ip(s: String) -> String:
    """Parse a little-endian hex IPv4 like '0100007F' -> '127.0.0.1'."""
    if s.byte_length() < 8:
        return String("0.0.0.0")
    var b = s.as_bytes()
    var octets = List[Int]()
    for k in range(4):
        octets.append(_hex_nibble(Int(b[2*k])) * 16 + _hex_nibble(Int(b[2*k+1])))
    return String(octets[3]) + "." + String(octets[2]) + "." + String(octets[1]) + "." + String(octets[0])


def state_name(hexst: String) -> String:
    if hexst == "01":
        return String("ESTABLISHED")
    if hexst == "02":
        return String("SYN_SENT")
    if hexst == "06":
        return String("TIME_WAIT")
    if hexst == "0A":
        return String("LISTEN")
    return hexst


def _fields(line: String) -> List[String]:
    var out = List[String]()
    var cur = String()
    var b = line.as_bytes()
    for i in range(len(b)):
        var c = Int(b[i])
        if c == 32 or c == 9:
            if cur.byte_length() > 0:
                out.append(cur)
                cur = String()
        else:
            cur += chr(c)
    if cur.byte_length() > 0:
        out.append(cur)
    return out^


def parse_tcp_table(text: String, proto: String) -> List[ConnRecord]:
    """Parse a /proc/net/tcp-style table. Skips the header and malformed lines.
    pid is 0 (inode->pid deferred to v1)."""
    var out = List[ConnRecord]()
    var lines = text.split(String("\n"))
    for li in range(len(lines)):
        var line = String(lines[li])
        var f = _fields(line)
        if len(f) < 4:
            continue
        if f[0] == "sl":
            continue
        var la = f[1]
        var ra = f[2]
        var colon_l = la.find(String(":"))
        var colon_r = ra.find(String(":"))
        if colon_l < 0 or colon_r < 0:
            continue
        var laddr = hex_ip(String(la[byte=0:colon_l]))
        var lport = hex_port(String(la[byte=colon_l+1:la.byte_length()]))
        var raddr = hex_ip(String(ra[byte=0:colon_r]))
        var rport = hex_port(String(ra[byte=colon_r+1:ra.byte_length()]))
        var st = state_name(String(f[3]))
        out.append(ConnRecord(proto, laddr, lport, raddr, rport, st, 0))
    return out^
