# Tagoloan Ride

A full-stack, mobile-first ride-hailing platform with unified role-based authentication and dedicated portals for **Passengers**, **Riders / Drivers**, and **Administrators**.

## Key Features

- **Unified Authentication**: Single mobile-first sign-in and registration screen (`src/components/auth/AuthPortal.tsx`) with automatic role-based routing (`passenger`, `rider`, `admin`), OTP/email verification, password recovery, and private admin setup (`/?setup=admin`).
- **Philippine Peso (`₱` / PHP) Fare & Wallet System**: Configurable ride categories, dynamic base/distance/time fare breakdown (`src/shared/pricing.ts`), E-Wallet top-ups, Cash, Online Payment Gateway verification, receipts, and commission tracking.
- **Interactive Animated Map Tracker**: Live 60fps route animation along Quadratic Bezier paths (`src/shared/mapTracker.ts`, `src/components/InteractiveMap.tsx`) showing directional vehicle motion, progress trails, pickup radar rings, and real-time WebSocket updates.
- **Three Role-Isolated Portals**:
  - **Passenger**: Ride booking, fare estimate, live driver tracking, receipts, E-Wallet, saved places, SOS & support.
  - **Rider / Driver**: Online/offline availability, live dispatch feed, trip lifecycle transitions, document verification, and net earnings ledger.
  - **Administrator**: Platform KPIs, live fleet map, user/rider verification approvals, fare & category pricing rules, payment oversight, audit logs, and CSV export.

## Project Structure & Architecture Mapping

To run seamlessly in the web preview runtime on port 3000, the React/Vite client and Express + WebSocket backend reside at the project root and map cleanly to a modular `tagoloan_rides/` architecture:

| Reference Layer (`tagoloan_rides/`) | Active Implementation |
| --- | --- |
| `frontend/lib/pages/auth`, `passenger`, `rider`, `admin` | `src/components/auth/`, `src/components/passenger/`, `src/components/rider/`, `src/components/admin/` |
| `frontend/lib/components`, `widgets` | `src/components/InteractiveMap.tsx`, `src/App.tsx` |
| `frontend/lib/models`, `core/utils` | `src/shared/types.ts`, `src/shared/pricing.ts`, `src/shared/mapTracker.ts` |
| `frontend/lib/core/services` | `src/lib/api.ts`, `src/lib/ws.ts` |
| `backend/` (`routes`, `middlewares`, `services`, `server.js`) | `server.ts`, `server/routes.ts`, `server/auth.ts`, `server/store.ts`, `server/ws.ts` |
| `database/` | `server/schema.sql` & JSON persistence (`data/rider-db.json`) |
| `backend/tests/` | `server/routes.test.ts`, `src/shared/pricing.test.ts`, `src/shared/mapTracker.test.ts` |

## Verification Commands

- **Unit & API Tests**: `npx tsx --test src/shared/pricing.test.ts src/shared/mapTracker.test.ts server/routes.test.ts`
- **Development Server**: `npm run dev` (Express + Vite middleware on port 3000)
- **Production Build**: `npm run build`
