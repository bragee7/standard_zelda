# ZELDA_Giri — Repository Analysis

**Analyzed:** 2026-10-28
**Scope:** entire `D:\br_project\Zelda_Giri` tree plus the 11 MB `new session.md` build transcript
**Repository state:** single commit `3f219b3`, clean working tree, 253.9 MB total

---

## 1. Executive summary

This repository is not one project. It contains **four distinct artifacts and one build log** that together document the journey from a reverse-engineered Tamil Nadu Police app to an offline-capable women's safety app:

1. **`full_reverse/`** — reverse engineering of the original **Kaaval Uthavi** Android app.
2. **`features/`** — the same decompiled source reorganized by feature, plus a secrets inventory.
3. **`website/`** — a standalone, unofficial police-station web client built on the original app's backend.
4. **`zelda1/`** — **ZELDA Women Safety Guardian**, the actual product: React dashboard, Express/PostgreSQL API, and a Flutter mobile app with offline maps, offline routing, and on-device voice-triggered SOS.
5. **`new session.md`** — an 11.18 MB transcript of the five-day session (18–23 Oct 2026) in which all of the above was built.

The engineering in `zelda1/mobile` is the strongest part: a bundled OSM graph with A* routing, a background-isolate SOS state machine, and an int8 sherpa-onnx keyword spotter with signal conditioning. The main weaknesses are operational — committed API keys, a deployment config pointing at a different GitHub repo, stale documentation, duplicated Java sources, and an APK that is far larger than its assets justify.

---

## 2. Inventory

| Path | Size / count | Purpose |
|---|---|---|
| `full_reverse/` | 52 Java files, 21.2 MB evidence bundle, full apktool decode | Original APK reverse engineering |
| `features/` | 52 Java files in 10 folders | Feature-organized copy + API key inventory |
| `website/` | Node proxy + ~93 KB front-end | Unofficial police-station web client |
| `zelda1/client/` | React 18 + Vite + Tailwind | Police/admin dashboard |
| `zelda1/server/` | Express + PostgreSQL/Supabase + Socket.IO | REST API, auth, SOS, station proxy |
| `zelda1/mobile/` | Flutter `zelda_guardian` 0.1.0+2002 | Offline safety app with voice trigger |
| `new session.md` | 11.18 MB, 58,924 line breaks, 61 user turns | Build transcript |

Largest files:

- `full_reverse/rea_evidence_bundle.json` — 21.2 MB
- `zelda1/mobile/assets/tn_roads.bin.gz` — 22.9 MB
- `new session.md` — 11.18 MB (gitignored)

---

## 3. `full_reverse/` — original APK

**Target:** `com.amtexsystems.kaavaluthavi` v1.0.18 (versionCode 18)
**SDK:** minSdk 23, targetSdk 36
**Tooling:** JADX 0.7.1, apktool 3.0.3
**Footprint:** 52 app-specific classes out of 6,928 total (the rest is AndroidX/Firebase/Glide/Volley), 1,201 resources, no native libraries.

**Backend:** `https://tn.erss.in/public/api/SOS_MEAP/` (Government ERSS), with additional integrations for `eservices.tnpolice.gov.in`, `cybercrime.gov.in`, and `echallan.parivahan.gov.in`.

**Recovered features:**

- One-tap SOS with live GPS and front/back camera video upload
- `TraceLiveLocationService` foreground location tracking at 15-second intervals
- Power-button and shake triggers
- Emergency contacts, OTP login, profile management
- Cyber crime, mobile complaints, stolen vehicle, traffic, PVS, CSR/FIR, lost document
- District phone directory and Google Maps "My Location"
- FCM notifications, settings, splash, about/help/terms

**Manifest observations (original app):**

- `usesCleartextTraffic="true"` — HTTP permitted
- `allowBackup="false"`
- Many exported services and receivers: `PowerButtonTriggerService`, `ShakeTriggerForegroundService`, `VideoCaptureService`, `TraceLiveLocationService`, `TraceLogAlarmReceiver`, `TraceLiveLocationReceiver`, SMS receivers
- Sensitive permissions including background location, camera, microphone, SMS, contacts, `SYSTEM_ALERT_WINDOW`, `PREVENT_POWER_KEY`, and notification-listener binding

These are findings about the **original government app**, not about ZELDA. They are documented for completeness; the rebuilt app has its own manifest.

---

## 4. `features/` — curated duplicate

Ten numbered folders: authentication, emergency SOS, live tracking, home, police e-services, location/maps, notifications, settings, about/help, and app core. Each has a README.

`features/API_KEYS_AND_SECRETS.md` inventories:

- Google API key and Google Maps key
- Firebase application ID
- Google Analytics ID `UA-68081744-8`
- Fabric key
- All backend endpoints
- Note that the auth token is stored in SharedPreferences under `AUTH_TOKEN`

**Important:** all 52 Java files here are duplicates of `full_reverse/decompiled/`. The `features/README` states that the original tree is authoritative. Two copies in one repository will drift; one should be canonical.

The keys are not reproduced in this document. They remain in the tracked file and should be treated as exposed.

---

## 5. `website/` — police-station web client

A zero-dependency Node 16+ server on port **4173** that proxies `tn.erss.in` (the upstream does not send CORS headers) and serves a static Leaflet/OSM front-end.

**Capabilities:**

- 1,317 police stations across 46 districts
- Nearby stations by GPS distance
- Nearest station by **real road distance**, not straight-line
- Route here, follow-me with **120 m off-route auto-recalculation**
- Drive / walk / bike modes, pick-on-map, manual coordinates, five city presets
- District helplines, 17 e-service links
- SOS to 112 / 100 / WhatsApp / SMS / Maps
- English and Tamil, dark/light themes, keyboard shortcuts
- Location persisted in `localStorage`

**Server routes:** `/api/health`, `/api/stations`, `/api/stations/delta?v=`, `/api/nearby`, `/api/route`, `/api/districts`, `/api/cities`, `/api/config`, `/api/helplines`, `/api/hydrate`.

**Routing:** Valhalla primary → OSRM fallback → OSRM-DE. Ten-minute cache. Nearest-station selection takes K=10 air-distance candidates and ranks them with an OSRM table request.

**Data hydration:** sweeps Tamil Nadu seed points and reached **1,283 of 1,317 stations (97.4%)** in roughly 55 seconds over 156 probes, with 220 ms politeness delay.

**Quality:** the project reports 111/111 automated browser checks (63 core, 21 routing, 27 mobile) and lists 20 fixed bugs. The README correctly states it is unofficial and unaffiliated with TN Police/ERSS.

---

## 6. `zelda1/` — the product

### 6.1 Client (React)

Routes: `/login`, `/use-app`, `/police`, `/admin`, `/admin/users`, `/admin/cases`, `/admin/audit`, `/case/:id`, `/profile`. A floating SOS button is mounted globally.

Pages include `AdminDashboard` (15.3 KB), `AdminUsers` (11.7 KB), `CaseDetails` (28.4 KB), `PoliceDashboard` (13.5 KB), and `Profile` (8.1 KB), plus contacts, users, cases, audit, response-time, officer-KPI, today, and heatmap panels. `services/api.js` uses an axios instance with `/api` as base, attaches a Bearer token from `localStorage`, and redirects to `/login` on 401.

`client/.env.production` is tracked and contains the production API and media URLs (public values only, low risk).

### 6.2 Server (Express)

**Platform:** Express, Neon PostgreSQL, Socket.IO, JWT, bcrypt, multer, nodemailer/SendGrid, express-rate-limit. SOS evidence is stored in private Backblaze B2 (R2 and Supabase Storage are fallbacks).

**Boot (`server/index.js`):**

- `trust proxy = 1`
- General limiter: 300 requests / 15 min
- Login: 10 / 15 min; register: 5/hour; OTP verify/resend: 10 / 15 min; SOS POST: 10 / 15 min
- CORS allow-list (`server/config/origins.js`); static uploads; SPA fallback to `client/dist`
- Health: `/api/health` (DB ping), `/api/health/db`, `/api/config-status`

**Config (`server/config/index.js`):** reads `server/config/config.env` then `process.env`. Database SSL defaults on. JWT fails closed outside explicit development/test. Port 5000. B2, R2, Supabase Storage, and Neon settings are documented in `zelda1/NEON_R2_MIGRATION.md`.

**Routes:**

- `auth` — register, login, verify OTP, resend OTP, get/update profile, GDPR export
- `sos` — create, list, get, timeline, update, update location, test email
- `contacts` — authenticated CRUD scoped by `req.user.userId`
- `preferences` — authenticated get/update
- `admin` — authenticated **and** `requireAdmin`: overview stats, registrations, cases by day, response times, officer KPIs, status distribution, series, geo, cases by user; user/case/contact administration; audit log
- `police-stations` — ERSS proxy, district/city lists, nearby, route, nearest-route, hydrate

**SOS upload handling:** multer to a temporary disk location, 200 MB cap, video/audio MIME allow-list, SHA-256 hash of the upload, then private B2 upload (R2/Supabase fallback) with fail-open behavior so an SOS is never lost if object storage fails. Private objects are served through short-lived presigned URLs. Emits `new_case` over Socket.IO and sends email. Nearest station is resolved through OSM Overpass.

**Socket.IO:** JWT-verified; only police/admin join privileged rooms; a self-asserted role in the payload grants nothing.

**Station proxy:** six-hour cache for directory data, one-minute cache for geo queries, stale-on-error. Hydrator uses 41 seed points, 8 km dedupe, 220 ms delay, max 500 probes. Nearest-route uses K=10 air candidates plus a road-distance matrix.

### 6.3 Mobile (Flutter)

**Package:** `zelda_guardian` 0.1.0+2002, Dart SDK `^3.11.1`.
**Key dependencies:** `sherpa_onnx` 1.13.8, `geolocator`, `flutter_background_service`, `flutter_local_notifications`, `camera`, `record`, `permission_handler` 12.0.0, `latlong2`, `socket_io_client`, `flutter_secure_storage`.

**Bundled assets:**

- `tn_roads.bin.gz` — 22.9 MB OSM road graph (~2.08M nodes / 2.11M edges per the session)
- `tn_stations.json.gz`, `tn_helplines.json.gz`, `tn_places.json.gz`, `tn_roads.meta.json`
- `kws/` — int8 sherpa-onnx keyword-spotting model, ~5.2 MB total (encoder 4.6 MB, decoder 0.3 MB, joiner 0.2 MB, BPE 0.2 MB)

**Startup:** `main.dart` initializes `VoiceGuardService` with a 20-second timeout and continues on failure; providers for auth, contacts, SOS, and police stations; routes `/login`, `/register`, `/dashboard`, and protected `/police-stations`.

**Voice guard (`services/voice_guard_service.dart`, 70.3 KB):**

- Default trigger: **"Help me"**, customizable through static keywords
- 1-second dedupe
- Proactive KWS session rebuild every 8 minutes to bound silent-deafness from long sessions
- Foreground service channel `zelda_voice_protection`, notification ID 256
- Software AGC, 80 Hz high-pass filter, hardware AGC/AEC/NS, SNR-gated confirmation
- BPE token table generated at build time
- Auto-start after login

**SOS executor (`services/sos_executor.dart`, 41.4 KB):** authoritative state machine in a background isolate — `idle → listening → cancelWindow → countdown → recording → sending → sent`. Preferences mirror state across isolates; a session-ID fence prevents a cancelled SOS from resuming; cross-isolate protocol handles `sos_trigger`, `sos_cancel`, and `sos_start_app_recording`. Only one SOS can be active. Timing: 5-second cancel window, 30-second recording, 30-second live tracking.

**Offline router (`services/offline_router.dart`, 20.3 KB):** A* over the bundled CSR graph; car/bike/walk profiles with speed and one-way rules; 3× snap penalty; reusable typed arrays and a binary heap; turn-by-turn instructions derived from bearings.

**Other services:** offline-first police-station lookup (server only enriches), API client, socket service, location, contacts, auth, gunzip asset loader, road graph, and state providers.

**Tests:** six files — cancel button, KWS assets, offline assets, offline router, police stations, SOS cancellation. The session reports **49/49 passing**.

---

## 7. The session transcript

`new session.md` is a genuine build log, not a chat dump. It records 61 user turns, 1,081 assistant messages, and roughly 1,048 tool calls between 18 and 23 October 2026. It began in `E:\revapk\kaaval_uthavi_full_apk` and ended with the app installed on a Vivo V30. Those `E:\` paths no longer exist; the tree now lives here.

**Chronology:**

1. **Reverse engineering** — analyze the APK, extract every feature, save per-feature source and API keys.
2. **Web client** — build the police-station site, test in Chrome, then iterate on UI/UX and latency ("fast as fuck speed"), add exact-location override, road routing to the nearest station, and follow-me.
3. **Product audit** — analyze `zelda1`, then decide to modify **only the Flutter app** and port the web map features into it.
4. **Offline-first** — remove the dependency on both servers and on Google Maps; bundle the OSM graph, stations, helplines, and routing.
5. **Voice accuracy** — research models, adopt sherpa-onnx int8 KWS, add AGC/high-pass/SNR gating, rebuild sessions proactively, run tests, install on the phone.

The transcript claims a final verified state of: `flutter analyze` 0 issues, 49/49 tests, a 155.4 MB release APK, installation on a Vivo V30 (serial `10BE3J172K000DL`), the foreground notification "Voice Protection — Listening for 'help me'", and `onnx.infer=onnxruntime.quant` confirming the int8 model.

A fine-tuning pipeline was prepared but not executed: it needs roughly 400 real "Help me" recordings, or a TTS bootstrap.

---

## 8. Architecture of the final product

```
┌──────────────────────────────┐      ┌──────────────────────────────┐
│ Flutter app (primary)        │      │ React dashboard              │
│ • voice KWS (on-device)      │      │ • police / admin views       │
│ • SOS state machine (isolate)│      │ • cases, KPIs, heatmap       │
│ • offline OSM map + A*       │      │ • floating SOS               │
│ • offline station directory  │      └──────────────┬───────────────┘
└──────────────┬───────────────┘                     │
               │ optional enrichment                  │ REST + Socket.IO
               ▼                                      ▼
        ┌─────────────────────────────────────────────────────────┐
        │ Express API                                              │
        │ auth • SOS • contacts • admin • preferences • stations   │
        │ PostgreSQL/Supabase • JWT • rate limits • email • socket │
        └──────────────┬───────────────────────────────────────────┘
                       │ proxy + cache
                       ▼
              tn.erss.in (Govt ERSS)  +  OSM Overpass / Valhalla / OSRM
```

The mobile app is deliberately **offline-first**: stations, helplines, map, and routing all work without a server. The backend adds accounts, case management, notifications, and live enrichment.

---

## 9. Findings

### High severity

| # | Finding | Location | Recommended action |
|---|---|---|---|
| 1 | Live Google/Firebase/Fabric keys are committed | `features/API_KEYS_AND_SECRETS.md` | Restrict Google keys by package name + SHA-1; revoke the Fabric key (service is discontinued); rotate anything still active |
| 2 | Decompiled government-app source and keys are in git | `full_reverse/`, `features/` | Keep the repository private; do not redistribute these folders; confirm legal basis for the reverse engineering |
| 3 | Production deploy points at a different repo | `zelda1/render.yaml` documents the live service as repo `bragee7/z111111`; this checkout's origin is `unknown235669-cmyk/zelda1-full` | Reconcile the remotes, or document that production is deployed from the other repository |

### Medium severity

| # | Finding | Location | Recommended action |
|---|---|---|---|
| 4 | APK is 155.4 MB while bundled assets total roughly 30 MB | Session-reported | **Resolved:** split-per-abi builds are 61–76 MB; ship an App Bundle or per-ABI APK (see §12) |
| 5 | Documentation contradicts the code | `zelda1/mobile/README.md` says the road graph is an empty placeholder and models download ~120 MB | **Resolved:** README now describes the 22.9 MB graph and 5.2 MB int8 model |
| 6 | Open CORS | `server/index.js` (`cors()`), `socket.js` (`origin: '*'`) | **Resolved:** allow-listed origins for Express and Socket.IO |
| 7 | Development JWT fallback | `server/config/index.js` | **Resolved:** fails closed unless `NODE_ENV` is explicitly development/test |
| 8 | Failed SOS alerts were discarded with no retry | `sos_executor.dart`, `sos_controller.dart` | **Resolved:** app-private outbox saves the alert + evidence and retries for 24h (max 5); SMS fallback and server-side idempotency still open |
| 9 | Duplicated Java sources | 52 files in both `full_reverse/decompiled/` and `features/` | Keep one canonical tree or make the copy generated and marked as such |

### Low severity

| # | Finding | Recommended action |
|---|---|---|
| 10 | `client/.env.production` is tracked | Acceptable (public URLs), but prefer environment injection |
| 11 | `new session.md` is 11 MB of raw transcript | Gitignored already; archive a summarized version instead |
| 12 | No root README or workspace manifest | Add a short root README explaining the four subprojects and how to run each |
| 13 | Some session claims cannot be re-verified here | Build artifacts and `.env` files are absent; re-run analyze/tests/build to confirm |

### What is genuinely strong

- The SOS design: single active SOS, session fencing, cross-isolate state mirroring, and a fail-open upload path.
- The voice pipeline: int8 on-device KWS, proactive session rebuild, AGC/high-pass/SNR gating, dedupe.
- The offline stack: real OSM graph, A* with profile-aware costs, typed-array buffers, turn-by-turn from bearings.
- The station proxy: multi-provider routing fallback, stale-on-error caching, road-distance ranking rather than crow-flies.
- Security basics in the rebuilt backend: authenticated and admin-gated admin routes, user-scoped contact queries, JWT-verified socket rooms, per-route rate limits.

---

## 10. Verification gaps

The following are **claimed by the session but not reproducible from this checkout**:

- `flutter analyze` clean and 49/49 tests passing
- 155.4 MB release APK and successful install on the Vivo V30
- Production backend health
- API keys still valid (they may have been rotated since)

To close the gaps:

```powershell
cd zelda1\mobile
flutter pub get
flutter analyze
flutter test

cd ..\server
npm ci
npm test        # if a test script exists

cd ..\client
npm ci
npm run build
```

---

## 11. Recommended order of work

1. **Contain exposure** — restrict/rotate the committed keys; decide the legal status of `full_reverse/` and `features/`.
2. **Fix deployment** — reconcile `render.yaml` with the actual production repository.
3. **Correct docs** — rewrite the mobile README to match the bundled graph and int8 model; add a root README.
4. **Harden the API** — narrow CORS; make the JWT guard fail closed outside development.
5. **Shrink the APK** — inspect with `apkanalyzer`, then build an App Bundle or per-ABI APKs.
6. **De-duplicate** — make `features/` a generated view of `full_reverse/decompiled/`, or drop the copies.
7. **Re-verify** — run analyze, tests, and a release build; record the results in the repo.
8. **Voice data** — collect the ~400 "Help me" samples or generate a TTS bootstrap to finish fine-tuning.

---

## 12. Post-analysis changes (2026-10-28)

Applied after the review above:

- **CORS is now allow-listed** (`server/config/origins.js`) for both Express and
  Socket.IO. Native clients (no `Origin` header) still work; unknown browser
  origins receive no CORS headers. Extra origins can be added with
  `CORS_ORIGINS`.
- **JWT configuration fails closed** (`server/config/index.js`): the development
  default secret is only reachable when `NODE_ENV=development` or `test`.
  `npm run dev` sets it via `server/nodemon.json`; every other run must provide
  `JWT_SECRET`.
- **Mobile README corrected**: single-stage on-device KWS (not Moonshine), a
  bundled ~5.2 MB int8 model (not a 120 MB download), a populated 22.9 MB road
  graph (not an empty placeholder), the Vivo V30 test device, the web-only police
  dashboard, and the current repository origin. The offline-delivery limitation
  is now documented.
- Finding 3's origin was corrected to `unknown235669-cmyk/zelda1-full`.
- **Offline SOS outbox added** (`services/sos_outbox.dart`): a failed alert and
  its recorded video/audio are copied into app-private storage and retried every
  60 seconds for up to 24 hours (max 5 alerts, 12 attempts with backoff). The
  background isolate and the UI controller both drain the queue; a note marker
  (`Ref: ZELDA-<id>`) lets a retry detect an already-created case. Queue
  entries are scoped to the logged-in user, so evidence is never delivered under
  a different account after logout/login. Delivery is at-least-once; there is no
  server-side idempotency key yet, and no SMS fallback.
- **Release build verified**: `flutter analyze` reports no issues and all 49
  tests passed at build time. `flutter build apk --release --split-per-abi`
  produced `app-armeabi-v7a-release.apk` (61.3 MB),
  `app-arm64-v8a-release.apk` (71.4 MB) and `app-x86_64-release.apk` (76.4 MB).
  The 155 MB figure came from a universal APK that packaged ONNX Runtime for
  every ABI; split builds and App Bundles fix it. Build commands are documented
  in the mobile README. After the outbox change the suite is 57/57 passing and
  analysis is still clean.
- **Database and evidence storage moved off Supabase** (2026-10-30): Neon
  Postgres schema is in `server/sql/schema_neon.sql`; it was applied to a live
  Neon database and verified with five tables plus the two demo users. SOS
  evidence uses a private Backblaze B2 bucket (`zeldadb`) through
  `server/storage.js`; uploads store `b2://` references and responses use
  short-lived presigned URLs. An end-to-end SOS upload, SHA-256 check, list,
  detail, and delete were verified locally first, then repeated against the
  live service. Render's blueprint now uses standard env syntax, includes the
  Neon/B2 variables, and no longer ignores `package-lock.json`. The live service
  `zelda-api-kbtl` runs commit `112b7a5` with those variables; production
  `/api/health`, `/api/health/db`, `/api/config-status`, a Neon audit write, and
  a live SOS upload to private B2 with a presigned URL were verified on
  2026-11-02.

Still open: SMS fallback and server-side idempotency for SOS, release
signing/Play Store upload, key rotation, server tests/CI, source de-duplication,
and voice fine-tuning.
