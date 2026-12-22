#!/usr/bin/env bash
# Bit-exact check of an N-party SRT mesh on ONE Linux host: N network
# namespaces on one bridge. Every node sends a pcmcheck stream to each of the
# other nodes and judges the ones it receives, so there are N*(N-1) one-way
# SRT connections: the shape of a call in which everybody hears everybody and
# nothing is mixed on the way. Same method as tools/srt-rig.sh, with the same
# SRT latency, buffer and packet settings (no encryption option here).
#
# Usage:
#   sudo bash tools/srt-mesh-rig.sh <rate_hz> [options]
#
# Options:
#   --peers N        number of nodes, 2-16 (default 3; 2 is a two-way call)
#   --secs N         length of the judged window in seconds (default 10)
#   --warmup N       seconds of lead-in before the judged window (default 2)
#   --latency MS     SRT latency (default 120)
#   --netem "ARGS"   impair every node's uplink, e.g. --netem "loss 1% delay 10ms".
#                    Each direction of each pair crosses exactly one impaired
#                    hop (the sender's), like the two veth ends of srt-rig.sh.
#                    All streams of a node share that hop, so the rig gives
#                    netem a long queue (limit 1000000) unless ARGS sets one.
#
# The streams are 32-bit stereo. Each has its own generator; node i's streams
# use seed i, so a stream from another sender would not pass as node i's.
#
# Exit status: 0 only if every stream arrived intact, once, in order and at
# the stated rate (the window took no longer than --secs + 1 % + 0.2 s);
# 1 if any did not; 3 if a stream never connected - then the run is no verdict
# (it normally stops within 15 s, before the others are judged): run it again;
# 2 for usage / environment errors.
#
# Everything runs on this host: N*(N-1) generators, checkers and pairs of
# srt-live-transmit. When the host cannot keep up, streams fail or run slow
# and that says nothing about SRT; the load average is printed for that
# reason. Each checker keeps one delay per block and needs about 50 bytes per
# block when it reports (30 min at 768 kHz: roughly 0.5 GB per stream).
# Do not run two rigs at once: starting one removes the other's namespaces.
set -u

usage() { sed -n '2,37p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
need() { [[ $# -ge 2 ]] || { echo "$1 needs a value." >&2; exit 2; }; }

[[ $# -ge 1 ]] || usage
RATE="$1"; shift
N=3; SECS=10; WARM=2; LAT=120; NETEM=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --peers) need "$@"; N="$2"; shift 2 ;;
    --secs) need "$@"; SECS="$2"; shift 2 ;;
    --warmup) need "$@"; WARM="$2"; shift 2 ;;
    --latency) need "$@"; LAT="$2"; shift 2 ;;
    --netem) need "$@"; NETEM="$2"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; usage ;;
  esac
done
for v in "$RATE" "$SECS"; do
  [[ "$v" =~ ^[1-9][0-9]*$ ]] || { echo "Positive integer expected, got: $v" >&2; exit 2; }
done
[[ "$N" =~ ^[1-9][0-9]?$ && "$N" -ge 2 && "$N" -le 16 ]] || { echo "--peers must be 2-16, got: $N" >&2; exit 2; }
for v in "$WARM" "$LAT"; do  # no leading zeros: bash arithmetic would read them as octal
  [[ "$v" =~ ^(0|[1-9][0-9]*)$ ]] || { echo "Non-negative integer expected, got: $v" >&2; exit 2; }
done
[[ "$(id -u)" -eq 0 ]] || { echo "Run as root (network namespaces need it)." >&2; exit 2; }
for bin in ip tc srt-live-transmit python3; do
  command -v "$bin" >/dev/null 2>&1 || { echo "Missing command: $bin (apt-get install srt-tools iproute2 python3)" >&2; exit 2; }
done
# netem queues 1000 packets unless told otherwise. One node's uplink carries N-1 streams,
# so a long delay overflows that and drops packets nobody asked to drop.
[[ -z "$NETEM" || "$NETEM" == *limit* ]] || NETEM="$NETEM limit 1000000"

CHECK="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/pcmcheck.py"
LOG="$(mktemp -d /tmp/srt-mesh-rig.XXXXXX)"
BR=srtmbr
rig_namespaces() { ip netns list 2>/dev/null | awk '$1 ~ /^srtm/ {print $1}'; }
# shellcheck disable=SC2329  # also invoked by the EXIT trap
cleanup() {
  local ns
  for ns in $(rig_namespaces); do ip netns pids "$ns" 2>/dev/null | xargs -r kill 2>/dev/null; done
  sleep 0.3
  for ns in $(rig_namespaces); do ip netns pids "$ns" 2>/dev/null | xargs -r kill -9 2>/dev/null; ip netns del "$ns" 2>/dev/null; done
}
trap cleanup EXIT
cleanup  # leftovers of an earlier run, whatever its --peers was

# One bridge in a namespace of its own; every node hangs off it by a veth pair.
# shellcheck disable=SC2015  # the || branch exits: it is the error path of the whole chain
ip netns add "$BR" && ip -n "$BR" link add br0 type bridge && ip -n "$BR" link set br0 up \
  || { echo "Cannot create the bridge namespace." >&2; exit 2; }
for i in $(seq 1 "$N"); do
  ip link del "srtmv$i" 2>/dev/null  # only there if an earlier run stopped before moving it
  # shellcheck disable=SC2015
  ip netns add "srtm$i" \
    && ip link add "srtmv$i" type veth peer name "srtmb$i" \
    && ip link set "srtmv$i" netns "srtm$i" && ip link set "srtmb$i" netns "$BR" \
    && ip -n "$BR" link set "srtmb$i" master br0 && ip -n "$BR" link set "srtmb$i" up \
    && ip -n "srtm$i" addr add "10.203.0.$i/24" dev "srtmv$i" \
    && ip -n "srtm$i" link set lo up && ip -n "srtm$i" link set "srtmv$i" up \
    || { echo "Cannot set up node $i (namespace, veth pair or bridge port)." >&2; exit 2; }
  if [[ -n "$NETEM" ]]; then
    # shellcheck disable=SC2086  # NETEM is a tc argument list, word-splitting is intended
    ip netns exec "srtm$i" tc qdisc add dev "srtmv$i" root netem $NETEM || exit 2
  fi
done

# SRT buffers sized from the rate and the latency, as in srt-rig.sh.
PKTS=$(( RATE * 8 / 1024 * (LAT * 3 / 2 + 500) / 1000 ))
[[ "$PKTS" -lt 8192 ]] && PKTS=8192
FC=$(( PKTS > 25600 ? PKTS : 25600 ))
Q="latency=$LAT&fc=$FC&rcvbuf=$(( PKTS * 1472 ))&sndbuf=$(( PKTS * 1472 ))"
FMT=(--rate "$RATE" --channels 2 --bytes 4)
T=$((WARM + SECS + 60 + LAT / 1000))

# Stream i-j: node i calls node j's listener on port 9000+i.
RX=(); NAME=()
for j in $(seq 1 "$N"); do for i in $(seq 1 "$N"); do
  [[ "$i" -eq "$j" ]] && continue
  timeout "$T" ip netns exec "srtm$j" srt-live-transmit -q -a:no "srt://:$((9000 + i))?mode=listener&$Q" file://con 2>"$LOG/rx.$i-$j.err" \
    | python3 "$CHECK" check "${FMT[@]}" --seed "$i" --skip "$WARM" --seconds "$SECS" --idle $((10 + LAT / 1000)) >"$LOG/report.$i-$j.json" &
  RX+=($!); NAME+=("$i-$j")
done; done
sleep 1
for i in $(seq 1 "$N"); do for j in $(seq 1 "$N"); do
  [[ "$i" -eq "$j" ]] && continue
  { sleep 2; python3 "$CHECK" gen "${FMT[@]}" --seed "$i" --seconds $((WARM + SECS + 2 + (LAT + 999) / 1000)) 2>"$LOG/gen.$i-$j.err"; } \
    | timeout "$T" ip netns exec "srtm$i" srt-live-transmit -q -a:no -chunk:1024 file://con "srt://10.203.0.$j:$((9000 + i))?$Q" 2>"$LOG/tx.$i-$j.err" &
done; done

# A stream that never connects gives up after the checker's idle time (10 s +
# latency). Do not sit through the whole window for the others in that case.
sleep $((13 + LAT / 1000))
for name in "${NAME[@]}"; do
  if grep -q '"received_bytes": 0,' "$LOG/report.$name.json" 2>/dev/null; then
    echo "Stream $name never connected (see $LOG/tx.$name.err). The other streams were not judged. Run it again." >&2
    exit 3
  fi
done

ok=0; bad=0; slow=0; noconn=0; SLOW=()
for k in "${!RX[@]}"; do
  wait "${RX[$k]}"; r=$?
  rep="$LOG/report.${NAME[$k]}.json"
  if [[ "$r" -ne 0 ]]; then
    if grep -q '"received_bytes": 0,' "$rep" 2>/dev/null; then noconn=$((noconn + 1)); else bad=$((bad + 1)); fi
  elif python3 -c 'import json, sys; sys.exit(json.load(open(sys.argv[1]))["elapsed_s"] > int(sys.argv[2]) * 1.01 + 0.2)' "$rep" "$SECS"; then
    ok=$((ok + 1))
  else  # every block is there, but the window took longer than it should: not the stated rate
    slow=$((slow + 1)); SLOW+=("${NAME[$k]}")
  fi
done

echo "== srt-mesh peers=$N streams=$((N * (N - 1))) rate=${RATE}Hz window=${SECS}s warmup=${WARM}s latency=${LAT}ms buffers=${PKTS}pkt netem='${NETEM:-none}' raw=$(( RATE * 64 / 1000 ))kbps/stream load=$(cut -d' ' -f1 /proc/loadavg) =="
for name in "${NAME[@]}"; do
  echo "$name $(cat "$LOG/report.$name.json" 2>/dev/null || echo 'NO REPORT (checker did not finish)')"
done
echo "exact=$ok failed=$bad slow=$slow not-connected=$noconn"
[[ "$slow" -gt 0 ]] && echo "Slower than the stated rate (elapsed_s above ${SECS}s + 1% + 0.2s): ${SLOW[*]}. This host could not keep up." >&2
rc=0
[[ "$noconn" -gt 0 ]] && rc=3
[[ $((bad + slow)) -gt 0 ]] && rc=1
[[ "$rc" -eq 3 ]] && echo "Some streams never connected (see $LOG/tx.*.err). Run it again." >&2
echo "logs: $LOG"
exit "$rc"
