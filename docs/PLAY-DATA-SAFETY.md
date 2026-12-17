# Play Console — Data safety answers (KharchaLens 1.0.0)

The app is **offline-first with an optional account**: guest mode sends nothing, and signing in with
Google or email syncs transactions, budgets and split groups through **Firebase Authentication +
Cloud Firestore (Google LLC)**. These answers must match `web/privacy/index.html` and the code.

## Section 1 — Data collection and security

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **Yes** — only when the user creates an account; guest mode collects nothing |
| Is all user data collected by your app encrypted in transit? | **Yes** (Firebase SDKs use HTTPS/TLS) |
| Do you provide a way for users to request that their data be deleted? | **Yes** — in-app: Settings → Data & portability → Delete account & data. Web: `https://priyaranjan122002.github.io/kharcha-lens/delete-account/` |

### Data types to tick

| Category | Data type | Collected | Shared | Optional? | Purposes |
|---|---|---|---|---|---|
| Personal info | Name | Yes | No | Yes (account only) | App functionality, Account management |
| Personal info | Email address | Yes | No | Yes (account only) | App functionality, Account management |
| Personal info | User IDs (Firebase UID) | Yes | No | Yes (account only) | App functionality, Account management |
| Financial info | Other financial info (transactions: amount, merchant, category, date, payment method) | Yes | No | Yes (account only) | App functionality |
| App info & performance | Device or other IDs (Firebase app-instance ID) | Yes | No | Yes | App functionality |
| Photos and videos | Photos (optional profile photo) | Yes | No | Yes | App functionality |

- **Data is processed ephemerally?** No — it is stored in the user's Firestore space and Firebase Auth.
- **Is data shared?** Select **No**. Google acts as a service provider/processor for Firebase; the data
  is not shared with third parties for their own use.
- **Guest mode** does not create an account, does not contact Firebase and stores everything in local
  SQLite; nothing leaves the device.

## Section 2 — Permissions their justification form will ask about

| Permission | Declaration form | Answer |
|---|---|---|
| `INTERNET` | None | Required for Firebase account sign-in and sync; app works offline without it |
| `READ_SMS` + `RECEIVE_SMS` | SMS & Call Log permissions | Core functionality: reading the user's own bank/UPI SMS to build their expense history, entirely on-device. ⚠️ **Restricted permission** — very likely rejected for a non-default-SMS app. See audit C3. |
| `READ_CONTACTS` | Sensitive permissions | Optional: resolving a saved contact name for a transfer. ⚠️ Unlikely to be accepted as "core functionality". See audit H1. |
| Notification access | Not a form, but reviewers may ask | Include the in-app disclosure (Settings → Auto-capture) and a 30–60 s screen recording. |
| `USE_BIOMETRIC` | None | Standard, no form. |

## Section 3 — Store listing declarations

- **Ads:** No, the app contains no ads.
- **In-app purchases:** No.
- **Login credentials / demo account:** A guest mode exists ("Continue without an account"), but Google and
  email sign-in create real Firebase accounts. In "Notes for review" write: *"Testers can tap 'Continue
  without an account' to use everything offline. Sign-in with Google/email is optional and syncs through
  Firebase; account deletion is in Settings → Delete account & data."*
- **Account deletion:** Required and provided — in-app (Settings → Data & portability → Delete account & data)
  and on the web page `/delete-account/`. Enter the web URL in Play Console → App content → Account deletion.
- **Government app:** No.
- **Health app:** No.
- **Financial features:** Select **none** of banking/lending/investment. KharchaLens does not move money;
  it only reads messages the user already receives and records them.
- **Content rating questionnaire:** Finance category, no user-generated content, no ads.
- **Target audience:** 18+ (finance).

## Section 4 — New personal developer account

If this is a personal account created after 13 Nov 2023, production access requires a closed test with
**12 testers for 14 continuous days** before you can apply. Set that up in Testing → Closed testing as
soon as the build is uploadable.

## Still blocking upload (unchanged by this pass)

- [ ] **C2** — Release build is signed with the debug keystore (`android/app/build.gradle.kts` release
      signingConfig). Create an upload keystore and enroll in Play App Signing.
- [ ] **C3** — `READ_SMS` / `RECEIVE_SMS` restricted permissions still declared and used by
      `querySmsInbox()`. Remove them or expect rejection.
- [ ] **H1** — `READ_CONTACTS` still declared; remove or justify.

## Checklist before you hit "Send for review"

- [x] Package id is `app.kharchalens` (not `com.example.*`)
- [ ] Build is a signed AAB from an upload keystore (Play App Signing enrolled)
- [x] Icon 512×512, feature graphic 1024×500; phone screenshots still to capture (see `store/README.md`)
- [x] Privacy policy URL: https://priyaranjan122002.github.io/kharcha-lens/privacy/
- [x] Account deletion URL: https://priyaranjan122002.github.io/kharcha-lens/delete-account/
- [x] Data safety completed and consistent with the policy
- [x] Notification-access disclosure screen before the OS prompt
- [x] In-app account and data deletion
- [ ] SMS/contacts permissions removed (recommended) or declared with justification
