# Isometron Benchmark Specification v0.2

*Status: **final**, 30 December 2026. It was open for public comment from 28 to 30 December 2026 as [PR #11](https://github.com/isometron/methodology/pull/11), with one [GitHub issue](https://github.com/isometron/methodology/issues?q=label%3Aspec-v0.2) per change. Proposals for later versions are welcome as new issues. What changed from v0.1, and why, is listed in [Changes from v0.1](#changes-from-v01), with the evidence for each change.*

This document defines how Isometron measures local LLM performance: what is measured, how runs are configured, what every result records, and when two results count as a fair comparison. The [Isometron CLI](https://github.com/isometron/cli) implements it, and [isometron.dev](https://isometron.dev) only compares results that follow it.

v0.2 changes how measurements are made, to fix problems found in real v0.1 runs (warm-up, heat). **v0.2 results are not compared with v0.1 results**; v0.1 results stay published, labelled v0.1.

## 1. Scope

**In scope:** single-user inference speed of a fixed set of models, fully loaded on one machine's GPU (or CPU, on CPU-only devices), using llama.cpp on all hardware and MLX on Apple Silicon; speed under sustained load; and the memory each model needs at each depth.

**Out of scope for v0.2:**
- **Answer quality.** Isometron measures speed, not how good a model or quantization is.
- Efficiency (tokens per watt) as a compared metric. Power and temperature are recorded where available (section 8) but not compared.
- Model load time.
- Partial offload (part of the model on the CPU), compressed KV caches, speculative decoding, and multi-user serving.

## 2. Metrics

In **tokens per second**:

| Metric | What it measures | Where |
|---|---|---|
| **PP** (prompt processing) | How fast the model reads a prompt of new tokens | Every depth |
| **TG** (token generation) | How fast the model generates new tokens | Every depth |
| **Sustained TG** | Generation speed after 10 minutes of continuous generation, and how far it dropped from the first minute | Once per machine (section 5) |

Also reported, without being measured separately:
- **Memory needed** at each depth: the memory llama.cpp reserves for the model, its context (KV) cache and its working buffers, read from its log (section 8). Result files give it in MiB (2²⁰ bytes); where this spec or the site writes GB, it means 10⁹ bytes.
- **Time to first token** for a prompt of *N* tokens at a depth: *N* ÷ PP at that depth. For example, a 512-token prompt at 317 t/s takes about 1.6 s.

## 3. Test Matrix

| Parameter | Value |
|---|---|
| Context depths | **0, 8,192 (8K), 32,768 (32K)** tokens |
| Prompt length (PP) | **512** tokens |
| Output length (TG) | **128** tokens |

**Depth** is the number of tokens already in the context before the measured prompt or generation. PP at 32K means: with 32,768 tokens already in context, how fast are 512 more tokens processed. The time spent filling the context to the target depth is not measured.

If a depth cannot be run, it is recorded as **"did not fit"**, never left blank, in one of two forms:
- **"did not fit (predicted)"**: not attempted, because the memory needed at that depth (section 6) is more than the machine's usable memory. The result records both figures.
- **"did not fit"**: attempted, and the runtime ran out of memory, or the depth is beyond the model's maximum context.

## 4. Repetitions, Warm-up and Cool-down

**Each measurement** (one metric at one depth) runs:
- llama-bench's own warm-up run, then **7 repeats**;
- the **first 2 repeats are warm-up**: they are kept in the result file but left out of the median and standard deviation;
- reported as the **median of repeats 3–7**, with their **standard deviation**.

**Cool-down:** a **60-second pause before each depth of each model**, on every machine, so every measurement starts from the same rested state.

**Order:** the sustained test (section 5) runs first, after the 60-second pause. Then each model in turn, depths 0, 8K, 32K.

## 5. Sustained Speed

Once per machine, with **Qwen3-4B-Instruct-2507** (the smallest standard model), after the 60-second pause: TG at depth 0 (128 tokens, one repeat per run) is measured back to back for **10 minutes**. Reported:
- **sustained TG**: the median of the runs in the last minute;
- **drop**: sustained TG compared with the median of the first minute, in percent.

Machines that slow down when hot show it here, labelled, rather than as noise in every other number.

## 6. Standard Configuration

Every run uses the same fixed settings, passed explicitly so results do not change when a runtime changes its defaults.

### llama.cpp

The pinned build is **llama.cpp v1.2.0** (daily build b13368), under the pinning policy in section 12.

| Setting | Value | `llama-bench` flag |
|---|---|---|
| GPU offload | All layers on the GPU (CPU-only devices run on the CPU) | `-ngl 999` |
| Flash attention | On (recorded as off where the backend does not support it) | `-fa on` |
| KV cache | f16, not quantized | `-ctk f16 -ctv f16` |
| Batch / micro-batch | 2048 / 512 | `-b 2048 -ub 512` |
| Threads | llama.cpp's default, **capped at the CPUs the process may use**: a container's CPU quota (floored to whole CPUs, at least 1) or the CPUs in the process's affinity mask, whichever is fewer, when that is fewer than the machine's CPUs | `-t N` only when capped; otherwise not set |
| Speculative decoding | Off | (not used) |
| Multi-GPU split | Runtime default (layer split), recorded | (not set) |
| Repetitions | 7, after the default warm-up | `-r 7` |
| Log | Verbose, so the settings actually used can be read | `-v` |

**Why threads are capped:** llama.cpp sizes its default thread count from the machine's cores, not from what a container may use. On a rented A100 whose container could use 13.6 of the host's 128 CPUs, the default of 128 threads made PP erratic (medians ~1,700–1,900 t/s, standard deviation ~12%); with `-t 13`, PP was ~8,500 t/s with a standard deviation under 1%, and TG was ~200 t/s either way. Machines without such a limit (a Mac, a Raspberry Pi) keep llama.cpp's default, exactly as before.

Each depth is run on its own, so the cool-down pause can come before it. Reference command for one model at one depth (where threads are capped, both commands also get `-t N`):

```sh
llama-bench -m MODEL.gguf -p 512 -n 128 -d 8192 -r 7 \
  -ngl 999 -fa on -ctk f16 -ctv f16 -b 2048 -ub 512 -o json -v
```

Sustained test, repeated back to back for 10 minutes:

```sh
llama-bench -m Qwen_Qwen3-4B-Instruct-2507-Q4_K_M.gguf -p 0 -n 128 -d 0 -r 1 \
  -ngl 999 -fa on -ctk f16 -ctv f16 -b 2048 -ub 512 -o json
```

### MLX (Apple Silicon only)

MLX runs use the same depths, prompt and output lengths, repetitions, warm-up and cool-down, with MLX's default settings. MLX results are **supplementary**: they use a different file format from the standard GGUF files, so they are labeled as MLX and compared only with other MLX results.

### Memory needed per depth

For each standard model and depth, the machine-readable model list (`spec/v0.2/models.json`, `memory_needed_mib`) publishes the **memory needed**: the memory llama.cpp v1.2.0 reserves for the model, its context cache and its working buffers at that depth, measured once on reference runs. Before each depth the CLI compares it, plus a margin, with the machine's usable memory, and skips a depth that cannot fit (section 3).

Measured with llama.cpp v1.2.0 on an M4 MacBook Air (Metal; the two smaller models) and an NVIDIA A100 80 GB (CUDA; all six), taking the larger figure where both ran, in GB (10⁹ bytes; the model list gives MiB). Every figure is in [`experiments/memory-v1.2.0-20261230/`](experiments/memory-v1.2.0-20261230/).

| Model | Depth 0 | 8K | 32K |
|---|---|---|---|
| Qwen3-4B-Instruct-2507 | 3.2 GB | 4.5 GB | 8.1 GB |
| Qwen3.5-9B | 6.5 GB | 6.8 GB | 7.7 GB |
| gpt-oss-20b | 12.6 GB | 12.8 GB | 13.5 GB |
| Qwen3.8-27B | 18.0 GB | 18.5 GB | 20.2 GB |
| Gemma 4 26B-A4B | 18.3 GB | 18.7 GB | 19.3 GB |
| gpt-oss-120b | 63.9 GB | 64.2 GB | 65.2 GB |

## 7. Standard Model Set

Six models, one for each common memory size. Every file is pinned to an exact Hugging Face repository, revision and SHA-256 hash, so every result uses the identical file. The set is the same as in v0.1. New models are added in later versions under the admission policy in section 12.

| Model | Type | Typical hardware |
|---|---|---|
| Qwen3-4B-Instruct-2507 | Dense, 4B | Raspberry Pi, 8 GB machines |
| Qwen3.5-9B | Dense, 9B | 8–12 GB GPUs |
| gpt-oss-20b | MoE, 21B total / 3.6B active | 16 GB GPUs |
| Qwen3.8-27B | Dense, 27B | 24 GB GPUs, 32 GB Macs |
| Gemma 4 26B-A4B | MoE, ~26B total / ~4B active | 24 GB GPUs and up |
| gpt-oss-120b | MoE, 117B total / 5.1B active | 128 GB-class machines (Mac Studio, Strix Halo, DGX Spark, multi-GPU) |

### Standard files (GGUF, used on all hardware)

The quantization is **Q4_K_M**, except for the two gpt-oss models, which use OpenAI's original **MXFP4** release (re-quantizing them to Q4_K_M gains nothing).

| Model | Repository @ revision | File | Size | SHA-256 |
|---|---|---|---|---|
| Qwen3-4B-Instruct-2507 | `bartowski/Qwen_Qwen3-4B-Instruct-2507-GGUF` @ `ae44f08e1392f39c0e474af10c3ff8355c8b6688` | `Qwen_Qwen3-4B-Instruct-2507-Q4_K_M.gguf` | 2.50 GB | `2fde00ce69dd4899c70d020845e2638353015bba0fdf161b3eb965f2bca4464e` |
| Qwen3.5-9B | `bartowski/Qwen_Qwen3.5-9B-GGUF` @ `182be2fd6c7bc44887d88a91cb03ff009cc9f549` | `Qwen_Qwen3.5-9B-Q4_K_M.gguf` | 6.17 GB | `d784ce9eda1a5a7b51e8f705a9e6310844bf4f173654d115823c775fdea56d43` |
| gpt-oss-20b | `ggml-org/gpt-oss-20b-GGUF` @ `41e8a94d15d62070b36cf4553a0250717ecf46b8` | `gpt-oss-20b-MXFP4.gguf` | 12.11 GB | `27cd6c432c7672cb812a92f611cf3ba7bbc35928262bb1e1253ff4ee6ae35901` |
| Qwen3.8-27B | `bartowski/Qwen3.8-27B-GGUF` @ `87410e7b9a5c21e6ca70c0c9cc5237de909fe621` | `Qwen3.8-27B-Q4_K_M.gguf` | 17.44 GB | `880a52af8317974f7b4b064a6bc29ff49e188b91aa218e08eea3078b6b1cc673` |
| Gemma 4 26B-A4B | `bartowski/google_gemma-4-26B-A4B-it-GGUF` @ `10f3b41bcf8d3047f4e136e7197ffc2dd1654c9d` | `google_gemma-4-26B-A4B-it-Q4_K_M.gguf` | 17.04 GB | `a07f72221e8e3f77455ab0d7f7652d01a9f63c262b954aa6932a53275a0e895a` |
| gpt-oss-120b | `ggml-org/gpt-oss-120b-GGUF` @ `f59990363fbbb67f01bce03e5e7bf0929e3e320b` | `gpt-oss-120b-MXFP4.gguf` | 63.39 GB | `582bd40f6886200101f4c4ed9f25f3fe80cc14c86e9e2b37746cd8904a0c622d` |

### Supplementary files (MLX, Apple Silicon only)

4-bit MLX conversions from `mlx-community`, pinned by repository revision. The gpt-oss models use the MXFP4 conversion.

| Model | Repository @ revision | Size |
|---|---|---|
| Qwen3-4B-Instruct-2507 | `mlx-community/Qwen3-4B-Instruct-2507-4bit` @ `50d427756c6b1b2fe0c0a10f67fbda1fc8e82c1b` | 2.26 GB |
| Qwen3.5-9B | `mlx-community/Qwen3.5-9B-4bit` @ `8b2b98c00a6b4d291155e4890773ca8f769aee53` | 5.95 GB |
| gpt-oss-20b | `mlx-community/gpt-oss-20b-MXFP4-Q8` @ `773a7da77e569019bb0fd17a554b263738d669a3` | 12.08 GB |
| Qwen3.8-27B | `mlx-community/Qwen3.8-27B-4bit` @ `b935172e4bb5dcd0543774a34748fb92422e3027` | 16.05 GB |
| Gemma 4 26B-A4B | `mlx-community/gemma-4-26b-a4b-it-4bit` @ `0d77464eeb233a2da68ebf9d7dc4edaac7db956d` | 15.34 GB |
| gpt-oss-120b | `mlx-community/gpt-oss-120b-MXFP4-Q8` @ `81e5ac3ad0af6efb1298a8e8c7a10ed2990c137b` | 63.39 GB |

## 8. What Every Result Records

| Group | Fields |
|---|---|
| **Run** | Spec version, CLI version, date and time |
| **Hardware** | GPU model(s), count, and memory of each; CPU model; system RAM. Apple Silicon: chip and unified memory. Single-board computers: board model |
| **Software** | OS and version (and kernel on Linux); GPU driver version (and CUDA or ROCm version); runtime name, version and build commit; backend (CUDA, Metal, ROCm, Vulkan, CPU). For MLX: `mlx` and `mlx-lm` versions |
| **Model** | Repository, revision, file name, SHA-256 hash, format, quantization |
| **Settings actually used** | GPU layers offloaded, flash attention, KV-cache type, batch / micro-batch, threads (llama.cpp's default or the cap, section 6), multi-GPU split. These are the values the runtime reports, not only the values requested |
| **Results** | For each depth and metric: median and standard deviation of repeats 3–7, all 7 raw values, and any note (section 10); or "did not fit" / "did not fit (predicted)" with the memory figures |
| **Sustained speed** | Every TG value of the 10-minute test with its time, the sustained TG and the drop |
| **Memory** | For each depth: memory reserved by llama.cpp for the model, the context cache and the working buffers, and the total, as read from its log |
| **Power and temperature** | Where the platform reports them without admin rights, read before and after each measurement and labelled with their **scope**: GPU card power and temperature (NVIDIA); whole-computer input power (MacBooks on AC power); board power and chip temperature (Raspberry Pi 5). Throttle reports where reliable (NVIDIA clock-throttle reasons; Raspberry Pi throttle flags) |
| **Raw log** | The runtime's output, with the privacy scrubbing below applied, **except** two kinds of verbose debug line, which are left out and **counted**: `llama_graph_n_input_tensors: …` (compute-graph wiring, repeated for every test) and `create_tensor: loading tensor …` (one line per weight tensor at load). In the **sustained test's file**, the raw log keeps the **first run's** full output; later runs' output (the same start-up lines every run) is left out and the number of runs left out is **counted**, except that a run that failed keeps its output, so errors stay visible |

**Never recorded:** hostname, username, serial numbers, IP addresses, or personal file paths. The CLI replaces the user's home folder with `~`, and the username with `<user>` where it appears as a folder name, in the raw log before saving.

## 9. Comparability Rules

Two results are shown side by side as a fair comparison only when all of these hold:

1. Same **comparison group**: the same spec version, or versions that only added to it (section 12).
2. Same **model file** (same SHA-256 hash, or the same MLX repository revision).
3. Same **runtime family** (llama.cpp with llama.cpp, MLX with MLX).
4. The **standard configuration** was actually applied (section 6).
5. Neither result is **flagged**, and neither measurement is labeled **unstable** (section 10).
6. **Runtime builds released within 60 days** of each other.

How these are applied:
- **"Unstable" applies to one measurement**, not the whole run. A measurement is one metric at one depth; when it is unstable, only it is left out, and the run's other measurements are compared as normal.
- **The 60-day rule** compares the runtime builds' release dates, not the dates measured. When many results are shown together (a ranking or table), the reference is the newest build among them, and results on builds released more than 60 days before it are listed separately, with a note. When two results are compared directly and their builds are more than 60 days apart, they are shown side by side with a note naming both builds, and without an "N× faster" figure.
- Results measured on the **identical runtime build** are marked as an **exact match**.
- A measurement noted **"slowed during measurement"** (section 10) is compared as normal; the note is shown with it.
- **Sustained speed** is compared only with other sustained speeds.

Driver and OS versions are recorded but do not have to match.

## 10. Validity Checks and Notes

| Check | Rule | Outcome |
|---|---|---|
| **File hash mismatch** | The model file's SHA-256 does not match section 7 | **Rejected:** not stored |
| **CPU fallback** | The machine has a supported GPU but the runtime ran on the CPU | **Flagged:** held for review and excluded from comparisons. The CLI also warns during the run |
| **Faster than physically possible** | Measured TG exceeds the memory-bandwidth ceiling by more than 10% (below) | **Flagged:** held for review and excluded from comparisons |
| **Unstable** | The standard deviation of repeats 3–7 is more than 10% of their median | **Warning:** that measurement is published with an "unstable" label and excluded from comparisons |
| **Slowed during measurement** | Repeat 7 is more than 5% below repeat 3, **and** repeats 6 and 7 are both below repeats 3 and 4 | **Note:** published with the note and compared as normal. It usually means the machine slowed as it heated during a long measurement |

**Memory-bandwidth ceiling.** Generating one token requires reading the model's active weights from memory once, so:

```
TG ceiling (tokens/s) = memory bandwidth (GB/s) / active weights (GB)
```

For dense models, the active weights are the model file's size. For MoE models, they are the file size multiplied by active parameters / total parameters. Memory bandwidth comes from the hardware's published specification.

**Throttling on macOS** cannot be read reliably without admin rights (macOS reported no thermal warning while running 19% slower), so on Macs the "slowed during measurement" note rests on the measurements alone.

## 11. Labels

Every published number states:
- that it is **measured** (v0.2 publishes no estimates; time to first token is a stated calculation from measured PP);
- its **trust label**: lab-verified, reproduced, single submitter, manual, or flagged;
- its **spec version**, **runtime build** and **date**;
- any note (**unstable**, **slowed during measurement**).

## 12. Versioning

- This spec uses version numbers (v0.1, v0.2, …). Every result records the version it was measured under.
- **Comparison groups.** A version that changes how measurements are made starts a new comparison group: its results are not compared with earlier ones, and machines are re-run. A version that **only adds** something (a depth, a metric, a model, a recorded field) and does not change how existing measurements are made stays in the same group: its existing measurements remain comparable with the previous version's. v0.2 starts a new group.
- **Pinned runtime.** Each version pins the newest **stable** llama.cpp release that passes a compatibility check when the version is finalised (all standard models run; the CLI reads the log lines it depends on; no backend is broken or clearly slower), never a daily build. Changing the pinned build is a change to how measurements are made.
- **Adding models.** A model is added when: its weights are open, under a licence that allows benchmarking and redistribution; a stable GGUF file has existed for at least a few weeks; the pinned llama.cpp build supports it; and it fills a memory size not yet covered, or is widely used.
- Pinned model files do not change within a version. If a pinned file disappears from Hugging Face, Isometron will mirror it where its license allows, or replace it in the next version.
- Changes are proposed and discussed in public as GitHub issues in this repository, and every new version lists what changed and why, with the evidence.
- Clarifications explain how results are compared and shown, never how they are measured, so results stay comparable within the version. They are dated and listed with the version.

## Clarifications (30 December 2026)

These explain sections 3, 6 and 8. They don't change how anything is measured.

1. **When `-t` is passed (section 6, Threads).** The threads used are the smaller of llama.cpp's default (its count of the machine's physical cores) and the CPUs the process may use. So `-t N` is passed only when the CPU limit is below llama.cpp's default; on a machine whose limit is at or above that default, nothing is passed, as on a machine with no limit.
2. **The memory figure in a "did not fit (predicted)" result (sections 3, 6 and 8).** `need_mib` is the published figure for that model and depth (section 6), not that figure plus the margin. The margin is used only when comparing it with the machine's usable memory.

## Clarifications (1 January 2027)

This explains section 6. It doesn't change how anything is measured.

3. **Machines with more than one GPU (section 6, Memory needed per depth).** The published figures were measured on one GPU. When llama.cpp splits a model across two GPUs, the model and context cache are divided between them and each GPU adds its own working buffers: measured on two RTX PRO 6000 GPUs, 172–647 MiB more, at most 7.8% of the one-GPU figure, which the CLI's 10% margin covers. Each further GPU adds roughly one more set of working buffers; three or more GPUs were not measured. A depth that is attempted and runs out of memory is recorded as "did not fit". Evidence: [`experiments/multigpu-20270101/`](experiments/multigpu-20270101/).

## 13. Planned for Later Versions

Candidates, not commitments. Each would be an addition (section 12), so existing v0.2 results would stay comparable:
- 64K context depth.
- Partial offload (models larger than GPU memory).
- Q8_0 quantization for the small dense models.
- Newer models (for example Qwen4-35B-A3B) and a 70B-class dense model, under the admission policy.
- Efficiency (tokens per watt), once power can be measured with a common scope.
- Multi-user (concurrent request) measurements.

## Changes from v0.1

Each change was decided from real v0.1 runs on an M4 MacBook Air 16 GB, an RTX 4090, 2× RTX 5090 and a Raspberry Pi 5; two corrections (threads, and the sustained file's raw log) came from the v0.2 reference runs on the M4 MacBook Air and a rented A100. The reasoning for each is in [`spec/v0.2/decisions.md`](spec/v0.2/decisions.md); the evidence (experiment scripts and their raw output) is in [`experiments/`](experiments/).

| # | Change | v0.1 → v0.2 | Why (evidence) |
| --- | --- | --- | --- |
| 1 | Warm-up | 5 repeats → 7 repeats, the first 2 discarded and kept in the file | The first repeat often came in low: 3–8% on the RTX 4090; 36–39% at 32K on the MacBook Air, and once the second too (44.9, 60.6, 70.0, 70.0, 70.6 t/s) |
| 2 | Cool-down | None → a 60-second pause before each depth | On the MacBook Air, the same measurement ran 18.9% (PP) and 12.0% (TG) slower straight after 5 minutes of load; 30 s of rest recovered most of it, 60 s all of it. Machines with fans showed no effect |
| 3 | Sustained speed | New metric: 10 minutes of continuous generation | Slowing when hot is real information: the MacBook Air held 36.5 t/s for 3 minutes, then fell 16% by minute 10 and 18.5% by minute 15 |
| 4 | "Slowed during measurement" note | New, shown with the result | A steady slide within a measurement is noted, not hidden. macOS reported no thermal warning while the Mac ran 19% slower, so the note is based on the measurements |
| 5 | Raw log | Full output → two verbose debug line types left out and counted; in the sustained file, only the first run's output kept, the other runs counted | They were 75–92% of every log; a qwen3-4b result file drops from ~1.3 MB to ~95 KB. No check uses them. The M4 MacBook Air's sustained file was 559 KB, 539 KB of it the same 54 Metal start-up lines repeated for each of its 143 runs |
| 6 | Memory and time to first token | New: memory per depth recorded; time to first token defined | Read from llama.cpp's log at no extra cost (qwen3-4b: 3.2 / 4.5 / 8.1 GB at 0 / 8K / 32K, section 6) |
| 7 | "Did not fit (predicted)" | New | The v0.1 CLI's memory estimate ignored how the context cache grows with depth; a Raspberry Pi 5 spent about two hours at 32K before the system killed the run |
| 8 | Power and temperature | New: recorded where available, labelled by scope | Not compared: a GPU card's power and a whole computer's power are different things |
| 9 | Pinned llama.cpp | Daily build b13041 → stable release v1.2.0 (b13368) | llama.cpp now publishes tested stable releases; package managers track them, so more people already have the pinned build |
| 10 | Comparison groups | New versioning rule | Later versions that only add things keep v0.2 results comparable, so machines are re-run only when measuring itself changes |
| 11 | Threads | Runtime default → runtime default, capped at the CPUs the process may use | On a rented A100 with a 13.6-CPU container quota on 128 host cores, llama.cpp's default of 128 threads gave PP ~1,700–1,900 t/s with a ~12% standard deviation; `-t 13` gave ~8,500 t/s within 1%. Machines without a limit are unchanged |

---

*Licensed under [CC BY 4.0](LICENSE). See also the [Neutrality Pledge](NEUTRALITY.md).*
