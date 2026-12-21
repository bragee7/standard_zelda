# standard_zelda

Sanitized source snapshot of the ZELDA women-safety SOS project  
(mobile app + control-center client + API server + reports/diagrams),  
pushed 2026-12-21 to `bragee7/standard_zelda` (private).

## Layout

- `mobile/` — Flutter Android app (`com.zelda.zeldav7`, 7.0.0+7000 test line)
  - on-device sherpa-onnx Zipformer keyword spotting (“Help me”, custom English phrases)
  - `RecordingPolicy`: clip length single setting, default 10 s, clamp 10–30 s
  - SQLite offline outbox (`zelda_sos.db`), alert-first / evidence-second sync split
  - native Kotlin recorders read the same persisted clip length
- `client/` — React + Vite police control center / station portal UI
- `server/` — Node/Express API (readable source from `deploy-stage/server`)
  - routes: auth, sos (+ evidence endpoint), contacts, preferences, admin/stations, station portal
  - services: station registry/routing, notifications, storage (Backblaze B2), email
  - Socket.IO rooms: `control_center`, `police`, `station_<id>`
- `website/` — static “Kaaval Uthavi” TN station directory site
- `reports/` — analysis and pitch PDFs/MDs (incl. ZELDA vs Kavalan comparison + proof pack)
- `diagrams/` — Archify HTML architecture diagrams (ZELDA + Kavalan systems)
- `docs/` — feature/analysis notes
- `tools/` — small APK helper scripts

## Security exclusions (intentional)

This snapshot deliberately **excludes** secrets and artefacts that must never be
committed or shared:

- `server/config/config.env` and any real `.env` (supply via environment:
  `DATABASE_URL`, `JWT_SECRET`, `B2_KEY_ID`, `B2_APPLICATION_KEY`, `B2_BUCKET`,
  `B2_REGION`, `B2_ENDPOINT`, `CORS_ORIGINS`, `NODE_ENV`, email keys — see
  `server/.env.example`)
- `mobile/android/key.properties`, `*.jks` release keystore, `.signpass`
- `outputs/` station credential exports (1,317 production logins shared password)
- `Zelda_Dynamic_voice/full_reverse/` decompiled Kavalan tree (legal hygiene;
  conclusions live in `reports/ZELDA-VS-KAVALAN-PROOF-PACK-2026-12-15.pdf`)
- hardened APK bundles, `build/`, `node_modules/`, `.bla-hardened/`, transcripts

**Rotate before any wider sharing:** the Neon database password, JWT secret,
both Backblaze application keys, the shared station password, and treat the
Android release keystore as compromised if it ever left the owner’s machine.
There is no secret in this repo to rotate *from* — that is the point.

## Run (local)

- Server: fill env values locally (never commit), `npm ci --omit=dev`, `node index.js`
- Client: `npm install`, `npm run dev` (Vite)
- Mobile: `flutter pub get`, then
  `flutter build apk --release --target-platform android-arm64`
  (optionally `--dart-define=ZELDA_CLIP_SECONDS=30` for a 30 s clip build;
  Gradle needs JDK 21 on the current dev machine — JDK 25 breaks Gradle 8.14)

Production reference (not in this snapshot): Render service
`zelda-api-kbtl` (repo `bragee7/z111111`), Neon Postgres, Backblaze B2
bucket `zeldadb`. Evidence split endpoint deployed in commit `fadbf20`.
