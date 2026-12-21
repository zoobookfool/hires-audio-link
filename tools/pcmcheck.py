#!/usr/bin/env python3
"""pcmcheck: bit-exact end-to-end check for a PCM pipe (stdlib only).

  pcmcheck.py gen   --rate 768000 [--channels 2] [--bytes 4] [--seconds 10] [--seed 1] [--no-pace] > pipe
  pcmcheck.py check --rate 768000 [--channels 2] [--bytes 4] [--seconds 10] [--seed 1] [--skip 0] [--idle 5] < pipe
  pcmcheck.py selftest

gen writes a deterministic stream at real-time pace, in 1024-byte blocks:
[magic 4][block index 8][send time ns 8][SHAKE-256(seed, format, index, send time) 1004].
check recomputes the hash from the header it received, so the two ends share
nothing but the arguments and every byte of a block is checked. It reports
blocks intact / missing / duplicated, damaged bytes, where the gaps are
([first missing block, count], first 8 of them) and the gen->check delay.
Exit status 0 only if every block arrived intact, once and in order.

The format (--rate, --channels, --bytes) is part of the hash, so a check run
with another format than gen matches nothing instead of passing by accident.
elapsed_s is the time between the arrival of the first and the last intact
block of the window: compare it with --seconds to see that the stream really
ran at the stated rate (gen falls behind silently on a starved CPU).
A block that arrives late (reordered) is counted twice, as missing when it is
skipped and as duplicate when it shows up: on a path that reorders, the
counters overstate the loss. exact is false either way.

check judges the window [--skip, --skip + --seconds) and nothing outside it,
so gen can run longer on both sides: live transports lose the very start
(before the link has settled) and the tail (cut at close) of a stream, and a
lead-in / lead-out keeps those edges out of the verdict when they are not the
thing being measured. With --skip 0 the stream is judged from its first byte
(stray bytes in front of block 0 are damage); with a lead-in, whatever comes
before the first block of the window is ignored. check stops reading once the
window is complete, so bytes after it are never judged. Between the first and
the last block of the window nothing else may show up: a lead-in block there
counts as a duplicate, and a lead-out block ends the window with everything
still outstanding counted as missing.
The window is made of whole blocks: when a second of the format is not a
multiple of 1024 bytes (44.1 kHz, say), gen and check both round the stream
down to full blocks and the remainder is neither written nor judged.

The payload is uniformly random bytes, so read as float32 it contains NaN, Inf
and denormals: a pipe that resamples, requantizes, mixes or "repairs" samples
cannot pass by luck. The delay figures compare two wall clocks; they are exact
when both ends run on one host (tools/srt-rig.sh) and otherwise only as good
as the hosts' clock sync.
"""
import argparse
import errno
from array import array
import hashlib
import json
import os
import queue
import sys
import threading
import time

MAGIC = b"PCK1"
BLOCK = 1024
HEAD = 20  # magic + index + send time


def key(a) -> bytes:
    return f"{a.seed}:{a.rate}:{a.channels}:{a.bytes}".encode()


def payload(key: bytes, head: bytes) -> bytes:
    """head = block index (8) + send time (8): hashing both leaves no unchecked byte in a block."""
    return hashlib.shake_256(key + head).digest(BLOCK - HEAD)


def block(key: bytes, index: int, t_ns: int) -> bytes:
    head = index.to_bytes(8, "little") + t_ns.to_bytes(8, "little")
    return MAGIC + head + payload(key, head)


def total_blocks(a) -> int:
    return a.seconds * a.rate * a.channels * a.bytes // BLOCK


def gen(a) -> int:
    out = sys.stdout.buffer
    per_block = BLOCK / (a.rate * a.channels * a.bytes)  # seconds of audio per block
    k = key(a)
    t0 = time.monotonic()
    try:
        for i in range(total_blocks(a)):
            if not a.no_pace:
                ahead = t0 + i * per_block - time.monotonic()
                if ahead > 0:
                    time.sleep(ahead)
            out.write(block(k, i, time.time_ns()))
            out.flush()
    except OSError as e:  # the reader has seen enough (Windows reports a closed pipe as EINVAL)
        if not (isinstance(e, BrokenPipeError) or (sys.platform == "win32" and e.errno == errno.EINVAL)):
            raise
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
    return 0


class Checker:
    """Stream parser: feed() arbitrary byte chunks, read the counters."""

    def __init__(self, key: bytes, count: int, first: int = 0):
        self.key = key
        self.count, self.first, self.end = count, first, first + count
        self.buf = bytearray()
        self.expected = first  # next block index we have not seen yet
        self.intact = self.missing = self.duplicate = self.damaged_bytes = self.received_bytes = 0
        self.t_first = self.t_last = 0  # arrival (ns) of the first / last intact block of the window
        self.gaps = []  # (first missing block, count)
        self.delays = array("q")  # ns, one per intact block: an hour at 768 kHz is 21.6 M entries

    def feed(self, data: bytes, now_ns: int) -> None:
        self.received_bytes += len(data)
        if self.expected >= self.end:
            return  # the window is complete: the rest is lead-out
        buf = self.buf
        buf += data
        while len(buf) >= BLOCK:
            if buf[:4] == MAGIC and buf[HEAD:BLOCK] == payload(self.key, bytes(buf[4:HEAD])):
                index = int.from_bytes(buf[4:12], "little")
                if index < self.expected:  # seen before, or lead-in: lead-in is only at home before the window starts
                    if self.expected > self.first:
                        self.duplicate += 1
                elif index >= self.end:  # lead-out before the window is complete: the rest was lost or overtaken
                    self.gaps.append((self.expected, self.end - self.expected))
                    self.missing += self.end - self.expected
                    self.expected = self.end
                else:
                    if index > self.expected:
                        self.gaps.append((self.expected, index - self.expected))
                    self.missing += index - self.expected
                    self.expected = index + 1
                    if not self.intact:
                        self.t_first = now_ns
                    self.t_last = now_ns
                    self.intact += 1
                    self.delays.append(now_ns - int.from_bytes(buf[12:20], "little"))
                del buf[:BLOCK]
                if self.expected >= self.end:
                    buf.clear()  # a read rarely ends on a block boundary: the rest belongs to the lead-out
                    return
                continue
            # Not an intact block here: skip to the next candidate start.
            nxt = buf.find(MAGIC, 1)
            skip = len(buf) - 3 if nxt < 0 else nxt
            if self.first == 0 or self.expected > self.first:  # with a lead-in, bytes before the window are not judged
                self.damaged_bytes += skip
            del buf[:skip]
            if nxt < 0:
                break

    def report(self) -> dict:
        # ponytail: sorts every delay in memory (~40 bytes per block, ~0.9 GB for an hour at 768 kHz);
        # switch to a histogram when runs get longer than that.
        d = sorted(self.delays)
        ms = lambda ns: round(ns / 1e6, 2)
        tail = self.end - self.expected
        missing = self.missing + tail
        gaps = self.gaps + ([(self.expected, tail)] if tail else [])
        exact = self.intact == self.count and not (missing or self.duplicate or self.damaged_bytes or self.buf)
        return {
            "exact": exact, "blocks_expected": self.count, "intact": self.intact, "missing": missing,
            "duplicate": self.duplicate, "damaged_bytes": self.damaged_bytes + len(self.buf),
            "gap_count": len(gaps), "gaps": gaps[:8], "received_bytes": self.received_bytes,
            "elapsed_s": round((self.t_last - self.t_first) / 1e9, 3),
            "delay_ms": {"min": ms(d[0]), "median": ms(d[len(d) // 2]), "p99": ms(d[len(d) * 99 // 100]), "max": ms(d[-1])} if d else None,
        }


def check(a) -> int:
    chunks: queue.Queue = queue.Queue()
    fd = sys.stdin.fileno()  # raw fd: a daemon thread blocked in a buffered read aborts interpreter shutdown
    if sys.platform == "win32":
        import msvcrt
        msvcrt.setmode(fd, os.O_BINARY)

    def reader():
        while True:
            data = os.read(fd, 1 << 16)
            chunks.put((data, time.time_ns()))
            if not data:
                return

    threading.Thread(target=reader, daemon=True).start()
    per_second = a.rate * a.channels * a.bytes
    c = Checker(key(a), total_blocks(a), first=a.skip * per_second // BLOCK)
    while c.expected < c.end:
        try:
            data, now_ns = chunks.get(timeout=a.idle)  # a pipe may never signal EOF
        except queue.Empty:
            break
        if not data:
            break
        c.feed(data, now_ns)
    r = c.report()
    print(json.dumps(r))
    return 0 if r["exact"] else 1


def selftest() -> int:
    fmt, n = argparse.Namespace(seed=7, rate=768000, channels=2, bytes=4), 50
    k = key(fmt)
    blocks = [block(k, i, 0) for i in range(n)]

    def run(stream: bytes, count: int = n, first: int = 0) -> dict:
        c = Checker(k, count, first)
        for off in range(0, len(stream), 777):  # chunk boundaries never align with blocks
            c.feed(stream[off:off + 777], 0)
        return c.report()

    clean = run(b"".join(blocks))
    assert clean["exact"] and clean["intact"] == n and clean["gaps"] == [], clean
    dropped = run(b"".join(blocks[:10] + blocks[11:]))
    assert not dropped["exact"] and dropped["gaps"] == [(10, 1)] and dropped["intact"] == n - 1, dropped
    flipped = bytearray(b"".join(blocks))
    flipped[20 * BLOCK + 500] ^= 1  # one bit inside block 20's payload
    bit = run(bytes(flipped))
    assert not bit["exact"] and bit["missing"] == 1 and bit["damaged_bytes"] == BLOCK, bit
    dup = run(b"".join(blocks[:5] + blocks[4:]))
    assert not dup["exact"] and dup["duplicate"] == 1 and dup["intact"] == n, dup
    tail = run(b"".join(blocks[:-3]))
    assert not tail["exact"] and tail["missing"] == 3 and tail["gaps"] == [(n - 3, 3)], tail
    cut = run(b"".join(blocks)[:-100])  # last block truncated mid-way
    assert not cut["exact"] and cut["missing"] == 1, cut
    window = run(b"".join(blocks[2:9] + blocks[10:]), count=30, first=10)  # losses only outside [10, 40)
    assert window["exact"] and window["intact"] == 30, window
    inside = run(b"".join(blocks[:25] + blocks[26:]), count=30, first=10)
    assert not inside["exact"] and inside["gaps"] == [(25, 1)], inside
    fmt.rate = 384000  # same seed and block count, another format: must match nothing
    wrong = run(b"".join(block(key(fmt), i, 0) for i in range(n)))
    assert not wrong["exact"] and wrong["intact"] == 0, wrong
    stamp = bytearray(b"".join(blocks))
    stamp[20 * BLOCK + 13] ^= 1  # one bit inside block 20's send time
    assert not run(bytes(stamp))["exact"], "a damaged send time must not pass"
    junk = b"x" * 500 + b"".join(blocks)
    assert run(junk, count=30, first=10)["exact"], "stray bytes in the lead-in are not judged"
    assert run(junk)["damaged_bytes"] == 500, "without a lead-in the stream is judged from its first byte"
    partial = run(b"".join(blocks[:40]) + blocks[40][:500], count=30, first=10)  # read ends mid-block after the window
    assert partial["exact"] and partial["damaged_bytes"] == 0, partial
    stray = run(b"".join(blocks[10:25] + [blocks[3]] + blocks[25:40]), count=30, first=10)  # a lead-in block inside the window
    assert not stray["exact"] and stray["duplicate"] == 1, stray
    early = run(b"".join(blocks[:25] + [blocks[45]] + blocks[25:]), count=40)  # a lead-out block overtakes the rest of the window
    assert not early["exact"] and early["gaps"] == [(25, 15)], early
    assert not run(blocks[45] + b"".join(blocks), count=40)["exact"], "a foreign block in front of block 0 must not pass"
    print("pcmcheck selftest: 16 cases OK")
    return 0


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = p.add_subparsers(dest="cmd", required=True)
    for name in ("gen", "check"):
        s = sub.add_parser(name)
        s.add_argument("--rate", type=int, required=True, help="sample rate in Hz (any integer)")
        s.add_argument("--channels", type=int, default=2)
        s.add_argument("--bytes", type=int, default=4, help="bytes per sample (4 = 32-bit)")
        s.add_argument("--seconds", type=int, default=10)
        s.add_argument("--seed", type=int, default=1)
    sub.choices["gen"].add_argument("--no-pace", action="store_true", help="write as fast as the pipe accepts")
    sub.choices["check"].add_argument("--skip", type=int, default=0, help="seconds of lead-in to ignore before the judged window")
    sub.choices["check"].add_argument("--idle", type=float, default=5.0, help="give up after this many seconds without data")
    sub.add_parser("selftest")
    a = p.parse_args()
    if a.cmd == "selftest":
        return selftest()
    if min(a.rate, a.channels, a.bytes, a.seconds) < 1 or getattr(a, "skip", 0) < 0 or total_blocks(a) < 1:
        p.error("--rate, --channels, --bytes and --seconds must be positive and give at least one 1024-byte block")  # an empty window would pass
    return {"gen": gen, "check": check}[a.cmd](a)


if __name__ == "__main__":
    sys.exit(main())
