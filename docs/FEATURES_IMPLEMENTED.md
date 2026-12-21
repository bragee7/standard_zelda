# ZELDA — Implemented Features

_Last updated: 2026-11-09_  
_Project root: `D:\br_project\Zelda_Dynamic_voice - Copy`_

This document lists the features that are implemented in the project, grouped by subproject.  
Status notes:

- ✅ Implemented and used in the runtime app
- ⚠️ Implemented but partial, limited, or not yet deployed
- ❌ Not implemented yet

---

## 1. Mobile app — Flutter (`zelda1/mobile`)

### Emergency SOS

1. ✅ Manual SOS button — large “SEND SOS ALERT” action on the dashboard.
2. ✅ Voice-triggered SOS — on-device keyword spotting, works in background/locked states.
3. ✅ Default voice phrase — “Help me”.
4. ✅ Per-user custom SOS key — 3–6 English words, e.g. “Zelda save me”.
5. ✅ No model retraining — custom phrase is tokenized at runtime against the bundled KWS vocabulary.
6. ✅ Phrase validation — English letters, 3–6 words, max 50 characters, supported-token check.
7. ✅ Phrase test flow — records a short sample and runs the real KWS spotter without creating an SOS.
8. ✅ Phrase sync — saves to the existing `/api/preferences` endpoint and restores on login.
9. ✅ Offline phrase storage — active key cached locally; phrase works without network.
10. ✅ Default fallback — falls back to “Help me” if the custom key is missing/corrupt.
11. ✅ Cross-user isolation — after logout/login, the next user cannot inherit the previous user’s phrase.
12. ✅ Power-button SOS — press power 3 times in 6 seconds.
13. ✅ 5-second cancel window — user can cancel before the countdown completes.
14. ✅ 3-2-1 countdown — visible countdown after the cancel window.
15. ✅ 30-second evidence recording — video + audio after trigger.
16. ✅ Foreground and background recording — app camera path and native recording service path.
17. ✅ Camera selector — front/back camera choice and recording camera status.
18. ✅ GPS capture — location attached to the SOS.
19. ✅ Live location tracking — location updates every 30 seconds after sending.
20. ✅ Full-screen alarm/notification — background/locked trigger path.
21. ✅ Offline SOS outbox — SQLite-backed local queue with stable `clientReference`.
22. ✅ Retry/backoff — retries failed uploads; keeps unsynced evidence.
23. ✅ Background sync — WorkManager/periodic sync for pending SOS records.
24. ✅ Test mode — `SOS_SEND_ENABLED=false` / test headers to avoid real cases during testing.
25. ⚠️ Temporary send block — installed test build currently has sending disabled; source default is restored to enabled.

### Voice guard service

26. ✅ Foreground microphone service — persistent voice protection with notification.
27. ✅ sherpa-onnx KWS — bundled Zipformer keyword-spotter model.
28. ✅ VAD gating — silence/noise filtering before KWS.
29. ✅ AGC + noise suppression — software gain and recorder-level processing.
30. ✅ High-pass filtering — removes low-frequency rumble.
31. ✅ 8-minute KWS rebuild — refreshes the spotting session to avoid degradation.
32. ✅ Watchdogs — heartbeat, no-audio detection, zero-energy detection, forced rebuild.
33. ✅ Boot restart — service can restart after reboot.
34. ✅ Microphone pause/resume — pauses during setup tests and native recording.
35. ✅ Battery-optimization guidance — UI/system prompts to keep the service alive.
36. ✅ Detection event pipeline — KWS hit → `SosExecutor.onTrigger` → cancel/countdown/recording.

### Auth, profile, contacts

37. ✅ Registration — name, personal email, password.
38. ✅ Email OTP verification — 6-digit OTP, expiry, resend.
39. ✅ Login/logout — JWT session with secure token storage.
40. ✅ Session restore — cached user and token restoration.
41. ✅ Profile — view/update name and password.
42. ✅ Emergency contacts — add/list/update/delete contacts.
43. ✅ Contact priority — priority 1–5.
44. ✅ SOS alerts history — previous alerts in the dashboard.
45. ✅ Nearest police station card — station details and map link.
46. ✅ Offline map/station assets — Tamil Nadu stations, helplines, places.
47. ✅ Offline road routing — A* router over a 22.9 MB road graph.
48. ✅ Dark dashboard UI — custom theme, status cards, banners.
49. ✅ Local notifications — SOS/service notifications.
50. ✅ Package identity parameterization — `zeldaAppId` / `zeldaAppLabel` for v2/v3/v4 builds.
51. ✅ Split-per-ABI release builds — arm64, armeabi-v7a, x86_64.
52. ✅ Flutter test suite — 65 tests passing, including 9 tokenizer tests.
53. ✅ Static analysis — `flutter analyze` clean.

### Custom voice-key limitations

- English only.
- No speaker verification yet.
- No Tamil/Tanglish custom phrases.
- No per-user voice profile yet.
- Sync uses the legacy `/api/preferences` phrase list, not a dedicated versioned voice-key endpoint.

---

## 2. Backend — Node/Express + Neon PostgreSQL + B2 (`zelda1/server`)

54. ✅ JWT authentication — 7-day tokens, fail-closed outside development/test.
55. ✅ Role-based access — user / police / admin.
56. ✅ Registration with generated Guardian email — unique `name@guardian.com`.
57. ✅ bcrypt password hashing.
58. ✅ Email OTP — Gmail SMTP, SendGrid, or Brevo.
59. ✅ OTP verification/resend — expiry and verification state.
60. ✅ Profile API — name/password changes with current-password check.
61. ✅ GDPR data export — `/api/auth/me/export`.
62. ✅ SOS creation API — location, notes, trigger type, device/app metadata.
63. ✅ Evidence upload — video/audio, 200 MB limit, MIME + magic-byte checks.
64. ✅ SHA-256 evidence hashes.
65. ✅ Idempotent SOS creation — `clientReference` unique per user; duplicate replays return the existing case.
66. ✅ Offline sync metadata — `capturedAt`, `receivedAt`, `syncedAt`, `syncSource`, evidence status.
67. ✅ Test SOS guard — only when explicitly enabled and non-production.
68. ✅ Nearest police station lookup — Overpass query, fail-open.
69. ✅ Private evidence storage — Backblaze B2 via S3 API.
70. ✅ Presigned evidence URLs — time-limited access.
71. ✅ R2/Supabase fallbacks — storage provider fallback chain.
72. ✅ Fail-open evidence upload — case is still created if storage fails.
73. ✅ Case list/detail API — owner/police/admin scoping.
74. ✅ Case timeline API.
75. ✅ Status transitions — Pending/Accepted/Resolved etc.
76. ✅ Closure reasons — false alarm, victim safe, police intervention, etc.
77. ✅ First-response timestamp.
78. ✅ Live location update API.
79. ✅ Contacts CRUD API.
80. ✅ Preferences API — voice phrase list.
81. ✅ Admin APIs — users, cases, contacts, audit log.
82. ✅ Admin analytics — registrations, cases/day, response times, officer KPIs, status distribution, geo, series.
83. ✅ Audit logging — auth, SOS, case, contact, admin actions.
84. ✅ Socket.IO — live `new_case` / `case_updated` events to police room.
85. ✅ Rate limiting — general, login, register, OTP, SOS.
86. ✅ CORS allow-list — Express + Socket.IO.
87. ✅ SQL migrations on startup — sorted files, advisory lock, `schema_migrations`.
88. ✅ Neon PostgreSQL schema — users, SOS cases, contacts, preferences, audit.
89. ✅ Indexes and constraints — including unique partial index on `client_reference`.
90. ✅ Email notifications — police station + emergency contacts.
91. ✅ 7-day evidence links in email.
92. ✅ Health/config endpoints — DB probe, storage/JWT/email status.
93. ✅ Test-email endpoint.
94. ✅ Demo seed accounts — police/user/admin (development only; should be removed for production).
95. ✅ Render deployment blueprint — Neon + B2 + Render.
96. ⚠️ Local server log redaction — voice phrases no longer logged in the modified `preferences.js` (not yet redeployed).

---

## 3. Police/Admin web dashboard — React (`zelda1/client`)

97. ✅ React 18 + Vite + Tailwind dashboard.
98. ✅ Login page.
99. ✅ Role-based routing — user, police, admin.
100. ✅ Police dashboard — cases, status, maps.
101. ✅ Case details page — evidence, timeline, location, notes.
102. ✅ Case status/closure workflow.
103. ✅ Admin dashboard — user/case/contact/audit management.
104. ✅ Admin users page.
105. ✅ Admin cases page.
106. ✅ Admin audit log page.
107. ✅ Analytics widgets — registrations, today’s cases, response times, resolved/pending, officer KPIs.
108. ✅ Map view.
109. ✅ Heatmap view.
110. ✅ Floating SOS button.
111. ✅ Emergency alarm sound on new cases.
112. ✅ 60-second auto-refresh.
113. ✅ Socket.IO live updates.
114. ✅ API client — token injection, 401 handling.
115. ✅ Profile page.
116. ✅ Responsive dark UI.

---

## 4. Station website — Kaaval Uthavi clone (`website/`)

117. ✅ Zero-dependency Node server — Node 16+, port 4173.
118. ✅ Proxy to `tn.erss.in` — avoids upstream CORS.
119. ✅ 1,317 police stations / 46 districts.
120. ✅ Station hydration — sweeps station locator endpoints.
121. ✅ Nearest station by road distance — not straight-line.
122. ✅ Follow-me mode — recalculates within ~120 m.
123. ✅ Drive / walk / bike modes.
124. ✅ English / Tamil UI.
125. ✅ Leaflet + OpenStreetMap.
126. ✅ Routing provider fallback — Valhalla → OSRM → OSRM-DE.
127. ✅ Route API.
128. ✅ Nearby API.
129. ✅ Health/config/helplines APIs.
130. ✅ In-memory caching — long TTL for stations, short TTL for nearby, 10-minute routes.
131. ✅ Stale-on-error behavior.
132. ✅ Static frontend — HTML/CSS/JS.
133. ⚠️ Browser test claim — 111/111 checks claimed, not independently verified.

---

## 5. Reverse-engineering and extracted artifacts (`full_reverse/`, `features/`)

134. ✅ JADX + apktool decompilation of Kaaval Uthavi v1.0.18.
135. ✅ 52 app Java classes extracted.
136. ✅ 6,928 total classes analyzed.
137. ✅ 1,201 resources.
138. ✅ Feature-organized folders — authentication, SOS, live tracking, home, e-services, maps, notifications, settings, about, app core.
139. ✅ API endpoint inventory — ERSS, TN Police CCTNS, cyber crime, e-challan.
140. ✅ API key inventory — Google/Firebase/Maps/GA/Fabric (security-sensitive).
141. ✅ Reverse-engineering report.
142. ✅ Evidence bundle — 22 MB, 1,349 records.
143. ✅ Feature map — SOS, power/shake triggers, live tracking, video upload, e-services.

> These are analysis artifacts, not runtime features of ZELDA. The extracted keys are a security liability and should be purged/rotated.

---

## 6. Offline and on-device assets

144. ✅ Tamil Nadu road graph — 22.9 MB compressed, ~2.08M nodes/2.11M edges.
145. ✅ Police station dataset — ~47 KB.
146. ✅ Helplines dataset — ~1 KB.
147. ✅ Places dataset.
148. ✅ A* offline router.
149. ✅ Offline station/helpline lookup.
150. ✅ KWS model — int8 Zipformer, ~5.2 MB.
151. ✅ BPE token table — 500 tokens.
152. ✅ SQLite SOS outbox.
153. ✅ Local evidence folder — hashed evidence before sync.

---

## 7. Deployment, security, and quality

154. ✅ Render backend — `zelda-api-kbtl.onrender.com`.
155. ✅ Neon PostgreSQL — production database.
156. ✅ Backblaze B2 private bucket — evidence storage.
157. ✅ Split APKs — 61/71/76 MB.
158. ✅ New package install — `com.zelda.zeldav4`, label “ZELDA v4”.
159. ✅ Existing apps untouched — v2/v3/other Zelda packages preserved.
160. ✅ Kotlin incremental-cache fix — `kotlin.incremental=false` for cross-drive builds.
161. ✅ Flutter tests — 65/65 passing.
162. ✅ `flutter analyze` — clean.
163. ✅ Server syntax check — `node --check` on modified preferences route.
164. ✅ Documentation — README, DEPLOYMENT, NEON_R2_MIGRATION, OFFLINE_SOS_SYNC, VOICE_KEY, VOICE_DEBUG_REPORT, ANALYSIS.
165. ✅ Security controls — bcrypt, JWT fail-closed, rate limits, CORS allow-list, private evidence, presigned URLs, ownership checks, audit log, test-SOS guard.

---

## 8. Not implemented / only partial

- ❌ Speaker verification (Phase 2) — not implemented.
- ❌ Tamil/Tanglish custom phrases — not supported by the current English KWS model.
- ❌ SMS fallback — not implemented.
- ❌ Server-side automated tests/CI — not present.
- ❌ Release signing + Play Store upload — not completed.
- ❌ Key rotation / git-history purge — not done.
- ❌ Dedicated versioned voice-key API — not deployed; mobile uses legacy `/api/preferences`.
- ⚠️ Server log-redaction deployment — code changed locally, not deployed.
- ⚠️ Website 111/111 browser checks — claimed, unverified.
- ⚠️ Installed test APK — SOS sending disabled; rebuild before production use.
- ⚠️ Docs consistency — some older docs still mention MySQL/Web Speech API/old endpoints.

---

## Key implementation files

- `zelda1/mobile/lib/services/voice_key_tokenizer.dart`
- `zelda1/mobile/lib/services/voice_key_store.dart`
- `zelda1/mobile/lib/services/voice_key_sync_service.dart`
- `zelda1/mobile/lib/services/voice_key_test_service.dart`
- `zelda1/mobile/lib/screens/voice_key_setup_screen.dart`
- `zelda1/mobile/lib/services/voice_guard_service.dart`
- `zelda1/mobile/lib/state/auth_provider.dart`
- `zelda1/mobile/lib/screens/user_dashboard_screen.dart`
- `zelda1/mobile/lib/core/config.dart`
- `zelda1/server/routes/preferences.js`
- `zelda1/server/sql/migrations/2026-11-15_dynamic_voice_key.sql`
- `zelda1/docs/VOICE_KEY.md`

---

**Note:** The installed test APK has SOS sending disabled because it was built before the source revert. Production rebuilds will send normally. Phase 2 speaker verification, Tamil/Tanglish support, and server-side preference migration are not implemented yet.