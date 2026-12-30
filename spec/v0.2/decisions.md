# Spec v0.2: decisions log (working draft)

*Started December 26, 2026. Each decision records what changes, why, and the evidence, so spec v0.2's "Changes from v0.1" section and the public issues can be written from it.*

**Why v0.2 now:** fix measurement shortcomings found in real runs before submissions grow, even though v0.2 results won't be compared with v0.1 results. Every machine is re-run under v0.2; v0.1 results stay on the site, labelled v0.1.

**Transparency:** every change is listed in spec v0.2 with its reason and evidence; the evidence (sample tables, experiment scripts and their raw output) is published in this repository; each change gets a public issue for comment before v0.2 is final; the site's Methodology page says what changed.

## The list

| # | Item | Status |
|---|---|---|
| 1 | Warm-up | **Decided** |
| 2 | Heat: 60 s cool-down before each measurement | **Decided** |
| 2b | Sustained speed (10 min) as its own metric | **Decided** |
| 3 | "Slowed during measurement" note (5%), hardware reports where reliable | **Decided** |
| 4 | Run order: sustained test first, then models; depths 0, 8K, 32K | **Decided** |
| 5 | Raw log: leave out two named debug line types, record their counts | **Decided** |
| 6 | 64K depth | **Later** (not in v0.2) |
| 6b | Versioning: additions keep existing measurements comparable | **Decided** |
| 7 | Partial offload | **Later** (an addition; own design) |
| 8 | Q8_0 quantization | **Later** (an addition) |
| 9 | Keep the six models; written admission policy for new ones | **Decided** |
| 10 | Record power and temperature where readable, labelled by scope; no efficiency ranking yet | **Decided** |
| 11 | Memory per depth (from the log); time to first token as a defined calculation | **Decided** |
| 12 | Concurrent users | **Later** (an addition; own design) |
| 14 | Predict "did not fit" per depth from published memory needs | **Decided** |
| 13 | Pin llama.cpp v1.2.0 (b13368); pin stable releases only | **Decided** (subject to a compatibility check) |
| 15 | Threads: llama.cpp's default, capped at the CPUs the process may use | **Decided** (correction from the reference runs) |

## 1. Warm-up — decided 2026-12-26

**Change:** each measurement runs 7 repeats; the first 2 are warm-up and discarded from the median and standard deviation, but kept in the result file. (v0.1: 1 warm-up run by llama-bench, then 5 measured repeats.)

**Why:** the first measured repeat often comes in low, and at long context on Apple Silicon so can the second.

**Evidence** (58 measurements from v0.1 runs: M4 MacBook Air, RTX 4090, 2× RTX 5090, Raspberry Pi 5):
- RTX 4090: first repeat 3–8% below the median in most PP measurements, e.g. qwen3-4b depth 0: 19,316, 20,606, 20,673, 20,705, 20,362 t/s.
- M4 MacBook Air, qwen3-4b PP at 32K: first repeat 36–39% low; once the second was still low: 44.9, 60.6, 70.0, 70.0, 70.6 t/s.
- 2× RTX 5090 and the Pi showed no ramp.

**Options considered:** 6 repeats discarding 1 (misses the Mac's 32K ramp); repeat until stable (variable length, harder to state and check). Chosen for being one fixed rule that covers every case seen.

**Cost:** 7 repeats instead of 5 (+40% repeats), but much less than 40% more time at depth: llama-bench fills the context once and restores the saved context before later repeats (item 6), so the 2 extra repeats add only their own run time. Computed from the measured speeds on the M4 MacBook Air (qwen3-4b, llama.cpp v1.2.0): about 10 s on a 39 s measurement at depth 0, about 35 s on a 20-minute measurement at 32K. *(Corrected 2026-12-30: the first version said "about 40% more measuring time per measurement".)*

## 2. Heat: cool-down — decided 2026-12-26

**Change:** a **60-second pause before each measurement** (each depth of each model), on every machine. (v0.1: none; measurements ran back to back.)

**Why:** on fanless machines, results depended on what ran before: run order and prior use, not the machine. Same machine, same model: qwen3-4b depth 0 measured 271 / 34.4 t/s (PP / TG) right after a 28-minute run, 317 / 36.3 on a cool machine (−14% / −5%). Within a measurement, values sank across repeats on the Mac (PP 156.9 → 146.8 over 5 repeats at 8K). Machines with fans (RTX 4090, 2× RTX 5090, Pi 5) showed no such effect.

**Not hidden:** throttling during a measurement stays in the numbers; every machine gets the same pause, so cooled machines gain nothing relative to others. Heat is reported deliberately instead, as sustained speed (2b).

**Options considered:** pause only on fanless machines (detection is guesswork, two rules); wait for a temperature baseline (not portable: macOS needs admin rights). Maintainer's question considered: "isn't slowing down under heat valuable data?" Yes, so it becomes its own labelled metric rather than uncontrolled noise.

**Experiment** (`experiments/cooldown/cooldown-mac.sh`, M4 MacBook Air 16 GB, llama.cpp b13041, qwen3-4b depth 0; raw output in `experiments/cooldown/results-m4-macbook-air-20261226/`): after 5 minutes of depth-8K load, then a rest, compared with a cool baseline (317.7 PP / 36.13 TG t/s; medians of repeats 3–7):

| Rest | PP vs cool | TG vs cool |
|---|---|---|
| 0 s | −18.9% | −12.0% |
| 30 s | +0.2% | +0.5% |
| 60 s | +0.3% | +1.6% |
| 120 s | +0.3% | −0.7% |
| 300 s | 0.0% | +0.8% |

30 s recovered the medians only because the two discarded warm-up repeats were still low (292.9, 297.1, then 312.4, 317.8 …); 60 s left no residue. **Chosen: 60 s**, before each depth rather than each model, because the slowdown begins after about 3–4 minutes of continuous load (2b) and one model's depths together often run longer.

**Cost:** three 60-second pauses per model: 3 minutes, 18 minutes for all six models, plus 1 minute before the sustained test. Measured on the M4 MacBook Air (llama.cpp v1.2.0): qwen3-4b took 25 min 36 s in all, of which 3 minutes were pauses; qwen3.5-9b 14 min 22 s.

**Known limit:** a single long measurement (e.g. 32K on a slow machine) can itself run past 3–4 minutes and slow down partway. That stays in the numbers as real behaviour; flagging it is item 3.

## 2b. Sustained speed — decided 2026-12-28

**Change:** a new, separately labelled metric. Once per machine, with qwen3-4b (the smallest standard model), after the usual 60-second pause: writing speed (TG, depth 0, 128 tokens per run) measured back to back for **10 minutes**. Reported as the **sustained speed** (median of the last minute) and the **drop** from the first minute (%). Not used in the short-burst comparisons; shown alongside them.

**Why:** heat is real information for buyers (maintainer: "if a machine heats up and slows down, isn't that valuable to users?"). Reported deliberately and labelled, rather than leaking into every number depending on run order.

**Evidence** (same experiment, writing speed from cool, back to back, per minute): minutes 1–3 at 36.5 t/s; minute 4 −2%; minute 5 −11%; minute 10 −16%; minute 15 −18.5% and still easing. 10 minutes shows most of the effect; 15 would add 5 minutes to every run for 2.5 points more.

**Cost:** about 11 minutes per run (measured: the 60-second pause and 10 min 1 s of runs, on both the M4 MacBook Air and an A100).

## 3. Detecting throttling — decided 2026-12-28

**Change:**
- **A "slowed during measurement" note** on any measurement where **repeat 7 is more than 5% below repeat 3, and repeats 6 and 7 are both below repeats 3 and 4** (a steady slide, not one low repeat amid scatter). The result is **shown with the note and stays in comparisons**: unlike "unstable", the numbers are consistent and reflect real behaviour under that load.
- **Hardware throttle reports recorded where reliable**, before and after each measurement, as supporting evidence in the result file: NVIDIA's clock-throttle reasons (`nvidia-smi`), the Raspberry Pi's throttle flags (`vcgencmd get_throttled`). macOS has none that work without admin rights, so there the note rests on the numbers alone, and the methodology says so.

**Why:** with warm-up repeats discarded and a cool-down before each measurement, a measurement should be flat; a steady slide means the machine slowed during it (most likely a long measurement on a fanless machine).

**Evidence:** macOS's thermal readout (`pmset -g therm`, readable without admin rights) reported "no thermal warning recorded" at every step of the cool-down experiment, including while the Mac ran 19% slower. In v0.1 data, the Mac at 8K slid 5.4% over repeats 3–5 (155.2, 151.9, 146.8); cool measurements drifted ±0.3% (Mac) and scattered a few percent without a steady fall (RTX 4090).

**Options considered:** exclude such measurements from comparisons like "unstable" (rejected: it would hide real behaviour); a lower threshold (more false alarms on noisier machines).

## 4. Run order — decided 2026-12-28

**Change:** the sustained-speed test (2b) runs **first**, after the 60-second pause, before any model. Then each model in turn, depths 0, 8K, 32K, with the 60-second pause before each depth.

**Why:** with a pause before every measurement, the order of models and depths no longer changes the numbers (60 s recovers fully after 5 minutes of load). The sustained test needs the same starting state on every machine to be comparable; at the end of a long run the machine's body has been heated for up to an hour, which the cool-down experiment didn't cover.

**Cost:** the first model result appears about 11 minutes later.

## 5. Raw log size — decided 2026-12-28

**Change:** the raw log is the runtime's full output **except two named kinds of verbose debug line**, which are left out and **counted** in the result file:
- `llama_graph_n_input_tensors: …` (llama.cpp's compute-graph wiring, repeated for every test);
- `create_tensor: loading tensor …` (one line per weight tensor as the model loads).

(v0.1 §7: "the runtime's full output".)

**Why:** these two line types are 75–92% of every raw log (15 result files, v0.1). In one qwen3-4b file: 6,696 graph lines (882 distinct, ~1,050 KB) and 1,857 tensor-loading lines (~94 KB); everything else ~92 KB. v0.2's 7 repeats would add ~40% more. Nothing used by any check or label is in them: layers offloaded, flash attention, backend, warnings and errors are all in the remaining lines.

**Why not turn off verbose mode:** the CLI runs llama-bench with `-v` because that's how the layers actually put on the GPU and the actual flash-attention setting are seen (§7 "settings actually used"; the CPU-fallback check depends on them).

**Options considered:** compress only (stored data stays large); turn off verbose mode (loses required readings).

**Effect:** a qwen3-4b result file goes from ~1.3 MB to ~95 KB. Anyone can reproduce the full log by running the same command.

**Sustained file (correction, 2026-12-30):** the sustained test starts llama-bench once per 128-token run (without `-v`): 143 times on the M4 MacBook Air, 233 on the A100, and every run prints the same start-up lines. In the M4 MacBook Air's reference run (llama.cpp v1.2.0, Metal), the sustained file was 558,814 bytes, of which the raw log was 538,875: 54 Metal start-up lines (40 of them `ggml_metal_library_compile_all: …`, 11 `ggml_metal_device_init: …`) repeated for each of its 143 runs, about 3.8 KB per run. So in a sustained file the raw log keeps the **first run's full output**; later runs' output is left out and **counted**, in the same `log_omitted` record, as `sustained_runs_after_first`. A later run that **fails** keeps its output, so errors stay visible. The file drops to about 24 KB (computed: the same file with one run's output). Options considered: keep every run (the file is ~95% repeated lines); keep no run output (loses the backend's start-up lines, which show what the sustained test actually ran on).

## 6. 64K depth — deferred 2026-12-28

**Decision:** not in v0.2.

**Why:** the context cache doubles from 32K to 64K, so many more machines would record "did not fit", and on slow machines 64K would cost about an hour per model (below).

**Time (corrected 2026-12-30).** The first version of this item **was wrong**. It assumed llama-bench refills the context before every repeat, so that each depth meant 16 fills (2 tests × (1 warm-up + 7 repeats)), and **estimated ~77 minutes per model at 32K** on the M4 MacBook Air (and "~1 hour in v0.1"). Measured with llama.cpp v1.2.0: qwen3-4b at 32K took **20 minutes** on the M4 MacBook Air, and **26 minutes for the whole model** (25 min 36 s, three depths and three pauses). llama-bench fills the context once and restores the saved context before later repeats: `state_read_meta: cell_count = 32768` appears 13 times in that measurement's log. Fill time per depth, estimated from v0.1 PP at 0/8K/32K (1/PP fitted linearly in depth):

| Machine | Fill 32K | Fill 64K |
|---|---|---|
| M4 MacBook Air, qwen3-4b | ~4.8 min | ~16 min (PP ~39 t/s at 64K) |
| RTX 4090, gemma4-26b-a4b | ~6 s | ~12 s |

Scaling the measured 32K time by that fill-time ratio (~16 / ~4.8 min, ≈3.3×), 64K would take about 20 × 3.3 ≈ 66 minutes, **about an hour per model** on that Mac (the first version said "about 4 hours", from the wrong 32K figure). The decision stands for the reasons above: memory doubles, many machines would record "did not fit", and about an hour per model on slow machines. It is an addition (6b), so it can come later without re-runs.

## 6b. Versioning: additions keep comparability — decided 2026-12-28

**Change** (§11): a later version that **only adds** something (a depth, a metric, a model, a recorded field) and **doesn't change how existing measurements are made** keeps those measurements comparable with the previous version's. A version that changes how measurements are made (as v0.2 does) starts a new comparison group, and machines are re-run.

**Why:** without it, every addition (64K, power, a new model) would force every machine to re-run and throw away existing results. v0.2 re-runs everything once because it changes how measuring works; later additions shouldn't have to.

## 7. Partial offload — deferred 2026-12-28

**Decision:** not in v0.2; models that don't fit in GPU memory stay "did not fit".

**Why:** useful (mid-range GPUs and larger models), but it needs its own design: an exact rule for how many layers go on the GPU (the most that fits, found by search), results that depend on the CPU and RAM as much as the GPU, long CPU-bound runs, and a separate label. It's a pure addition, so under 6b it can come later without re-runs.

## 8. Q8_0 quantization — deferred 2026-12-28

**Decision:** not in v0.2.

**Why:** Q8_0 is about twice the size of Q4_K_M and writes at roughly half its speed (writing is memory-bandwidth bound), so most of what it would show follows from Q4_K_M speed and file size. It only suits the small dense models (qwen3-4b ~4.3 GB, qwen3.5-9b ~9.5 GB), costs ~14 GB more download and two more models per run, and fixes no measurement problem. It's an addition, so it can come later without re-runs.

## 9. Models — decided 2026-12-28

**Decision:** v0.2 keeps the six v0.1 models and files. New models are added later, as additions (6b), when they meet a **written admission policy**:
1. open weights, under a licence that allows benchmarking and redistribution;
2. a stable GGUF file that has existed for at least a few weeks (early files are often re-uploaded with fixes);
3. supported by the pinned llama.cpp build;
4. it fills a memory size not yet covered, or it is widely used.

**Why:** a model added later costs the same runs as one added now (each machine runs it once), so v0.2 doesn't need to wait on new models; very new models often need a newer llama.cpp and their files change in the first weeks. Candidates noted (from third-party trackers, not yet checked against model cards): Qwen4-35B-A3B (MoE, 35B total / ~3B active, Apache 2.0, released 3 December 2026), DeepSeek-V4.1-Flash, Mistral 5 Flash (restrictive licence). A 70B-class dense model stays a candidate (a bandwidth reference, ~42 GB at Q4, only large machines).

## 10. Power and temperature — decided 2026-12-28

**Change:** before and after each measurement, record power and temperature **where the platform reports them without admin rights**, each labelled with its **scope**, as supporting data in the result file:
- NVIDIA: GPU card power and GPU temperature (`nvidia-smi`);
- MacBook on AC power: whole-computer input power (macOS battery telemetry, `SystemPowerIn`); no chip temperature without admin rights;
- Raspberry Pi 5: board power rails and chip temperature (`vcgencmd`);
- other machines (e.g. Mac mini / Studio): none.

**No efficiency ranking (tokens per watt) in v0.2.** The readings have different scopes (a GPU card alone vs a whole computer), so dividing by them and ranking would compare unlike things. A later version can define a common scope (ideally whole-computer power, which for GPUs needs an external meter) and add efficiency as an addition.

**Cost:** nearly none: item 3 already reads `nvidia-smi` and `vcgencmd` around each measurement.

## 11. Memory and time to first token — decided 2026-12-28

**Memory (change):** each result file records, per depth, the memory llama.cpp reserves, read from its log: model buffers, context (KV) cache and working (compute) buffers, and their total. Labelled "memory reserved by llama.cpp": precise and the same across machines for the same file and settings, but not the operating system's peak and not including other apps.

Example (M4 MacBook Air, qwen3-4b, v0.1 log): model 2,680 MiB; context cache 72 / 1,224 / 4,680 MiB at 0 / 8K / 32K; working buffers ~350 MiB; total ~3.3 / ~4.5 / ~8.1 GB.

**Time to first token (definition, no new measurement):** prompt tokens ÷ PP at that depth. E.g. a 512-token prompt on that Mac: ~1.6 s in a fresh conversation (PP 317 t/s), ~7.3 s at 32K (PP 70 t/s). The spec states the formula; the site may show it.

**Cost:** none extra: the lines are in the kept part of the log (item 5).

## 12. Concurrent users — deferred 2026-12-28

**Decision:** not in v0.2.

**Why:** it serves people sharing one model (small teams, servers) rather than the single-user case v0.2 is about; it needs its own design (number of users, prompt and answer lengths, depths), more run time, a context cache per user (smaller machines mostly "did not fit"), and new charts and comparison rules. It's an addition, so it can come later without re-runs.

## 13. Pinned llama.cpp build — decided 2026-12-28

**Change:** v0.2 pins **llama.cpp v1.2.0** (released 16 December 2026; daily build **b13368**), replacing v0.1's b13041 (a daily build from 7 December that reports itself as "1.1.1-dev").

**Pinning policy (new):** each spec version pins the newest **stable** llama.cpp release that passes the compatibility check when the version is finalised, never a daily build. If a newer stable release is out when v0.2 is finalised, the policy applies to it.

**Compatibility check** (before finalising): all six standard models run; the CLI still reads the log lines it depends on (layers offloaded, flash attention, memory, the two omitted debug line types); no backend we use (Metal, CUDA, CPU) is broken or clearly slower.

**Why:** llama.cpp now publishes stable, versioned releases alongside daily builds; a tested release is a sounder base for a benchmark everyone must use, and package managers track stable releases, so more people will already have the pinned build. Changing builds forces a re-run, and v0.2 re-runs every machine anyway. New models (item 9) need support in the pinned build.

## 14. Predicting "did not fit" — decided 2026-12-28

**Change:** the spec publishes, for each standard model and depth, the **memory needed** (memory reserved by llama.cpp, item 11, measured once on reference runs with the pinned build). Before each depth, the CLI compares it with the machine's usable memory (with a margin); a depth that can't fit isn't attempted and is recorded as **"did not fit (predicted)"** with both figures, e.g. "needs ~8.1 GB, ~6.2 GB usable". A depth that was attempted and failed stays **"did not fit"**. Either way, results say which it was.

**Why:** the v0.1 CLI estimated fit as file size + 10% + a flat 1 GB for the context cache, far too low at depth (qwen3-4b's cache alone is ~4.7 GB at 32K). The Raspberry Pi 5 spent about two hours at 32K before the system killed it (v0.1 run, 18 December 2026). Measured per-depth figures make the prediction exact enough to skip such depths.

**Not a measurement change:** it changes only what is attempted; how anything is measured is unchanged.

**Figures (filled 2026-12-30):** `memory_needed_mib` in `spec/v0.2/models.json` and the table in spec section 6 come from the reference runs (every figure in `experiments/memory-v1.2.0-20261230/memory.csv`) with llama.cpp v1.2.0 on 30 December 2026: an M4 MacBook Air 16 GB (Metal: qwen3-4b and qwen3.5-9b) and a RunPod A100-SXM4-80GB (CUDA: all six models). For each model and depth, the figure is the larger `memory.total_mib` of the two backends where both ran (they agreed except qwen3.5-9b at 32K: 7,330.8 MiB on Metal, 7,338.8 on CUDA), rounded up to a whole MiB; the other four models use the A100's figure. Every model fitted at every depth on the A100, so none is computed from a formula. The Raspberry Pi 5 (CPU) reference run may raise a figure; if it does, the table takes the larger one.

## 15. Threads — decided 2026-12-30

**Change** (§6): llama.cpp's default thread count, **capped at the number of CPUs the process may actually use**: the container's CPU quota (cgroup v2 `cpu.max`, or v1 `cpu.cfs_quota_us` / `cpu.cfs_period_us`), floored to whole CPUs and at least 1, or the CPUs in the process's affinity mask, if fewer. When that is fewer than the machine's CPUs, the CLI passes `-t N`; otherwise it passes nothing, so machines without a limit (a Mac, a Raspberry Pi) run exactly as before. The threads used are recorded, as before. (Draft v0.2: "runtime default".)

**Why:** llama.cpp sizes its default from the machine's cores, not from the container's quota. In the A100 reference run (RunPod A100-SXM4-80GB, container quota 13.6 CPUs, `cpu.max` `1360000 100000`, 128 host cores), llama.cpp used 128 threads, and PP came out erratic while TG was steady: across the six models and three depths, PP medians were 946–2,522 t/s and 15 of the 18 PP measurements were labelled "unstable" (standard deviation 10–43% of the median), while every TG measurement's standard deviation was under 1%. The likely cause: 128 threads share 13.6 CPUs' worth of time, so the CPU-side work of each step waits on the quota; TG's steps are small enough not to notice.

**Evidence** (`experiments/threads-a100-20261230/`: the thread test, the `cpu.max` line and the A100 run's log). qwen3-4b, depth 0, llama.cpp v1.2.0, `-p 512 -n 128 -r 7` with the standard settings, two runs each, alternating; medians and standard deviations of repeats 3–7:

| Threads | PP samples (t/s) | PP median | PP sd | TG |
|---|---|---|---|---|
| 128 (default) | 2314, 2247, 1720, 1708, 1883, 2214, 1726 | 1,726 | 12.5% | 199 |
| 13 | 7939, 8495, 8491, 8508, 8463, 8511, 8514 | 8,508 | 0.2% | 200 |
| 128 (default) | 2008, 1707, 1892, 2234, 1707, 1890, 2235 | 1,892 | 12.4% | 200 |
| 13 | 6811, 7445, 8373, 8518, 8520, 8517, 8520 | 8,518 | 0.8% | 200 |

With the default, PP was about a fifth of PP with `-t 13`, and most PP measurements would be labelled "unstable" (section 10) and left out of comparisons.

**Options considered:** always pass all of the machine's CPUs (would change results on Macs, where llama.cpp's default uses the 4 performance cores of the M4, not all 10); leave the default (wrong in containers, as above); a fixed number (wrong on every machine but one). The cap changes nothing where there is no limit, so no existing reference result changes.

**Not a change for most machines:** on machines without a quota or affinity limit, the command is identical. In containers it changes the measurement, so it belongs in v0.2 itself, which is still a draft: no v0.2 results are published under the old rule. The A100 run's PP figures are not used as reference speeds; its memory figures (item 14) are.
