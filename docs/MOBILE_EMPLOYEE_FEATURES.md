# Mobile Employee Features (v2.2.0)

Last updated: August 19, 2026

This document describes the employee self-service modules in **Attandance_App**. HRM/ZKTeco APIs are wired where available. **Sales Info reporting and Post booking create are live** when demo flags are off. **Post sale entry is temporarily disabled in the app** (screen + `sales-person-sales` contract kept dormant for reintegration). **Auth-wise payment report and receive** use the sales host when `payment.enabled` is on. HRM loan/payslip screens still demo by default (see [SALES_AND_PAYMENTS_API_CONTRACT.md](SALES_AND_PAYMENTS_API_CONTRACT.md)).

---

## Navigation

On **every cold start and when returning from background**, the app checks notifications, camera, and location (foreground + background). If any are missing, a blocking **Permissions** screen appears before login or the main shell. Users cannot proceed until all are granted.

| Entry point | Destination |
|-------------|-------------|
| Footer **Services** tab | `EmployeeServicesHubScreen` (Attendance Report, Leave, Payments, HR Benefits, Sales Info, Vehicles, Farms Dealers and Markets, Geo Tracking) |
| Profile → Quick Actions → Leave Request | `LeaveHubScreen` |
| Profile → Quick Actions → View Reports | `AttendanceReportScreen` |
| Profile → Settings → Location Services | `GeoTrackingScreen` |
| Attendance tab → Full Report | `AttendanceReportScreen` |

### Services tab (footer)

- Attendance Report
- Leave (single page: balance cards + history report + apply)
- Payments (dealer auth-wise report + receive payment — live when `payment.enabled`)
- HR Benefits (payslips, loans, PF, mess, compensation, post payment — demo by default)
- Sales Info (live overall + module breakdown; Post booking with searchable dealer list; Post sale entry temporarily disabled)
- Vehicles (fleet list → Maintenance / Trips per vehicle; unfiltered)
- Farm & Dealer (hub **Farms, Dealers and Markets**; top-5 previews; farm visit report; follow-ups)
- Geo Tracking (Google Maps; status only — no on/off toggle; auto-enabled after first-launch permissions; full-screen map with exit)

---

## First-launch permissions (blocking)

Required before login / main shell (`AppPermissionsService.requiredItems`):

1. Notifications  
2. Camera  
3. Location (while using app)  
4. Location (all the time) — background geo tracking  

Geo tracking turns on automatically once these are granted (`GeoTrackingService.ensureEnabledIfAllowed`). The Geo Tracking screen shows **Tracking on/off** status and permission subtitle only — no user toggle. With the app closed, captures keep coming from the ZKTeco `geo_wake` push (every ~5 min) and the 15-minute WorkManager job; both run in a fresh isolate, so they rehydrate the persisted permission snapshot before capturing (fixed in v2.5.4+111 — the in-memory gate used to be empty there and every background capture silently no-op'd). Logout pauses schedules via `pauseForLogout`, which also drops the session's employee id, pending ping queue and last-ping mirror, and disables the device's server-side geo registration.

## API mapping

| Feature | Endpoint | Status |
|---------|----------|--------|
| Attendance report (list) | ZKTeco `GET /api/v1/mobile/attendance-requests?employee_id=` (primary) + HRM JWT merge | **Wired** |
| Attendance summary | HRM `GET /api/v1/single-employee-attendance-details` | **Wired** (Home KPIs classify `data.rows[].attendanceType` against the holiday calendar, approved leave and punch days) |
| Home today status | Merged ZKTeco + HRM list (one row per day) | **Wired** |
| Leave balance | HRM `GET /api/v1/new-leave-stocks?employeeId=` (+ enrich via `leavetypes` **id→lName** / code when `leaveName` empty; stocks often store legacy type ids) | **Wired** |
| Leave history | HRM `GET /api/v1/leaves?employeeId=` | **Wired** |
| Apply leave | HRM `GET /api/v1/leavetypes`, `POST /api/v1/leaves` | **Wired** |
| Payslips | HRM `GET /api/v1/payroll?employeeId=` · `GET /api/v1/payroll/{id}` | **Demo default** / live when `USE_PAYMENT_DEMO_DATA=false` |
| Loans | HRM `GET /api/v1/loans-employee` · `GET /api/v1/loan/{id}` | **Demo default** / live ready |
| Post payment (loan) | HRM `POST /api/v1/pay-loan/store` | **Demo default** / live ready |
| Payment report | HRM `GET /api/v1/get/pay-loan?employeeId=` | **Demo default** / live ready |
| Provident fund | HRM `GET /api/v1/providentfunds-employee` · `/providentfunds` | **Demo default** / live ready |
| Mess deposit | HRM `GET /api/v1/mess-deposit-employee` | **Demo default** / live ready |
| Compensation | HRM `GET /api/v1/facility-employee` | **Demo default** / live ready |
| Sales eligibility | HRM `GET /api/get-sales-employee-list` | **Wired** |
| Sales person report | Sales `GET /api/sales-person-sales/{employeeId}?from_date=&to_date=` (no auth) | **Live** (default host `https://sales.peoplesitsolution.online`; requires ZKTeco `sales.enabled=true`) |
| Auth-wise payments | Sales host `GET /api/auth-wise-payments/{employeeId}?from_date=&to_date=` (no auth) | **Live** (requires ZKTeco `payment.enabled=true`) |
| Vehicles list | Transport `GET /api/get-vehicle-active-list` (no auth) | **Live** (requires ZKTeco `vehicle.enabled=true`) |
| Vehicle maintenance | Transport `GET /api/get-vehicle-m-history/{id}` (no auth) | **Live** |
| Vehicle trips | Transport `GET /api/get-trips-list` (no auth; `vehicle_id` query + client filter) | **Live** |
| Farm & Dealer (marketing) | ZKTeco `/api/v1/mobile/marketing/*` (no JWT; `employee_id` = `canonicalEmployeeId`) | **Wired** (requires `marketing.enabled=true`) |
| Post booking | Sales `POST /api/booking-person-books` (feed, chicks) | **Live** when `USE_SALES_DEMO_DATA=false`; dealers from `GET /api/all-dealer-lists`; booking masters from `GET /api/booking-person-books/form-data` (Post sale entry disabled in app; `POST /api/sales-person-sales` contract unchanged) |
| Auth-wise payment post | Sales `POST /api/auth-wise-payments` (form-data, `payments[]` ADD/SAVE queue) | **Live** when `payment.enabled=true`; setup from `GET /api/payment-setup-data`; dealers from `GET /api/all-dealer-lists` |
| Payment setup lists | Sales `GET /api/payment-setup-data` | **Live** (banks, receivers, payment types) |
| All dealer lists | Sales `GET /api/all-dealer-lists` | **Live** (module-filtered searchable dropdown on Post booking) |
| Geo location upload | ZKTeco `POST /api/v1/mobile/geo-location` | **Wired** |
| App endpoint config | ZKTeco `GET /api/v1/mobile/app-config` | **Wired** |
| Holidays | HRM `GET /api/v1/mobile/holidays` | **Wired** |
| JWT refresh | HRM `POST /api/v1/refresh` | **Wired** |
| Geo history | ZKTeco `GET /api/v1/mobile/geo-location` | **Wired** |
| FCM token register | ZKTeco `POST /api/v1/mobile/fcm-token` | **Wired** (`google-services.json` present for Android) |
| FCM wake for geo | Firebase Cloud Messaging + ZKTeco `zkteco:geo-fcm-wake` | **Wired** — data-only `{type: geo_wake}` push wakes a closed app, captures and flushes (v2.5.4+111: the background handler rehydrates the permission snapshot and no longer depends on UI-isolate state). Server: `GEO_FCM_WAKE_ENABLED` + service account in container storage |

Handoff for backend teams: **[SALES_AND_PAYMENTS_API_CONTRACT.md](SALES_AND_PAYMENTS_API_CONTRACT.md)**.

### Sales Info (live reporting)

- Header uses API `employee.employeeName` (fallback profile name)
- Date presets: This month / Last month / Custom → `from_date` / `to_date`
- Overall KPIs: orders, returns, net/gross sales, net qty
- Module tabs: Egg | Feed | Fertilizer | Chicks | Live Bird | Cull Bird
- Per module: summary, Products / Dealers / Sectors, line details
- **Post booking** FAB opens `PostBookingScreen` directly:
  - **Post booking** (`PostBookingScreen`) — Feed vs Chicks layouts matching sales web create pages: booking point, feed category cascade, Sale/Sample, dealer (feed list), booking-money + advance, multi-line products, Discount / Flat Discount, chicks **Zone** dropdown from `GET /api/all-dealer-lists` `data.zoneList` (POSTs `cZoneId`) + multi-delivery. POST `booking-person-books` with `Sale`/`Sample` and `Discount`/`Flat Discount`. **Chicks module is temporarily hidden and disabled (v2.5.4+110):** the Module picker is removed while the chick booking flow is reworked, and `createBookingPersonBook` rejects any non-feed module before any network call. Gated by the deployment-wide feature flag `sales.chicksBooking.enabled` — local fallback `false`, so it fails closed on every server response and offline device; flip the flag on the app-config endpoint to re-enable.
  - **No sales account is required.** `bookingPerson` (the Sales id) is sent only when the app resolved one; `bookingPersonEmployeeId` (the HRM `employees.id`) is always sent, and the backend resolves the Sales id from it. The FAB is not gated by the sales-team list — only the report is; without one, the screen shows "No sales report for your profile" and posting stays available.
  - **Post sale** (`PostSaleScreen`) — temporarily disabled in the app (not reachable from Sales Info); screen + `sales-person-sales` contract kept dormant for reintegration.
- Receive payment (`PostAuthWisePaymentScreen`) matches the sales web create page: Payment For, rec type, cascading dealer/employee receiver, invoice type, payment mode extras, ADD queue, SAVE. POST maps `paymentMode` 1–8, `paymentType` = bank id, `paymentFor` = type list, dealer vs `employeeId` receivers.
- Force reporting demo: `--dart-define=USE_SALES_DEMO_DATA=true`
- Override sales host: `--dart-define=SALES_API_BASE_URL=...`

### POS Invoice / Challan (no prices)

Sales Info → **POS Invoice / Challan** lists approved feed orders and prints
them to a Bluetooth POS printer, as an invoice or a challan.

**No money is shown anywhere in this module.** The API withholds every price,
rate, line amount and invoice total, and the app renders none of them:

| Screen | Shows | Never shows |
|---|---|---|
| Order list | feed id, sector, dates, dealer, sales person, item name + quantity | item price, Due, Total |
| Order detail | order/dealer/driver/delivery fields, item name + quantity | item price, item amount, any totals card |
| Preview / printed paper | SN, item, quantity, total quantity, driver, signature rows | Price/Amount columns, subtotal/VAT/discount/transport/advance/due/total, amount-in-words |

Both document types therefore print the same money-free layout, differing only
by their title (`~~ Sales Invoice ~~` / `~~Delivery Challan ~~`) and header
rows. If a price ever reappears, `test/pos_receipt_document_test.dart` fails —
it scans every rendered string on both document types for money patterns.
Details: `docs/POS_PRINTING.md`.

### Vehicles (live)

- Services tile **Vehicles** → full active fleet (`GET /api/get-vehicle-active-list`); header **Vehicles** / “Active fleet”
- Tap a vehicle → hub with **Maintenance** and **Trips** (no employee filter)
- Maintenance: `GET /api/get-vehicle-m-history/{id}` (jobs, parts, costs)
- Trips: `GET /api/get-trips-list` paginated, filtered to this vehicle (`vehicle_id` query + client-side). Chips: All, In transit, Delivered, Draft, Cancelled, Archived. Tap a trip → detail from the same object
- Host: `https://transport.peoplesitsolution.online` (override `--dart-define=TRANSPORT_API_BASE_URL=...`)
- Requires ZKTeco `vehicle.enabled=true`. See [VEHICLES_API.md](VEHICLES_API.md)

### Farm & Dealer (marketing)

- Services tile **Farms, Dealers and Markets** → hub sections Farms / Dealers / Markets (top **5** preview rows + compact Create / View all icon buttons on each title row) and Follow-ups
- Farm record: **Visit reports** and **Follow-ups** tabs + **Post a visit** (paper farm visit report). Dealer record: **Visits** and **Follow-ups** tabs + **Post a visit** (stock/order visit form). Market record: parties in that market
- Create forms collect the **full Phase-1 field set** the current marketing API accepts (v2.2.3+59). Farm visit report paper fields ship in **v2.2.3+60**. ID fields are type-to-search (`SearchableSelectField`)
- Live lists for `market_id` / parent party / `dealer_party_id` / `visit_id` (FK-checked). Demo catalog for ERP dealer, product, unit, assigned employee, breed, DOC/feed, shed, territory, and zone until live master APIs exist
- Party create: `employee_id` required; **Company** from Sales `GET /api/booking-person-books/form-data` (demo fallback if empty); farms can link parent dealer; products, photos
- Create forms **auto-fill GPS + address** (no Capture GPS / Check-in GPS buttons); dealer visits start `in_progress` with auto check-in; farm visit report auto-creates a completed survey visit when `visit_id` is omitted
- ZKTeco `/api/v1/mobile/marketing/*` including `GET /farm-surveys/{id}` and `visits/{id}/check-in|check-out` (no JWT); flag `marketing.enabled`
- Attachments stay photos only (`photos[]`). See [FARM_DEALER_MOBILE.md](FARM_DEALER_MOBILE.md) for endpoint keys and payloads

### Tabbed marketing hub (v2.3.0+93)

- **Farms, Dealers and Markets** is a three-tab page (Farms opens first) rather than three stacked cards; each tab shows one module's up-to-5 recent records
- **Follow-ups** stays as a tile below the tabs, reachable from all three
- Create and View all are **icon + text pills** ("Add farm" / "All farms", and so on) instead of icon-only squares with tooltips
- Party detail's **Post a visit** and **New follow-up** are pills as well, replacing a full-width button beside a 48 dp icon square
- New shared UI component `AppPillButton` (44 dp min height, filled or tonal)
- See [FARM_DEALER_MOBILE.md](FARM_DEALER_MOBILE.md#hub-layout)

### Detail-page Visits and Follow-ups tabs (v2.5.3-beta.1+9034)

- Farm and dealer detail pages hold their records in two tabs below **Post a visit** / **New follow-up**: the record list (**Visit reports** on farms, **Visits** on dealers) and a **Follow-ups** tab for that party
- The tab bar is pinned under the header (`NestedScrollView` + `SliverPersistentHeader`); each tab scrolls and pull-to-refreshes on its own, and a failed list load shows its own retry state inside the tab
- Follow-up rows reuse the hub list's row (shared `FollowupRow`); tapping an open one marks it completed with the same dialog, then reloads
- The dealer visit form no longer picks a **Sector** (the last place that did), and its `client_uuid` is a real UUID v4 — the old `mkt-<hex>` value made every dealer-visit save fail with a server error
- See [FARM_DEALER_MOBILE.md](FARM_DEALER_MOBILE.md#party-detail-tabs)

### Uploaded photos everywhere (v2.5.3-beta.1+9036)

- Every uploaded photo now shows where its record does: a **cover photo** on the hub grid tiles, a rounded **thumbnail** on party / market / visit / follow-up rows (and the party-detail tab rows), and the **Photos** strip on the party, market, visit and farm-survey detail cards
- Tap any photo for the full-screen zoomable view; a small badge counts records with more than one photo
- Photos come from the records themselves (farm/dealer/market posts, visits, farm reports, follow-ups) — inlined by the backend's list **and** detail endpoints, so lists load no slower
- Picking/uploading is unchanged: images are still compressed to WebP on the phone (`ImageUploadService`) and sent as `image[]` through `MarketingService.uploadAttachments`
- See [FARM_DEALER_MOBILE.md](FARM_DEALER_MOBILE.md#photos-across-the-app)

### Present and Absent figures corrected (v2.5.6)

The dashboard's Present and Absent tiles were under- and over-reporting the same days. Three causes are fixed:

- **Days before you joined are no longer counted.** The month used to be counted from the 1st even when you joined later, so every earlier working day was recorded against you as an absence. The count now starts on your joining date; if the date is unknown it still starts on the 1st, so it can never hide a real absence
- **A day you attended but the phone missed now counts as Present.** The attendance server reports one row per day with the in/out times, but leaves the day's *type* blank unless the office has a detailed record. Only the blank type was read, so a day with real punch times could be judged absent
- **A check-in without a check-out now counts.** A half punch is a day you turned up; it is no longer discarded for having only one side

Present and Absent are also shown together: if the server's day rows cannot be loaded, both tiles show `—` instead of one solid number beside a dash.

### Holidays and leave split out of absences (v2.5.4+123)

Holidays, approved leave and weekends were being counted against you as if you had missed the day.
Each day is now sorted into one of five outcomes — present, absent, leave, holiday or weekly off — and
the monthly figures read the way payroll does.

- A holiday from the company calendar shows under **Holiday** only. It is no longer added to the Absent figure
- A day you took approved leave shows under **Leave** only, and the Absent figure no longer includes it either. A holiday that falls inside your leave counts once, as a holiday, and does not use up a day of your leave
- Weekends (Friday and Saturday by default) appear in neither figure — they are simply days the company does not work. A day HRM marks as a weekend on another weekday is treated the same way
- If you work a holiday, the day shows as **Present** and the holiday count drops by one, so the same day is never counted twice
- Home, Attendance History and Attendance Report now use one shared calculation, so the same month no longer reads differently on two screens
- Today is not counted as an absence while the day is still running; a past working day you did not punch and have no reason for still shows as **Absent**

### Marketing list filters (v2.5.4+114)

One filter bar, one behaviour, on every marketing list — the hub's Farms, Dealers and Markets tabs, farms, dealers,
markets, the visits and follow-ups tabs of a farm/dealer, the party list inside a market, and the visit list.

- The marketing hub carries the bar on each of its tabs (status, type, area) with **one filter state per tab**, so
  narrowing Dealers does not follow the officer onto Markets. Type choices come from that tab's own pool
  (farm/farmer, dealer/outlet, product types).

- Pills, not stacked chip rows: `Filters` (with an active-filter count), then one pill per dimension that screen
  offers, then `Clear all` once anything is active. A pill shows its chosen value (`Status · active`,
  `Date · This week`) and animates into the tinted state; tapping it opens a bottom sheet for that dimension only,
  while the `Filters` pill opens all of them with a single Apply.
- Dimensions: **status** and **search** on every list; **type** (party type, product type, visit or survey type)
  where the entity has one; **date** (`All / Today / This week / This month / Custom` with an inclusive custom
  range); **area** (the employee's `ZoneScope` zones) where the rows carry a zone.
- Farms and dealers share one list widget, so a locked entry point (the hub's `All farms` / `All dealers` tiles)
  keeps its type through `Clear all` and does not report it as an active filter.
- Filtering is client-side over the payload each screen already holds — no list endpoint paginates and none
  supports a date range or a visit type, so no refetch happens on a filter change (the visit list still sends
  `status` to the endpoint because it always did).
- Option lists follow the data where the server does not fix it: a farm's visit-report statuses and types come
  from its own rows, as do dealer visit types and market product types.
- A filtered dead end says so ("No parties match these filters") and offers `Clear filters`; the genuine
  "nothing created yet" copy is unchanged and takes precedence when the list is truly empty.

### Offline guard redesign and faster detection (v2.5.4+119)

The offline screen now leads with a large animated signal mark instead of a big block of text, and the
app notices a dropped connection much sooner.

- The centrepiece is a large pulsing signal cluster — expanding rings around a cloud-slash mark with a slow
  orbiting dot — with the wording kept small beneath it. The screen reads as "the app is working on it"
  rather than as an error dialog.
- A drop is now detected in roughly **1.5-2 seconds** instead of up to 9. The check runs every 1.5 s, each
  connection attempt gives up after 0.8 s, and the confirming second check starts the moment the first one
  fails instead of waiting for the next cycle.
- A brief blip is still tolerated: one failed check never blurs the screen, only two in a row.
- Recovery is just as quick — the overlay clears within about a second of the connection returning.
- Motion is trimmed on devices with animations turned off, and the state is announced to screen readers.

### Offline guard (v2.5.4+118)

When the phone loses real connectivity, the app blurs itself instead of failing form by form.

- The screen goes blurry under a dark scrim and says **"Can't connect to the internet"**, with "Check your connection — this screen will close automatically when you're back online."
- **Nothing is tappable while it is up** — no taps, drags, keyboard focus or Android back press reach the screen behind it. There is no button to press and no way to dismiss it from the app.
- It **clears itself the moment the connection is back**. Your screen, its scroll position, anything already typed into a form and the route stack are all exactly where they were — nothing reloads.
- The check runs only while the app is open, and it tolerates a single dropped packet, so a brief blip on the move does not blur the screen.
- Recovery can also be triggered by getting closer to the backend rather than by the OS interface alone: a wifi network with a dead upstream counts as offline, because the app tests reachability rather than whether an interface exists.
- Dev builds that probe production hosts from an emulator or tunnel can turn the guard off with `--dart-define=CONNECTIVITY_GUARD_ENABLED=false`.

### Zone scoping (v2.3.0+92)

- Marketing lists, form pickers and dealer dropdowns are narrowed to the employee's zones. HRM returns `user.zoneId` as a **jsonb array**; the app resolves those ids against Sales `GET /api/get-zone` (public) for names and districts
- Multi-zone employees see the **union** of every assigned zone — there is no active-zone switcher. The marketing hub names the zones above the previews
- Rows are matched on zone id, zone **name**, or the districts of an assigned zone, so records created before zone tagging (`zone_id` NULL) are not hidden
- Zone ids are never compared across systems; only names are
- Post booking / Receive payment dealer lists are scoped by zone name
- No zones assigned, or the zone master unreachable → lists render unfiltered, as before
- See [FARM_DEALER_MOBILE.md](FARM_DEALER_MOBILE.md#zone-scoping)

### Post booking Zone dropdown (v2.2.3+44)

- Chicks **Zone** is a searchable dropdown from `GET /api/all-dealer-lists` `data.zoneList` (`id`, `zoneName`); selected `id` is posted as `cZoneId`
- No numeric Zone ID field. Product pick and submit stay blocked until a zone is selected (`Please select Zone first!`)
- Empty `zoneList` (server not deployed yet) shows a one-line helper; chicks booking cannot be posted until the list is live
- **Chicks posting is temporarily disabled (v2.5.4+110):** the whole chicks module (Zone dropdown included) is hidden from Post booking and `createBookingPersonBook` rejects `module: 'chicks'` until the `sales.chicksBooking.enabled` flag is on — the dropdown returns with the rest of the module when it is

### Receive payment & Post booking UX (v2.2.3+43)

- Receive payment follows the sales web create page (not the Quick Setting modal): labeled Payment For / rec type / receiver / invoice type / payment mode extras, ADD then SAVE
- POST fields aligned with web/DB: `paymentMode` 1–8, `paymentType` = bank id, `paymentFor` = type list; dealer vs employee `receiverId`
- Post booking is a separate screen (Feed vs Chicks); Post sale entry is disabled in the app (egg/fertilizer/liveBird/cullBird contract kept dormant for reintegration)

### Vehicles fleet hub (v2.2.3+48)

- Services → **Vehicles** is the full active fleet again. Tap a vehicle → **Maintenance** or **Trips** (unfiltered by logged-in user)
- Trips for that vehicle still come from `GET /api/get-trips-list` (client-filter by vehicle id)

### Vehicles trip list (v2.2.3+47)

- Services → **Vehicles** was briefly a trip list from Transport `GET /api/get-trips-list` (driver/helper = me). Replaced in **+48** by the fleet hub.

### Home Hours same-day duration (v2.2.3+46)

- Home **Hours** and weekly bars use `workedHoursOnDay`: if in/out timestamps fall on different calendar days, wall-clock times are rebased onto that day (10:43–14:21 → **3.6h**, not 27.6h)
- `mergeRecords` / `resolveTodayRecord` prefer in/out punches on the target calendar day over adjacent-day leftovers
- Pending **Update Check Out** with a checkout time already shown is unchanged (requested days can still update out)

### Face rounded frame (v2.2.3+54)

- Guide is a **rounded square** with L-corners on the same rect (no oval). Fill is judged against that frame
- Auto-capture still requires mapped height ≥ 70% of the guide and center inside a 12% inset

### Face guide single frame (v2.2.3+55)

- Registration and check-in show **one** centered rounded frame (dim cutout, border, L-corners, and capture progress share the same RRect)
- The previous faint outer progress track is gone; L-corners sit on the rounded path so they do not clip the camera card

### Face registration step advance (v2.2.3+56)

- A registration step advances only after the still capture is saved; live hold and still size now share the **16%** area floor (20% is a quality penalty only)
- Turned poses use a **4%** center inset (straight stays **12%**) so left/right/up/down are not treated as off-guide
- A rejected still capture keeps its error on screen for **2 seconds** instead of immediately repeating the angle instruction
- Guide height is **72%** of the preview (pixel-inset so it stays inside the camera card)

### Face overlay alignment (v2.2.3+57)

- Success tick is pinned to the **center of the rounded guide**
- Step badge, coaching, and check-in status sit in one horizontally centered strip **above** the guide. The location fix is fetched from the moment the screen opens, so the punch carries it without a wait; a punch without a fix is refused (`422 gps_required`). The background call (`POST /mobile/attendance-requests/{id}/location`) only sharpens the stored address afterwards. The face engine is warmed at app start so the capture screen is ready immediately.

### Check-in grace window (v2.5.4+112)

- A self check-in closes **15 minutes** after the employee's shift start. The dashboard refuses it before the camera opens, and the capture screen re-checks before submitting, so a screen left open past the deadline cannot post a punch either
- Check-out is **not** gated: the grace period is about arriving, not leaving
- The shift comes from `get-my-info` (`shift_start_time`, flattened by HRM). When HRM holds no approved facility or no shift row, the app **fails open** and lets the server decide — a missing rota never locks anyone out
- The refusal text is identical to the server's 422, so an employee sees one rule rather than an app message followed by a server message. Night shifts are handled the same way on both sides: a deadline more than 12 hours ahead is treated as yesterday's

### Preview tint outside the guide (v2.5.4+112)

- The whole camera preview outside the rounded guide now carries a **very light** layer in the same colour as the guide border (idle grey, orange while the face is off-position, teal when placed, green when verified), so the state is readable without looking at the border
- The guide square itself is **never filled**: the face window stays untouched. The dim under the tint dropped from 0.48 to 0.20 so the coaching strip above the guide stays legible; both alphas are constants in `face_capture_stage.dart`

### Bangla face capture (v2.5.4+112)

- Profile → Settings → **Face capture in Bangla** switches the whole check-in/check-out capture screen to Bangla: status and coaching lines, challenge names and instructions, the button labels and the error card
- Stored in `SharedPreferences` (`face_capture_bangla`), read once at startup, and applied to the next capture without a restart or a re-login
- Both capture screens follow the toggle: check-in/check-out **and** face registration (including its angle instructions, different-person dialog, progress labels and tips). Deep verification diagnostics (face-quality and sharpness reports) remain English — they are technical failure reports rather than placement guidance
- The coaching line asks for a Bengali font family behind Poppins, which has no Bengali coverage; without it those glyphs fall back to tofu on devices with a narrow fallback stack

### Searchable dropdown overlay on tap (v2.2.3+72)

- Searchable fields use a real overlay list (not Flutter Autocomplete), so options appear as soon as the field is tapped
- Empty query shows the full suggestion list; typing still filters; tap outside closes

### Searchable dropdowns open on tap (v2.2.3+71)

- Tapping a searchable field opens the options list immediately (no typing required)
- Tap outside or suffix arrow still collapses the drawer

### Visit photos, API-first forms, touch UX (v2.2.3+70)

- Fix marketing photo serving on ZKTeco; farm/dealer/market uploads show on detail pages
- Dealer vs market visit forms: distinct paper-style sections and product-line focus
- Company/sector/markets/parties from live APIs; products from Sales form-data when available; units demo
- Visit detail screen from dealer party list; tap outside collapses searchable dropdowns

### Farm visit detail photos and combined FCR (v2.2.3+68)

- Farm visit report detail shows uploaded photo thumbnails; tap to zoom
- Form merges Production% and FCR into one paper-aligned field

### Separate visit forms and farm autocomplete (v2.2.3+66)

- Farm visit report, dealer visit, and market visit are three separate screens and APIs
- Farm report: dealer info read-only; breed/DOC/etc. use typing-supported autocomplete dropdowns
- Market detail adds **Post a visit** with party picker in that market

### Markets hub purple panel fix (v2.2.3+64)

- Markets section uses purple (`AppColors.secondary`) instead of info blue so it no longer matches Dealers at low tint

### Hub colors, attendance layout, farm visit free-text (v2.2.3+63)

- Farms / Dealers / Markets hub sections each have a distinct tinted panel and left accent border
- Home Recent Attendance: status badge sits beside the weekday; check-in/out times no longer overlap the badge
- Farm visit report: free-text breed, DOC/feed, shed, curtain, floor, territory, zone with demo chips; editable farming years; unit hints (g/bird, grams, sq ft); visit type and temperature in `extra_data`

### Farms, Dealers and Markets hub previews (v2.2.3+61)

- Services tile and hub title renamed **Farms, Dealers and Markets**
- Each section: title row with compact **+** (create) and list (view all) icons; body shows up to 5 preview records
- Tap preview → record detail (farm visit report / dealer visit unchanged). Pull-to-refresh reloads previews

### Farm visit report and hub cards (v2.2.3+60)

- Hub: Markets / Dealers / Farms each have **Create** and **View all**; Follow-ups remains a row; FABs and the Visits tile are gone
- Farm **Post a visit** is the paper farm visit report (hatch/receiving, breed, DOC/feed, mortality math, shed, ratings, territory/zone). Submit is one `POST /farm-surveys`; backend creates the survey visit
- Dealer **Post a visit** stays the existing stock/order visit form
- Market detail lists parties filtered by `market_id`

### Farm & Dealer Phase-1 forms (v2.2.3+59)

- Market, party, visit, farm survey, and follow-up create screens send every field the current ZKTeco marketing API already accepts
- Type-to-search ID pickers: live markets/parties/visits; demo ERP dealers, products, units, employees; Sales companies/sectors with demo fallback
- Farm survey adds `survey_type`, `production_percent`, product/unit IDs, and extra numeric metrics (`LAND_AREA_ACRE`, fertilizer, eggs, pond area)
- Follow-up adds assigned demo employee, live `visit_id`, notes, and optional photos (`attachable_type=followup`)

### Face tick, keep-awake, map fullscreen (v2.2.3+58)

- Success tick is laid out with `Positioned.fromRect` on the same `faceGuideRect` the painter uses; registration’s **done** overlay uses that guide too
- Face registration and check-in hold a **wakelock** so the screen stays on until the capture screen is closed
- Geo Tracking has a **full-screen map** (layer switcher, zoom, and recenter stay); the exit control and system back return to the inset map

### Face oval fill (v2.2.3+53)

- Auto-capture waits until the live face **fills the oval** (mapped height ≥ 70% of the guide, center inside a 12% inset). Front-camera preview is X-mirrored to match the box.
- Image-area floor is **16%** (preferred **20%**); live centering **±20%**
- Still registration always requires centering (slightly looser for left/right/up/down)
- Shared helper: `lib/utils/face_guide_placement.dart`

### Face capture robustness (v2.2.3+52)

- Live and still captures share an **8%** minimum face-area ratio; faces under **10%** are not acceptable; live faces over **55%** are too close
- Missing camera frame size **fails closed** (no auto-capture)
- Check-in smile/blink require a **straight** pose before JPEG verify
- Shared `FaceCaptureStage`: full camera preview with one centered dimmed rounded frame (check-in no longer clips the preview to a face path)
- Missing or corrupt 192-dim templates prompt re-registration on Home, Check-in, and Profile (login is not blocked)

### Face capture timing (v2.2.3+45)

- Registration and check-in ignore auto-capture for **2 seconds** after the camera opens so the user can aim (`Position your face in the guide`)
- Target angles must be held for **5 frames (~1 s)**; smile needs **3 consecutive** smiling frames
- Missing ML Kit Euler angles are not treated as looking straight
- 0.6 s settle after each registration capture / check-in challenge before the next auto-capture can fire

### Face check-in & registration (v2.2.3+33)

- **Attendance sync fix (v2.2.3+33):** API in-only rows no longer inherit stale local checkout times; pending days with both in/out show **Update Check Out**; POST punch synthesizes a local record when the server omits `request`; checkout refresh retries up to 5× with backoff
- **Home day-complete UI (v2.2.3+31):** approved days hide punch buttons; pending days allow checkout update
- **Pull-to-refresh:** Home screen refreshes profile + attendance on swipe down
- **Home today merge (v2.2.3+29):** machine + Android punches for the same civil day collapse via `matchesCalendarDay` (any of `attDate` / in / out timestamps) and `mergeRecords` (earliest in, latest out)
- **Punch-priority calendar day:** `effectiveCalendarDay` prefers punch timestamps over `attDate` so mismatched `request_date` rows still group correctly
- **Dual Home fetch:** today-scoped list (`from`/`to` = today) merged with recent history for weekly chart
- **Optimistic preservation:** local punch in-time kept when post-punch API refresh returns incomplete rows (retry up to 3×)
- **Home times refresh:** list parser accepts ZKTeco `records` and HRM JWT `data` arrays; all list URLs are tried and merged (no stop on first empty 200)
- **Today resolution:** `effectiveCalendarDay` uses `attDate` or punch timestamps when date is missing; Home picks the best today row (prefer rows with times, highest id)
- **Optimistic punch UI:** successful POST returns `request` → Home applies immediately, then retries list refresh (3×, 400ms apart)
- Punch POST sends explicit local `attDate` (`yyyy-MM-dd`); `pending` status normalized to `requested` for subtitles
- **Approved vs pending:** Home subtitle shows *Approved* or *Pending approval* based on today's record status
- **Single check-in route:** Home guards against double-tap; only one `CheckInScreen` may be active (static route guard + opening lock)
- Successful punch auto-returns to Home after ~1.5s (or **Done**) with the punched record; Home refreshes from API after optimistic merge
- Live camera uses **image stream** (~5 FPS) with **NV21** on Android and **device-orientation-aware** ML Kit rotation
- Registration live path matches check-in: **placement + angle hold only**; strict quality runs on final `takePicture()` capture
- Live framing must **fill the centered rounded frame** (≥ 70% of guide height, plus ≥ 16% of the camera image); a distant face cannot look “in frame” because the preview is no longer clipped
- Early check-in verify uses single embedding pass; final match keeps robust 4-variant embedding

### Geo map (v2.2.3+51)

- Geo Tracking uses **native Google Maps** (`google_maps_flutter`)
- Layer switcher: **Standard** = `MapType.normal`, **Detailed** = `MapType.terrain`, **Satellite** = `MapType.hybrid` (imagery plus labels)
- Live marker, GPS accuracy circle, and recent-ping pins are unchanged
- Default zoom remains **17** live / **15** history
- Zoom **+ / −** controls and recenter are still available beside the map
- Full-screen toggle fills the screen with the map only; system back exits fullscreen first
- Requires Maps SDK for Android enabled on the Google Cloud key restricted to `com.pphl.employee_attendance`

### Payments hub (v2.3)

- **Dealer payments only:** live auth-wise payment-receive report (same host as Sales) — date chips, overall KPIs, module tabs (Egg…Other)
- **Receive dealer payment:** searchable bank, receiver, and payment type from `payment-setup-data`; rec type / payment for / invoice type remain numeric fields
- When `payment.enabled` is off: banner explains dealer report is disabled; open **Services → HR Benefits** for payslips and loans
- Dealer report errors: app shows sales JSON **`error`** field as headline (e.g. Bengali account-link text), English **action hint** as subtitle, amber banner for setup/422 (not generic red title)
- Eligibility: must be listed in `payment-setup-data` `employeeList` before report loads
- Feature flag alias: `feature.payment.enabled` ↔ `payment.enabled`
- Requires ZKTeco `payment.enabled=true` and endpoint `payment.authWise` for live dealer report/receive

### HR Benefits hub

- Dedicated Services tile: payslips, loans, loan payments, post payment, PF, mess deposit, compensation
- Demo payroll/loan data by default (`USE_PAYMENT_DEMO_DATA`); independent of dealer `payment.enabled`

### Forced OTA updates (v2.2.3+)

Full reference: [OTA_UPDATES.md](OTA_UPDATES.md)

- On cold start, `UpdateGate` checks `UPDATE_MANIFEST_URL` (GitHub raw `ota/manifest.json` on [ciphercall/rocket-launcher](https://github.com/ciphercall/rocket-launcher))
- The request carries a per-call `?ts=` query string: the feed is CDN-served and ignores `Cache-Control`, so without it a phone (or an ISP proxy) can keep reading the previous publish and a released build never appears. This was the cause of the "OTA not received" report on 2026-11-10
- **Profile → Check for updates** runs the check on demand and reports `installed N, latest M (channel …)` or the failure text. The cold-start gate itself stays silent on failure so an offline phone still opens
- A build whose Profile shows a 9000+ number is on the **beta** feed, which only reads `ota/beta/manifest.json` — production publishes never reach it
- APKs download from GitHub Release asset URLs in the manifest (public, no auth)
- When remote `version_code` > installed build: blocking **Update required** screen (`force_update: true` — no skip except offline on fetch errors)
- Download shows progress bar with size and percentage; interrupted downloads restart on next launch (no resume)
- After download: SHA-256 verified → system install dialog → relaunch via `MY_PACKAGE_REPLACED`
- **Publish:** double-click `Attandance_App/PUBLISH-OTA-UPDATE.cmd` (or `rocket launcher/PUBLISH-OTA-UPDATE.cmd`), enter release notes, wait ~3–5 min
- **First install** on each device: manual APK once (OTA-enabled baseline); all later releases are OTA-only
- Disable checks in dev: `--dart-define=UPDATE_CHECK_ENABLED=false`
- **Verified** on real device: v40 → v41 OTA, August 2026

### Endpoint configuration

- First launch: **Server Bootstrap** — enter ZKTeco base URL only
- Admin maps APIs in ZKTeco: **Settings → Mobile App API**
- Feature flags: `sales.enabled`, `payment.enabled`, `vehicle.enabled`, `geo.tracking.enabled`, `marketing.enabled`
- Per-user HRM role permissions also gate modules and actions — see [PERMISSION_ACCESS_CONTROL.md](./PERMISSION_ACCESS_CONTROL.md). The two compose: a module needs **both** its flag on **and** the permission granted.
- Sales reporting defaults live; Payments remain demo until dart-define flip

---

## Build

```powershell
# Build number only (+N); keep marketing version
powershell -ExecutionPolicy Bypass -File .\scripts\build-dev-tunnel-apk.ps1

# Minor marketing bump: 2.2.1 -> 2.2.2 (+N also increments)
powershell -ExecutionPolicy Bypass -File .\scripts\build-dev-tunnel-apk.ps1 -UpdateLevel Minor

# Medium: 2.2.1 -> 2.3.1
powershell -ExecutionPolicy Bypass -File .\scripts\build-dev-tunnel-apk.ps1 -UpdateLevel Medium

# Major: 2.2.1 -> 3.2.1
powershell -ExecutionPolicy Bypass -File .\scripts\build-dev-tunnel-apk.ps1 -UpdateLevel Major

# Emulator x86_64
powershell -ExecutionPolicy Bypass -File .\scripts\build-dev-tunnel-apk.ps1 -Emulator -UpdateLevel Build
```

`build-dev-tunnel-apk.ps1` always increments the Flutter build number (`+N`). Optional `-UpdateLevel`:

| Level | Marketing change | Example |
|-------|------------------|---------|
| `Build` (default) | unchanged | `2.2.1+8` → `2.2.1+9` |
| `Minor` | bump patch `Z` | `2.2.1` → `2.2.2` |
| `Medium` | bump middle `Y` (keep `Z`) | `2.2.1` → `2.3.1` |
| `Major` | bump major `X` (keep `Y.Z`) | `2.2.1` → `3.2.1` |

Profile → About shows live `v{version}+{buildNumber}` via `package_info_plus` (logical `+N`; split-per-ABI APKs encode Android `versionCode` as `abi*1000+N`).

Live payments:

```powershell
flutter build apk --release --dart-define=USE_LOCAL_TUNNEL_BACKENDS=true --dart-define=USE_PAYMENT_DEMO_DATA=false --split-per-abi --target-platform android-arm,android-arm64 --no-tree-shake-icons --obfuscate --split-debug-info=build/app/outputs/symbols
```

Force sales reporting demo:

```powershell
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 --no-tree-shake-icons --obfuscate --split-debug-info=build/app/outputs/symbols --dart-define=USE_SALES_DEMO_DATA=true
```

Version: **2.2.x** (marketing + build bumped via tunnel script `-UpdateLevel`)
