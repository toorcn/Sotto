"""Exercise the live correction protocol and real visual optimizer in an isolated profile."""
import io
import struct
import sys
import tempfile
from pathlib import Path
from unittest.mock import patch

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root / "Engine"))
from reader import Personal, VSREngine, np, torch, request
import personal

torch.set_num_threads(4)
torch.manual_seed(33)
engine = VSREngine(str(root / "Models"))
rng = np.random.default_rng(10)
labels = ["let us go", "let me know", "let me help", "let us meet", "let us see", "let me try"]
data = struct.pack(">BI", 4, len(labels))
for label in labels:
    data += struct.pack(">II", 40, len(label)) + label.encode()
    data += rng.integers(0, 255, (40,96,96), dtype=np.uint8).tobytes()
kind, clips = request(io.BytesIO(data))
assert kind == 4
with tempfile.TemporaryDirectory() as folder:
    file = Path(folder) / "visual.pt"
    profile = Personal(engine, file)
    ref = profile.original
    frontend = dict(engine.model.named_parameters())
    name = next(key for key, value in ref.items() if value.ndim >= 3)
    changes = []
    def instrument(model, train, check, **kwargs):
        assert not set(t for _, t in train) & set(t for _, t in check)
        def record(step, total, loss):
            if step in (1, total):
                changes.append(float((frontend[name].detach().cpu()-ref[name]).abs().max()))
        return real(model, train, check, on_step=record, **kwargs)
    real = personal.adapt
    with patch.object(personal, "adapt", instrument):
        report = profile.learn_edits(clips)
    assert len(changes) == 2 and changes[-1] > 0
    print(engine.device, "visual weight deltas", changes, "synthetic outcome", report)
    if report["kept"]:
        assert file.is_file() and report["after"] < report["before"]
    else:
        assert not file.exists() and torch.equal(frontend[name].detach().cpu(),ref[name])
    profile.reset()
    def candidate(*args, **kwargs):
        with torch.no_grad():
            frontend[name].add_(0.001)
        return {"kept": True}
    def trial(scores):
        with patch.object(personal, "adapt", candidate), patch.object(personal, "measure",
             side_effect=[(e,3) for e in scores]):
            return profile.learn_edits(clips)
    assert trial([2,1,1,1])["kept"]
    saved = frontend[name].detach().cpu().clone()
    assert not trial([3,0,1,1])["kept"]  # overall lower but the second phrase regressed
    assert torch.equal(frontend[name].detach().cpu(),saved)
    with torch.no_grad():
        frontend[name].zero_()
    assert Personal(engine,file).active and torch.equal(frontend[name].detach().cpu(),saved)
    print("Controlled promotion, regression rejection, rollback and reload passed.")
