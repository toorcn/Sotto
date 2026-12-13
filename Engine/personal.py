"""Opt-in, local adaptation. The checkpoint contains only the tuned visual layer."""
from pathlib import Path
import os
import struct
import tempfile

import numpy as np
import torch

from adapt import adapt, adapted_state, load_adapted_state, DEFAULT_MODE
from textutil import edits, normalize
from vsr_engine import DecodeConfig


def read_examples(stream, count):
    if count != 10:
        raise ValueError("Need ten phrases")
    clips = []
    for _ in range(count):
        n, length = struct.unpack(">II", stream.read(8))
        if not (12 <= n <= 175 and 1 <= length <= 180):
            raise ValueError("Invalid training example")
        label = stream.read(length).decode("utf-8")
        frames = np.frombuffer(stream.read(n * 96 * 96), dtype=np.uint8).reshape(n, 96, 96)
        clips.append((frames, " ".join(normalize(label))))
    return clips


def measure(engine, clips):
    errors = words = 0
    for frames, text in clips:
        prediction, _ = engine.transcribe(frames, DecodeConfig(beam_size=10))
        errors += edits(text.split(), normalize(prediction))
        words += len(text.split())
    return errors, words


class Personal:
    def __init__(self, engine, path=None):
        self.engine = engine
        self.path = path or Path.home() / "Library/Application Support/Sotto/visual.pt"
        self.original = adapted_state(engine, DEFAULT_MODE)
        self.active = False
        if self.path.is_file():
            try:
                state = torch.load(self.path, map_location="cpu", weights_only=True)
                if state.keys() != self.original.keys():
                    raise ValueError("Incompatible visual profile")
                load_adapted_state(engine, state)
                self.active = True
            except (OSError, RuntimeError, ValueError, EOFError):
                load_adapted_state(engine, self.original)

    def reset(self):
        self.path.unlink(missing_ok=True)
        load_adapted_state(self.engine, self.original)
        self.active = False

    def fit(self, clips, steps=40):
        # Capture order is fixed. The user checks the label after each take.
        train, check = clips[:-3], clips[-3:]
        previous = adapted_state(self.engine, DEFAULT_MODE)
        kept = False
        try:
            before, words = measure(self.engine, check)
            after = before
            if before > 0:
                candidate = adapt(self.engine, train, check, mode=DEFAULT_MODE, steps=steps, lr=0.00008)
                if candidate["kept"]:
                    after, _ = measure(self.engine, check)
                    if after < before:
                        self.save()
                        kept = self.active = True
            return {"kept": kept, "before": before, "after": after, "words": words}
        finally:
            self.engine.model.eval()
            for parameter in self.engine.model.parameters():
                parameter.requires_grad_(False)
                parameter.grad = None
            if not kept:
                load_adapted_state(self.engine, previous)

    def save(self):
        self.path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        tmp = None
        try:
            with tempfile.NamedTemporaryFile(dir=self.path.parent, delete=False) as file:
                tmp = Path(file.name)
                torch.save(adapted_state(self.engine, DEFAULT_MODE), file)
            os.replace(tmp, self.path)
        finally:
            if tmp is not None:
                tmp.unlink(missing_ok=True)
