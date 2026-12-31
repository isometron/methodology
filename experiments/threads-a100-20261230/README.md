# Threads on a container with a CPU quota (A100, 30 December 2026)

Evidence for spec v0.2 decision 15 (threads capped at the CPUs the process may use). See [`spec/v0.2/decisions.md`](../../spec/v0.2/decisions.md#15-threads--decided-2026-12-30).

**Machine:** a RunPod A100-SXM4-80GB container, Ubuntu 24.04. The container's CPU quota was 13.6 CPUs (`/sys/fs/cgroup/cpu.max`: `1360000 100000`, in `cpu.max.txt`) on a host with 128 CPUs visible. llama.cpp build 13368 (v1.2.0; it reports itself as `1.2.0-dev`), CUDA.

**Files:**
- `run.log`: the terminal output of the CLI v0.4 reference run (sustained test and all six standard models), with llama.cpp's default threads (128 here). Every model's PP was erratic and labelled "unstable"; TG was steady. Scrubbed: the container's home folder is written `~`, and the download progress lines are cut to their final state.
- `thread-test.txt`: qwen3-4b at depth 0 with the standard settings, run by hand with the default (128 threads) and with `-t 13`, two runs each, alternating.
- `cpu.max.txt`: the container's `cpu.max`.

**Result:** with 128 threads, PP medians 1,726 and 1,892 t/s (standard deviation 12.5% and 12.4%); with `-t 13`, 8,508 and 8,518 t/s (0.2% and 0.8%). TG was 199–200 t/s either way.
