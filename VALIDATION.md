# Sotto local checks

Tested on a MacBook Air with Apple M4 and 32 GB of memory, December 13, 2026. This is a feasibility check. The user’s live silent speech has not been measured.

## Word scoring and learning

A deliberately mismatched muted clip produced its own four-word prediction instead of the five-word prompt and scored zero. A separate controlled example with one substitution in five words scored 80%. Tests cover extra, omitted and repeated words, case and punctuation, per-round persistence and rollback. Tested training and reload on synthetic data in a temporary directory. No user-specific accuracy gains have been verified.

## Position calibration

- Scripts/exposure-test.sh sent synthetic black and white videos and a stationary frame of the muted sample through the video pipeline in calibration mode. Black measured 0%, indicated low light and was rejected. White measured 100%, indicated glare and was rejected. The steady sample measured 34%, completed calibration, and retained zero crops in the timeline. Tests did not set a user baseline.
- The synthetic tests also cover interrupting the check, moving during the check, applying a personalized light threshold and measuring darkness without a detected subject. The five original silent examples still decoded.
- The short calibration is a positioning and motion adjustment. Its effect on live transcription accuracy has not been measured. The launch meter states use simulated diagnostics on real app views. The sample draft was generated with the GPU from the muted example.

## Long dictation and shortcuts

- The UI only receives a scalar positioning summary, status and elapsed time. There is no preview conversion or live landmark drawing. The positioning meter estimates framing, orientation, exposure and relative scale. It does not measure recognition accuracy. Direction and lighting checks used synthetic readings. Real-world positioning has not been measured on the user.
- An audio-free example padded with a still pause and repeated past two minutes stopped at 120.00 seconds. The GPU probe tracked 3,001 timestamps, returned 40 sections and kept at most 69 crops in its active buffer. The original short phrase sometimes acquired the extra word “And” in the repeated example. No accuracy claim follows from the duration check.
- A separate continuous-motion synthetic test checked coverage from the first through the last frame, including forced boundaries. The decoder receives short overlapping windows when there is no break. The text join removes matching boundary words only there, leaving repeated phrases across real pauses intact. Transcription errors and different wording at a split can still cause missed or duplicated words.
- The isolated app registered a replacement global shortcut, read the new setting back and restored the original. Duplicate and rejected combinations were tested separately. The regular app uses its own saved preferences.

## Video-only recognition

All five local test files had one video stream and zero audio streams, checked with ffprobe. The same Vision landmarks, aligned grayscale cropper, timeline and Auto-AVSR decoder run on files and live frames. The first four reference phrases below were checked against the original public example soundtracks separately, after running the silent clips. Only muted copies go into the app.

| Example | Tracked frames | Top result | Comparison | Final decode |
| --- | ---: | --- | --- | ---: |
| Short phrase | 35/35 | It's just not possible | Matched the phrase | 294 ms |
| Three words | 27/27 | The net outcome | Matched the phrase | 216 ms |
| Similar words | 41/41 | We really don't want anymore | The third reading correctly used “walk” | 317 ms |
| Longer phrase | 55/55 | You get all this if you pay by the hour | Wrong opening and subject. The reference ends “if you're paid by the hour” | 481 ms |
| Difficult passage | 178/178 | Unclear sentence with errors | No verified transcript. Excluded from matching counts | 906 ms |

This run loaded the model in 3.63 seconds. Times are the final decoder call after face processing. They exclude camera startup, waiting for a pause and previous partial results. Cold runs took longer. Two of the four short phrases matched first, and three were present among the top three. These four selected public clips are too few to estimate general accuracy. They are recordings of voiced speech. Production performance, silent mouthing, speech without visible articulation and individual user calibration remain unproven.

## Local checks

- **Built-in camera** delivered 31 video timestamps at 1920 × 1080 in a metadata-only test. The initial average was about 20 fps. With the 25 fps timing request it was about 26 fps over the short interval. The session stopped. These tests never read pixels. The timeline resamples by presentation timestamp.
- **App** registered Control + Option + Space and ran a silent sample through the live UI. Checked draft creation, alternate readings, clearing, cancellation, calibration prompt advancement and discarding calibration input. Opened the 1.8 GB self-contained Sotto.app separately. Its GPU reader produced “It's just not possible” in 344 ms of final decoding on the short example. Cleared the draft and confirmed the camera was off.
- **Text insertion** succeeded in an isolated native text view belonging to the test. A second write using the old cursor location was rejected. The standalone app did not have Accessibility permission at handoff. Use settings → Allow insertion to enable it. Compatibility with individual third-party editors varies.
- **Training** exercised GPU optimization, validation, saving, restoring and deleting a temporary profile on synthetic inputs. A synthetic test cannot demonstrate improvement on the user.
- **Guards** cover no face, still mouth, long tracking gaps, insufficient duration, low frame rates, duplicate timestamps, brief gaps, variable frame rates, the two-minute limit and malformed packets.

## Product references

Reviewed sampled frames from the six linked public launch videos. They informed the interface and interaction goals. Sotto relies only on visible movement from a single camera, so the demonstrations are not accuracy comparisons.

| Launch | Interaction taken from the demo |
| --- | --- |
| [Subvocal, Oct 30](https://x.com/AarushYadav47/status/2116198463847408066) | Turn mouthed words into text in a writing task. |
| [Antimattr, Nov 13](https://x.com/sridipto_ghosh/status/2121263298473779655) | Start a thought without first navigating a dashboard. |
| [Tacit, Dec 1](https://x.com/tbenst/status/2127779433050501417) | Use silent input while continuing the current task. |
| [Subtle, Dec 9](https://x.com/TylerNChen/status/2130714493693112459) | Dictate into an existing text field. Its demo uses whispered input. |
| [River, Dec 9](https://x.com/osehmathias/status/2130723532367897064) | Give immediate visible feedback during articulation. |
| [Telepath, Dec 10](https://x.com/Ayush__kmr/status/2131071944472608815) | Keep the laptop interaction simple and let the text appear alongside the task. |

## Release 0.1.3

The release tests exercised the Swift capture timeline, correction alignment, duplicate filtering, keyboard settings, persistence, training and rollback. A GPU training run changed the visual weights but increased word errors on synthetic checks, so the candidate was rejected. The controlled tests also verified promotion and reload. These checks validate the update logic, not an accuracy gain for users. External editing was tested in an isolated native text field. Support varies across chat apps.
