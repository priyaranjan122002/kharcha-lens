# Privacy Policy — KharchaLens

**Effective Date:** December 2026  
**Repository:** [priyaranjan122002/kharcha-lens](https://github.com/priyaranjan122002/kharcha-lens)

KharchaLens is built from the ground up as a **100% offline-first** personal finance and expense tracking application. Your financial life belongs strictly to you.

---

## 1. Zero Cloud, Zero Servers, Zero Telemetry

- **No Backend Servers:** KharchaLens does not operate any cloud servers, sync endpoints, or remote databases.
- **No Analytics or Tracking:** The app contains **zero** analytics SDKs, crash-reporting trackers, advertising identifiers, or behavioral telemetry.
- **No Bank Credentials:** KharchaLens never asks for, stores, or transmits your bank account passwords, UPI PINs, OTPs, or net-banking logins.

---

## 2. On-Device Data Storage

- **Local SQLite Database:** On Android and desktop platforms, all parsed transactions, merchant rules, categories, and split/settle records are stored exclusively in a local `sqlite3` database inside your device's private app storage.
- **Web Demo Storage:** When running the web build (`https://priyaranjan122002.github.io/kharcha-lens/`), data is held in an in-memory session repository and is cleared when the tab is closed or refreshed.
- **No Automatic Backups to External Servers:** KharchaLens does not upload your ledger to any third-party cloud service.

---

## 3. Optional Permissions (SMS & Notifications)

If you choose to enable automated transaction detection on Android:

- **SMS Permission (Optional):** Used solely on-device to read incoming Indian bank/DLT transactional SMS messages and extract amount, merchant, account mask, and reference metadata. Promotional messages (`-P`), OTPs, and failed alerts are discarded immediately in memory without being stored.
- **Notification Listener Access (Optional):** Used solely on-device to read UPI app payment notifications (such as GPay, PhonePe, Paytm, Amazon Pay, BHIM, or CRED) and merge them with corresponding bank SMS alerts.
- **Strict Local Processing:** Message contents are parsed deterministically on your CPU and are never transmitted over the network.

---

## 4. Data Portability & User Control

- **Export Anytime:** You can export your full ledger to **CSV** or **JSON** locally at any time from Settings.
- **Delete Anytime:** You can clear your local database or uninstall the application to permanently remove all stored data from your device.

---

## 5. Contact

If you have questions about this Privacy Policy, please open an issue at [https://github.com/priyaranjan122002/kharcha-lens/issues](https://github.com/priyaranjan122002/kharcha-lens/issues).
