"""Quick probe: how does the AASIST (ml) detector score our two demo voice files?

Run:  py scripts/probe_aasist.py
Prints per-window raw synthetic_probability for demo_real_speech.wav and
demo_synthetic_tts.wav so we can decide whether AASIST can carry the
hosted (Render) REAL ML demo.
"""
from pathlib import Path

import numpy as np
import soundfile as sf

from app.config import settings
from app.models.factory import build_detector
from app.audio.preprocessor import AudioPreprocessor


HERE = Path(__file__).resolve().parent.parent / "data" / "demo"
FILES = ["demo_real_speech.wav", "demo_synthetic_tts.wav", "tts_spoof_ref.wav"]


def main() -> None:
    settings.detector = "ml"  # AASIST checkpoint path
    det = build_detector("ml")
    pre = AudioPreprocessor(target_sr=16000)
    for name in FILES:
        path = HERE / name
        if not path.exists():
            print(f"{name}: MISSING")
            continue
        audio, sr = sf.read(path, dtype="float32")
        if audio.ndim > 1:
            audio = audio.mean(axis=1)
        audio, sr = pre.preprocess(audio, int(sr))
        win = int(2.5 * sr)
        scores = []
        for i in range(0, len(audio), win):
            chunk = audio[i : i + win]
            if len(chunk) < int(1.0 * sr):
                continue
            if len(chunk) < win:
                chunk = np.pad(chunk, (0, win - len(chunk)))
            r = det.predict_audio(chunk, sr)
            scores.append(r["synthetic_probability"])
        print(f"{name}: windows={len(scores)} scores={[round(s, 3) for s in scores]}")


if __name__ == "__main__":
    main()
