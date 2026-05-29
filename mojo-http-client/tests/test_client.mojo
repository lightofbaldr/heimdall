"""mojo-http-client tests — Light-of-Baldr Runner convention."""

from std.os.env import getenv
from client import parse_ipv4, make_sockaddr_in, build_request, parse_status, split_body, http_get, HttpResponse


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


def test_parse_ipv4(mut r: Runner) raises:
    var b = parse_ipv4(String("127.0.0.1"))
    r.check(String("ipv4 len 4"), len(b) == 4)
    r.check(String("ipv4 bytes"),
        len(b) == 4 and b[0] == 127 and b[1] == 0 and b[2] == 0 and b[3] == 1)
    var b2 = parse_ipv4(String("192.0.2.10"))
    r.check(String("ipv4 192.0.2.10"),
        len(b2) == 4 and b2[0] == 192 and b2[1] == 168 and b2[2] == 0 and b2[3] == 78)


def test_make_sockaddr_in(mut r: Runner) raises:
    var addr = make_sockaddr_in(String("127.0.0.1"), 8090)
    r.check(String("sockaddr len 16"), len(addr) == 16)
    r.check(String("family AF_INET"), addr[0] == 2)
    r.check(String("port hi byte"), addr[2] == UInt8((8090 >> 8) & 0xFF))
    r.check(String("port lo byte"), addr[3] == UInt8(8090 & 0xFF))
    r.check(String("sin_addr byte0"), addr[4] == 127)
    r.check(String("sin_addr byte3"), addr[7] == 1)


def _bytes_to_str(b: List[UInt8]) -> String:
    var s = String()
    for i in range(len(b)):
        s += chr(Int(b[i]))
    return s^


def test_build_request(mut r: Runner) raises:
    var req = build_request(String("POST"), String("10.0.0.1"),
                            String("/report"), String('{"a":1}'))
    var s = _bytes_to_str(req)
    r.check(String("has request line"), s.find(String("POST /report HTTP/1.1")) == 0)
    r.check(String("has host header"), s.find(String("Host: 10.0.0.1")) >= 0)
    r.check(String("has content-length 7"), s.find(String("Content-Length: 7")) >= 0)
    r.check(String("has connection close"), s.find(String("Connection: close")) >= 0)
    r.check(String("body present"), s.find(String('{"a":1}')) >= 0)
    r.check(String("blank line before body"), s.find(String("\r\n\r\n")) >= 0)


def test_build_request_get(mut r: Runner) raises:
    var req = build_request(String("GET"), String("h"), String("/health"), String(""))
    var s = _bytes_to_str(req)
    r.check(String("GET line"), s.find(String("GET /health HTTP/1.1")) == 0)
    r.check(String("GET content-length 0"), s.find(String("Content-Length: 0")) >= 0)


def _str_to_bytes(s: String) -> List[UInt8]:
    var b = s.as_bytes()
    var out = List[UInt8](capacity=len(b))
    for i in range(len(b)):
        out.append(b[i])
    return out^


def test_parse_status(mut r: Runner) raises:
    var ok = _str_to_bytes(String("HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nhi"))
    r.check(String("status 200"), parse_status(ok) == 200)
    var nf = _str_to_bytes(String("HTTP/1.1 404 Not Found\r\n\r\n"))
    r.check(String("status 404"), parse_status(nf) == 404)
    var junk = _str_to_bytes(String("garbage"))
    r.check(String("unparseable -> -1"), parse_status(junk) == -1)


def test_split_body(mut r: Runner) raises:
    var resp = _str_to_bytes(String("HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhello"))
    r.check(String("body is hello"), split_body(resp) == "hello")
    var nobody = _str_to_bytes(String("HTTP/1.1 204 No Content\r\n\r\n"))
    r.check(String("empty body"), split_body(nobody) == "")


def test_integration_health(mut r: Runner) raises:
    # Only runs when HEIMDALL_IT=1 and a mojo-http server is on :8090.
    if getenv("HEIMDALL_IT").byte_length() == 0:
        print("[skip] integration (set HEIMDALL_IT=1 with mojo-http on :8090)")
        return
    var resp = http_get(String("127.0.0.1"), 8090, String("127.0.0.1"), String("/health"))
    r.check(String("health status 200"), resp.status == 200)
    r.check(String("health body has ok"), resp.body.find(String('"status":"ok"')) >= 0)


def main() raises:
    var r = Runner()
    test_parse_ipv4(r)
    test_make_sockaddr_in(r)
    test_build_request(r)
    test_build_request_get(r)
    test_parse_status(r)
    test_split_body(r)
    test_integration_health(r)
    r.summary()
