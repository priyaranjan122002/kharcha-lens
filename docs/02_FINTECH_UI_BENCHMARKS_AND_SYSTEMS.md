# Fintech UI/UX Benchmarks & KharchaLens v1 Design System

**Document Status:** Canonical Design System & Benchmark Specification  
**Target Platform:** Mobile (Flutter / Android-first, iOS-ready)  
**Product Positioning:** Offline-first, zero-cloud, on-device SMS & notification-parsed personal expense intelligence for India (`en-IN`).

---

## 1. Competitive UI/UX Teardowns

Seven best-in-class global and Indian fintech apps were benchmarked across information architecture, visual restraint, data visualization, and trust mechanics.

| App | Core Design Philosophy | Key Strength to Adopt | Anti-Pattern / Pitfall to Avoid |
| :--- | :--- | :--- | :--- |
| **Copilot Money** | Calm consumer-grade modular cards & sheets; editorial hierarchy | Desaturated pastel category accents on deep dark/off-white canvases; `Card + Bottom Sheet` mental model; accessible color-vision toggle (`+`/`-` redundancy) | Over-reliance on iOS-only sheet idioms without explicit Android back-stack/drag-handle clarity |
| **Monarch Money** | Narrative cash flow & customizable modular widgets | Bold scale-based hierarchy on primary totals (rather than loud colors); privacy-safe "hide amounts" toggle; inline transaction categorization | Configuration fatigue from too many customizable widgets; low-contrast muted gray metadata on white cards |
| **Fold Money (India)** | Clean, minimalist India-first PFM with AA trust architecture | Generous breathing room; clear consent/privacy microcopy; clean UPI/card auto-categorization | Excessive whitespace forcing extra scrolling on Home; repetitive nested drill-down screens for "More" transactions |
| **Jupiter Money** | Empathy-driven neobank clarity (Jupiter 2.0) | Warm neutral surfaces paired with disciplined teal/ochre accents; step-persisted onboarding; visual goal progress ("Pots") | Heavy illustration footprint that can crowd high-density ledger views |
| **CRED (NeoPOP)** | Retro-futuristic luxury & tactile gamification | Tactile feedback discipline; dark-native high contrast; crisp editorial serif/sans pairing for status moments | **Do not adopt** zero-radius brutalism, heavy drop-offsets, or high-dopamine coin-drop gamification—conflicts with calm utility |
| **Wise** | Radical transparency & task-first ergonomics | Warm off-white/sage canvas (`#E8EBE6` / `#0E0F0C`) with razor-sharp hierarchy; `Inter` body legibility; upfront clarity before commitment | Oversized 900-weight display headers (`0.85` line-height) that clip or wrap awkwardly with multi-lakh `₹` figures |
| **Revolut** | High-density digital banking & precision telemetry | Tabular numerals (`tnum`) preventing layout jitter; deep carbon surfaces (`#0B0D12`); clean modular bento widgets | Super-app feature sprawl (crypto/stays/lounges) diluting core expense clarity |

### Synthesis for KharchaLens
KharchaLens sits at the intersection of **Copilot Money's calm card-and-sheet restraint**, **Fold Money's Indian UPI/SMS reality**, and **Revolut's tabular precision**. It rejects gamified clutter (CRED) and spreadsheet clinicality (legacy bank apps).

---

## 2. Financial Typography & Number Formatting Standards

In an Indian expense tracker where users scan 15–40 micro-UPI transactions per day, typographic misalignment creates cognitive friction and erodes trust.

### 2.1 Tabular Figures (`tnum`)
- **Rule:** Every numeric figure—hero totals, transaction row amounts, percentage pills, chart tooltips, and date timestamps—MUST use **tabular lining numerals** (`font-variant-numeric: tabular-nums`; in Flutter: `fontFeatures: [FontFeature.tabularFigures()]`).
- **Why:** Proportional numerals (`1` narrower than `8`) cause vertical column jitter when scanning a transaction list and horizontal layout shift during live-scrubbing sparklines.
- **Slashed Zero:** Enable `slashed-zero` (`zero`) where supported on monospace/ID badges (e.g., masked account digits `••4892`) to prevent `0`/`O` ambiguity.

### 2.2 Indian Numbering System (`en-IN` 3-2-2 Grouping)
- **Rule:** Never use Western 3-3 grouping (`124,500`). Always format using the Indian 3-2-2 system (`1,24,500`, `10,00,000`, `1,00,00,000`).
- **Symbol Placement:** Prefix tightly with `₹` and **no space** (`₹1,24,500`, not `Rs. 1,24,500` or `₹ 1,24,500`).
- **Shorthand vs. Exact:**
  - *Hero / Chart Axes / Category Bars (when `>= ₹1,00,000`):* Allow compact shorthand (`₹1.24L`, `₹1.25Cr`) **only** when space-constrained, with exact `₹1,24,500` revealed on tap/scrub.
  - *Transaction Rows & Detail Sheets:* **Always** display the exact full Indian-formatted amount. Never abbreviate a ledger row.

### 2.3 Paise Display Rules
- **Consumer Ledger Default:** Strip trailing `.00` on whole-rupee transactions (`₹450`, `₹1,24,500`) to reduce visual noise across dense UPI feeds.
- **Fractional Paise:** When non-zero paise exist (e.g., `₹249.50`, `₹1,842.75`), render the `.50` in the same tabular baseline at **75%–80% font size** (or muted secondary opacity `0.72`) so the rupee integer anchors the eye, while preserving exactness.
- **Audit / Export / Split Views:** Pad all rows uniformly to `.00` when alignment across decimal columns is required.

### 2.4 Negative / Positive Sign & Color Treatment
- **Debits (Normal Spending):** Do **not** color every expense bright red—this induces "alarm fatigue" on normal daily spending. Render debits in primary text color (`#111418` Light / `#F3F5F7` Dark) with **no `-` prefix** in standard expense-only feeds, or an explicit `-₹450` in mixed cash-flow feeds.
- **Credits (Income / Refunds / Cashback):** Prefix explicitly with `+` (`+₹12,500`) and pair with semantic Emerald (`#0E8A5D` Light / `#34D399` Dark) so sign + color work redundantly for color-vision deficiency (CVD).
- **Pending / Failed / Reversed:**
  - *Pending:* `60%` row opacity + `Pending` pill.
  - *Failed / Declined:* Strikethrough amount + muted tertiary text + `Failed` badge (never glaring red unless user action is required).
  - *Refund:* `+₹...` in semantic Emerald + `Refund` tag.

---

## 3. Mobile Financial Data Visualization Standards

### 3.1 Why Pie & Donut Charts Fail on Mobile
1. **Angle vs. Length Perception:** Humans decode linear length and position accurately along a common baseline, but struggle to compare 2D angles and arc lengths (a 28% slice looks nearly identical to a 24% slice without reading labels).
2. **Narrow Viewport Waste:** Circular charts force dead margins on the left and right of a 360–412dp mobile screen.
3. **Label & Leader-Line Clutter:** Indian UPI spending often has 6–10 active categories plus many small micro-spends; thin slices collapse into unreadable slivers with overlapping leader lines.
4. **Fitts's Law Failure:** Thin slices (< 15°) are smaller than the `48x48dp` minimum touch target.

### 3.2 Approved Chart Patterns for KharchaLens
1. **100% Horizontal Stacked Bar (Segmented Spend Bar):**
   - Used for top-level category proportions inside a single compact card (`12dp` bar height, `2dp` background-colored gaps between segments for WCAG 1.4.11 non-text contrast).
   - **Rule:** Cap visible segments at **4 categories + 1 "Other" bucket** (5 segments max).
2. **Sorted Horizontal Category Bars (Breakdown Rows):**
   - Sorted descending by spend. Each row contains: category dot/icon, category name, exact `₹` amount (right-aligned, `tnum`), percentage share, and a full-width subtle track with an animated fill bar.
   - Entire row acts as a `56dp+` touch target to filter or drill down.
3. **Calm Area Sparkline with Interactive Touch Scrubbing:**
   - Used in the Hero Spend Card to show daily cumulative or daily spend pace over the active period.
   - **No cluttered axes or gridlines:** Minimalist `2dp` stroke + subtle `12% -> 0%` vertical gradient fill.
   - **Thumb-Safe Scrubbing:** Full-card hit-slop captures horizontal drag; vertical crosshair + active dot snaps to nearest day; **the Hero Spend total & date header above the chart dynamically updates** (never a tooltip directly under the user's thumb).
   - **Haptics:** Light selection haptic tick (`HapticFeedback.selectionClick()`) on day boundary crossings; snap-back to period total on finger release.

### 3.3 Category Color Restraint & Accessibility
- **3–5 Distinct Hues Max in Any Single Chart:** Group long-tail categories into `Other` (`Slate`).
- **WCAG 1.4.11 Non-Text Contrast:** Every chart segment, bar, and sparkline stroke must maintain `>= 3:1` contrast against its card surface, or be separated by `2dp` surface-colored gaps.
- **Never Color-Only:** Always pair category colors with text labels, icons, and explicit `+`/`-` signs.

---

## 4. Micro-Interactions, Empty States & Offline-First Trust Signals

### 4.1 Onboarding & Zero-Cloud Trust Architecture
Indian users are rightly skeptical of apps requesting `READ_SMS` or Notification Listener access due to OTPs and personal chats.
- **Value-First, Delayed Permission:** Never fire the OS `READ_SMS` / Notification Access dialog on launch. Let the user reach the Home/Onboarding preview first, explain *why* and *how* local parsing works, and trigger the OS prompt only after tapping **"Enable Local Auto-Track"**.
- **Explicit Scoping Copy:** *"KharchaLens reads only bank & UPI transaction alerts on your phone. Personal chats and OTPs are ignored. Zero internet permission—your data never leaves this device."*
- **Persistent "Offline-First" Trust Badge:** Display a subtle, verifiable status pill in Settings and Onboarding (`On-Device Only • Zero Cloud Sync`).
- **Graceful Denial Fallback:** If the user denies SMS/Notification permission, never show a dead-end blocker. Pivot immediately to manual entry + CSV/PDF import with a non-intrusive banner to enable auto-tracking later.
- **Live Local Parsing Feedback:** During initial inbox scan, show transparent step-by-step progress (*"Scanning local bank alerts… Filtering UPI debits… Done—0 bytes uploaded"*), masking account numbers (`••4892`) in previews.

### 4.2 Haptic & Motion Discipline
- **Light Impact / Selection Tick:** Filter chip toggles, date-scrubbing across sparkline days, pull-to-refresh threshold.
- **Medium Impact:** Confirming a manual expense, saving a category recategorization, biometric unlock success.
- **Warning / Double-Tap:** Validation error or failed import.
- **Number Transitions:** Use subtle 180–240ms ease-out fades/slides when switching periods (e.g., This Week -> This Month); avoid jarring slot-machine rolling numbers.

### 4.3 Actionable Empty States
Every empty state must contain **(1) Calm monochrome/tinted icon, (2) Human-centric explanation, (3) Primary CTA**:
- **First-Time Empty Ledger:** *"No expenses tracked yet. Enable on-device SMS parsing or log your first spend manually."* -> `[Enable Auto-Track]` + `[Add Expense]`.
- **Filtered / Search Empty State:** *"No transactions match 'Swiggy' in November."* -> `[Clear Filters]`.

---

## 5. KharchaLens v1 Design System Specification

### 5.1 Color Palette (Light & Dark OLED)

Designed with **surface-stepping + 1px hairline borders** in Dark OLED mode so drop shadows never turn muddy, and crisp neutral warmth in Light mode.

| Token Name | Light Mode Hex | Dark OLED Hex | Usage & Contrast Notes |
| :--- | :--- | :--- | :--- |
| `bg.canvas` | `#F7F8FA` | `#000000` | Primary app scaffold (true `#000000` OLED canvas) |
| `surface.primary` | `#FFFFFF` | `#0E1116` | Primary cards, Hero Spend Card, Transaction list container |
| `surface.elevated` | `#FFFFFF` | `#161B22` | Bottom sheets, modals, active popovers |
| `surface.subtle` | `#EEF1F5` | `#1C2128` | Input fields, unselected filter chips, progress bar tracks |
| `border.hairline` | `#E3E7ED` | `#232933` (`1px`) | Card boundaries, row dividers (`rgba(255,255,255,0.08)` equivalent) |
| `border.focus` | `#1A6B54` | `#34D399` | Active input borders, selected chip outline |
| `text.primary` | `#111418` | `#F3F5F7` | Primary amounts, merchant names, headings (`>= 12:1` contrast) |
| `text.secondary` | `#525B66` | `#9BA3AE` | Category labels, timestamps, account masks (`>= 4.5:1` contrast) |
| `text.tertiary` | `#7A8491` | `#6E7681` | Placeholders, disabled labels, subtle captions |
| `brand.primary` | `#0F6B50` | `#2DD49E` | Primary CTAs, active sparkline stroke, focus accents |
| `brand.onPrimary` | `#FFFFFF` | `#042117` | Text/icons placed on `brand.primary` fills |
| `brand.tint` | `#E6F4EF` | `#0E2920` | Active chip background, trust-badge tint |
| `semantic.credit` | `#0E8A5D` | `#34D399` | Income, refunds, positive cash flow (always paired with `+`) |
| `semantic.debitAlert` | `#C93B3B` | `#F87171` | Over-budget warnings, failed transactions, destructive actions |
| `semantic.warning` | `#B45309` | `#FBBF24` | Pending states, uncategorized review nudges |

#### Desaturated Category Palette (Max 5 Active Hues + `Other`)
| Category | Light Mode Fill | Dark OLED Fill | Icon Tint / Pairing |
| :--- | :--- | :--- | :--- |
| **Food & Dining** | `#D97742` (Warm Terracotta) | `#E89262` | Utensils |
| **Groceries & Essentials** | `#2E8B6E` (Sage Emerald) | `#49B591` | Shopping basket |
| **Transport & Fuel** | `#3B76D6` (Steel Cobalt) | `#639BFF` | Metro / Car |
| **Bills & Utilities** | `#7C5CBF` (Muted Indigo) | `#A388E6` | Bolt / Receipt |
| **Shopping & Lifestyle** | `#C75B8A` (Dusty Rose) | `#E57FA9` | Bag |
| **Other / Uncategorized** | `#6B7280` (Neutral Slate) | `#8B949E` | Tag |

---

### 5.2 Typography Scale (`Inter` + System Fallback)

- **Primary Font Family:** `Inter` (fallback: `Roboto` on Android, `SF Pro Text` on iOS).
- **Numeric Rule:** `FontFeature.tabularFigures()` applied to **all** `display.*`, `amount.*`, and `label.mono` styles.

| Token | Size / Line Height | Weight | Letter Spacing | Usage |
| :--- | :--- | :--- | :--- | :--- |
| `display.hero` | `32sp / 38sp` | `700` (Bold) | `-0.8px` | Hero Spend Card total (`₹1,24,500`) |
| `title.section` | `18sp / 24sp` | `600` (SemiBold) | `-0.3px` | Screen headers, Bottom Sheet titles |
| `title.card` | `15sp / 20sp` | `600` (SemiBold) | `-0.2px` | Card headers, Merchant names in rows |
| `amount.row` | `15sp / 20sp` | `600` (SemiBold) | `0px` | Transaction row `₹` amounts (`tnum`) |
| `body.default` | `14sp / 20sp` | `400` (Regular) | `0px` | SMS snippet previews, sheet descriptions |
| `label.meta` | `12sp / 16sp` | `500` (Medium) | `0.1px` | Category subtitle, `UPI • HDFC ••4892`, date headers |
| `label.caps` | `11sp / 14sp` | `600` (SemiBold) | `0.6px` | Sticky date section headers (`TODAY`, `YESTERDAY`) |

---

### 5.3 Radius, Elevation & Border Rules

| Surface / Element | Border Radius | Light Mode Elevation / Border | Dark OLED Elevation / Border |
| :--- | :--- | :--- | :--- |
| **Hero & Summary Cards** | `20dp` | `1px` `border.hairline` + soft shadow (`0 2px 8px rgba(17,20,24,0.04)`) | `surface.primary` (`#0E1116`) + `1px` `border.hairline` (`#232933`), **no shadow** |
| **Grouped List Container** | `16dp` | `1px` `border.hairline` | `1px` `border.hairline`, **no shadow** |
| **Bottom Sheet** | `24dp` (top corners) | `surface.elevated` + `0 -4px 24px rgba(0,0,0,0.08)` | `surface.elevated` (`#161B22`) + `1px` top hairline (`#2D3542`) |
| **Filter Chips / Pills** | `999dp` (full pill) | `1px` border | `1px` border |
| **Merchant Avatar** | `12dp` (squircle) or `999dp` | `surface.subtle` or `12%` category tint | `16%` category tint |
| **Sparkline / Progress Bars** | `999dp` (caps) | Flat | Flat |

**Spacing Grid:** Strict `4dp` base unit (`8dp`, `12dp`, `16dp`, `20dp`, `24dp`). Screen horizontal padding: `16dp`.

---

### 5.4 Component Specifications

#### 1. Transaction Row
- **Height:** Minimum `64dp` (comfortable `48dp+` touch target; `12dp` vertical, `16dp` horizontal padding).
- **Anatomy (3-Zone Horizontal Flex):**
  1. **Leading (`40x40dp`):** `12dp`-radius squircle with `14%` category-tinted background and `20dp` category icon (or clean merchant monogram).
  2. **Center (`Expanded`, `12dp` gap):**
     - Line 1: Cleaned Merchant Name (`title.card`, `maxLines: 1`, `TextOverflow.ellipsis`). Never show raw SMS strings like `UPI/DR/429103/ZOMATO`.
     - Line 2: `Category • Payment Rail` (`label.meta`, e.g., `Food & Dining • HDFC ••4892` or `UPI • 4:32 PM`).
  3. **Trailing (Right-aligned):**
     - Line 1: Formatted `₹` amount (`amount.row`, `tnum`). Stripped `.00`; fractional paise at `12sp` muted. Credits prefixed `+` in `semantic.credit`.
     - Line 2 (optional): Status pill (`Pending`, `Failed`) or post-tx account tag.
- **Grouping & Dividers:** Group under sticky `label.caps` date headers (`TODAY • ₹1,420`, `YESTERDAY • ₹680`). Use `1px` `border.hairline` inset `68dp` from left between rows inside a grouped card.
- **Interaction:** Subtle press highlight (`4%` overlay); tap opens **Transaction Detail Bottom Sheet**; optional horizontal swipe-to-recategorize with medium haptic snap.

#### 2. Hero Spend Card
- **Container:** `20dp` radius, `20dp` internal padding, `surface.primary` + `1px` `border.hairline`.
- **Header Row:**
  - Left: Period label (`"Spent in December"` or active scrubbed date `"12 Dec • ₹1,840"` during touch scrub) in `label.meta`.
  - Right: Compact period switcher pill (`This Month ▾`) + optional privacy eye-toggle to mask balances (`₹•••••`).
- **Primary Figure:** `display.hero` (`32sp`, `tnum`), e.g., `₹48,250`, paired with a subtle delta pill (`↓ 12% vs Nov` in `semantic.credit` or `↑ 8% vs Nov` in `semantic.debitAlert`).
- **Sparkline Region (`72dp` height):**
  - Calm area sparkline (`2dp` `brand.primary` stroke, `14% -> 0%` vertical alpha fill).
  - Full-width gesture detector: horizontal drag activates `1px` vertical crosshair + `8dp` halo dot on the curve, updates the Header Row & Primary Figure in real time, and triggers `selectionClick` haptics per day step. Releases smoothly back to period total.

#### 3. Category Breakdown
- **Avoid:** Pie or donut charts.
- **Header:** `"Where it went"` (`title.section`) + `"Top 5"` / `"View all"` action.
- **100% Segmented Bar (`10dp` height, `16dp` bottom margin):**
  - Linear horizontal stacked bar showing top 4 categories + `Other`, separated by `2dp` `surface.primary` gaps.
- **Category Rows (Sorted Descending):**
  - Each row (`48dp` min height): `10dp` color dot + Category Name (`14sp` medium) + Percentage (`12sp` `text.secondary`, `tnum`) + Right-aligned `₹` Amount (`14sp` semibold, `tnum`).
  - Beneath text: `4dp` full-width progress bar (`surface.subtle` track, category-colored fill).
  - Tapping a category row filters the transaction feed or opens that category's filtered ledger.

#### 4. Filter Chips
- **Layout:** Horizontal scrollable strip (`16dp` horizontal screen padding, `8dp` gap between chips, `36dp` chip height, `48dp` invisible vertical hit-slop).
- **States:**
  - *Unselected:* `surface.subtle` fill, `1px` `border.hairline`, `text.secondary` (`13sp` medium).
  - *Selected:* `brand.tint` fill, `1px` `border.focus`, `brand.primary` text + optional `×` clear icon or `▾` chevron for multi-select sheets.
- **Standard Chip Order:** `All`, `Date Range ▾`, `Category ▾`, `Account / UPI ▾`, `Debits`, `Credits`.
- **Feedback:** `HapticFeedback.selectionClick()` on toggle + smooth list crossfade.

#### 5. Bottom Sheet
- **Use Cases:** Transaction Detail & Edit (recategorize, add note, split/exclude from budget, view raw masked SMS), Filter Picker, Pre-Permission Privacy Explainer.
- **Geometry:** `24dp` top-left/top-right radius, `surface.elevated`, `1px` top hairline in Dark OLED.
- **Drag Handle:** Centered `36dp × 4dp` pill (`text.tertiary` at `40%` opacity), `10dp` from top edge.
- **Header:** `title.section` left-aligned + optional `40dp` circular close button (`×`) on the right.
- **Action Hierarchy:**
  - Primary CTA at bottom (`48dp` height, `14dp` radius, `brand.primary` fill, `brand.onPrimary` text), respecting system bottom safe-area inset (`+16dp`).
  - Destructive actions (e.g., `"Delete Transaction"`) placed below a hairline divider in `semantic.debitAlert` text, never adjacent to the primary save button.
