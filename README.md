# Sotto

**Dictate silently on your Mac.** Mouth a sentence, pause when you need to, and review the draft before inserting it. Sotto reads visible movement with the built-in camera. It never requests the microphone or shows a camera preview.

[Download v0.4.0](https://github.com/toorcn/Sotto/releases/tag/v0.4.0) · [Test results](VALIDATION.md) · [Credits and usage terms](NOTICES.md)

Sotto is an experimental English reader for Apple Silicon Macs. Words can look alike. In one muted example it picked *want* where the speaker said *walk*. The correct phrase appeared in **Other readings**. Review important text before using it.

## Install on macOS

Use an Apple Silicon Mac with macOS 15 or later, Apple's Command Line Tools, `uv` and FFmpeg. Allow several GB of free space and an internet connection for setup.

1. Download **Sotto-0.4.0-source.zip** from the release and unzip it in a writable folder.
2. If needed, install the Command Line Tools with `xcode-select --install`. With Homebrew, install the remaining tools using `brew install uv ffmpeg`.
3. In Terminal, change into the unzipped folder and run the following commands.

```sh
bash "Install Sotto.command"
open Sotto.app
```

The release contains source and a build script. It downloads the model files and example clips separately, checks their SHA-256 hashes, removes audio from the playback copies and builds an ad hoc signed app locally. The finished app runs offline. Keep the bundled app and research material private. The pretrained weights are intended for **noncommercial research**. See [NOTICES.md](NOTICES.md).

## Your first take

Click **Start dictation** and allow camera access. When the meter turns green, silently mouth a short sentence. Click **Finish** to review it. A take can last two minutes, including pauses. You can try a muted example in Settings without enabling the camera.

In another app, place your cursor in a text field. Hold **Control + Option + Space** while mouthing your message and release to review. You can also tap once to start and again to finish. Press Return to use the displayed action or Esc to cancel. Direct insertion requires Accessibility permission and a supported field. Otherwise use **Copy** and paste the text yourself. Sotto never sends a message.

## Teach Sotto how you form words

Yes, Sotto needs examples of your own speech movements to personalize recognition. **Mouth the phrases silently. You don't need to make a sound.**

1. Choose **Calibrate** or **Practice again**. On your first run, hold still for two seconds to check framing, exposure and resting movement. This step alone cannot teach Sotto words.
2. Mouth each of ten short English phrases exactly as shown, then pause. For example, the first round starts with *Can you hear me now*. Give each phrase a separate take.
3. Compare the highlighted prompt with **Sotto read**. Green words matched. Orange words were missed or replaced. If you mouthed the prompt correctly, keep the take even if the prediction was wrong. Use **Retry** if you misspoke or were interrupted.
4. Select **Train and check**. Sotto trains on seven phrases and tests the change on the other three. It keeps the adjusted model only if both word errors and validation loss decrease.

<img src="Docs/calibration-example.png" alt="Illustrative calibration result. Sotto substituted them for you and matched four of five words." width="540">

*Illustrative score, not a measured accuracy claim.* The decoder makes its prediction without being given the prompt. Each insertion, deletion or substitution counts as one error. One error in five reference words scores 80%. The minimum score is 0%.

### What changes over time?

Each round starts from the last accepted model. The seven training phrases cycle through three sets. The three comparison phrases stay out of training. Before and after scores compare the previous and retained models on the same three takes. This small check cannot predict accuracy on new conversations. Try an unfamiliar sentence after training.

**Settings → Calibration** shows the latest comparison, completed rounds and saved improvements. **Check position only** refreshes distance, brightness and resting movement. Light is relative camera brightness, not lux. If the image is dark, add a light in front of you.

## Privacy

- Recognition and training run locally. Live camera frames and training clips stay in memory. Ordinary drafts and edits never train the model.
- Accepted visual weights are personal data stored at `~/Library/Application Support/Sotto/visual.pt`. Scores, counts and positioning measurements are in local preferences. **Delete learning data** removes the learned model and scores. **Reset position** clears the separate positioning reference.
- Drafts disappear on quit. Copy uses the macOS clipboard. Setup stores downloaded public test files in the project folder, separately from your own camera input.

## Development

```sh
git clone https://github.com/toorcn/Sotto.git
cd Sotto
./Scripts/setup.sh
./Scripts/test.sh
```

Use `./Scripts/build.sh --dev` for a build tied to the checkout. Run `./Scripts/build.sh` to package the runtime. Rebuilding may require macOS to grant permissions again.

| Check | Coverage |
| --- | --- |
| `./Scripts/test.sh` | Timing, guidance, shortcuts, scoring and worker protocol |
| `./Scripts/test.sh --full` | Also runs five muted clips and a temporary synthetic training check |
| `./Scripts/exposure-test.sh` | Darkness, glare and a steady sample |
| `./Scripts/probe.sh path/to/clip.mp4` | Up to two minutes of upright local video |

The native capture and review interface is in `Sources/`. The local decoder and training logic are in `Engine/`. See [third-party notices](NOTICES.md) for model sources and upstream licenses.
