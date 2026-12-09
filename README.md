# Vanguard Mobile

Citizen app for **Vanguard**, an AI-assisted disaster management system for Malaysia. Citizens report hazards, ask for help, get alerts near them and find a way to safety, including when there's no internet.

![Flutter](https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter&logoColor=white)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-3FCF8E?logo=supabase&logoColor=white)
![Firebase](https://img.shields.io/badge/Firebase-FFCA28?logo=firebase&logoColor=black)
![Android](https://img.shields.io/badge/Android-34A853?logo=android&logoColor=white)

**Links:** [Organisation](https://github.com/vanguard-fyp) · [Backend API](https://github.com/vanguard-fyp/vanguard-backend) · [Web console](https://github.com/vanguard-fyp/vanguard-frontend) · [Flood sensor](https://github.com/vanguard-fyp/vanguard-iot)

## Features

| Feature | What it does |
|---|---|
| SOS | Hold the red button: a ring fills over 1 second, then a short countdown that can still be cancelled. A tap opens the options: SOS, talk to a responder, or offer help |
| SOS shortcuts | **Send SOS** from the app icon's long-press menu. On Android, also 3 presses of the power button (opt-in) and a Quick Settings tile |
| Hazard reports | Photo, place and type. Reports and SOS queue offline and send later with the original time |
| Alerts | Pushes for broadcasts and strong early warnings nearby, plus a notifications page |
| Map | Incidents, early warnings, shelters and hospitals, evacuation routes that avoid hazard zones |
| Voice | Calls with a nearby responder or volunteer, an AI voice assistant, and text read aloud on repeat |
| Offline AI | Optional on-device Gemma model for guidance and photo triage with no connection |
| Flood sensors | Alarms from nearby sensors over Bluetooth, and SOS relay through a sensor when the phone has no signal |

**Tech:** Flutter, BLoC, go_router, flutter_map, Supabase, Firebase Messaging, Agora, flutter_blue_plus, flutter_edge_ai (Gemma), flutter_tts, speech_to_text.

## Getting started

### Prerequisites

- [Flutter](https://docs.flutter.dev/get-started/install) 3.47 and Android Studio (or a connected Android phone)
- The [backend](https://github.com/vanguard-fyp/vanguard-backend) running on port 8000
- A Supabase project and a Firebase project (for push)

### 1. Configure

Put your values in `.env` (git-ignored), then generate the public settings the app bundles. Secret keys are left out on purpose.

```bash
dart run tool/prepare_client_config.dart
```

### 2. Run

```bash
flutter pub get
flutter run
```

| Device | Backend address |
|---|---|
| Android emulator | `http://10.0.2.2:8000/api/v1` (default) |
| Phone over USB | Run `adb reverse tcp:8000 tcp:8000`, then use `http://localhost:8000/api/v1` |
| Phone over Wi-Fi | Your PC's IP, e.g. `http://192.168.1.50:8000/api/v1`; same network, port 8000 open |

Override the backend for one run:

```bash
flutter run --dart-define=API_BASE_URL="http://192.168.1.50:8000/api/v1"
```

> After changing native Android features (app-icon shortcut, power-button SOS, Quick Settings tile), uninstall and reinstall the app. A hot restart doesn't pick them up.

## Testing

```bash
flutter analyze lib
flutter test
```

## Project structure

```
lib/
  core/          config, router, theme, utilities, SOS shortcuts
  data/          models and services (API, location, weather, notifications, sensors)
  domain/        BLoC state, one folder per feature
  presentation/  pages, layouts and widgets
android/         includes the native power-button SOS service and Quick Settings tile
tool/            prepare_client_config.dart
test/
```

## Build

```bash
flutter build apk --release
```
