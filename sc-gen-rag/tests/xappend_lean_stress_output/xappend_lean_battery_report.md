# X-Append Lean Prompt Stress Test Report (20 Rounds + 2-Round Auto-Fix)

- **Model**: `openrouter:openai/gpt-6-luna`
- **Seed**: `42`
- **Total Rounds**: `8` (4 modes × 5 rounds)
- **Max Auto-Fix Attempts / Round**: `2`
- **Total Battery Wall Time**: `215.27s`
- **Initial 1st-Try Pass Rate**: `7/8` (`87.5%`)
- **Post-Auto-Fix Pass Rate**: `7/8` (`87.5%`)
- **Auto-Fix Calls**: `2` across `1` round(s) (Attempt 1 recoveries: `0`, Attempt 2 recoveries: `0`, Fallbacks: `1`)
- **Design Synthesizer Cleanups Applied**: `1/1` subsequent design round(s)

## Per-Mode Timing & Behavior

| Mode | Rounds | Mean Lean Time (s) | Median (s) | Min (s) | Max (s) | 1st-Try Pass | Auto-Fix Triggered | Fix #1 OK | Fix #2 OK | Fallback | Design Cleanups |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| `append` | 2 | 5.82s | 5.82s | 5.52s | 6.12s | 2/2 | 0 (0 calls) | 0 | 0 | 0 | 0 |
| `compose` | 2 | 19.16s | 19.16s | 16.81s | 21.51s | 2/2 | 0 (0 calls) | 0 | 0 | 0 | 0 |
| `design` | 2 | 27.49s | 27.49s | 25.81s | 29.17s | 1/2 | 1 (2 calls) | 0 | 0 | 1 | 1 |
| `generate` | 2 | 23.68s | 23.68s | 13.05s | 34.31s | 2/2 | 0 (0 calls) | 0 | 0 | 0 | 0 |

## Round-by-Round Execution Log

| Round | Mode | Frag # | Category | Lean (s) | 1st Val | Auto-Fix Used | Resolution | Design Cleanup | Chars |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| 01 | `generate` (#1) | #115 | `poema` | 34.31s | PASS | 0 | 1st Try OK | No | 3634 |
| 02 | `compose` (#1) | #26 | `poema` | 16.81s | PASS | 0 | 1st Try OK | No | 5899 |
| 03 | `design` (#1) | #282 | `academic_scientific_philosophical` | 25.81s | PASS | 0 | 1st Try OK | No | 11189 |
| 04 | `generate` (#2) | #251 | `literature_creative_writing` | 13.05s | PASS | 0 | 1st Try OK | No | 3243 |
| 05 | `append` (#1) | #229 | `literature_creative_writing` | 6.13s | PASS | 0 | 1st Try OK | No | 1097 |
| 06 | `compose` (#2) | #143 | `conto_cronica` | 21.51s | PASS | 0 | 1st Try OK | No | 7219 |
| 07 | `design` (#2) | #105 | `wikipedia` | 29.17s | FAIL | 2 | Failsafe Fallback | Yes | 18157 |
| 08 | `append` (#2) | #559 | `high_temp_llm` | 5.52s | PASS | 0 | 1st Try OK | No | 1061 |
