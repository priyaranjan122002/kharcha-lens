# KharchaLens

**100% offline-first Indian UPI, bank SMS, and personal expense tracker built with Flutter.**

KharchaLens parses Indian bank SMS and UPI notifications completely on-device—zero cloud servers, zero bank logins, and exact integer-paise financial precision.

## Key Features

- **On-Device Indian Rail Parsing**: Supports 17+ major Indian banks & wallets (HDFC, ICICI, SBI, Axis, Kotak, IDFC First, Yes Bank, IndusInd, PNB, Canara, Union Bank, Federal, AU, AMEX, Slice, Airtel Payments Bank, PhonePe Wallet) plus UPI app notifications (GPay, PhonePe, Paytm, Amazon Pay, BHIM, CRED).
- **Triple-Signal Deduplication**: Automatically merges duplicate bank SMS + UPI push notifications and backfills UPI reference numbers, account masks, and post-transaction balances.
- **DLT & Spam Gate**: Drops promotional `-P` senders, OTPs, failed transactions, and 24-hour AutoPay pre-debit alerts while extracting upcoming mandates.
- **Exact Paise Precision & `en-IN` Formatting**: All monetary amounts are stored as integer paise and formatted with Indian 3-2-2 grouping (`₹1,24,500`) and tabular figures (`tnum`).
- **Smart Rules & Categorization**: Learn merchant categories with 1-tap smart rules (`Exact`, `StartsWith`, `Contains`).
- **Insights, Recurring & Split/Settle**: Category spend breakdown, top merchants, recurring subscription detection, upcoming bank e-mandates, fair `splitBillPaisa`, and `simplifyDebts` group settlement.
- **Light & Dark OLED Design System**: Crisp neutral light mode and true `#000000` OLED dark mode with 1px hairline borders, interactive sparkline scrubbing, and privacy masking (`₹•••••`).
- **Offline Data Portability**: Export full ledgers to CSV (`amount_inr` + `amount_paise`) or JSON anytime.

## Getting Started

```bash
flutter pub get
flutter test
flutter run
```

### Web Build
```bash
flutter build web
```

## Architecture

- `lib/core/`: Deterministic DLT/spam filtering, money paise parser, deduplication, recurring detection, debt simplification, and smart rules engine.
- `lib/parsers/`: 17 Indian bank/wallet parsers and generic transaction extractor.
- `lib/app/engine/`: Unified 7-stage `UnifiedTransactionEngine`.
- `lib/app/data/`: SQLite (`sqlite3`) on native platforms and in-memory repository fallback on Web.
- `lib/app/screens/` & `lib/app/widgets/`: Pulse, Ledger, Insights, Split & Settle, Settings, Onboarding, and interactive sheets.
