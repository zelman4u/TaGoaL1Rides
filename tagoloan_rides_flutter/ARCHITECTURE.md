# Tagoloan Ride — Flutter Layered App Architecture

This Flutter codebase follows a strict, scalable **Layered + Feature-First Architecture** aligned with Flutter's recommended MVVM / Repository pattern:

```text
lib/
├── main.dart / main_mobile.dart / main_admin.dart   # Platform entrypoints
├── app.dart                                         # Root MaterialApp shell (ListenableBuilder)
├── ui/                                              # 1. Presentation / UI Layer (Material 3)
│   ├── core/
│   │   ├── theme/                                   # app_theme.dart, responsive.dart
│   │   └── widgets/                                 # Shared widgets (Map, Weather, Gamification, Permissions, Splash)
│   └── features/
│       ├── auth/views/                              # Unified Login/Register + Standalone Email OTP Screen
│       ├── passenger/views/                         # Passenger Portal + Pa-Sugo Customer Panel
│       ├── rider/views/                             # Rider Portal + Pa-Sugo Errands Panel
│       ├── messenger/
│       │   ├── views/                               # Messenger Inbox + Real-Time Chat Screen
│       │   └── widgets/                             # Categorized Emoji Picker & Reactions Bar
│       └── admin/
│           ├── views/                               # Admin Command Center + Gamification, Pa-Sugo, Messenger Panels
│           └── widgets/                             # admin_table_kit.dart (dynamic-height tables & badges)
├── state/                                           # 2. State Management Layer (ChangeNotifier Controllers)
│   └── app_session_controller.dart                  # Auth session, theme, bootstrap config & WS alert coordinator
├── domain/                                          # 3. Business Logic / Domain Layer
│   └── use_cases/                                   # Pure pricing_engine.dart & map_tracker.dart rules
└── data/                                            # 4. Data Layer
    ├── models/                                      # Immutable data models (models.dart)
    ├── repositories/                                # Single-source-of-truth repositories (Auth, Ride, Pa-Sugo, Messenger)
    └── services/                                    # ApiClient (http), RealtimeService (WebSocket), ServerConfig (SharedPreferences), MobileDeviceService (GPS/Notifications/Background)
```

## Architecture Fit Decisions
- **Custom Node.js/Express + WebSocket + SMTP Backend** (`c:\TagoloanRides\Tagoloan-main`) is used directly as the Backend Services layer instead of Firebase, keeping full control over atomic dispatch locks, Pa-Sugo receipts, audited Messenger moderation, and Gmail SMTP OTP delivery.
- **Built-in `ChangeNotifier` + `ListenableBuilder`** (`lib/state/`) is used instead of adding extra third-party state libraries (BLoC/GetX), keeping bundle size small and fast across Web, Android, and iOS.
