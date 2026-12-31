# Memory needed per depth: reference figures (30 December 2026)

Source of `memory_needed_mib` in [`spec/v0.2/models.json`](../../spec/v0.2/models.json) and the table in spec v0.2 section 6 (decision 14).

`memory.csv` is the `memory` block of every depth of the reference runs' result files: the memory llama.cpp reserved for the model, the context cache and the working buffers, and their total, in MiB, as the CLI read them from llama.cpp's log. Runs: an M4 MacBook Air 16 GB (Metal; qwen3-4b and qwen3.5-9b) and a RunPod A100-SXM4-80GB (CUDA; all six models), both with llama.cpp build 13368 (v1.2.0) and CLI v0.4 (unreleased).

**Rule:** for each model and depth, the larger `total_mib` of the two backends where both ran, rounded up to a whole MiB; the A100's figure for the other four models. The spec's table shows the same figures in GB (10⁹ bytes, one decimal).
