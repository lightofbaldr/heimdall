"""mojo-http-client — minimal pure-Mojo HTTP/1.1 client (libc FFI sockets)."""

from std.ffi import c_int, c_size_t, external_call
from std.memory import UnsafePointer


# C constants for AF_INET sockets (POSIX).
comptime AF_INET: c_int = 2
comptime SOCK_STREAM: c_int = 1


def parse_ipv4(ip: String) -> List[UInt8]:
    """Parse dotted-quad "a.b.c.d" into 4 bytes. Invalid octets clamp via
    modulo; malformed strings yield zeros for missing octets."""
    var out = List[UInt8](capacity=4)
    var cur: Int = 0
    var b = ip.as_bytes()
    for i in range(len(b)):
        var c = Int(b[i])
        if c >= 48 and c <= 57:  # '0'-'9'
            cur = cur * 10 + (c - 48)
        elif c == 46:  # '.'
            out.append(UInt8(cur & 0xFF))
            cur = 0
    out.append(UInt8(cur & 0xFF))  # final octet
    while len(out) < 4:
        out.append(0)
    var fixed = List[UInt8](capacity=4)
    for i in range(4):
        fixed.append(out[i])
    return fixed^


def make_sockaddr_in(ip: String, port: Int) -> List[UInt8]:
    """Build a 16-byte sockaddr_in for connect().

    bytes 0-1: sa_family (AF_INET = 2, host order; low byte first)
    bytes 2-3: sin_port (network/big-endian)
    bytes 4-7: sin_addr (the destination IPv4)
    bytes 8-15: zero padding
    """
    var addr = List[UInt8](capacity=16)
    for _ in range(16):
        addr.append(0)
    addr[0] = UInt8(2)
    addr[2] = UInt8((port >> 8) & 0xFF)
    addr[3] = UInt8(port & 0xFF)
    var ipb = parse_ipv4(ip)
    addr[4] = ipb[0]
    addr[5] = ipb[1]
    addr[6] = ipb[2]
    addr[7] = ipb[3]
    return addr^


def build_request(method: String, host: String, path: String, body: String) -> List[UInt8]:
    """Compose a complete HTTP/1.1 request with Content-Length and close.
    JSON content-type (heimdall only ever posts JSON; GET bodies are empty)."""
    var content_length = body.byte_length()
    var head = method + " " + path + " HTTP/1.1\r\n" \
             + "Host: " + host + "\r\n" \
             + "Content-Type: application/json\r\n" \
             + "Content-Length: " + String(content_length) + "\r\n" \
             + "Connection: close\r\n" \
             + "\r\n"
    var full = head + body
    var bytes = full.as_bytes()
    var out = List[UInt8](capacity=len(bytes))
    for i in range(len(bytes)):
        out.append(bytes[i])
    return out^


def parse_status(resp: List[UInt8]) -> Int:
    """Extract the numeric status from "HTTP/1.1 <code> ...". -1 if absent."""
    var n = len(resp)
    var i: Int = 0
    while i < n and resp[i] != UInt8(32):
        i += 1
    if i >= n:
        return -1
    i += 1  # consume space
    var code: Int = 0
    var have = False
    while i < n and resp[i] >= UInt8(48) and resp[i] <= UInt8(57):
        code = code * 10 + (Int(resp[i]) - 48)
        have = True
        i += 1
    if not have:
        return -1
    return code


def split_body(resp: List[UInt8]) -> String:
    """Return everything after the first CRLFCRLF as a String."""
    var n = len(resp)
    var i: Int = 0
    while i + 3 < n:
        if resp[i] == 13 and resp[i+1] == 10 and resp[i+2] == 13 and resp[i+3] == 10:
            var s = String()
            for j in range(i + 4, n):
                s += chr(Int(resp[j]))
            return s^
        i += 1
    return String("")


comptime READ_BUFFER_SIZE: Int = 65536


struct HttpResponse(Copyable, Movable):
    var status: Int
    var body: String

    def __init__(out self, status: Int, body: String):
        self.status = status
        self.body = body


def _socket_create() -> c_int:
    return external_call["socket", c_int, c_int, c_int, c_int](
        AF_INET, SOCK_STREAM, c_int(0)
    )


def _socket_connect(fd: c_int, mut addr: List[UInt8]) -> Bool:
    var rc = external_call[
        "connect", c_int,
        c_int, UnsafePointer[UInt8, origin_of(addr)], c_int,
    ](fd, addr.unsafe_ptr(), c_int(16))
    return Int(rc) == 0


def _socket_close(fd: c_int) -> None:
    _ = external_call["close", c_int, c_int](fd)


def _send_all(fd: c_int, mut data: List[UInt8]) -> Bool:
    """Loop send() until everything is sent. Uses `send` (not `write`) —
    the Mojo stdlib already binds `write`, and duplicate external_call
    symbols are a hard compile error."""
    var total: Int = 0
    var n = len(data)
    while total < n:
        var sent = external_call[
            "send", c_size_t,
            c_int, UnsafePointer[UInt8, origin_of(data)], c_size_t, c_int,
        ](fd, data.unsafe_ptr() + total, c_size_t(n - total), c_int(0))
        if Int(sent) <= 0:
            return False
        total += Int(sent)
    return True


def _recv_all(fd: c_int) -> List[UInt8]:
    """Read until the peer closes (recv returns 0). Connection: close on the
    request side guarantees the server closes after the full response. Uses
    `recv` (not `read`) for the same stdlib-symbol-collision reason."""
    var out = List[UInt8]()
    var buf = List[UInt8](capacity=READ_BUFFER_SIZE)
    for _ in range(READ_BUFFER_SIZE):
        buf.append(0)
    while True:
        var n = external_call[
            "recv", c_size_t,
            c_int, UnsafePointer[UInt8, origin_of(buf)], c_size_t, c_int,
        ](fd, buf.unsafe_ptr(), c_size_t(READ_BUFFER_SIZE), c_int(0))
        var got = Int(n)
        if got <= 0:
            break
        for i in range(got):
            out.append(buf[i])
    return out^


def http_request(ip: String, port: Int, host: String, method: String,
                 path: String, body: String) raises -> HttpResponse:
    """Open a connection, send one request, read the full response, close."""
    var fd = _socket_create()
    if Int(fd) < 0:
        raise Error("socket() failed")
    var addr = make_sockaddr_in(ip, port)
    if not _socket_connect(fd, addr):
        _socket_close(fd)
        raise Error("connect() failed to " + ip + ":" + String(port))
    var req = build_request(method, host, path, body)
    if not _send_all(fd, req):
        _socket_close(fd)
        raise Error("send() failed")
    var resp = _recv_all(fd)
    _socket_close(fd)
    return HttpResponse(parse_status(resp), split_body(resp))


def http_post(ip: String, port: Int, host: String, path: String,
              body: String) raises -> HttpResponse:
    return http_request(ip, port, host, String("POST"), path, body)


def http_get(ip: String, port: Int, host: String, path: String) raises -> HttpResponse:
    return http_request(ip, port, host, String("GET"), path, String(""))


def main() raises:
    print("mojo-http-client v0.1.0")
