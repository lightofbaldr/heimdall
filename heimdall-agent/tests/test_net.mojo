"""heimdall-agent net collector tests — Runner convention, built+run."""

from net import hex_port, hex_ip, state_name, parse_tcp_table, ConnRecord
from std.pathlib import Path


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


def test_hex_port(mut r: Runner) raises:
    r.check(String("port 20E5 -> 8421"), hex_port(String("20E5")) == 8421)
    r.check(String("port 1F90 -> 8080"), hex_port(String("1F90")) == 8080)
    r.check(String("port 0000 -> 0"), hex_port(String("0000")) == 0)


def test_hex_ip(mut r: Runner) raises:
    r.check(String("ip 0100007F -> 127.0.0.1"), hex_ip(String("0100007F")) == "127.0.0.1")
    r.check(String("ip 00000000 -> 0.0.0.0"), hex_ip(String("00000000")) == "0.0.0.0")


def test_state_name(mut r: Runner) raises:
    r.check(String("0A -> LISTEN"), state_name(String("0A")) == "LISTEN")
    r.check(String("01 -> ESTABLISHED"), state_name(String("01")) == "ESTABLISHED")
    r.check(String("FF -> raw"), state_name(String("FF")) == "FF")


def test_parse_tcp_table(mut r: Runner) raises:
    var text = Path("tests/testdata/sample_net_tcp").read_text()
    var conns = parse_tcp_table(text, String("tcp"))
    r.check(String("two connections"), len(conns) == 2)
    r.check(String("row0 LISTEN 0.0.0.0:8421"),
        len(conns) == 2 and conns[0].state == "LISTEN" and conns[0].laddr == "0.0.0.0" and conns[0].lport == 8421)
    r.check(String("row1 ESTABLISHED 127.0.0.1 raddr"),
        len(conns) == 2 and conns[1].state == "ESTABLISHED" and conns[1].raddr == "127.0.0.1" and conns[1].rport == 8080)
    r.check(String("proto recorded"), len(conns) == 2 and conns[0].proto == "tcp")


def main() raises:
    var r = Runner()
    test_hex_port(r)
    test_hex_ip(r)
    test_state_name(r)
    test_parse_tcp_table(r)
    r.summary()
