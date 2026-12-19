#!/usr/bin/env python3
"""Long-lived Kokoro text-to-speech server for Atlas AI.

Loads the model once, then answers one JSON request per line on stdin
(fields: text, voice, out) with one JSON status line on stdout. Keeping the process
alive avoids paying the model load on every reply.

Usage: kokoro_server.py --models /path/to/folder/with/kokoro-v1.0.onnx-and-voices-v1.0.bin
"""
import argparse
import json
import sys
from pathlib import Path

from kokoro_onnx import Kokoro
import soundfile as sf


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--models", required=True)
    args = parser.parse_args()
    models = Path(args.models)

    kokoro = Kokoro(str(models / "kokoro-v1.0.onnx"), str(models / "voices-v1.0.bin"))
    print(json.dumps({"status": "ready"}), flush=True)

    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            req = json.loads(line)
            text = req["text"].strip()
            if not text:
                raise ValueError("empty text")
            samples, rate = kokoro.create(text, voice=req.get("voice", "am_michael"), speed=1.05, lang="en-us")
            sf.write(req["out"], samples, rate)
            print(json.dumps({"status": "ok", "out": req["out"]}), flush=True)
        except Exception as e:
            print(json.dumps({"status": "error", "message": str(e)}), flush=True)


if __name__ == "__main__":
    main()
