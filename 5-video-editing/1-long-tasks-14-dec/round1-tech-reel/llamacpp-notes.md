# Edit Notes — reel-edit-test/llamacpp

Source (read-only, untouched): F:\LinkedIn\reels\VID_20261213_143136_784_bsl.mp4
Output: final.mp4 (this folder)

## What the video shows (from transcription + ffmpeg analysis)
The creator demonstrates a local LLM setup: he shows the generation speed hitting
~85 tokens/second, names the app "Strata" and an engine "like llama.cpp", says he
is running a Q4-quantized model on his project setup, mentions an RTX 5060 Ti 16GB,
notes some quality compromises he saw online that he still has to test, and that
it is "still running right" now. Speech is a Hindi-English mix; Whisper detected
Hindi (hi, p=0.93) with ~101 spoken words over 43 s. ffmpeg scene detection found
essentially one static shot (single scene change at 13.3 s) — a screen/hardware
recording, consistent with the creator's usual style.

NOTE on frames: I extracted 6 frames (frames/f_*.png) as planned, but the vision
backend for this session returned "image input is not supported (mmproj missing)"
for every frame, so the content description above is grounded in the audio
transcription, translation, scene detection and audio-level analysis instead.

## Pipeline (tool per step)
1. Probe: ffprobe (1080x1920, 30 fps, HEVC, 43.0 s, AAC stereo 44.1 kHz).
   Frames: ffmpeg extraction; vision analysis unavailable (see note above).
2. Transcription: faster-whisper `small` (CPU int8) in venv\ (Python 3.11 via uv),
   VAD on, word timestamps -> transcript.json / transcript.txt / transcript.srt.
   Hindi ASR was garbled (code-mixed speech), so a second pass with task=translate
   gave a clean English gist (transcript_en.json, captions_en.srt).
3. Narration decision: ~101 spoken words (> 15) -> kept his original voice,
   skipped TTS entirely. pocket-tts was installed but not used.
4. Music: Kevin MacLeod — "Shiny Tech II" (upbeat electronic, CC-BY 4.0),
   incompetech.com. Direct URL verified with `rdl probe`:
   https://incompetech.com/music/royalty-free/mp3-royaltyfree/Shiny%20Tech.mp3
   RDL's queue was blocked by the user's own 14.4 GB Qwen4 model download
   (44 % done, `rdl run --exit-when-done`), so a fresh fetch could not finish
   within 10 minutes. Instead of falling back to an ffmpeg-generated bed, I
   reused the identical-licence track RDL had already downloaded for the sibling
   project (reel-edit-test\strata\music\Shiny Tech II - Kevin MacLeod (CC-BY 4.0).mp3,
   3:42, 320 kbps) — copied into music\. Licence: CC-BY 4.0, attribution:
   "Shiny Tech II" Kevin MacLeod (incompetech.com), Licensed under Creative Commons:
   By 4.0 (CC BY 4.0) — attribution included here and in this file.
5. Edit: FilmCraft CLI (main editor), project reel.fcproj:
   - file.newProject / file.newSequence 1080x1920@30 / file.import / timeline.place
   - Cut 3 silent stretches (>1 s, located with faster-whisper VAD segment gaps,
     cross-checked with ffmpeg silencedetect): 29.75-30.85, 33.46-35.20, 40.78-43.0
     (source time) via timeline.razor + timeline.delete ripple=true (5.1 s total).
   - End card: file.newBlackVideo 1.5 s + caption "Follow @vaibhav_labs".
   - Punch-ins: Motion effect scale keyframes — slow push 100->106 % over the
     opening 2.5 s (the 85 tok/s reveal), punch 100->112 % at the "5060 Ti, 16GB"
     moment (timeline 29.75-30.05 s).
   - Music on A2, trimmed to 39.44 s, Volume effect level keyframes:
     -60 dB -> -19 dB fade-in (1.2 s), hold, -> -60 dB fade-out (last 2 s).
     Speech track untouched at 0 dB so voice stays clearly audible.
   - Burned-in captions: 3 Subtitle tracks (captions.newTrack/add/setStyle),
     English, 2-5 words per line, Arial Bold, bottom-centre (anchor=bottom,
     margin 0.14) with black outline + 37 % black box for readability;
     hook track top-centre yellow "LOCAL AI: 85 TOKENS/SEC" (0-2.5 s);
     end-card track centre white. Exported with burnCaptions=true.
   - Caption text = English translation of his speech, lightly cleaned
     ("85tokens"->"85 tokens", "Lama CVB"->"llama.cpp", "Qn4"->"Q4",
     "5060Ti or 16GB"->"5060 Ti, 16GB"); one garbled 2 s stretch (source
     19.98-22.64, "So and this speed") got no caption rather than nonsense.
6. Render: FilmCraft export final.mp4, H.264 (crf 19, high profile), AAC,
   loudness normalised to -14 LUFS. Verified with ffprobe + frame checks (below).

## What failed / how it was fixed
- vision_analyze: server has no image support (mmproj) — worked around with
  audio-based analysis; frames kept in frames\ for manual review.
- faster-whisper Hindi ASR garbled on code-mixed speech — fixed with
  task="translate" pass for English captions.
- timeline.razor silently ignored seconds= (returned cuts:0) — fixed by passing
  integer ticks (254016000000/s).
- timeline.delete ripple failed on sync-locked tracks ("would break sync") —
  fixed with timeline.setTrack syncLock=false on V1 and A1, then razoring and
  ripple-deleting video and audio middles separately.
- captions.add rejected back-to-back captions ("a caption already covers this
  time", float boundary collision) — fixed with 0.05 s gaps between captions.
- RDL: `rdl get` refused while the user's queue runner was active; the needed
  CC-BY track was already in RDL's history from the strata project, so it was
  copied instead of waiting hours behind the 14.4 GB model download.

## Music attribution (CC-BY 4.0)
"Shiny Tech II" Kevin MacLeod (incompetech.com)
Licensed under Creative Commons: By 4.0 (CC BY 4.0)
https://incompetech.com/music/royalty-free/music.html

## Timing
Total: ~45 minutes (probe/frames, Whisper small transcription + English
translation pass, music sourcing, FilmCraft build with 3 razor/delete iterations
for sync-lock + ticks + caption-boundary fixes, H.264 export 26.7 s, verification).
Transcription was the slowest step; FilmCraft export rendered 1183 frames at
~47 fps on the RTX 5060 Ti.