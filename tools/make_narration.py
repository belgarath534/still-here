#!/usr/bin/env python3
"""Records Read aloud: every screen, choice and announcement of Still Here, spoken by Kokoro
(Kokoro-82M, Apache 2.0) in two voices, Lewis and Emma. Files are StillHere/Audio/kn_<voice>_<key>.mp3,
where <key> is narrationKey() in StillHere/Core/Narration.swift (FNV-1a 64 of the text, in hex).

The texts come from the play-test runs: STILLHERE_TEXTLOG=texts.txt swift run StillHereSim
Usage: python3 tools/make_narration.py texts.txt MODEL_DIR [voice ...]
MODEL_DIR holds kokoro-v1.0.onnx and voices-v1.0.bin (github.com/thewh1teagle/kokoro-onnx releases).
Files that already exist are skipped, so it can be stopped and started again."""
import os, re, subprocess, sys
import numpy as np
from kokoro_onnx import Kokoro

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "StillHere", "Audio")
VOICES = {"lewis": "bm_lewis", "emma": "bf_emma"}


def key(text):
    h = 0xcbf29ce484222325
    for b in text.strip().encode("utf-8"):
        h ^= b
        h = (h * 0x100000001b3) & 0xFFFFFFFFFFFFFFFF
    return format(h, "x")


def speakable(text):
    """What Kokoro reads: the same words, with line breaks as pauses and typographic quotes plain."""
    t = text.replace("“", '"').replace("”", '"').replace("’", "'").replace("—", ", ").replace("…", "...")
    t = re.sub(r"\n\s*\n", ". ", t).replace("\n", " ")
    t = re.sub(r"\.\s*\.(?!\.)", ".", t)          # "Silence.. " from a period before a paragraph break
    return re.sub(r"\s+", " ", t).strip()


def main():
    texts = [t for t in open(sys.argv[1], encoding="utf-8").read().split("\n\x1e\n") if t.strip()]
    k = Kokoro(os.path.join(sys.argv[2], "kokoro-v1.0.onnx"), os.path.join(sys.argv[2], "voices-v1.0.bin"))
    voices = sys.argv[3:] or list(VOICES)
    for v in voices:
        made = skipped = 0
        for i, text in enumerate(texts):
            path = os.path.join(OUT, f"kn_{v}_{key(text)}.mp3")
            if os.path.exists(path): skipped += 1; continue
            audio, sr = k.create(speakable(text), voice=VOICES[v], speed=1.05, lang="en-gb")
            audio = np.asarray(audio, dtype=np.float32)
            peak = float(np.max(np.abs(audio))) or 1.0
            audio = audio / peak * 0.9
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ar", str(sr), "-ac", "1", "-i", "-",
                            "-codec:a", "libmp3lame", "-b:a", "32k", path], input=audio.tobytes(), check=True)
            made += 1
            if made % 100 == 0: print(v, f"{i + 1}/{len(texts)}", flush=True)
        print(v, "made", made, "skipped", skipped, flush=True)


if __name__ == "__main__":
    main()
