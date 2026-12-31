<div align="center">
  <h1>Samvaad</h1>
  <p><strong>Every voice, every sign, one conversation.</strong></p>
  <p>An accessible-first cross-platform communication app for 1:1 and group calling, chat, live captions, and on-device hand-gesture recognition.</p>
  <p>
    <img src="https://img.shields.io/badge/Flutter-Dart%20%3E%3D3.11-02569B?logo=flutter&logoColor=white" alt="Flutter & Dart" />
    <img src="https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20FCM-FFCA28?logo=firebase&logoColor=black" alt="Firebase" />
    <img src="https://img.shields.io/badge/WebRTC-LiveKit-0F5257" alt="LiveKit WebRTC" />
    <img src="https://img.shields.io/badge/On--Device%20ML-MediaPipe%20GestureRecognizer-4FD1C5" alt="MediaPipe" />
  </p>
</div>

---

## Inspiration

Samvaad was inspired by a real-life interaction at Bengaluru Airport, where a boarding counter staff member who couldn't speak communicated with me through written text on a phone. That experience made me realise how technology could help bridge communication barriers and make everyday interactions more accessible.

## Problem Statement

Mainstream video calling and messaging apps still treat accessibility as an afterthought. Users with hearing or speech impairments often face barriers during live calls—missing spoken context, struggling with small or low-contrast captions, or lacking a frictionless way to respond in real time via gestures or text.

## Approach

**Samvaad** brings real-time video/voice calling, messaging, and practical accessibility tools into a single Flutter application—built to run **at zero API cost** for sign-gesture detection and speech-to-text captions:

- **LiveKit WebRTC Calling:** Low-latency 1:1 and group video/voice calls with real-time accessibility events broadcast over LiveKit's data channel.
- **Explicit Caption Mic Handoff:** Android's audio stack often prevents WebRTC and `SpeechRecognizer` from holding the microphone simultaneously (causing silent timeouts and chime loops). Samvaad solves this with a dedicated **Caption Mic** mode that pauses the LiveKit audio track, hands the mic cleanly to on-device `speech_to_text`, and broadcasts live transcripts to both participants.
- **Real-Time Typed Captions:** Users can tap **Type caption** during a call to push instant text messages directly into the live caption overlay on every screen.
- **On-Device Sign Gesture Detection (Zero API Cost):** Uses Google's official `mediapipe_vision` `GestureRecognizer` bundled offline via `mediapipe_core:bundle_models` behind a swappable `SignInterpretationRepository` interface (Strategy Pattern), keeping Gemini (`firebase_ai`) in the repository as an optional cloud backend.

---

## Key Features

- ✅ **Accessible Video & Voice Calls** — 1:1 and group calls powered by LiveKit with camera switching, speaker/earpiece routing, incoming call UI (Accept/Decline), and call duration tracking.
- ✅ **Live Captions & Accessibility Controls** — Caption language switching (Default, English (IN), Hindi, English (US)), Small/Medium/Large text sizes, high-contrast mode (solid black background with bold yellow text), startup watchdog, and explicit **Caption Mic** handoff.
- ✅ **In-Call Typed Captions** — Compose and broadcast text directly into the shared live caption banner over the LiveKit data channel.
- ✅ **On-Device Sign Gesture Recognition** — Offline MediaPipe `GestureRecognizer` runs locally at 2s intervals (plus an on-demand **Detect sign now** trigger) and syncs recognized gestures to remote callers with confidence indicators.
- ✅ **Real-Time Chat & Call History** — 1:1 messaging with inline outgoing/incoming call logs and durations, date separators, read receipts, deleted-message placeholders, and voice-message / media UI controls.
- ✅ **Profile, Presence & Privacy** — Editable display name, bio (160 chars), avatar upload/cropping, online / last-seen presence, and instant toggles for **Read receipts** and **Online & last seen**.
- ✅ **Light & Dark Theme Support** — Responsive layouts tested across Android phones and tablets.

---

## Screenshots

### Splash Screen & Incoming Call

<table>
  <tr>
    <td align="center"><b>Splash (Light)</b></td>
    <td align="center"><b>Splash (Dark)</b></td>
    <td align="center"><b>Incoming Video Call</b></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/app_opening.jpg" width="230" alt="Samvaad splash screen in light mode" /></td>
    <td align="center"><img src="screenshots/app_opening_dark.jpg" width="230" alt="Samvaad splash screen in dark mode" /></td>
    <td align="center"><img src="screenshots/calling.jpg" width="230" alt="Incoming video call screen" /></td>
  </tr>
</table>

### Live Speech Captions (Caption Mic Handoff)

<table>
  <tr>
    <td align="center"><b>Live Caption — Active Transcript</b></td>
    <td align="center"><b>Live Caption — Quick Controls</b></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/live_caption_1.jpg" width="260" alt="Live speech caption during video call" /></td>
    <td align="center"><img src="screenshots/live_caption_2.jpg" width="260" alt="Live speech caption with Back to voice and Type caption controls" /></td>
  </tr>
</table>

### On-Device Sign Gesture Detection (MediaPipe)

<table>
  <tr>
    <td align="center"><b>Local Detection (<code>Good / Yes (?)</code>)</b></td>
    <td align="center"><b>High-Confidence Local (<code>No / Bad</code>)</b></td>
    <td align="center"><b>Remote-Synced (<code>I love you</code>)</b></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/sign_detection_1.jpg" width="230" alt="On-device thumbs-up gesture detected locally as Good / Yes" /></td>
    <td align="center"><img src="screenshots/sign_detection_3.jpg" width="230" alt="On-device thumbs-down gesture detected locally as No / Bad" /></td>
    <td align="center"><img src="screenshots/sign_detection_2.png" width="230" alt="High-confidence I love you sign synced live to remote tablet" /></td>
  </tr>
</table>

### Chat & Profile Settings

<table>
  <tr>
    <td align="center"><b>Chat & Call History (Dark)</b></td>
    <td align="center"><b>Chat (Light / Tablet)</b></td>
    <td align="center"><b>Profile & Privacy Settings</b></td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/chat_page.jpg" width="230" alt="Dark mode chat screen with inline call logs" /></td>
    <td align="center"><img src="screenshots/chat_page_light.jpg" width="230" alt="Light mode tablet chat screen" /></td>
    <td align="center"><img src="screenshots/profile.jpg" width="230" alt="Profile and privacy settings screen" /></td>
  </tr>
</table>

---

## Tech Stack

| Layer | Technologies |
| :--- | :--- |
| **Language & Framework** | Dart (`>=3.11.0 <4.0.0`), Flutter (`material_ui`, `cupertino_ui`) |
| **State & Navigation** | Riverpod (`flutter_riverpod`, `riverpod_annotation`), `go_router` |
| **Video, Voice & Data Sync** | LiveKit WebRTC (`livekit_client: 2.13.2` pinned) + LiveKit Data Channel |
| **On-Device Sign ML** | `mediapipe_vision` (`GestureRecognizer` bundled offline via `mediapipe_core`) |
| **Optional Cloud AI** | Firebase AI Logic / Gemini (`firebase_ai`) via `SignInterpretationRepository` |
| **Speech & Media** | `speech_to_text`, `record`, `audioplayers`, `image_picker`, `image_cropper` |
| **Backend & Notifications** | Firebase Auth, Cloud Firestore, Cloud Functions, Storage, FCM, App Check, `flutter_local_notifications` |
| **Local Storage & Perms** | `shared_preferences`, `path_provider`, `permission_handler` |

---

## Architecture Highlights

- **Strategy Pattern for Sign Detection:** `CallPage` depends only on the `SignInterpretationRepository` interface. Switching between offline **MediaPipe `GestureRecognizer`** and cloud **Gemini (`firebase_ai`)** happens in a single Riverpod provider (`translation_providers.dart`), with `@Riverpod(keepAlive: true)` preserving the native recognizer across calls.
- **Resilient Calling & Cleanup:** Guarded hang-up timeouts (`leave()` and STT `stop()`), session-generation counters to discard stale callbacks, and Android 11+ `<queries>` support for `android.speech.RecognitionService`.
- **Current Sign-Detection Scope:** MediaPipe's built-in `GestureRecognizer` classifies **7 discrete hand gestures**—it does not perform continuous ASL/ISL sentence translation:

| MediaPipe Label | Caption Output |
| :--- | :--- |
| `Open_Palm` | `Hello` |
| `Closed_Fist` | `Yes` |
| `Thumb_Up` | `Good / Yes` |
| `Thumb_Down` | `No / Bad` |
| `Victory` | `Peace` |
| `Pointing_Up` | `Wait / One` |
| `ILoveYou` | `I love you` |

---

## Getting Started

### Prerequisites

- Flutter SDK supporting Dart `>=3.11.0` (Flutter 3.44+ recommended for `mediapipe_vision`)
- Android Studio / Xcode toolchain (tested on physical Android phone & tablet)
- A configured Firebase project (Auth, Firestore, Cloud Functions, Storage, FCM) and a LiveKit server/token generator

### Setup

1. **Clone the repository and install dependencies:**
   ```bash
   git clone <your-repo-url>
   cd samvaad
   flutter pub get
   ```

2. **Bundle the offline MediaPipe gesture model:**
   Ensure `pubspec.yaml` declares both the `assets/mediapipe/` directory and the top-level `hooks:` entry for `gesture_recognizer`, then run:
   ```bash
   dart run mediapipe_core:bundle_models
   ```

3. **Run code generation:**
   ```bash
   dart run build_runner build --delete-conflicting-outputs
   ```

4. **Configure Firebase & LiveKit:**
   Add your own Firebase config files (`google-services.json` / `GoogleService-Info.plist`) and LiveKit token endpoint configuration for your environment. *(Never commit private keys or production secrets.)*

5. **Run checks & launch:**
   ```bash
   dart format .
   flutter analyze
   flutter test
   flutter run
   ```

---

## Roadmap

- Add on-device Text-to-Speech (`flutter_tts`) so incoming typed/caption/sign lines can be spoken aloud automatically.
- Extend `MediaPipeSignInterpretationRepository` with custom 21-point hand-landmark rules and a lightweight classifier for broader ASL/ISL vocabulary.
- Explore server-side LiveKit audio transcription workers for simultaneous two-way live speech captions without mic handoff.

---

## Author

Built by **Md Wasim** — an accessible-first Flutter engineering portfolio project.