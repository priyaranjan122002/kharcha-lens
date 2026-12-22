<div align="center">

# KharchaLens

**Real-Time Multi-Device Firebase Sync & SDUI Indian UPI, Bank SMS & Personal Expense Tracker**

**Live Web Demo (Flutter Web): [priyaranjan122002.github.io/kharcha-lens](https://priyaranjan122002.github.io/kharcha-lens/)**

[![KharchaLens CI](https://github.com/priyaranjan122002/kharcha-lens/actions/workflows/ci.yml/badge.svg)](https://github.com/priyaranjan122002/kharcha-lens/actions/workflows/ci.yml)
[![Flutter 3.35.7](https://img.shields.io/badge/Flutter-3.35.7%20stable-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Tests 265+](https://img.shields.io/badge/Tests-265%2B%20passing-16A34A)](https://github.com/priyaranjan122002/kharcha-lens/actions)
[![Firebase Sync & SDUI](https://img.shields.io/badge/Sync-Firebase%20Real--Time%20%26%20SDUI-111827)](docs/PRIVACY_POLICY.md)
[![License: Apache 2.0](https://img.shields.io/badge/License-Apache%202.0-blue.svg)](LICENSE)

[Live Web Demo](https://priyaranjan122002.github.io/kharcha-lens/) · [Download Android APK (v1.1.0)](https://github.com/priyaranjan122002/kharcha-lens/releases/latest) · [Privacy Policy](docs/PRIVACY_POLICY.md) · [Security Policy](SECURITY.md)

</div>

---

## Why KharchaLens?

Most expense trackers force a bad trade-off: either upload your sensitive bank SMS and financial history to third-party cloud servers, or manually type every chai, auto, and UPI payment by hand.

**KharchaLens** eliminates both problems:

- **Real-Time Multi-Device Firebase Sync & SDUI**: Every parser and rule engine runs locally, while Cloud Firestore keeps your ledger, budgets, and Server-Driven UI (SDUI) configurations synchronized in real time across your devices with Google Sign-In.
- **Built for Indian Payment Rails**: Purpose-built for Indian DLT SMS headers (`-T`, `-S`, `-P`), UPI reference numbers, VPA handles, Indian 3-2-2 number grouping (`₹1,24,500`), and integer-paise arithmetic with zero floating-point drift.
- **No Duplicate Clutter**: Paying via GPay on an HDFC account generates both a UPI push notification and a bank SMS. KharchaLens automatically merges them into a single enriched transaction.

---

## Key Features

- **17+ Indian Bank & UPI Rail Parsers**: Supports HDFC, ICICI, SBI, Axis, Kotak, IDFC First, Yes Bank, IndusInd, PNB, Canara, Union Bank, Federal, AU, AMEX, Slice, Airtel Payments Bank, and PhonePe Wallet, alongside UPI apps (GPay, PhonePe, Paytm, Amazon Pay, BHIM, CRED).
- **7-Stage `UnifiedTransactionEngine`**: Deterministic pipeline covering DLT/spam gating, non-transaction filtering, rail parsing, triple-signal deduplication, smart rule matching, category assignment, and ledger persistence.
- **DLT & Spam Gate**: Automatically drops promotional `-P` senders, OTPs, failed transactions, and 24-hour AutoPay pre-debit alerts while extracting upcoming mandates.
- **Exact Paise Precision & `en-IN` Formatting**: All monetary values are stored as integer paise (`int`) and rendered with Indian 3-2-2 grouping (`₹1,24,500.00`) and tabular numerals (`tnum`).
- **Smart Rules & 1-Tap Learning**: Teach KharchaLens your merchant preferences with `Exact`, `StartsWith`, and `Contains` rules.
- **Insights, Subscriptions & Split/Settle**: Category spend breakdown, top merchants, recurring subscription detection, upcoming bank e-mandates, fair `splitBillPaisa`, and `simplifyDebts` group settlement.
- **Light & True OLED Dark Design**: Neutral light mode and `#000000` OLED dark mode with 1px hairline borders, interactive sparkline scrubbing, and instant privacy masking (`₹•••••`).
- **Full Data Portability**: Export your complete ledger anytime to CSV (`amount_inr` + `amount_paise`) or JSON—no lock-in.

---

## Tech Stack

| Layer | Technology | Purpose |
| :--- | :--- | :--- |
| **Framework** | Flutter `3.35.7` (Dart `^3.9.2`) | Cross-platform Android, Desktop & Web UI |
| **State Management** | `flutter_riverpod` (`^3.3.2`) | Reactive providers for ledger, insights, rules & theme |
| **Local Storage** | `sqlite3` (`^2.9.4`) + `sqlite3_flutter_libs` | ACID on-device database (in-memory fallback on Web) |
| **Data Export** | `csv` (`^6.0.0`) + `dart:convert` | Portable CSV & JSON ledger exports |
| **IDs & Paths** | `uuid`, `path`, `path_provider` | Deterministic identifiers & platform storage paths |
| **CI/CD** | GitHub Actions | Automated `dart analyze`, `flutter test`, GitHub Pages & APK releases |

---

## Architecture

```text
kharcha-lens/
├── lib/
│   ├── core/                    # Pure Dart domain engine (zero UI dependencies)
│   │   ├── dlt.dart             # Indian DLT header & promotional sender gate
│   │   ├── filter.dart          # OTP, spam & failed-transaction filters
│   │   ├── non_transaction.dart # AutoPay pre-debit & mandate extractor
│   │   ├── parser.dart          # Generic extractor & normalization helpers
│   │   ├── money.dart           # Integer-paise parser & en-IN formatter
│   │   ├── dedupe.dart          # Triple-signal SMS + UPI deduplication
│   │   ├── rules.dart           # Exact / StartsWith / Contains smart rules
│   │   ├── categorize.dart      # Deterministic merchant categorization
│   │   ├── recurring.dart       # Subscription & cadence detection
│   │   └── split.dart           # splitBillPaisa & simplifyDebts algorithms
│   ├── parsers/                 # 17+ Indian bank & wallet parsers
│   └── app/
│       ├── engine/              # 7-stage UnifiedTransactionEngine
│       ├── data/                # SQLite DB & repository abstractions (Native + Web)
│       ├── providers/           # Riverpod state providers
│       ├── screens/             # Pulse (Home), Ledger, Insights, Split & Settle, Settings, Onboarding
│       ├── services/            # Export, seed & platform integration services
│       ├── theme/               # Light & true OLED Dark design tokens
│       └── widgets/             # Sparklines, transaction sheets & reusable components
├── test/                        # 265+ unit, parser, engine, OWASP & widget tests
├── docs/                        # Product specs, architecture docs & privacy policy
└── .github/workflows/           # CI, GitHub Pages deploy & APK release workflows
```

---

## Getting Started

### Prerequisites

- **Flutter SDK**: `3.35.7` (stable channel)
- **Dart SDK**: `^3.9.2`

### Run Locally

```bash
# 1. Clone the repository
git clone https://github.com/priyaranjan122002/kharcha-lens.git
cd kharcha-lens

# 2. Install dependencies
flutter pub get

# 3. Run static analysis & test suite
dart analyze lib/ test/
flutter test

# 4. Launch the app
flutter run
```

### Build Targets

```bash
# Web release build (served at /kharcha-lens/ on GitHub Pages)
flutter build web --release --base-href "/kharcha-lens/"

# Android split-per-ABI release APKs
flutter build apk --release --split-per-abi
```

---

## Live Demo & Downloads

- **Live Web App**: [https://priyaranjan122002.github.io/kharcha-lens/](https://priyaranjan122002.github.io/kharcha-lens/)
- **Latest Android APK (`v1.0.4` · Real-time Firestore Sync + Google Sign-In)**: [https://github.com/priyaranjan122002/kharcha-lens/releases/tag/v1.0.4](https://github.com/priyaranjan122002/kharcha-lens/releases/tag/v1.0.4)

---

## Privacy, Security & License

- Read our [Privacy Policy](docs/PRIVACY_POLICY.md) to learn how KharchaLens handles on-device parsing and real-time Firebase sync.
- Read our [Security Policy](SECURITY.md) for responsible vulnerability reporting.
- Licensed under the [Apache License, Version 2.0](LICENSE).
