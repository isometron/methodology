# Memory and steadiness on two GPUs (1 January 2027)

Evidence for the clarification of 1 January 2027 in [`spec-v0.2.md`](../../spec-v0.2.md) (machines with more than one GPU) and for isometron/cli#40. It asks whether the memory figures in section 6, measured on one GPU, still predict correctly when llama.cpp splits a model across two GPUs.

**Machine:** a RunPod container with 2× NVIDIA RTX PRO 6000 Blackwell Server Edition (96 GB each, same PCIe switch), driver 595.112.07, Ubuntu 24.04, a container CPU quota of 54.4 CPUs. llama.cpp build 13368 (v1.2.0), CUDA 12.8 build. CLI v0.4.1.

**Method:**
- **Two GPUs:** the CLI's standard run (`rented-gpu.sh`, all six models). llama.cpp's default split (by layer) spreads each model across both GPUs. Memory is the `memory` block the CLI records for each depth.
- **One GPU:** the same llama-bench settings as the CLI (`-p 512 -n 128 -ngl 999 -fa on -ctk f16 -ctv f16 -b 2048 -ub 512 -t 54 -v`) with one repeat, `CUDA_VISIBLE_DEVICES=0`, each model at each depth. Memory is read from the log by the CLI's rules (model buffers added up; the largest context's caches; the largest working buffer per device, added up).
- **Steadiness:** the three cases the two-GPU run labelled "unstable" were re-run with 7 repeats, on one GPU and on two, with a 60-second pause before each.

**Files:**
- `memory.csv`: for each model and depth, the published figure, the one-GPU and two-GPU totals, the two-GPU parts, and the extra (MiB and percent of the one-GPU total).
- `stability.csv`: median, standard deviation and range of repeats 3–7 for the re-run cases.
- `per-device-qwen3-4b.txt`: llama.cpp's memory lines for qwen3-4b on two GPUs and on one, showing where the extra goes.

**Results:**
- **One GPU matches the published figures** to within 1 MiB for every model and depth (the figures came from an A100; this is a different GPU generation).
- **Two GPUs need 172–647 MiB more: 0.3% to 7.8%** of the one-GPU total, largest for qwen3.5-9b at 32K (573 MiB, 7.8%) and smallest for gpt-oss-120b (0.3–0.9%). The model and context cache are the same size, only divided between the GPUs; the extra is the second GPU's own working buffer (`per-device-qwen3-4b.txt`).
- **The prediction's 10% margin covers this on two GPUs.** No case needs more than the published figure plus 10%. With more GPUs, each adds roughly one more working buffer (about 100–450 MiB here); three or more GPUs were not measured. A model near the limit of a large machine is a large model, where this is a small share; and a depth that is attempted and runs out of memory is recorded as "did not fit".
- **Steadiness:** on two GPUs PP varied more in two of the three cases (gemma4-26b-a4b at 8K: 5.1% against 0.8% on one GPU; gpt-oss-120b at 32K: 2.1% against 0.5%), but gpt-oss-20b at depth 0 varied on one GPU too (PP 5.6%). On this hardware a 512-token PP test takes about 25–90 ms, so small timing noise is a large share; see [isometron/methodology#16](https://github.com/isometron/methodology/issues/16). Not a memory question, and no change here.

**Decision:** no change to the CLI or the published figures; the spec records the two-GPU overhead as a clarification. The two-GPU run's results are not submitted to the platform (three models were labelled "unstable", and multi-GPU machines aren't shown there yet).
