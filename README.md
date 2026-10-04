# Vanguard Mobile App

A resilient citizen disaster management and emergency response mobile application built with **Flutter**, connecting directly with the **Vanguard FastAPI Backend** and **Supabase**.

---

## 🚀 Environment Configuration & Dynamic Backend Routing

Vanguard Mobile includes a centralized **`AppConfig`** architecture that dynamically adapts the API Base URL and credentials across Android Emulators, real physical devices, local networks, and cloud deployments.

### 📁 Environment Files

| File | Environment Target | Typical `API_BASE_URL` |
| :--- | :--- | :--- |
| **`.env.development`** (default) | Android Emulator / Local Web / iOS Sim | `http://10.0.2.2:8000/api/v1` |
| **`.env.physical`** | Real Physical Phone (Wi-Fi LAN) | `http://192.168.x.x:8000/api/v1` |
| **`.env.staging`** | Staging / Test Server | `https://staging-api.vanguard.gov.my/api/v1` |
| **`.env.production`** | Production Cloud Backend | `https://api.vanguard.gov.my/api/v1` |

---

## 📱 How to Run the App

### 1. Running on Android Emulator
The Android emulator automatically maps `10.0.2.2` to your computer's `localhost`.

```bash
# Uses .env.development by default
flutter run
```

---

### 2. Running on a Real Physical Phone

#### Option A: USB Cable / ADB Reverse (Recommended & Fastest)
1. Connect your Android phone via USB with USB Debugging enabled.
2. Run the ADB reverse port-forwarding command:
   ```bash
   adb reverse tcp:8000 tcp:8000
   adb -s <<device_name>> reverse tcp:8000 tcp:8000
   ```
3. Run the Flutter app with direct localhost URL:
   ```bash
   flutter run --dart-define=API_BASE_URL="http://localhost:8000/api/v1"
   ```
   *(All requests to `localhost:8000` on your physical phone are forwarded directly to your PC's FastAPI server!)*

---

#### Option B: Over Local Wi-Fi (No Cable Required)
1. Find your computer's local Wi-Fi IP address (e.g. `192.168.1.50`):
   * Windows: Run `ipconfig` in CMD / PowerShell and look for IPv4 Address.
   * Mac / Linux: Run `ifconfig` or `ip addr`.
2. Ensure your FastAPI backend binds to `0.0.0.0`:
   ```bash
   uv run uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
   ```
3. In `vanguard_mobile/.env.physical`, update `HOST_IP`:
   ```env
   HOST_IP="192.168.1.50"
   API_BASE_URL="http://192.168.1.50:8000/api/v1"
   ```
4. Run the app with the physical profile:
   ```bash
   flutter run --dart-define=ENV=physical
   ```

---

### 3. Running with Direct URL Override (Any Device)
You can override the backend URL on the fly without editing files using `--dart-define`:

```bash
flutter run --dart-define=API_BASE_URL="http://192.168.1.50:8000/api/v1"
```

---

### 4. Building Production Release Builds

```bash
# Build Release APK for Production
flutter build apk --release --dart-define=ENV=production

# Build Release App Bundle for Google Play
flutter build appbundle --release --dart-define=ENV=production
```

---

## 🏗️ Architecture & Configuration Reference

All network services (`IncidentService`, `AnnouncementService`, `InsightService`, `MapOverlayService`, `NearbyContactService`, `FirebaseMessagingService`, etc.) access backend endpoints through:

```dart
import 'package:vanguard_mobile/core/config/app_config.dart';

final baseUrl = AppConfig.apiBaseUrl;
```

### URL Resolution Priority
1. **`--dart-define=API_BASE_URL=...`** (Highest priority — CLI override)
2. **`API_BASE_URL` in loaded `.env` file** (e.g. `.env.production`, `.env.physical`)
3. **Platform-aware auto-fallback** (`10.0.2.2:8000` for Android emulator, `localhost:8000` for Web/iOS simulator)

---

## 🛠️ Prerequisites
* Flutter SDK (`>= 3.13.3`)
* Dart SDK (`>= 3.1.0`)
* Android Studio / Xcode
* Supabase Account & Firebase Project Credentials
