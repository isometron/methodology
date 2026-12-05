# Isometron Methodology

How Isometron measures local LLM performance: what gets tested, how tests run, what gets recorded, and how results are compared.

> **Status:** [spec v0.1](spec-v0.1.md) is a draft for public comment. Comments and proposals are welcome as GitHub issues.

## Why a published methodology

The same GPU, model and quantization can produce very different speeds depending on the runtime build, the prompt length, the context depth and a dozen settings that usually go unrecorded. Isometron results are only useful if they are measured the same way and labeled with everything that affects speed. This repo is where that method is defined, versioned and debated in public.

## What the spec will cover

- **Standard model set and quantizations** used for comparable results.
- **Context depths** (0, 8K, 32K, and 64K where memory allows) and the fixed prompt and output lengths at each depth.
- **Repetitions and warm-up**, and how results are summarized (median and spread).
- **Settings recorded for every run:** runtime build, backend, driver, OS, flash attention, KV-cache type, batch sizes, threads, offloaded layers, power limit and temperatures.
- **Comparability rules:** which results count as like-for-like.
- **Trust labels and plausibility checks:** how results are verified, flagged or held for review.

## Neutrality

Nobody can pay for results. See the [Neutrality Pledge](NEUTRALITY.md).

## Related repos

- [isometron/cli](https://github.com/isometron/cli): the benchmark CLI that implements this methodology.
- [isometron.dev](https://isometron.dev): the public results site (coming soon).

## License

- **Methodology text and documentation** in this repo: [Creative Commons Attribution 4.0 International (CC BY 4.0)](LICENSE).
- **Benchmark result data** published by Isometron: also CC BY 4.0, once the dataset is published.

You may share and adapt both, including commercially, as long as you credit **Isometron** and link to [isometron.dev](https://isometron.dev).
