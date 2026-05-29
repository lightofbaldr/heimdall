"""heimdall-agent proc collector tests — Runner convention, built+run."""

from proc import parse_stat, enumerate_pids, ProcStat, parse_uid_line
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


def test_parse_stat(mut r: Runner) raises:
    var line = Path("tests/testdata/sample_stat").read_text()
    var st = parse_stat(line)
    r.check(String("pid 4242"), st.pid == 4242)
    r.check(String("comm bash"), st.comm == "bash")
    r.check(String("state S"), st.state == "S")
    r.check(String("ppid 1000"), st.ppid == 1000)
    r.check(String("rss_pages 512"), st.rss_pages == 512)


def test_parse_stat_comm_with_spaces(mut r: Runner) raises:
    var st = parse_stat(String("99 (a b c) R 7 99 99 0 -1 0 0 0 0 0 0 0 0 0 20 0 1 0 0 0 64 0"))
    r.check(String("comm 'a b c'"), st.comm == "a b c")
    r.check(String("state after comm R"), st.state == "R")
    r.check(String("ppid 7"), st.ppid == 7)
    r.check(String("rss 64"), st.rss_pages == 64)


def test_enumerate_pids(mut r: Runner) raises:
    var pids = enumerate_pids()
    r.check(String("found some pids"), len(pids) > 0)
    var has_one = False
    for i in range(len(pids)):
        if pids[i] == 1:
            has_one = True
    r.check(String("pid 1 present"), has_one)


def test_parse_uid_line(mut r: Runner) raises:
    r.check(String("uid first token 127"), parse_uid_line(String("Uid:\t127\t127\t127\t127")) == 127)
    r.check(String("uid root 0"), parse_uid_line(String("Uid:\t0\t0\t0\t0")) == 0)
    r.check(String("uid space-separated 1000"), parse_uid_line(String("Uid:  1000  1000  1000  1000")) == 1000)
    r.check(String("non-uid line -> -1"), parse_uid_line(String("Gid:\t1000\t1000")) == -1)


def main() raises:
    var r = Runner()
    test_parse_stat(r)
    test_parse_stat_comm_with_spaces(r)
    test_enumerate_pids(r)
    test_parse_uid_line(r)
    r.summary()
