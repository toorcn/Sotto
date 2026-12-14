# Sotto

**Silent dictation for Mac.** Mouth a sentence and see it appear at your cursor. Sotto uses your built-in camera, keeps recognition local and never asks for a microphone.

[![Download Sotto for Mac](Docs/get-mac.svg)](https://github.com/toorcn/Sotto/releases/latest/download/Sotto-Mac.dmg)

**Apple Silicon · macOS 15+** · [Release notes](https://github.com/toorcn/Sotto/releases/latest) · [Install with an agent](#install-with-an-agent) · [Test results](VALIDATION.md)

1. Open [Sotto-Mac.dmg](https://github.com/toorcn/Sotto/releases/latest/download/Sotto-Mac.dmg), drag **Sotto** into **Applications** and eject the disk.
2. Open Sotto and choose **Download models**. The app verifies the 1.2 GB download from Hugging Face and works offline afterward.
3. Click **Start dictation** and allow camera access. No development tools needed.

This is an **ad hoc signed, unnotarized** research build. If macOS blocks it, see [Apple’s guidance](https://support.apple.com/102445) or build from source below. The English models are for [noncommercial research](NOTICES.md). The [v0.1.1 checksum](https://github.com/toorcn/Sotto/releases/download/v0.1.1/SHA256SUMS-v0.1.1.txt) applies only to that release.

## Install with an agent

Prefer a local build? Copy this block into a coding agent running on your Mac. [Plain text version](Docs/install-agent.txt).

```text
Install Sotto v0.1.1 locally from https://github.com/toorcn/Sotto.
Check for Apple Silicon, macOS 15+, and enough free disk space.
Clone tag v0.1.1 into a new folder and inspect Install Sotto.command
and Scripts/{setup,build,test}.sh before running anything.
Check for Swift Command Line Tools, uv and FFmpeg. Ask before installing
missing tools. This is a noncommercial research build with a 1.2 GB model
download plus dependencies and test clips. Run bash "Install Sotto.command"
then ./Scripts/test.sh and codesign --verify --deep --strict Sotto.app.
If checks pass, copy the built app with ditto into ~/Applications.
Do not overwrite an existing app or quit one with a draft. Keep Gatekeeper
and quarantine intact. Stop on failed verification or a security warning.
Launch the local build, confirm it opens, and tell me where it is.
Leave camera and Accessibility permissions to me.
```

## Your first take

Click **Start dictation** and allow camera access. When the meter turns green, silently mouth a short sentence. Click **Finish** to review it. A take can last two minutes, including pauses. The source build also includes muted examples in Settings.

In a chat, click the input field first. Hold **Control + Option + Space** while mouthing your message, then release. You can also tap to start and tap again to finish. Enable Accessibility under **Settings → Text insertion** for automatic insertion. Sotto tries the selected text field first and can temporarily use the clipboard for Paste. If it cannot confirm insertion, check the field before copying to avoid duplicates. It never submits your message.

Prefer to review first? Turn off **Insert automatically**. Recognition is experimental and similar words can look alike. Check important text before sending.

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

## Build from source

For development only, install Apple’s Command Line Tools, uv and FFmpeg. The source setup downloads verified models and five research examples, then builds a private app with those assets embedded. Do not distribute that bundle. To produce the public disk image, run `./Scripts/dmg.sh` from a clean Git checkout after setup. The script packages the runtime and tracked engine files without bundling the models or examples.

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
