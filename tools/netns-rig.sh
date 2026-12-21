#!/usr/bin/env bash
# Two-endpoint test rig on ONE Linux host: two network namespaces joined by a
# veth pair, a JackTrip hub in one and a JackTrip client in the other, both on
# JACK dummy drivers (no audio hardware; the audio is silence). Prints whether
# both ends connected, the real per-direction packet rate / throughput measured
# on the veth, and JackTrip's own loss counters.
#
# This is the runnable check behind docs/requirements.md's "max ladder": raise
# <rate>/<bits> and re-run. Works on WSL2 (needs root).
#
# Usage:
#   sudo bash tools/netns-rig.sh <rate_hz> <bits> [options]
#
# Options:
#   --period N     JACK period in frames (default 128). One JackTrip packet
#                  carries one period: payload = 16 + N * 2ch * bits/8 bytes,
#                  so stereo float32 fits a 1500-byte MTU only up to N=182.
#   --secs N       measurement window in seconds (default 10)
#   --queue N      jacktrip -q, receive queue length in packets (default 8)
#   --mtu N        veth MTU (default 1500; raise it to try periods > 182)
#   --netem "ARGS" impair both veth ends, e.g. --netem "loss 1% delay 5ms"
#   --no-rt        run JACK and JackTrip without real-time priority
#   --gateway      put gateway/gateway.py in front of both JackTrip ends
#   --batch N      (gateway) packets compressed per tunnel frame (default 16)
#   --codec NAME   (gateway) none | zlib | wavpack (default zlib)
#
# Exit status: 0 if both ends logged "Received Connection from Peer!", else 1
# (2 for usage / environment errors).
#
# Timing note: the JACK dummy driver is the rig's only clock, and it loses time
# whenever a cycle wakes late. Two things make it read far below real time
# (26-55% seen on WSL2) without any fault in the transport: other CPU-heavy work
# on the same machine, and an idle VM whose vCPUs halt between timer ticks. The
# script therefore uses real-time priority by default and holds
# /dev/cpu_dma_latency at 0 for its lifetime.
set -u

usage() { sed -n '2,35p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }
need() { [[ $# -ge 2 ]] || { echo "$1 needs a value." >&2; exit 2; }; }

[[ $# -ge 2 ]] || usage
RATE="$1"; BITS="$2"; shift 2
PERIOD=128; SECS=10; QUEUE=8; MTU=1500; NETEM=""; USE_GW=0; BATCH=16; CODEC=zlib; RT=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --period) need "$@"; PERIOD="$2"; shift 2 ;;
    --secs) need "$@"; SECS="$2"; shift 2 ;;
    --queue) need "$@"; QUEUE="$2"; shift 2 ;;
    --mtu) need "$@"; MTU="$2"; shift 2 ;;
    --netem) need "$@"; NETEM="$2"; shift 2 ;;
    --no-rt) RT=0; shift ;;
    --gateway) USE_GW=1; shift ;;
    --batch) need "$@"; BATCH="$2"; shift 2 ;;
    --codec) need "$@"; CODEC="$2"; shift 2 ;;
    *) echo "Unknown argument: $1" >&2; usage ;;
  esac
done
for v in "$RATE" "$BITS" "$PERIOD" "$SECS" "$QUEUE" "$MTU" "$BATCH"; do
  [[ "$v" =~ ^[1-9][0-9]*$ ]] || { echo "Positive integer expected, got: $v" >&2; exit 2; }
done
case "$CODEC" in none|zlib|wavpack) ;; *) echo "--codec must be none, zlib or wavpack." >&2; exit 2 ;; esac
[[ "$(id -u)" -eq 0 ]] || { echo "Run as root (network namespaces need it)." >&2; exit 2; }
for bin in ip jackd jacktrip python3; do
  command -v "$bin" >/dev/null 2>&1 || { echo "Missing command: $bin (apt-get install jackd2 jacktrip iproute2 python3)" >&2; exit 2; }
done

GW="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)/gateway/gateway.py"
if [[ "$USE_GW" -eq 1 && ! -f "$GW" ]]; then echo "gateway not found: $GW" >&2; exit 2; fi

LOG="$(mktemp -d /tmp/netns-rig.XXXXXX)"
NSH=righ; NSC=rigc; VH=rigvh; VC=rigvc; IPH=10.201.0.1; IPC=10.201.0.2
PIDS=()
cleanup() {
  local p
  for p in "${PIDS[@]:-}"; do [[ -n "$p" ]] && kill "$p" 2>/dev/null; done
  sleep 0.5
  for p in "${PIDS[@]:-}"; do [[ -n "$p" ]] && kill -9 "$p" 2>/dev/null; done
  ip netns del "$NSH" 2>/dev/null
  ip netns del "$NSC" 2>/dev/null
  ip link del "$VH" 2>/dev/null  # only still there if we stopped before it moved into its namespace
}
trap cleanup EXIT

# Keep the dummy clock honest (see timing note above).
if [[ -w /dev/cpu_dma_latency ]]; then
  exec 9>/dev/cpu_dma_latency && printf '\0\0\0\0' >&9
fi
JACKD_RT=(--no-realtime); JT_RT=()
if [[ "$RT" -eq 1 ]]; then
  if chrt -f 1 true 2>/dev/null; then
    JACKD_RT=(--realtime -P 70); JT_RT=(--udprt)
  else
    echo "NOTE: real-time scheduling not permitted here; running without it." >&2
    RT=0
  fi
fi

ip netns del "$NSH" 2>/dev/null; ip netns del "$NSC" 2>/dev/null; ip link del "$VH" 2>/dev/null
if ! { ip netns add "$NSH" && ip netns add "$NSC"; }; then echo "Cannot create network namespaces." >&2; exit 2; fi
ip link add "$VH" type veth peer name "$VC" || { echo "Cannot create veth pair." >&2; exit 2; }
ip link set "$VH" netns "$NSH"; ip link set "$VC" netns "$NSC"
ip -n "$NSH" addr add "$IPH/24" dev "$VH"; ip -n "$NSC" addr add "$IPC/24" dev "$VC"
ip -n "$NSH" link set "$VH" mtu "$MTU"; ip -n "$NSC" link set "$VC" mtu "$MTU"
ip -n "$NSH" link set lo up; ip -n "$NSC" link set lo up
ip -n "$NSH" link set "$VH" up; ip -n "$NSC" link set "$VC" up
if [[ -n "$NETEM" ]]; then
  # shellcheck disable=SC2086  # NETEM is a tc argument list, word-splitting is intended
  ip netns exec "$NSH" tc qdisc add dev "$VH" root netem $NETEM || exit 2
  # shellcheck disable=SC2086
  ip netns exec "$NSC" tc qdisc add dev "$VC" root netem $NETEM || exit 2
fi

export JACK_NO_AUDIO_RESERVATION=1
ip netns exec "$NSH" jackd -n righub "${JACKD_RT[@]}" -d dummy -r "$RATE" -p "$PERIOD" >"$LOG/jackd_hub.log" 2>&1 & PIDS+=($!)
ip netns exec "$NSC" jackd -n rigcli "${JACKD_RT[@]}" -d dummy -r "$RATE" -p "$PERIOD" >"$LOG/jackd_cli.log" 2>&1 & PIDS+=($!)
sleep 2
ip netns exec "$NSH" env JACK_DEFAULT_SERVER=righub jacktrip -S "${JT_RT[@]}" -p 2 -b "$BITS" -q "$QUEUE" >"$LOG/hub.log" 2>&1 & PIDS+=($!)
sleep 2
if [[ "$USE_GW" -eq 1 ]]; then
  ip netns exec "$NSH" python3 "$GW" --role hub --bind-host 0.0.0.0 --local-tcp-port 24464 \
    --jacktrip-host 127.0.0.1 --jacktrip-tcp-port 4464 --tunnel-port 15000 \
    --codec "$CODEC" --batch "$BATCH" >"$LOG/gw_hub.log" 2>&1 & PIDS+=($!)
  ip netns exec "$NSC" python3 "$GW" --role client --bind-host 0.0.0.0 --local-tcp-port 4464 \
    --peer "$IPH:15000" --peer-tcp-port 24464 --tunnel-port 15001 \
    --codec "$CODEC" --batch "$BATCH" >"$LOG/gw_cli.log" 2>&1 & PIDS+=($!)
  sleep 2
  ip netns exec "$NSC" env JACK_DEFAULT_SERVER=rigcli jacktrip -C 127.0.0.1 "${JT_RT[@]}" -b "$BITS" -n 2 -q "$QUEUE" -B 24465 -I 1 >"$LOG/cli.log" 2>&1 & PIDS+=($!)
else
  ip netns exec "$NSC" env JACK_DEFAULT_SERVER=rigcli jacktrip -C "$IPH" "${JT_RT[@]}" -b "$BITS" -n 2 -q "$QUEUE" -I 1 >"$LOG/cli.log" 2>&1 & PIDS+=($!)
fi
sleep 4

stat() { ip netns exec "$NSC" cat "/sys/class/net/$VC/statistics/$1"; }
rb0=$(stat rx_bytes); tb0=$(stat tx_bytes); rp0=$(stat rx_packets); tp0=$(stat tx_packets); t0=$(date +%s.%N)
sleep "$SECS"
rb1=$(stat rx_bytes); tb1=$(stat tx_bytes); rp1=$(stat rx_packets); tp1=$(stat tx_packets); t1=$(date +%s.%N)

hub_ok=0; cli_ok=0
grep -aq "Received Connection from Peer!" "$LOG/hub.log" && hub_ok=1
grep -aq "Received Connection from Peer!" "$LOG/cli.log" && cli_ok=1
iostat="$(grep -a "send:" "$LOG/cli.log" | tail -1)"

echo "== rate=${RATE}Hz bits=$BITS period=$PERIOD queue=$QUEUE mtu=$MTU netem='${NETEM:-none}' gateway=$USE_GW rt=$RT load=$(cut -d' ' -f1 /proc/loadavg) =="
python3 - "$rb0" "$rb1" "$tb0" "$tb1" "$rp0" "$rp1" "$tp0" "$tp1" "$t0" "$t1" "$RATE" "$BITS" "$PERIOD" "$USE_GW" <<'PY'
import sys
rb0, rb1, tb0, tb1, rp0, rp1, tp0, tp1 = map(int, sys.argv[1:9])
t0, t1 = map(float, sys.argv[9:11])
rate, bits, period, use_gw = map(int, sys.argv[11:15])
dt = t1 - t0
ideal = rate / period
print(f"ideal: {ideal:.0f} pkt/s per direction, UDP payload {16 + period * 2 * (bits // 8)} B, raw audio {rate * bits * 2 / 1e6:.2f} Mbps per direction")
for name, b0, b1, p0, p1 in (("hub->client", rb0, rb1, rp0, rp1), ("client->hub", tb0, tb1, tp0, tp1)):
    pps = (p1 - p0) / dt
    line = f"{name}: {pps:9.1f} frames/s {(b1 - b0) * 8 / dt / 1e6:8.2f} Mbps avg_frame={(b1 - b0) / max(1, p1 - p0):.0f}B"
    if not use_gw:  # with the gateway the veth carries batched tunnel frames, not JackTrip packets
        line += f" ({pps / ideal * 100:.1f}% of real time)"
    print(line)
PY
echo "connected: hub=$hub_ok client=$cli_ok"
echo "jacktrip client stats (send under/over, recv under/over, prot lost/out-of-order/revived, total): ${iostat:-none}"
if [[ "$USE_GW" -eq 1 ]]; then
  echo "gateway hub:    $(grep -a "\[stats\]" "$LOG/gw_hub.log" | tail -1)"
  echo "gateway client: $(grep -a "\[stats\]" "$LOG/gw_cli.log" | tail -1)"
fi
echo "logs: $LOG"
[[ "$hub_ok" -eq 1 && "$cli_ok" -eq 1 ]]
