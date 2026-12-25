# Local AI Showcase: what a 16 GB GPU can really do

Every result in this repo was produced on one home PC, by AI models running locally, with no cloud. The models wrote their own code: 3D scenes, web pages, designs and Blender files. Every number below was measured on this PC.

**Who did what:** I (Vaibhav) designed and ran the experiments and directed the work. The local models wrote all of the outputs in their folders. Claude (Opus 5.5) wrote setup commands and task specs, reviewed and graded the results, and built one comparison version (in `1-model-comparison/claude/`).

## What's in here

| Folder | The question | Short answer |
| --- | --- | --- |
| [`1-model-comparison/`](1-model-comparison/) | Which local model is best at the same tasks? | Qwen4-35B-A3B |
| [`2-blender-bedroom/`](2-blender-bedroom/) | Can a local model build a 3D scene in Blender? | Yes, in 26 minutes; about 6.5 out of 10 |
| [`3-comfyui/`](3-comfyui/) | Can it finish a broken image setup by itself? | Yes, with a staged task |
| [`4-quantization-ista-vs-unsloth/`](4-quantization-ista-vs-unsloth/) | Which 3-bit version of Qwen4 is better? | ISTA is about 7% faster with cleaner Hindi |
| [`5-video-editing/`](5-video-editing/) | Can it edit a real reel? | Only with a complete plan. **[Watch the videos](5-video-editing/2-vague-vs-plan-25-dec/)** |
## The PC

| Part | Spec |
| --- | --- |
| GPU | NVIDIA RTX 5060 Ti, 16 GB VRAM (overclocked) |
| RAM | 32 GB DDR4-3200 |
| Bus | PCIe 4.0 x8 |
| Engines | llama.cpp (main), Ollama (for apps that need it) |
| Agent | Hermes Agent (gives a model tools: files, shell, web, Blender) |

## Map

PC → engine (llama.cpp or Ollama) → model → test (3D island, software design, UART guide, translation, Blender scene) → output saved in that model's folder → checked and graded

## The models

| Model | Folder | Type | Size (total / active per word) | Quantization | Engine |
| --- | --- | --- | --- | --- | --- |
| Qwen4-35B-A3B | `1-model-comparison/qwen4-35b/`, `2-blender-bedroom/` | Mixture of Experts | about 56B total (35B main + 20.5B lookup table), about 3.8B active | UD-IQ3_XXS (about 3 bits), 28.7 GB file | llama.cpp |
| Inkling 2 Mini | `1-model-comparison/inkling2-mini/` | Mixture of Experts + looped layers | 26.4B total, 3.4B active | UD-Q4_K_XL (about 4 bits), 18 GB file | llama.cpp |
| Qwen3.8 27B | `1-model-comparison/qwen3.8-27b/` | Dense | 27B, all active | IQ3_XS (about 3 bits) | Ollama |
| Gemma 4 12B | `1-model-comparison/gemma4-12b/` | Dense | 11.9B, all active | Q4_K_M (about 4 bits), 7.4 GB model + 0.2 GB vision part | Ollama (`gemma4:12b`) |
| Claude Opus 5.5 | `1-model-comparison/claude/` | Cloud model, comparison only | not published | not applicable | Anthropic cloud |

**Simple terms:** *Dense* means every part of the model works on every word. *Mixture of Experts* means only a few "expert" parts work on each word, so most of the model can sit in normal RAM without slowing it down much. *Quantization* means storing the model's numbers with fewer bits so it fits on the card: 3-bit is smaller and slightly less accurate than 4-bit.

## Speeds

Tokens per second (tok/s) is how fast a model writes. One token is about three quarters of a word. Normal reading speed is about 5 tok/s.

| Model | How it was run (simple terms) | Speed |
| --- | --- | --- |
| Gemma 4 12B | Fits fully on the GPU | about 98 tok/s |
| Qwen3.8 27B | Short memory (16K-32K), fully on the GPU | 30 tok/s |
| Qwen3.8 27B | Long memory (64K), 12% spilled into normal RAM | 12-13 tok/s |
| Qwen3.8 27B | Long memory (64K), forced fully onto the GPU, monitor unplugged | 31 tok/s |
| Inkling 2 Mini | Old Ollama, automatic settings | 15 tok/s |
| Inkling 2 Mini | llama.cpp, 4 layers of experts in RAM, short memory | 50.8 tok/s |
| Inkling 2 Mini | llama.cpp, 8 layers of experts in RAM, long memory (64K) | 31-33 tok/s |
| Inkling 2 Mini | Newer Ollama (0.40.21), automatic settings, 64K | 37.5 tok/s |
| Qwen4-35B-A3B | 28 layers of experts in RAM, 64K | about 36 tok/s |
| Qwen4-35B-A3B | All experts in RAM + a 6 GB GPU cache for the busiest ones (Unsloth's recommended flags), 64K | 51.8 tok/s |
| Qwen4-35B-A3B | Same, plus multi-token prediction switched on | 34 tok/s (slower) |

**What the speeds show:**

- **Fit beats size.** A dense model that spills even 12% into RAM gets about 3 times slower, because DDR4 RAM is much slower than VRAM.
- **Mixture of Experts spills cheaply.** Inkling and Qwen4 keep most of their experts in RAM and still run at 30-50 tok/s.
- **Settings matter as much as the model.** Ollama runs llama.cpp underneath; the Inkling gap came from the settings old Ollama chose.
- **Tricks reported on other hardware don't always transfer.** Multi-token prediction is reported about 22% faster on Apple Silicon. Here it was slower (41% of guesses accepted), because checking guesses pulls more experts through slow DDR4.

## Results

### Floating Chinatown island (3D web page, one prompt)

Inkling was the best local island among the first three models. Qwen4 arrived later, in round 2, and produced one of the best outputs, with its own quirks. Every model, Claude's included, has some objects passing through each other.

| Rank | Model | Result |
| --- | --- | --- |
| 1 | Claude (comparison) | Rocky underside, curved roofs, metro, smooth day/night |
| 2 | Qwen4-35B-A3B | Best-looking local island: 7.5 minutes, every requested element, good night mode; floating rocks look paper-thin with gaps |
| 3 | Inkling 2 Mini | Best of the first round: one shot, 12 minutes, tiered pagoda roofs, elevated metro, waterfalls; weird-looking flipped train, night mode too dark |
| 4 | Qwen3.8 27B (agent) | 12.8 minutes with thinking off; huge flat black roofs |
| 5 | Gemma 4 12B | Island sideways; in round 2 it claimed 12 fixes and saved nothing |

### Multi-tenant SaaS design test (`1-model-comparison/design-test/`)

All models recommended database-level isolation (PostgreSQL row-level security). Qwen4-35B-A3B gave the strongest answer (32 endpoints, correct per-transaction settings, roles kept out of the login token). Inkling 2 Mini gave the best round 1 design in 77 seconds.

### Blender bedroom (`2-blender-bedroom/`)

Qwen4-35B-A3B, driving Blender 5.1.2 through Hermes Agent, built a stylized night bedroom with a seated person at a laptop:

- About 26 minutes, 7 stages, 79 objects, saved after every stage.
- About 60 Python checks during the build plus a 24-point final check. It caught its own defects: a head floating 1 cm above the body, a desk top overlapping its legs.
- It adapted to Blender 5.1 API changes by itself.
- It was not allowed to render (the GPU was busy running it), so the comic style failed: grade about 6.5 out of 10.

### ComfyUI: finishing the image and video setup (`3-comfyui/`)

I installed ComfyUI and downloaded the models myself. Qwen4-35B-A3B, working through Hermes Agent from a staged task spec written by Claude, then finished the setup:

- Audited the install and reported what was missing before changing anything.
- Installed ComfyUI-Manager and LivePortrait. It found the environment uses `uv` instead of `pip`, and stopped when LivePortrait's requirements would have downgraded numpy 2.5.4 to 1.26.4. With the versions pinned, it installed with zero downgrades and all 8 LivePortrait nodes loaded.
- Downloaded ControlNet Union for SDXL and verified its SHA-256 against Hugging Face.
- Researched MuseTalk nodes from source code: none support the V1.5 weights.
- Wrote the two workflow files and `check_workflow.py`, then broke a workflow on purpose to prove the checker catches errors. That test exposed a bug where the checker skipped filename checks; it fixed it.

I spot-checked four of its claims (file hash, numpy version, package count, installed nodes): all four were true. The bedroom images in `3-comfyui/` were generated from its workflow, using depth and line passes rendered from the Blender scene.

### UART guide and Hindi translation

Qwen4-35B-A3B gave the most practical UART guide and clean Hindi. Inkling 2 Mini was overcautious on hardware and left English words in Hindi.

## How to view

Open any `.html` file in Chrome. Drag to orbit, scroll to zoom. Screenshots of every result are in `1-model-comparison/screenshots/`.

## Commands that worked

Qwen4-35B-A3B (llama.cpp build b12977), the 51.8 tok/s setup:

```
llama-server -m Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf -ngl 99 -cmoe --moe-cache-mib 6000 --fit off -fa on -c 65536 --cache-type-k q8_0 --cache-type-v q8_0 --jinja -np 1 --alias qwen4-35b --port 8080 --load-mode mmap --lazy-mode on -ot per_layer_token_embd=CPU --temp 1.0 --top-p 0.95 --top-k 20 --min-p 0.0
```

| Part | What it does |
| --- | --- |
| `-cmoe` | Keeps all experts in normal RAM |
| `--moe-cache-mib 6000` | Keeps the busiest experts in a 6 GB GPU cache |
| `-ot per_layer_token_embd=CPU` | Puts the 20B lookup table on the CPU side |
| `-c 65536` | 64K tokens of memory |
| `--cache-type-k q8_0 --cache-type-v q8_0` | Stores that memory in 8 bits, half the size |

Inkling 2 Mini (llama.cpp build b12845):

```
llama-server -m <inkling .gguf> -ngl 99 -fa on -ncmoe 8 -c 65536 --jinja --port 8080
```

Ollama settings: `OLLAMA_FLASH_ATTENTION=1`, `OLLAMA_KV_CACHE_TYPE=q8_0`, `OLLAMA_CONTEXT_LENGTH=81920`.

## Still to test

- Inkling 2 Mini on the same round 2 prompts and the Blender task (until then, Qwen4 is "best on my tests so far", not best overall).
- gpt-oss-20b, the model most suggested in comments.
- A larger GPU expert cache (8000 MiB) for Qwen4.

## Lessons

1. Fit beats size.
2. Small models can't see their own mistakes: always check the output.
3. A local agent can do real work if every step has a check and the task has stop rules.
4. Benchmarks are not your PC: measure on your own hardware.

## December 2026: engines and quantization

| Test | Folder | Short result |
| --- | --- | --- |
| Video editing by a local agent (Strata vs llama.cpp, 2 rounds) | [`5-video-editing/1-long-tasks-14-dec/`](5-video-editing/1-long-tasks-14-dec/) | Strata writes ~2.3x faster (about 120 vs 55 tok/s); best framing came from Strata, best joke caption from llama.cpp; none postable as-is |
| ISTA vs Unsloth 3-bit quant of Qwen4 (blind, 16 answers) | [`4-quantization-ista-vs-unsloth/`](4-quantization-ista-vs-unsloth/) | ISTA about 7% faster with cleaner Hindi; tie on the UART guide |
| Vague prompt vs detailed plan, 10 video editing runs | [`5-video-editing/2-vague-vs-plan-25-dec/`](5-video-editing/2-vague-vs-plan-25-dec/) | "Edit this video" gave no usable reel; a complete plan gave three nearly postable ones |

All of these are one-shot results: one prompt, no follow-up fixes. Better prompting would likely improve them, and a rerun can also come out worse.
