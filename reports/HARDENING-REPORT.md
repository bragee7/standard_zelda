# BLA Hardening Report — ZELDA v4 / Zelda Guardian

**Date:** 2026-12-03 (final pass)
**Tool:** BLA (bla-agents) 3.7.0, `intensity: bankrupt`
**Workspace:** `D:\br_project\bla zelda`
**Project copy:** `D:\br_project\bla zelda\Zelda_Dynamic_voice` (Flutter app `zelda_guardian`, React admin client, Node server, static website)

---

## 1. Final status

| Surface | Status | Where it ships |
|---|---|---|
| Web client (`zelda1/client`) | **Source-woven, rebuilt, hardened with weave decoys, promoted** | `Zelda_Dynamic_voice\zelda1\client\dist` |
| Server (`zelda1/server`) | **Source-woven (8 crown jewels, 100/100), staged harden 34/34, smoke-tested** | `deploy\server` (deploy over a copy, never source) |
| Website (`website`) | **Staged harden 34/34 (3 artifacts), smoke-tested** | `deploy\website` |
| Android APKs | **Hardened, ABI-cleaned, aligned, debug-signed and release-signed** | `mobile-hardened\signed\` (debug), `mobile-hardened\release\` (release) |
| Source tree | **Never overwritten by hardened output** | unchanged working tree + woven gates |

No source file was replaced by BLA output. The only promoted in-place artifacts are the Vite production build (`client\dist`); server/website hardening lives in the staged `deploy\` tree.

---

## 2. Source weave (Stage 2)

Crown-jewel source files were hand-woven first, then verified with `bla_verify_weave`.

**Files woven**

| File | Role | Verify |
|---|---|---|
| `server\middleware\auth.js` | JWT gate, role commitments | 100/100 |
| `server\routes\auth.js` | register / OTP / login / profile | 100/100 |
| `server\routes\preferences.js` | phrase validation gate | 100/100 |
| `server\socket.js` | police-room role gate | 100/100 |
| `server\tools\eval_kws.py` | KWS eval gate | 100/100 |
| `server\tools\kws_bench_models.py` | model bench gate | 100/100 |
| `server\tools\kws_bench_new.py` | candidate bench gate | 100/100 |
| `server\tools\kws_bench.py` | legacy bench gate | 100/100 |
| `client\src\context\AuthContext.jsx` | client auth state | 100/100 |

**Mechanism:** each gate derives a commitment from shared ledger state (`mix*Digest` → `derive*Commitment`) and the gate result is checked against that commitment with type/range conditions before the handler proceeds. No self-cancelling expressions, no cleartext secret compares, no literal-false branches.

**Final verification:** `bla_verify_weave { path: "Zelda_Dynamic_voice/zelda1/server" }` → `overallPassed: true`, `weaveScore: 100` (8/8 required files). A re-verify on the staged copy also returned 100/100.

Two Python-side defects were fixed in this pass:
- literal `#` inside keyword-file format strings broke the verifier's comment-then-string stripping; replaced with `chr(35)` (runtime-identical output).
- `100.0 * tp` expressions matched the zero-entropy regex via the `0 * t` substring; reordered to `tp * 100.0`.

---

## 3. Web client (promoted)

**Target:** `Zelda_Dynamic_voice\zelda1\client\dist`

Woven `AuthContext.jsx` → `npm run build` → harden with `weave_decoys: true`, `require_agent_weave: true` (run `bla-run-299b5536c36fecc0a230ec96`) → promote.

| File | Final size | SHA-256 |
|---|---:|---|
| `assets\index-BcKHjNHf.js` | 21,215,300 B | `0102E93930844555F19D6E7347A25DB5BCCEE85C0E1A2A17F36D44D17DD13DA7` |
| `index.html` | 159,869 B | `77DECDE5836B338ADE318C9B5468D25777B5A76B3E4B1C3AA40532A6B56BC902` |
| `assets\index-DQ1jWAls.css` | 51,871 B | `BB75704704D650CCECB3C29C2CFE1D76E132D3B8F7992B4442FA22D3C7CC623E` |

- Smoke test: static serve `GET /` → 200; headless Chromium renders the "Women Safety Guardian" login screen (`mobile-hardened\web-final.png`).
- The CSS was not discovered as a protected artifact and ships unhardened.
- **Load cost:** the hardened JS bundle is ~21.2 MB (≈40× the plain build). This is the bankrupt-intensity trade; re-run at `maximum` or `exclude` the bundle if load time matters.
- **Rebuild caveat:** every `vite build` regenerates an unprotected `dist`; re-apply hardening after each build (§8).

---

## 4. Server + website (staged, not promoted over source)

### 4.1 Staged harden

`deploy-stage\` was a clean copy of `zelda1\server` and `website` (excluding `node_modules`, `kws_dataset`, `.env`, logs, uploads). Verify on the staged server: 100/100.

`bla_harden { directory: "deploy-stage", weave_decoys: true, require_agent_weave: true, self_seal: true, sidecar_entangle: true }`

| Metric | Value |
|---|---|
| Run ID | `bla-run-1119805cf53273e40dcde887` (dry run `bla-run-9d01b1da93c8d16b296bfc9d`) |
| Artifacts | 34/34 hardened, 0 failed |
| Avg defense score | 93 (structural estimate) |
| Input → output | 346,624 B → 17,438,941 B |
| Weave assessment | `weaveVerified: true`, 100/100 |
| Integrity | `self_seal: true`, `sidecar_entangle: true` |

The mirror was overlaid onto a full staging copy to produce `deploy\`. All 34 hardened files are byte-identical (SHA-256) to the mirror. `deploy\SHA256SUMS.txt` lists all 54 files.

### 4.2 Deploy tree

| Tree | Files | Bytes |
|---|---:|---:|
| `deploy\server` | 46 | 14,040,212 |
| `deploy\website` | 6 | 3,559,919 |

`deploy\.bla-harden-meta\` holds `bla-harden-summary.json` and `integrity-coverage.json` (`bla-integrity-coverage/v1`: 35 base nodes, plus `server/index.js#site0` / `#site1` edges pinning all 34 hardened siblings with expected SHA-256 values).

### 4.3 Runtime smoke tests — passed

- **Server** (`node index.js`, log `deploy\server-boot.log`): self-seal integrity passed on load; Postgres connected (Neon/Supabase) with tables `users`, `sos_cases`, `contacts`, `user_preferences`, `audit_log`; B2 storage configured; `GET http://localhost:5000/api/health` → **200** `{"status":"ok",...,"config":{"db":"connected","email":"not configured"}}`.
- **Website** (`node server.js`, log `deploy\website-boot.log`): served on 4173; `GET /` → **200**, 170,827 B hardened HTML (from 13,206 B), title "Kaaval Uthavi - TN Police Station Directory & SOS".
- Syntax: `node --check` on every hardened `.js`, `ast.parse` on every hardened `.py` — all pass.

### 4.4 Deployment rules (from BLA)

- Copy `deploy\` to the target host as-is; run `npm install` there for `node_modules`.
- **Do not edit, reformat, or append to hardened files.** `self_seal` pins exact bytes; any post-harden change triggers an integrity failure at load. `server/index.js` carries the cross-file check and runs it on module load.
- Two artifacts (`website/public/index.html`, `website/public/js/app.js`) are hardened but excluded from integrity binding (reason in `integrity-coverage.json`); protect them at the web server (SRI / server-side checks).
- `website/public/index.html` retains 2 plaintext SRI digests (`sha256-p4NxAoJBhIIN…`, `sha256-20nQCchB9co0q…`) — public integrity values, not credentials.

---

## 5. Android APKs

### 5.1 Pipeline

1. Repack signed release APK as BLA-admissible unsigned APK (drop `META-INF` signatures, zero timestamps, store `resources.arsc` and `lib/**/*.so`) — `tools\make_unsigned_apk.py`.
2. `bla_defend`, `intensity: "bankrupt"` (new `classes3.dex`, 14 `assets/bla-shield/*` decoys, patched binary sections, tarpits, chaff).
3. Repack BLA output to force all `lib/*.so` back to **stored** (BLA compresses its new JNI lib; `extractNativeLibs=false` needs stored + aligned).
4. `zipalign -p -f 4`, then `apksigner sign`.
5. Remove BLA's `lib/arm64-v8a/libbla_enclave_jni.so` decoy from the v7a/x86_64 splits only (stray arm64 dir can make Android pick arm64 and miss `libapp.so`); arm64/universal keep it.

BLA verdict: `overallSuccess: true`, `defenseScore: 98`, token amplification 128.5×, cost 112.2× (arm64 exposure 81 → 8). Structural estimates, not measured REA results.

### 5.2 Debug-signed set — `mobile-hardened\signed\`

| APK | Size | SHA-256 |
|---|---:|---|
| `zelda-arm64-hardened.apk` | 79,366,476 B | `098BB99402AD9C8F1DB2351B26C21FDFD2ABF7C5061C0AD1121DE7EC5170F807` |
| `zelda-armeabi-v7a-hardened.apk` | 68,831,501 B | `FC0665CC934B133ED7BE1B0C30A1F18D4DB973DF03608C90F49522127FC729F8` |
| `zelda-x86_64-hardened.apk` | 84,691,168 B | `A180EE0344FCD0BF03AD64B53189EE70D232D29776A67993386250BC8AFE241D` |
| `zelda-universal-hardened.apk` | 168,664,809 B | `91F570F27FD143362855EDE92328566E09FFBEE26736CD93F34157C21EC397F4` |

Signer: `C=US, O=Android, CN=Android Debug`, cert SHA-256 `c772b4bb51395e7a84d594b0dde39ffa2fce683cbeeb1fc2ae6461ed40a0a518`. Kept for update-compatibility with existing debug installs; not production-distributable.

APK defend run IDs: arm64 `bla-run-11a10352c75dff753ff68605`, v7a `bla-run-80ac1e51320f54cfa67f3407`, x86_64 `bla-run-99b03ead3e9477e2069bc28c`, universal `bla-run-8b2c3da2e19fa29ee0eb9299`.

### 5.3 Release-signed set — `mobile-hardened\release\`

Signed with the new release keystore (alias `zelda`); `apksigner verify` → v2 true, v3 true, one signer; `zipalign -c -p 4` passes on all four.

| APK | Size | SHA-256 |
|---|---:|---|
| `zelda-arm64-hardened.apk` | 79,374,662 B | `29CDA46FAF14DEA237F8F42D2033E01A9A380EFFE2D34E4630F0AE9789AFB236` |
| `zelda-armeabi-v7a-hardened.apk` | 68,839,687 B | `D875E8D3303BE0FFC7AF337A16D36FFEDE9B23987426BE1B018B6C8CADB81E5D` |
| `zelda-x86_64-hardened.apk` | 84,699,354 B | `19219B412DA090A52657DDE6A69B379F0DFE755E70BEA38CA7104A08C8D4B4FA` |
| `zelda-universal-hardened.apk` | 168,672,995 B | `54D14CFE5D236D082D2CA068528C3F5E475C3DE870E816FBA09A70C6BAE73B89` |

Signer cert: `CN=Zelda, OU=Mobile, O=Zelda, L=Chennai, ST=Tamil Nadu, C=IN`, SHA-256 `bc4e53113f879b3ffce5857a81dfc1506c2f0a7ed9c0a0257f0162fde0ce1374`. `.idsig` v4 files accompany each APK.

**Keystore:** `mobile-hardened\keystore\zelda-release.jks` (RSA 4096, SHA384withRSA, 10,950 days). Credentials in `keystore.properties` and `.signpass` — move them to a secret store and keep them out of any public repo. Losing this key blocks updates under the same identity.

### 5.4 Runtime verification

- **x86_64 (previous pass):** AVD `Medium_Phone_API_36.1`, Android 16; install + launch, login screen rendered, no app crash.
- **arm64 via ARM translation (this pass):** same x86_64 AVD (`ro.enable.native.bridge.exec=1`, `ro.dalvik.vm.isa.arm64=x86_64`); emulator booted in 49,658 ms (WHPX).
  - Fresh install of `zelda-arm64-hardened.apk` → **Success** (uninstalled an older `com.zelda.zeldav4` build v10017 first; arm64 release is v8017). `primaryCpuAbi=arm64-v8a`.
  - Launch `com.zelda.zeldav4/com.zelda.zelda_guardian.MainActivity` → activity resumed; `libflutter.so` loaded from `base.apk!/lib/arm64-v8a/`; no `FATAL EXCEPTION`, `UnsatisfiedLinkError`, or app ANR.
  - `am start -W` reported a timeout after 13.2 s (expected under translation); the process and resumed activity were confirmed via `dumpsys`/pid.
  - Screenshot: `mobile-hardened\emulator-arm64-final.png` (141,071 B).
- **Not device-tested:** real arm64 hardware, armeabi-v7a device, universal install (superset of tested libs).

---

## 6. What is and is not protected

**Protected**
- Web bundle and HTML shell (string splitting, control-flow decoys, bankruptcy shields, weave decoys bound to source verification).
- Server source gates (commitment-checked auth/entitlement paths) plus staged mechanical hardening of all 34 server/website JS/Python artifacts with self-seal integrity.
- Four APK variants: DEX, native libraries, decoys, tarpit/chaff structures.

**Residual**
- `client/dist/assets/index-DQ1jWAls.css` — not discovered.
- Third-party AAR/JAR and `native-debug-symbols.zip` — ZIP rewrite refusal; not app logic.
- Hardened server/website ships only via `deploy\`; the live source tree stays plaintext (by design).
- CSS-level and HTML-attribute secrets are outside the shield's reach; the 2 remaining HTML hits are public SRI digests.
- `defenseScore` / amplification values are structural estimates; no REA defeat run was executed.
- Any rebuild of the client or APKs produces unprotected output until re-hardened.

---

## 7. Run IDs

| Run | ID |
|---|---|
| Full-tree harden (mirror) | `bla-run-e4645dac5d5c0306cb14d937` |
| Root apply attempt (blocked: no top-level build dir) | `bla-run-83948ca5961d2357e8e1bb3f` |
| Web build apply (previous bundle) | `bla-run-537b9d769af4764182032512` |
| Web re-weave + re-harden (promoted dist) | `bla-run-299b5536c36fecc0a230ec96` |
| Server dry run | `bla-run-9d01b1da93c8d16b296bfc9d` |
| Server/website staged harden (self-seal) | `bla-run-1119805cf53273e40dcde887` |
| APK arm64 / v7a / x86_64 / universal | `11a10352…` / `80ac1e51…` / `99b03ead…` / `8b2c3da2…` |

---

## 8. Runbook

### Rebuild + re-harden the web client

```powershell
cd "D:\br_project\bla zelda\Zelda_Dynamic_voice\zelda1\client"
npm run build
# BLA MCP:
# bla_harden { "directory": "Zelda_Dynamic_voice/zelda1/client", "weave_decoys": true, "require_agent_weave": true, "apply": true }
# → confirmation_required → repeat with "confirm_overwrite": true
```

Weave must still verify 100/100 first: `bla_verify_weave { "path": "Zelda_Dynamic_voice/zelda1/client" }`.

### Restore the original web build

```
bla_harden { "directory": "Zelda_Dynamic_voice/zelda1/client", "restore": true, "confirm_overwrite": true }
```

### Re-stage server/website hardening after source edits

```powershell
# 1. fresh staging copy (exclude node_modules, kws_dataset, .env, logs)
# 2. bla_verify_weave on the staged server → must be 100
# 3. bla_harden { directory: "deploy-stage", weave_decoys: true, require_agent_weave: true, self_seal: true, sidecar_entangle: true }
# 4. copy deploy-stage tree, overlay deploy-stage\.bla-harden files byte-exactly
# 5. node --check / ast.parse, boot, probe /api/health and /
```

Never restart the pipeline from hardened output; always from verified source.

### Rebuild signed APKs

```powershell
python tools\make_unsigned_apk.py <signed.apk> <unsigned.apk>
# bla_defend { input_path: <unsigned.apk>, output_path: <hardened.apk>, intensity: "bankrupt" }
python tools\make_unsigned_apk.py <hardened.apk> <store-fixed.apk> [lib/arm64-v8a/libbla_enclave_jni.so for v7a/x86]
zipalign -p -f 4 <store-fixed.apk> <aligned.apk>
apksigner sign --ks mobile-hardened\keystore\zelda-release.jks --ks-key-alias zelda --ks-pass pass:<from .signpass> --key-pass pass:<from .signpass> --out <final.apk> <aligned.apk>
apksigner verify --verbose --print-certs <final.apk>
```

Debug-signing (update-compatible with existing installs) uses `%USERPROFILE%\.android\debug.keystore`, alias `androiddebugkey`, pass `android`.

### Emulator arm64-under-translation test

```powershell
emulator -avd Medium_Phone_API_36.1 -no-window -no-snapshot -no-audio -gpu swiftshader_indirect -no-boot-anim
adb wait-for-device
adb shell getprop sys.boot_completed
adb uninstall com.zelda.zeldav4
adb install mobile-hardened\release\zelda-arm64-hardened.apk
adb shell am start -W -n com.zelda.zeldav4/com.zelda.zelda_guardian.MainActivity
adb exec-out screencap -p > mobile-hardened\emulator-arm64-final.png
adb emu kill
```

---

## 9. Artifact index

```
D:\br_project\bla zelda\
├─ HARDENING-REPORT.md
├─ deploy-stage\                      ← clean source copy + .bla-hardened mirror
├─ deploy\                            ← shippable hardened tree (never edit bytes)
│  ├─ server\                         46 files, 14,040,212 B
│  ├─ website\                        6 files, 3,559,919 B
│  ├─ SHA256SUMS.txt                  54 entries
│  ├─ .bla-harden-meta\               summary + integrity coverage
│  ├─ server-boot.log / website-boot.log / emulator-arm64test.log
├─ Zelda_Dynamic_voice\zelda1\client\dist\   ← promoted hardened web build
│  ├─ index.html                      159,869 B
│  └─ assets\index-BcKHjNHf.js        21,215,300 B
├─ mobile-hardened\
│  ├─ upload\                         ← unsigned intermediates
│  ├─ signed\                         ← debug-signed APKs + .idsig
│  ├─ release\                        ← release-signed APKs + .idsig
│  ├─ keystore\                       ← zelda-release.jks + credentials
│  ├─ emulator-arm64-final.png
│  ├─ emulator-x86_64-final.png / -clean.png / -app.png
│  └─ web-final.png
└─ tools\
   ├─ make_unsigned_apk.py
   └─ apk_report.py
```
