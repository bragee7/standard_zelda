# ZELDA Project Notes — Merged Deep Research + Blindspot Audit

Date: 18 December 2026
Input: the "Refined and Organized Project Discussion Notes" (handwritten-note transcription, not an SRS)
Method: three parallel research lanes (AI stack · platform/security/infrastructure/budget · references/blindspots), each running deep-research and blindspot-audit discipline against the notes.
Evidence grades: **[verified]** = checked against a current public source or measurement · **[estimate]** = arithmetic on stated assumptions · **[judgment]** = reasoning, no source.

Known limits: several note items are ambiguous transcriptions (BLS, Gemini Z, Nick Cloud, Disha Surekha); web prices move; hardware and API costs are estimates without quotes; nothing was tested on a device for this report.

---

## 0. Executive summary

The notes describe a **safety app plus an AI-assistant ambition** built on a stack that is already running: Flutter Android app, Node/Express API on Render, Neon Postgres, Backblaze B2, sherpa-onnx on-device voice. That stack is boring in the right way and fits inside ₹1 crore for a pilot. The gaps are not the technology list:

1. There is no product definition, so the AI items are oversubscribed.
2. The SOS is validated on one phone.
3. There is no written data map or retention rule for audio and location.
4. There is no one-sentence answer to "why not just use Kavalan?", a free state app with 60+ features.
5. The ₹1 crore is a pilot envelope, not a launch budget.

---

## 1. Lane 1 — AI stack: Qwen SLM, Gemma 2B ONNX gateway, ASR, mic contention

### Verdicts

**Qwen SLM on phone — best option in its class, with a size correction.** Ship **Qwen3-0.6B** (or Qwen2.5-0.5B) as the resident model; treat **Qwen3-1.7B** as burst/on-demand only. Qwen is competitive but not uniquely best: Gemma 3 1B and Llama 3.2 1B are close on phone speed; SmolLM2-1.7B is stronger at English instruction-following. For Tamil generation, no sub-1B model is a safe bet. Alternative: Gemma 3 1B if Google AI Edge deployment matters; Llama 3.2 1B for tool-routing.

**Gemma 2B via ONNX gateway — not the best option.** Gemma 2 2B is **2.6B parameters**, ~**1.66 GB at int4 ONNX**, and roughly **3–7 tok/s** on mid-range Android CPU. ONNX Runtime on Android is CPU-first: XNNPACK accelerates float ops, **NNAPI is deprecated in Android 15**, and QNN only pays off for a pinned Snapdragon list with per-SoC compiled context binaries. Running **both** Qwen and Gemma on one phone is feasible only on 8 GB+ devices with one LLM resident at a time. Alternative: one on-device SLM plus a server-side model behind a router.

**ASR transcript — right family, wrong default model.** Use **sherpa-onnx + IndicConformer Tamil int8** (~120–140 MB) for short on-device SOS utterances, with a **server-side** IndicConformer 600M or Sarvam-class API for longer transcripts when online. Whisper-small Tamil fine-tunes (~358 MB int8) are a viable alternative; stock Whisper-small Tamil is poor; Vosk has no official Tamil model. On-device for the offline SOS path, server-side for accuracy and long audio.

### Evidence that matters

- **Quantized sizes [verified]:** Qwen3-0.6B **0.38 GB** (Q4_K_M), Qwen3-1.7B **1.03 GB**, Gemma 3 1B / Llama 3.2 1B 0.77 GB.
- **Measured Android CPU speeds [verified] (llama.cpp, 2K context):** Pixel 10 Qwen3-0.6B **18.8 tok/s**, Qwen3-1.7B 14.9; POCO F3 (SD870) Qwen3-1.7B **9.4 tok/s**, Qwen2.5-0.5B **25.3 tok/s**.
- **RAM [verified weights / estimate headroom]:** 0.4–0.9 GB process for 0.6B, 1.0–1.8 GB for 1.7B at 2K context.
- **Quality [judgment]:** 0.6B is fine for intent extraction, routing, slot filling, short replies; weak at multi-step reasoning. Disable Qwen3 "thinking" mode for a low-latency safety UI.
- **Tamil [judgment]:** Qwen model cards claim many languages, but Tamil quality at 0.6B is unproven. Treat as English-first.
- **Tamil ASR accuracy [verified range]:** IndicConformer Tamil ~18–33% WER depending on test set (FLEURS, IndicVoices, Kathbath); expect **20–35% on clean read speech**, worse on noise and Tamil-English code-mixing.
- **ASR speed/memory [verified]:** RTF 0.255 on 4× Cortex-A78, 1.33 on 2× Cortex-A55; peak RSS ~350 MB at 10 s, ~606 MB at 30 s, ~986 MB at 60 s → **cap utterances at 15–20 s**.
- **Mic contention [verified OS behaviour]:** across apps Android lets only one ordinary app receive audio; the other gets **silence, not an error**, and a voice call always wins. Within one app, use **one `AudioRecord` and fan out buffers** to KWS, ASR and recorder. Third-party apps cannot use the DSP hotword path, so always-on KWS is a real battery cost.
- **Contention mitigations [judgment]:** single capture + fan-out; phase gating (KWS always → ASR on trigger → SLM on demand → video only during SOS); cap ASR length and unload after decoding; cap SLM context at 1–2K; keep one LLM resident; `VOICE_RECOGNITION` source for ASR/KWS and `CAMCORDER` only for video; foreground service started while visible.

### Lane-1 unverified
No end-to-end Gemma 2B benchmark through ONNX Runtime GenAI on Android (speed figures are llama.cpp/ExecuTorch proxies); no measured KWS+ASR+SLM+video running together on a mid-range phone; no Tamil quality benchmark for Qwen; no measured battery drain for third-party always-on KWS.

---

## 2. Lane 2 — Platform, security, infrastructure, budget

### BLE
Right as a **trigger accessory** (pendant/bracelet), wrong as the SOS transport: BLE has no wide-area reach and cannot carry evidence (~200–300 kbps realistic). Android background-scan restrictions are strict (throttling, Doze, screen-off limits) and need service-UUID filters plus a foreground service or CompanionDeviceManager. A standalone cellular button is a different cost class ($35 dev kit verified; €146 retail tracker). India NB-IoT is metro-only, with SIM and TRAI M2M compliance. **Recommendation: phone-first core, BLE companion after pilot; a ring is the wrong form factor.**

### Rotating cryptography
The phrase is a **property, not a design**. Defensible shape: envelope encryption (**KMS KEK → per-record DEK**, ciphertext header with key id/algorithm/iv/tag), re-wrap job, overlap-then-retire, documented revocation and recovery; JWKS with `kid` for signing keys; Android Keystore/StrongBox on device (OWASP MASWE-0003). Anti-patterns: base64(secret+counter), keys in config, rotation by env edit + redeploy, no key-id record. **First move given this project's leaked-secret history: rotate the exposed B2 key, Neon password, JWT secret and Render env vars now**, then least-privilege per environment, CI secret scanning, and no production secrets in the Flutter binary. Managed KMS beats bespoke code.

### Token auth
Short-lived access JWT **5–15 min** (ES256/EdDSA; claims iss/aud/sub/exp/iat/jti/scope/roles/tenant) plus an **opaque single-use rotating refresh token**, stored hashed, with token-family reuse detection (**RFC 9700** / OAuth Security BCP), a session table or jti denylist, logout-all-devices, server-side re-check of every role decision, a pinned algorithm, no `none`, and no HS256 with a public secret. A static shared secret gives no expiry, revocation, least privilege, or containment after a leak.

### Cloud (verified 2026 prices)
Render Free 512 MB / 15-min spin-down (~1 min wake), Starter **$7/mo** (0.5 CPU / 512 MB), Standard **$25/mo** (1 CPU / 2 GB). Neon Free 100 CU-hours/project; Launch **$0.106/CU-hour**; Scale **$0.222/CU-hour**; storage **$0.35/GB-month**. B2 **$6.95/TB-month**, 10 GB free, egress free to 3× stored then $0.01/GB, transactions free. The ~100-upload ceiling is **memory-bound architecture**, not plan size: fix with presigned direct-to-B2 uploads, streaming, queue + worker, concurrency/size caps and B2 lifecycle rules **before** buying a bigger instance. Cost ladder [estimate]: demo $0–5 · always-on $12–20 · real pilot $50–70 · 1k–10k users $200–500. A "3-month upgrade cycle" must be threshold-driven (p95 latency, concurrent uploads, CU-hours, error rate, storage growth, 70/90/100% budget alerts) with change window, rollback, load test and vendor review each cycle.

### Budget
₹1 crore [estimate] = a **12-month small-team Chennai pilot with hardware prototypes**, not a launch envelope. At ₹88/USD with a paid small team and a 300–500-user 3-month pilot: engineering ₹52L · devices/hardware ₹4L · cloud ₹3L · model hosting/API ₹6L · legal/compliance/security ₹8L · pilot/field ops ₹12L · contingency ₹15L → **₹1 Cr**. Split: one-time ₹12L (12%) · recurring ₹73L (73%) · contingency ₹15L (15%); average burn ≈ **₹6.08L/month**. Unpaid founders frees ~₹50L. Compliance context: **DPDP Rules 2025** notified Nov 2025, phased; breach intimation **72 hours** to the Data Protection Board (Rule 7); penalties up to **₹250 crore** for failing reasonable security safeguards (PIB PRID=2190655).

---

## 3. Lane 3 — References identified, and what the notes miss

### References
| note | best candidate | confidence | question to settle it |
|---|---|---|---|
| T-Safe | Telangana Police Women Safety Wing ride-monitoring service/app (Mar 2024; 35,000+ rides in year one) | high | Competitor or integration model? |
| Disha Surekha | AP **Disha** app and its successor **Suraksha** ("Surekha" ≈ mis-transcription); alternative: a person's name | medium | Disha/Suraksha app, or a person/team? |
| AMTES | **Amtex Systems** — the vendor whose package id is TN's Kaaval Uthavi app | medium company / low role | Hosting/vendor partner, or the TN police app developer? |
| Nick Cloud | No commercial cloud of that name; possibly **NIC Cloud (MeghRaj)** or NxtGen | low | Website or invoice name? |
| Chennai One App | Chennai One, TN's integrated transport ticketing app (bus/train/metro), with women's SOS announced | high identity | Integration surface, or the Chennai One office/SEZ? |
| Gemini Z | No such product; maybe Gemini + Z.ai shorthand, a Gen-Z persona, or a UI style | low | Model option, feature, or style? |
| Prank Call Manager | Almost certainly the **fake incoming call** escape feature | medium | Fake call, or literal pranks? |
| BLS | Business-logic server, BLS signatures, or a BLE typo | low | Which meaning? |

### Blindspots (ranked)
1. **The SOS can look alive on a demo phone and be dead on a real one.** One test device, no OEM matrix, no offline path written. Cheapest check: 3 phones (Xiaomi/realme-class, low-end Samsung, iPhone) × 4 states (locked, swiped from recents, airplane mode, battery saver) = 12 runs, recording what reaches the server and after how long. *Do this before the next investor demo.*
2. **The CM-cell path is an approval process, not a pitch.** Procurement, security audit, data ownership, integration liability. Five questions to ask now: pilot district? TANSEED/procurement route? which audit? who owns the data? 112/ERSS integration and liability MoU?
3. **No written data map or retention rule for voice, transcripts and location.** One page: what/where/who reads/how long/how deleted + a consent sentence; check B2 region and key holders; lawyer confirms DPDP wording.
4. **The AI bill is unpriced per user.** One spreadsheet: cost per 1,000 SOS events at 1k/10k/100k users, cloud vs on-device.
5. **No one-sentence "why not just Kavalan?"** Three-column comparison (us/state apps/ORBII) plus a wedge sentence; ask five Chennai women which app they'd use and why.
6. **No stated adversary for the crypto.** One-page threat model with four attackers (network, thief, abuser with phone access, insider/police request); verify remote revocation and app-lock behind device biometrics.
7. **No false-alarm ladder.** Write it (in-app cancel → guardian call → SMS with location → 112) and run ten deliberate accidental triggers.

Watchlist: BLE range when the phone is taken · Gen-Z UI vs one-handed stress use · iOS parity · B2/Neon restore drill · wearable BOM certification · vendor dependency on AMTES or Nick Cloud.

### Checked and well covered
The MVP stack is boring in the right way (Flutter, Node/Express, Neon, B2) and plausible inside ₹1 Cr. Inference is heading local and cheap. The competitive landscape isn't blank. Security, BOM, servers and scalability are already evaluation headings. There is one real-device validation, not zero.

### Skippable for now (re-check trigger)
Multi-language ASR tuning (Tamil demo scheduled) · BLE hardware sourcing (hardware enters BOM) · Backup/DR/HA (first paid pilot or MoU) · Gen-Z polish (after stress-usability test) · iOS parity (named by investor/CM cell) · Formal certification (when CM cell sends its checklist) · Play background-location declaration (first Play release).

---

## 4. Merged priority list (across all three lanes)

| # | Do this | Why it blocks the most |
|---|---|---|
| 1 | Device matrix: 3 phones × 4 states; record what reaches the server and when | Every promise depends on the app surviving locked/offline/battery-saver; mic contention confirmed by lane 1 |
| 2 | Rotate exposed secrets (B2 key, Neon password, JWT secret, Render env) and add CI secret scanning | Leaks already happened; rotation is policy-free and cheap |
| 3 | One-page data map + consent sentence + retention rule for audio/location | DPDP Rules 2025: 72-hour breach notice, ₹250 crore penalty ceiling |
| 4 | Pin the product definition and the "why not Kavalan" wedge sentence | The AI list is oversubscribed because nothing decides what the product is |
| 5 | AI budget decision: **one** resident SLM (Qwen3-0.6B), Tamil ASR on demand, **no Gemma 2B on the phone** | Lane 1: 1.66 GB / 3–7 tok/s for Gemma vs 0.38 GB / ~19–25 tok/s for Qwen3-0.6B |
| 6 | Mic architecture: single `AudioRecord`, fan out to KWS/ASR/recorder | Other-app/call silence is OS behaviour, not a bug we can fix |
| 7 | Unit-cost spreadsheet for AI per 1,000 SOS events | Prevents ₹1 Cr from disappearing into inference |
| 8 | CM-cell five-question checklist before the next meeting | Converts a pitch into a process with named owners |

---

## 5. Questions the operator must answer

1. Did you mean the AP Disha app and the newer Suraksha app (not "Disha Surekha")?
2. Is AMTES Amtex Systems, and is it hosting, developing, or just referenced?
3. What is Nick Cloud — a real hosting vendor? Send the invoice or website name.
4. Does BLS mean business-logic server, BLS signatures, or was it BLE?
5. Is "Gemini Z" a model option, a feature, or a UI style?
6. Prank Call Manager: fake escape call, or literal prank calls?
7. What is the product in one sentence, and who pays first: women, institutions, or government?
