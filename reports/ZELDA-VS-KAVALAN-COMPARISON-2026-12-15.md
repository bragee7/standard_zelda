# ZELDA vs Kavalan / Kaaval Uthavi

## Investor pitch comparison — what is parity, what is different, and what must be proven next

Prepared: 15 December 2026  
Coverage: Tamil Nadu women-safety SOS, voice trigger, evidence recording, police-station dispatch  
Status: comparison document for investor conversation. Figures marked “measured” come from the ZELDA test device and production API records; they are validation data, not traction or real-incident outcome data.

---

## 1. The one-line pitch

> **Kavalan reacts after she presses something and the server answers. ZELDA listens hands-free, records on the phone first, puts the alert on the police dashboard immediately, and attaches sealed evidence second.**

That sentence is defensible from the code. Everything in this document either supports it, qualifies it, or says what still has to be proven before an investor should fund scale.

---

## 2. Investor talk track

### 30-second opening

“Kavalan / Kaaval Uthavi is the state’s app. It already has the panic button, shake trigger, power-button trigger, live location, emergency contacts, photo/video complaints and a long list of police e-services. We are not pitching ‘another SOS button’. ZELDA’s difference is the workflow underneath the button: hands-free voice triggering on the device, recording that starts on the phone without waiting for a server round-trip, an alert that reaches the dashboard before the video finishes uploading, and station-level dispatch with evidence integrity checks. Our first buyer is not the individual woman — it is the institution that has a legal duty of care: women’s colleges, hostels, hospitals and employers.”

### 2-minute version

“Start with the honest parity table. Kavalan is strong: official sources describe more than 60 features, and the SP quoted by The Hindu in April 2023 put the count at 66. The panic button records a 15-second video and alerts immediate contacts with location. Our reverse-engineering of Kavalan v1.0.18 confirms the same product shape from the inside: SOS with GPS, front/back camera video upload, power-button and shake triggers, TraceLiveLocationService, emergency contacts, OTP, and integrations for cyber crime, FIR/CSR status, stolen vehicles, lost documents, traffic challans and police verification.

So the CM cell was right to ask: what is new? Our answer is not a feature list. It is three workflow differences we measured.

First, **record-first**: ZELDA records on the phone first. Kavalan’s verified emergency flow posts the alert, waits for a parseable server response, and only then starts the video service. On network failure, Kavalan inserts an offline record and returns — in the traced path it does not start recording and does not send the SMS model.

Second, **alert-first evidence**: ZELDA now sends metadata as JSON first and uploads evidence second to a dedicated endpoint. On the test phone, capture-to-server fell from 34.5–50.2 seconds on the unsplit build to 18.6 and 20.1 seconds on the split build. The remaining time is mostly the fixed safety window: 5 seconds cancel countdown plus a 10-second clip, scalable to 30 seconds.

Third, **hands-free trigger**: ZELDA uses on-device keyword spotting. One spoken ‘Help me’ triggered SOS in foreground and background tests, with logged SNR between 21 and 48 dB. Today that is English; Tamil/Tanglish is the first build priority because the real user will not shout English in an emergency.

The business wedge is institutions. Tamil Nadu has 2,983 colleges and about 35.77 lakh higher-education enrolments; AISHE chart data indicates roughly 17.6 lakh women students in the state. A college or hostel already has to manage check-ins, ragging prevention, POCSO readiness and emergency escalation. ZELDA sells that duty-of-care layer per student, starting with one pilot college, then uses measured battery, false-alarm, latency and ack-time data to approach government integration from evidence, not assertion.”

### If the investor pushes back

**“Kavalan already does video. Why fund you?”**  
“We agree. Video alone is parity. The fundable claim is narrower: no-network recording order, alert-before-evidence latency, station-level dual dispatch, and institution reporting. If those do not matter to the buyer, the company should not be funded. The pilot is designed to test exactly that.”

**“Why not just add this to Kavalan?”**  
“That is our government path, not our first sale. ERSS/Kavalan integration needs government access and procurement time. Institutions can pilot now, and the resulting metrics make the government conversation stronger.”

**“ORBII already has voice SOS.”**  
“Correct, and that is a real competitive risk. ORBII is strong on consumer voice SOS, safe-journey check-ins and pre-trigger audio. ZELDA’s wedge is different: Tamil trigger, police-station assignment and ack escalation, sealed evidence packs, and institution duty-of-care reporting. If ORBII closes those gaps first, ZELDA’s window narrows.”

**“What is your traction?”**  
“Honest answer: validation, not traction. The production database has 124 test cases from one device/user during development; 109 reached evidence-complete after the split deployment. There are zero proven real-incident outcomes yet. That is why the ask is a measured institutional pilot, not a valuation based on users we do not have.”

---

## 3. Executive comparison table

| Dimension | Kavalan / Kaaval Uthavi | ZELDA | Investor meaning |
|---|---|---|---|
| Product type | Tamil Nadu police citizen app integrating Kavalan SOS into Kaaval Uthavi | Independent women-safety SOS app; institution-first wedge planned | ZELDA should not pitch as a replacement state app. Pitch as hands-free + evidence + institution layer. |
| Official feature count | “More than 60”; SP quoted at 66 features (The Hindu, 6 Apr 2023). No public numbered 1–66 list found. | Focused SOS product, not a 66-service police portal | Feature count is Kavalan’s strength. ZELDA must win on workflow outcomes. |
| SOS triggers evidenced | Red panic button; shake phone 3 times; power-button trigger; dial 112/100/101 | Manual SOS; voice keyword; power-button SOS in app toggles | Trigger parity is high. ZELDA’s measured delta is voice. |
| Voice trigger | Public snippets mention voice functionality, but reviewed emergency flow centres on button/shake/power; no equivalent measured wake-word SOS evidenced in traced flow | On-device sherpa-onnx KWS; default “Help me”; custom English phrases; one utterance verified in foreground/background tests | Strong demo feature, but English-only today. Tamil is P0. |
| Video recording | Panic press records 15-second video per public SP statement; decompile: 640×480 @30fps, mic+camera, local file | Record-first on phone; default 10 s scalable to 30 s via RecordingPolicy; low preset 640×480 measured ~9.66–9.73 s | Kavalan has video. ZELDA differentiator is when recording starts and alert independence, not video existence. |
| Recording with internet | Alert POST first → server response parsed → video service starts → records locally → token-gated upload | Phone records clip and alert metadata is sent as JSON; evidence uploads second to `/api/sos/:id/evidence` | Similar local recording, different ordering and latency logic. |
| Recording without internet | Verified traced path: alert POST returns null → offline DB insert → parse throws → return. **No recording started, no SMS sent on that path.** | Recording is on-device first; alert/evidence can queue in SQLite outbox and sync later | This is ZELDA’s clearest technical contrast — with the caveat that Kavalan may have other paths not traced. |
| Alert latency | Not publicly measured in sources reviewed. Flow includes server round-trip before recording. | Split build measured 18.6 s and 20.1 s capture→server on test phone; unsplit v7 was 34.5–50.2 s; older v6 case measured 141 s | ZELDA can quote measured latency, but only from test-device validation. |
| Evidence upload | After recording: `responseAuth` token → multipart `file` → `resource-manager/SOS_MEAP/upload/<mobileNo>/<fileName>` | After metadata: multipart video/audio to dedicated evidence endpoint; server stores object key + SHA-256; B2 object served by presigned URL | Both separate upload after capture in implementation, but ZELDA’s alert no longer waits for evidence completion. |
| Upload failure handling | “fail” → state 7, file kept. Null/empty/exception → OfflineInfo with lat/lng/filePath/fileName inserted. Queue-drain on reconnect not traced. | Local SQLite outbox + lease/backoff/WorkManager retry; Phase B evidence retries while alert remains delivered | ZELDA retry story is clearer in code; still needs multi-device proof. |
| Live location | TraceLiveLocationService; decompile notes 15-second intervals; public snippets mention control-room tracking for 30 minutes | GPS at SOS + live tracking updates every 30 s in app flow | Parity in concept. ZELDA must prove battery/stability across brands. |
| Destination dispatch | Police control room / ERSS ecosystem; Kavalan SOS integrated into Kaaval Uthavi | Control centre + nearest of 1,317 registered TN stations; dual ledger rows; Socket.IO rooms | ZELDA’s station-level routing is a feature, but ERSS integration is not held today. |
| Emergency contacts | Public claim: two immediate contacts alerted on panic; decompile JSON carries up to mno1/mno2/mno3 | Emergency contacts priority 1–5 in app feature docs; alert delivery measured via API/dashboard | Similar need; ZELDA must validate contact notification outcomes in pilot. |
| SMS fallback | Permission rationale claims weak-coverage trigger converts to SMS to control room. `A3/l.q0` sendTextMessage exists, but emergency-flow SMS transmission was not fully verified. | SMS fallback is a roadmap gap: documented not implemented | Do not claim ZELDA superiority here today. It is a required build item. |
| Offline behaviour | OfflineInfo inserts for alert/upload failures; reconnect drain unverified | SQLite outbox, idempotent clientReference, background sync, retry backoff | ZELDA offline queue is explicit; Kavalan offline drain needs runtime proof before stronger claims. |
| Evidence integrity | Upload success deletes local file and zip; integrity chain not evidenced in traced flow | Per-file SHA-256 stored; downloaded stored object hash matched DB exactly in verification | ZELDA has a stronger evidence-integrity story, subject to legal admissibility review. |
| Police e-services | Broad: FIR/CSR status, cyber crime, stolen vehicle, lost document, e-challan/payment, police verification, merchant help, vehicle verification | Not the focus; SOS dispatch/evidence product | Kavalan wins breadth. ZELDA should partner/integrate rather than copy. |
| Distribution | State-backed app; launches, downloads and official promotion | Sideloaded/test builds; Play Store signing/upload still open in owner docs | Distribution is Kavalan’s moat. ZELDA needs institutions to solve installs. |
| Maturity evidence | Public launch history since Apr 2022; official sources; 2.79 lakh downloads reported Apr 2023 | 124 production-DB test cases from one device/user; no real outcomes yet | Investor will discount ZELDA until pilot data exists. |

---

## 4. Kavalan / Kaaval Uthavi — what the “66 features” actually are

### Source caution

The “66” figure is real as an official claim, but there is **no publicly published numbered list from 1 to 66** in the sources reviewed. The Hindu (6 Apr 2023) quotes SP Deepa Sathyan saying the application “had 66 features at present.” India Today (6 Apr 2023) describes “over 60 features.” DT Next’s launch report (5 Apr 2022) says “more than 60 features.” The named items below are therefore the **evidenced feature clusters**, not an invented 66-item enumeration.

### Evidenced feature clusters

**Emergency and SOS**
- Red emergency button → user information + location to police control room
- Dial 112 / 100 / 101
- Shake phone minimum three times → emergency trigger with caller location
- Power-button trigger service
- Panic press records a 15-second video; two immediate contacts alerted with location
- Front/back camera video capability in decompiled v1.0.18 (`VideoCaptureService`)
- Live location tracking (`TraceLiveLocationService`), 15-second intervals in decompile notes
- Location sharing; control-room tracking for 30 minutes in public snippets
- Emergency contacts
- Fire and Rescue alerting; other emergency helplines

**Complaints and citizen services**
- Mobile-based complaints by women, children and elders in distress
- Photo/short-video attachments; convey information through text, image or video
- Cyber financial fraud complaints
- Non-financial cyber crime complaints
- Help for merchant
- Vehicle verification; stolen vehicle reporting
- Traffic / e-challan e-payment
- Police verification services (PVS)
- Lost document report
- FIR status; CSR status

**Directory, account and app plumbing**
- Police station locator and dial
- Control room directory
- District phone directory
- Google Maps “My Location”
- OTP login; profile management
- FCM notifications
- Settings, splash, about/help/terms
- TN Police Citizen App / 112 India integration references

**Backends/integrations evidenced in decompile**
- `tn.erss.in` SOS_MEAP APIs
- `eservices.tnpolice.gov.in`
- `cybercrime.gov.in`
- `echallan.parivahan.gov.in`

### Investor translation

Kavalan’s moat is **state distribution + service breadth**. ZELDA will not out-feature it by copying screens. The only credible wedge is a workflow Kavalan’s traced emergency flow does not optimise: hands-free trigger → record immediately on device → alert visible independent of video upload → station ack/escalation → sealed evidence → institution duty-of-care reporting.

---

## 5. Flow comparison — with internet and without internet

### 5.1 Kavalan with internet

1. Trigger builds emergency model with latitude, longitude and generated video file name.
2. App POSTs alert JSON with code `policesos`, lat/lng, VideoPath, IMEI/SIM fields, datetime and message “I am in an Emergency”.
3. Server response is parsed. Only then does the traced flow build the emergency-SMS/contact model, start live-location tracking, and call the video-start path.
4. `VideoCaptureService` records locally: microphone + camera, MPEG-4/H.264, 640×480 at 30 fps, 15-second auto-stop, file in app-private `KaavalUthavi/` storage.
5. After recording stops, upload is a separate token-gated phase: request file-access token from `responseAuth`, then multipart-upload the file to the SOS_MEAP resource manager.
6. Upload outcomes observed in code:
   - contains “success” → delete local file and zip, state 8;
   - contains “fail” → state 7, file kept;
   - null/empty/exception → state 7 and insert OfflineInfo with lat/lng/file path/output file name.

**Key order:** alert network round-trip → video start → recording → upload.

### 5.2 Kavalan without internet

1. Alert POST fails or returns null after timeouts.
2. App inserts OfflineInfo with latitude/longitude into the local offline DB.
3. It then attempts to parse a null response, throws, logs, and returns.
4. **Verified from code trace: on this path the video service is not started and the SMS model is not sent.** The recording machinery itself is local, but the emergency trigger flow does not reach it when the alert POST fails.
5. Who drains the OfflineInfo queue when connectivity returns was not traced; do not claim a proven later upload without runtime evidence.

**SMS caveat:** Kavalan’s permission rationale says a weak-coverage trigger is converted into SMS to the Police Control Room. A real `SmsManager.sendTextMessage` path exists in utility code and was traced in complaint/merchant flows, but the pure emergency-flow SMS transmission was not fully proven. Investor-safe wording: “Kavalan advertises an SMS fallback; ZELDA still needs to build and prove its own.”

### 5.3 ZELDA with internet

1. User triggers SOS manually, by voice keyword, or by power-button flow.
2. App runs the 5-second cancel window, then records a clip. Default is 10 seconds, scalable to 30 seconds through one policy setting; low preset measured at 640×480.
3. Alert metadata is sent first as JSON. The server creates the case, assigns the nearest registered station, writes delivery-ledger rows, and emits dashboard events.
4. Evidence uploads second to the dedicated evidence endpoint. Server stores the object in Backblaze B2 `zeldadb`, records key + SHA-256, updates evidence status, and emits case-updated events.
5. Dashboard can show the alert while evidence is still pending; the phone banner now distinguishes delivered-alert/video-uploading from fully complete.

Measured split-build results on the test phone:

| Build path | Capture → server | Evidence |
|---|---:|---|
| Old v6 case 82 | 141 s | complete |
| v7 unsplit cases 83–86 | 34.5–50.2 s | complete |
| v7 split case 87 | 18.6 s | initially missing on live server before endpoint deploy |
| v7 split case 88 | 20.1 s | evidence phase attempted; endpoint then deployed |

After deployment, production Neon `neondb` showed 124 cases, 109 evidence-complete, and recent 14 cases at 18–31 seconds capture→received. Treat this as **system validation**, not user traction and not real-incident response proof.

### 5.4 ZELDA without internet / weak data

1. SOS and recording happen on the phone.
2. The record is stored in the SQLite outbox (`zelda_sos.db`) with media under app-private evidence storage.
3. Sync retries with lease/backoff; WorkManager periodic sync runs every 15 minutes when constraints allow, plus app-triggered sync attempts.
4. Metadata goes first when connectivity returns; evidence follows. A delivered alert is not relabelled as “could not reach servers” merely because video is pending.
5. **Gap:** SMS fallback SOS is not yet implemented. On a phone with voice/SMS but no data, ZELDA currently queues rather than sending an SMS location alert.

---

## 6. Feature matrix for diligence

Legend: **Yes** = evidenced · **Partial** = exists but limited/unproven · **No** = not evidenced/not implemented · **Unverified** = claimed or code fragment exists but end-to-end proof is missing.

| Capability | Kavalan / Kaaval Uthavi | ZELDA today | Notes |
|---|---|---|---|
| Panic/SOS button | Yes | Yes | Parity. |
| Shake trigger | Yes | Not claimed | Do not demo shake as ZELDA differentiator. |
| Power-button trigger | Yes | Yes (app toggle/power SOS implemented in feature docs) | Parity in concept; needs brand-by-brand proof. |
| Voice keyword SOS | Unverified as equivalent wake-word flow | Yes, English KWS measured | Tamil/Tanglish is the missing proof. |
| Tamil voice trigger | No evidence found | No — roadmap P0 | Biggest product gap. |
| Whisper-level trigger | No evidence found | No — roadmap P0 | Must measure recall + false alarms. |
| Video recording | Yes, 15 s public claim; 640×480 decompile | Yes, 10 s default scalable 10–30 s; measured 640×480 | Video is parity; ordering differs. |
| Record without internet | No on traced emergency path | Yes, record-first | Strongest verified contrast. |
| Alert without data via SMS | Claimed; end-to-end emergency SMS unverified | No — roadmap | Required build. |
| Live location | Yes | Yes | Battery proof pending for both in investor terms; ZELDA multi-device pending. |
| Location sharing | Yes | Yes via case/location APIs | Parity. |
| Emergency contacts | Yes | Yes in app model/contacts | Pilot must measure notification delivery. |
| Nearest police station | Station locator/directory; control-room ecosystem | Yes, 1,317 registered TN stations; nearest assignment | Kavalan has state system depth; ZELDA has station-level routing logic. |
| Dual-destination ledger | Control-room/state flow | Control centre + station rows; ack still operationally incomplete | Do not overclaim police ack until station workflow is live. |
| Ack escalation SLA | Not evidenced in reviewed Kavalan flow | Roadmap: 60 s no-ack → district/control room | Potential differentiator after pilot. |
| Photo/video complaints | Yes | Evidence tied to SOS cases | Kavalan broader complaint scope. |
| Cyber/financial fraud complaints | Yes | No | Kavalan breadth advantage. |
| FIR/CSR status | Yes | No | Kavalan breadth advantage. |
| Vehicle services / e-challan | Yes | No | Kavalan breadth advantage. |
| Police verification | Yes | No | Kavalan breadth advantage. |
| Offline queue | OfflineInfo inserts; drain unverified | SQLite outbox + retry + WorkManager | ZELDA clearer; needs failure drills. |
| Evidence hash | Not evidenced as user-facing integrity chain | SHA-256 stored; stored-object hash verified | Legal admissibility still needs counsel. |
| Presigned evidence access | Not evidenced in reviewed flow | B2 presigned GET, 3600 s | Good privacy default; no public bucket links. |
| Institution hostel check-in | No evidence found | Roadmap wedge | Core C-buyer feature. |
| Missed check-in escalation | No evidence found | Roadmap wedge | Prevention story. |
| Anonymous ragging reporting | No evidence found | Roadmap wedge | Must be designed with safeguarding/legal input. |
| Play Store readiness | State app; public distribution | Signing/upload open; background mic/location declarations needed | Launch risk for ZELDA. |
| Multi-device proof | State app presumably broader, but not measured here | One-device validation only | Investor diligence will expose this immediately. |

---

## 7. Architecture comparison

### Kavalan traced architecture

- Android app with foreground services for video capture, shake/power trigger listening and live location.
- Emergency orchestrator builds an emergency model, posts alert JSON to SOS_MEAP, parses response, starts tracking/video, then performs token-gated multipart upload.
- OfflineInfo rows are inserted on alert failure and upload failure.
- Backend ecosystem: TN ERSS/SOS_MEAP plus state/cyber/e-challan portals.

### ZELDA architecture

- Flutter Android app (`com.zelda.zeldav7`, version 7.0.0+7000 in test build).
- On-device sherpa-onnx keyword spotting; microphone stream stays on device for wake-word detection.
- RecordingPolicy centralises clip length: default 10 s, clamp 10–30 s, build-time dart-define or runtime persisted override; Kotlin native recorder reads the same persisted value.
- SQLite outbox (`zelda_sos.db`) stores local SOS records, evidence paths/hashes, server case id, sync status, attempts, lease and retry time.
- Sync is split: metadata first, evidence second. Evidence endpoint checks case ownership before attaching files.
- Server: Node/Express on Render; PostgreSQL on Neon; evidence objects in Backblaze B2 bucket `zeldadb` (us-east-005); Socket.IO to control-centre/station dashboards.
- Evidence access: database stores object key and SHA-256, not video bytes; dashboard/API mints expiring presigned GET URLs.

### Architecture investor takeaway

Kavalan is a **state platform with many services**. ZELDA is a **focused SOS evidence pipeline**. The credible pitch is not “replace the state platform”; it is “specialised hands-free capture and evidence workflow that can integrate with, or sell alongside, institutional duty-of-care systems.”

---

## 8. Market and buyer wedge

### Why institutions first?

Individual safety apps suffer weak retention and must prove value at the worst moment of a user’s life. Institutions have recurring duty-of-care obligations and can install at admission/onboarding. They also need auditable reporting for parents, management, committees and insurers.

Priority buyer: **women’s colleges and girls’ hostels** in Tamil Nadu.

Institution jobs-to-be-done:
- Know when a resident leaves/returns.
- Escalate a missed check-in before it becomes a crisis.
- Give students a silent, hands-free SOS and discreet reporting channel.
- Provide warden + nearest-station escalation with timestamps.
- Preserve evidence in a form that can be handed to police/counsel.
- Produce audit trails for ragging/POCSO readiness and incident reviews.

### Market anchors (labelled, not overstated)

- Tamil Nadu higher education: 35,77,047 enrolments and 2,983 colleges (AISHE 2023-24 based reporting).
- AISHE chart indicates roughly 17.6 lakh female enrolment in Tamil Nadu (medium confidence; chart-read).
- India: about 4.5 crore higher-education enrolments and 2.24 crore women; 48,246 registered colleges, 4,787 exclusively for women.
- Pricing hypothesis for pilot design: institutional per-student/month pricing in the ₹50–₹99 range. This is a hypothesis to test with buyers, not booked revenue.

Bottom-up illustration only: 100 colleges × 1,000 women students × ₹75/student/month = ₹75 lakh/month revenue run-rate if achieved. That is arithmetic, not a forecast.

### Problem scale context

From the separate TN crime report prepared with the same dataset discipline: Tamil Nadu Police monthly series through July 2026 implies roughly 33 adult rape cases/month and 664 POCSO rape cases/month in 2026; NCRB 2024 recorded 419 rape cases under IPC/BNS rape heads and 5,675 rape cases when POCSO rape heads are combined. The investor point is not shock statistics. It is that **most harm is known-offender and child-related**, so a stranger-panic-button alone is insufficient. Prevention, check-in, trusted-contact escalation and institutional reporting matter.

---

## 9. Competitive reality beyond Kavalan

### ORBII — the dangerous private competitor

ORBII publicly offers on-device Voice SOS (“help”, “bachao”, “madad”), screen-off/bag/no-signal operation, trusted-circle location, one-tap 112, Safe Journey/check-ins, safe zones, automatic evidence audio with a 15-second pre-trigger buffer, and video in a paid tier. Its roadmap publicises scream detection, silent shake SOS, nearby verified helpers and incident-report PDF export.

Investor implication: ZELDA cannot win merely by announcing voice SOS, check-in or PDF export. Defensible wedge must be:
- Tamil/Tanglish whisper triggering;
- police-station assignment + ack/escalation workflow;
- sealed, verifiable evidence packs;
- institution console and safeguarding workflows;
- measured multi-device reliability.

### Government free alternative

Kavalan/112 is free and state-backed. ZELDA cannot charge citizens for a worse copy. It must sell measurable operational outcomes to institutions or integrate into government workflows.

### Academic prototypes

Student/research prototypes often claim voice, SMS fallback, geofencing, fake call and AI threat detection. Treat them as feature-discovery sources, not market proof. Several lack multi-device evaluation, battery measurement, false-trigger measurement and independent security review — the same tests ZELDA must pass before serious funding.

---

## 10. What must be built next — ordered by investor diligence

### P0 — pilot blockers

1. **Tamil/Tanglish whisper KWS**
   - Train/evaluate Tamil keyword model; keep English “Help me” fallback.
   - Gate: ≥95% one-utterance recall in pilot conditions; ≤2 false alarms/device/day; report by noise level and speaker group.

2. **Multi-device survival and battery proof**
   - Test Xiaomi, Samsung, Oppo, Vivo and stock Android variants.
   - Gate: always-on listening keeps working after reboot/app swipe/battery optimisation prompts; battery ≤8%/day target; foreground-service behaviour documented per OEM.

3. **Production readiness fixes**
   - Move Render free → Starter to remove sleep/cold-start.
   - Add evidence concurrency gate; paginate dashboard case list; cache presigned URLs within TTL.
   - Gate: load test with concurrent evidence uploads; alert remains delivered even when evidence is delayed.

4. **Privacy, consent and Play readiness**
   - Tamil + English notices; purpose-specific consent for mic/location; withdrawal and deletion flows; retention limits; breach process.
   - Play declarations for background location and microphone foreground service.
   - Counsel review under DPDP Act principles and evidence-handling requirements.

5. **Station workflow completion**
   - Resolve station-portal login/ack operations; measure station ack time.
   - Add ack-SLA escalation: no ack in 60 s → district/control escalation.
   - Gate: pilot cases show assigned station, delivered timestamp, ack timestamp and escalation path.

### P1 — wedge differentiators

6. **Institution duty-of-care console**
   - Hostel in/out, missed check-in, warden escalation, emergency broadcast, drill mode, audit export.

7. **Anonymous ragging/safety reporting with sealed evidence**
   - Designed with safeguarding counsel; strict access control and retention.

8. **Pre-trigger audio buffer**
   - Short rolling buffer, overwritten locally, uploaded only after a confirmed trigger. Privacy review mandatory.

9. **SMS fallback SOS**
   - Short SMS with location link to guardian/control destination when data is unavailable but cellular signalling works.

10. **FIR-ready sealed evidence pack**
    - Timeline, location trail, transcript if available, hash chain, device/clock metadata, verification instructions, one-click export.

### P2 — only after pilot proof

- Silent mode polish (fast-follow ORBII-claimed roadmap).
- ERSS/Kavalan integration discussions using pilot metrics.
- iOS only if an institution contract requires it.
- Scream detection only after false-alarm science is solved.
- Smartwatch/blockchain: skip unless a buyer pays for the requirement.

---

## 11. Pilot design an investor can diligence

**Pilot:** 1 women’s college/hostel, ~1,000 students, 90 days.  
**Comparison:** baseline incident/check-in process before ZELDA; weekly warden review.  
**Success metrics:**

| Metric | Target |
|---|---|
| Tamil one-utterance recall | ≥95% in scripted + noisy tests |
| False alarms | ≤2/device/day, tuned below 1 if possible |
| Capture → dashboard alert | ≤30 s p95 on 4G/5G |
| Evidence complete | ≥99% of confirmed SOS with connectivity |
| Missed check-in delivery | 100% delivered to warden/guardian queue |
| Station ack time | Measured; escalation at 60 s no-ack |
| Battery | ≤8%/day always-on target |
| Background survival | ≥95% devices still listening after 24 h without user reopening app |
| Evidence integrity | 100% exported packs hash-verify |
| Real incidents | Logged with outcome; zero suppressed |

**Kill criteria:** if Tamil recall or battery survival fails across mainstream Android OEMs, stop and fix the trigger layer before selling scale. If institutions will not pay for duty-of-care reporting, the consumer+SOS-only story is too weak against Kavalan/ORBII.

---

## 12. Blindspots and risks — stated before diligence finds them

1. **Parity risk:** Kavalan already has SOS, shake/power triggers, video, live location, contacts and broad e-services. “New SOS app” is not a pitch.
2. **Competitor roadmap risk:** ORBII already markets voice SOS and check-ins; several ZELDA differentiators are on its public roadmap.
3. **Proof risk:** ZELDA production data is development validation from one device/user. No real-incident outcomes, no retention, no DAU, no paid conversion.
4. **Scale risk:** Render free tier sleeps and cold-starts; dashboard polling and evidence buffering need production hardening before load claims.
5. **Legal risk:** continuous mic/location and child-adjacent hostel data require rigorous consent, retention, access control and counsel review. Evidence hash integrity helps, but admissibility is a legal question, not a software claim.
6. **Reverse-engineering hygiene:** Kavalan decompile must remain private research material. It should not be in an investor data room, public repo or product codebase. frame all external statements as interoperability/competitive analysis based on public behaviour and lawful research; get counsel guidance before any government approach.
7. **Government dependency:** ERSS/Kavalan integration is an opportunity, not an asset held today. Do not imply endorsement, access or partnership.
8. **Alert burden risk:** false voice triggers can create police/control-room burden. Cancel window, rate limits, confidence thresholds and institution escalation policy must be tuned in pilot.
9. **Station operations risk:** assignment is not response. Until station ack/escalation is measured live, ZELDA should sell alerting/evidence readiness, not rescue outcomes.

---

## 13. Recommended investor narrative

### Say this

- “Kavalan is the state platform. We respect that moat.”
- “Our wedge is the first 60 seconds and the evidence after it: hands-free trigger, record-first capture, alert independent of video upload, station ack/escalation, sealed evidence.”
- “Our first customer is the institution legally responsible for the student.”
- “Our first milestone is not downloads. It is a 90-day pilot with published recall, false-alarm, battery, latency and ack metrics.”
- “If the pilot fails those metrics, we pivot or stop. That discipline is the investment case.”

### Do not say this

- “Kavalan has no video.” False.
- “Kavalan has no SOS features.” False.
- “We have 124 users.” False; 124 test cases, one device/user.
- “Police will respond in ‘X’ minutes.” Unproven until station ack/escalation is measured.
- “Our evidence is court-admissible.” Unproven until counsel/process review.
- “We are integrated with ERSS/Kavalan.” Not true today.
- “ORBII is not competition.” False and diligence-dangerous.

---

## 14. The ask for the investor meeting

ZELDA is seeking a **pilot partnership path**, not a blank cheque:

1. Introduction to 2–3 women’s colleges/hostels willing to run a measured 90-day pilot.
2. One institutional champion for safeguarding/ragging-committee workflows.
3. Advisor/introduction path to a district police/ERSS innovation cell for a future integration conversation after pilot metrics exist.
4. Counsel review for DPDP consent, hostel data handling and evidence-pack admissibility.
5. Funding tied to pilot gates: Tamil KWS metrics, multi-device battery/survival, production hardening, and institution conversion.

**Decision line:** fund the proof, not the slogan.

---

## 15. Source notes

- India Today, 6 Apr 2023: Kaaval Uthavi one-year report; SP control-room quote on 15-second panic video and two immediate contacts; over 60 features.
- The Hindu, 6 Apr 2023: SP Deepa Sathyan quoted at 66 features; named services include emergency trigger, dial 112/100/101, cyber financial complaints, Fire and Rescue alerting, station locator, merchant help, control room directory, police verification, e-challan payment, lost documents, FIR/CSR status.
- DT Next, 5 Apr 2022: launch coverage; more than 60 features; Kavalan SOS integrated into Kaaval Uthavi; photo/short-video complaints and location sharing.
- Local Kavalan v1.0.18 reverse-engineering notes: `VideoCaptureService`, `TraceLiveLocationService`, power/shake services, SOS_MEAP backends and app integrations.
- ZELDA internal measurements: split-build cases 87/88; production Neon query after evidence-endpoint deployment; ffprobe clip checks; SHA-256 verification of stored B2 object against DB row.
- AISHE 2023-24 based enrolment/college figures for Tamil Nadu and India.
- ORBII public features page reviewed for competitor roadmap risk.

---
