# Play Console — Data safety answers (KharchaLens 1.0.0)

Fill these exactly in Play Console → App content → Data safety. They must match `web/privacy/index.html` and the code.

## Section 1 — Data collection and security

| Question | Answer |
|---|---|
| Does your app collect or share any of the required user data types? | **No** |
| Is all of the user data collected by your app encrypted in transit? | Not applicable (no data leaves the device) |
| Do you provide a way for users to request that their data be deleted? | Not applicable — no account, no server copy. State in the notes: "Data is stored only in app-private storage and is removed by uninstalling the app." |

**Why "No" is the correct answer:** Play defines *collection* as transmitting data off the device. KharchaLens has no network code, no SDKs, no analytics and no backend, so nothing is collected or shared under that definition.

**Do not tick "Financial info"** unless a future version adds sync or a backend. If one is added, this form and the privacy policy must change together.

## Section 2 — Permissions their justification form will ask about

| Permission | Declaration form | Answer |
|---|---|---|
| `READ_SMS` + `RECEIVE_SMS` | SMS & Call Log permissions | Core functionality: reading the user's own bank/UPI SMS to build their expense history, entirely on-device. ⚠️ This is a **restricted** permission and will very likely be rejected for a non-default-SMS app. See the audit (C3). |
| `READ_CONTACTS` | Sensitive permissions | Optional: resolving a saved contact name for a transfer. ⚠️ Unlikely to be accepted as "core functionality". See audit H1. |
| Notification access | Not a declaration form, but reviewers may ask | Include the in-app disclosure screen (Settings → Auto-capture) and a 30–60s screen recording. |
| `USE_BIOMETRIC` | None | Standard, no form. |

## Section 3 — Store listing declarations

- **Ads:** No, the app contains no ads.
- **In-app purchases:** No.
- **Login credentials / demo account:** None — no account exists. In "Notes for review" write: *"No account or login. All features work offline. Notification access is optional and explained in-app before the system prompt."*
- **Government app:** No.
- **Health app:** No.
- **Financial features:** Select *none* of banking/lending/investment. KharchaLens does not move money; it only reads messages the user already receives.
- **Content rating questionnaire:** Finance category, no user-generated content, no ads.
- **Target audience:** 18+ (finance).

## Section 4 — New personal developer account

If this is a personal account created after 13 Nov 2023, production access requires a closed test with **12 testers for 14 continuous days** before you can apply. Set that up in Testing → Closed testing as soon as the build is uploadable.

## Checklist before you hit "Send for review"

- [ ] Package id is not `com.example.*`
- [ ] Build is a signed AAB from an upload keystore (Play App Signing enrolled)
- [ ] Icon 512×512, feature graphic 1024×500, 2–8 phone screenshots
- [ ] Privacy policy URL loads in a logged-out browser: https://priyaranjan122002.github.io/kharcha-lens/privacy/
- [ ] Data safety completed and consistent with the policy
- [ ] Notification-access disclosure screen shown before the OS prompt
- [ ] SMS/contacts permissions removed (recommended) or declared with justification
