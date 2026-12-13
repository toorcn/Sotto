"""Exercise MPS backprop, validation, rollback, save, reload and reset on synthetic data."""
from pathlib import Path
import sys
import tempfile

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root / "Engine"))
from reader import Personal, VSREngine, np, torch

torch.set_num_threads(4)
engine = VSREngine(str(root / "Models"))
rng = np.random.default_rng(42)
clips = [(rng.integers(0, 255, (38, 96, 96), dtype=np.uint8), "where are we going") for _ in range(10)]
with tempfile.TemporaryDirectory() as d:
    profile = Personal(engine, Path(d) / "test.pt")
    result = profile.fit(clips, steps=10)
    print(engine.device, result)
    assert result["words"] == 12
    assert not result["kept"] or result["after"] < result["before"]
    if not result["kept"]:
        assert not profile.path.exists()
        for n, p in engine.model.named_parameters():
            if n in profile.original:
                assert torch.equal(p.cpu(), profile.original[n]), n
    profile.save()
    assert Personal(engine, profile.path).active
    profile.reset()
    assert not profile.active and not profile.path.exists()
    print("Verified visual training, validation and temporary checkpoint lifecycle.")
