# Dual-Destination SOS — Implementation Report

**Project:** ZELDA / Women Safety Guardian
**Date:** 2026-12-04
**Scope:** one SOS case → control center **and** nearest registered police station, each with independent delivery, acknowledgement, status and dashboard.

---

## 1. What changed

| Layer | Change |
|---|---|
| Database | New `police_stations` table, new `sos_notifications` delivery ledger, new assignment/station columns on `sos_cases` |
| Server | Station authentication, nearest-station assignment, dual-destination dispatch, station portal API, admin station CRUD, dual-destination Socket.IO rooms and replay |
| Control-center client | Station assignment panel, delivery/ack ledger, socket live updates, station admin page, station login tab |
| Station client | New dashboard + case detail (acknowledge, status lifecycle, evidence, timeline, live location) |
| Mobile app | **No changes required** — the existing Flutter SOS flow still creates one case; the server adds the second destination |
| Ship tree | `deploy/` rebuilt from source and re-hardened; client `dist` rebuilt and re-hardened |

The existing SOS flow, countdown, cancellation, recording, evidence upload, control-center dashboards, auth and APIs are unchanged. The second destination is additive.

---

## 2. Architecture

```
Flutter app ──POST /api/sos──► sos_cases (one row, one SOS ID)
                                   │
                                   ├─ assignment: nearest active police_stations row (Haversine)
                                   │
                                   ├─ sos_notifications: CONTROL_CENTER  (destination_id = 0)
                                   └─ sos_notifications: POLICE_STATION  (destination_id = station_id)
                                            │
                     Socket.IO room control_center        Socket.IO room station_<id>
                     + REST /api/sos                      + REST /api/police-stations
```

- **One case, one ID.** Both destinations reference the same `sos_cases.id`; no second case is created.
- **Delivery is a ledger, not a broadcast.** `sos_notifications` records per-destination `delivery_status`, `attempts`, `last_error`, `delivered_at`, `acknowledged_by`, `acknowledged_at`.
- **Delivery ≠ acknowledgement.** Socket `case:received` (or the station opening the case) marks delivery only. A station acknowledgement sets `station_status = ACKNOWLEDGED`, `station_acknowledged_at` and the station ledger row; the control-center row stays independent until a control-center user acknowledges it.
- **Assignment is fail-open.** Station lookup, assignment or notification failure never blocks SOS creation. The case is still stored and the control center is still notified.
- **DB is the source of truth.** Socket events are hints; both dashboards refetch over REST and keep polling as a fallback.
- **Station identity comes only from the signed JWT.** No station ID is accepted from a request body or query for authorization.

---

## 3. Data model

### 3.1 `police_stations`

`id`, `station_id` (human-readable), `station_name`, `station_code` (unique), `district`, `address`,
`latitude`, `longitude`, `contact_number`, `email` (unique), `password_hash` (bcrypt),
`is_active`, `erss_station_id`, `created_at`, `updated_at`.

- Only `is_active = true` stations are eligible for assignment or login.
- Passwords are bcrypt-hashed; `password_hash` is never returned by any API.
- Coordinates are stored as `numeric` and validated to lat −90..90 / lng −180..180.

### 3.2 `sos_cases` additions

| Column | Meaning |
|---|---|
| `assigned_station_id` | FK to `police_stations.id`, nullable |
| `assignment_status` | `assigned` / `unassigned` |
| `assigned_at` | assignment timestamp |
| `assigned_distance_m` | straight-line distance in metres |
| `station_status` | station lifecycle: `NEW`, `ACKNOWLEDGED`, `OFFICER_ASSIGNED`, `RESPONDING`, `RESOLVED`, `CLOSED` |
| `station_acknowledged_at` | first station acknowledgement |
| `last_location_at` | last live-location update |

Legacy `status` (`Pending` / `In Progress` / `Resolved`) is preserved for the existing control-center flow.

### 3.3 `sos_notifications`

`id`, `sos_id` (FK, cascade), `destination_type` (`CONTROL_CENTER` | `POLICE_STATION`),
`destination_id` (`0` for control center, station id otherwise), `delivery_status`
(`PENDING` | `DELIVERED` | `FAILED`), `attempts`, `last_error`, `delivered_at`,
`acknowledged_by`, `acknowledged_at`, `created_at`, `updated_at`.

Unique index on `(sos_id, destination_type, destination_id)` makes retries idempotent.

Migration: `deploy-stage/server/sql/migrations/2026-12-04_dual_destination_sos.sql`
Fresh install: `deploy-stage/server/sql/schema_neon.sql` (already includes all of the above).

---

## 4. Nearest-station assignment

`deploy-stage/server/services/registeredStationService.js`

1. Parse and validate the SOS latitude/longitude. Invalid or missing → `unassigned` (`invalid_coordinates`), case still created.
2. Load every `police_stations` row with `is_active = true` (no hardcoded coordinates, no IP geolocation).
3. Compute Haversine distance with **R = 6371 km**.
4. Select the shortest distance; ties break deterministically on the lowest station `id`.
5. Persist `assigned_station_id`, `assignment_status`, `assigned_at`, `assigned_distance_m`.
6. No active stations / lookup failure → `unassigned` (`no_active_stations` / `lookup_failed`), control-center-only delivery, case still succeeds.

The lookup is wrapped so no failure can abort SOS persistence.

---

## 5. APIs

### 5.1 Station portal — `/api/police-stations`

| Method | Path | Auth | Purpose |
|---|---|---|---|
| POST | `/login` | public (strict limiter) | Email + password → station JWT (12 h). Same 401 for unknown email and wrong password. Inactive stations are refused. |
| GET | `/profile` | station | Own station record |
| GET | `/cases?status=&limit=` | station | Cases where `assigned_station_id = JWT station id`; returns `{ cases, counts }` |
| GET | `/cases/:sosId` | station | Own case detail + own notification rows only |
| PUT | `/cases/:sosId/acknowledge` | station | Sets `ACKNOWLEDGED` + station ledger ack |
| PUT | `/cases/:sosId/status` | station | Body `{ stationStatus, closureReason? }`; validated lifecycle; `CLOSED` cannot reopen |
| GET | `/cases/:sosId/notifications` | station | Own delivery/ack rows only |
| GET | `/cases/:sosId/timeline` | station | Case audit timeline |

Every route scopes by `req.station.id` from the verified JWT. The public station directory endpoints (`/list`, `/nearby`) remain public and are mounted after the portal router.

### 5.2 Admin — `/api/admin/police-stations`

Admin JWT required. Mounted **before** `/api/admin` so it is not shadowed.

| Method | Path | Purpose |
|---|---|---|
| GET | `/` | List + search + active filter + counts |
| GET | `/:id` | Detail |
| POST | `/` | Create station (name, code, district, address, lat, lng, email, password) |
| PUT | `/:id` | Partial update; optional password change |
| PUT | `/:id/status` | `{ isActive: boolean }` |
| POST | `/:id/reset-password` | `{ password }` |

Validation: `stationCode` 2–32 chars `[A-Za-z0-9][A-Za-z0-9_-]{1,31}`; password ≥ 8; email unique; duplicate code/email → 409.

### 5.3 Control center — additive fields on existing `/api/sos`

- List and detail responses now include `assignedStationId`, `assignedStationName`, `assignedStationCode`, `assignmentStatus`, `assignedAt`, `assignedDistanceM`, `stationStatus`, `stationAcknowledgedAt`, `lastLocationAt`, `stationDeliveryStatus`, `stationDeliveryAcknowledgedAt`.
- `GET /api/sos/:id` returns `{ case, notifications }` (both destinations).
- `PUT /api/sos/:id/acknowledge` acknowledges the **control-center** ledger row only.
- `GET /api/sos/:id/notifications` lists the delivery ledger.
- `PUT /api/sos/:id/location` now accepts an active case after station acknowledgement (the legacy `status` moves to `In Progress`); it rejects only `Resolved`/`Closed` legacy status or `RESOLVED`/`CLOSED` station status.

---

## 6. Socket.IO contract

- Rooms: `control_center`, legacy `police`, `station_<stationId>`.
- Auth: JWT in `handshake.auth.token` (or `query.token` / `Authorization`). Station tokens must be `kind: 'station'`, `role: 'POLICE_STATION'`, valid `stationId`; the station must still be active.
- Police/admin join `control_center` + `police`. A station joins only its own room.
- Events: `new_case`, `case_updated`, `location_updated`, `case_acknowledged`, `case_status_changed`, `sos_assignment_updated`.
- Delivery confirmation: client emits `case:received` with `{ sosId }`; only that destination's ledger row becomes `DELIVERED`.
- Reconnect: a station with undelivered notifications receives replay of pending `new_case` payloads with `replayed: true`.
- Retry: a 30-second sweep re-emits pending station notifications; after 5 attempts the row stays `PENDING` with `last_error` (or `FAILED`).
- REST polling remains in both dashboards, so a missed socket event never loses a case.

No cross-station leakage: emit helpers target `control_center` plus the single `station_<assignedStationId>` room; the station case queries filter on `assigned_station_id` in SQL.

---

## 7. Client UI

### Control center (existing React app)

- **Login** now has `Control Center` / `Police Station` tabs. Station login posts to `/api/police-stations/login` and stores a station principal (`role: POLICE_STATION`, `kind: station`).
- **PoliceDashboard** keeps its 10 s poll and adds a socket subscription. Each case card shows the assigned station name/code/distance, station case status, station delivery status and station ack state; unassigned cases show an amber “control center only” notice.
- **CaseDetails** adds a full-width **Station Assignment** card: assigned station, distance, assigned time; delivery ledger with control-center delivery, control-center ack, station delivery, station ack, station case status and last location. A control-center acknowledge action sets its own ledger row.
- **Admin → Stations** (`/admin/stations`): search, counts, create/edit modal, activate/deactivate, password reset.
- **Navbar**: station dashboard link for station principals; `Stations` link for admins.

### Police station

- **StationDashboard** (`/station`): station identity, counts by station status, status filter, assigned case list, NEEDS ACK indicator, acknowledge / responding / resolve actions, map, 15 s poll + sockets.
- **StationCaseDetails** (`/station/cases/:id`): reporter contact, received/last-location times, live map, distance, acknowledge, full status lifecycle with closure reasons, evidence playback + SHA-256, case information, timeline. `CLOSED` disables further updates.

Routes are role-gated; station principals are redirected away from control-center routes and vice versa.

---

## 8. Setup

### 8.1 Environment

Use `deploy-stage/server/config/config.env` (or environment variables) with at least:

```
PORT=5000
DATABASE_URL=postgres://user:pass@host:5432/db?sslmode=require
DB_SSL=true
JWT_SECRET=<secret>
CORS_ORIGINS=<comma-separated origins>
```

B2/Supabase/email values are only needed for the features that use them. `config.env` takes precedence over process environment in this codebase.

### 8.2 Install and migrate

```powershell
cd deploy-stage\server
npm install
npm start
```

On boot the server runs `initDB()` then `runMigrations()`, which applies:
`2026-11-03_offline_sos_sync.sql` and `2026-12-04_dual_destination_sos.sql`.
If a migration fails the process exits non-zero; fix the DB and restart.

For a fresh database, load `sql/schema_neon.sql` instead.

### 8.3 Provision the first station

1. Start the server and sign in to the control center as an admin.
2. Open **Admin → Stations → New Station**.
3. Enter station name, code, district, address, latitude, longitude, contact number, email and a password of at least 8 characters.
4. The station can now sign in at `/login → Police Station`.

There is no station self-registration and no public write endpoint.

### 8.4 Client

```powershell
cd Zelda_Dynamic_voice\zelda1\client
npm install
npm run build
```

`vite.config.js` proxies `/api`, `/uploads` and `/socket.io` to `http://localhost:5000` in development.

---

## 9. Deployment

### 9.1 Server

Ship the hardened tree:

```
deploy\server\      ← hardened server (never edit bytes)
deploy\website\     ← hardened static website
deploy\SHA256SUMS.txt
deploy\.bla-harden-meta\
```

On the target host: copy the tree, run `npm install --omit=dev`, set production `config.env`, start with `node index.js`. The hardened `index.js` performs a self-seal integrity check over its siblings at load; any byte edit fails startup. Do not reformat, append or patch hardened files.

If the React client is served by this server, place the hardened build at `client\dist` **next to** the server directory (the code resolves `../client/dist`). Otherwise host `dist` on a static host and point API calls at the server origin.

### 9.2 Client build

Hardened files currently in `Zelda_Dynamic_voice\zelda1\client\dist`:

| File | Bytes | SHA-256 |
|---|---:|---|
| `index.html` | 121,810 | `35FEE5D5A39719B0FD6FE4E52401AC0959C8C410F42F18517B0930CE4D64698A` |
| `assets/index-CP7XiwV6.js` | 20,100,959 | `AAF6B03CBDC254BB855CE7E112071DFF9D29CD1B7D83297B57DC0D83CE90CF8B` |
| `assets/index-DhhIaRD-.css` | 54,023 | `06B1C46438464703957FAB93DEC43936C79564AE457DAF3E7AA0ED94526C6969` |

BLA run: `bla-run-e4eb464ab3da0e8d216dae54`, intensity `maximum`, 2 artifacts, score 92. The CSS is not protected (BLA does not classify it) — same as the previous ship.

Every `npm run build` regenerates an unprotected `dist`; re-harden after each build.

### 9.3 Hardened server tree

- Rebuilt from `deploy-stage` after the final source edits.
- 39/39 artifacts hardened at `bankrupt`, `self_seal` + `sidecar_entangle`; run `bla-run-30c2065433ea89d7fcd6694d`.
- `deploy/SHA256SUMS.txt`: **58 files, 20,366,940 bytes** (node_modules excluded).
- Boot smoke test: DB connected, migrations applied, `GET /api/health` → 200 `{"status":"ok",...,"config":{"db":"connected","email":"not configured"}}`.

To regenerate after source changes: harden `deploy-stage`, then overlay `deploy-stage\.bla-harden\server` and `...\website` onto a fresh plaintext copy of `deploy/`, replace `.bla-harden-meta`, regenerate `SHA256SUMS.txt`, and re-run the boot/health probe. Never restart from the hardened output.

---

## 10. Test results

### 10.1 Unit — nearest-station selection

```powershell
cd deploy-stage\server
$env:NODE_ENV='test'
node --test test\registeredStationService.test.js
```

**7 / 7 pass.** Haversine R=6371 and 111.19 km/degree, coordinate validation, parser rejects empty/blank/non-numeric, nearest selection, deterministic lowest-id tie-break, empty input, invalid station coordinates skipped.

### 10.2 Integration — assignment, ledger, isolation

```powershell
$env:NODE_ENV='test'
$env:TEST_DATABASE_URL='postgresql://postgres@127.0.0.1:55432/zelda_test'
node --test test\dualDestination.integration.test.js
```

**1 / 1 pass** (89 ms). Applies the real migration, then checks: nearest station assignment, one SOS row, exactly one control-center and one station ledger row after retried `ensureNotifications`, independent delivery/ack, cross-station read isolation, inactive station excluded, all-inactive → `unassigned`.

The test only touches its own `TEST-*` / `test-dual@example.test` rows and never the staging database.

### 10.3 End-to-end — real HTTP + real sockets

Requires a running server (`localhost:5000`) and a Throwaway database.

```powershell
# terminal 1
$env:NODE_ENV='test'; $env:TEST_DATABASE_URL='postgresql://postgres@127.0.0.1:55432/zelda_test'
node index.js

# terminal 2
cd deploy-stage\server
$env:NODE_ENV='test'; $env:TEST_DATABASE_URL='postgresql://postgres@127.0.0.1:55432/zelda_test'
node test\e2e.dual.mjs
```

**32 / 32 checks pass**, against both the source server and the hardened `deploy/server`:

| # | Scenario | Result |
|---|---|---|
| 1 | One SOS case created, single ID | pass |
| 2 | Nearest registered station selected (Haversine, < 100 m) | pass |
| 3 | Control center and assigned station receive the same SOS ID | pass |
| 4 | Live location reaches both destinations and persists `lastLocationAt` | pass |
| 5 | Far station is excluded from lists and gets 404 on detail | pass |
| 6 | Station ack does not acknowledge the control-center ledger row | pass |
| 7 | Control-center delivery and station delivery are independent | pass |
| 8 | No active station → SOS still 201, `unassigned`, control-center-only ledger | pass |
| 9 | Reconnect replays pending `new_case`; `case:received` marks delivery | pass |
| 10 | Existing SOS flow, auth, evidence and control-center APIs still work | pass |

Also covered: wrong station password → 401, inactive station login refused, station status lifecycle to `RESPONDING` with `case_status_changed`, invalid coordinates → still 201 with `invalid_coordinates`, admin station create/list.

### 10.4 Client build and smoke

- `vite build`: 169 modules, `dist/index.html` 0.48 kB, CSS 54.02 kB, JS 594.57 kB (gzip 172.84 kB) before hardening.
- Hardened client served statically: `/` → 200, redirects to `/login`, control-center form renders, station tab renders “Station Email / Sign In to Station”. The only console errors are the pre-existing missing `/vite.svg` favicon (the repo never contained `public/vite.svg`); no bundle or runtime error.
- Playwright page title: “Women Safety Guardian”.

---

## 11. Known limitations

1. **Straight-line distance.** Haversine is used, not road routing. A station across a river can be “nearest”; the requirement specified Haversine.
2. **Flutter has no station UI.** Station responders use the web dashboard. The mobile app was not modified, so no APK rebuild/reinstall is needed. Installing an APK on the connected device requires explicit operator permission because another app is present.
3. **No push notifications.** Delivery is Socket.IO plus REST polling. A station that is offline for longer than the retry window sees the case when it next loads the dashboard; the ledger keeps the pending row and replays on reconnect, but there is no SMS/email/push gateway for stations.
4. **Delivery is transport-level.** `DELIVERED` means a socket/hTTP listener confirmed receipt, not that a human read it. Human acknowledgement is tracked separately.
5. **Station accounts are admin-provisioned.** No self-registration, no station-side password reset; an admin resets it.
6. **Retry is bounded.** Five attempts per notification; rows remain `PENDING` with `last_error` for inspection. There is no dead-letter queue.
7. **Hardened client size.** The hardened bundle is ~20 MB (maximum intensity). This is the protection trade-off; use a lower intensity or exclude the bundle if load time matters.
8. **`config.env` precedence.** The file overrides process environment, so production values must be written into the deployed `config.env` (or the loader changed). The shipped file still contains staging secrets — replace it before public deployment.
9. **Migration is startup-blocking.** A failed migration exits the process; there is no online/zero-downtime migration path.
10. **Integration test needs `TEST_DATABASE_URL`.** It cannot run against the shipped staging DB and is skipped without that variable.
11. **Favicon 404.** Pre-existing; `public/vite.svg` was never in the repository.

---

## 12. Files

**Server (`deploy-stage/server`)**

- `sql/migrations/2026-12-04_dual_destination_sos.sql`
- `sql/schema_neon.sql`
- `db.js` (test DB override)
- `services/registeredStationService.js`
- `services/notificationService.js`
- `middleware/stationAuth.js`
- `socket.js`
- `routes/stationPortal.js`
- `routes/adminPoliceStations.js`
- `routes/sos.js`
- `index.js`
- `test/registeredStationService.test.js`
- `test/dualDestination.integration.test.js`
- `test/e2e.dual.mjs`

**Client (`Zelda_Dynamic_voice/zelda1/client/src`)**

- `services/api.js`, `services/socket.js`
- `context/AuthContext.jsx`
- `App.jsx`, `components/Navbar.jsx`
- `pages/Login.jsx`, `pages/PoliceDashboard.jsx`, `pages/CaseDetails.jsx`
- `pages/StationDashboard.jsx`, `pages/StationCaseDetails.jsx`, `pages/AdminStations.jsx`
- `vite.config.js`

---

## 13. Live deployment record

**Target:** `https://zelda-api-kbtl.onrender.com` (Render service `zelda-api-kbtl`, free plan, Oregon).
**Repo Render watches:** `https://github.com/bragee7/z111111`, branch `main` (render.yaml is the source of this binding — it is **not** `zyracmt/zelda_giri_fully_finished`).

**Shipped commit:** `3f6db4a` — `feat(sos): dual-destination dispatch to nearest registered police station`
**Previous live commit:** `2c071e8`.

### What was deployed

- Plain source (not hardened bytes) to match existing live practice and keep the free-tier bundle small.
- `deploy-stage/server` → repo `server/`, excluding `config.env`, `node_modules`, `uploads`, `logs`, `test`, `*.log`. Render supplies secrets from its dashboard environment.
- Client `src` mirrored, `package.json` / `package-lock.json` / `vite.config.js` / `index.html` / tailwind + postcss configs synced, then a fresh plain `vite build` in the clone so `client/dist` matches the new source.

```
client/dist/index.html                 481 B
client/dist/assets/index-CP7XiwV6.js   594,803 B
client/dist/assets/index-DhhIaRD-.css   54,023 B
```

The earlier live build referenced `index-BUnYVAnx.js` (513,166 B) and `index-DQ1jWAls.css`, which are removed in the new commit.

### Post-deploy verification (all against production)

| Check | Result |
|---|---|
| `GET /api/health` | 200 `{"status":"ok",…,"db":"connected","email":"configured"}` |
| `GET /police` | 200, references `/assets/index-CP7XiwV6.js` + `index-DhhIaRD-.css` |
| `GET /assets/index-CP7XiwV6.js` | 200, 594,803 bytes |
| UI render at `/police` → `/login` | Control Center / Police Station tabs present (new build) |
| `POST /api/police-stations/login` `{}` | 400 `Email and password are required` — station portal mounted |
| `POST /api/police-stations/login` bad credentials | 401 `Invalid station credentials` — `police_stations` table exists, so the startup migration applied |
| `GET /api/admin/police-stations` | 401 `No token provided` — admin station API mounted |
| `GET /api/police-stations/profile` | 401 `Authentication required` — per-route station auth active |
| `GET /api/sos`, `GET /api/preferences` unauthenticated | 401 `No token provided` — existing APIs unchanged |
| `GET /api/police-stations/list` | 502 `Police station directory unavailable: ERSS timeout` — pre-existing external-upstream failure in the legacy OSM/ERSS directory route, unrelated to this change |
| Remote `main` HEAD | `3f6db4a` matches the pushed commit |

### Operational notes

- Migrations run at boot, so `2026-12-04_dual_destination_sos.sql` applied to the production database on the first restart. The migration is idempotent (`CREATE TABLE IF NOT EXISTS` / `ADD COLUMN IF NOT EXISTS`) and was previously proven against a database that already had the full `schema_neon.sql` shape.
- No police station exists in production yet. Until an admin registers one under `/admin/stations`, every SOS is assigned `unassigned` and delivered to the control center only — which is the specified fallback, not an error.
- The hardened distribution tree at `deploy/` is unchanged and still the artifact for self-hosting; the Render deployment carries plain source.
- Rollback: `git revert 3f6db4a` (or redeploy `2c071e8`) and Render rebuilds. The added columns/tables are additive and need no rollback for the old code to run.

---

## 14. Station registry — 1,317 Tamil Nadu stations loaded

The second destination is only real if the registry has stations in it. Production was empty, so the ERSS export already shipped inside the mobile app was imported.

**Source:** `Zelda_Dynamic_voice/zelda1/mobile/assets/tn_stations.json.gz` — `{source: "ERSS / SOS_MEAP police-station-list + police-station-locator", generated: "2026-10-21T16:48:25.767Z", count: 1317}`. Fields per station: `id, name, district, city, address, phone, lat, lng`.

**Seed file:** `server/sql/seed/tn_stations.json` (264 KB, compact). Regenerable from the app asset; committed so a fresh environment can be seeded without the mobile tree.

| Property | Value |
|---|---|
| Stations | 1,317 |
| Districts | 46 |
| Rows with real ERSS coordinates | 1,217 |
| Rows that arrived with `lat:null,lng:null` | 100 |
| Station code | `TN-<erssId>` (≤7 chars, always valid against `^[A-Za-z0-9][A-Za-z0-9_-]{1,31}$`) |
| Email | `tn<erssId>@guardian.com` |
| Initial password | `[redacted-rotate-me]` (shared; reset per station with `POST /api/admin/police-stations/:id/reset-password`) |
| `erss_station_id` | the source `id` |

### Bulk import endpoint

`POST /api/admin/police-stations/import` — admin JWT required.

```jsonc
{
  "stations": [ { "stationName": "...", "stationCode": "TN-51", "district": "...",
                  "address": "...", "latitude": 13.08, "longitude": 80.29,
                  "contactNumber": "...", "erssStationId": "51" } ],
  "password": "[redacted-rotate-me]"     // hashed once, reused for every row
}
```

- Max 5,000 rows per request; each row passes the same `validatePayload` as single create, so a bad row is reported, never silently dropped.
- One bcrypt hash (cost 12) for the whole batch — hashing per row would exceed the request budget at this scale.
- `INSERT … VALUES` in chunks of 150 with `ON CONFLICT (station_code) DO UPDATE`, returning `(xmax = 0) AS inserted` to count created vs updated. Re-running is safe and is the supported way to refresh coordinates.
- An existing `password_hash` is never overwritten by an import.
- Response: `{message, submitted, created, updated, rejected[], rejectedCount, failed[], failedCount}`.

**Body limit:** the production server's JSON parser rejects bodies above ~100 KB. The full 1,317-row payload is ~330 KB, so it is sent in six batches of 250. First attempt at one batch returned `413 Payload Too Large`.

**Result:** `{"created": 1317, "updated": 0, "rejectedCount": 0, "failedCount": 0}` in ~19 s, then a second run to refresh coordinates: `{"created": 0, "updated": 1317, …}`.

### Coordinates for the 100 rows that had none

The export shipped 100 metro-commissionerate stations without coordinates (Chengalpet 20, Avadi City 30, Tambaram City 25, Coimbatore City 20, Madurai City 2, Salem City 1, Tiruppur City 1, Villupuram 1). Four passes were run, each recorded in a `geocode` field per row:

| `geocode` | Count | Meaning |
|---|---|---|
| *(absent)* | 1,217 | true ERSS coordinates, untouched |
| `osm` | 13 | matched to a real OpenStreetMap `amenity=police` node inside the city bounding box (Overpass, token-overlap name match ≥ 0.8) |
| `exact` / `loose` | 10 | Photon / Nominatim locality match, inside the district |
| `approximate` | ~54 | district or city centroid plus a deterministic 137.508° golden-angle offset at 0.013° (~1.5 km) so stations in one district do not collapse onto a single point |
| `centroid-fixed` | 23 | first-pass match landed 25–480 km from its own district centre; snapped back onto the centroid |

**Validation rule applied:** every geocoded row is checked against its district reference centre — 30 km for `* City` commissionerate units, 60 km for full districts. Anything outside is snapped. Current outlier count: **0**.

**Honest limitation:** ~87 of 1,317 stations (6.6%) are accurate to the district or city centre, not to the station gate. Nearest-station routing is correct at the district level for those and can pick the wrong *adjacent* station within a metro area. Every such row is identifiable by `geocode IS NOT NULL AND geocode <> 'osm'`, so a survey team can replace them one by one with `PUT /api/admin/police-stations/:id` without touching the other 1,230.

### REST reads now count as delivery (commit `4f08691`)

The first live probe exposed a real gap: a station that polls `/api/police-stations/cases` had received the case — it rendered it — but the ledger still said `PENDING` because only the socket `case:received` ack marked delivery. A dashboard that never connects a socket would have shown every case as undelivered forever.

`markDeliveredBatch(sosIds, destinationType, destinationId)` was added to `services/notificationService.js`:

```sql
UPDATE sos_notifications
   SET delivery_status = 'DELIVERED', delivered_at = NOW(), attempts = attempts + 1,
       last_attempt_at = NOW()
 WHERE sos_id = ANY($1::int[])
   AND destination_type = $2
   AND destination_id = $3
   AND delivery_status <> 'DELIVERED'
```

The `delivery_status <> 'DELIVERED'` guard is what keeps a 10-second poll from inflating `attempts` to hundreds. It is called from:

- `GET /api/police-stations/cases` → all returned case ids, `POLICE_STATION`, station id
- `GET /api/police-stations/cases/:sosId` → that case, same destination
- `GET /api/sos` and `GET /api/sos/:id` → `CONTROL_CENTER`, destination id 0, **only when the caller is `police` or `admin`**

That role gate matters: a citizen opening their own case is not the control center receiving it, and must not flip that destination's ledger row.

Verified live on SOS 21: `delivery_status: DELIVERED`, `delivered_at: 2026-12-04T09:51:46.934Z`, `attempts: 1` — after REST reads alone.

### End-to-end result on production

| Step | Result |
|---|---|
| Admin login | 200 |
| Throwaway `role: user` account created | 201 |
| `POST /api/sos` 419 m from `TN-51 B1 North Beach PS` | 201 |
| Assignment | `assignedStationId: 1170`, `assignedStationCode: TN-51`, `assignmentStatus: assigned`, `assignedDistanceM: 419` |
| Station login (`tn51@guardian.com`) | 200 |
| `GET /api/police-stations/cases` | 1 case, `stationStatus: NEW` |
| Station detail | 200, notifications array scoped to its own destination only |
| Delivery after REST read | `DELIVERED`, `attempts: 1` |
| Control-center view of the same case | sees `assignedStationCode: TN-51`, `assignmentStatus: assigned` |
| Throwaway user deleted | 200, cascaded 1 user + 1 case + 3 audit rows |

### Known cosmetic gap

`GET /api/admin/cases/:id` does not select `assigned_station_code` / `assignment_status`, so the admin case endpoint shows them as `n/a`. `/api/sos/:id` — what the control-center UI actually calls — returns both. No functional impact.
