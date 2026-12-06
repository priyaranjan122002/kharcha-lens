# Security Policy — KharchaLens

## Supported Versions

Security updates and bug fixes are actively provided for the latest release on the `main` branch of `priyaranjan122002/kharcha-lens`.

| Version | Supported |
| :--- | :--- |
| Latest (`main` / latest `v*` release) | Yes |
| Older releases | No |

---

## Offline-First Security Model

KharchaLens is designed to minimize attack surface:

- **Zero Network Transmission:** Transaction parsing, categorization, deduplication, and SQLite storage happen 100% locally on-device.
- **Deterministic Core:** The parsing and money engine (`lib/core/`) uses pure Dart logic with integer-paise arithmetic and no dynamic code execution.
- **Minimal Permissions:** SMS and Notification access are optional and processed strictly on-device.

---

## Reporting a Vulnerability

If you discover a security or privacy vulnerability in KharchaLens, **please do not open a public GitHub issue** with exploit details.

Instead, report it privately using one of the following methods:

1. **GitHub Security Advisories (Preferred):**  
   Submit a private vulnerability report via the **Security** tab of [`priyaranjan122002/kharcha-lens`](https://github.com/priyaranjan122002/kharcha-lens/security/advisories/new).

2. **What to Include in Your Report:**
   - A clear description of the vulnerability and its potential impact.
   - Steps to reproduce, affected file paths, or a minimal proof-of-concept.
   - Affected platform (Android, Web, Desktop) and app version/commit.

---

## Response Expectations

- **Acknowledgment:** Within 72 hours of receiving a report.
- **Triage & Fix:** Confirmed vulnerabilities will be prioritized and patched on `main`, followed by a tagged release (`v*`) when applicable.
- **Disclosure:** Once a fix is released, we will coordinate public disclosure and credit reporters if desired.
