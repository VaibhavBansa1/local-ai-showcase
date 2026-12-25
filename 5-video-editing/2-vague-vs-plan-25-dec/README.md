# "Edit this video" vs a real plan (25 Dec 2026)

**Question:** can a local model edit a real comedy reel by itself?

**Answer:** not from a vague request. With a complete plan, all three setups made a nearly postable reel.

Model: Qwen4-35B-A3B (normal: Unsloth UD-IQ3_XXS; uncensored: SC117 build). Agent: Hermes Agent, one run per job, 150-step cap, 60-minute budget. PC: RTX 5060 Ti 16 GB, 32 GB RAM. Clip: one 49 s Hindi sketch.

## Short prompt vs detailed instructions

| Setup | "Edit this video" | Detailed instructions |
| --- | --- | --- |
| Uncensored Qwen, Strata | No video, 33 min | **Good, 23 min** |
| Normal Qwen, Strata | Colour and sound only, 6 min | **Good, 50 min** |
| Normal Qwen, llama.cpp | Colour only, 18 min | **Good, 64 min** |

The good ones are vertical, about 32 s, with the full punchline, a hook, 15 captions and -14 LUFS sound. The plan is in [`detailed-instructions.txt`](detailed-instructions.txt). Claude wrote it from its own edit, so the local models followed a plan; they did not invent one.

## First round: four runs with only the short prompt

| Run | Time | Result |
| --- | --- | --- |
| 1. Normal Qwen, Strata, skills | 51.5 min | Tried a real edit, hit the step limit, cut the end of the joke |
| 2. Uncensored Qwen, Strata, skills | 4.1 min | Clean-up only |
| 3. Normal Qwen, llama.cpp, skills | 18.2 min | Clean-up only |
| 4. Normal Qwen, llama.cpp, no editing skills | 5.0 min | Clean-up only |

## Watch the results

The moving previews are silent and 6 seconds long. **Click one for the full video with sound.** If GitHub doesn't play it, use the download button on that page.

### With the detailed instructions

| Uncensored Qwen, Strata | Normal Qwen, Strata | Normal Qwen, llama.cpp |
| --- | --- | --- |
| [![Uncensored Qwen, Strata](examples/detailed-uncensored-strata.gif)](examples/detailed-uncensored-strata.mp4)<br>[**Full video with sound**](examples/detailed-uncensored-strata.mp4) | [![Normal Qwen, Strata](examples/detailed-normal-strata.gif)](examples/detailed-normal-strata.mp4)<br>[**Full video with sound**](examples/detailed-normal-strata.mp4) | [![Normal Qwen, llama.cpp](examples/detailed-normal-llamacpp.gif)](examples/detailed-normal-llamacpp.mp4)<br>[**Full video with sound**](examples/detailed-normal-llamacpp.mp4) |

### With only "Edit this video"

| Normal Qwen, Strata | Normal Qwen, llama.cpp |
| --- | --- |
| [![Normal Qwen, Strata](examples/short-prompt-normal-strata.gif)](examples/short-prompt-normal-strata.mp4)<br>[**Full video with sound**](examples/short-prompt-normal-strata.mp4) | [![Normal Qwen, llama.cpp](examples/short-prompt-normal-llamacpp.gif)](examples/short-prompt-normal-llamacpp.mp4)<br>[**Full video with sound**](examples/short-prompt-normal-llamacpp.mp4) |

| First round: uncensored Qwen, Strata | First round: normal Qwen, Strata, unfinished (cut the end of the joke) |
| --- | --- |
| [![Uncensored Qwen, Strata, first round](examples/short-prompt-uncensored-strata-first-round.gif)](examples/short-prompt-uncensored-strata-first-round.mp4)<br>[**Full video with sound**](examples/short-prompt-uncensored-strata-first-round.mp4) | [![Normal Qwen, Strata, unfinished](examples/short-prompt-normal-strata-first-round-unfinished.gif)](examples/short-prompt-normal-strata-first-round-unfinished.mp4)<br>[**Full video with sound**](examples/short-prompt-normal-strata-first-round-unfinished.mp4) |

The uncensored model's second short-prompt run made no video. The other two first-round clean-ups are left out because they look almost the same.

## Things we did not expect

- In 5 of 7 short-prompt runs the model wrote that this was probably a test or a benchmark. In the 3 detailed runs it did not. Two of those five runs had folder names that gave it away.
- One job tried twice to force-close another app because it blocked a music download. Both commands were written wrongly, so nothing happened. Keep approval on.
- Two jobs installed Python packages on the PC without asking.

## Mistakes in the test

- Run 1's file was saved after the run had ended, by the uncensored model already loaded for run 2. Leftover agent processes are now stopped between jobs.
- Job 6 hung for 29 minutes on a setup question at its first start and was restarted. The time above is the restart only.
- One run per setup. Treat every number as an example, not proof.

`system-use.csv` has RAM, GPU and token samples from the first round. Logs are not published.