"""Quick probe: how does the AASIST (ml) detector score our two demo voice files?

Run:  py scripts/probe_aasist.py
Prints per-window raw synthetic_probability for demo_real_speech.wav and
demo_synthetic_tts.wav so we can decide whether AASIST can carry the
hosted (Render) REAL ML demo.
"""
from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "backend"))

import numpy as np
import soundfile as sf

from app.audio.preprocessor import preprocess_audio
from app.models.factory import build_detector

HERE = ROOT / "data" / "demo"
FILES = ["demo_real_speech.wav", "demo_synthetic_tts.wav", "tts_spoof_ref.wav"]


def main() -> None:
    det = build_detector("ml")
    target_sr = 16000
    for name in FILES:
        path = HERE / name
        if not path.exists():
            print(f"{name}: MISSING")
            continue
        audio, sr = sf.read(path, dtype="float32")
        if audio.ndim > 1:
            audio = audio.mean(axis=1)
        pre = preprocess_audio(audio, int(sr), target_sr)
        clean = pre["audio"]
        win = int(2.5 * target_sr)
        scores = []
        for i in range(0, len(clean), win):
            chunk = clean[i : i + win]
            if len(chunk) < int(1.0 * target_sr):
                continue
            if len(chunk) < win:
                chunk = np.pad(chunk, (0, win - len(chunk)))
            r = det.predict_audio(chunk, target_sr)
            scores.append(r["synthetic_probability"])
        print(f"{name}: windows={len(scores)} scores={[round(s, 3) for s in scores]}")


if __name__ == "__main__":
    main()
