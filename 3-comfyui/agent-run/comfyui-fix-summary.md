# ComfyUI Fix Summary — 2026-12-08

## What was broken / missing at the start (Stage 1 audit)
1. **LivePortraitKJ**: cloned into `custom_nodes` but dependencies never installed — and its `requirements.txt` pins `numpy<=1.26.4`, which would have **downgraded** the working stack (numpy 2.5.4, scipy 1.18.1, torch 2.11.0+cu128, torchvision 0.26.0+cu128).
2. **`models\controlnet` was empty** (needed for the bedroom ControlNet workflow).
3. **MuseTalk**: the weights on disk are **V1.5** (`musetalkV15\unet.pth`), but **no ComfyUI node supports V1.5** — the three inference nodes (chaojie, kijai, AIFSH) all hardcode the V1.0 path; the fourth (MuseTalkUtils) is a preprocess/postprocess utility.
4. **No workflow templates** existed.
5. **Bedroom reference images missing**: `bedroom-depth.png` / `bedroom-lines.png` are not in "Claude outputs" and were not found anywhere on the machine (only unrelated `bedroom.blend` files elsewhere).

## What was fixed (this session, Stages 2b + 3)
1. **LivePortraitKJ installed safely** — `overrides.txt` pinned `numpy==2.5.4` / `scipy==1.18.1`; dry-run showed 21 new packages, **zero removals/downgrades**; real install completed; ComfyUI started with **zero IMPORT FAILED** and all **8 LivePortrait nodes registered** (Process, Retargeting, Composite, Croppers, Loaders, Model loader). Env freeze saved before install (`logs\venv-before-liveportrait.txt`).
2. **ControlNet Union** downloaded + SHA-256 verified (Stage 2c) → `controlnet-union-sdxl-promax.safetensors` in `models\controlnet`.
3. **Two workflow templates written and validated** (API format, never queued):
   - `workflows\sdxl-controlnet-bedroom.json` — SDXL + two chained ControlNet applies (depth 0.6, canny/lineart 0.4), 1344×768.
   - `workflows\wan22-image-to-video.json` — Wan 2.2 TI2V 5B I2V, 1280×704, 121 frames @ 24 fps, prompts as placeholders.
4. **`workflows\check_workflow.py`** built and proven:
   - Validates class_type, input names, required inputs, allowed values (incl. model filenames, sampler/scheduler, union type), link targets, link indices.
   - **Negative test passed**: a deliberately broken workflow → `FAILED (4 problems)` (unknown node, bad ckpt name, missing link target, bad sampler name).
   - Patched mid-session to handle ComfyUI 0.45's tagged combo specs (`["COMBO", {...}]`, `COMFY_DYNAMICCOMBO_V3`) so filename/value checks actually run.
   - **Final run: `OK` for both workflows** (exit 0).
5. **Clean shutdown**: ComfyUI stopped via the port-8188 method (listener PID 23360 + launcher PID 12356 stopped; port 8188 verified closed; no real main.py process remains). **llama-server (PID 19308) untouched; no /prompt call was ever made.** The temporary `X:` subst drive was removed.

## What still needs you
1. **Provide the images**: `bedroom-depth.png`, `bedroom-lines.png` (for the SDXL workflow) and `INPUT_IMAGE.png` (for the wan22 workflow) — drop them into `ComfyUI\input\`. Everything else in both workflows is validated and ready.
2. **MuseTalk — parked, your call later**: no ComfyUI node supports V1.5. Supporting it would need a code change to one of the nodes (or a different node) **plus** ~825 MB of support files that are not on disk (whisper `tiny.pt`, `sd-vae-ft-mse` VAE, DWPose `dw-ll_ucoco_384.pth`, face-parse `resnet18`, `79999_iter.pth`).
3. Optional: the temp copy `ComfyUI\overrides-liveportrait.txt` can be deleted anytime (the canonical pin file lives at `Claude outputs\logs\overrides.txt`).

## Files produced
- `Claude outputs\workflows\sdxl-controlnet-bedroom.json`
- `Claude outputs\workflows\wan22-image-to-video.json`
- `Claude outputs\workflows\check_workflow.py`
- `Claude outputs\logs\venv-before-liveportrait.txt` (pre-install freeze)
- `Claude outputs\logs\overrides.txt` (numpy/scipy pins)
- `Claude outputs\comfyui-fix-report.md` (append-only, Stages 1–3 complete)
- `Claude outputs\comfyui-fix-summary.md` (this file)

## Known environment quirk (worked around)
`uv 0.12.5` on this machine splits `--override`/`-r` path arguments on spaces (paths containing "Claude outputs" fail). Workaround: run uv against a space-free path (`subst X:` drive, or copy files to a temp dir). `--python "<path with space>"` is unaffected. Documented in the report; no action needed unless you hit it again.
