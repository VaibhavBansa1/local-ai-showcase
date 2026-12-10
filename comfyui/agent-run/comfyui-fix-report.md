# ComfyUI Fix Report

Append-only log. One section per stage: what was done, the check, the result.

---

## Environment (recorded once)

- **Venv Python (used for everything):** `D:\files\A_Project_folder\ai influencer\ComfyUI\.venv\Scripts\python.exe`
  - The `.venv` lives **inside** the ComfyUI folder (`ComfyUI\.venv`). No `.venv` in the parent `ai influencer` folder.
- **Project folder:** `D:\files\A_Project_folder\ai influencer`
- **ComfyUI folder:** `D:\files\A_Project_folder\ai influencer\ComfyUI`
- **Report file:** `D:\files\A_Project_folder\ai influencer\Claude outputs\comfyui-fix-report.md`
- **GPU:** NVIDIA GeForce RTX 5060 Ti, 16283 MB VRAM (16 GB), single GPU.
- **Rule reminder:** never queue a generation, never call `/prompt`. Only `/system_stats` and `/object_info` allowed. Stop ComfyUI only by recorded PID.

---

## STAGE 1 — AUDIT (no changes made)

### What I did
Read the READMEs, listed the models/custom_nodes/setup trees, ran the torch check, started ComfyUI via the recorded PID method, polled `/system_stats`, scanned the logs, then stopped ComfyUI by PID.

### Checks and results

**1. ComfyUI version**
- `comfyui_version.py`: `__version__ = "0.45.0"`
- `/system_stats` `comfyui_version`: `0.45.0`
- `git log -1 --oneline`: `4d64a8b Conform Concatenate Video clips to the first clip's frame rate and audio (FRONT-3775) (#17621)`

**2. models\ folder tree (size | path)** — non-placeholder files only:
```
6,938,078,334 | checkpoints\sd_xl_base_1.0.safetensors            (SDXL base 1.0, ~6.5 GiB)
9,999,658,848 | diffusion_models\wan2.2_ti2v_5B_fp16.safetensors  (Wan 2.2 TI2V 5B, ~9.3 GiB)
6,735,906,897 | text_encoders\umt5_xxl_fp8_e4m3fn_scaled.safetensors (UMT5-XXL fp8, ~6.3 GiB)
1,409,400,960 | vae\wan2.2_vae.safetensors                          (Wan 2.2 VAE, ~1.3 GiB)
    3,361,936 | liveportrait\appearance_feature_extractor.safetensors
  114,666,491 | liveportrait\landmark.onnx
  112,496,256 | liveportrait\motion_extractor.safetensors
  221,771,768 | liveportrait\spade_generator.safetensors
      911,836 | liveportrait\stitching_retargeting_module.safetensors
  182,158,564 | liveportrait\warping_module.safetensors
          748 | musetalk\musetalkV15\musetalk.json
3,400,074,924 | musetalk\musetalkV15\unet.pth                      (MuseTalk V1.5 UNet, ~3.2 GiB)
```
- `models\controlnet\` is **EMPTY** (only the `put_controlnets_and_t2i_here` placeholder). The ControlNet Union model is NOT present yet — this is what Stage 2c downloads.
- `models\configs\` holds the usual LCM/SD yaml files (not model weights).
- **Note for Stage 2d:** the MuseTalk folder has only `unet.pth` + `musetalk.json`. The usual supporting files (wav2vec2, whisper, face-detection/dlib) are **not** present here.

**3. custom_nodes\ contents**
```
__pycache__/
example_node.py.example   (5281 bytes — not a real node, .example suffix)
websocket_image_save.py   (1348 bytes — the only loaded custom node)
```
- No real third-party custom nodes installed yet. Confirmed at startup: the only custom node loaded was `websocket_image_save.py`.

**4. torch check** (`<venv python> -c "import torch; print(torch.__version__, torch.cuda.is_available())"`)
- Output: `2.11.0+cu128 True`  → PyTorch 2.11.0 built for CUDA 12.8, CUDA available = True.

**5. setup\DONE**
- **Exists** (`setup\DONE`, 0 bytes, dated Nov 12). Also `setup\python-ready` exists. The initial model/Python download completed.

**6. ComfyUI startup (start → poll → stop)**
- Started with: `Start-Process -FilePath <venv python> -ArgumentList "main.py","--listen","127.0.0.1","--port","8188" -WorkingDirectory <ComfyUI> -RedirectStandardOutput ...comfy-out.log -RedirectStandardError ...comfy-err.log -PassThru`
- **Recorded PID: 23980**
- `/system_stats` returned HTTP 200 after ~15 s.
- `/system_stats` key values: python 3.12.10, pytorch 2.11.0+cu128, device `cuda:0 NVIDIA GeForce RTX 5060 Ti`, vram_total 17074749440 (~16 GB), ram_total ~32.5 GB.
- **Startup errors in logs: NONE.** No `IMPORT FAILED`, no `Traceback`, no `ERROR`.
- Benign warnings only (informational, not blocking):
  - `On windows we are currently forcing single GPU mode in ComfyUI due to a Nvidia related issue`
  - `WARNING: You need pytorch with cu130 or higher to use optimized CUDA operations.` (torch is cu128; this is a suggestion for faster ops, not required)
  - triton backend unavailable (`No module named 'triton'`) — optional.
  - `No OpenGL_accelerate module loaded` — optional.
- Stopped with `Stop-Process -Id 23980 -Force`. Verified: process gone (`STOPPED`), port 8188 no longer listening (`PORT CLOSED`).

### Stage 1 result
ComfyUI 0.45.0 installs and starts cleanly on the RTX 5060 Ti. All six README models are present except the ControlNet Union model (not yet downloaded) and the MuseTalk supporting files (only UNet present). No real custom nodes are installed yet. No startup errors. **Stopping here and waiting for "go" before Stage 2.**

---

## STAGE 2 — INSTALL (2a done · 2c done · 2b BLOCKED · 2d research-only)

You said "go" and added two rules for Stage 2 onward:
1. **Windows stop procedure:** the `.venv` `python.exe` is a launcher that spawns the real Python as a child, so the recorded PID may not be ComfyUI itself. To stop: get the listening PID via `(Get-NetTCPConnection -LocalPort 8188 -State Listen).OwningProcess`, stop that PID **and** the recorded launcher PID, then confirm port 8188 is closed and no python process has `main.py` in its command line (`Get-CimInstance Win32_Process | Where-Object CommandLine -like '*main.py*'`). **Never stop python processes by name.**
2. **2d addition:** for each MuseTalk package also list the extra model files it needs beyond `unet.pth` (whisper, VAE, face detection, face parsing, etc.), with sizes and download sources if the README gives them. **Download nothing.**

### STAGE 2a — ComfyUI-Manager

**What I did**
- `git clone https://github.com/ltdrdata/ComfyUI-Manager` into `ComfyUI\custom_nodes\`. Cloned OK (git 2.56.1.windows.1).
- It has a `requirements.txt`.

**The pip problem (deviation from the literal instruction)**
- The rule says "install it with the venv's pip." **The ComfyUI `.venv` has no pip module** — `python -m pip` fails with `No module named pip`.
- Cause: the venv was created by **uv** (`pyvenv.cfg` contains `uv = 0.12.5`, Python 3.12.10). uv-created venvs ship without pip by default.
- `setup\run.ps1` (the project's own installer) installs with `uv pip install --python $Py ...`, so uv is the sanctioned tool here and it targets the venv's Python explicitly (respects hard rule #1 — no system Python, no bare `python`/`pip`).
- **Action taken:** `uv pip install --python <venv python> -r requirements.txt`. Result: **Installed 26 packages in 1.57s** (GitPython, PyGithub, matrix-nio, transformers, huggingface-hub, typer, rich, typing-extensions, toml, nh3, cryptography, pynacl, etc.). A benign "Failed to hardlink files; falling back to full copy" warning appeared — harmless.

**Check / result**
- Manager files present in `custom_nodes\ComfyUI-Manager\`. The full import check (start ComfyUI → no `IMPORT FAILED` → list loaded nodes) is deferred to the Stage 2 verification step, which is blocked by 2b — see below.

### STAGE 2b — ComfyUI-LivePortraitKJ — **BLOCKED, awaiting your decision**

**What I did**
- `git clone https://github.com/kijai/ComfyUI-LivePortraitKJ` into `custom_nodes\`. Cloned OK.
- Per the rule, ran the dry-run first: `uv pip install --dry-run --python <venv python> -r requirements.txt`.

**The dry-run result — this is why I stopped**
- LivePortraitKJ's `requirements.txt` pins `numpy<=1.26.4`. The venv currently has **numpy 2.5.4**.
- The dry-run resolves to:
  - **`- numpy==2.5.4` → `+ numpy==1.26.4`** (downgrade)
  - **`- scipy==1.18.1` → `+ scipy==1.17.1`** (downgrade)
  - plus ~23 new packages (onnxruntime-gpu 1.32.0, mediapipe 1.3.0, opencv-python / opencv-contrib-python 4.11.0.86, onnx2torch 1.5.15, onnx 1.23.2, pykalman 0.11.2, matplotlib 3.11.2, protobuf 7.36.2, ml-dtypes 0.5.4, etc.).
- **torch and torchvision are NOT touched** (they stay 2.11.0+cu128 / 0.26.0+cu128).

**Why this is a stop**
- Your rule: "If it would change torch, torchvision **or numpy**, STOP and ask me." numpy would change (2.5.4 → 1.26.4). So I stopped and did **not** install LivePortraitKJ's requirements.
- **Decision needed from you:** downgrade numpy to 1.26.4 (and scipy to 1.17.1) to satisfy LivePortraitKJ, or skip LivePortraitKJ, or some other choice. I did nothing further on 2b.

### STAGE 2c — ControlNet Union model

**What I did**
- Got the official SHA-256 from the Hugging Face tree API: `https://huggingface.co/api/models/xinsir/controlnet-union-sdxl-1.0/tree/main` → file `diffusion_pytorch_model_promax.safetensors`, size 2,513,342,408 bytes, `lfs.oid` = SHA-256.
- Downloaded with `curl.exe -L -C -` to `ComfyUI\models\controlnet\controlnet-union-sdxl-promax.safetensors`. Completed (2.33 GiB).

**SHA-256 comparison**
- **Official (HF `lfs.oid`):** `9fae2e50cb431bfcbe05822b59ec2228df545ef27f711dea8949e9f4ed9f7cdc`
- **Computed (chunked SHA-256 via venv Python):** `9fae2e50cb431bfcbe05822b59ec2228df545ef27f711dea8949e9f4ed9f7cdc`
- **Result: MATCH.** File size on disk = 2,513,342,408 bytes (exact match to the HF `lfs` size).

(Note: `Get-FileHash` is not available in this PowerShell, so the hash was computed with a chunked SHA-256 script run by the venv Python. Same algorithm, same result.)

### STAGE 2d — MuseTalk node packages (research only — NOTHING installed, NOTHING downloaded)

**Method:** GitHub API search + per-repo source inspection. For each package: GitHub URL, last commit date (from `https://api.github.com/repos/<owner>/<repo>/commits?per_page=1`), V1.5 support with the exact proof line/file, and extra model files.

**Important context — what "V1.5" means here:** the Hugging Face weight repo `TMElyralab/MuseTalk` contains BOTH versions:
- `musetalk/pytorch_model.bin` = **V1.0** UNet
- `musetalkV15/unet.pth` + `musetalkV15/musetalk.json` = **V1.5** UNet

The files already on this PC are `models\musetalk\musetalkV15\unet.pth` (3,400,074,924 bytes) + `musetalk.json` (748 bytes) — i.e. **V1.5**. Every inference package below hardcodes the **V1.0** path (`musetalk/pytorch_model.bin`), so none of them would load the V1.5 weights you already have without a code change.

**Packages found (4):**

**1. chaojie/ComfyUI-MuseTalk**
- URL: `https://github.com/chaojie/ComfyUI-MuseTalk`
- Last commit: **2024-04-05** ("fix bugs"); repo last pushed 2024-05-22. ★304.
- **V1.5 support: NO.** Proof — `musetalk/utils/utils.py` lines 29-30 hardcode the V1.0 paths:
  ```
  unet = UNet(unet_config=f"{MuseVCheckPointDir}/musetalk/musetalk.json",
              model_path=f"{MuseVCheckPointDir}/musetalk/pytorch_model.bin")
  ```
  (`musetalk/` = V1.0, not `musetalkV15/`.) A scan of all 38 `.py` files found **0** references to "V1.5"/"v15".
- Model folder: `MuseVCheckPointDir = <diffusers cache>/TMElyralab/MuseTalk` (auto-downloads the whole HF repo).
- **Extra model files needed beyond unet.pth** (sizes measured live; sources are the URLs I actually fetched):
  - `whisper/tiny.pt` — **75,572,083 bytes (~72 MB)** — `https://openaipublic.azureedge.net/main/whisper/models/65147644a518d12f04e32d6f3b26facc3f8dd46e5390956a9424a650c0ce22b9/tiny.pt`
  - `sd-vae-ft-mse/` — **334,643,276 bytes (~319 MB)** — `https://huggingface.co/stabilityai/sd-vae-ft-mse/resolve/main/diffusion_pytorch_model.safetensors`
  - `dwpose/dw-ll_ucoco_384.pth` — **406,878,486 bytes (~388 MB)** — `https://huggingface.co/yzd-v/DWPose/resolve/main/dw-ll_ucoco_384.pth`
  - `face-parse-bisent/resnet18-5c106cde.pth` — **46,827,520 bytes (~45 MB)** — `https://download.pytorch.org/models/resnet18-5c106cde.pth`
  - `face-parse-bisent/79999_iter.pth` — **size not retrieved / unknown** (README lists it; commonly sourced from the `zllrunning/face-parsing.PyTorch` project — exact source/size not confirmed, not guessing).
- Also requires the mmlab stack (`openmim`, `mmengine`, `mmcv>=2.0.1`, `mmdet>=3.1.0`, `mmpose>=1.1.0`) + ffmpeg per the README.

**2. kijai/ComfyUI-MuseTalk-KJ**
- URL: `https://github.com/kijai/ComfyUI-MuseTalk-KJ`
- Last commit: **2024-04-05** (a merge commit); repo last pushed 2024-05-21. ★69.
- **V1.5 support: NO.** Proof — `nodes.py` line 65 hardcodes the V1.0 path:
  ```
  unet_weight_path = os.path.join(model_path, "musetalk","pytorch_model.bin")
  ```
  A scan of all 13 `.py` files found **0** references to "V1.5"/"v15".
- Model folder: `folder_paths.models_dir/musetalk`; it `snapshot_download`s the whole `TMElyralab/MuseTalk` repo.
- **Extra model files needed beyond unet.pth:**
  - `whisper/checkpoints/tiny.pt` — auto-downloaded at runtime (`nodes.py` line 228 → `script_directory/musetalk/whisper/checkpoints/tiny.pt`). ~72 MB (same whisper tiny).
  - The rest comes from the same `TMElyralab/MuseTalk` snapshot. README describes it as a "native (as much as possible) implementation," so it pulls fewer external mmlab deps than the others.
  - (README body is short — description + link to the original repo; no separate per-file size list given.)

**3. AIFSH/ComfyUI-MuseTalk_FSH**
- URL: `https://github.com/AIFSH/ComfyUI-MuseTalk_FSH`
- Last commit: **2024-05-22** ("Update README.md"); repo last pushed 2024-06-14. ★25.
- **V1.5 support: NO.** Proof — `musetalk/utils/utils.py` lines 21-22 hardcode the V1.0 paths:
  ```
  unet = UNet(unet_config=os.path.join(base_dir,"musetalk/musetalk.json"),
              model_path=os.path.join(base_dir,"musetalk/pytorch_model.bin"))
  ```
  A scan of all 38 `.py` files found **0** references to "V1.5"/"v15".
- Model folder: a `base_dir` passed to `load_all_model` (its own `models/` folder; you place the weights there or use its MuseTalk.zip).
- **Extra model files needed beyond unet.pth** (README lists the same component set as chaojie):
  - `whisper/tiny.pt` (~72 MB), `sd-vae-ft-mse/` (~319 MB), `dwpose/dw-ll_ucoco_384.pth` (~388 MB), `face-parse-bisent/resnet18-5c106cde.pth` (~45 MB), `face-parse-bisent/79999_iter.pth` (size not retrieved / unknown).
- Requires the mmlab stack + ffmpeg per the README.

**4. xuhongming251/ComfyUI-MuseTalkUtils**
- URL: `https://github.com/xuhongming251/ComfyUI-MuseTalkUtils`
- Last commit: **2025-04-16** (merge of a publish-yaml PR) — the most recently touched of the four. ★22.
- **V1.5 support: unknown.** This package is described as "MuseTalk ComfyUI **Preprocess and Postprocess** Nodes" — a utility (pre/post-processing + training helpers), **not** the main inference node. I did not run the V1.5 source scan on it, so I assert neither support nor lack of it. Marked **unknown** per your rule (never guess).
- **Extra model files:** not enumerated (preprocess/postprocess utility; its model needs weren't part of this pass). Marked unknown / not assessed.

**2d summary:** All four packages are stale (last real code commits Apr–May 2024, except the xuhongming utility's 2025 yaml tweak). The three inference packages (chaojie, kijai, AIFSH) all hardcode **V1.0** (`musetalk/pytorch_model.bin`) and have **zero** V1.5 references, while the weights on this PC are **V1.5** (`musetalkV15/unet.pth`). As-is, none of them would load your existing V1.5 UNet without a code change. **No MuseTalk package was installed and no model file was downloaded** (per your instruction).

---

## Stage 2 status
- **2a ComfyUI-Manager:** installed (via uv, since the venv has no pip).
- **2b LivePortraitKJ:** cloned but **NOT installed** — blocked on your numpy decision (dry-run would downgrade numpy 2.5.4→1.26.4 and scipy 1.18.1→1.17.1; torch/torchvision untouched).
- **2c ControlNet Union:** downloaded + SHA-256 **verified match**.
- **2d MuseTalk:** research only, nothing installed/downloaded. V1.0-vs-V1.5 mismatch flagged.
- **Stage 2 verification (start ComfyUI → confirm no `IMPORT FAILED` → list loaded custom nodes → stop by PID) is NOT run yet**, because it depends on 2b being resolved. Waiting for your numpy decision and your MuseTalk direction.

---

## DECISION LOG (user, 2026-12-08)

1. **2b: do NOT downgrade numpy or scipy.** (a) save env freeze; (b) create `overrides.txt` pinning numpy==2.5.4 and scipy==1.18.1; (c) dry-run install of LivePortraitKJ requirements with the override — stop if torch/torchvision/numpy/scipy would still change; (d) otherwise install for real; (e) start ComfyUI, check LivePortraitKJ loads without "IMPORT FAILED" — if it fails, rename `custom_nodes\ComfyUI-LivePortraitKJ` to `.bak`, record the exact error, continue; stop ComfyUI with the port-8188 method.
2. **MuseTalk: install nothing. Parked for later.** Note in report: no ComfyUI node supports V1.5.
Then Stage 3 exactly as in the original task, including check_workflow.py. Append results, write comfyui-fix-summary.md, send summary.

---

## STAGE 2b (RESOLVED) — LivePortraitKJ installed with version pins

**Pre-checks (uv pip freeze):** numpy==2.5.4, scipy==1.18.1, torch==2.11.0+cu128, torchvision==0.26.0+cu128. LivePortraitKJ requirements: pyyaml, numpy<=1.26.4, opencv-python, onnxruntime-gpu, pykalman, mediapipe, onnx2torch.

**(a) Environment freeze saved:** `Claude outputs\logs\venv-before-liveportrait.txt` — 112 packages, includes the four pinned versions above.

**(b) Overrides created:** `Claude outputs\logs\overrides.txt` containing `numpy==2.5.4` and `scipy==1.18.1` (with a comment header).

**Tooling quirk (documented, worked around):** uv 0.12.5 on this machine **splits `--override`/`-r` argument values on spaces** — reproduced 3× with absolute path, relative path, and `--opt=value` form (error: `File not found: ...ai` / `` `Claude` ``). `--python <path with space>` is NOT affected. Workarounds used:
- First dry-run: byte-identical copies in a space-free temp dir (`C:\Users\vaibh\AppData\Local\Temp\lpkj\`, sha256 verified equal).
- Real install + final checks: **`subst X: "D:\files\A_Project_folder\ai influencer"`** (user-suggested), overrides copy at `X:\ComfyUI\overrides-liveportrait.txt` (sha256 `eca59e8c4263d3a200718fd8d4f4349c46778879ab096156bf8bde3cac761689`, identical to the canonical file). The canonical `Claude outputs\logs\overrides.txt` stays in place. `subst X: /d` to be removed at the end.

**(c) Dry-run result (with override):** Resolved 40 packages; "Would install 21 packages" — **all `+` (new), zero `-` (no removals/downgrades)**: absl-py 2.5.1, contourpy 1.4.0, cycler 0.12.1, flatbuffers 25.12.19, fonttools 4.69.1, kiwisolver 1.5.1, matplotlib 3.11.2, **mediapipe 1.3.0**, ml-dtypes 0.7.0, onnx 1.23.2, onnx2torch 1.5.15, **onnxruntime-gpu 1.32.0**, opencv-contrib-python 5.1.0.95, opencv-python 5.1.0.95, protobuf 7.36.2, pykalman 0.11.2, pyparsing 3.3.3, python-dateutil 4.0.0, scikit-base 0.13.2, sounddevice 0.5.6, tzdata 2026.6. **numpy/scipy/torch/torchvision untouched** → decision 1c check PASSED, proceeded to install. (The override holds: mediapipe 1.3.0 resolves fine with numpy 2.5.4 despite the `numpy<=1.26.4` pin being overridden.)

**(d) Real install:** same command without `--dry-run` → completed. Post-install freeze confirms numpy==2.5.4, scipy==1.18.1, torch==2.11.0+cu128, torchvision==0.26.0+cu128 unchanged; all new packages present.

**(e) ComfyUI startup + LivePortraitKJ load check:** Started per hard rule 5 (Start-Process, **launcher PID 12356**, logs to `logs\comfy-out.log` / `comfy-err.log`). `/system_stats` → HTTP 200 after ~15 s: comfyui 0.45.0, python 3.12.10, pytorch 2.11.0+cu128, device cuda:0 RTX 5060 Ti, vram_total 17,074,749,440. **Zero `IMPORT FAILED` / Traceback in both logs.** `/object_info`: 1073 classes, **8 LivePortrait classes registered**: DownloadAndLoadLivePortraitModels, LivePortraitComposite, LivePortraitCropper, LivePortraitLoadCropper, LivePortraitLoadFaceAlignmentCropper, LivePortraitLoadMediaPipeCropper, LivePortraitProcess, LivePortraitRetargeting. ComfyUI-Manager also loaded cleanly ("installing dependencies done").
**Result: LivePortraitKJ loads WITHOUT error → no `.bak` rename needed.** (Server left running for Stage 3; will be stopped with the port-8188 method at the end.)

---

## DECISION 2 — MuseTalk PARKED

- **Nothing installed, nothing downloaded** (per instruction). Parked for later.
- **Note (required by decision 2): no ComfyUI node supports MuseTalk V1.5.** From Stage 2d research: the three inference packages (chaojie/ComfyUI-MuseTalk, kijai/ComfyUI-MuseTalk-KJ, AIFSH/ComfyUI-MuseTalk_FSH) all hardcode the **V1.0** weight path (`musetalk/pytorch_model.bin`) with zero V1.5 references; the fourth (xuhongming251/ComfyUI-MuseTalkUtils) is a preprocess/postprocess utility whose V1.5 support was not assessed (marked unknown, never guessed). The weights on this PC are **V1.5** (`models\musetalk\musetalkV15\unet.pth` + `musetalk.json`). Supporting files (whisper tiny.pt ~72 MB, sd-vae-ft-mse ~319 MB, dwpose ~388 MB, face-parse resnet18 ~45 MB, 79999_iter.pth unknown size) are also absent. Any future MuseTalk work needs either a V1.5-capable node or a small code change + the extra model files.

---

## STAGE 3 — Workflow templates (progress checkpoint)

**Input images:** `bedroom-depth.png` and `bedroom-lines.png` are **NOT present** — not in `Claude outputs`, not anywhere under `D:\files`, not in Pictures/Documents/Downloads (only unrelated `bedroom.blend` files found elsewhere). Noted per instruction. The workflows reference them; **user must provide them before the first run.**

**Files written** (in `Claude outputs\workflows\`):
- **sdxl-controlnet-bedroom.json** (14 nodes): CheckpointLoaderSimple (`sd_xl_base_1.0.safetensors`) → CLIPTextEncode positive `POSITIVE_PROMPT_HERE` / negative `NEGATIVE_PROMPT_HERE` → ControlNetLoader (`controlnet-union-sdxl-promax.safetensors`) → SetUnionControlNetType `type="depth"` → ControlNetApplyAdvanced (strength 0.6, LoadImage `bedroom-depth.png`) → SetUnionControlNetType `type="canny/lineart/anime_lineart/mlsd"` (the union model's actual option string covering canny/lineart) → ControlNetApplyAdvanced (strength 0.4, LoadImage `bedroom-lines.png`, chained on the first apply's positive/negative outputs) → EmptyLatentImage 1344×768 batch 1 → KSampler (30 steps, cfg 7.0, dpmpp_2m/karras, seed 0, denoise 1.0) → VAEDecode → SaveImage prefix `bedroom`.
- **wan22-image-to-video.json** (12 nodes): UNETLoader (`wan2.2_ti2v_5B_fp16.safetensors`, weight_dtype `default`) → CLIPLoader (`umt5_xxl_fp8_e4m3fn_scaled.safetensors`, type `wan`) → CLIPTextEncode ×2 (placeholders) → VAELoader (`wan2.2_vae.safetensors`) → LoadImage `INPUT_IMAGE.png` → Wan22ImageToVideoLatent (vae, 1280×704, length 121, batch 1, start_image) → ModelSamplingSD3 (shift 8.0) → KSampler (20 steps, cfg 5.0, euler/simple, seed 0, denoise 1.0) → VAEDecode → CreateVideo (fps 24) → SaveVideo (prefix `wan22`, format `auto`). Prompts are placeholders as specified.
- **check_workflow.py**: fetches `/object_info` once; prints ONLY problems: unknown class_type, unknown input name, missing required input, value not in an input's allowed list (covers model filenames), links to missing node ids, link output index out of range. LoadImage files missing from `ComfyUI\input` are reported as NOTE lines (user assets), never as problems. Final line `OK` / `FAILED (n)`. Defaults to every *.json next to itself; server URL via env `COMFY_SERVER`.

**Node facts confirmed from local ComfyUI source (before first run):** ControlNetApplyAdvanced takes positive+negative and returns TWO CONDITIONING outputs (`positive`, `negative`) → chaining uses `["7",0]`/`["7",1]`; Wan22ImageToVideoLatent inputs are vae/width/height/length/batch_size/**start_image** (optional image), single LATENT output, **no conditioning inputs** (prompts go straight from CLIPLoader→CLIPTextEncode to KSampler); LoadImage returns (IMAGE, MASK); SetUnionControlNetType input is named **`type`** (not "union_controlnet_type"); SaveImage = images + filename_prefix; SaveVideo `format` is a COMFY_DYNAMICCOMBO_V3 input.

**Checker status:**
- First run against the live server: **OK for both workflows**, plus 3 NOTEs (the missing bedroom-depth.png / bedroom-lines.png / INPUT_IMAGE.png).
- Then found that ComfyUI 0.45.0's object_info serializes combo inputs with tagged specs (`["COMBO", {"options": [...]}]`, `["COMFY_DYNAMICCOMBO_V3", {"options": [{"key": ...}]}]`) which the checker's `allowed_options` did not handle → combo membership checks (model filenames, sampler/scheduler names, union types) were being skipped. **Patched** `allowed_options` to handle tagged COMBO/DYNAMICCOMBO_V3 specs (dynamic options validated by their `key` values).
- Pending: negative test (deliberately broken workflow must FAIL), re-run of both real workflows (expect OK + 3 NOTEs), stop ComfyUI via port-8188 method, write comfyui-fix-summary.md, remove `subst X:`.

---

## STAGE 3 — FINAL RESULTS (completed)

**check_workflow.py final output** (run from `workflows\` with the venv python against the running server; exit code 0):

```
NOTE sdxl-controlnet-bedroom.json node 6 (LoadImage): image 'bedroom-depth.png' is not in ComfyUI/input yet — provide the file before running (structure is otherwise fine)
NOTE sdxl-controlnet-bedroom.json node 9 (LoadImage): image 'bedroom-lines.png' is not in ComfyUI/input yet — provide the file before running (structure is otherwise fine)
NOTE wan22-image-to-video.json node 6 (LoadImage): image 'INPUT_IMAGE.png' is not in ComfyUI/input yet — provide the file before running (structure is otherwise fine)
OK
```

Both workflows: **OK**. The three NOTEs are the user-supplied images (see above — they are missing and must be provided before first run).

**Checker validation of the checker (negative test):** a deliberately broken workflow (unknown class_type, nonexistent ckpt_name, link to missing node id 99, invalid sampler_name) produced `FAILED (4 problem(s))`, exit 1 — all four problem classes detected. This run also exercised the patched `allowed_options` (tagged `["COMBO", {...}]` / `COMFY_DYNAMICCOMBO_V3` specs), confirming model-filename, sampler/scheduler and union-type membership checks are active.

**ComfyUI shutdown (hard rule 6, port-8188 method):**
- Stopped listener **PID 23360** (owner of port 8188) and launcher **PID 12356** via Stop-Process.
- Verified: **PORT 8188 CLOSED**; no real `main.py` process remains (subsequent scans matching `*main.py*` in command lines were the scan's own bash/powershell wrapper processes — false positives with changing PIDs; inspected and confirmed no ComfyUI process).
- **llama-server (PID 19308) untouched** throughout; no `/prompt` call was ever made; only `/system_stats` and `/object_info` were used.
- Temporary `subst X:` drive removed (`subst X: /d`).

**Stage 3 deliverables (all in `Claude outputs\workflows\`):** `sdxl-controlnet-bedroom.json`, `wan22-image-to-video.json`, `check_workflow.py`. Final summary written to `Claude outputs\comfyui-fix-summary.md` and sent to the user.

**Stage 3 COMPLETE. All decisions (1a–1e, 2) and Stage 3 are done.**

---

## POST-SCRIPT (2026-12-08, after Stage 3 completion) — bedroom images received

User provided the two missing reference images via Telegram. Identified by pixel statistics (vision backend unavailable — no mmproj on the local model server):
- Image 1: 1344×768, grayscale (saturation 0.0), smooth gradients (mean gradient 0.60, only 0.4% of pixels with gradient >10) → **depth map** → copied to `ComfyUI\input\bedroom-depth.png` (538,171 bytes).
- Image 2: 1344×768, grayscale, 93.9% near-white background with sparse sharp edges (mean gradient 4.59) → **line art / canny** → copied to `ComfyUI\input\bedroom-lines.png` (464,957 bytes).
- Originals left untouched in the Telegram cache; copies placed in `ComfyUI\input\`.

**Final verification run:** ComfyUI restarted (launcher PID 18224, logs `comfy-out-2.log`/`comfy-err-2.log`), up in ~20 s, zero IMPORT FAILED/Traceback in logs. `check_workflow.py` → **OK** (exit 0); the two bedroom NOTEs are gone; the only remaining NOTE is the expected `INPUT_IMAGE.png` placeholder for the wan22 workflow (user asset, still to be provided when that workflow is used).

**Shutdown (port-8188 method):** stopped listener PID 20404 + launcher PID 18224; PORT 8188 CLOSED; no ComfyUI main.py process remains; llama-server PID 19308 untouched.

**Both bedroom workflows are now fully ready — drop in the prompts and they can run (when the user chooses to queue them).**

---

## FINAL VERIFICATION ROUND (user-specified negative test, after all steps complete)

Per the user's explicit re-run order, the negative test was repeated on a **tampered copy of the real workflow** (`sdxl-controlnet-bedroom.json` → `ckpt_name` set to `definitely_wrong_model.safetensors`, first CLIPTextEncode's `text` input renamed to `ttext`), run with Windows path arguments (no MSYS path issue). Checker output:

```
PROBLEM broken-workflow-test.json node 1 (CheckpointLoaderSimple): value 'definitely_wrong_model.safetensors' for input 'ckpt_name' is not in the allowed list (1 options)
PROBLEM broken-workflow-test.json node 2 (CLIPTextEncode): unknown input name 'ttext'
PROBLEM broken-workflow-test.json node 2 (CLIPTextEncode): missing required input 'text'
FAILED (3 problem(s))
```

Both requested problem classes reported (wrong model filename + wrong input name); exit code 1. The `['COMBO', {'options': [...]}]` handling in `check_workflow.py` is confirmed working (this is the code path that produced the ckpt_name mismatch).

**Real workflows re-run (same session):**

```
NOTE wan22-image-to-video.json node 6 (LoadImage): image 'INPUT_IMAGE.png' is not in ComfyUI/input yet — provide the file before running (structure is otherwise fine)
OK
```

Exit code 0. Logs `comfy-out-3.log`/`comfy-err-3.log`: zero IMPORT FAILED/Traceback. Both bedroom images confirmed PNG, RGBA, 1344×768 via PIL.

**Shutdown:** listener PID 20352 + launcher PID 22252 stopped; PORT 8188 CLOSED; no ComfyUI main.py process remains; `subst X: /d` confirmed (X: already removed, `subst` lists no drives). llama-server untouched throughout.

**ALL STEPS COMPLETE AND RE-VERIFIED.**
