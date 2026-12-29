#!/usr/bin/env bash
# Cool-down experiment (spec v0.2, item 2): how long must a fanless Mac rest
# after heavy use before its speed is back to normal?
#
# 1. Measure a cool baseline: qwen3-4b at depth 0, spec settings, 7 repeats.
# 2. For each rest R (default 0, 30, 60, 120, 300 s): heat the Mac with
#    HEAT_MIN minutes of depth-8K load, rest R seconds, measure again.
# 3. Compare each measurement with the baseline. Medians use repeats 3-7,
#    the v0.2 warm-up rule (first 2 of 7 discarded); all 7 are kept.
# 4. Sustained curve: after a full cool-down rest, measure writing speed
#    (TG, depth 0) back to back for SUSTAINED_MIN minutes and log each result
#    with its time, to see how long the machine takes to settle.
#
# The thermal warning level (pmset -g therm) is recorded before every
# measurement. Keep the Mac plugged in, lid open, and close other apps.
# Settings can be overridden: LLAMA_BENCH, MODEL, HEAT_MIN, RESTS,
# COOL_START_MIN (rest before the baseline and the sustained curve),
# SUSTAINED_MIN (0 skips the curve), OUT.
set -euo pipefail

BENCH=${LLAMA_BENCH:-$HOME/tools/llama.cpp/llama-b13041/llama-bench}
MODEL=${MODEL:-$HOME/.cache/isometron/models/Qwen_Qwen3-4B-Instruct-2507-Q4_K_M.gguf}
HEAT_MIN=${HEAT_MIN:-5}
RESTS=${RESTS:-"0 30 60 120 300"}
COOL_START_MIN=${COOL_START_MIN:-10}
SUSTAINED_MIN=${SUSTAINED_MIN:-15}
OUT=${OUT:-$HOME/Documents/isometron-experiments/cooldown-$(date +%Y%m%d-%H%M%S)}
STD=(-ngl 999 -fa on -ctk f16 -ctv f16 -b 2048 -ub 512 -o json)

say() { printf '%s  %s\n' "$(date +%H:%M:%S)" "$*" | tee -a "$OUT/progress.txt"; }

[ -x "$BENCH" ] || { echo "llama-bench not found at $BENCH (set LLAMA_BENCH)"; exit 2; }
[ -f "$MODEL" ] || { echo "model not found at $MODEL (set MODEL)"; exit 2; }
mkdir -p "$OUT"
pmset -g batt | grep -q "AC Power" || say "WARNING: not on AC power; results may be affected."
if ps -A -o args= | grep -E "llama-server|ollama runner|LM Studio Helper" | grep -vq grep; then
	say "WARNING: another model server seems to be running; quit it for clean results."
fi
{
	echo "machine: $(sysctl -n machdep.cpu.brand_string), $(($(sysctl -n hw.memsize) / 1073741824)) GB, macOS $(sw_vers -productVersion)"
	echo "llama-bench: $("$BENCH" --version 2>&1 | head -1)"
	echo "model: $(basename "$MODEL")"
	echo "heat: ${HEAT_MIN} min of depth-8K load before each rest; rests: $RESTS s; start rest: ${COOL_START_MIN} min; sustained curve: ${SUSTAINED_MIN} min"
} >"$OUT/setup.txt"
cat "$OUT/setup.txt"

caffeinate -dimsu -w $$ &

measure() { # label
	pmset -g therm >"$OUT/$1.therm.txt" 2>&1 || true
	"$BENCH" -m "$MODEL" -p 512 -n 128 -d 0 -r 7 "${STD[@]}" >"$OUT/$1.json" 2>"$OUT/$1.log"
}

heat() {
	local end=$(($(date +%s) + HEAT_MIN * 60))
	while [ "$(date +%s)" -lt "$end" ]; do
		"$BENCH" -m "$MODEL" -p 512 -n 128 -d 8192 -r 3 "${STD[@]}" >/dev/null 2>&1
	done
}

if [ "$COOL_START_MIN" -gt 0 ]; then
	say "Resting ${COOL_START_MIN} min so the Mac starts cool"
	sleep $((COOL_START_MIN * 60))
fi
say "Measuring the cool baseline"
measure baseline
for r in $RESTS; do
	say "Heating for ${HEAT_MIN} min"
	heat
	say "Resting ${r} s"
	sleep "$r"
	say "Measuring after a ${r} s rest"
	measure "rest-$r"
done

if [ "$SUSTAINED_MIN" -gt 0 ]; then
	say "Resting ${COOL_START_MIN} min before the sustained curve"
	sleep $((COOL_START_MIN * 60))
	say "Sustained curve: writing speed back to back for ${SUSTAINED_MIN} min"
	start=$(date +%s)
	end=$((start + SUSTAINED_MIN * 60))
	echo "seconds,tg_tps,cpu_speed_limit" >"$OUT/sustained.csv"
	while [ "$(date +%s)" -lt "$end" ]; do
		t=$(($(date +%s) - start))
		tps=$("$BENCH" -m "$MODEL" -p 0 -n 128 -d 0 -r 1 "${STD[@]}" 2>>"$OUT/sustained.log" |
			/usr/bin/python3 -c 'import json,sys; print(round(json.load(sys.stdin)[0]["avg_ts"],2))')
		lim=$(pmset -g therm 2>/dev/null | sed -n 's/.*CPU_Speed_Limit *= *\([0-9]*\).*/\1/p')
		echo "$t,$tps,${lim:-}" >>"$OUT/sustained.csv"
	done
fi

say "Done. Summary:"
/usr/bin/python3 - "$OUT" "$RESTS" <<'PY' | tee "$OUT/summary.txt"
import json, statistics as st, sys, re
out, rests = sys.argv[1], sys.argv[2].split()
def load(label):
    rows = json.load(open(f"{out}/{label}.json"))
    d = {}
    for r in rows:
        kind = "pp" if r["n_prompt"] > 0 else "tg"
        s = r["samples_ts"]
        d[kind] = {"samples": s, "median": st.median(s[2:]), "drift": (s[-1] - s[2]) / st.median(s[2:]) * 100}
    therm = open(f"{out}/{label}.therm.txt").read()
    m = re.search(r"CPU_Speed_Limit\s*=\s*(\d+)", therm)
    d["speed_limit"] = m.group(1) + "%" if m else "-"
    return d
base = load("baseline")
print(f"{'measurement':14} {'PP t/s':>9} {'vs cool':>8} {'TG t/s':>8} {'vs cool':>8} {'PP drift':>9} {'CPU limit':>10}")
for label in ["baseline"] + [f"rest-{r}" for r in rests]:
    d = load(label)
    pp, tg = d["pp"], d["tg"]
    vs = lambda k: "" if label == "baseline" else f"{(d[k]['median'] / base[k]['median'] - 1) * 100:+.1f}%"
    print(f"{label:14} {pp['median']:9.1f} {vs('pp'):>8} {tg['median']:8.2f} {vs('tg'):>8} {pp['drift']:+8.1f}% {d['speed_limit']:>10}")
print("\nMedians use repeats 3-7 (v0.2 warm-up rule). 'PP drift' is repeat 7 vs repeat 3.")
print("Pick the shortest rest whose PP and TG are within about 2% of the cool baseline.")
import os
p = f"{out}/sustained.csv"
if os.path.exists(p):
    rows = [l.split(",") for l in open(p).read().split()[1:]]
    pts = [(int(a), float(b)) for a, b, *_ in rows]
    if pts:
        first = st.median([v for t, v in pts if t < 60] or [pts[0][1]])
        print("\nSustained curve (writing speed, depth 0), per minute vs the first minute:")
        for m in range(0, pts[-1][0] // 60 + 1):
            vals = [v for t, v in pts if m * 60 <= t < (m + 1) * 60]
            if vals:
                med = st.median(vals)
                print(f"  minute {m + 1:2}: {med:7.2f} t/s  {(med / first - 1) * 100:+5.1f}%")
PY
echo "Raw files: $OUT"
