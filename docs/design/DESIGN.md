# KharchaLens — Passbook Ink (v1.1 redesign)

Status: **superseded (visual layer, Dec 2026)** by the modern Apple-glass
direction in `explore/MODERN_DIRECTION_LOCKED.md` — tokens, nav and cards
now follow that spec; product truth, copy tone rules, parsing behaviour
and data model are unchanged. This document remains as the record of the
Passbook Ink system it replaced. This superseded the visual layer of
`02_FINTECH_UI_BENCHMARKS_AND_SYSTEMS.md` and `07_COLOR_NEUROSCIENCE_AND_LIQUID_GLASS_AUDIT.md`.

## North star

> **The ruled page of an Indian passbook, kept live.**
> A fixed date gutter, one red margin rule, ink-blue entries, mono figures that
> never move, and a serif month that reads like a heading someone wrote.

KharchaLens is not a cards-and-gradients fintech app and not a spreadsheet. It is
a ledger you can scan at 7 a.m. on a moving bus with one thumb.

## Anti-references (do not reintroduce)

- Glass / `BackdropFilter` / specular borders / blur.
- One rounded card per transaction; 20dp radius on everything.
- Gradients on surfaces, neon accents, illustration-heavy empty states.
- Cream + serif + terracotta as a decorative trio. Paper is structural here,
  the red is a rule, not a brand wash.
- Row entrance animations, bouncing numbers, confetti.

## Palette (tokens live in `lib/app/theme/kharchalens_theme.dart`)

| Token | Light | Dark |
|---|---|---|
| `bgCanvas` | `#F4F1E4` khadi paper | `#0C1014` desk at night |
| `surfacePrimary` | `#FFFDF2` | `#161C22` |
| `surfaceElevated` | `#FFFEF8` | `#1D252D` |
| `surfaceSubtle` | `#EAE4D3` | `#232C35` |
| `borderHairline` | `#DED7C3` | `#2A3540` |
| `textPrimary` | `#16202B` | `#E8EEF5` |
| `textSecondary` | `#4A5868` | `#A9B6C4` |
| `textTertiary` | `#5E6A78` | `#7C8B9B` |
| `brandPrimary` | `#1F3A5F` ink-blue | `#9FC0E8` |
| `brandTint` | `#E3E9F2` | `#1A2733` |
| `accentMargin` | `#C7402D` madder | `#FF6B5A` |
| `semanticCredit` | `#1B6B4A` | `#6ED3A8` |
| `semanticDebitAlert` | `#C7402D` | `#FF6B5A` |
| `semanticWarning` | `#9A5B16` | `#F0B45A` |

Rules: never hardcode a hex outside the theme. `accentMargin` is structural
(margin rule, selected nav tick, active tab) — never a button fill.

## Type

| Role | Family | Use |
|---|---|---|
| UI / prose | **Public Sans** (400/500/600/700) | titles, body, labels |
| Money / refs / columns | **IBM Plex Mono** (400/500/600) | every `₹` figure, date gutters, mono eyebrows, refs |
| Editorial | **Instrument Serif** (400) | month name, sheet titles, empty-state headline |

All money uses `RupeeAmountText` (tabular figures, trailing `.00` stripped,
fractional paise at 78%). Never abbreviate a ledger row. All-caps is reserved for
mono column headers and lane labels.

## Layout laws

1. **The rail.** Lists use a `56dp` date gutter and a `1px` vertical margin rule
   (`accentMargin` at 55% alpha) between gutter and entry. Rows are `60dp`,
   separated by `0.75dp` hairlines. No per-row card.
2. **One hero per page.** A single figure (safe-to-spend) at `moneyHero`, in a
   paper card with `10dp` corners and a hairline.
3. **Paper, not cards.** Summaries get a bordered surface; entries are lines.
4. **The tear happens once.** `PassbookTear("EARLIER")` at the boundary between
   this month and older entries — one per screen, never decorative.
5. **Thumb zone.** Primary action is bottom-anchored, `48dp+`, square `8dp`
   corners. No floating glass dock.
6. **Density.** Home and Ledger scan first, explain later. Section labels are mono,
   10sp, `0.7` tracking.

## Motion

`KharchaMotion` tokens only: press `90ms` scale `0.985`; micro `140ms`;
sheet `240ms` `drawer` curve; page `200ms` `out`. Hero money rolls once on
period change (`TweenAnimationBuilder`, 300ms, `out`) — data itself never
bounces. Respect `MediaQuery.disableAnimations`. No row stagger.

## Screens

### Pulse (Home)
Header `PULSE · THIS MONTH` + serif month + trailing running spend.
Hero card: `SAFE TO SPEND` mono eyebrow, hero figure, `100%` segmented bar
(4 categories + Other), 7-day sparkline as a `2dp` ink stroke with an `8%`
fill, privacy toggle.
Lane strip: `Needs you` (warning), `In ledger` (ink), `Set aside` (credit) as
`LaneChip`s with counts; tapping Needing you jumps to Ledger filtered.
Then `RECENT` — flat ledger rows with date gutters. Quick-add is an ink square
FAB, not a pill.

### Ledger
Month header + exact total. Search field (hairline) and filter row
(`LaneChip`s). Rows grouped by day with the date in the gutter (`12` / `DEC`).
`PassbookTear` before older months. Empty state: serif line + a mono hint.

### Insights
Period switcher as underline tabs (no pill). Top: stacked segmented bar + legend
as ledger rows (dot, name, exact amount, share). Then category bars (full-width
track, `2dp` fill, animated width 240ms) and `TOP MERCHANTS` rows. No donuts, no
gridlines, no tooltips under the thumb.

### Split & Settle
Two underline modes (`Split a bill`, `Settle up`). Participants as ledger rows
with amounts; per-person share shown in mono; result card has the one filled
`LedgerButton`. Saved splits as a flat list with mono date refs.

### Profile / Settings
Profile: avatar in a `1px` hairline square with `6dp` radius (a stamp), name in
Public Sans SemiBold, email/phone mono refs. Settings: paper `LedgerSection`s,
mono section labels, `56dp` rows, switch track = `brandPrimary`, no cards in
cards. Destructive actions in `semanticDebitAlert` text, never a red fill.

### Login / App lock
Full-paper page. Serif headline (`Your money, in plain sight.`), one sentence of
plain copy, hairline fields, one ink `LedgerButton`, mono footer
`100% ON-DEVICE · NO CLOUD`. No architectural backdrop art, no glass card.
App lock: paper, 6 dots (filled = ink), square keypad keys with hairlines,
serif `Locked`.

## Component API

`lib/app/theme/passbook.dart`: `PassbookHeader`, `LedgerSection`, `LedgerRule`,
`PassbookTear`, `LedgerRow`, `Pressable`, `LedgerButton`, `LaneChip`, `MonoRef`,
`SectionLabel`. Use these before writing a new container.
`TransactionRow` now supports `dateLabel` for the rail.
`RupeeAmountText` is the only money renderer.

## Done criteria

- `flutter analyze` has zero errors and no new warnings.
- No new dependencies; no business-logic changes; all providers/state intact.
- Light and dark both legible; masked mode causes no layout shift; 48dp targets.
- No hardcoded colors, no gradients, no blur, no per-row cards.

## Verified renders (light + dark)

Screenshots in `docs/design/screens/` (412×915, real bundled fonts, seeded data):
`01_login`, `02_pulse`, `03_ledger`, `04_insights`, `05_split`, `06_profile`,
`07_quick_add`.

Fixed during visual review: hero and insights stacked bars were zero-height
(`Row` children had no vertical constraint); both now use
`CrossAxisAlignment.stretch`.

