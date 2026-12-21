# ZELDA vs Kavalan / Kaaval Uthavi — Proof Pack

## Evidence-graded comparison for investor and CM-cell review

Prepared: 15 December 2026  
Intended recipients: investor diligence reviewers and the Tamil Nadu CM-cell / police innovation reviewers  
Purpose: prove, claim by claim, what Kavalan/Kaaval Uthavi already does, what ZELDA does differently, what has actually been measured, and what remains roadmap or unverified.

> This pack deliberately separates **proof** from **pitch**. Claims the evidence cannot carry are labelled roadmap or unverified. No credentials, database connection strings, application keys, station passwords or private decompiled artefacts are included.

---

## 0. How to read this pack — evidence grades

| Grade | Meaning | Examples |
|---|---|---|
| **A — Public official/news source** | Published by a news organisation quoting officials, or on an official/public programme page | India Today and The Hindu quoting the control-room SP; DT Next launch report |
| **B — Static code trace** | Read from the Kavalan v1.0.18 decompile on disk (JADX Java + apktool smali). Proves code path exists; does not by itself prove runtime behaviour on every device. | `VideoCaptureService`, `i0/b$c`, `emergencyservice/a$a`, `A3/l.q0` |
| **C — Measured on ZELDA test system** | Observed on the ZELDA v7 test phone, API responses, ffprobe output, or production database aggregates from development testing | 18.6 s / 20.1 s split-build latency; ffprobe 9.66–9.73 s clips; 109/124 evidence-complete |
| **D — Roadmap / unverified** | Planned, claimed in permission text, or traced only partially. Must not be presented as proven. | Tamil KWS; SMS fallback on ZELDA; Kavalan offline queue drain; court admissibility |

**Reading rule for reviewers:** if a sentence has no grade, treat it as interpretation. If it has A/B/C, the basis is in §8 source index.

---

## 1. Executive proof summary

**Proven (A+B):** Kavalan/Kaaval Uthavi is a broad state citizen app. Official reporting puts it at “more than 60” features at launch and 66 features by April 2023, but no numbered 1–66 public list was found. Its SOS surface includes panic button, shake and power-button triggers, dial-112/100/101, live location, emergency contacts, photo/video complaints and many police e-services. Video recording is **not** a ZELDA invention: the control-room SP stated on record that the panic button records a 15-second video and alerts two immediate contacts with location (A).

**Proven from code trace (B):** In the Kavalan emergency flow traced from v1.0.18, the order is **alert POST → server response parsed → video service starts → 15 s local recording → token-gated upload**. On network failure the traced path inserts an offline record and returns; video recording and the SMS-model path are not reached on that branch. This is the single most important technical contrast in this pack — and it is stated with its limits in §4.

**Proven by measurement (C):** ZELDA’s alert/evidence split is live: metadata first, evidence second, dedicated evidence endpoint deployed (commit `fadbf20` to the live service repo). Split-build phone tests measured capture→server at 18.6 s and 20.1 s, versus 34.5–50.2 s unsplit and 141 s on an older v6 case. After deployment, the production database aggregate showed 124 cases with 109 evidence-complete. These are **development validation results from one test device/user**, not adoption traction and not real-incident outcomes.

**Not proven (D):** Tamil/Tanglish voice triggering (English KWS only today), ZELDA SMS fallback, Kavalan’s offline-queue drain on reconnect, Kavalan emergency-flow SMS transmission end-to-end, station acknowledgement performance in live operations, evidence admissibility in court, and any ERSS/Kavalan integration by ZELDA.

**Bottom-line claim reviewers can rely on:** ZELDA is not a new SOS button and does not replace Kavalan. Its evidenced differences are (1) record-first capture independent of a server round-trip, (2) alert delivered before evidence upload completes, (3) on-device voice triggering measured with one utterance, and (4) station-level dispatch with hash-verified evidence storage. Its market wedge is institutions with duty-of-care obligations, pending a measured pilot.

---

## 2. Claim-by-claim proof matrix

| # | Claim | Verdict | Grade | Basis in one line |
|---|---|---|---|---|
| 1 | Kaaval Uthavi has 66 features | **Officially quoted, not enumerated** | A | SP Deepa Sathyan via The Hindu, 6 Apr 2023: app “had 66 features at present.” No public 1–66 list found in reviewed sources. |
| 2 | Panic button records a 15-second video | **Proven public claim + code-consistent** | A+B | India Today, 6 Apr 2023 SP quote; decompile shows 15 s TimerTask stop in `VideoCaptureService$b`. |
| 3 | Panic alerts two immediate contacts with location | **Public claim** | A | Same SP quote, India Today. |
| 4 | Kavalan supports photo/short-video complaints | **Proven** | A | DT Next launch report and Hindu describe photo/short video / text-image-video information. |
| 5 | Shake phone 3 times triggers emergency alert | **Proven public + code services exist** | A+B | Vikaspedia programme description; decompile has `ShakeTriggerForegroundService`. |
| 6 | Power-button trigger exists | **Proven** | B | Decompile: `PowerButtonTriggerService`; manifest service present. |
| 7 | Kavalan records 640×480 @30fps locally | **Proven from code trace** | B | `VideoCaptureService.surfaceCreated`: audio source mic, video source camera, MPEG-4/H.264, 640×480, 30 fps, 15 s timer, file under `files/KaavalUthavi/`. |
| 8 | Kavalan video starts only after alert POST response | **Proven for traced emergency path** | B | Only callers of video-start synthetic `k()` are in `b$c.onPostExecute` after JSON parse; grep across smali found no other caller. |
| 9 | Without internet Kavalan does not start recording on traced path | **Proven for traced path** | B | Null/empty response → offline insert → `new JSONObject(null)` throws → catch → return; video/SMS synthetics are past that throw. |
| 10 | Kavalan uploads video via token-gated multipart | **Proven from code trace** | B | `responseAuth` token fetch → UPLOAD_SERVICE OkHttp multipart part `file` → `resource-manager/SOS_MEAP/upload/<mobileNo>/<fileName>`. |
| 11 | Kavalan upload success deletes local file | **Proven from code trace** | B | Response contains “success” → delete file and `path+".zip"`, state 8. “fail” → state 7, file kept. Null → OfflineInfo insert. |
| 12 | Kavalan sends emergency SMS offline | **Claimed; emergency-flow transmission unverified** | D | Permission rationale claims conversion to SMS on weak coverage. `A3/l.q0` `sendTextMessage` confirmed, but traced callers were complaint/merchant flows; main emergency `x()`→`h0` POSTs JSON to server. |
| 13 | ZELDA voice SOS fires on one utterance | **Measured on test phone** | C | Logcat KWS hit + trigger at 21–48 dB SNR in foreground/background tests; cases 85/86 created with `triggerType=voice:Help me`. |
| 14 | ZELDA requires saying trigger 3–4 times | **Disproven on test setup** | C | Single laptop-speaker utterances triggered; code has only 1 s dedupe and 5 s post-cancel grace. Real-world echo/noise still needs pilot measurement. |
| 15 | ZELDA clip is 10 s by default, scalable to 30 s | **Measured** | C | ffprobe on stored case videos: 9.659756 s and 9.726422 s, 640×480. `RecordingPolicy` clamps 10–30, dart-define/runtime override; Kotlin reads persisted value. |
| 16 | ZELDA alert no longer waits for video | **Measured** | C | Split build: 18.6 s / 20.1 s capture→server; banner shows delivered-alert/video-uploading state. |
| 17 | ZELDA evidence endpoint is live | **Proven by production data** | C | After deploy, 109/124 production-DB cases `evidenceStatus=complete`; before deploy rows read `missing`. |
| 18 | Stored ZELDA video hash matches DB | **Verified for sampled case** | C | Case 86 download SHA-256 matched DB `video_sha256` exactly; MP4 magic `ftypisom`. |
| 19 | ZELDA assigns nearest TN station | **Implemented and observed in test cases** | C | Cases assigned TN-241 in tests; registry: 1,317 stations / 46 districts. |
| 20 | Police station acknowledgement is proven live | **Not proven** | D | Recent test cases show station delivery PENDING/ack NO in dashboard/API checks; station-portal login returned 401 for sampled station credential. Operations work remains. |
| 21 | ZELDA is integrated with ERSS/Kavalan | **False today** | D | No integration/access evidenced. Future government path only. |
| 22 | ZELDA has real-user traction / rescue outcomes | **False today** | D | 124 cases are development tests from one device/user. No DAU, retention, paid conversion or real-incident outcomes. |
| 23 | ORBII is a relevant competitor | **Proven public offering** | A | ORBII public features page: on-device Voice SOS, check-ins/safe journey, pre-trigger audio buffer, roadmap items overlapping ZELDA wedge. |

---

## 3. Kavalan / Kaaval Uthavi — evidenced feature clusters

The official “66” is an aggregate count. The clusters below are what public sources and the v1.0.18 decompile actually name. Reviewers should not accept any vendor list — including ours — that presents these as an exact numbered 66 without a source per item.

**Emergency surface**
- Emergency alert trigger button; dial 112/100/101
- Shake trigger (minimum three shakes in programme description)
- Power-button trigger service
- 15-second panic video; front/back camera video upload on SOS
- Live location tracking service; programme snippets describe control-room tracking for 30 minutes
- Location sharing; emergency contacts; two immediate contacts alerted on panic (public claim)
- Fire and Rescue alerting; other emergency helplines

**Complaints and police services**
- Mobile-based complaints for women/children/elders in distress
- Information by text, image or video; photo/short-video complaints
- Cyber financial fraud complaints; non-financial cyber crime complaints
- Help for merchant
- Vehicle verification; stolen vehicle
- Traffic challan e-payment
- Police verification services
- Lost document report
- FIR status; CSR status

**Directory / account / integrations**
- Police station locator and dial; control room directory; district phone directory
- Google Maps “My Location”
- OTP login; profile management; FCM notifications
- Settings, splash, about/help/terms
- Backend/integrations evidenced: `tn.erss.in` SOS_MEAP, `eservices.tnpolice.gov.in`, `cybercrime.gov.in`, `echallan.parivahan.gov.in`

**Investor/CM reading:** breadth and state distribution are Kavalan’s strength. A credible ZELDA submission to the CM cell should acknowledge this table first, then narrow the claim to workflow gaps the table does not capture.

---

## 4. Kavalan video flow — proof detail

### 4.1 With internet (traced order)

1. **Trigger/model:** emergency orchestrator builds the emergency model with lat/lng and a generated video file name; model persisted.
2. **Alert POST:** JSON with `Code: policesos`, Latitude, Longitude, VideoPath, Message “I am in an Emergency”, IMEI/SIM/datetime/device fields is POSTed to the `alert_message` endpoint (60 s timeouts, app/client headers).
3. **Response gate:** `onPostExecute` parses `Value`. On a parseable response it builds the emergency-SMS/contact model and POSTs a `TRINITYEMERSMS` JSON to the server (name, maps URL, time, up to 3 contact numbers), starts live-location tracking, sets Success/Failed state timers, and only then calls the video-start path. Grep across the smali tree found the video-start and SMS-builder synthetics are called **only** from this response handler.
4. **Recording (local):** `VideoCaptureService` — mic + camera, MPEG-4/H.264, 640×480 @30fps, **15 s** auto-stop, file written to app-private `KaavalUthavi/` directory. Recording needs no network; reaching it in this flow does.
5. **Upload (separate phase):** after stop, handler for emergencyType=1 creates the uploader, fetches a file-access token from `responseAuth`, then multipart-POSTs part `file` to `resource-manager/SOS_MEAP/upload/<mobileNo>/<fileName>`.
6. **Outcomes:** “success” → local file and zip deleted, state 8. “fail” → state 7, file kept. Null/empty/exception → state 7 plus OfflineInfo insert (lat/lng/filePath/outputFileName).

### 4.2 Without internet (traced branch — the important caveat)

1. Alert POST throws/non-200 → background task returns null.
2. `onPostExecute` sees null/empty → inserts `OfflineInfo{lat,lng}` into the local DB.
3. It then falls into `new JSONObject(null)`, which throws; catch logs and returns.
4. **Result on this branch: video recording is not started and the SMS-model path is not executed.** OfflineInfo rows exist for alert failure and for upload failure, but the reconnect drain/queue-reader was not traced; whether Kavalan later uploads queued evidence automatically is **unverified (D)**.

### 4.3 SMS — what is proven and what is not

- Permission rationale text (A/B): “When the distress person is having weak network coverage the emergency trigger is converted into SMS and shared to the Police Control Room.”
- Utility code (B): `A3/l.q0` really calls `SmsManager.sendTextMessage` to a stored control-room number or hardcoded fallback, with a “Kavalan SOS sms” body containing name/mobile/IMEI/lat-lng.
- Traced callers of that utility were complaint/merchant flows. In the main emergency flow, `x()` builds the SMS model and `h0` **POSTs JSON to the server**; no `SmsManager` call was found in `h0`.
- **Safe wording for CM cell/investors:** “Kavalan advertises an SMS fallback and contains a real SMS-sending utility; end-to-end emergency SMS on weak coverage was not fully verified in this static trace. ZELDA has not yet built SMS fallback.”

---

## 5. ZELDA — measured proof detail

### 5.1 What was built and verified

- **App:** `com.zelda.zeldav7`, versionName 7.0.0 / versionCode 7000 in the test build. Installed on the test phone as a separate package from v2–v6 lineage.
- **Voice:** on-device sherpa-onnx keyword spotting; default trigger “Help me”; custom English phrases supported in app flows. One-utterance triggers logged in foreground and background at 21.4 dB, 47.8 dB and 31.7 dB SNR test conditions. Code suppression windows: 1 s dedupe, 5 s post-cancel grace.
- **Recording:** `RecordingPolicy` — default 10 s, clamp 10–30 s, `--dart-define=ZELDA_CLIP_SECONDS` build override or persisted runtime override; Dart and Kotlin native recorder read the same persisted value. Stored test clips: 9.66 s and 9.73 s, 640×480, ~4.15–4.19 MB at ~3.4 Mbps. Honest correction: low preset does **not** produce 800 KB; CameraX/Dart low still yields ~4.2 MB/10 s on this device.
- **Split send:** metadata JSON `POST /api/sos` first; evidence multipart `POST /api/sos/:id/evidence` second with ownership check. Server commit `fadbf20` deployed to the live Render service. Before deployment the live server answered evidence `missing` and the phone correctly held rows for retry; after deployment evidence completes.
- **Latency measurements (test phone):**

| Case | Build/path | Capture → server |
|---|---|---:|
| 82 | older v6 | 141 s |
| 83 | v7 unsplit, manual | 34.9 s |
| 84 | v7 unsplit, manual | 34.5 s |
| 85 | v7 unsplit, voice | 50.2 s |
| 86 | v7 unsplit, voice | 34.8 s |
| 87 | v7 split, manual | 18.6 s |
| 88 | v7 split, manual | 20.1 s |

  Remaining split-build time is mostly fixed pre-send window: 5 s cancel countdown + 10 s recording = 15 s; network portion measured ~3.6–5 s.

- **Production aggregate after deploy (C):** Neon production DB `neondb`: 124 cases; first 2026-11-02, last 2026-12-14 at query time; 109 evidence-complete; 108 station-assigned. Recent 14 cases: lags 18–31 s; 11/14 `voice:Help me`. **All from one test device/user — validation only.**
- **Evidence integrity (C):** sampled stored object downloaded from B2 via presigned URL: 4,359,383 bytes, valid MP4 (`ftypisom`), SHA-256 exactly matching DB row.
- **Offline outbox (B/C):** SQLite `zelda_sos.db`, media in app-private evidence/outbox dirs, lease + backoff + WorkManager sync; newest-first ordering; rerun latch so a press during an active sync returns a real result instead of a silent no-op.
- **Dispatch (C/D):** dual-destination ledger (control centre + nearest registered station) implemented; 1,317 stations / 46 districts seeded. **Not yet proven:** live station acknowledgement performance; sampled station-portal login failed (401) and recent rows showed station delivery PENDING. Treat ack as rollout work, not a shipped outcome.

### 5.2 ZELDA honest gaps

- English-only voice today; Tamil/Tanglish whisper KWS is roadmap, not shipped.
- No SMS fallback yet.
- One-device/one-user validation; no Samsung/Oppo/Vivo background-survival or battery data.
- Render free tier still in `render.yaml` history: sleeps after idle (cold-start risk), evidence temp-buffering limits ~100 simultaneous full uploads, dashboard list polling is unpaginated and re-signs URLs. Starter upgrade + concurrency gate + pagination are required before scale claims.
- Play Store signing/upload and background mic/location declarations outstanding.
- No legal opinion yet on DPDP consent flows or evidence admissibility; continuous mic/location and hostel data need counsel-designed retention/access rules.

---

## 6. Side-by-side proof table (send-safe version)

| Question a reviewer will ask | Kavalan answer (evidenced) | ZELDA answer (evidenced) |
|---|---|---|
| Does it have an SOS button? | Yes | Yes |
| Shake/power triggers? | Yes / Yes | Power yes; shake not claimed |
| Video recording? | Yes — 15 s panic video publicly stated; 640×480 in code | Yes — 10 s default, scalable 10–30 s; 640×480 measured |
| Does recording need internet to start? | No for recorder, **yes for traced trigger flow to reach it** | No — record-first on device |
| Alert visible before video upload finishes? | Alert POST precedes recording; upload later token-gated | Yes — metadata first, evidence second |
| Voice trigger? | Not evidenced as measured wake-word SOS in traced flow | Yes — English KWS measured; Tamil roadmap |
| Offline queue? | OfflineInfo inserts; drain unverified | SQLite outbox + retry/WorkManager implemented |
| SMS fallback? | Advertised; emergency-flow proof incomplete | Not built yet |
| Nearest station assignment? | State control-room/station ecosystem | 1,317-station registry + dual ledger; ack ops pending |
| Evidence integrity? | Upload success deletes local copy; chain not evidenced | SHA-256 stored and sampled object verified |
| Broad police e-services? | Yes — FIR/CSR, cyber, vehicle, challan, PVS, lost doc, etc. | No — focused SOS/evidence product |
| State distribution? | Yes | No — institution wedge planned |

---

## 7. Statements safe to send to the CM cell and investors

**For the CM cell (acknowledge first, differentiate second):**

> “Kaaval Uthavi already provides the SOS button, shake/power triggers, 15-second panic video, live location, emergency contacts and extensive police e-services. ZELDA does not claim to replace that platform. The specific gaps our technical review found are: in the traced emergency flow, video recording starts only after a successful alert round-trip and does not start on the offline branch; and voice triggering, station-level ack escalation and sealed evidence handling are not evidenced there. ZELDA is built around those gaps and is offered first as a measurable institution pilot, and only later as an integration candidate.”

**For investors:**

> “We are not selling another panic button against a free state app. We are selling measured response workflow to institutions that carry duty-of-care: hands-free Tamil triggering, record-first capture, alert-before-evidence latency, station ack/escalation, and verifiable evidence packs. The current system is validated on a test device; the investment case funds the pilot metrics — recall, false alarms, battery survival, ack time — that convert a technical delta into a defensible product.”

**Sentences to avoid (would fail diligence):**

- “Kavalan has no video / no new features.” False.
- “ZELDA is integrated with ERSS/Kavalan.” Not true.
- “124 users / police rescue proven.” False; test cases only.
- “Court-admissible evidence.” No legal opinion yet.
- “Tamil voice SOS works.” Roadmap only.
- “100 simultaneous SOS with full evidence works today.” Not on current free-tier buffering; alerts degrade gracefully, evidence queues.

---

## 8. Source index — claim to basis

### Public sources (A)

1. **India Today, 6 Apr 2023** — “Emergency alert, FIR status and more: TN's Kaaval Uthavi App completes 1 year.” Control-room SP quote: panic button records 15-second video, two immediate contacts alerted with location; dial 100/112/101; station locator/dial; control room directory; lost documents; vehicle verification; FIR/CSR status; over 60 features; 2.79 lakh downloads.
2. **The Hindu, 6 Apr 2023** — “Over 2 lakh persons download Kaaval Uthavi app.” SP Deepa Sathyan: 66 features at present; emergency trigger, dial 112/100/101, mobile complaints, cyber financial fraud, Fire and Rescue alerting, station locator, merchant help, control room directory, police verification, e-payment challans, lost document, FIR/CSR status; text/image/video information.
3. **DT Next, 5 Apr 2022 launch** — more than 60 features; red button to control room; Kavalan SOS integrated into Kaaval Uthavi; photo/short-video complaints; location sharing; station locator; control room directory; cyber complaints; fines e-payment; police verification; lost documents.
4. **Vikaspedia programme description** — shake minimum three times trigger; emergency alert/call processes; voice functionality mentioned (treated as programme description, not measured wake-word proof).
5. **ORBII public features page** — on-device Voice SOS, cancel windows, trusted circle, Safe Journey/check-ins, safe zones, pre-trigger audio buffer, location retention, roadmap items (scream detection, silent shake, incident PDF, nearby helpers).
6. **AISHE 2023-24 based reporting** — Tamil Nadu 35,77,047 enrolments, 2,983 colleges; India enrolment/college counts; female enrolment chart indication for TN (medium confidence).

### Kavalan static trace (B) — v1.0.18 on-disk artefacts

- `Zelda_Dynamic_voice\ANALYSIS.md` — recovered feature list and backend integrations.
- `full_reverse\decompiled\com_amtexsystems_kaavaluthavi_emergencyservice_VideoCaptureService.java` — recorder setup, 640×480, 15 s timer, local `KaavalUthavi/` path, handler branch.
- `apktool_decode\smali\i0.1\b.smali` — trigger orchestrator `o()`, payload builder `q()`, SMS model `x()`, synthetics `j()`/`k()`.
- `apktool_decode\smali\i0.1\b$c.smali` — `alert_message` POST, null-response offline insert, response-gated `j()`/`k()` calls (only callers found by grep).
- `apktool_decode\smali\com\amtexsystems\kaavaluthavi\emergencyservice\a.smali` + `a$a.smali` — `responseAuth` token flow, OkHttp multipart upload, success/fail/offline outcomes.
- `apktool_decode\smali\A3\l.smali` `q0` — confirmed `SmsManager.sendTextMessage` utility; emergency-flow caller chain incomplete.
- `apktool_decode\smali\A3\e.smali` `h0` — `TRINITYEMERSMS` JSON POST via generic `A3/a`; not itself an SMS send.

### ZELDA measured/internal (C)

- Test-phone logcat and screenshots: voice KWS hits, dashboard states, banner text.
- API polling of `GET /api/sos/<id>` (`.case` shape): capturedAt/receivedAt/syncedAt, triggerType, station assignment, evidenceStatus.
- ffprobe on downloaded stored clips (cases 84/85/86): duration, resolution, bitrate; SHA-256 comparison for case 86.
- Neon console production queries: 124 cases, 109 evidence-complete, 108 assigned; recent-case lag table.
- Git/deployment record: evidence-endpoint commit `fadbf20` pushed to `bragee7/z111111`; Render auto-deploy; live endpoint behaviour changed from HTML 404 to JSON route handling.
- ZELDA design docs in repo: `FEATURES_IMPLEMENTED.md`, recording-policy implementation, sync-coordinator split.

### Roadmap/unverified (D) — explicitly not proof

- Tamil/Tanglish whisper KWS; speaker verification; SMS fallback SOS; ack-SLA escalation to district/control; FIR-ready sealed pack export; pre-trigger buffer; institution console (hostel check-in, missed-check-in, anonymous ragging reporting).
- Kavalan OfflineInfo reconnect drain; Kavalan emergency-flow SMS sender chain; `b$c$a`/`b$c$b` timer bodies; `emergencyservice/b` types 11/13/16/18; `A3/a` callback details.
- Legal admissibility of any app-collected evidence; DPDP/Play compliance sign-off.

---

## 9. Pre-send checklist (do not skip)

1. Send **this PDF only** — do not attach `full_reverse/`, decompiled trees, credential CSVs, `config.env`, keystores, session transcripts (`new ses.md`, `old*.md`), or database dumps.
2. Remove any local file paths that point to private credentials from attachments; public class names in §8 are fine for technical reviewers, raw decompile bundles are not.
3. If a reviewer asks for “proof”, offer a controlled live demo: press SOS on the test phone, show dashboard row timing, show evidence-complete transition, download one clip and verify hash on request.
4. Keep the sentence “124 test cases from one device” intact. Inflating validation into traction destroys credibility faster than any competitor.
5. Before any government meeting, take counsel on how to describe competitive analysis of a government app. Public-source claims are safe; distribution of decompiled government code is not part of this pack.

---

## 10. Closing statement for reviewers

Kavalan/Kaaval Uthavi is the incumbent state platform and, on feature breadth, the stronger product. ZELDA’s evidenced contribution is narrower and technical: **hands-free voice triggering measured on-device, recording that does not wait for a server answer, an alert that surfaces before evidence upload completes, and verifiable evidence storage — aimed first at institutions that must prove duty-of-care.**

The next proof milestone is not another comparison document. It is a 90-day, multi-device institutional pilot reporting Tamil recall, false alarms, battery survival, capture→dashboard latency, station ack/escalation time and evidence-pack verification. Fund that measurement and the CM-cell/investor conversation becomes empirical.

— End of proof pack —
