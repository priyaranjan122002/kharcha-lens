# KharchaLens — Google Play Readiness Audit

**Date:** 2026-12-10
**App:** KharchaLens 1.0.0+1 (`com.example.kharcha_lens`)
**Scope:** Flutter code, `android/` config, listing assets, privacy posture
**Skills used:** `app-store-compliance` (playbook + guard), `store-policy-compliance` (Flutter scanner)

## Update — 10 Dec 2026: fixes applied

| Finding | Status |
|---|---|
| C1 `com.example` package | ✅ Renamed to `app.kharchalens` (namespace, applicationId, Kotlin package + folder, iOS/macOS bundle ids) |
| H2 stock Flutter icon | ✅ Real adaptive icon (ring + ₹, brand #2563EB) at every density + 512×512 listing icon |
| H3 privacy policy URL | ✅ Hosted page at `web/privacy/index.html`, linked in Settings → Data & portability |
| H4 backup | ✅ `allowBackup=false` + `dataExtractionRules` excluding every storage domain |
| H5 listener disclosure | ✅ In-app disclosure dialog before the OS notification-access prompt |
| H6 data safety | ✅ Answers written in `docs/PLAY-DATA-SAFETY.md` (still to be entered in Play Console) |
| M1/M2 naming | ✅ `android:label`, `web/manifest.json`, `index.html` title and meta |
| M3 AAB build | ⬜ CI still builds split APKs; use `flutter build appbundle` |
| C2 debug signing | ❌ **Still blocking** |
| C3 SMS permissions | ❌ **Still blocking** |
| H1 contacts permission | ❌ High risk |

Score after this pass: **68 / 100** — blocked by C2 (signing) and C3 (SMS), both of which are unchanged by design in this pass.

---

## Verdict (as audited): 🚫 BLOCKED — do not upload yet

Readiness score: **42 / 100**

| Area | Score | Status |
|---|---|---|
| Package identity | 2/10 | ❌ `com.example` — upload will be rejected |
| Signing | 2/10 | ❌ release build uses the debug keystore |
| Permissions | 3/10 | ❌ restricted SMS permissions declared and used |
| Privacy / Data safety | 6/10 | ⚠️ policy written, not hosted; no backup rules |
| Listing assets | 3/10 | ❌ default Flutter icon, no 512×512, no graphics, no real screenshots |
| Build config | 9/10 | ✅ targetSdk 36 (meets Aug 2026 requirement) |
| App content | 6/10 | ⚠️ notification-listener disclosure needs work |

---

## Findings (ranked)

### CRITICAL — each one alone blocks or rejects the upload

| ID | Finding | Policy | Where | Fix |
|---|---|---|---|---|
| C1 | **Package name is `com.example.kharcha_lens`.** Play Console rejects `com.example.*` package names outright, and the ID is permanent after first upload. | Play Console upload validation | `android/app/build.gradle.kts` (namespace + applicationId), `MainActivity.kt`, `KharchaNotificationListener.kt`, Kotlin folder path | Change to a reverse-domain you control, e.g. `app.kharchalens` or `in.<yourname>.kharchalens`. Move `kotlin/com/example/kharcha_lens` → `kotlin/<new/path>`, update `package` lines and `namespace`. |
| C2 | **Release build is signed with the debug keystore** (`signingConfig = signingConfigs.getByName("debug")`, plus a TODO). Play rejects debug-signed artifacts, and debug keys are public. | Play app signing | `android/app/build.gradle.kts`; `.github/workflows/release.yml` | Create an upload keystore, add `key.properties` (git-ignored), wire a `release` signingConfig, enroll in Play App Signing, build an **AAB** (`flutter build appbundle`). |
| C3 | **`READ_SMS` + `RECEIVE_SMS` are requested and used** (`querySmsInbox()` reads the whole inbox). SMS is a *restricted* permission: Play only grants it to apps whose core function is being the **default SMS handler**, plus a narrow exception list. A UPI expense tracker does not qualify — this is the classic rejection/suspension for this app category. | Play SMS & Call Log permission policy | `AndroidManifest.xml`, `MainActivity.kt` (lines ~56–140, `querySmsInbox`) | Remove both permissions, the request flow, and `querySmsInbox`. Keep capture via the **Notification Listener** (already implemented) + manual add + share-sheet import. |

### HIGH

| ID | Finding | Policy | Where | Fix |
|---|---|---|---|---|
| H1 | **`READ_CONTACTS` is declared and used** to resolve payee names (`lookupContactName()` scans the entire contacts provider per lookup). Contacts access must be core to functionality and needs the Permissions Declaration form. Name-resolution is a convenience, not core — expect a policy question at minimum. | Play sensitive permissions / User Data | `AndroidManifest.xml`, `MainActivity.kt` | Remove `READ_CONTACTS` + the resolver; derive the merchant from the UPI handle / notification text, and let users rename merchants locally. |
| H2 | **Launcher icon is the stock Flutter logo** (442–1443 bytes per density — untouched template assets). There is no 512×512 hi-res icon for the listing. Generic template assets invite "minimum functionality / unfinished app" scrutiny and Flutter's logo is a trademark you should not ship. | Play store listing requirements; impersonation/IP | `android/app/src/main/res/mipmap-*/ic_launcher.png`; no `assets/icon/` source | Produce a real adaptive icon (foreground/background, 432×432 safe zone) + a 512×512 listing icon. |
| H3 | **Privacy policy has no public URL.** It exists at `docs/PRIVACY_POLICY.md` but Play requires a live, publicly reachable URL on the store listing and, for sensitive-data apps, linked in-app. | Play User Data policy; store listing requirement | `docs/PRIVACY_POLICY.md`, `web/`, `.github/workflows/pages.yml` | Publish the policy (GitHub Pages route `/privacy`, or Notion/GitHub Pages page) and add the URL to the listing and the in-app Settings → About screen. |
| H4 | **No Android backup hardening.** Without `allowBackup="false"` or `dataExtractionRules`, the financial SQLite DB can be uploaded to Google Drive via Auto Backup. Not a store rejection, but a privacy-policy contradiction ("zero cloud") and a data-safety answer mismatch risk. | Play Data safety accuracy | `AndroidManifest.xml` | Set `android:allowBackup="false"` and add `android:dataExtractionRules` / `fullBackupContent` excluding the DB, or explicitly document backup as a data transfer. |
| H5 | **Notification-listener access lacks a documented prominent disclosure.** The service is correctly declared (`exported="false"`, `BIND_NOTIFICATION_LISTENER_SERVICE`) and there is a settings-intent flow, but Play expects an in-app explanation of *what is read, why, and that it stays on device* before the OS prompt, and reviewers may request a demo video. | Play User Data / prominent disclosure | `KharchaNotificationListener.kt`, capture onboarding in `lib/` | Add a pre-permission screen (what is captured, on-device only, how to revoke), record a short demo video for the Play Console declaration. |
| H6 | **Data safety form is undeclared.** With SMS/contacts removed the honest answer is *no data collected, no data shared* — but the form must still be completed, and it must stay consistent with the privacy policy and the notification access. | Play Data safety | Play Console | Fill it as "No data collected / No data shared", then re-check after any SDK is added. |

### MEDIUM

| ID | Finding | Fix |
|---|---|---|
| M1 | App label is `kharcha_lens` (snake_case) under the icon; iOS display name is "Kharcha Lens" (inconsistent). | `android:label="KharchaLens"`; unify iOS `CFBundleDisplayName`. |
| M2 | `web/manifest.json` still ships template values: name `kharcha_lens`, description "A new Flutter project.". | Fix name/short_name/description/colors; this also affects the demo site. |
| M3 | Release CI builds split APKs, not an AAB, and has no signing step — Play needs the AAB. | Add `flutter build appbundle --release`, upload keystore from secrets, optionally `r0adkll/upload-google-play`. |
| M4 | No in-app privacy policy / licence / data-export screen. Play reviewers look for the deletion/export path; for a local-only app an "Export my data" + "Delete all data" pair covers it. | Add Settings entries (CSV export exists already; add delete-all with confirm). |
| M5 | 4-digit PIN app lock is salted-SHA-256 (good) but only 10,000 possibilities — brute-forceable offline from the DB. | Fine as a convenience lock; add exponential backoff and state "not encryption" in the privacy policy. |
| M6 | `_ref_repos/` holds 766 MB of third-party app source (Cashew — GPL-3.0, oinkoin, flow, buckwheat, paisa, open-pencil). It is git-ignored and not shipped, but it pollutes every scan and is a licence-taint risk if any code was copied into `lib/`. | Keep it outside the project (e.g. `D:\refs`), or add a licence note per folder and confirm no copied code in `lib/`. |
| M7 | No `PrivacyInfo.xcprivacy` for iOS; no iOS usage strings beyond display name. | Add the privacy manifest before any App Store run. |

### Verified good ✅

- `targetSdk` resolves to **36** via Flutter 3.35.1 — meets the Play requirement for new apps from 31 Aug 2026.
- Zero network dependencies: no `http`/`dio`, no Firebase, no analytics, no ads, no IAP. Data-safety story is genuinely simple.
- No `INTERNET` permission requested — consistent with the offline claim.
- No account, no backend → **no account-deletion requirement**, and the "login" screen is a local PIN/biometric gate only (not a cloud account), so Guideline 5.1.1(v) does not apply.
- Notification listener service is not exported and requires the OS-level grant.
- 61 Dart files, tests present, CI runs `flutter test` — no "empty app" risk.

---

## Fix order (shortest path to a submittable build)

1. **C1** rename the package (30 min, do it before anything else — the ID is permanent).
2. **C3** remove SMS permissions + code; **H1** remove contacts.
3. **C2** upload keystore + `bundle` build + Play App Signing.
4. **H2** real icon; **M1/M2** naming.
5. **H3** host the privacy policy; **H6** fill Data safety; **H4** disable backup.
6. **H5** pre-permission disclosure screen + demo recording.
7. Two 1080×1920 screenshots (min), feature graphic 1024×500, short + full description.

## Listing metadata limits (for step 7)

- Title ≤ 30 chars, short description ≤ 80, full description ≤ 4000 (all indexed on Play).
- Icon 512×512 PNG (32-bit), feature graphic 1024×500, phone screenshots 2–8 at ≥ 1080×1920.
- New **personal** developer accounts must run a closed test with 12 testers for 14 days before production.

## Note on the remaining scan

The `store-policy-compliance` scanner first locked onto `_ref_repos/oinkoin/android/...` and `_ref_repos/flow/ios/...` instead of this project's own manifest. All findings above were verified against `android/app/src/main/AndroidManifest.xml`, `android/app/build.gradle.kts`, `MainActivity.kt` and `pubspec.yaml` directly. Excluding `_ref_repos/` from scans is recommended.
