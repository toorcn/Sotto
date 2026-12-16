# Sotto

**Silent dictation for Mac.** Put your cursor in a chat, hold **Control + Option + Space**, and mouth a sentence. Release to put the draft in the field. You decide when to send.

[![Download Sotto for Mac](Docs/get-mac.svg)](https://github.com/toorcn/Sotto/releases/latest/download/Sotto-Mac.dmg)

**Apple Silicon · macOS 15+ · English · Research prototype**

[Install with an agent](#install-with-an-agent) · [Release notes and checksum](https://github.com/toorcn/Sotto/releases/latest) · [Test results](VALIDATION.md)

<img src="Docs/sotto-demo.gif" width="360" alt="A staged chat challenges Sotto to reply without typing or speaking. The draft appears in the chat and the user clicks send.">

*Staged conversation using Sotto’s prediction from a muted recording of spoken English.* [Watch the 13-second film](https://github.com/toorcn/Sotto/releases/download/v0.1.3/Sotto-demo.mp4)

## Try it

1. Download [Sotto-Mac.dmg](https://github.com/toorcn/Sotto/releases/latest/download/Sotto-Mac.dmg), drag Sotto into Applications and eject the disk image.
2. Open Sotto and choose **Download models**. The app verifies about 1.2 GB of files from Hugging Face. Recognition and training then work offline.
3. Click **Start dictation**, allow camera access, and wait for the green meter. Silently mouth a short sentence. Click **Finish** and review your draft.

This build is **ad hoc signed and unnotarized**. macOS may block it. Review [Apple’s guidance](https://support.apple.com/102445) before opening it, or build locally with the prompt below. The pretrained models are for [noncommercial research](NOTICES.md).

**Expect mistakes.** In one test the reader guessed *want* instead of *walk*. The right word was in **Other readings**. Muting a recording of spoken English is different from mouthing words silently. We haven’t established everyday accuracy.

## Use it in another app

Click a message field before starting. Hold the shortcut and release to finish, or tap once to start and again to finish. You can pause during a take of up to two minutes.

- **Settings → Text insertion** lets you grant Accessibility access or turn off automatic insertion. In supported editors Sotto checks the original field before inserting. It may temporarily use the clipboard for Paste. If insertion is uncertain, check the field before copying.
- **Settings → Shortcuts** lets you assign a combination or function key. Hands-free, Review first and Show Sotto are optional global shortcuts. Insert and Cancel work within Sotto.

## Install with an agent

Copy this into a coding agent on your Mac to build from the release source. [Plain text](Docs/install-agent.txt)

```text
Install Sotto v0.1.3 locally from https://github.com/toorcn/Sotto.
Check for Apple Silicon, macOS 15+, and enough free disk space.
Clone tag v0.1.3 into a new folder and inspect Install Sotto.command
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

## Personalize the reader

**Calibrate** checks your position and asks you to mouth ten short phrases. Sotto predicts each phrase before seeing the prompt. Keep a mistaken reading if you mouthed the prompt correctly. Retry if you misspoke. Seven examples train the visual model and three check the change.

**Learn from edits** and **Adapt the visual reader** are both off by default in the public build. Enable them under **Settings → Correction learning**.

- Word memory learns small replacements in context when you copy, continue or insert. In supported chat fields it checks the confirmed insertion for up to 30 seconds. Make the correction in place and pause for two seconds. Sending immediately can prevent learning.
- Visual learning pairs a correction with a short segment of mouth movement. After six distinct eligible corrections, four train the visual reader and two check it. Updates must reduce validation loss and total errors without making either check phrase worse. This small test cannot predict overall accuracy.

<details>
<summary>How scores and local data work</summary>

<img src="Docs/calibration-example.png" alt="Illustrative calibration result. Sotto substituted them for you and matched four of five words." width="540">

*Illustrative score, not a measured accuracy claim.* The decoder makes its prediction without being given the prompt. Each insertion, deletion or substitution counts as one error. One error in five reference words scores 80%. The minimum score is 0%.

### What changes over time?

Each round starts from the last accepted model. The seven training phrases cycle through three sets. The three comparison phrases stay out of training. Before and after scores compare the previous and retained models on the same three takes. This small check cannot predict accuracy on new conversations. Try an unfamiliar sentence after training.

**Settings → Calibration** shows the latest comparison, completed rounds and saved improvements. **Check position only** refreshes distance, brightness and resting movement. Light is relative camera brightness, not lux. If the image is dark, add a light in front of you.

### Privacy

Sotto uses the built-in camera without requesting a microphone or displaying your image. It never sends messages. Drafts disappear on quit.

With learning enabled, Sotto can retain up to 150 corrected words and hashed context keys in `~/Library/Application Support/Sotto/corrections-v1.json`. Corrected words may be personal. Sotto does not encrypt this file. The edit check stops on a settled edit, focus change, field clearing, timeout or new take. It cannot follow manual clipboard pastes.

Eligible grayscale crops stay in memory for up to two minutes after decoding. Pending corrections stay in memory for up to an hour and disappear on quit. Sotto saves accepted weights in `~/Library/Application Support/Sotto/visual.pt`. The camera clips are never written to disk.

Use **Clear corrections and pending clips** to remove text rules and pending training data. **Settings → Calibration → Delete learning data** removes the visual model and scores. **Reset position** clears the positioning reference.

</details>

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
