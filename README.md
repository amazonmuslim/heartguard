# HeartGuard

**An Apple Watch safety net that watches your pulse and, if it suspects a cardiac arrest, alerts you and calls emergency services.**

Every year, hundreds of thousands of people die from sudden cardiac arrest outside a hospital. Most of those deaths are preventable: cardiopulmonary arrest is survivable when help arrives within minutes, and every minute without help costs roughly 7-10% of the chance of survival. In many cases the person is alone, unconscious, or too weak to call for help themselves.

HeartGuard is designed for exactly that moment. It runs quietly on the wrist, keeps reading the heart rate, and escalates only when the signals agree that something is seriously wrong: **no pulse plus absolute stillness**. Then it does what a person would do: it tries to wake you up, and if you do not respond, it reaches out to the emergency number, your paired iPhone, and your emergency contact with your location.

> This is a watchOS + iOS project written in Swift. The detection engine is a pure, testable state machine, and it is mirrored 1:1 in Python so the logic can be verified on any computer, without a watch.

---

## Why this matters

### The problem

- **Cardiac arrest kills ~6 million people a year worldwide.** Most of them outside of a hospital.
- **Time is everything.** The chance of survival drops fast with every minute without CPR or defibrillation.
- **The victim often cannot call.** Losing consciousness takes seconds. If nobody is nearby, nobody calls.

### What HeartGuard adds

1. **It notices.** Continuous heart-rate monitoring plus the accelerometer, fused into a simple decision: is there a pulse? Is the wearer moving?
2. **It checks with you first.** Haptics and a spoken phrase give you 15 seconds to move and cancel if you are fine.
3. **It escalates.** A full-screen countdown with audio, and then the emergency call, the iPhone alert and an SMS with your position.
4. **It does not cry wolf for a loose watch.** A watch that falls off or sits on a table shows "no pulse" too; movement during a pulse gap is treated as "watch detached", not as an emergency.

The detection approach follows the phases described in *Automated loss of pulse detection on a consumer smartwatch* (Shah et al., Nature 642, 2025): confirm the loss of pulse, require stillness from the accelerometer, prompt the user, then call. Their detector reported **72.46% sensitivity** and **one unwanted call every 21.67 user-years**; HeartGuard is a much simpler rule-based filter, and its honest limits are listed below.

---

## What it does, point by point

### 1. Multimodal filter with the accelerometer

The core is `LossOfPulseDetector`, a pure state machine (no HealthKit, no CoreMotion, testable anywhere with `swift test`):

1. **Pulse present** -> keep watching.
2. **No pulse and the watch is not being worn** (no valid pulse seen in the last 5 minutes) -> ignore. Nothing can be concluded.
3. **No pulse + MOVEMENT** -> the watch fell off or is loose. **Nothing fires.** The app stays in `watchDetached` and says so on screen.
4. **No pulse + ABSOLUTE STILLNESS** sustained for 10 s -> **the protocol starts** (the paper's phase 3).
5. **If an impact was seen** during the pulse gap (the watch hit the floor), more stillness is required (60 s by default) before escalating, so an abandoned watch on a desk does not call anyone.

Motion and stillness come from `CMDeviceMotion` (gravity removed):

| Quantity | Movement threshold | Stillness threshold |
|---|---|---|
| Mean \|userAcceleration\| | >= 0.030 g | <= 0.010 g |
| Peak to peak | >= 0.120 g | <= 0.040 g |
| Mean \|rotationRate\| | >= 0.40 rad/s | <= 0.15 rad/s |

During stage 1 the activity signal is passed through a **low-pass filter** (tau = 1.2 s) so the watch's own haptics are not mistaken for the user responding, as the paper describes.

### 2. Alert protocol (3 stages)

| Stage | Duration | What happens |
|---|---|---|
| 1 | 15 s | Haptics + spoken phrase. If the user **moves**, it is cancelled: they are fine. |
| 2 | 20 s | Red full-screen countdown, audio and spoken phrase. Cancelled with a double tap. |
| 3 | - | **Call to the emergency number**, SMS with the location to your contact, and a full-screen alert on the paired iPhone. |

### 3. Stopping the alert

The big red button on the alert screen uses `onTapGesture(count: 2)`: **two taps in a row stop it**. Settings can switch it to a single tap, or double tap plus a digital crown turn.

Note: the system-wide double tap on the Digital Crown is **not detectable by third-party apps** (it is a reserved system gesture), which is why the in-app button is the reliable mechanism.

### 4. Voice in the watch's language

`SpeechAlertService` speaks **"I am having a heart attack"** using:

- the **localized string** from the bundle (which on watchOS follows the system language), and
- `AVSpeechSynthesisVoice(language: Locale.preferredLanguages.first)`, i.e. the voice of the language configured on the watch.

There are 12 fully translated languages (es, en, pt, fr, de, it, ca, nl, ru, ja, zh-Hans, ar) and a fallback table in `LocalizedPhrases` for 28 more. The audio category is `.playback / .spokenAudio` with `.interruptSpokenAudioAndMixWithOthers`, so it is heard above everything else.

### 5. Reaching emergency services

watchOS **does not allow silent dialing**: an app cannot call 911 on its own. So the app does the three things that are possible, at the same time:

1. `WKApplication.shared().openSystemURL(URL(string: "tel://911"))` -> opens the Phone app with the number ready (the user confirms the tap).
2. **Paired iPhone app** (`Companion/`): receives the event over WatchConnectivity and shows a red full-screen page with a **single-tap call button**, the most reliable path.
3. **SMS with the location** to the configured emergency contact (`sms://`).

The number is derived from the watch region (911 in US/CA/MX, 123 in CO/VE/PE, 999 in GB/IE, 000 in AU/NZ, 192 in BR, 112 for most of Europe) and can be set manually in Settings.

### 6. Everything stays on the device

No server, no account, no analytics. Heart-rate samples are read in the moment and are not uploaded anywhere; the only outbound communication is the alert to the paired iPhone and the SMS with the location, both initiated by you or by the emergency protocol on your own devices.

---

## Build it

Requires **macOS + Xcode 15 or later** (watchOS 10). There is no watchOS compiler on Windows, which is why this project ships as source ready to open.

```bash
# 1) Install XcodeGen (once)
brew install xcodegen

# 2) Generate the project
cd HeartGuard
xcodegen generate

# 3) Open and build
open HeartGuard.xcodeproj
```

In Xcode: select the **HeartGuardWatch** target, a development team (your Apple account, free is fine) and press Run with the watch paired.

### Permissions the app asks for

| Permission | Why |
|---|---|
| HealthKit (read) | Read heart rate and oxygen saturation live. |
| HealthKit (write) | Save the monitoring session (`HKWorkoutSession`). |
| Motion | Tell a real fall from a loose watch, and check whether the user responds. |
| Location | Send the position in the SMS to the emergency contact. |

The app keeps a workout session (`activityType = .other`) open because that is the only way watchOS keeps the app alive in the background with heart-rate reads every few seconds (median ~5 s). That is why the target declares `WKBackgroundModes = workout-processing`.

### Paired iOS app

The **HeartGuardCompanion** target is optional but recommended: it is the one that allows one-tap dialing. It installs on the paired iPhone.

### Try it without a real emergency

The monitoring screen has two buttons:

- **Simulate alert** -> forces the full protocol (haptics, voice, countdown and call) to see how it sounds and how it is stopped.
- **Simulate watch fell off** -> injects "no pulse + movement" to check that **nothing** fires.

---

## Verify the logic without a watch

The detection engine is ported to Python so it can be validated on any machine:

```bash
python tools/simulate_guard.py
```

Output: a console report, `docs/simulacion.md` and `docs/linea_tiempo.svg`. All 7 scenarios pass:

| # | Scenario | Result |
|---|---|---|
| 1 | Normal day (walking, pulse present) | No alarm |
| 2 | The watch falls off the wrist | No alarm while moving; if it then stays still for 60 s, escalates |
| 3 | Cardiac arrest, person motionless | Alert 18 s after pulse loss, call at 53 s |
| 4 | Cardiac arrest with a fall | Alert at 68 s, call at 103 s |
| 5 | The user takes the watch off | No call; the event resolves |
| 6 | The user responds to the haptics | Cancelled and disarmed (not re-armed) |
| 7 | The watch was never worn | No alarm |

And the Swift tests (the equivalent of scenarios 1-9):

```bash
cd Packages/HeartGuardCore
swift test
```

---

## Project structure

```text
HeartGuard/
├── project.yml                    # XcodeGen: watchOS + iOS + tests
├── App/                           # watchOS target
│   ├── HeartGuardWatchApp.swift
│   ├── Info.plist                 # permissions, WKBackgroundModes
│   ├── HeartGuard.entitlements    # HealthKit
│   ├── Core/
│   │   ├── MotionAnalyzer.swift   # CoreMotion -> motion window
│   │   ├── PulseMonitor.swift     # HealthKit -> live pulse and SpO2
│   │   ├── SpeechAlertService.swift
│   │   ├── HapticService.swift
│   │   ├── EmergencyDispatcher.swift   # tel:// and sms://
│   │   ├── PhoneBridge.swift      # WatchConnectivity -> iPhone
│   │   └── LocationService.swift
│   ├── ViewModel/GuardViewModel.swift  # orchestration
│   ├── Views/                     # Root, Monitoring, Alert, Settings
│   ├── Localizable.xcstrings      # phrases in 12 languages (String Catalog)
│   └── Assets.xcassets            # app icon
├── Companion/                     # paired iOS app
├── Packages/HeartGuardCore/       # pure engine + tests (no HealthKit)
├── tools/                         # Python reference simulator
└── docs/                          # simulation report + SVG chart
```

---

## Known limits (read before using it with a real person)

1. **The watch cannot dial 911 by itself.** The user has to confirm the tap in Phone (or use the button on the paired iPhone).
2. **A watch lying on a desk is indistinguishable from an unconscious person** for a wrist sensor: in both cases there is no pulse and there is stillness. The app cannot resolve it; it can only raise the bar (60 s extra) and warn on screen. The Nature 2025 paper, with a far more complex detector, measured one unwanted call every 21.67 user-years.
3. **Sensitivity is limited.** The paper reports 72.46% in simulated motionless people; the fall-with-movement case was the worst.
4. **watchOS does not expose the raw PPG signal or the "watch on wrist" state**, so this works with the published heart rate, oxygen saturation and accelerometer, not with the raw optical signal as in the paper.
5. **A heart attack with a pulse is not detected.** A myocardial infarction usually keeps the pulse; what this detects is **cardiac arrest** (pulse absent). An infarction with a pulse is only noticed by the user through symptoms.
6. **Battery cost.** The active workout session keeps the pulse sensor running all the time: that is the price of continuous monitoring.
7. **Privacy.** Nothing leaves the watch except the alert to the paired iPhone and the SMS with the location.

> **Medical warning.** HeartGuard is not a medical device, it does not diagnose heart attacks and it does not replace emergency services. It is an extra safety net: an automatic alert and a call for help.

---

## How this was built: Savant

HeartGuard was built in a human-led AI pair-programming loop using **Savant**, a coding agent built on SubQ's long-context models.

### Terminology used here

| Term | Meaning |
|---|---|
| **Savant** | The coding agent (model + tools) that reads files, writes code, runs commands and edits the project on request. |
| **Agent** | The AI assistant in the loop. It proposes and applies changes; the human decides what goes in. |
| **Pair-programming loop** | Human gives a goal -> agent reads the codebase and implements -> human reviews the diff -> repeat. |
| **Tool call** | One action the agent takes on the project: read a file, edit it, run a script, search the code. |
| **Context window** | Everything the agent can see at once: the prompt, the files it read and the tool results so far. |
| **Long context** | The ability to keep a whole multi-file project in view at once. It is why the agent can reason about thresholds shared between Swift and Python, or about the README, the tests and the engine together. |

### What Savant did in this project

- Designed and wrote the Swift app, the iOS companion and the `HeartGuardCore` engine.
- Kept the Swift detector and the Python simulator in sync (same thresholds, same state machine).
- Ran the simulator and the consistency checks, then wrote this README.
- Fixed bugs found by review, and documented the remaining limits instead of hiding them.

### Ground rules of the collaboration

- **Human in charge:** every change is reviewed before it is committed. The agent never commits or pushes on its own.
- **Evidence over claims:** logic changes are validated with `python tools/simulate_guard.py` and `swift test`, not with "it should work".
- **Honest limits:** a medical-adjacent tool says what it cannot do as clearly as what it can.

---

## References

- Shah K, et al. *Automated loss of pulse detection on a consumer smartwatch.* Nature 642, 174-180 (2025). doi:10.1038/s41586-025-08810-9
- Saha M, Xu MA, et al. *Pulse-PPG: An Open-Source Field-Trained PPG Foundation Model for Wearable Applications Across Lab and Field Settings.* ACM IMWUT 9(3), art. 126 (2025).
- Nie G, et al. *AnyPPG: An ECG-Guided PPG Foundation Model Trained on Over 100,000 Hours of Recordings for Holistic Health Profiling.* KDD 2026.

## License

MIT. See [LICENSE](LICENSE).
