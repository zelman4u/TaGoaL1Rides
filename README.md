# Tagoloan Rides (`TaGoaL1Rides`)

Community-based motorcycle ride, delivery, and errand platform for **Tagoloan, Misamis Oriental** (**Pasakay · Pasugo · Pasa-Buy · Pick-Up**).

## Architecture Overview

This monorepo contains two integrated projects:

- **`Tagoloan-main/`** — Express + TypeScript + WebSocket backend server, Advertisement Landing Page (`/`), Direct Android APK distribution (`/downloads/TagoloanRides-latest.apk`), and **Admin-Only Web Command Center** (`/admin/`).
- **`tagoloan_rides_flutter/`** — Flutter mobile & desktop application powering the **Passenger Portal**, **Rider Portal**, and **Admin Portal** (`lib/main_admin.dart`).

## Production Live Server Separation (Railway Ready)

When deployed to Railway (`NODE_ENV=production`):
- **`/`** serves the **Advertisement Landing Page** for the Tagoloan Rides mobile app with a direct **Download Android APK** button.
- **`/downloads/TagoloanRides-latest.apk`** serves the downloadable Android `.apk` package.
- **`/admin/`** serves the **Admin Command Center ONLY** (`PlatformScope.admin`). Passenger and Rider accounts are blocked on the live web server and directed to use the Android mobile app.
- **`/api/*` & `/ws`** run the real-operations REST API, real-only GPS telemetry, WebSockets, SMTP OTP verification, and Force Update version API (`/api/app-version`).

## Key Capabilities

- **Four Local Services**: Pasakay, Pasugo, Pasa-Buy, and Pick-Up across all 10 Tagoloan barangays.
- **Real-User GPS Only**: Live map markers strictly mirror real device GPS movement — if a rider or user is stationary (`< 3m`), speed resets to `0 km/h` and the marker stays still.
- **Mandatory Mobile Force Update**: Whenever a new release is published via **Admin → Settings → Mobile App Release & Force Update** (`PATCH /api/admin/app-release`), installed Android apps immediately display a non-dismissible Force Update screen with a direct APK download button.
- **In-App Messenger**: Real-time text, emoji reactions, and photo messaging (strictly no voice or video calls).
- **Gamification, Weather Advisories & Interactive Onboarding**: Points, tiers, monthly leaderboards, Tagoloan live weather alerts, and guided tutorials.

## Deploying to Railway

1. Connect the **`TaGoaL1Rides`** GitHub repository to a new Railway service.
2. Railway automatically uses `railway.json` (`cd Tagoloan-main && npm install` → `npm run start`).
3. Set your environment variables in Railway (`NODE_ENV=production`, `JWT_SECRET`, `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `SMTP_FROM`).
4. Once live at `https://<your-domain>.up.railway.app`, rebuild the Android APK with your Railway URL:
   ```bash
   cd tagoloan_rides_flutter
   flutter build apk --release --dart-define=API_BASE_URL=https://<your-domain>.up.railway.app --dart-define=APP_VERSION=1.0.1 --dart-define=APP_BUILD_NUMBER=2
   ```
   Copy `build/app/outputs/flutter-apk/app-release.apk` to `Tagoloan-main/public/downloads/TagoloanRides-latest.apk`, push, and click **Publish Update** in `/admin/` to force-update every installed phone.
