# PPHL Attendance System — Complete App Documentation

> **Single Source of Truth** — Last updated: March 8, 2026  
> This document describes the complete architecture, every feature, all files, data flows, security mechanisms, and implementation details of the PPHL Attendance System Flutter Android app.

> December 3, 2026 sales & POS access control (v2.5.7-beta.1+9041): the **Sales info** tile, the sales report and the POS Invoice / POS Challan screens are now restricted to **sales people** and **depot in-charges**.
> â€¢ HRM owns three permissions â€” `salesOrder.read`, `salesOrder.create`, `posOrder.read` â€” seeded by a migration and assignable through the existing role screens. The tile appears when the user holds any of the three, so a booking-only user keeps "Post booking" while the report and POS blocks stay hidden.
> â€¢ Every sales request is **re-routed through HRM** (`/api/v1/mobile/sales/*`) with the HRM bearer token. The app no longer calls the sales host, whose POS endpoints were guard-free.
> â€¢ Scope is server-derived: a **sales person** (employee flagged `isSalesPerson` on the facility form) sees only his own sales across all depots; a **depot in-charge** (role `Depot In-Charge` + depots in *Organization access â†’ Sectors*) sees every sale whose **order depot** is his â€” including orders booked by people who have since transferred out, and never those people's other-depot sales. Everyone else gets 403.
> â€¢ `get-my-info` now carries `user.sales_scope`, used only to decide what to render (the depot in-charge gets a sales-person picker; the server decides the data).
> â€¢ Full contract: `pphl_erp/docs/MOBILE_SALES_POS_PROXY.md` and `pphl_account-laravel/docs/INTEGRATION_POS_API.md`. Printing flow: `docs/POS_PRINTING.md`.
> Authentication note: Login is integrated with backend `pphl_erp` via `POST /api/v1/a/login`. See `docs/AUTHENTICATION_INTEGRATION.md` for setup and API details.

> March 5, 2026 update: Face registration and attendance records are now backend-synced. Face data is persisted in backend `face_registration_android` and hydrated into app memory on login/profile fetch. Attendance check-in/check-out submits to backend `new_attendance_requests`, and attendance screens now show backend `requested` records. Any older local-only notes in this file are superseded by this update and `docs/AUTHENTICATION_INTEGRATION.md`.

> November 26, 2026 POS price removal + punch error fix: the mobile POS now carries **no money at all**, on the invoice as well as the challan. The figures are withheld by the API (`PublicFeedPosService` in `pphl_account-laravel` no longer emits `salePrice`, `tradePrice`, `amount` or any invoice total), and the app renders none of them: the order list drops its per-item price and Due/Total pair, the order detail drops its per-item price and amount plus the whole totals card, and the printed document drops its Price/Amount columns and totals block in favour of the `Total Quantity` row both document types now share. An invoice and a challan therefore differ on paper only by their title and header rows. The models keep the money fields purely as parser tolerance so an older payload cannot crash a shipped build. See `docs/POS_PRINTING.md`.
>
> Same release fixes a misleading punch error. Punching with a face or a fingerprint reported "Server is unreachable. Please try again later.", a string `UserFacingError.forSubmit` returns only for an HTTP 5xx (and `forException` for a TLS failure) — the server's real refusals are all 4xx carrying a machine code, which fell through to `generic`. `UserFacingError.forPunchRefusal` now names each documented refusal (`gps_required`, `gps_untrusted`, `client_time_required`, `device_time_untrusted`, `app_outdated`, `biometric_authorization_required`) and passes a shift-window refusal through verbatim. `submitSelfPunch` also advances to the next candidate URL on an outage instead of only on a 404, while still returning a 4xx at once so the lenient ZKTeco BFF can never answer 201 for a proof HRM refused. Each attempt logs its url, status and message.

> November 25, 2026 attendance KPI fix (v2.5.6): Home's Present/Absent tiles under- and over-reported the same days. Three causes are fixed — the counted window now starts at the profile's joining date, so a mid-month joiner is not reported absent for days before their employment (an unknown date still counts from the 1st); HRM daily rows carrying `inTime`/`outTime` are attendance evidence even when `attendanceType` is null, which is the normal case when no detail row exists (`AttendanceSummary.rowPunchDays`); and punch evidence is read from the raw timestamps instead of `hasCheckIn`/`hasCheckOut`, so a check-in without a check-out counts. The two tiles also show `—` together when the rows are unknown, instead of a solid Present beside a dashed Absent. Same release removes the duplicate print icon from the POS Invoice/Challan preview app bar — one print action remains, and it opens the printer picker when nothing is saved.

> November 14, 2026 biometric update (v2.5.5+9038): **fingerprint login, fingerprint check-in, and face login** join the existing face check-in. Android exposes no fingerprint templates, so enrolment registers the **public half of an auth-per-use ECDSA P-256 Keystore key** and the app signs server nonces behind the system prompt (`androidx.biometric` + `BiometricPrompt`, `MainActivity` is now a `FlutterFragmentActivity`). Face becomes a login method too: 3 front-camera attempts verified with the same strong core-template thresholds as check-in, then `POST /api/v1/refresh` with a token kept in `flutter_secure_storage`, then `AuthService.applyBiometricSession`. All of it is opt-in from **Profile → Biometrics** and mirrored locally so it works offline. Home offers a Face/Fingerprint sheet when both check-in methods are enabled, and the punch now sends `biometric_method` (+ `biometric_authorization_id` for fingerprint). Full model, threat model and invalidation behaviour: `docs/BIOMETRIC_AUTH.md`.

> March 7, 2026 UI update: Home screen uses separate `Check In` and `Check Out` buttons instead of a single toggle action. Buttons are state-aware and prevent invalid sequences. As of v2.2.3+33, only **one** punch button shows at a time; pending days with both times show **Update Check Out**; approved days hide all punch buttons.

> March 7, 2026 integration update: Android submissions now include a persistent device identifier, backend device approval is live, and canonical employee identity for attendance/ZKTeco flows is now `employees.id`.

> March 8, 2026 device identity update: Android now prefers a stable OS-backed Android ID via `android_id` before falling back to a generated local identifier. This reduces duplicate smartphone rows in the backend attendance-device registry after app reinstall or storage reset.

> March 8, 2026 ZKTeco workflow update: backend ZKTeco attendance now also ingests ADMS `querydata` transaction history when live `rtlog` uploads are missing. Machine punches aggregate per day so the first punch becomes check-in and the last punch becomes check-out.

> July 9, 2026 reliability + geo map update: JWT refresh + 401 retry, endpoint config refresh on login/resume, geo history + ongoing notification + live OpenStreetMap (`flutter_map`), FCM geo wake (needs `google-services.json`), Home/Attendance KPIs from live summary (Alerts empty until notifications API). See `docs/MOBILE_EMPLOYEE_FEATURES.md`.
>
> July 9, 2026 Home dashboard data fix: today-only clocked-in (no non-today fallback), flexible punch datetime parsing, summary KPIs from single-employee `data.rows` attendance types, weekly hours include open shifts, sequenced profile→attendance load, JWT empty list → ZKTeco fallback.
>
> July 9, 2026 dual-device attendance: Home/History use ZKTeco-primary list merged with HRM JWT (one row per day). Machine and android punches both show. ZKTeco backend merges same-day machine-in + android-out onto one `new_attendance_requests` row (`device_type` may become `mixed`).

> October 15, 2026 geo continuity fix (v2.5.4+111): closed-app tracking now actually captures. The 15-minute WorkManager job and the FCM `geo_wake` push both run in a fresh isolate, where the in-memory permission gate was always empty, so every background capture silently no-op'd; the permission snapshot is now persisted and rehydrated on demand, the wake handler no longer depends on UI-isolate state, uploads resolve the employee id from a persisted mirror, and logout clears the session's geo state and disables the device's server-side token. See `docs/OTA_UPDATES.md`.

> August 19, 2026 face capture: Auto-capture waits until the live face **fills the centered rounded frame** (height ≥ 70% of the guide; straight center inside a 12% inset, turned poses 4%). Image-area floor is **16%** for live and still (20% is a quality penalty only). The success tick is centered on the painted guide rect; step/coaching/status text sits above the frame. Registration and check-in keep the display awake. A rejected still capture keeps its error visible for 2 seconds. Missing or corrupt 192-dim templates prompt re-registration on Home, Check-in, and Profile. Shared widget: `lib/widgets/face_capture_stage.dart`.
>
> August 19, 2026 Geo Tracking: the live Google Maps panel can go **full screen** (same style, zoom, and recenter controls). System back exits fullscreen before leaving the screen.
>
> September 29, 2026 Tabbed marketing hub (v2.3.0+93): **Farms, Dealers and Markets** is a three-tab page (`TabController` + `TabBar` + fixed-height `TabBarView` inside the page's `CustomScrollView`) instead of three stacked cards. The zone note sits above the tabs; the Follow-ups tile below them. Create and View-all are now `AppPillButton` icon+text pills instead of icon-only squares, as are party detail's **Post a visit** and **New follow-up**. See `docs/FARM_DEALER_MOBILE.md#hub-layout`.
>
> September 29, 2026 Zone scoping (v2.3.0+92): Marketing lists, form zone pickers and dealer dropdowns narrow to the employee's zones. `AuthUserProfile.zoneIds` reads the HRM `user.zoneId` **jsonb array**; `ZoneScopeService` resolves those ids against Sales `GET /api/get-zone` (public, which supplies names and districts) and caches the result 24 h. `ZoneScope.matches` keeps a row on zone id, zone **name**, or a district of an assigned zone, so pre-tagging rows (`zone_id` NULL) stay visible. Multi-zone employees see the union; zones are joined **by name across systems, never by id**. No zones, or an unreachable master, renders unfiltered as before. See `docs/FARM_DEALER_MOBILE.md#zone-scoping`.
>
> August 18, 2026 Google Maps: Geo Tracking uses native Google Maps (`google_maps_flutter`) with Standard, Terrain, and Hybrid Satellite layers, live marker, accuracy circle, history pins, and the same zoom/recenter controls.
>
> August 25, 2026 Farm visit + dealer/market UX (v2.2.3+78): Farm flock metrics reordered; total feed kg auto-calculated; dealer/market product amount auto-calculated (read-only). See `docs/FARM_DEALER_MOBILE.md`.
>
> August 24, 2026 Farms, Dealers & Markets: hub and party master lists are **company-wide** (GET parties omits `employee_id`). Any authenticated employee can see farms/dealers/markets created by others. Visits/surveys/follow-ups remain employee-scoped. See `docs/FARM_DEALER_MOBILE.md`.
>
> August 24, 2026 searchable dropdown rewrite: `SearchableTextField` and `SearchableSelectField` no longer use `OverlayEntry`. Options render **inline** under the field with an `_open` flag independent of focus/`onTapOutside`, so taps select values and page scrolling no longer closes the list. A touch-slop-aware global pointer route collapses the list on a true outside **tap** while keeping it open during page **drags**. Farm/visit forms no longer use `ScrollViewKeyboardDismissBehavior.onDrag`.
>
> August 16, 2026 Vehicles: Services → Vehicles lists the full active fleet. Tap a vehicle for **Maintenance** or **Trips** (unfiltered by logged-in user). See `docs/VEHICLES_API.md`.
>
> August 15, 2026 Home Hours: today/weekly duration uses same-calendar-day wall-clock times (`workedHoursOnDay`). A leftover yesterday in-punch plus today’s out no longer adds 24 hours (e.g. 10:43–14:21 shows **3.6** not **27.6**). Merge prefers punches on the target day.
>
> August 15, 2026 face capture timing: Registration and check-in wait **2 seconds** for the user to position the camera, then require a **~1 s (5-frame)** hold before auto-capture. Missing Euler pose is not treated as looking straight. See `docs/MOBILE_EMPLOYEE_FEATURES.md`.
>
> August 15, 2026 chicks Zone: Post Booking → Chicks uses a searchable Zone dropdown from `GET /api/all-dealer-lists` `data.zoneList` and POSTs `cZoneId`. No numeric fallback. See `docs/SALES_AND_PAYMENTS_API_CONTRACT.md`.
>
> August 13, 2026 sales UX: Receive payment and Post booking screens match the sales web create pages (dropdowns, show/hide, ADD/SAVE queue, feed vs chicks layouts). POST mapping aligned with web/DB. See `docs/SALES_AND_PAYMENTS_API_CONTRACT.md`.
>
> August 12, 2026 OTA update: Forced over-the-air updates via GitHub ([ciphercall/rocket-launcher](https://github.com/ciphercall/rocket-launcher)). `UpdateGate` → `AppUpdateService` → manifest + Release APK download. Publish with `PUBLISH-OTA-UPDATE.cmd`. Full details: `docs/OTA_UPDATES.md`.

> August 20, 2026 Farm & Dealer (v2.2.3+59): Create forms collect the full Phase-1 marketing field set. ID fields are type-to-search (live markets/parties/visits; demo ERP masters). See `docs/FARM_DEALER_MOBILE.md`.

> August 22, 2026 Farm visit report (v2.2.3+60): Farm & Dealer hub Create / View all cards (no FABs). Farm records post the paper farm visit report; dealer records keep the stock/order visit form. See `docs/FARM_DEALER_MOBILE.md`.

> August 26, 2026 Face registration safety fix (v2.2.3+82): Face registration screen no longer deletes existing face data on initialization. Old face data is only deleted after successful new registration completion, preventing accidental data loss when users exit the registration screen. Home screen now shows correct face registration status immediately after registration.

> August 26, 2026 Attendance button visibility fix (v2.2.3+82): Improved attendance record validation in `AttendanceRequestRecord` model with defensive null checks for `requestedInTime` and `requestedOutTime` fields. Check-in/check-out buttons now render correctly even when backend dump recovery operations leave time fields in inconsistent states. Fixed null fallback in home screen to show Check In button when no attendance record exists for today.

> October 7, 2026 Farm/Dealer detail tabs + dealer-visit fix (v2.5.3-beta.1+9034): The farm and dealer detail pages (`PartyDetailScreen`) now hold their records in **two tabs** below **Post a visit** / **New follow-up** — the existing record list (**Visit reports** on farms, **Visits** on dealers) and a new **Follow-ups** tab for that party — under a pinned `TabBar` inside a `NestedScrollView`; each tab scrolls and pull-to-refreshes on its own. The dealer visit form's **Sector** picker is removed (it was the last screen still picking one) and its `client_uuid` is now a real UUID v4 — the previous `mkt-<hex>` id passed API validation and then failed the backend's Postgres `uuid` column insert, which surfaced as a server error on every dealer-visit save. A dealer's saved market is now carried into the visit even when it falls outside the officer's zone-scoped picker list. See `docs/FARM_DEALER_MOBILE.md`.

> October 7, 2026 Post booking without a sales account (v2.5.3-beta.1+9035): Posting a feed/chicks booking no longer requires a Sales account. The app sends `bookingPerson` (the Sales `users.id` / `sales_employees_flat.id`) only when it can resolve one, always sends `bookingPersonEmployeeId` (the HRM `employees.id`), and never blocks submission; the accounts backend resolves the Sales id from the employee id and stores both (`bookingPersonEmployeeId` is a new nullable column on `feed_bookings` / `chicks_bookings`). The old `GET /api/v2/get-my-info` fallback is removed — it authenticated the HRM token's `sub` (an HRM `users.id`) against the accounts `users` table and could resolve the wrong person. Sales Info's **Post booking** button is no longer hidden for employees absent from the sales-team list; that list now only gates the performance report. See `docs/SALES_AND_PAYMENTS_API_CONTRACT.md`.

> October 7, 2026 Uploaded photos across the marketing module (v2.5.3-beta.1+9036): Every record's own photos — farm/dealer/market posts, dealer visits, farm visit reports, follow-ups — now render wherever the record appears: **cover photos** on the hub grids, rounded **thumbnails** on party/market/visit/follow-up rows and the party-detail tab rows, and the **Photos** strip on every detail card (party and market pages gained theirs), all tap-to-zoom with a count badge when a record has more than one. The ZKTeco marketing **index** endpoints now inline the same `attachments[]` block the show endpoints return, so no per-row fetch is needed; `Market` and `Followup` learned to parse it. The **WebP upload mechanism is untouched** — photos are still compressed client-side (`ImageUploadService.convertAllToWebp`) and posted as `image[]` through `MarketingService.uploadAttachments` from all six form screens. See `docs/FARM_DEALER_MOBILE.md`.

> October 7, 2026 Voice-typing language popup fix (v2.5.3+109): Re-picking the language already in use now starts dictation like any other pick. The popup was a Material radio group dismissed from the group's `onChanged`, but tapping an already-selected radio reports `false` (`RawRadio._handleChanged` returns early on `false`), so the tap was a dead no-op and the dialog stayed open — users had to switch languages and toggle the mic twice. The popup is now a ticked pick-and-start list of `SimpleDialogOption`s (`lib/widgets/voice_input_field.dart`); the current language is bold with a check mark. Dictation, locale resolution and biasing phrases are unchanged.

> October 7, 2026 Photo serving + booking deploy fix (server-side, no app build): Marketing photos 404'd in the app and the web because the ZKTeco server had no `public/storage` symlink — the GitHub auto-updater's `rsync --delete` removes it on every apply and nothing re-creates it until the `api` container restarts. `GET /storage/marketing/{path}` (`routes/web.php`) now serves those files straight from the public disk (nginx stays the fast path whenever the symlink exists), the updater excludes `public/storage` and re-links on every apply, and the six web report pages (Farms, Dealers, Markets, Market/Dealer/Farm Visits) show a per-record **Photos** thumbnail that opens the uploads in an overlay. Separately, "Booking could not be created." is the accounts backend's swallowed 500 — the deployed code writes the new `bookingPersonEmployeeId` column, but the accounts DB is missing the migration; `php artisan migrate --force` on the accounts server is the fix (runbook in `docs/SALES_AND_PAYMENTS_API_CONTRACT.md`). No mobile code change and no OTA — phones on 2.5.3+109 already render the photos.

---

## Table of Contents

1. [Project Overview](#1-project-overview)
2. [Technology Stack](#2-technology-stack)
3. [Project Structure](#3-project-structure)
4. [App Architecture](#4-app-architecture)
5. [Navigation Flow](#5-navigation-flow)
6. [Screen-by-Screen Reference](#6-screen-by-screen-reference)
7. [Face Recognition System](#7-face-recognition-system)
8. [Security Features](#8-security-features)
9. [Widgets](#9-widgets)
10. [Data Layer](#10-data-layer)
11. [Theme & Styling](#11-theme--styling)
12. [Android Configuration](#12-android-configuration)
13. [Dependencies](#13-dependencies)
14. [Assets](#14-assets)
15. [Build & Deployment](#15-build--deployment)
16. [Known Limitations & Future Work](#16-known-limitations--future-work)
17. [File-by-File Reference](#17-file-by-file-reference)

---

## 1. Project Overview

| Field | Value |
|---|---|
| **App Name** | PPHL Attendance System |
| **Display Name (Android)** | PPHL Attendance |
| **Package / Application ID** | `com.pphl.employee_attendance` |
| **Organization** | PPHL (Peoples Poultry & Hatchery Ltd.) |
| **Platform** | Android (Flutter cross-platform, only Android targeted) |
| **Purpose** | Employee attendance tracking with on-device face recognition and GPS verification |
| **Version** | `X.Y.Z+N` via `build-dev-tunnel-apk.ps1` (`-UpdateLevel Build|Minor|Medium|Major`) |
| **Dart SDK** | ^3.11.0 |
| **Flutter Channel** | Stable (3.41.2) |
| **APK Size** | Split-per-ABI + R8: arm64 **44.1 MB**, armeabi-v7a **36.7 MB**, x86_64 **48.5 MB** (was ~110 MB fat) |

### What the App Does

1. Employee logs in with email/password via backend JWT auth.
2. Employee registers their face via **5-capture multi-angle registration** (straight, left, right, up, down) with **live camera angle detection** — the system only captures when the face matches the target angle (stored on-device).
3. To check in for attendance, the employee:
  - Opens the check-in screen which activates the **front camera live preview** inside a human face-shaped container.
  - Must first place the face correctly inside the guide (size + centering gate) before any challenge can progress.
  - Completes **dynamic randomized liveness challenges (up to 5)** from the check-in page: look straight, smile, blink, turn left, turn right.
  - A **clockwise progress animation** fills around the face-shaped container as each accepted challenge is passed. If identity is verified early, remaining steps are skipped and the ring completes with a **green tick**.
  - The app verifies face identity using a **strict core-template threshold (66%, quality-aware to 68%)** with weighted top-k scoring over registration templates.
  - Identity approval requires **core consistency across multiple registration templates** (at least 2 hits); adaptive templates are no longer auto-enrolled and never approve identity.
  - Verification uses **multi-attempt capture retry** (2 attempts during early checks, 3 attempts in final verification) and keeps the best confidence.
   - GPS location is captured and reverse-geocoded.
4. Dashboard shows attendance stats, weekly hours chart, and recent history.

---

## 2. Technology Stack

| Layer | Technology |
|---|---|
| **Framework** | Flutter 3.41.2 (Dart 3.11) |
| **Face Detection** | Google ML Kit Face Detection (`google_mlkit_face_detection: ^0.13.2`) — on-device, with landmarks + classification |
| **Face Embedding** | **GhostFaceNet W1.3 S2 ArcFace** via TensorFlow Lite (`tflite_flutter: ^0.12.1`) — 112×112 input, **512-dim** L2-normalized output. MIT-licensed, converted from the official Keras `.h5`; the engine reads the sizes from the model tensors, so `_modelAsset` is the only thing to change to swap models |
| **Image Processing** | `image: ^4.8.0` — crop, resize, grayscale, Laplacian sharpness |
| **Camera** | `camera: ^0.11.1` — live camera preview for face scanning & registration |
| **Camera (legacy)** | `image_picker: ^1.2.1` — native camera UI (still available for fallback) |
| **GPS** | `geolocator: ^14.0.2` + `geocoding: ^4.0.0` — high accuracy + reverse geocode |
| **Permissions** | `permission_handler: ^12.0.1` — camera, location |
| **Device Identity** | `android_id: ^0.4.0` — stable Android device identifier for backend registry dedupe |
| **Local Storage** | `shared_preferences: ^2.5.4` — face embeddings, registration metadata |
| **UI/Animation** | `animate_do`, `google_fonts` (Poppins), `fl_chart`, `shimmer`, `percent_indicator`, `cached_network_image` |
| **Minimum Android SDK** | API 26 (Android 8.0) — required by `tflite_flutter` |
| **Target SDK** | Flutter default (latest) |
| **Build System** | Gradle (Kotlin DSL), Flutter Gradle Plugin |

---

## 3. Project Structure

```
employee_attendance/
├── android/
│   └── app/
│       ├── build.gradle.kts          # Android build config (minSdk=26, appId=com.pphl.employee_attendance)
│       └── src/main/
│           └── AndroidManifest.xml   # Permissions: CAMERA, FINE_LOCATION, COARSE_LOCATION, INTERNET
├── assets/
│   └── models/
│       └── mobilefacenet.tflite      # MobileFaceNet model (~5.2 MB)
├── lib/
│   ├── main.dart                     # App entry point
│   ├── config/
│   │   └── theme.dart                # AppColors, AppTheme (Material 3, Poppins font)
│   ├── data/
│   │   └── dummy_data.dart           # Static dummy data for all screens
│   ├── screens/
│   │   ├── login_screen.dart         # Login UI (real backend auth)
│   │   ├── main_shell.dart           # Bottom nav shell (5 tabs)
│   │   ├── home_screen.dart          # Dashboard with stats, clock-in card, chart
│   │   ├── check_in_screen.dart      # Live camera check-in with full-preview rounded frame + challenges
│   │   ├── face_registration_screen.dart  # 5-angle live camera face registration with shared FaceCaptureStage
│   │   ├── attendance_history_screen.dart # History list with filters
│   │   ├── notifications_screen.dart     # Notification list
│   │   └── profile_screen.dart           # Profile, settings, face registration shortcut
│   ├── services/
│   │   ├── auth_service.dart             # Backend auth API + token/session persistence
│   │   └── face_recognition_service.dart # Core ML service with angle detection (~1050 lines)
│   ├── utils/
│   │   ├── camera_input_image.dart
│   │   └── face_guide_placement.dart  # Cover-map face box onto rounded frame; fill/center gate
│   └── widgets/
│       ├── face_capture_stage.dart    # Shared full-preview centered frame, coaching chip, progress stroke
│       ├── face_oval_guide.dart       # Legacy oval overlay (unused by current capture screens)
│       ├── stat_card.dart             # Dashboard stat card
│       └── attendance_tile.dart       # Attendance record row
├── pubspec.yaml                       # Dependencies & assets
├── analysis_options.yaml
└── test/
```

---

## 4. App Architecture

### Pattern
The app uses a **simple stateful widget architecture** without a state management library. Each screen manages its own state via `StatefulWidget` + `setState()`. The face recognition service is a **singleton** accessed directly.

### Key Architectural Decisions
- **Backend-synced templates** — Face embeddings live in-memory after login/profile hydrate from `face_registration_android`. Invalid (not 192 finite dims) templates are treated as unregistered.
- **Singleton service** — `FaceRecognitionService` uses `factory` + `_internal()` pattern for a single instance across the app.
- **On-device ML** — No network calls for face matching. ML Kit + TFLite run entirely on-device; templates are uploaded/fetched over JWT.
- **Camera via camera package** — Uses the Flutter `camera` package for live camera preview directly within the app. Registration and check-in share `FaceCaptureStage` (full preview, one centered dimmed rounded frame, coaching). Auto-capture is gated by size, centering, and hold.

### Guard chain (`main.dart`)

Two guards sit above the Navigator, mounted from `MaterialApp.builder`:

```
ConnectivityGuard (outermost — offline blur + frozen input)
  └─ LocationGuard (location check on start and resume)
        └─ Navigator (every screen, including pushed routes)
```

- **`ConnectivityGuard` is outermost** so the offline state covers everything the app can show — login, the update screen, the location sheet, and every pushed route. While offline it renders the app under a 55% scrim inside an `IgnorePointer` with a `PopScope(canPop: false)`, so no tap, drag, text-field focus or Android back press reaches it.
- **The child widget instance is passed through unchanged**, so the screen under the overlay keeps its scroll position, typed form input and route stack; recovery removes the overlay without reloading anything.
- **`LocationGuard` stays inside it and above the Navigator**, unchanged — its check still covers every screen.
- Sampling for the guard runs in the foreground only: started on `resumed`, stopped on `paused` / `inactive` / `detached`.

### Data Flow

```
User → Login (dummy) → MainShell → [Home | Attendance | Notifications | Profile | Services]
                                      │                                    │
                                      ▼                                    ▼
                                 CheckInScreen                   FaceRegistrationScreen
                                      │                                    │
                                      ▼                                    ▼
                             FaceRecognitionService ◄──────────────────────┘
                               ├── ML Kit FaceDetector
                               ├── TFLite MobileFaceNet
                               ├── Liveness (smile + sharpness)
                               ├── Front-camera validation
                               ├── Same-person validation
                               └── In-memory templates (hydrated from HRM `face_registration`)
```

---

## 5. Navigation Flow

```
AttendEaseApp
  └─ LocationGuard (above the Navigator — location check on start and resume)
        └─ UpdateGate (GitHub OTA manifest check, non-blocking)
              ├─(update required)→ AppUpdateScreen (blocking download + install)
              └─ AppBootstrap  (rendered immediately, before the manifest lands)
                    ├─ PermissionsGateScreen
                    ├─ ServerBootstrapScreen
                    ├─ LoginScreen
                    └─ MainShell (IndexedStack with bottom nav)
                        ├── Tab 0: HomeScreen
                        │     └─(Clock-In Card)→ CheckInScreen → (pop on success)
                        ├── Tab 1: AttendanceHistoryScreen
                        ├── Tab 2: NotificationsScreen
                        ├── Tab 3: ProfileScreen
                        │     ├─(Register Face)→ FaceRegistrationScreen
                        │     └─(Sign Out)→ LoginScreen (pushAndRemoveUntil)
                        └── Tab 4: EmployeeServicesHubScreen (Services)
                              ├─ AttendanceReportScreen
                              ├─ LeaveHubScreen (balance cards + leave report)
                              ├─ PaymentHubScreen (dealer auth-wise report + receive)
                              ├─ HrBenefitsHubScreen (payslips, loans, PF, mess, compensation)
                              │   ├─ PayslipListScreen / PayslipDetailScreen
                              │   ├─ LoanListScreen / LoanDetailScreen
                              │   ├─ PostPaymentScreen / PaymentReportScreen
                              │   └─ ProvidentFundScreen / MessDepositScreen / CompensationScreen
                              ├─ SalesInfoScreen (overview + own postings)
                              │   └─ PostBookingScreen (feed / chicks)
                              │       (PostSaleScreen, egg / fertilizer / liveBird / cullBird — entry temporarily disabled; screen kept dormant)
                              └─ GeoTrackingScreen
```

- **LocationGuard** sits above the Navigator, so the check covers every screen
  including ones pushed later. If location cannot be captured it replaces the
  app with `LocationRequiredSheet`, which cannot be dismissed: the only exits are
  fixing the setting and retrying, or signing out. Signed-out users are never
  gated — see [5.2](#52-location-gate).
- **UpdateGate** no longer blocks the first frame on the manifest fetch. It
  renders `AppBootstrap` straight away and only swaps in `AppUpdateScreen` if a
  newer build actually turns up; a failed check is logged and ignored, because
  the app works fine offline.
- **MainShell** uses `IndexedStack` to keep all 5 tab screens alive.
- **CheckInScreen** is pushed as a `MaterialPageRoute` from HomeScreen and pops after success.
- **FaceRegistrationScreen** is pushed from ProfileScreen's "Quick Actions → Register Face" card.

### 5.1 OTA update gate (v2.2.3+)

See **[OTA_UPDATES.md](OTA_UPDATES.md)** for the full publisher and troubleshooting guide.

| Component | Role |
|-----------|------|
| `UpdateGate` | Cold-start wrapper; renders the app immediately, shows the update screen only when a newer version exists |
| `AppUpdateService` | Fetches manifest, compares `version_code`, downloads APK |
| `AppUpdateScreen` | Forced update UI with download progress |
| `ApkInstallerChannel` (Kotlin) | ABI detection + install intent |
| `PackageReplacedReceiver` | Relaunch after successful replace |

Manifest URL baked at build time from `rocket launcher/config/github.env` → `UPDATE_MANIFEST_URL` dart-define.

### 5.2 Location gate

Attendance is recorded with a location stamp, so the app refuses to be used when
it cannot capture one. The check is deliberately separate from the first-launch
`PermissionsGateScreen`: that screen asks for the OS *permission* once, but a
user can grant it and then switch the device's location service off afterwards.
Before this gate existed that combination was invisible — `GeoTrackingService`
silently skipped its pings and the punch only failed at the moment the employee
was trying to clock in.

| Component | Role |
|-----------|------|
| `LocationGateService` (`lib/services/location_gate_service.dart`) | Reports whether location is capturable, and why not |
| `LocationRequiredSheet` (`lib/widgets/location_required_sheet.dart`) | Blocking, non-dismissible screen naming the problem and its fix |
| `LocationGuard` (`lib/widgets/location_guard.dart`) | Runs the check on start and on every resume; swaps in the sheet when blocked |

Behaviour worth knowing:

- **Service off and permission denied are different states.** They live in
  different places in Android Settings, so the sheet names the specific one and
  opens the matching screen rather than a generic "app settings".
- **Re-checked on every resume**, because location can be switched off from the
  app switcher mid-session. A session that starts with location on can end up
  without it.
- **Signed-out users are never gated.** There is no punch to record yet, and
  gating the login screen would strand someone who needs to switch accounts on a
  device with location off.
- **Fails open.** If the platform call itself throws, the app continues. The
  punch path still refuses to record without a fix, and a gate that cannot
  explain itself would be worse than no gate.
- **Both location permissions are checked** — `locationWhenInUse` *and*
  `locationAlways`. A user who revoked background access but kept foreground
  access would otherwise pass the gate and then silently stop producing
  background pings.

---

## 6. Screen-by-Screen Reference

### 6.1 LoginScreen (`login_screen.dart`)

| Aspect | Detail |
|---|---|
| **State** | `StatefulWidget` |
| **Auth** | Real backend auth via `POST /api/v1/a/login` |
| **Flow** | Backend-authenticated sign-in → `pushReplacement` to `MainShell` |
| **Background work** | Endpoint config refresh and profile hydration run unawaited, after navigation |
| **UI** | Dark gradient background (`AppColors.darkGradient`), animated PPHL GIF logo from `peoplespoultry.com`, login card with email/password fields, remember me checkbox |
| **Remember me** | When checked, the last email **and password** are stored (`auth_email` / `auth_password`) and prefilled on the next open. Unchecking clears both and stops prefilling. Signing out keeps them only while remember-me is on. |
| **Biometric login** | Under the password form (build 9038): a **Fingerprint** button when this device holds a credential and `biometric_login_fingerprint` is on, and a **Face** button when `biometric_login_face` is on. Both show a spinner, offer **Cancel**, and report every failure as a snackbar — they never throw. Before a biometric sign-in is offered at all the flag must have been switched on in Profile → Biometrics. See `docs/BIOMETRIC_AUTH.md`. |
| **Logo URL** | `https://peoplespoultry.com/assets/front/img/1730297252134723053.gif` |

Biometric sign-in runs through `BiometricLoginService`: fingerprint does
challenge → Keystore signature → `POST /api/v1/mobile/biometric-login`; face
captures up to 3 front-camera frames, verifies them with
`FaceRecognitionService.verifyFace` (the check-in thresholds), then posts
`/api/v1/refresh` with the encrypted token. Both end in
`AuthService.applyBiometricSession`, which stores the token and performs the same
hydration a password login does.

A successful login navigates as soon as the token is stored. The profile fetch
that used to sit between the two — a 45s-timeout `get-my-info` — no longer
blocks it: nothing on the dashboard needs it to be present, and `HomeScreen`
loads the profile itself.

### 6.2 MainShell (`main_shell.dart`)

| Aspect | Detail |
|---|---|
| **State** | `StatefulWidget` |
| **Tabs** | Home, Attendance, Alerts, Profile, Services |
| **Nav Bar** | Custom `Row` of `GestureDetector` items with animated containers, rounded corners on the bar itself |
| **Screen Stack** | `IndexedStack` — all screens stay alive |
| **Services tab** | `EmployeeServicesHubScreen(showAsTabRoot: true)` — hub for Attendance Report, Leave, Payments, Sales Info, Vehicles (fleet → Maintenance / Trips), Farm & Dealer (Create / View all cards; farm visit report), Geo Tracking |
| **Resume** | Refreshes ZKTeco `app-config` via `EndpointConfigService.refreshConfig()` |

### 6.3 HomeScreen (`home_screen.dart`)

| Aspect | Detail |
|---|---|
| **State** | `StatefulWidget` (tracks `_isClockedIn`, check-in/out/hours, summary KPIs, weekly hours) |
| **Load order** | Profile first (it yields the employee id), then the attendance list and month summary **concurrently** |
| **Resume** | Same sequence, throttled to at most once per 30s; pull-to-refresh bypasses the throttle |
| **Header** | Gradient card with live backend avatar letters, employee name, designation/employee ID, greeting (dynamic AM/PM), today's check-in/out/hours |
| **Quick Stats** | 4 `StatCard` widgets: Present / Absent / Holiday / Leave from the shared day classifier — HRM single-employee daily `rows` (`attendanceType`), the holiday calendar, the employee's approved leave, punch days and weekends — loaded through `AttendanceStatsService` |
| **Clock-In Card** | Today-only; one punch button at a time (Check In **or** Check Out); day-complete hides both buttons → `CheckInScreen` |
| **Face warning** | If templates are missing or corrupt, a warning card plus Check In/Out routes to `FaceRegistrationScreen` |
| **Weekly Chart** | `BarChart` from punch records (open shifts use `now` as end) |
| **Recent Attendance** | List of top 5 `AttendanceTile` widgets from live requests |

The punch list and the month summary are independent requests — both only need
the employee id — so they overlap. Two things follow, and both are load-bearing:

- The summary's request starts immediately, but the *decision* about whether to
  trust it reads `_requestedRecords`. That await has to come before the
  comparison, or the response is judged against the previous refresh's rows (or
  an empty list on first load) and the KPI cards show zero.
- The resume throttle exists because returning from the camera, the face
  registration screen or a Settings trip all fire `resumed`, and each one
  previously kicked off four attendance requests across two backends.

### 6.4 CheckInScreen (`check_in_screen.dart`, ~1260 lines)

| Aspect | Detail |
|---|---|
| **State** | `StatefulWidget` with `TickerProviderStateMixin` |
| **Props** | `VoidCallback onCheckIn` — called on success |
| **Layout** | Fixed top (full-preview rounded frame + progress), scrollable middle (challenge status, verification/GPS cards), fixed bottom (action button) |
| **Camera** | Live front-camera preview using `camera` package via `FaceCaptureStage` (full frame, dimmed rounded square — not clipped) |
| **Overlay** | Everything outside the guide is dimmed (`faceGuideDimAlpha` 0.20) and tinted with the guide's state colour (`faceGuideTintAlpha` 0.16); the guide square itself is never filled |
| **Language** | All copy comes from `FaceCaptureStrings` (`AppSettingsService` picks English or Bangla). The toggle lives in Profile → Settings; registration stays English |
| **Window** | A check-in is refused once 15 minutes have passed since the shift start (`CheckInWindow`, twin of the server guard); re-checked in `_submitPunch` so an idle screen cannot post a late punch. Check-out is not gated |
| **Flow** | Face-placement-gated dynamic challenge flow. See [Check-In Flow](#check-in-flow) below |
| **`method` (9038)** | `BiometricMethod method` (default `face`). With `fingerprint` the camera preview and liveness list are replaced by a fingerprint stage: challenge (`purpose: "punch"`) → `BiometricPrompt` signature → `POST /api/v1/mobile/biometric-punch-authorization` → the same optimistic punch + background submit, now with `biometric_method: "fingerprint"` and `biometric_authorization_id`. The face path is untouched and sends `biometric_method: "face"`. |

#### Check-In Flow

| Phase | What Happens |
|---|---|
| **Initializing** | Camera + FaceRecognitionService initialization, verify face is registered |
| **Scanning** | Live camera preview with `startImageStream` (~4–5 FPS, drop-if-busy). Placement must **fill the centered rounded frame** (mapped face height ≥ 70% of the guide) plus ≥ 16% of the image (not > 55% live) and stay centered (±20%). Missing frame size fails closed. Coaching chip shows Move closer / Move back / Center. Smile and blink require a straight pose. |
| **Verifying** | Early verification starts only after at least **2** challenges are passed (up to 2 captures). If a match is found, remaining steps are skipped; otherwise scanning continues. If all challenges are consumed, a final verification runs with up to 3 captures and best-confidence selection. |
| **GPS** | Face verified → capture GPS coordinates via `Geolocator` (high accuracy, 15s timeout) → reverse geocode address |
| **Success** | All steps complete → "Done ✓" button pops the screen and calls `onCheckIn` callback |
| **Error** | Any failure → error card + Retry; missing face data → **Register face** |

#### Liveness Challenges (up to 5, randomized order)

| Challenge | Detection Method | Criteria |
|---|---|---|
| **Look Straight** | `isTargetAngle(face, FaceAngle.straight)` | Non-null yaw/pitch, \|yaw\| < 14° AND \|pitch\| < 14°, held for 5 frames (~1 s). First challenge waits 2 s for positioning. |
| **Smile** | `isSmiling(face)` | `smilingProbability ≥ 55%` for **3 consecutive** frames |
| **Blink** | State machine: eyes open → eyes closed → eyes open | `leftEyeOpenProbability` + `rightEyeOpenProbability` thresholds |
| **Turn Left** | `isTargetAngle(face, FaceAngle.left)` | yaw in [15°, 55°], held for 5 frames (~1 s) |
| **Turn Right** | `isTargetAngle(face, FaceAngle.right)` | yaw in [-55°, -15°], held for 5 frames (~1 s) |

#### Face-Path Progress Animation

- `FaceGuidePainter` draws a clockwise progress stroke on the **same** centered rounded frame used for the dim cutout and L-corners
- The region outside that frame is dimmed and then tinted with the current guide colour (idle `white54`, `warning` orange, `primary` teal, `success` green) at very low alpha, so placement state is visible across the whole preview without touching the face window
- Progress fills in 20% increments for each accepted challenge and can jump to completion on early verification
- There is no separate faint track; progress color is `AppColors.primary` (blue) → `AppColors.success` (green) when complete
- On 100%: `ScaleTransition` with `Curves.elasticOut` shows a green circle with checkmark icon
- Stroke width matches the visible frame (about 2.6–3.2px) with rounded caps/joins

### 6.5 FaceRegistrationScreen (`face_registration_screen.dart`, ~1000 lines)

| Aspect | Detail |
|---|---|
| **State** | `StatefulWidget` with `TickerProviderStateMixin` |
| **Camera** | Live front-camera preview using `camera` package in normal non-mirrored orientation, with a centered rounded frame and progress stroke |
| **Flow** | Delete old registration → **2 s positioning window** → Auto-detect angle 1 (straight) with ~1 s hold → Auto-capture → Angle 2 (left) → ... → Angle 5 (down) → Done |
| **Angle Detection** | Live `startImageStream` (~4–5 FPS, Android NV21) → 2 s first-open positioning (0.6 s after each capture) → frame-fill gate (Cover-mapped box + front-mirror X) then size/center (±20%) → `isTargetAngle(face, targetAngle)` (straight requires non-null Euler). Strict quality only on final `takePicture()` capture. Target angle held for **5 frames (~1 s)**, then camera-idle wait before JPEG. Preview uses `ResolutionPreset.medium`. |
| **5 Angles** | Straight (\|yaw\|<14, \|pitch\|<14), Left (yaw 15–55°), Right (yaw -55– -15°), Up (pitch 9–45°), Down (pitch -70– -6°) |
| **Same-Person** | Each new embedding checked against all previous captures via cosine similarity ≥ 65% |
| **Language** | Copy comes from the same `FaceCaptureStrings` as check-in, so the profile toggle switches this screen too (angle names/instructions, status lines, different-person dialog, progress and tips) |
| **Quality** | Every step is pre-validated in live analysis (`checkFrontCamera` placement + `checkFaceQuality`) before angle hold/capture. Capture-time validation still runs via `registerFaceCapture()` pipeline. |
| **UI** | Step indicator dots (5), camera preview with one centered rounded frame (`FaceGuidePainter`), clockwise progress on that same path, angle icon + instruction overlay, capture flash animation, completion overlay with green checkmark, progress list card, tips card, done button |

### 6.6 AttendanceHistoryScreen (`attendance_history_screen.dart`, 349 lines)

| Aspect | Detail |
|---|---|
| **State** | `StatefulWidget` with `_selectedFilter` (All/Present/Absent/Late/Leave) |
| **Header** | Gradient card with `CircularPercentIndicator` (81.8%), month label |
| **Summary** | Working Days / Present / Late / Absent / Leave counts |
| **Filters** | Chip row that filters `DummyData.recentAttendance` |
| **Records** | Filtered list of `AttendanceTile` widgets |

### 6.7 NotificationsScreen (`notifications_screen.dart`, 307 lines)

| Aspect | Detail |
|---|---|
| **State** | `StatelessWidget` |
| **Sections** | Honest empty state until a notifications API exists |
| **UI** | Each notification tile has icon mapping (alarm→warning, check_circle→success, etc.) and read/unread state |

### 6.8 ProfileScreen (`profile_screen.dart`, 472 lines)

| Aspect | Detail |
|---|---|
| **State** | `StatefulWidget` |
| **Sections** | Header (avatar, name, designation, employee ID), Personal Info card, Quick Actions (Leave Request, View Reports, **Register Face**, My QR Code), Settings (Notifications, Location, Dark Mode, **Face capture in Bangla** switch, Password, Help, About), **Biometrics** card, Sign Out |
| **Biometrics card (9038)** | Four switches — *Fingerprint login*, *Face login*, *Fingerprint check-in*, *Face check-in* — plus **Enroll fingerprint** / **Remove fingerprint**. Each switch is disabled with the reason in its subtitle when its prerequisite is missing (no credential → "Enroll your fingerprint first"; no face template → "Register your face first"). Saves go through `BiometricPreferencesService` (optimistic, rolled back and reported if the server refuses). Removing asks for confirmation, deletes the credential and the Keystore key. Face login also stores/clears the encrypted token face sign-in refreshes from. |
| **Face capture language** | The Language row is a real toggle backed by `AppSettingsService` (`SharedPreferences` key `face_capture_bangla`); it switches the check-in/check-out capture screen's copy to Bangla on the next capture |
| **About** | Trailing label from `PackageInfo` as `v{version}+{buildNumber}` (not hardcoded) |
| **Face Reg** | "Register Face" quick action card navigates to `FaceRegistrationScreen` |
| **Sign Out** | `pushAndRemoveUntil` → `LoginScreen` |

---

## 7. Face Recognition System

### 7.1 Overview

The face recognition pipeline is implemented entirely on-device in `FaceRecognitionService` (singleton, ~1050 lines). It combines Google ML Kit for face detection/analysis and MobileFaceNet (TFLite) for face embedding generation.

### 7.2 FaceRecognitionService API

#### Constants

| Constant | Value | Purpose |
|---|---|---|
| `_modelAsset` | `assets/models/mobilefacenet.tflite` | The **single place to swap the recogniser** — any TFLite face-embedding model works |
| `_inputSize` | from model tensor | Read from the loaded model's input tensor (112 today); the landmark alignment assumes 112 and is skipped for any other size |
| `embeddingSize` | from model tensor | Read from the loaded model's output tensor (192 today; 512 for GhostFaceNet/ArcFace). Templates are validated structurally, and a probe/template width mismatch at verify asks the officer to re-register instead of crashing |
| `_matchThreshold` | 0.66 | Base minimum cosine similarity for **core** identity match (quality-aware to 0.68 for lower quality) |
| `_strongMatchThreshold` | 0.78 | Strong **core-template** similarity with consistency requirement |
| `_requiredCoreHits` | 2 | Minimum number of enrolled templates that must clear the consistency bar |
| `_samePersonThreshold` | 0.70 | Minimum cosine similarity between a registration capture and the **running average** of the captures already taken (raised from 0.65) |
| `templateVersion` | 3 | Embedding-pipeline version — 3 = 5-point landmark alignment (2 = padded bounding-box crop). A stored template from an older pipeline is discarded so the officer re-enrols once |
| `_smileThreshold` | 0.55 | Minimum `smilingProbability` from ML Kit for smile liveness |
| `minAcceptableFaceRatio` | 0.16 | Hard-reject floor for live **and** still face-area-to-image-area (16%) |
| `minPreferredFaceRatio` | 0.20 | Below this, `checkFaceQuality` applies a score penalty; hard reject is `minAcceptableFaceRatio` (0.16) |
| `maxLiveFaceRatio` | 0.55 | Live too-close ceiling so cropped faces cannot auto-capture |
| `liveCenterTolerance` | 0.20 | Live face-center vs full frame |
| `_minSharpnessScore` | 15.0 | Minimum Laplacian variance for sharpness/screen detection |
| `registrationCaptures` | 5 | Number of photos taken during multi-capture registration |
| `registrationAngles` | [straight, left, right, up, down] | Ordered list of target angles for registration |

#### Face template storage

Templates are **not** stored in SharedPreferences. They are:

- Generated on-device (192-dim L2-normalized embeddings)
- Uploaded to HRM `face_registration_android`
- Hydrated into `FaceRecognitionService` memory on login / profile fetch
- Treated as unregistered if missing, wrong length, or non-finite (`clearRegistrationMemory()`)

Home, Check-in, and Profile prompt: “Your face data is missing or unreadable. Please register your face again.”

#### Public Methods

| Method | Signature | Description |
|---|---|---|
| `initialize()` | `Future<void>` | Loads TFLite model + creates ML Kit FaceDetector |
| `detectFaces(File)` | `Future<List<Face>>` | Raw ML Kit face detection |
| `checkLiveness(File, {bool requireSmile})` | `Future<LivenessResult>` | Full liveness analysis (multi-face, smile, eyes, face size, sharpness) |
| `checkFrontCamera(Face, int, int, {bool requireCentering = true, double centerTolerance = 0.3, FaceCaptureStrings strings = FaceCaptureStrings.english})` | `FrontCameraCheckResult` | Validates front-camera selfie via face size, and optionally centering |
| `detectFaceAngle(Face)` | `FaceAngle` | Detect current face angle from ML Kit euler angles |
| `isTargetAngle(Face, FaceAngle)` | `bool` | Check if face matches a target angle with tolerance |
| `isSmiling(Face)` | `bool` | Check if smilingProbability ≥ 55% |
| `areEyesClosed(Face)` | `bool` | Check if both eyes are closed (probability < 0.3) |
| `areEyesOpen(Face)` | `bool` | Check if both eyes are open (probability > 0.5, with angled-capture quality check tolerance handled in `checkFaceQuality`) |
| `detectFacesFromInputImage(InputImage)` | `Future<List<Face>>` | Detect faces from InputImage (for live camera frames) |
| `angleDisplayName(FaceAngle, {FaceCaptureStrings strings = FaceCaptureStrings.english})` | `String` (static) | Human-readable angle name |
| `angleInstruction(FaceAngle, {FaceCaptureStrings strings = FaceCaptureStrings.english})` | `String` (static) | Instruction text for registration |
| `challengeInstruction(ChallengeType, {FaceCaptureStrings strings = FaceCaptureStrings.english})` | `String` (static) | Instruction text for check-in challenges |
| `isSamePerson(List<double>, List<List<double>>)` | `bool` | Compares new embedding against all existing embeddings |
| `checkFaceQuality(Face, int, int, {skipRotationCheck})` | `FaceQualityResult` | Face size, rotation (yaw/pitch/roll), centering, eye-open checks. `skipRotationCheck` skips yaw/pitch/roll penalties (used for angled registration captures). |
| `generateEmbedding(File, {checkQuality, checkLivenessSmile, checkFrontCam, requireFrontCamCentering, skipRotationCheck})` | `Future<EmbeddingResult>` | Full pipeline: detect → validate quality → validate front camera → check sharpness → check smile → crop → robust variant embeddings (original, flipped, grayscale, grayscale+flipped) → averaged embedding → L2 normalize. `requireFrontCamCentering` controls centering strictness; `skipRotationCheck` passed through to quality check. |
| `registerFaceCapture(File, {int captureNumber, FaceAngle? targetAngle})` | `Future<FaceRegistrationResult>` | Single capture in a multi-capture registration flow. `targetAngle` enables `skipRotationCheck` for non-straight angles. |
| `registerFace(File)` | `Future<FaceRegistrationResult>` | Legacy single-photo registration |
| `verifyFace(File, {bool requireSmile})` | `Future<FaceVerificationResult>` | Full verification: generate robust embedding with all checks → compare against stored average + registration captures (core templates) → weighted top-k + core-hit consistency decision (quality-aware threshold) → evaluate adaptive templates as supporting signals only → auto-enroll adaptive template only on high-confidence core matches |
| `isFaceRegistered()` | `Future<bool>` | True only when a 192-dim finite average embedding is in memory |
| `getRegistrationTime()` | `Future<String?>` | Get stored registration timestamp |
| `getRegistrationCaptureCount()` | `Future<int>` | Get number of captures used |
| `deleteRegisteredFace()` | `Future<void>` | Remove all stored face data |
| `dispose()` | `void` | Close detector + interpreter |

#### Result Classes

| Class | Fields | Purpose |
|---|---|---|
| `LivenessResult` | `isLive`, `issues` (list), `smileProbability`, `sharpnessScore` | Full liveness check result |
| `FrontCameraCheckResult` | `isFrontCamera`, `faceRatio`, `issue` | Front camera validation result |
| `FaceQualityResult` | `score` (0–100), `issues` (list), `isAcceptable`, `faceRatio`, `yaw`, `pitch` | Face quality assessment |
| `EmbeddingResult` | `embedding` (192-dim or null), `quality`, `error` | Embedding generation result |
| `FaceRegistrationResult` | `success`, `message`, `quality`, `captureNumber`, `totalCaptures`, `isPartial`, `isDifferentPerson` | Registration capture result |
| `FaceVerificationResult` | `isMatch`, `confidence` (0–100), `message`, `quality` | Verification result |

### 7.3 Processing Pipeline

#### Registration Pipeline (per capture, 5 angles)

```
Live Camera Preview (front, non-mirrored, startImageStream ~4–5 FPS)
  → 2 s positioning window on first open (0.6 s settle after each capture)
  → ML Kit Face Detection — live: fast mode, minFaceSize 0.12; final still: accurate mode, minFaceSize 0.15
    → Placement Gate: face must be centered and correctly sized in guide (orientation-aware width/height fallback)
    → Angle Detection: isTargetAngle(face, targetAngle); straight requires non-null yaw and pitch
    → Must hold target angle for 5 frames (~1 s)
    → Camera-idle wait, then auto-capture JPEG
    → Reject if 0 faces or >1 face
    → Front Camera Validation (face ratio ≥ 16%; live too-close > 55% rejected; centering required for every registration capture, slightly looser for non-straight)
    → Face Quality Check (size, centering, eyes open; rotation checks SKIPPED for non-straight angles; under 10% face area is not acceptable)
    → Sharpness Check (Laplacian variance ≥ 15.0 on face region)
    → Same-Person Check (cosine similarity ≥ 65% against all previous captures)
    → Crop face (40% padding, make square)
    → Generate 4 embedding variants (original, mirrored, grayscale, grayscale+mirrored)
    → Average variant embeddings
    → L2 normalization
    → Keep in memory; on final capture upload to HRM `face_registration_android`
    → If final capture (5th): compute averaged embedding, store alongside individuals, clear adaptive templates
```

#### Verification Pipeline (check-in with live challenges)

```
Live Camera Preview (front, full frame with one centered dimmed rounded frame)
  → Live stream frame analysis (~4–5 FPS; fast detector for guidance)
  → 2 s positioning window on first open (0.6 s settle after each challenge / stream restart)
  → Placement Gate: missing frame size fails closed; mapped face must fill the frame (≥ 70% frame height) and ≥ 16% of the image (not > 55% live), centered (±20%)
  → Randomized Liveness Challenges (dynamic, up to 5):
    1. Look Straight — isTargetAngle(straight), non-null Euler, hold 5 frames (~1 s)
    2. Smile — requires straight pose, then smilingProbability ≥ 55% for 3 consecutive frames
    3. Blink — requires straight pose, then state machine: eyes open → closed → open
    4. Turn Left — isTargetAngle(left), hold 5 frames
    5. Turn Right — isTargetAngle(right), hold 5 frames
  → Clockwise progress stroke fills the same centered frame as accepted steps complete
  → After at least 2 completed challenges: early `verifyFace()` attempt (up to 2 image captures)
    → If matched: skip remaining challenges, show completion tick, continue to GPS
    → If not matched: continue with next challenge
  → If all challenges are used without early match: final verification (up to 3 image captures)
  → Full embedding pipeline:
    → ML Kit Face Detection
    → Reject if 0 faces or >1 face
    → Front Camera Validation
    → Face Quality Check
    → Sharpness Check (Laplacian variance)
    → 5-point landmark alignment onto the canonical template (falls back to a padded crop when landmarks are missing) → variant embeddings (normal/flipped/grayscale) → averaged embedding
    → Compare against in-memory average + registration embeddings (core)
    → Weighted top-k aggregate on core templates (top1 60%, top2 25%, top3 15%)
    → Require core consistency (≥2 core hits) plus quality-aware threshold (66% / 68%)
    → Evaluate adaptive-template similarity only as supporting signal (not approval source)
    → No adaptive auto-enrolment (removed — it let a shared account accumulate other people's faces)
  → GPS capture (high accuracy, 15s timeout)
  → Reverse geocode
  → Success
```

### 7.4 Enums

#### FaceAngle
| Value | Detection Criteria |
|---|---|
| `straight` | \|yaw\| < 14° AND \|pitch\| < 14° |
| `left` | yaw ∈ [15°, 55°] |
| `right` | yaw ∈ [-55°, -15°] |
| `up` | pitch ∈ [9°, 45°] |
| `down` | pitch ∈ [-70°, -6°] |
| `unknown` | Does not match any of the above |

#### ChallengeType
| Value | Instruction |
|---|---|
| `lookStraight` | "Look straight at the camera" |
| `smile` | "Smile! 😄" |
| `blink` | "Blink your eyes" |
| `turnLeft` | "Turn your face slightly left" |
| `turnRight` | "Turn your face slightly right" |

### 7.5 Embedding Math

- **Cosine Similarity**: `dot(a, b)` where `a` and `b` are L2-normalized (so cosine similarity = dot product). Clamped to [-1, 1].
- **L2 Normalization**: `v[i] / sqrt(sum(v[j]²))` — ensures unit-length vectors.
- **Averaging Embeddings**: Element-wise mean of N embeddings, then L2-normalize the result.
- **Thresholds**: 66% base core match (quality-aware to 68%), 78% strong core-match override (with consistency), ≥2 core-template hits, 70% for same-person registration validation (0.58 for extreme poses). Adaptive auto-enrolment was removed — it let a shared account accumulate other people's faces.
- **Alignment (templateVersion 3)**: every embedding is now built from a **5-point landmark-aligned** 112×112 crop — a similarity transform of the eyes / nose / mouth onto the canonical ArcFace template — instead of a raw padded bounding box. This is the main accuracy lever. Because the crop changed, **every existing officer must re-enrol once**; a template from the old pipeline is discarded on load.

### 7.6 Sharpness Analysis (Anti-Screen-Photo)

1. Crop raw image to face bounding box region.
2. Resize to 64×64 for fast computation.
3. Convert to grayscale using standard luminance weights (0.299R + 0.587G + 0.114B).
4. Apply 3×3 Laplacian kernel: `[0 1 0 / 1 -4 1 / 0 1 0]`.
5. Compute variance (mean of squared Laplacian values).
6. If variance < 15.0: reject as possible photo-of-screen.

---

## 8. Security Features

### 8.1 Liveness Detection (Anti-Spoofing)

| Check | Method | Threshold |
|---|---|---|
| **Smile Challenge** | ML Kit `smilingProbability` — user must smile during check-in liveness challenges | ≥ 55% |
| **Blink Challenge** | ML Kit `leftEyeOpenProbability` + `rightEyeOpenProbability` — state machine detects open→closed→open transition | < 30% (closed), > 50% (open) |
| **Angle Challenges** | ML Kit `headEulerAngleY` (yaw) + `headEulerAngleX` (pitch) — user must turn face to specified directions | Target ranges per FaceAngle enum |
| **Sharpness Analysis** | Laplacian variance on face region — photos of screens have lower edge contrast | ≥ 15.0 |
| **Eye Openness** | ML Kit `leftEyeOpenProbability` + `rightEyeOpenProbability` — both-eyes-closed suggests a still photo | ≥ 40% each |
| **Multi-Face Rejection** | If >1 face detected, reject (prevents showing a group photo) | Exactly 1 face |
| **Guide Alignment Gate** | Face must be aligned to the face guide before registration/check-in steps can progress | Centered + front-camera face ratio checks |

### 8.2 Back Camera Prevention

The app uses the Flutter `camera` package to programmatically select the front camera. The `CameraController` is initialized with `CameraLensDirection.front`. Additionally, **post-capture validation** is still applied:

| Check | Logic | Threshold |
|---|---|---|
| **Face Size Ratio** | `faceArea / imageArea` — front-camera selfies have large faces; back-camera shots have smaller faces | ≥ 6% |
| **Face Centering** | Face center must be within ±30% of image center — selfies are centered | Within bounds |
| **Camera Selection** | `CameraController` initialized with `CameraLensDirection.front` | Programmatic (not just a hint) |

### 8.3 Same-Person Validation (Registration Integrity)

During multi-capture registration (5 photos, each at a different angle):

| Check | Logic | Threshold |
|---|---|---|
| **Inter-Capture Similarity** | Each new embedding is compared against all previously stored captures via cosine similarity | ≥ 65% |
| **Failure Handling** | If a different person is detected, a prominent dialog warns the user and the capture is rejected (user can retry the same capture) | N/A |

### 8.4 Face Quality Gates

Every face capture (registration and check-in) passes through quality checks:

| Quality Check | Condition | Impact |
|---|---|---|
| Face too far | `faceRatio < 5%` | -40 score, rejected |
| Face a bit far | `faceRatio < 10%` | -20 score |
| Face too close | `faceRatio > 70%` | -20 score |
| Excessive yaw | `abs(yaw) > 25°` | -30 score |
| Slight yaw | `abs(yaw) > 15°` | -15 score |
| Excessive pitch | `abs(pitch) > 20°` | -25 score |
| Excessive roll | `abs(roll) > 15°` | -15 score |
| Off-center | Face center > ±25% from image center | -20 score |
| Eyes closed | `eyeOpenProbability < 50%` | -20 score |
| **Acceptable** | `score ≥ 50` AND no "too far" issue | Pass |

---

## 9. Widgets

### 9.1 FaceOvalGuide (`face_oval_guide.dart`, 344 lines)

A reusable face placement overlay widget used by both `CheckInScreen` and `FaceRegistrationScreen`.

| Feature | Detail |
|---|---|
| **Oval Cutout** | Custom `CustomPaint` with `PathFillType.evenOdd` — semi-transparent background with oval hole |
| **Corner Marks** | 4 L-shaped corner marks positioned at oval boundaries |
| **Eye Guides** | 2 small circles at eye-level position (hidden during processing/success) |
| **Alignment Lines** | Horizontal + vertical dashed center lines (hidden during processing) |
| **Instruction Text** | Configurable text below the oval |
| **States** | Normal (guide color), Processing (orange, thicker border), Success (green) |
| **Animated Variant** | `AnimatedFaceOvalGuide` — pulsing opacity via `AnimationController` (1800ms repeat) |

### 9.2 StatCard (`stat_card.dart`, 68 lines)

A compact card showing a single statistic (used in HomeScreen quick stats row).

| Prop | Type | Purpose |
|---|---|---|
| `label` | `String` | Label text (e.g., "Present") |
| `value` | `String` | Numeric value (e.g., "18") |
| `icon` | `IconData` | Status icon |
| `color` | `Color` | Theme color for icon background |

### 9.3 AttendanceTile (`attendance_tile.dart`, 199 lines)

A row widget displaying a single attendance record.

| Prop | Type | Purpose |
|---|---|---|
| `record` | `Map<String, dynamic>` | Contains `date`, `day`, `checkIn`, `checkOut`, `status`, `workHours`, `verifiedBy` |

**Status colors**: present→green, absent→red, late→warning, leave→info, weekend→hint gray.

### 9.4 ConnectivityGuard (`connectivity_guard.dart`)

The offline gate mounted outermost in `MaterialApp.builder`.

| Feature | Detail |
|---|---|
| **Online** | Returns its `child` untouched — no wrapper, no rebuild of the subtree |
| **Offline** | `Stack` of the child inside `IgnorePointer` plus `OfflineOverlay` on top |
| **Input freeze** | `IgnorePointer` blocks taps and drags, so text fields cannot take focus; `PopScope(canPop: false)` blocks the Android back press |
| **State preservation** | The child widget instance is forwarded unchanged, so scroll position, typed input and the route stack survive both transitions |
| **Dismissal** | None — there is no control to tap. Recovery is automatic when the service reports online |

### 9.5 OfflineOverlay (`offline_overlay.dart`)

The animated blur screen drawn by `ConnectivityGuard` while offline. The artwork is deliberately the
largest thing on the screen and the type is small: a moving target reads as a state the app is working
through, where a large headline over a small icon reads as an error dialog.

| Feature | Detail |
|---|---|
| **Blur** | `BackdropFilter` at a constant sigma 12 behind a radial vignette (lighter at the centre, darker at the edges; off-centre weight pushes the eye to the card) |
| **Material** | Wraps the card as `MaterialType.transparency`. Required, not decorative: this overlay renders beside the Navigator, so it inherits no `Scaffold` and Flutter's fallback text style would draw the debug yellow double underline under every line |
| **Artwork** | 176 dp signal cluster: two expanding pulse rings (2.6 s, half a cycle apart), an orbiting accent dot (9 s), and a 96 dp disc holding a 42 dp Phosphor duotone cloud-slash with a warm halo |
| **Type** | Deliberately small under the artwork: headline 17 (Poppins w600), body 13, status caption 11 |
| **Entry** | 280 ms — fade, 0.96→1 scale and a short rise |
| **Status pill** | "Reconnecting" with a breathing dot, so the wait reads as active rather than stalled |
| **Reduced motion** | `MediaQuery.maybeDisableAnimationsOf` drops both repeating loops (static ring, static dot) and keeps the one-shot arrival fade |
| **Headline** | "Can't connect to the internet" |
| **Supporting line** | "Check your connection. This screen closes automatically when you're back online." |
| **Accessibility** | `Semantics(liveRegion: true)` announces the state; a screen-reader user gets no other signal that the app changed |
| **No button** | Deliberate: nothing is tappable while offline, and recovery needs no action |

---

## 10. Data Layer

### 10.1 DummyData (`dummy_data.dart`)

`DummyData` may still exist as a legacy file, but Home / Attendance History / Alerts no longer bind to it. Home KPIs come from the shared day classifier (`AttendanceStatsService`): HRM single-employee daily rows, the holiday calendar, approved leave and live punches; Alerts shows an empty state.

| Data | Source |
|---|---|
| **User profile** | Live backend profile from `GET /api/v1/get-my-info` |
| **Attendance stats** | HRM `single-employee-attendance-details` `data.rows` by `attendanceType`, classified per calendar day together with the holiday calendar, approved leave and punch days; weekends are their own bucket and appear in no KPI |
| **Today's status** | Today’s attendance request only (clocked-in = open check-in today) |
| **Recent attendance** | Live JWT / ZKTeco attendance request list |
| **Weekly hours** | Computed from punch in/out (open shift → hours until now) |
| **Notifications** | Empty until notifications API is wired |
| **Team members** | Not displayed currently |

### 10.2 Face templates (in-memory + HRM)

Face embeddings are **not** stored in SharedPreferences. Valid templates are 192-dimensional finite vectors held in `FaceRecognitionService` after hydrate from `GET /api/v1/get-my-info` → `face_registration`, and upserted to `face_registration_android` at registration. Missing or corrupt vectors clear memory and prompt re-registration.

### 10.3 GPS Data

GPS coordinates and reverse-geocoded address are captured at check-in time but **only displayed on the check-in screen**. They are **not persisted** to any storage after the screen is closed.

### 10.4 ConnectivityService (`connectivity_service.dart`)

Singleton (`ConnectivityService.instance`) exposing a `ValueNotifier<bool> isOnline` that starts `true`. `ConnectivityGuard` listens to it; nothing else reads it.

| Aspect | Detail |
|---|---|
| **Probe** | `Socket.connect` on a 3 s timeout to the app's own backend hosts from `AppConfig.authApiBaseUrlCandidates`, falling back to the attendance hosts. Online when **any** host accepts the connection |
| **Payload** | A TCP handshake only — no HTTP request reaches the PHP app or the database |
| **Intervals** | 3 s while online, 2 s while offline |
| **Hysteresis** | Two consecutive failures before it reports offline; one success restores online immediately, so a single dropped packet does not blur the screen |
| **Lifecycle** | Sampling runs only in the foreground — started on `resumed`, stopped on `paused` / `inactive` / `detached` |
| **Escape hatch** | `--dart-define=CONNECTIVITY_GUARD_ENABLED=false` disables the guard for builds that probe production hosts (emulator, Cloudflare-tunnel dev) |

### 10.5 AttendanceCalendarService (`attendance_calendar_service.dart`)

Turns the two server-side calendar sources into sets of local calendar days (`AttendanceCalendar.holidays` and `.approvedLeaveDays`, each normalised to midnight with `DateTime(y, m, d)`); a timestamp carrying a clock part would never match the punch days it is compared against.

| Aspect | Detail |
|---|---|
| **Holiday source** | `GET /api/v1/mobile/holidays` with `startDate` / `endDate`, expanded inclusive; a row may also carry `date` or `holidayDate` |
| **Leave source** | `GET /api/v1/leaves?status=approved`, expanded to the days each record covers; the status is re-checked per record, so a server that ignores the query cannot excuse a pending request |
| **Window** | Both sets are clipped to the requested `from` / `to` before expanding, so a row with a wildly wrong end date cannot spin |
| **Concurrency** | The two calls run together under `Future.wait` — the report is blocked on both |
| **Cache** | 5 minutes (TTL), keyed `<employeeId>\|<from>\|<to>`; `clearCache()` forgets every window. A result where neither source answered is not cached, so an outage is retried immediately |
| **Failure** | Each source fails independently to an empty set, and `load` never throws — the KPI load must not fail a screen |

### 10.6 AttendanceStatsService (`attendance_stats_service.dart`)

The single entry point for a month's attendance numbers. `load({employeeId, from, to, punchRecords, joinedOn})` issues the HRM summary fetch and the calendar fetch **concurrently**, derives punch days from the records it is handed, classifies every day in the window and returns `AttendanceSummary.fromClassification(...)`. Home, Attendance History and Attendance Report all call it, so the three screens cannot disagree about the same month. Days after today are never classified, so opening a month cannot invent absences; `joinedOn` clips the other end so a mid-month joiner is not reported absent for days before their employment.

Punch evidence (`AttendanceStatsService.punchDaysFor`) is read from the raw `requestedInTime`/`requestedOutTime` timestamps, **not** from `hasCheckIn`/`hasCheckOut`: those are display helpers that refuse a check-out with an impossible chronology, so gating on both silently dropped one-sided punches. A rejected row is skipped; a row with no punch timestamps at all is a request stub and is skipped too. `AttendanceSummary.rowPunchDays` adds HRM's own evidence — a daily row carrying `inTime` or `outTime` counts even when its `attendanceType` is null, which is the normal case when no attendance detail row exists.

Classification lives in `lib/models/attendance_classifier.dart` — pure Dart, no network: `DayBucket` (`present`, `absent`, `leave`, `holiday`, `weeklyOff`), `classifyDay`, `classifyDays`, `AttendanceClassification` (per-bucket counts plus `countedDays`), `calendarDay` and `isDefaultWeeklyOff`. Precedence, first match wins:

| Order | Bucket | Awarded when |
|---|---|---|
| 1 | `present` | A real punch, or an HRM row typed present / late |
| 2 | `holiday` | Inside the holiday calendar, or a row typed holiday |
| 3 | `leave` | Covered by approved leave, or a row typed leave |
| 4 | `weeklyOff` | Friday or Saturday by default, or a row typed weekend |
| 5 | `absent` | No punch, no leave, no holiday, not a weekly off (also an unrecognised row type) |

Consequences worth knowing:

- Someone who punches on a holiday is credited **present** and the holiday count drops, so the day is never counted twice.
- A holiday that overlaps approved leave counts as **holiday**, so the leave is not consumed.
- `weeklyOff` is excluded from `countedDays` and appears in none of the four KPI cards.
- Today is not counted absent while the day is still in progress; a past working day with no punch and no explicit row type is still absent.
- A day before the employee's joining date is never counted at all — `joinedOn` clips the window, so an unknown joining date falls back to counting from the 1st rather than hiding a real absence.
- Present and Absent are rendered as a pair on Home: when HRM's rows fail to load, both show `—`. A solid Present beside a dashed Absent would claim a precision the data does not have.
- Weekly off defaults to **Friday and Saturday** (the app's existing `weekend` status and seed data); a row typed `weekend` is honoured on any other weekday. This is the one assumption in the design.
- If the holiday or leave call fails, that set is empty and classification falls back to rows + punches + weekends: holidays degrade to whatever the row types say. The KPIs still render.
- `AttendanceSummary.reconciledWithPunchDays` remains for callers that have not migrated, but `fromClassification` supersedes it — do not add new call sites.

---

## 11. Theme & Styling

### 11.1 AppColors

| Color | Hex | Usage |
|---|---|---|
| `primary` | `#1A73E8` | Buttons, links, active nav items |
| `primaryDark` | `#0D47A1` | Dark variant |
| `primaryLight` | `#BBDEFB` | Light variant |
| `accent` | `#00BFA5` | Secondary actions, location step |
| `success` | `#00C853` | Check-in success, "present" status |
| `warning` | `#FFAB00` | Late status, retry buttons |
| `error` | `#FF1744` | Absent status, delete actions |
| `info` | `#2979FF` | Leave status, info badges |
| `background` | `#F5F7FA` | Scaffold background (light screens) |
| `surface` | `#FFFFFF` | Cards, inputs |
| `textPrimary` | `#1A1A2E` | Main text |
| `textSecondary` | `#6B7280` | Secondary text |
| `textHint` | `#9CA3AF` | Hint text, inactive items |

### 11.2 Gradients

| Name | Colors | Usage |
|---|---|---|
| `primaryGradient` | `#1A73E8 → #6C63FF` | Headers, clock-in card |
| `successGradient` | `#00C853 → #00BFA5` | Checked-in state |
| `warmGradient` | `#FF6B6B → #FFAB00` | Not currently used |
| `darkGradient` | `#1A1A2E → #16213E` | Login screen background |

### 11.3 Dark Theme Screens

The following screens use a dark background (`Color(0xFF0A0E21)`), not `AppColors.background`:
- `CheckInScreen`
- `FaceRegistrationScreen`

All other screens use the light `AppColors.background`.

### 11.4 Typography

- **Font**: Google Fonts Poppins (all weights from 400 to 800)
- **Sizes**: h1=28, h2=24, h3=20, title=18, body=14-16, caption=10-12

---

## 12. Android Configuration

### 12.1 build.gradle.kts

```kotlin
namespace = "com.pphl.employee_attendance"
applicationId = "com.pphl.employee_attendance"
minSdk = 26        // Required for tflite_flutter
targetSdk = flutter.targetSdkVersion
compileSdk = flutter.compileSdkVersion
```

- **Java/Kotlin**: Java 17 compatibility
- **Signing**: Debug keys for release (TODO: production signing)
- **NDK**: Flutter default

### 12.2 AndroidManifest.xml Permissions

```xml
<uses-permission android:name="android.permission.CAMERA"/>
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.USE_BIOMETRIC"/>
<uses-permission android:name="android.permission.USE_FINGERPRINT" android:maxSdkVersion="28"/>
<uses-feature android:name="android.hardware.camera" android:required="false"/>
<uses-feature android:name="android.hardware.location.gps" android:required="false"/>
```

Build 9038 also adds `implementation("androidx.biometric:biometric:1.1.0")`,
registers `BiometricKeystoreChannel` (`com.pphl.attendance/biometric_keystore`)
and moves `MainActivity` from `FlutterActivity` to `FlutterFragmentActivity` —
`BiometricPrompt` needs a `FragmentActivity` host.

### 12.3 App Label

```xml
android:label="PPHL Attendance"
```

---

## 13. Dependencies

### Production Dependencies

| Package | Version | Purpose |
|---|---|---|
| `flutter` | SDK | Core framework |
| `cupertino_icons` | ^1.0.8 | iOS-style icons |
| `google_fonts` | ^8.0.2 | Poppins font |
| `intl` | ^0.20.2 | Internationalization/date formatting |
| `fl_chart` | ^1.1.1 | Bar chart on home screen |
| `shimmer` | ^3.0.0 | Loading shimmer effects |
| `animate_do` | ^4.2.0 | Entry animations (FadeIn, FadeInUp, FadeInDown) |
| `cached_network_image` | ^3.4.1 | Logo image caching |
| `percent_indicator` | ^4.2.5 | Circular attendance percentage |
| `image_picker` | ^1.2.1 | Camera access (legacy, available for fallback) |
| `camera` | ^0.11.1 | Live camera preview for face scanning & registration |
| `geolocator` | ^14.0.2 | GPS coordinates |
| `geocoding` | ^4.0.0 | Reverse geocoding (coords → address) |
| `google_maps_flutter` | ^2.12.3 | Native Google Maps on Geo Tracking |
| `wakelock_plus` | ^1.3.2 | Keep the screen on during face registration and check-in |
| `permission_handler` | ^12.0.1 | Runtime permission requests |
| `google_mlkit_face_detection` | ^0.13.2 | On-device face detection with landmarks + classification |
| `tflite_flutter` | ^0.12.1 | TensorFlow Lite inference for MobileFaceNet |
| `image` | ^4.8.0 | Image decoding, cropping, resizing, pixel access |
| `shared_preferences` | ^2.5.4 | Local key-value storage for face embeddings |

### Connectivity: no package added

The offline guard adds **no dependency**. `connectivity_plus`-style plugins only report whether a network interface exists — wifi with a dead upstream, or a captive portal, still reads as connected — and each one ships a native plugin inside the APK. `connectivity_service.dart` probes reachability with a plain `Socket.connect` instead: no native payload (the 32-bit build does not grow) and no HTTP request to the app or database, just a TCP handshake.

### Dev Dependencies

| Package | Version | Purpose |
|---|---|---|
| `flutter_test` | SDK | Testing framework |
| `flutter_lints` | ^6.0.0 | Lint rules |

---

## 14. Assets

| Asset | Path | Size | Purpose |
|---|---|---|---|
| **GhostFaceNet W1.3 S2 ArcFace** | `assets/models/ghostfacenet.tflite` | ~16 MB | Active face-embedding model (112×112 → **512-dim**). MIT licence, converted from the official Keras `.h5` (`HamadYA/GhostFaceNets` v1.3) with TensorFlow 2.15 |
| MobileFaceNet (fallback) | `assets/models/mobilefacenet.tflite` | ~5.2 MB | Legacy 112×112 → 192-dim model, kept so `_modelAsset` can be reverted in one line |

Declared in `pubspec.yaml`:
```yaml
assets:
  - assets/models/mobilefacenet.tflite
```

---

## 15. Build & Deployment

### Build Command

```powershell
cd C:\Users\ciphe\Documents\GitHub\Attandance_App
powershell -ExecutionPolicy Bypass -File .\scripts\build-dev-tunnel-apk.ps1
# Marketing bump examples:
#   -UpdateLevel Minor   # 2.2.1 -> 2.2.2 (+N always increments)
#   -UpdateLevel Medium  # 2.2.1 -> 2.3.1
#   -UpdateLevel Major   # 2.2.1 -> 3.2.1
# Production (no tunnel defines):
# flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --no-tree-shake-icons --obfuscate --split-debug-info=build/app/outputs/symbols
```

Release builds enable **R8 minify + shrinkResources** (`android/app/build.gradle.kts`) and ProGuard keep rules for Flutter / ML Kit / TFLite (`android/app/proguard-rules.pro`). Every tunnel script run increments `+N`; optional `-UpdateLevel` bumps marketing version.

### Build Output

```
build\app\outputs\flutter-apk\app-arm64-v8a-release.apk   (~44.1 MB, modern phones)
build\app\outputs\flutter-apk\app-armeabi-v7a-release.apk (~36.7 MB, 32-bit phones)
# Emulator: .\scripts\build-dev-tunnel-apk.ps1 -Emulator → app-x86_64-release.apk (~48.5 MB)
```

### Environment

| Tool | Path / Version |
|---|---|
| Flutter SDK | `C:\flutter` (3.41.2, stable) |
| Android SDK | `C:\Users\ciphe\AppData\Local\Android\Sdk` (36.1.0) |
| Java | JDK 17 (via Android Studio) |
| OS | Windows 11 (25H2) |
| Project | `C:\Users\ciphe\Documents\GitHub\Attandance_App` |

### Known Build Notes

- OneDrive sync can cause file locking during builds — clean `build/` folder first.
- If CMake/NDK configure fails in OneDrive path (for example `:app:configureCMakeRelease[arm64-v8a]`), build in a non-OneDrive path such as `C:\temp\employee_attendance_build`, then copy the APK back.
- Prefer `--split-per-abi` so each device installs only one ABI’s native libs (ML Kit + TFLite dominate size).
- Symbols for obfuscated Dart: `build/app/outputs/symbols` (keep for crash deobfuscation).
- Always pass `--no-tree-shake-icons` on release APKs: icon tree-shaking can strip Material glyph data and leave empty ☐ placeholders in the UI.
- Impeller is disabled in `AndroidManifest.xml` (`EnableImpeller=false`) because some x86_64 emulators SIGSEGV during `FlutterJNI.attachToNative` with Impeller enabled.
- The build uses debug signing keys — a release keystore is needed for production.

---

## 16. Known Limitations & Future Work

### Current Limitations

| Area | Limitation |
|---|---|
| **Authentication** | Requires live backend JWT auth from `pphl_erp`; offline login is not supported |
| **Data persistence** | Core attendance, profile, face registration, and approval data are backend-driven; some dashboard widgets still use static/demo values |
| **Backend** | Live API integration is required for production flows; the app is no longer an offline-only prototype |
| **Face data** | 192-dim embeddings in app memory, synced to HRM `face_registration_android` (not SharedPreferences) |
| **GPS data** | Captured but not persisted after screen closes |
| **Camera** | Uses `camera` package for live preview — full programmatic control over front camera. Angle detection, smile/blink checks done in real-time via `startImageStream` (~4–5 FPS); JPEG capture only on final register/verify commits. |
| **Single user** | Only one face can be registered at a time (single-tenant) |
| **Liveness** | Passive (smile + sharpness) — no active 3D depth or IR checks |
| **Notifications** | In-app alerts are static; push is limited to the ZKTeco `geo_wake` data wake (no user-facing notifications) |
| **Settings** | Toggle switches in Profile are non-functional |
| **APK size** | Split-per-ABI + R8: ~37–48 MB per ABI (was ~110 MB fat; ML Kit + TFLite dominate) |
| **iOS** | Not tested or configured (Android only) |

### Suggested Future Enhancements

| Priority | Enhancement |
|---|---|
| **High** | Backend API integration (auth, attendance records, user management) |
| **High** | Real database (SQLite/Hive for local cache, REST/GraphQL for server) |
| **High** | Encrypt stored face embeddings (AES/flutter_secure_storage) |
| **High** | Production signing key for release APK |
| **Medium** | Geofencing — restrict check-in to within X meters of office coordinates |
| **Medium** | Check-out flow (currently only check-in exists) |
| **Medium** | Multiple user support / login switching |
| **Medium** | Admin dashboard (manager can see team attendance) |
| **Medium** | Leave request submission flow |
| **Medium** | Push notifications (Firebase Cloud Messaging) |
| **Medium** | Add guided re-registration flow for major appearance changes (new glasses style, heavy beard changes) |
| **Low** | Active liveness (head-turn challenge, blink detection) |
| **Low** | Dark mode toggle (currently only Login/CheckIn/FaceReg use dark backgrounds) |
| **Low** | Localization (currently English only) |
| **Low** | App size reduction (split APK per ABI) |
| **Low** | iOS support |

### Face Recognition Library Research (Web, Feb 2026)

The current stack uses **ML Kit for detection** and **MobileFaceNet for identity**. From public docs/repositories reviewed:

| Option | Fit for This App | Notes |
|---|---|---|
| **Current (MobileFaceNet + ML Kit)** | ✅ Already integrated | Fast on-device, lightweight, but lower invariance to appearance shifts than newer SOTA embeddings. |
| **ArcFace/InsightFace family** | ✅ Strong technical candidate | Widely used high-accuracy models; robust to occlusion/appearance in many benchmarks. Integration in Flutter typically requires custom native bridge (JNI/FFI) and careful licensing review. |
| **InspireFace SDK (InsightFace ecosystem)** | ✅ Practical migration path (Android) | Cross-platform C/C++/Android SDK with detection, embedding, comparison, liveness modules. Better out-of-box tooling, but commercial use/licensing should be confirmed with vendor. |
| **DeepFace** | ⚠️ Backend-oriented | Great experimentation wrapper (many models), but Python-centric and less suitable for direct on-device Flutter embedding pipeline. |
| **ML Kit only** | ❌ Not enough for identity | ML Kit docs explicitly state it detects faces and attributes, but does **not** recognize people identities. |

**Recommended migration strategy if current improvements are still insufficient:**
1. Keep current implementation as fallback path.
2. Prototype ArcFace-class embedding model (or InspireFace SDK) in an Android native module.
3. Run A/B benchmark on real employee set (glasses on/off, beard/moustache on/off, indoor/outdoor lighting).
4. Promote the better model behind a feature flag after threshold calibration.

---

## 17. File-by-File Reference

### `lib/main.dart` (32 lines)
- Entry point. Calls `runApp(AttendEaseApp())`.
- Sets status bar to transparent with light icons.
- Root widget: `MaterialApp` with title "PPHL Attendance System", `AppTheme.lightTheme`, home: `LoginScreen`.

### `lib/config/theme.dart` (~190 lines)
- `AppColors`: 24 color constants + 4 gradient definitions.
- `AppTheme.lightTheme`: Material 3 theme with Poppins font, custom card/button/input/appbar/navbar themes.

### `lib/data/dummy_data.dart` (~170 lines)
- Static class with all dummy data: user profile, attendance stats, recent records, weekly hours, notifications, team members.

### `lib/models/attendance_classifier.dart`
- Pure classification of one calendar day into exactly one bucket: `DayBucket` (`present`, `absent`, `leave`, `holiday`, `weeklyOff`), `classifyDay`, `classifyDays`, `AttendanceClassification` (counts + `countedDays`), `calendarDay`, `isDefaultWeeklyOff`.
- No network or UI dependency; screens read its counts through `AttendanceStatsService`. Guarded by `test/attendance_classification_test.dart`.

### `lib/services/attendance_calendar_service.dart`
- `AttendanceCalendarService` expands `GET /api/v1/mobile/holidays` and `GET /api/v1/leaves?status=approved` into sets of calendar days, clipped to the requested window and cached 5 minutes per employee + window.
- Each source fails independently to an empty set; `load` never throws.

### `lib/services/attendance_stats_service.dart`
- The single entry point (`load({employeeId, from, to, punchRecords})`) for month KPIs: HRM summary rows and the calendar load concurrently, punch days are derived, every day is classified, and an `AttendanceSummary.fromClassification(...)` comes back.
- Home, Attendance History and Attendance Report all use it, so the three screens cannot disagree about the same month.

### `lib/services/face_recognition_service.dart` (~1048 lines)
- Singleton service handling all face recognition, liveness, camera validation, angle detection, and registration.
- New enums: `FaceAngle` (straight, left, right, up, down, unknown), `ChallengeType` (lookStraight, smile, blink, turnLeft, turnRight).
- New methods: `detectFaceAngle()`, `isTargetAngle()`, `isSmiling()`, `areEyesClosed()`, `areEyesOpen()`, `detectFacesFromInputImage()`, plus static instruction helpers.
- `registrationCaptures` changed from 3 to 5 with `registrationAngles` list.
- `checkFaceQuality()` accepts `skipRotationCheck` and applies a relaxed eye-open threshold (0.35) for angled registration captures.
- `generateEmbedding()` now performs robust embedding fusion from 4 variants (normal + mirrored + grayscale + grayscale mirrored).
- `verifyFace()` now uses weighted top-k similarity over **core registration templates** with quality-aware thresholding and minimum-hit consistency checks.
- Adaptive templates are treated as supporting signals only and cannot directly approve identity.
- Adaptive templates (in-memory, max 20, deduped) are auto-enrolled only on high-confidence core matches.
- See [Section 7](#7-face-recognition-system) for complete API documentation.

### `lib/screens/login_screen.dart` (402 lines)
- Animated login screen with PPHL GIF logo, email/password fields, dummy auth (2s delay), social login buttons.

### `lib/screens/main_shell.dart`
- Bottom navigation shell with 5 tabs (Home, Attendance, Alerts, Profile, Services) using `IndexedStack`.
- Refreshes mobile endpoint config when the app resumes.

### Auth / geo reliability
- `AuthService.refreshToken()` + `HrmApiClient` 401 retry.
- Geo ongoing notification via `GeoNotificationService`; FCM wake is active in `FcmWakeHandler` when Firebase is configured (`google-services.json`).
- `GeoTrackingScreen` uses `LiveLocationMap` (native Google Maps, zoom 17/15, +/- controls, map-style switcher, full-screen toggle) for a live GPS view with history pins. Users can switch between Standard (`MapType.normal`), Detailed (`MapType.terrain`), and Satellite (`MapType.hybrid`); status card only (no on/off toggle) — tracking auto-enables after first-launch permissions / login. System back exits map fullscreen before popping the screen.

### `lib/screens/home_screen.dart`
- Dashboard with gradient header, stats row (4 StatCards), clock-in card (navigates to CheckInScreen), weekly bar chart, recent attendance list.
- Refuses a check-in before opening the camera when `CheckInWindow` reports the 15-minute grace window has closed (snackbar, check-out unaffected).
- Warning card and Check In/Out redirect when face templates are missing or unreadable.

### `lib/screens/check_in_screen.dart`
- Live-camera check-in with randomized, dynamic liveness challenges (up to 5): look straight, smile, blink, turn left, turn right.
- Full camera preview with shared `FaceCaptureStage` (rounded frame, L-corners, success tick at guide center, coaching above the frame). Preview is **not** clipped to a face path.
- Every step is gated by face placement (center/size) before challenge logic progresses; missing stream size fails closed.
- Face-placement gate uses decoded captured-frame dimensions first, then fallback to preview dimensions; both normal and swapped width/height mappings are evaluated.
- Check-in centering tolerance is **±20%** of the frame; frame-fill (70% of guide height) is required before a challenge can hold.
- Smile and blink also require `isTargetAngle(straight)` before early `takePicture()`.
- Missing/corrupt templates show **Register face** (not a no-op Retry).
- Green tick animation (`ScaleTransition` + `Curves.elasticOut`) on completion (including early-verified completion).
- Performs early identity verification after at least 2 completed challenges; if matched, remaining steps are skipped and GPS flow starts.
- Early verification now uses up to 2 captures and final verification uses up to 3 captures, taking the best confidence.
- If no early match, falls back to final multi-attempt verification after remaining challenges.
- Layout: fixed camera section (top), scrollable challenge/status cards (middle), fixed action button (bottom).
- Phases: initializing → scanning → verifying → gps → success | error.
- Blink detection uses a 3-phase state machine: `waitingOpen` → `waitingClosed` → `waitingReopen` → `done`.

### `lib/screens/face_registration_screen.dart`
- 5-angle live-camera face registration: straight, left, right, up, down.
- Shared `FaceCaptureStage`: full preview, rounded cutout, L-corners, success tick at guide center, step/coaching strip above the frame, clockwise progress stroke.
- Live `startImageStream` (~4–5 FPS, NV21 on Android) for angle detection; `takePicture()` only on auto-capture.
- Each step is gated by placement before angle hold; missing stream size fails closed; strict quality runs at capture time only.
- Auto-captures when target angle is held for **5 frames (~1 s)** after a **2 s** first-open positioning window (0.6 s settle between captures). Straight pose requires non-null Euler angles.
- Step indicator dots (5), capture flash animation, completion overlay.
- Same-person validation between captures (cosine similarity ≥ 65%).
- Different-person alert dialog.

### `lib/screens/attendance_history_screen.dart` (349 lines)
- Attendance history with circular percentage indicator, monthly summary, filter chips, record list.

### `lib/screens/notifications_screen.dart` (307 lines)
- Notification list with "Today" and "Earlier" sections, icon/color mapping per notification type.

### `lib/screens/profile_screen.dart`
- Profile header, personal info card, quick actions (Register face vs Re-register face), settings toggles, logout.
- Warning when templates are missing or unreadable after hydrate.

### `lib/utils/marketing_filters.dart`
- The filter state and predicates the marketing lists share. `MarketingFilters` carries four axes (`status`, `type`, `date`, `area`) where `All` means "do not narrow", plus `activeCount` and `cleared`. `MarketingDateRange` holds `All / Today / This week / This month / Custom` with inclusive custom bounds and an injectable `now`. Matchers: `marketingStatusMatches` (`done` ≡ `completed`), `marketingTypeMatches` / `marketingTypeListMatches`, `marketingDateMatches` (via the tolerant `marketingParseDate`, which accepts `yyyy-MM-dd` and ISO datetimes) and `marketingAreaMatches` for the zone/district axis.

### `lib/widgets/marketing_filter_bar.dart`
- One row of animated pills (a `Filters` pill with the active count, one pill per dimension showing its value, and `Clear all`) plus a per-dimension bottom sheet with chips, a custom date range and Apply. Used by the marketing hub's Farms/Dealers/Markets tabs, the party list, both party-detail tabs, the market list, the market-detail party list and the visit list. No new packages; tokens come from `config/app_design.dart`.
- `marketingDerivedOptions` (in `lib/utils/marketing_filters.dart`) builds the type choices from the rows themselves where the server does not fix them.

### `lib/widgets/face_capture_stage.dart`
- Shared full-preview camera stage for registration and check-in: dimmed outside one rounded frame, L-corner brackets on that path, success tick at the guide center, step/coaching strip above the frame, clockwise progress stroke.
- The outside region carries the guide's state colour as a very light tint (`faceGuideTintAlpha` 0.16) over a light dim (`faceGuideDimAlpha` 0.20); the guide square is never filled, so the face window is untouched.

### `lib/utils/check_in_window.dart`
- `CheckInWindow.evaluate({required String? shiftStartTime, DateTime? now})` decides whether a self check-in is still inside the 15-minute grace window. Contract twin of the HRM guard (`CHECK_IN_GRACE_MINUTES`, the `now > deadline` boundary, and the night-shift day rollback). Fails open on a null, blank or unparseable shift start. Pinned by `test/check_in_window_test.dart`.

### `lib/l10n/face_capture_strings.dart`
- Two const instances (English / Bangla) covering every string on the check-in/check-out **and** face-registration capture screens. English is also the default argument of the shared placement/instruction helpers, so callers that do not pass a set keep the original English copy.
- `fontFamilyFallback` carries the Bengali family chain for the coaching line (Poppins has no Bengali glyphs).

### `lib/services/app_settings_service.dart`
- `SharedPreferences`-backed singleton (`AppSettingsService.instance`) for account-independent preferences: currently the `face_capture_bangla` flag, exposed as a `ValueNotifier` and read once in `main()`.

### `lib/services/connectivity_service.dart`
- `ConnectivityService.instance` — singleton with a `ValueNotifier<bool> isOnline` (starts `true`). Probes real reachability with `Socket.connect` (800 ms timeout) against `AppConfig.authApiBaseUrlCandidates`, falling back to the attendance hosts; online if any host accepts. Two consecutive failures before reporting offline, one success restores it. **1.5 s interval online, 1 s offline, and the confirming sample fires on its own timer the moment the first one fails** rather than waiting for the next tick; a refusal (errno 101/111/113) confirms at once, a timeout after 250 ms. Worst case from drop to overlay is roughly 1.5-3.5 s depending on whether the link is refused or silently blackholed. Sampling runs only while the app is foregrounded (`resumed` starts it, `paused`/`inactive`/`detached` stop it).

### `lib/utils/face_guide_placement.dart`
- Maps the live ML Kit box onto the preview frame (`BoxFit.cover`, front-camera X-mirror). Capture is blocked until the face fills ~70% of frame height. Straight poses use a 12% center inset; turned poses use 4%.

### `lib/widgets/face_oval_guide.dart`
- Legacy face placement oval overlay. Current capture screens use `FaceCaptureStage` instead.

### `lib/widgets/connectivity_guard.dart`
- The outermost guard in `MaterialApp.builder`. Online it returns the child untouched. Offline it renders a `Stack` with the app under `IgnorePointer` plus `OfflineOverlay`, wrapped in `PopScope(canPop: false)` so no tap, drag, text-field focus or Android back press reaches the app. The child instance is forwarded unchanged, so the current screen, its scroll position, typed form input and route stack survive the transition.

### `lib/widgets/offline_overlay.dart`
- The animated blur screen: `BackdropFilter` at constant sigma 12 behind a radial vignette, a 280 ms arrival (fade + scale + rise), and a 176 dp signal cluster above deliberately small type — two expanding pulse rings, an orbiting accent dot, and a 42 dp Phosphor duotone cloud-slash on a 96 dp disc. Headline "Can't connect to the internet", supporting line "Check your connection. This screen closes automatically when you're back online.", and a small "Reconnecting" status pill. Only transform and opacity animate, `MediaQuery.maybeDisableAnimationsOf` drops both repeating loops, and `Semantics(liveRegion: true)` announces the state. No button, by design — nothing is tappable while offline and recovery is automatic.

### `lib/widgets/stat_card.dart` (68 lines)
- Compact stat card widget for dashboard.

### `lib/widgets/attendance_tile.dart` (199 lines)
- Attendance record row with date badge, status icon, check-in/out times.

### `android/app/build.gradle.kts` (44 lines)
- Android build config: `com.pphl.employee_attendance`, minSdk 26, Java 17, debug signing.

### `android/app/src/main/AndroidManifest.xml` (52 lines)
- App label "PPHL Attendance", permissions for camera + location + internet, single-top launch mode.

### `pubspec.yaml`
- Package name `employee_attendance`, version `X.Y.Z+N` (`scripts/build-dev-tunnel-apk.ps1` always bumps `N`; optional `-UpdateLevel Minor|Medium|Major` bumps marketing per `Z` / `Y` / `X`), Dart SDK ^3.11.0, includes `package_info_plus`, MobileFaceNet asset.

### `assets/models/mobilefacenet.tflite` (~5.2 MB)
- Pre-trained MobileFaceNet TensorFlow Lite model. Input: 1×112×112×3 float32 (pixel values normalized to [-1,1]). Output: 1×192 float32 embedding.

---

*End of document.*
