#!/usr/bin/env bash
# Bit-exact check of an SRT link on ONE Linux host: two network namespaces
# joined by a veth pair. `pcmcheck.py gen` feeds srt-live-transmit on one side,
# `pcmcheck.py check` reads srt-live-transmit's output on the other. No audio
# hardware and no audio clock are involved: this measures the transport exit,
# which is where docs/requirements.md defines "no data loss".
#
# Usage:
#   sudo bash tools/srt-rig.sh <rate_hz> [options]
#
# Options:
#   --channels N     (default 2)
#   --bytes N        bytes per sample (default 4 = 32-bit float)
#   --secs N         length of the judged window in seconds (default 10)
#   --warmup N       seconds of lead-in before the judged window (default 0 =
#                    judge from the very first block). SRT cannot always repair
#                    a loss in the first moments of a connection.
#   --latency MS     SRT latency (default 120). SRT can only repair a loss
#                    within this window, so it must cover a few round trips.
#   --strict         never give up on a packet (tlpktdrop=0 on both ends,
#                    snddropdelay=-1 on the sender): loss then shows up as
#                    delay instead of as missing data.
#   --netem "ARGS"   impair both veth ends, e.g. --netem "loss 1% delay 10ms"
#   --passphrase PW  AES-128 encryption (10-79 characters out of A-Z a-z 0-9 . _ ~ -)
#
# The generator runs past the judged window by the latency plus 2 s (3 s by
# default): a live SRT sender drops whatever it has not delivered yet when it
# closes, so a real stream needs the same lead-out before it stops.
#
# The SRT buffers (fc, rcvbuf, sndbuf) are sized from the rate and the latency:
# the defaults hold 8192 packets, less than one window once the latency is long.
#
# Exit status: 0 only if every block of the window arrived intact, once and in
# order; 1 if not; 3 if nothing arrived at all (the connection was not set up:
# run it again); 2 for usage / environment errors.
set -u

usage() { sed -n '2,35p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
need() { [[ $# -ge 2 ]] || { echo "$1 needs a value." >&2; exit 2; }; }

[[ $# -ge 1 ]] || usage
RATE="$1"; shift
CH=2; BYTES=4; SECS=10; WARM=0; LAT=120; STRICT=0; NETEM=""; PASS=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --channels) need "$@"; CH="$2"; shift 2 ;;
    --bytes) need "$@"; BYTES="$2"; shift 2 ;;
    --secs) need "$@"; SECS="$2"; shift 2 ;;
    --warmup) need "$@"; WARM="$2"; shift 2 ;;
    --latency) need "$@"; LAT="$2"; shift 2 ;;
    --strict) STRICT=1; shift ;;
    --netem) need "$@"; NETEM="$2"; shift 2 ;;
    --passphrase) need "$@"; PASS="$2"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; usage ;;
  esac
done
for v in "$RATE" "$CH" "$BYTES" "$SECS"; do
  [[ "$v" =~ ^[1-9][0-9]*$ ]] || { echo "Positive integer expected, got: $v" >&2; exit 2; }
done
for v in "$WARM" "$LAT"; do  # no leading zeros: bash arithmetic would read them as octal
  [[ "$v" =~ ^(0|[1-9][0-9]*)$ ]] || { echo "Non-negative integer expected, got: $v" >&2; exit 2; }
done
# The passphrase goes into the srt:// URI as it is, so only characters that need no escaping there.
[[ -z "$PASS" || "$PASS" =~ ^[A-Za-z0-9._~-]{10,79}$ ]] || { echo "--passphrase must be 10-79 characters out of A-Z a-z 0-9 . _ ~ -" >&2; exit 2; }
[[ "$(id -u)" -eq 0 ]] || { echo "Run as root (network namespaces need it)." >&2; exit 2; }
for bin in ip srt-live-transmit python3; do
  command -v "$bin" >/dev/null 2>&1 || { echo "Missing command: $bin (apt-get install srt-tools iproute2 python3)" >&2; exit 2; }
done

CHECK="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/pcmcheck.py"
LOG="$(mktemp -d /tmp/srt-rig.XXXXXX)"
NSA=srta; NSB=srtb; VA=srtva; VB=srtvb; IPA=10.202.0.1; IPB=10.202.0.2
# shellcheck disable=SC2329  # invoked by the EXIT trap
cleanup() {
  local ns
  for ns in "$NSA" "$NSB"; do ip netns pids "$ns" 2>/dev/null | xargs -r kill 2>/dev/null; done
  sleep 0.3
  for ns in "$NSA" "$NSB"; do ip netns pids "$ns" 2>/dev/null | xargs -r kill -9 2>/dev/null; ip netns del "$ns" 2>/dev/null; done
  ip link del "$VA" 2>/dev/null  # only still there if we stopped before it moved into its namespace
}
trap cleanup EXIT

ip netns del "$NSA" 2>/dev/null; ip netns del "$NSB" 2>/dev/null; ip link del "$VA" 2>/dev/null
if ! { ip netns add "$NSA" && ip netns add "$NSB"; }; then echo "Cannot create network namespaces." >&2; exit 2; fi
ip link add "$VA" type veth peer name "$VB" || { echo "Cannot create veth pair." >&2; exit 2; }
ip link set "$VA" netns "$NSA"; ip link set "$VB" netns "$NSB"
ip -n "$NSA" addr add "$IPA/24" dev "$VA"; ip -n "$NSB" addr add "$IPB/24" dev "$VB"
ip -n "$NSA" link set lo up; ip -n "$NSB" link set lo up
ip -n "$NSA" link set "$VA" up; ip -n "$NSB" link set "$VB" up
if [[ -n "$NETEM" ]]; then
  # shellcheck disable=SC2086  # NETEM is a tc argument list, word-splitting is intended
  ip netns exec "$NSA" tc qdisc add dev "$VA" root netem $NETEM || exit 2
  # shellcheck disable=SC2086
  ip netns exec "$NSB" tc qdisc add dev "$VB" root netem $NETEM || exit 2
fi

# SRT keeps one latency window of packets on each side, and its default buffers
# hold 8192 packets: past that the receiver drops what does not fit ("No room
# to store incoming packet"). Size them for 1.5 windows plus half a second,
# never below the defaults.
PKTS=$(( RATE * CH * BYTES / 1024 * (LAT * 3 / 2 + 500) / 1000 ))
[[ "$PKTS" -lt 8192 ]] && PKTS=8192
FC=$(( PKTS > 25600 ? PKTS : 25600 ))
Q="latency=$LAT&fc=$FC&rcvbuf=$(( PKTS * 1472 ))&sndbuf=$(( PKTS * 1472 ))"
[[ "$STRICT" -eq 1 ]] && Q+="&tlpktdrop=0"
[[ -n "$PASS" ]] && Q+="&pbkeylen=16&passphrase=$PASS"
QS="$Q"; [[ "$STRICT" -eq 1 ]] && QS+="&snddropdelay=-1"
FMT=(--rate "$RATE" --channels "$CH" --bytes "$BYTES")

# Receiver (listener) in namespace B; the checker only reads its pipe and
# leaves as soon as the judged window is complete.
timeout $((WARM + SECS + 60 + LAT / 1000)) ip netns exec "$NSB" srt-live-transmit -q -a:no "srt://:9000?mode=listener&$Q" file://con 2>"$LOG/rx.err" \
  | python3 "$CHECK" check "${FMT[@]}" --skip "$WARM" --seconds "$SECS" --idle $((10 + LAT / 1000)) >"$LOG/report.json" &
RX=$!
sleep 1
# Sender (caller) in namespace A. srt-live-transmit discards whatever it reads
# before the connection is up, so the generator starts 2 s late. -chunk 1024
# keeps one pcmcheck block per SRT packet (pipe writes of 1024 bytes are atomic).
{ sleep 2; python3 "$CHECK" gen "${FMT[@]}" --seconds $((WARM + SECS + 2 + (LAT + 999) / 1000)) 2>"$LOG/gen.err"; } \
  | timeout $((WARM + SECS + 60 + LAT / 1000)) ip netns exec "$NSA" srt-live-transmit -q -a:no -chunk:1024 file://con "srt://$IPB:9000?$QS" 2>"$LOG/tx.err"
wait "$RX"; rc=$?
# Nothing at all arrived: the connection was never set up (on a lossy link the
# handshake itself can time out). That is not a verdict on the data.
grep -q '"received_bytes": 0,' "$LOG/report.json" 2>/dev/null && rc=3

echo "== srt rate=${RATE}Hz channels=$CH bytes=$BYTES window=${SECS}s warmup=${WARM}s latency=${LAT}ms buffers=${PKTS}pkt strict=$STRICT netem='${NETEM:-none}' aes=$([[ -n "$PASS" ]] && echo 1 || echo 0) raw=$(( RATE * CH * BYTES * 8 / 1000 ))kbps =="
cat "$LOG/report.json" 2>/dev/null || echo "NO REPORT (checker did not finish)"
[[ "$rc" -eq 3 ]] && echo "No data arrived: the SRT connection was not established (see $LOG/tx.err). Run it again." >&2
echo "logs: $LOG"
exit "$rc"
