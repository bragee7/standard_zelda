# Project Notes: Research Report + Blindspot Audit

*Generated: 18 December 2026 · Method: deep-research skill (web search endpoint unavailable this session, direct fetch available) + blindspot-audit skill (normal mode)*

**Confidence: Medium.** Live search could not run on this bench, so nothing below was discovered fresh from the open web this session. Statements marked **(verified now)** were checked against a primary document fetched during this run; everything else is from trained knowledge and must be re-checked before it goes into a budget or an SRS. Nothing here is a substitute for vendor quotes or a lawyer.

---

## Executive Summary

The notes are a technology wish-list, not yet a product definition. Six of the eight named technologies are sound *individually*; the danger is that several of them cannot run *together* on one phone, and two ("rotating cryptography", "BLE") are being asked to do jobs they cannot do. The single biggest decision missing is who the user is and who pays: every technology choice below changes depending on whether this is a women-safety SOS app, a Gen-Z consumer app, or an enterprise tool. On the AI side, shipping both Qwen and Gemma on-device is not realistic; pick one small model for the phone and keep the bigger one server-side. ONNX is a real deployment path (Execution Providers for Android include NNAPI, XNNPACK and Qualcomm QNN). The strongest parts of the notes are token-based auth and the BLE idea for a low-power companion button; the weakest are the crypto requirement and the cost section.

---

## 1. Per-Technology Verdicts (is this the best option?)

### 1.1 Qwen SLM + Gemma 2B together on device: **not the best** — pick one

- On-device language models cost roughly 0.6–1 GB of RAM per billion parameters at 4-bit, plus KV cache. Gemma 2B alone is close to 1.5–2 GB at runtime; Qwen at 0.5B–1.8B is another 0.5–1.5 GB. A mid-range Android phone has 4–8 GB total and the ZELDA app already runs a mic stream, a camera recorder and background services.
- Recommended split: **one ~0.5–1B model on the phone** (Qwen3-0.6B/1.7B or Gemma-3-1B class, int4) for offline intent/keyword help, and **Gemma 2B or larger on the server gateway** for anything heavy. This keeps the phone responsive and the battery alive.
- Alternatives worth evaluating: Phi-3.5-mini, Llama 3.2 1B/3B, SmolLM2-1.7B. All have ONNX exports and run under onnxruntime-genai.
- Caveat: exact RAM/energy numbers must be measured on the target phone; do not size a device fleet from a spec sheet.

### 1.2 ONNX Gateway

- ONNX Runtime is a legitimate on-device runtime. Its Android Execution Providers include **NNAPI, XNNPACK and Qualcomm QNN** (verified now: onnxruntime.ai execution-providers page). For Snapdragon phones QNN is the fast path; XNNPACK is the universal CPU fallback.
- Caveat: NNAPI has been signalled for deprecation by Google (medium confidence, re-check), so design for QNN + XNNPACK rather than betting on NNAPI.
- Verdict: **keep ONNX**, but define "gateway" precisely: a local inference service inside the app, or a server endpoint? The notes conflate the two.

### 1.3 ASR transcript

- On-device Tamil ASR is the hardest item on the list. Whisper-small class models (~0.24B, roughly 200–500 MB depending on quantisation) understand Tamil but are not strong in noisy street audio; IndicWhisper/IndicConformer-style models are the Tamil-first alternatives.
- ZELDA already ships sherpa-onnx for keyword spotting, so running ASR through the same runtime keeps one native dependency instead of three.
- The real constraint: **ASR + KWS + SLM cannot all listen at once.** Mic arbitration must be designed: KWS always-on (tiny), ASR only after a trigger, SLM only for text.
- Alternative if accuracy disappoints: server-side ASR on a short uploaded clip, accepting the privacy cost and documenting it.

### 1.4 Low-cost BLE: **right idea, wrong scope if it carries media**

- BLE is excellent for a **panic button, wearable or ring** that wakes the phone: low power, cheap chips, works at 10–50 m. BLE peak throughput is about 1–2 Mbps theoretical and far less in practice, tuned for power rather than speed.
- BLE is **not** a transport for audio or video, and Android restricts background scanning. If the requirement is "SOS button pairs with the app", BLE is the best option. If it is "stream the camera over BLE", it will fail.
- Alternatives for a phone-free button: LTE-M/NB-IoT or a plain SMS-enabled tracker, at higher cost and subscription.

### 1.5 Rotating cryptography: **underspecified; as written it is security theatre**

- What actually protects data: TLS everywhere, Android Keystore for device keys, envelope encryption for evidence, versioned keys with a key id, and audited rotation via a KMS. Custom "rotating crypto" written in-house is a liability.
- Define rotation as a policy: JWT signing keys per quarter, evidence-encryption data keys per case, database credentials per 90 days. Without a key store, "rotation" means nothing.
- Legal overlay: continuous location and identifiable audio are personal data. Under the DPDP Act 2023 design for purpose-specific consent, Tamil notice, withdrawal and erasure. A lawyer must confirm the final design.

### 1.6 Token-based authentication: **the best of the six, keep it**

- Standard design: short-lived access JWT (10–15 min) with `kid` header, refresh token rotation with reuse detection, server-side revocation list, role claims for guardian/police/station/admin.
- The current ZELDA deployment signs with a single static secret; rotation with a JWKS endpoint is the upgrade.

### 1.7 The named references

- **AMTES** is very likely **Amtex Systems**, the company that built Kavalan/Kaaval Uthavi (it is the app's developer of record) — flag for confirmation.
- **Disha** is most likely the Andhra Pradesh Disha women-safety app (medium confidence).
- **T-Safe, Nick Cloud, Chennai One App, Gemini Z, Prank Call Manager, BLS** could not be identified with confidence without live search. The notes themselves mark them unknown; do not price or architect around them until confirmed.

---

## 2. Blindspot Audit (normal mode)

Cap: 3–7 findings, ranked by consequence × likelihood the owner has not considered them.

### Finding 1 — There is no product definition, only a stack
**Consequence:** every item in the notes is justified differently depending on who the user is (women in danger, Gen-Z consumers, or an enterprise/institution), and the budget cannot be allocated until that is fixed.
**Evidence:** the document lists technologies and UI adjectives; no problem statement, user, buyer or success metric appears.
**Cheapest check:** one sentence, written down: "For [who], who [need], this app [does what], unlike [alternative]."
**Awareness:** unconfirmed. **Disposition:** pending.
Priority: high · Confidence: high.

### Finding 2 — The on-device AI budget is oversubscribed
**Consequence:** Qwen + Gemma 2B + ASR + KWS + camera recording on one phone will overheat, drain battery and get background-killed by MIUI/ColorOS-style managers.
**Evidence:** ZELDA's own pilot risks already include OEM battery killers; adding four model runtimes multiplies it.
**Cheapest check:** on one mid-range phone, measure RAM and battery over an hour with KWS + ASR + one 1B model loaded.
**Awareness:** unconfirmed. **Disposition:** pending.
Priority: high · Confidence: high.

### Finding 3 — "Rotating cryptography" without key management is not security
**Consequence:** an investor or auditor will treat it as a red flag; a real incident will expose it.
**Evidence:** no key store, rotation period, key hierarchy or threat model is named.
**Cheapest check:** write the key inventory (what key, where stored, who rotates, how revoked) on one page.
**Awareness:** unconfirmed. **Disposition:** pending.
Priority: high · Confidence: high.

### Finding 4 — Legal exposure is unnamed
**Consequence:** always-on mic, location trails and hostel/student data trigger DPDP consent duties, Play Store review and evidence-admissibility questions that no amount of engineering closes.
**Evidence:** the notes mention none of consent, retention, minors, or court use.
**Cheapest check:** one hour with a lawyer before the SRS is frozen.
**Awareness:** unconfirmed. **Disposition:** pending.
Priority: high · Confidence: medium-high.

### Finding 5 — The ₹1 crore budget has no shape
**Consequence:** a single number with no split cannot be defended; cloud, models, phones, salaries and compliance each draw from it.
**Evidence:** only "₹1 Crore" and "monthly cost" appear.
**Cheapest check:** a three-column sketch: one-time (devices, dev), monthly (cloud, ASR/SLM hosting), contingency (legal, pilot). Label every figure estimate until quoted.
**Awareness:** unconfirmed. **Disposition:** pending.
Priority: medium · Confidence: high.

### Finding 6 — Feature parity is already lost to free incumbents
**Consequence:** Kavalan (state, free), ORBII (voice SOS, free start) and 112 India already do the obvious things; a Gen-Z UI does not answer "why this app".
**Evidence:** this session's earlier competitive research on Kavalan and ORBII.
**Cheapest check:** a one-page table of the five features you think are yours vs what the free apps already ship.
**Awareness:** unconfirmed. **Disposition:** pending.
Priority: medium · Confidence: high.

### Finding 7 — The Prank Call Manager may damage the emergency product
**Consequence:** a fake-call feature inside a safety app can contaminate its emergency credibility and its Play Store review; it also implies deception features the notes never bound.
**Evidence:** the item is a bare name.
**Cheapest check:** decide whether it is a *discreet escape-call* feature (common in safety apps) or actual prank calls, and name the user benefit.
**Awareness:** unconfirmed. **Disposition:** pending.
Priority: low-medium · Confidence: medium.

### Checked and well covered
- Token-based auth is a sound default and already partly built in ZELDA.
- BLE for a low-power companion button is a reasonable, cheap idea.
- ONNX as a runtime is real and supported on Android (verified now).
- The notes mark their own ambiguous items as needing confirmation, which is honest.

### Skippable for now (with re-check trigger)
- Gen-Z visual polish — revisit when the core SOS flow is demoable.
- 3-month upgrade cadence — revisit when there is a paying customer.
- BOM detail for unconfirmed references (T-Safe, Nick Cloud, Gemini Z) — revisit after names are confirmed.
- Gemma 2B on device specifically — revisit only if a 1B model measurably fails the task.

---

## 3. Recommended Architecture Direction

| Layer | Recommendation | Why |
|---|---|---|
| Phone AI | KWS always-on + one 0.5–1B int4 SLM, ONNX Runtime with XNNPACK/QNN | one inference budget, battery survives |
| Server AI | Gemma/Qwen 2B+ class behind an API | quality where power exists |
| ASR | On-demand only, after trigger; Tamil-first model | accuracy vs battery trade |
| BLE | Companion button/wearable only | BLE cannot carry media |
| Auth | Access JWT 15 min + rotating refresh + JWKS | standard, auditable |
| Crypto | Keystore + envelope encryption + published rotation policy | real security, not vibes |
| Budget | Split ₹1 crore into one-time / monthly / contingency before any vendor call | defensible numbers |

---

## 4. Known Gaps in This Report

- Web search was unavailable, so no fresh source discovery, no current pricing, and no verification of model releases newer than training data. Re-run the deep-research skill with firecrawl/exa configured before quoting any live figure.
- The ONNX Runtime Execution Provider list was verified from onnxruntime.ai during this run; NNAPI deprecation status was not.
- Company/app references (T-Safe, Nick Cloud, AMTES, Gemini Z, Chennai One, Prank Call Manager, BLS) remain unidentified pending confirmation.
- All cost figures must be treated as placeholders until quoted.
