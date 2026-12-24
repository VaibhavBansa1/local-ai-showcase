# Strata reel-edit test — notes

## Source video
File: F:\LinkedIn\reels\VID_20261213_143136_784_bsl.mp4
- 1080x1920 (vertical), 43.0 s, 30 fps, HEVC video + AAC stereo audio (255 kbps).
- Content (from 6 sampled frames): a phone filming a computer monitor in a dim room.
  On the monitor: macOS with a dark-themed AI coding assistant / agentic terminal session.
  The session is a staged firmware setup: "Stage 1..N" checklist for PlatformIO —
  checking the PlatformIO CLI, creating platformio.ini with controller + guard environments,
  converting .ino sketches to src/main.cpp, adding requirements.txt, verifying the build,
  editing files, token/throughput status lines, and a git commit message box at the bottom.
  So the video shows an AI agent doing embedded firmware work (ESP32 + haptic guard, PlatformIO).

## Music
- Track: "Tech Live" — Kevin MacLeod (incompetech.com), licence CC BY 3.0
- URL: https://incompetech.com/music/royalty-free/mp3-royaltyfree/Tech%20Live.mp3
- Downloaded with RDL into music/Tech Live.mp3 (6.97 MB)
- SHA-256: 3fee678a805937e736449fe98347bbf3497258f6387b5569e49c97bae4c1072e
- Attribution requirement (CC BY): "Tech Live Kevin MacLeod (incompetech.com), CC BY 3.0" — keep in credits when publishing.

## Edit decisions
- Source speech: faster-whisper (small) detected Hindi (p=0.94) but output is mostly garbled
  (only 20/73 words conf > 0.6) → unusable as narration. Decision: English TTS voiceover
  (pocket-tts) + original audio kept as low ambience (volume 0.2).
- Silence cuts from ffmpeg silencedetect (-35 dB, min 0.8 s): removed 26.56–28.10, 29.27–31.36,
  33.29–35.51, 40.96–43.05 → final video 34.7 s (1041 frames @ 30 fps).
- Hook "AI BUILDS FIRMWARE" first 2 s; 24 burned-in captions (2–4 words, bottom-middle,
  timed from whisper word-timestamps on the TTS wav); end card "Follow @vaibhav_labs" 1.6 s.
- Punch-ins: 116% zoom frames 300–432 (clip 63), 114% frames 870–962 (clip 45).
- Music duck envelope: 0.85 intro swell → 0.28 under VO → 0.65 swell after VO → fade out.
- Final audio loudness-normalized to -14 LUFS / -1.5 dBTP with ffmpeg two-pass loudnorm
  (FilmCraft render peaked at +3 dB true peak; ffmpeg used here because FilmCraft has no
  loudness-normalization step).