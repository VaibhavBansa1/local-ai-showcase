You are editing a short vertical video (an Instagram/LinkedIn reel) on this Windows PC. Work only with local tools. Do everything yourself; do not ask questions. Your working folder is: {OUT}
Create it if missing and put ALL files you make inside it. Never modify or move the source video.

SOURCE VIDEO (read-only): F:\LinkedIn\reels\VID_20261213_143136_784_bsl.mp4  (1080x1920, about 43 s, has audio)
The creator usually records his screen/hardware and is often quiet; when he speaks it may be Hindi, English or a Hindi-English mix.

TOOLS AVAILABLE
- ffmpeg / ffprobe are on PATH.
- FilmCraft CLI: "C:\Program Files\ArtCraft\FilmCraft\filmcraft-cli.exe" (run it with --help first). Use it as the MAIN editor. Use ffmpeg only for steps FilmCraft cannot do, and write down which steps and why.
- RDL download manager (already running as a service): C:\Users\vaibh\Downloads\rdl-0.1.2-windows-amd64\rdl-0.1.2-windows-amd64\rdl.exe (run --help first). Use it for every download.
- Speech-to-text: faster-whisper models already in the Hugging Face cache (Systran/faster-whisper-small and -base). If the Python package is missing, make a venv inside {OUT}\venv and pip install faster-whisper there.
- Text-to-speech: kyutai pocket-tts (English, no voice cloning) is in the Hugging Face cache (models--kyutai--pocket-tts-without-voice-cloning). Install its Python package into the same venv if needed.
- You can look at images: extract a few frames with ffmpeg to understand what is on screen.

STEPS
1. Probe the video. Extract ~6 frames spread across it and look at them. Write 3-5 lines in notes about what the video shows.
2. Transcribe with faster-whisper small (auto language, word timestamps). Save transcript.srt and transcript.txt. If it is Hindi, also make an English translation of the captions.
3. Decide on narration: if there are fewer than ~15 spoken words, write a short, punchy English voiceover (max ~80 words, matched to what the frames show) and generate it with pocket-tts as voiceover.wav. If there is enough speech, keep his voice and skip TTS.
4. Music: find ONE royalty-free / CC0 / CC-BY instrumental track (upbeat, techy) with a DIRECT audio file URL, and download it with RDL into {OUT}\music\. Write the URL, title, author and licence in notes. If you cannot find a direct URL that RDL can fetch within 10 minutes, generate a simple background bed with ffmpeg instead and say so.
5. Edit into an engaging reel (keep 1080x1920, 30-45 s):
   - a bold hook text in the first 2 seconds (what is this video about, in a few words)
   - cut dead/silent or static stretches longer than ~1 s
   - burned-in captions (2-4 words at a time, large, readable, bottom-middle safe zone, English)
   - a couple of subtle zoom/punch-ins on key moments
   - music under the speech/voiceover at low volume (speech must stay clearly audible), fade in/out
   - a short end card (1-2 s) with the text: Follow @vaibhav_labs
6. Render final.mp4 (H.264 + AAC). Verify it with ffprobe (duration, resolution, audio present) and look at 3 frames from the final video to check captions and hook are visible and not cut off. Fix problems you find.
7. Write edit_notes.md: every step, tools used, what worked, what failed and how you fixed it, the music source/licence, and the total time you took.

Keep going until final.mp4 and edit_notes.md exist. Be efficient: do not print huge outputs (use head/tail-style limits).
