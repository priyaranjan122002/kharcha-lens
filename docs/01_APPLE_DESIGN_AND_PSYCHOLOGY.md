# 01 — Apple Design System & Behavioral Finance Psychology

> **Purpose:** Actionable design, typography, spatial, color, haptic, and behavioral-psychology specification for **KharchaLens** — engineered to achieve Apple-native calm financial clarity while eliminating "AI slop" UI anti-patterns.

---

## 1. Apple Human Interface Guidelines (HIG) Architecture

### 1.1 Typography & Dynamic Type Hierarchy
Apple’s iOS typography relies on **SF Pro** (*SF Pro Text* for sizes `< 19pt` and *SF Pro Display* for `≥ 20pt`, with automatic tracking/kerning adjustments) and **Dynamic Type** semantic text styles (`UIFont.preferredFont(forTextStyle:)` / SwiftUI `.font(...)`) so layouts scale cleanly across accessibility sizes (`AX1–AX5`) without clipping.

| Semantic Style | Default Size (pt) | Default Weight | Primary Role in KharchaLens |
| :--- | :--- | :--- | :--- |
| **Large Title** | `34 pt` | Bold | Top-level screen headers (*Overview*, *Insights*) |
| **Title 1** | `28 pt` | Bold | Major balance / monthly spend hero readouts |
| **Title 2** | `22 pt` | Bold | Section headers, modal sheet titles |
| **Title 3** | `20 pt` | Semibold | Card group headers, category summary headers |
| **Headline** | `17 pt` | Semibold | Emphasized merchant names, primary action labels |
| **Body** | `17 pt` | Regular | Primary descriptions, transaction notes |
| **Callout** | `16 pt` | Regular | Secondary callouts, budget status summaries |
| **Subheadline** | `15 pt` | Regular | Category tags, supporting metadata |
| **Footnote** | `13 pt` | Regular | Timestamps, payment method labels |
| **Caption 1** | `12 pt` | Regular | Chart axis labels, small badges |
| **Caption 2** | `11 pt` | Regular | Fine print, overlines (**11 pt is the HIG minimum**) |

**Typography Rules:**
- **Allowed Weights:** Stick to **Regular (400)**, **Medium (500)**, **Semibold (600)**, and **Bold (700)**. **Ban** `Ultralight`, `Thin`, and `Light` for body/small text—thin strokes break apart against dark backgrounds and fail accessibility.
- **Mandatory Tabular Numerals:** SF Pro defaults to *proportional* numerals (`1` narrower than `8`), which breaks vertical alignment in financial lists. Every currency figure, total, percentage, and live counter **must** enforce fixed-width tabular digits:
  - **SwiftUI:** `.monospacedDigit()`
  - **CSS / Web:** `font-variant-numeric: tabular-nums;`
  - **Alignment:** Right-align all numeric columns so decimal points and place values stack vertically. Keep weight consistent or ensure bold totals preserve tabular width.

---

### 1.2 Spatial Hierarchy, Layout & Touch Targets
Apple’s editorial craft combines an **8pt macro grid** (structural layout, screen margins, section gaps) with a **4pt micro scale** (internal component and typographic rhythm).

#### Exact Spacing Token Scale
| Token | Value | Usage Scope |
| :--- | :--- | :--- |
| `space-1` | `4 pt` | Micro: Icon-to-label gap, title-to-subhead offset, tight tag padding |
| `space-2` | `8 pt` | Micro: List item internal vertical gaps, chip spacing |
| `space-3` | `12 pt` | Compact: Secondary card padding, inline pill padding |
| `space-4` | `16 pt` | Macro: Standard iPhone outer horizontal margin, standard card padding |
| `space-5` | `20 pt` | Macro: Editorial/spacious outer horizontal margin alternative |
| `space-6` | `24 pt` | Macro: Separation between distinct content blocks |
| `space-8` | `32 pt` | Macro: Section header breathing room, major visual breaks |
| `space-12` | `48 pt` | Macro: Hero top padding, empty-state / onboarding vertical breathing room |

**Structural Rules (HIG):**
- **No Orphan Values:** Never use arbitrary spacing (`5pt`, `13pt`, `19pt`). Every margin, padding, and gap must map to the `4pt / 8pt` scale.
- **Minimum Touch Target:** Every interactive control (buttons, chips, list rows, close icons) **must** have a hit area of at least **`44 × 44 pt`**.
- **Sheets & Detents:** Use native modal sheets with **Medium (`~50%`)** detents for quick-capture / transaction detail previews (preserving background context) and **Large** detents for multi-step forms. Always include a drag grabber and standard swipe-to-dismiss or clear *Cancel / Done* controls.
- **Tab Bars:** Strictly for top-level view switching (max 4–5 tabs; never trigger actions from a tab bar). Never hide or disable tabs on empty states—show a calm empty state inside the tab. Extend backgrounds underneath translucent tab bars and toolbars.

---

### 1.3 Dark Mode Surface Elevation & Color Psychology Tokens
In Apple’s Dark Mode, depth is communicated through **luminance layering** rather than drop shadows—recessed backgrounds are darker, elevated foregrounds are lighter (`traitCollection.userInterfaceLevel` `.base` vs `.elevated`).

#### Surface Elevation Tokens (Semantic)
| Layer | Semantic Token | Dark Mode Role | Usage |
| :--- | :--- | :--- | :--- |
| **Level 0 (Base)** | `systemBackground` | Pure Black `#000000` (OLED) / Deep Charcoal | Root app canvas (saves OLED battery, anchors UI) |
| **Level 1 (Surface)** | `secondarySystemBackground` | Elevated Dark Gray (e.g., `#1C1C1E`) | Grouped lists, primary summary containers, modal base |
| **Level 2 (Raised)** | `tertiarySystemBackground` | Lighter Dark Gray (e.g., `#2C2C2E`) | Nested controls, input fields, active pills inside Level 1 |
| **Text Primary** | `label` | High-contrast off-white / `#FFFFFF` | Primary amounts, merchant names, headings |
| **Text Secondary** | `secondaryLabel` | Vibrant muted gray (~60% opacity) | Timestamps, category subtitles, units |
| **Hairlines** | `separator` | Subtle translucent divider | Row dividers inside grouped lists (replaces nested borders) |

*Rule:* Never paint the entire app pure `#000000` without Level 1/Level 2 surface contrast—that flattens hierarchy. Always rely on semantic tokens so Light Mode, Dark Mode, and iOS *Increase Contrast* adapt automatically.

#### Semantic Status & Emotional Color Tokens
| Token | Psychological Signal | Financial UI Application |
| :--- | :--- | :--- |
| `systemGreen` | Safety, growth, closure | Income, under-budget status, saved confirmation, positive cash flow |
| `systemOrange` | Caution, attention (non-panic) | Approaching budget threshold (e.g., 80%), pending sync, review needed |
| `systemRed` | Urgency, danger, stop | Over-budget alert, destructive delete action, failed transaction |

**Accessibility Contrast Mandates (WCAG AA / HIG):**
- Normal text: minimum **4.5:1** contrast ratio against its surface.
- Large text & essential UI controls: minimum **3:1** contrast ratio.
- **Never Rely on Color Alone:** ~8% of men have red-green color deficiency. Always pair `systemRed` / `systemGreen` / `systemOrange` with **SF Symbols** (checkmark, exclamation triangle, arrow) and explicit text labels.

---

## 2. Apple Card, Wallet & Calm Fintech Principles

Studying **Apple Card (Wallet app)** and **Copilot Money** reveals how to transform intimidating financial ledgers into calm, glanceable experiences:

1. **Persistent Behavioral Category Colors:** Assign a consistent, semantic hue to each spending category (e.g., Food & Drink, Travel, Shopping, Utilities) across all charts, transaction rows, and weekly/monthly summaries. Users learn to read spending distribution *subconsciously* by color weight before reading a single number.
2. **Living Multi-Point Gradients (Functional, Not Decorative):** Apple Card blends soft, multi-point category colors beneath a frosted layer to mirror the user's actual spending mix for the cycle. Color reflects *behavior*, not generic brand decoration.
3. **Actionable Clarity Over Data Dumps:** Replace intimidating red "You Owe" balances with calm, actionable context (e.g., remaining safe-to-spend, interest-avoidance guidance). Clean up raw merchant strings (`AMZN MKTPLACE*...`) into recognizable names and clean category icons.
4. **Glanceable Time Scrubbing:** Use clean, interactive bar charts (weekly/monthly toggles) so users can spot spending spikes visually instead of parsing dense spreadsheet tables.

---

## 3. Haptic Feedback Rules (Taptic Engine)

Haptics must reinforce physicality and semantic outcome—never feel random or fatiguing. Always pre-warm the Taptic Engine with `.prepare()` on touch-down / gesture `.began` to eliminate latency.

| Generator Class | Feedback Style / Type | Exact Trigger in KharchaLens |
| :--- | :--- | :--- |
| `UINotificationFeedbackGenerator` | `.success` | Expense logged, receipt OCR parsed, budget goal saved |
| `UINotificationFeedbackGenerator` | `.warning` | Approaching budget limit, incomplete/invalid input field |
| `UINotificationFeedbackGenerator` | `.error` | Failed save, sync error, destructive action blocked |
| `UIImpactFeedbackGenerator` | `.light` / `.soft` | Sheet snapping to detent, pull-to-refresh threshold, chart scrubbing tick |
| `UIImpactFeedbackGenerator` | `.medium` / `.rigid` | Locking in a category chip, numpad key confirmation, card snap |
| `UISelectionFeedbackGenerator` | `.selectionChanged()` | Scrubbing across bar-chart days or toggling segmented time periods |

**Haptic Guardrails:**
- Never stack custom haptics onto native controls (pickers, switches) that already emit system haptics.
- Never rely on haptics as the sole feedback channel (users may disable system haptics); always pair with a visual state change.

---

## 4. Behavioral Economics & Fintech Psychology

### 4.1 The "Pain of Paying" (Prelec & Loewenstein, 1998)
Drazen Prelec and George Loewenstein (*"The Red and the Black: Mental Accounting of Savings and Debt"*, 1998; building on Zellermayer, 1996) proved that spending triggers psychological loss aversion governed by **coupling** (how tightly payment is linked to consumption) and **mental accounting** (prospective vs. retrospective).
- **Digital Decoupling Problem:** Cash has high *pain of paying* (visceral loss); digital UPI/card taps decouple payment from consumption, numbing awareness and fueling overspending.
- **KharchaLens Design Implication:** An ethical expense tracker must **gently re-couple** spending to awareness *without* inducing shame or panic:
  - Surface immediate, neutral post-entry context (*"Logged ₹450 to Dining · ₹1,550 left in weekly Dining"*).
  - Visualize shrinking category buckets calmly rather than flashing aggressive red alarms.

### 4.2 Reducing Financial Anxiety & Cognitive Load
Users open finance apps with elevated vigilance; high cognitive load causes **paralysis and churn**.
- **Progressive Disclosure:** Never dump all fields (merchant, category, split, tags, notes, receipt image, payment account) on the initial screen. Show *Amount + Smart Category* first; tuck notes, splits, and tags behind an expandable drawer or secondary detent.
- **Anticipatory & Closed-Loop States:** Silent spinners during parsing/saving create panic. Show explicit human-toned states (*"Reading receipt..."* → *"Saved ₹450 to Dining • Undo"*).
- **Plain-Language Microcopy:** Ban banking jargon. Speak like a calm, trusted advisor.

### 4.3 Habit Loops (Nir Eyal's Hook Model + BJ Fogg's `B = M × A × P`)
Logging expenses fails when it feels like a chore with delayed payoff.
1. **Trigger (Prompt):** Contextual, timely prompts (e.g., post-transaction notification or evening 1-minute digest) rather than nagging generic reminders. Anchor to existing daily routines (*BJ Fogg Tiny Habits*).
2. **Action — Enforce the "3-Tap Rule":** Because motivation fluctuates, **Ability** must be effortless:
   - **Tap 1 (Intent):** Thumb-reachable `+` / Quick-Add or Lock Screen/Home widget opening straight to the numpad.
   - **Tap 2 (Input):** Enter amount; app pre-selects category/account via time-of-day, location, or merchant memory.
   - **Tap 3 (Confirm):** Single tap *Save* (with non-blocking toast + *Undo*).
3. **Variable Reward:** Replace dead spreadsheet rows with subtle micro-delight—calm haptic `.success`, dynamic budget-pace insight (*"3 days under your coffee average"*), or smooth chart animation.
4. **Investment:** When the user corrects a category or sets a custom budget rule, the app learns—increasing future accuracy and personal ownership.

---

## 5. DO / DO NOT (Anti-Slop Craft Checklist)

"AI slop" happens when interfaces rely on Tailwind/Dribbble statistical defaults—nested boxes, neon purple meshes, and generic icon blobs—instead of intentional hierarchy.

| Area | DO (Apple-Grade Editorial Craft) | DO NOT (AI Slop Anti-Patterns) |
| :--- | :--- | :--- |
| **Containers & Grouping** | Use whitespace (`16pt–24pt`), `secondarySystemBackground` surface stepping, and subtle `separator` hairlines inside a single grouped list. | **Card-inside-card-inside-card:** Never nest bordered cards inside bordered cards with drop shadows on every level. |
| **Color & Gradients** | Use pure black/dark semantic surfaces with restrained, purposeful category colors and subtle, functional Apple-Card-style blends. | **AI Startup Syndrome:** Never use glowing indigo-to-cyan/purple neon gradients, neon border glows, or gradient text on headings. |
| **Icons & Visuals** | Use crisp, uniform **SF Symbols** (or single-weight vector icons) paired with clean typography and real merchant/category context. | **Floating Icon Blobs:** Never put generic lightning/spark/shield icons inside glowing rounded-square gradient boxes above every block. |
| **Typography & Numbers** | Use **SF Pro** semantic hierarchy (`11pt–34pt`), `Regular–Bold` weights, and mandatory `tabular-nums` right-aligned for all money figures. | Never use `Inter` everywhere with uniform sizing, `Light/Thin` weights on dark surfaces, or proportional numerals in amount columns. |
| **Spacing & Density** | Enforce the strict `4pt / 8pt` scale (`16pt` screen margins, `44×44pt` min touch targets) and let primary numbers breathe. | Never use cramped padding (`6px`, `10px`), arbitrary orphan spacing (`13px`, `19px`), or dense un-chunked tables. |
| **Glassmorphism & FX** | Reserve translucency/blur strictly for layered system overlays (sheets, tab bars, navigation bars). | Never slap frosted glassmorphism and heavy drop shadows onto every static dashboard card. |
| **Entry & Friction** | Enforce the **3-Tap Rule**, smart defaults, progressive disclosure, and calm undoable confirmations. | Never force users through 7-field forms, deep nested category dropdowns, or guilt-tripping red alert modals. |

---

## 6. Sources & References
- **Apple Human Interface Guidelines (HIG):** Typography & Dynamic Type (`SF Pro`, semantic text styles, `11pt` minimum); Dark Mode & Semantic Colors (`systemBackground`, `secondarySystemBackground`, `tertiarySystemBackground`, `label`, `systemRed`/`Green`/`Orange`, WCAG 4.5:1 / 3:1, *Increase Contrast*); Layout, Sheets & Detents, Tab Bars, `44×44pt` Touch Targets; Playing Haptics (`UINotificationFeedbackGenerator`, `UIImpactFeedbackGenerator`, `.prepare()`).
- **Apple Card & Wallet / Copilot Money UX:** Behavioral category color coding, multi-point functional gradients, clean merchant mapping, glanceable interactive bar charts, and Apple-native calm tactile hierarchy.
- **Behavioral Economics & Habit Design:** Drazen Prelec & George Loewenstein (1998), *"The Red and the Black: Mental Accounting of Savings and Debt"* (Pain of Paying, Coupling, Mental Accounting); Nir Eyal (*Hook Model*: Trigger, Action, Variable Reward, Investment); BJ Fogg (*Behavior Model* $B = M \times A \times P$, *Tiny Habits*); Calm Fintech & Progressive Disclosure UX patterns; 3-Tap Rule for expense logging.
- **Anti-Slop & Editorial Craft:** Modern anti-slop UI engineering principles (eliminating nested card-in-card layouts, default purple/cyan AI gradients, glowing icon blobs, and enforcing `4pt/8pt` dual-grid spacing + `tabular-nums`).
