# Tagoloan Ride — Full Flutter Implementation

Unified multi-platform Flutter client for **Tagoloan Ride** connecting to the existing Express + WebSocket backend in `../Tagoloan-main`.

## Platform Role Enforcement

| Platform | Allowed Portals | Default Entrypoint | Explicit Entrypoint |
| --- | --- | --- | --- |
| **Android / iOS** | Passenger & Rider / Driver only | `lib/main.dart` | `lib/main_mobile.dart` |
| **Web / Windows** | Administrator Command Center only | `lib/main.dart` | `lib/main_admin.dart` |

- Attempting to sign into an **Admin** account on Mobile is blocked with a clear notice pointing to the Web/Windows Admin Portal.
- Attempting to sign into a **Passenger** or **Rider** account on Web/Windows is blocked with a clear notice pointing to the Android/iOS Mobile App.

## Quick Start

1. **Start the Express + WebSocket backend** (in `c:\TagoloanRides\Tagoloan-main`):
   ```bash
   npm install
   npm run dev
   ```
   The API & WebSocket server listens on `http://localhost:3000` (with CORS enabled for Flutter Web).

2. **Run the Admin Portal (Web or Windows)**:
   ```bash
   cd c:\TagoloanRides\tagoloan_rides_flutter
   flutter run -d chrome
   # or native Windows desktop:
   flutter run -d windows
   ```

3. **Run the Passenger & Rider Mobile App (Android or iOS)**:
   ```bash
   cd c:\TagoloanRides\tagoloan_rides_flutter
   flutter run -d android
   # or preview mobile portals on desktop/web during development:
   flutter run -d chrome -t lib/main_mobile.dart
   ```

> **Server URL Tip**: Android Emulators automatically default to `http://10.0.2.2:3000`, while Web/Windows/iOS Simulator default to `http://localhost:3000`. Tap the server icon in the top-right corner of the Auth screen to point a physical device to your LAN IP (e.g., `http://192.168.1.10:3000`).

## Verification

```bash
flutter analyze
flutter test
```
