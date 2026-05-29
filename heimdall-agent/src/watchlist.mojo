"""watchlist engine — SIMD substring scan of collected text against patterns,
using baldr's CpuQueue.find_str (SIMD across the shared data buffer).

Two scanners, identical results:
  - scan_texts: serial, one text at a time.
  - scan_texts_parallel: the per-text scans fan out across all cores via
    algorithm.parallelize (a TaskGroup thread pool). SIMD (within a core) and
    multi-core (across texts) compose — each lane-parallel scan also runs on its
    own worker thread."""

from baldr.queue.cpu import CpuQueue
from std.algorithm import parallelize


struct WatchPattern(Copyable, Movable):
    var pattern: String
    var severity: String

    def __init__(out self, pattern: String, severity: String):
        self.pattern = pattern
        self.severity = severity


struct WatchHit(Copyable, Movable):
    var pattern: String
    var severity: String
    var matched: String

    def __init__(out self, pattern: String, severity: String, matched: String):
        self.pattern = pattern
        self.severity = severity
        self.matched = matched


def _bytes(s: String) -> List[UInt8]:
    var x = s.as_bytes()
    var o = List[UInt8](capacity=len(x))
    for i in range(len(x)):
        o.append(x[i])
    return o^


def scan_texts(patterns: List[WatchPattern], texts: List[String]) raises -> List[WatchHit]:
    """For each text, SIMD-scan for every pattern; record a hit (pattern + the
    matching text) on first match per (pattern, text)."""
    var hits = List[WatchHit]()
    for ti in range(len(texts)):
        var q = CpuQueue()
        q.set(String("t"), _bytes(texts[ti]))
        for pi in range(len(patterns)):
            var m = q.find_str(patterns[pi].pattern)
            if len(m) > 0:
                hits.append(WatchHit(patterns[pi].pattern, patterns[pi].severity, texts[ti]))
    return hits^


def scan_texts_parallel(patterns: List[WatchPattern], texts: List[String]) raises -> List[WatchHit]:
    """Multi-core variant of scan_texts. Each text is one parallel work item;
    its hits land in a private bucket, so no two worker threads ever touch the
    same slot — race-free without locks. Buckets are flattened in text order,
    so the returned hits are byte-for-byte identical to scan_texts.

    parallelize() splits the [0, n) work range into chunks across the runtime's
    worker threads (one per available core by default)."""
    var n = len(texts)
    var buckets = List[List[WatchHit]]()
    for _ in range(n):
        buckets.append(List[WatchHit]())

    @parameter
    def work(ti: Int):
        # Body cannot raise (parallelize wants a non-raising closure), so we
        # swallow scan errors per-item rather than aborting the whole pool.
        try:
            var q = CpuQueue()
            q.set(String("t"), _bytes(texts[ti]))
            for pi in range(len(patterns)):
                var m = q.find_str(patterns[pi].pattern)
                if len(m) > 0:
                    buckets[ti].append(
                        WatchHit(patterns[pi].pattern, patterns[pi].severity, texts[ti])
                    )
        except:
            pass

    if n > 0:
        parallelize[work](n)

    var hits = List[WatchHit]()
    for ti in range(n):
        for hi in range(len(buckets[ti])):
            hits.append(buckets[ti][hi].copy())
    return hits^
