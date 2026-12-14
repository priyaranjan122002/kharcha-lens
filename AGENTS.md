# AGENTS.md — KharchaLens

Standing orders and table of contents for coding agents working in `kharchaLens`.

## 1. Repo Identity & Path Guardrail
- **Repo**: `kharchaLens` (Dart package: `kharcha_lens`)
- **Remote**: `https://github.com/priyaranjan122002/kharcha-lens.git`
- **Primary Branch**: `main`
- **Guardrail**: Never edit sibling repos from this workspace without explicit confirmation.

## 2. Tech Stack
- **SDK**: Dart `^3.9.2` (CI uses Flutter `3.50.3`, `stable` channel)
- **State Management**: `flutter_riverpod: ^3.3.2`
- **Local Storage & Data**: `sqlite3: ^2.9.4`, `sqlite3_flutter_libs: ^0.5.42`, `path_provider: ^2.1.5`, `path: ^1.9.1`, `csv: ^6.0.0`, `uuid: ^4.6.0`
- **Firebase**: `firebase_core: ^5.1.0`, `firebase_auth: ^7.0.1`, `cloud_firestore: ^7.1.0`
- **Linting**: `flutter_lints: ^5.0.0` (`analysis_options.yaml`)

## 3. Verification Commands (from `.github/workflows/ci.yml`)
Run these after edits; do not claim passing checks without running them:
```powershell
flutter pub get
dart analyze lib/ test/
flutter test
```
Release builds:
```powershell
flutter build web --release --base-href "/kharcha-lens/"
flutter build apk --release --split-per-abi
```

## 4. Repo Conventions
- **Excluded Paths**: Never edit or import `_ref_repos/**` (excluded in `analysis_options.yaml`; local research reference only).
- **Architecture**: 100% offline-first, privacy-first Indian UPI expense tracker.
- **TDD**: Write failing tests first (`test/` contains 18 `*_test.dart` files), implement to pass, then run `dart analyze lib/ test/` and `flutter test`.

## 5. Canonical Docs (Read on Demand)
Consult `docs/` before guessing product, architecture, or design rules:
- **Architecture & Spec**: `docs/03_FLUTTER_PRODUCTION_ARCHITECTURE.md`, `docs/04_KHARCHALENS_V1_PRODUCT_SPEC.md`, `docs/05_V1_GAP_AUDIT_AND_CHECKLIST.md`
- **Design & UX**: `docs/01_APPLE_DESIGN_AND_PSYCHOLOGY.md`, `docs/02_FINTECH_UI_BENCHMARKS_AND_SYSTEMS.md`, `docs/07_COLOR_NEUROSCIENCE_AND_LIQUID_GLASS_AUDIT.md`, `docs/08A_CASHEW_FLOW_DESIGN_EXTRACT.md`, `docs/08B_BUCKWHEAT_OINKOIN_PAISA_EXTRACT.md`, `docs/design/`
- **Audits**: `docs/06A_FRONTEND_APPLE_PSYCH_AUDIT.md`, `docs/06B_BACKEND_SYSTEMS_SECURITY_AUDIT.md`, `docs/06C_PERF_RELIABILITY_QA_AUDIT.md`
- **Release & Privacy**: `docs/PLAY-DATA-SAFETY.md`, `docs/PLAY-STORE-READINESS-AUDIT.md`, `docs/PRIVACY_POLICY.md`
