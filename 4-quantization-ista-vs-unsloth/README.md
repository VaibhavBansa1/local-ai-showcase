# Same model, two compressions: ISTA vs Unsloth (14 Dec 2026)

**Question:** Qwen4-35B-A3B compressed by IST Austria's GSQ-RCO method (ISTA-DASLab) vs Unsloth's dynamic quant, both about 3-bit, on the same PC and engine. Which is better?

**Map:** same 4 prompts → each model twice → answers saved under blind labels (a coin flip decided which model was "X") → graded before the key was opened → renamed here by model.

**One-shot:** each answer is a single reply to a single prompt, no retries or fixes.

## Setup
| | |
| --- | --- |
| Files | Unsloth `UD-IQ3_XXS` vs ISTA `GSQ-RCO IQ3_XXS` (14.5 GB). Both use the same Unsloth lookup table (IQ4_NL, about 4.5-bit) |
| Engine | llama.cpp b12977, identical flags: `-cmoe --moe-cache-mib 8000 -c 131072 -np 2 --kv-unified`, q8_0 KV cache, Unsloth sampling (temp 1.0, top-p 0.95, top-k 20) |
| Prompts | `../1-model-comparison/prompts/` 1-island, 2-saas-design, 3-uart-guide, 4-translation |
| Runs | 2 per prompt per model, 16 answers |

## Speed (all 16 answers finished normally)
| | Unsloth | ISTA |
| --- | --- | --- |
| Writing speed | 68-74 tok/s | **73-79 tok/s** |
| Prompt reading | 64-238 tok/s | 68-290 tok/s |
| Average tokens (island / SaaS / UART / translation) | 16.2K / 11.9K / 6.9K / 1.4K | 9.7K / 9.6K / 6.1K / 1.0K |
| Time for all 8 answers | 17.6 min | **11.7 min** |

Per-answer numbers: `runs.jsonl`. Both are faster than my earlier 55 tok/s because of the larger MoE cache (8000 MiB instead of 6000).

## Quality (graded blind)
- **Hindi translation:** ISTA cleaner. Unsloth once added a wrong grammar note (called "पढ़ा"/"निकल गई" a gender mismatch; "निकल गई" agrees with "रात") and once slipped a Bengali letter into Devanagari.
- **UART guide** (10-point checklist: 3.3 V, leave VCC unconnected, GND, TX↔RX crossed, 115200 baud, multimeter, boot flicker, power order, 5 V danger, logic analyzer): tie, both 8/10 and 10/10.
- **Island and SaaS:** all complete. Open `island-html/` in a browser to compare (needs internet for the 3D library).

**Verdict:** on llama.cpp, ISTA was at least as good, about 7% faster, and reached answers sooner (35-40% less thinking on long prompts). Two runs each, so not proof.

## Hardware while the models ran (HWiNFO log, about 2 minutes mid-test)
| Sensor | Peak |
| --- | --- |
| GPU core | 54 °C |
| GPU memory junction | 60 °C |
| GPU power | 109 W of 180 W rated |
| CPU package | 50 °C |
| GPU bus (PCIe) load | 100 % |

The 100% bus load is the expert traffic between RAM and GPU: that, not heat or power, limits llama.cpp's speed on this PC.
