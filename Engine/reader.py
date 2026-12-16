"""Private stdin/stdout worker. Each input is a flag, frame count and 96² luma bytes/frame."""
import contextlib
import json
import logging
import os
from pathlib import Path
import re
import struct
import sys
from time import perf_counter

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "Engine"))
sys.path.insert(0, str(ROOT / "ThirdParty" / "SilentFlow"))
os.environ["PYTORCH_ENABLE_MPS_FALLBACK"] = "1"
os.environ["TORCH_FORCE_WEIGHTS_ONLY_LOAD"] = "1"
os.environ["OMP_NUM_THREADS"] = "4"

import numpy as np
import torch
from vsr_engine import VSREngine, DecodeConfig
from personal import Personal, read_examples

SIDE = 96
MAX_FRAMES = 320
PARTIAL = DecodeConfig(beam_size=3, nbest=1)
FINAL = DecodeConfig(beam_size=10, nbest=5)


def readable(text):
    text = " ".join(text.lower().replace("<unk>", "").split())
    text = re.sub(r"\bi\b", "I", text)
    return text[:1].upper() + text[1:]


def request(stream):
    header = stream.read(5)
    if not header:
        return None
    final, count = struct.unpack(">BI", header)
    if final == 4:
        return 4, read_examples(stream, count, corrections=True)
    if final == 2:
        return 2, read_examples(stream, count)
    if final == 3 and count == 0:
        return 3, None
    if final not in (0, 1) or not (12 <= count <= MAX_FRAMES):
        raise ValueError("Invalid frame packet")
    expected = count * SIDE * SIDE
    raw = stream.read(expected)
    if len(raw) != expected:
        raise EOFError("Incomplete mouth sequence")
    return bool(final), np.frombuffer(raw, dtype=np.uint8).reshape(count, SIDE, SIDE)


def reply(**data):
    print(json.dumps(data, allow_nan=False), file=sys.__stdout__, flush=True)


def main():
    logging.basicConfig(level=logging.ERROR)
    torch.set_num_threads(4)
    start = perf_counter()
    engine = VSREngine(sys.argv[1] if len(sys.argv) == 2 else str(ROOT / "Models"))
    if engine.lm is None:
        raise RuntimeError("Missing language model")
    # Prime the graph before showing 'Ready'. No camera input is used here.
    engine.decode(np.zeros((25, SIDE, SIDE), dtype=np.uint8), PARTIAL)
    profile = Personal(engine)
    reply(device=engine.device.type, personal=profile.active, ms=round(1000 * (perf_counter() - start)))
    while (packet := request(sys.stdin.buffer)) is not None:
        final, frames = packet
        start = perf_counter()
        if final in (2, 3, 4):
            try:
                if final == 3:
                    profile.reset()
                    result = None
                elif final == 4:
                    result = profile.learn_edits(frames)
                else:
                    result = profile.fit(frames)
                reply(personal=profile.active, report=result, ms=round(1000*(perf_counter()-start)))
            except Exception as error:
                reply(personal=profile.active, issue=type(error).__name__, ms=0)
            finally:
                del packet, frames
            continue
        predictions, _ = engine.decode(frames, FINAL if final else PARTIAL)
        choices = list(dict.fromkeys(readable(p.text) for p in predictions if p.text.strip()))
        del frames, packet
        reply(choices=[s for s in choices if s][:3], ms=round(1000 * (perf_counter() - start)))


if __name__ == "__main__":
    with contextlib.redirect_stdout(sys.stderr):
        main()
