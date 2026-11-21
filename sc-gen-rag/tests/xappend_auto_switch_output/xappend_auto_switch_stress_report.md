# X-Append Auto Switch Case (Jev / OpenRouter) Stress Test Report

- **Model**: `~typesafe/jev-latest`
- **Total Decisions Evaluated**: 86 (0 fallbacks = True, fallbacks: 0)
- **Labeled Ground-Truth Accuracy**: **40/40 (100.0%)**
- **Queued Multi-Turn Session Accuracy**: **6/6 (100.0%)**
- **Concurrent Burst (16 calls / 8 workers)**: 1.028s wall-clock, 16/16 accurate, 0 fallbacks
- **Latency (mean / median / p95 / max)**: 0.413s / 0.391s / 0.546s / 1.031s
- **Mean Confidence**: 88.8%
- **Total OpenRouter Jev Cost**: $0.002714
- **Total Environmental Impact (EcoLogits)**: 0.068587 kWh | 0.034293 kgCO2eq

## Per-Mode Labeled Accuracy

| Mode | Correct | Total | Accuracy |
|---|---|---|---|
| `append` | 10 | 10 | 100.0% |
| `compose` | 10 | 10 | 100.0% |
| `design` | 10 | 10 | 100.0% |
| `generate` | 10 | 10 | 100.0% |

## Corpus Sample Distribution (`n=20` from `ptbr_xappend_corpus_200.json`)

| Mode | Count |
|---|---|
| `append` | 0 |
| `compose` | 9 |
| `design` | 0 |
| `generate` | 11 |
