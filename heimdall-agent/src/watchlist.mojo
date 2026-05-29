"""watchlist engine — SIMD substring scan of collected text against patterns,
using baldr's CpuQueue.find_str (SIMD across the shared data buffer)."""

from baldr.queue.cpu import CpuQueue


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
