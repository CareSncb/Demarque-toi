"""Makes the teammates' calls (assets/audio/calls/<id>.ogg) from the texts in
data/audio.json "calls", offline:

- Piper TTS (open source) with the fr_FR-siwis-medium voice (CC BY 4.0),
  the one already used for the coach (assets/LICENSES.md);
- ffmpeg raises the pitch (a child's voice, same speed), trims the silences
  and encodes Ogg Vorbis 24 kHz mono.

Nothing of Piper or of the voice model goes into the game.

    python tools/make_calls.py <piper.exe> <voice.onnx> <ffmpeg.exe> [piper lib dir for PYTHONPATH]
"""
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PITCH = 1.28  # higher: a child's voice
LENGTH = 0.85  # Piper length scale (shorter = livelier)


def main() -> None:
    piper, model, ffmpeg = sys.argv[1:4]
    env = dict(os.environ)
    if len(sys.argv) > 4:
        env["PYTHONPATH"] = sys.argv[4]
    with open(os.path.join(ROOT, "data", "audio.json"), encoding="utf-8") as f:
        calls = json.load(f)["calls"]
    with open(model + ".json", encoding="utf-8") as f:
        rate = json.load(f)["audio"]["sample_rate"]
    out_dir = os.path.join(ROOT, "assets", "audio", "calls")
    os.makedirs(out_dir, exist_ok=True)
    for key, text in calls.items():
        with tempfile.TemporaryDirectory() as tmp:
            wav = os.path.join(tmp, "line.wav")
            subprocess.run([piper, "-m", model, "-f", wav, "--length-scale", str(LENGTH)],
                input=text.encode("utf-8"), env=env, check=True, capture_output=True)
            trim = "silenceremove=start_periods=1:start_threshold=-45dB"
            chain = f"asetrate={rate}*{PITCH},aresample=24000,atempo={1 / PITCH:.4f},{trim},areverse,{trim},areverse,volume=2dB"
            ogg = os.path.join(out_dir, key + ".ogg")
            subprocess.run([ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-i", wav, "-af", chain,
                "-ac", "1", "-c:a", "libvorbis", "-q:a", "4", "-bitexact", ogg], check=True)
            print(key, os.path.getsize(ogg))


if __name__ == "__main__":
    main()
