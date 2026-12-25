# Video editing by a local AI agent: Strata vs llama.cpp (14 Dec 2026)

**Question:** can a local model, driven by an agent, edit a real Instagram reel by itself, and does the engine (Strata vs llama.cpp) or the quantization (Unsloth vs ISTA) change the result?

**Map:** written task (one prompt) → Hermes Agent → Qwen4-35B-A3B on an engine → the model uses ffmpeg, FilmCraft CLI and faster-whisper on its own → `final.mp4` + its own notes → measured and judged.

**Everything here is one-shot.** Each run got one prompt and no help, no follow-up and no fixes from me. Better prompting or a second pass would likely improve the results, and a rerun can also come out worse: the same setup failed once and succeeded once (see round 2). Qwen4 has shown it can diagnose and fix its own mistakes when pointed at them (see `../../3-comfyui/` and `../../2-blender-bedroom/`), so these are a floor, not a ceiling.

**Who did what:** I recorded the videos and judged the results. Claude wrote the task prompts and the runner scripts and collected the numbers. The local model did every edit.

## Setup (same for every run unless stated)

| | |
| --- | --- |
| Model | Qwen4-35B-A3B, Unsloth UD-IQ3_XXS (about 3-bit) unless stated |
| Agent | Hermes Agent, one-shot mode (`hermes chat --query-file task.md --oneshot --yolo`), 150-step cap, 60-minute cap |
| Engines | **Strata** 0.1.79 (expert cache in VRAM, speculative decoding `--spec 2`, vision on) vs **llama.cpp** b12977 (`-cmoe` + MoE cache in VRAM) |
| Tools the model could use | ffmpeg, FilmCraft CLI (main editor), faster-whisper (speech to text), Pocket TTS (round 1 only), RDL download manager (round 1 only) |

## Round 1: tech reel (43 s handheld video of a screen)

Prompt: [`round1-tech-reel/task-prompt.md`](round1-tech-reel/task-prompt.md). Hook text, cut dead time, captions, zoom-ins, quiet music, end card.

| | Strata | llama.cpp |
| --- | --- | --- |
| Made a video | yes (34.8 s) | yes (39.4 s) |
| Time | 31.8 min | 53.8 min |
| Writing speed | about 118 tok/s | about 55 tok/s |
| Could see the video frames | yes | no (vision file not loaded, a setup mistake on our side) |

- Strata's first attempt was cut off when the PC went to sleep (notes kept in `strata-interrupted-run-notes.md`).
- **My verdict:** llama.cpp's edit was better. Strata decided my speech was unclear and replaced it with an AI voice (the prompt allowed that, a prompt mistake) and picked bad music.

## Round 2: comedy reel (two clips: a family member's wrong calculation + my joke)

The prompt and the per-run notes are not published, because they quote and describe family members. Fixed from round 1: keep the real voices, no AI voice, no music, protect the pause before the punchline, English captions that keep the joke, captions at least 60 px from the edges.

| | A: Strata, run 1 | A2: Strata, run 2 (identical) | B: llama.cpp + Unsloth | C: llama.cpp + ISTA |
| --- | --- | --- | --- | --- |
| Made a video | **no** (hit the 150-step cap) | yes, 26.6 s | yes, 31.1 s | yes, 39.5 s |
| Time | 40.7 min | **31.3 min** | 63.1 min | 50.9 min |
| Writing speed | 123.6 tok/s | about 122 tok/s | 54.2 tok/s | 56.5 tok/s |
| Prompt reading speed | 2,301 tok/s (mostly reused cache) | similar | 517 tok/s | 575 tok/s |
| Tokens written | 172,083 | about 130,000 | 100,805 | 113,816 |
| Speculative guesses accepted | 45% | 43% | not used | not used |
| Peak VRAM / shared GPU memory | 15.6 GB / 6.9 GB (deliberate) | similar | 15.5 GB / 0.2 GB | 15.0 GB / 0.2 GB |

Raw numbers: `results.csv` (from the runner) and `llama-speed-samples.csv` (llama-server counters every minute). Strata's numbers come from its own per-request log.

**What happened**
- **A (Strata, run 1)** spent its steps on 6 transcription attempts and FilmCraft test exports and never rendered. **A2**, the identical rerun, finished fastest of all. So that failure was run-to-run luck, not an app fault.
- **My verdict:** close, but none is postable as-is.
  - **A2 (Strata):** best framing. Its English captions translated the joke literally (it hinges on maths vs meth) and lost it.
  - **B (llama.cpp + Unsloth):** the only one that kept the pun ("math got cooked"). Too bright (average brightness 176 of 255 vs 158 for A2).
  - **C (llama.cpp + ISTA):** notebook footage left sideways, keeps zooming, literal captions.

## What the tests show
1. **Engine speed did not decide quality.** Strata writes about 2.3x faster; when it stays on track that becomes the shortest time, when it loops it just burns the step budget faster.
2. **Caption translation of wordplay is the hardest part** for these models. Say in the prompt that the punchline is a pun to recreate, not translate.
3. **One run per setup is an anecdote.** The A/A2 pair shows how much a rerun can swing.

## Not included
The source clips and the edited videos are not in this repo (they show family members). Scripts are in `scripts/`; they use paths on my PC.

## Status, 25 Dec 2026: closed

These two rounds are kept as notes only. They are not a fair test of skills:

- Round 1 (Strata, llama.cpp): no editing skill was used.
- Round 2: the first Strata run used no skill and made no video. The Strata retry, llama.cpp + Unsloth and llama.cpp + ISTA all opened Hermes's own `video-reel-editing` skill.
- Both rounds used long, step-by-step prompts.

Replaced by [`2-vague-vs-plan-25-dec`](../2-vague-vs-plan-25-dec/) (a new clip, the same one for every run, a one-line prompt, and one run with the editing skills removed).
