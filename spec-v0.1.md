# Isometron Benchmark Specification v0.1

*Status: **draft for public comment**, December 2026. Comments and proposals are welcome as [GitHub issues](https://github.com/isometron/methodology/issues).*

This document defines how Isometron measures local LLM performance: what is measured, how runs are configured, what every result records, and when two results count as a fair comparison. The [Isometron CLI](https://github.com/isometron/cli) implements it, and [isometron.dev](https://isometron.dev) only compares results that follow it.

v0.1 is deliberately minimal. It covers the most common case well and leaves the rest to later versions (see [Planned for later versions](#12-planned-for-later-versions)).

## 1. Scope

**In scope:** single-user inference speed of a fixed set of models, fully loaded on one machine's GPU (or CPU, on CPU-only devices), using llama.cpp on all hardware and MLX on Apple Silicon.

**Out of scope for v0.1:**
- **Answer quality.** Isometron measures speed, not how good a model or quantization is.
- Power use and efficiency, memory use, time to first token as a separate measurement, and model load time.
- Partial offload (part of the model on the CPU), compressed KV caches, speculative decoding, and multi-user serving.

## 2. Metrics

Two metrics, in **tokens per second**, at every context depth:

| Metric | What it measures |
|---|---|
| **PP** (prompt processing) | How fast the model reads a prompt of new tokens |
| **TG** (token generation) | How fast the model generates new tokens |

## 3. Test Matrix

| Parameter | Value |
|---|---|
| Context depths | **0, 8,192 (8K), 32,768 (32K)** tokens |
| Prompt length (PP) | **512** tokens |
| Output length (TG) | **128** tokens |

**Depth** is the number of tokens already in the context before the measured prompt or generation. PP at 32K means: with 32,768 tokens already in context, how fast are 512 more tokens processed. The time spent filling the context to the target depth is not measured.

If a depth cannot be run (out of memory, or beyond the model's maximum context), the result for that depth is recorded as **"did not fit"**, not left blank.

## 4. Repetitions and Summary

- **1 warm-up run**, discarded.
- **5 measured runs** for each metric at each depth.
- Reported as the **median**, with the **standard deviation**. All 5 raw values are kept in the result file.

## 5. Standard Configuration

Every run uses the same fixed settings, passed explicitly so results do not change when a runtime changes its defaults.

### llama.cpp

| Setting | Value | `llama-bench` flag |
|---|---|---|
| GPU offload | All layers on the GPU (CPU-only devices run on the CPU) | `-ngl 999` |
| Flash attention | On (recorded as off where the backend does not support it) | `-fa on` |
| KV cache | f16, not quantized | `-ctk f16 -ctv f16` |
| Batch / micro-batch | 2048 / 512 | `-b 2048 -ub 512` |
| Threads | Runtime default | (not set) |
| Speculative decoding | Off | (not used) |
| Multi-GPU split | Runtime default (layer split), recorded | (not set) |
| Repetitions | 5, after the default warm-up | `-r 5` |

Reference command for one model:

```sh
llama-bench -m MODEL.gguf -p 512 -n 128 -d 0,8192,32768 -r 5 \
  -ngl 999 -fa on -ctk f16 -ctv f16 -b 2048 -ub 512 -o json
```

### MLX (Apple Silicon only)

MLX runs use the same depths, prompt and output lengths, warm-up and repetitions, with MLX's default settings. MLX results are **supplementary**: they use a different file format from the standard GGUF files, so they are labeled as MLX and compared only with other MLX results.

## 6. Standard Model Set

Six models, one for each common memory size. Every file is pinned to an exact Hugging Face repository, revision and SHA-256 hash, so every result uses the identical file. The set is fixed for the whole of v0.1; new models are added in later versions.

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

## 7. What Every Result Records

| Group | Fields |
|---|---|
| **Run** | Spec version, CLI version, date and time |
| **Hardware** | GPU model(s), count, and memory of each; CPU model; system RAM. Apple Silicon: chip and unified memory. Single-board computers: board model |
| **Software** | OS and version (and kernel on Linux); GPU driver version (and CUDA or ROCm version); runtime name, version and build commit; backend (CUDA, Metal, ROCm, Vulkan, CPU). For MLX: `mlx` and `mlx-lm` versions |
| **Model** | Repository, revision, file name, SHA-256 hash, format, quantization |
| **Settings actually used** | GPU layers offloaded, flash attention, KV-cache type, batch / micro-batch, threads, multi-GPU split. These are the values the runtime reports, not only the values requested |
| **Results** | For each depth and metric: median, standard deviation and all 5 raw values, or "did not fit" |
| **Raw log** | The runtime's full output, with only the privacy scrubbing below applied |

**Never recorded:** hostname, username, serial numbers, IP addresses, or personal file paths. The CLI replaces the user's home folder with `~` in the raw log before saving.

## 8. Comparability Rules

Two results are shown side by side as a fair comparison only when all of these hold:

1. Same **spec version**.
2. Same **model file** (same SHA-256 hash, or the same MLX repository revision).
3. Same **runtime family** (llama.cpp with llama.cpp, MLX with MLX).
4. The **standard configuration** was actually applied (section 5).
5. Neither result is **flagged** or labeled **unstable** (section 9).
6. **Runtime builds released within 60 days** of each other.

Results that are otherwise comparable but measured on builds more than 60 days apart are shown separately, with a note. Results measured on the **identical runtime build** are marked as an **exact match**.

Driver and OS versions are recorded but do not have to match.

## 9. Validity Checks

| Check | Rule | Outcome |
|---|---|---|
| **File hash mismatch** | The model file's SHA-256 does not match section 6 | **Rejected:** not stored |
| **CPU fallback** | The machine has a supported GPU but the runtime ran on the CPU | **Flagged:** held for review and excluded from comparisons. The CLI also warns during the run |
| **Faster than physically possible** | Measured TG exceeds the memory-bandwidth ceiling by more than 10% (below) | **Flagged:** held for review and excluded from comparisons |
| **Unstable runs** | For any metric at any depth, the standard deviation is more than 10% of the median | **Warning:** published with an "unstable" label and excluded from comparisons |

**Memory-bandwidth ceiling.** Generating one token requires reading the model's active weights from memory once, so:

```
TG ceiling (tokens/s) = memory bandwidth (GB/s) / active weights (GB)
```

For dense models, the active weights are the model file's size. For MoE models, they are the file size multiplied by active parameters / total parameters. Memory bandwidth comes from the hardware's published specification.

## 10. Labels

Every published number states:
- that it is **measured** (v0.1 publishes no estimates);
- its **trust label**: lab-verified, reproduced, single submitter, manual, or flagged;
- its **spec version**, **runtime build** and **date**.

## 11. Versioning

- This spec uses version numbers (v0.1, v0.2, …). Every result records the version it was measured under and is only compared with results from the same version.
- Changes are proposed and discussed in public as GitHub issues in this repository, and every new version lists what changed and why.
- Pinned model files do not change within a version. If a pinned file disappears from Hugging Face, Isometron will mirror it where its license allows, or replace it in the next version.
- Clarifications explain how results are compared and shown, never how they are measured, so results stay comparable within the version. They are dated and listed below.

## Clarifications (December 2026)

These explain how sections 8 and 9 are applied. They don't change how anything is measured.

1. **"Unstable" applies to one measurement, not the whole run.** A measurement is one metric (PP or TG) at one depth. When its standard deviation is more than 10% of its median, that measurement alone is labeled unstable and left out of comparisons; the run's other measurements are compared as normal. (Section 8, rule 5; section 9, "Unstable runs".)
2. **What the 60-day rule measures from.** The dates compared are the runtime builds' release dates, not the dates the results were measured.
   - When many results are shown together, such as a ranking or a results table, the reference is the newest build among them. Results on builds released more than 60 days before it are listed separately, with a note.
   - When two results are compared directly and their builds were released more than 60 days apart, they are shown side by side with a note naming both builds, and without an "N× faster" figure.

   (Section 8, rule 6.)

## 12. Planned for Later Versions

Candidates for v0.2 and beyond, not commitments:
- Partial offload (models larger than GPU memory).
- Q8_0 quantization for some models.
- 64K context depth on large-memory machines.
- Power use, efficiency and GPU temperatures.
- Peak memory use and time to first token.
- Newer models (for example Qwen4-35B-A3B) and a 70B-class dense model as a reference point.
- Multi-user (concurrent request) measurements.

---

*Licensed under [CC BY 4.0](LICENSE). See also the [Neutrality Pledge](NEUTRALITY.md).*
