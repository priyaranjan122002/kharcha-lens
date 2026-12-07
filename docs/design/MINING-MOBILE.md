# MINING-MOBILE — design DNA from BeeCount, Cashew, PennyWise

Read-only extraction for KharchaLens. Every value below is quoted from source or from the listed screenshot.
Screenshots inspected (5): BeeCount `preview/v4/en/light/01-home.png`, `02-analytics.png`, `05-transaction.png`, `preview/v4/en/dark/01-home.png`; Cashew `promotional/PlayStore/Phone Screenshots/Frame 1.png`.
No code or assets copied. Re-implement from the described values.

---

## 1. BeeCount (Flutter, freemium, honey-yellow)

**Identity.** A friendly "beehive ledger": one oversized honey-gold amount over soft white cards, with pastel tag pills and a floating capsule tab bar whose active tab is a honey blob. Signature device: **the floating 56dp capsule nav whose selected item becomes a 12%-tint rounded pill**, plus the bee avatar slot.

### Palette (light / dark)
| Role | Light | Dark | Source |
|---|---|---|---|
| Brand honey | `#F8C91C` | same | `lib/theme.dart:7,14` |
| Secondary / energy | `#EF6C00` | same | `lib/theme.dart:9` |
| Canvas | `#F5F6F7` | `#181C20` (screen 01 dark renders true `#000`) | `packages/beecount_ui/lib/beecount_ui.dart:43-49`; `lib/theme.dart:75` |
| Card surface | `#FFFFFF` | `#23282E` | `beecount_ui.dart:44-49` |
| Soft fill | `#F3F4F5` | `#2C3239` | `beecount_ui.dart:45-50` |
| Divider | `#ECEEEF` | `#373E46` | `beecount_ui.dart:37,46` |
| Text primary | `#111827` | `#FFFFFF` | `lib/styles/tokens.dart:149-150` |
| Text secondary | `#8A000000` | white 70% | `tokens.dart:155-157` |
| Income / expense | `#22C55E` / `#EF4444` | `#34D399` / `#F87171` | `tokens.dart:315-328` |
| Tag tint | tag color @12% | @20% | `packages/beecount_business_ui/.../tags/tag.dart:42-44` |

Dark mode keeps the *same* honey (deliberate, `theme.dart:13-16`), switches canvas to OLED black, and replaces card borders with a white 10% hairline (`theme.dart:99-102`).

### Type
System fonts by default: Roboto / Helvetica Neue, CJK PingFang/NotoSans; bundled Inter + NotoSansSC are disabled (`tokens.dart:638-655`). Base height 1.25–1.3.
`bodySmall 12 / bodyMedium 14 / bodyLarge 15 (1.28) / labelLarge 13 w600 / titleMedium 15 w500 / titleLarge 18 w600 (1.3) / headlineSmall 20 w600` (`tokens.dart:676-684`).
Money: **hero 36 sp, w600, tabularFigures, prefix at 60% size w400** (`packages/beecount_business_ui/lib/src/app_profile/home_summary.dart:98-103`; `packages/beecount_business_ui/lib/src/shared/money.dart:35-49`). List amount 12–13; metrics 15/label 11 (`home_summary.dart:107-115`).

### Shape & depth
Card 22, control 13, button 15, sheet 25, touch 44 (`packages/beecount_ui/lib/src/foundations.dart:7-12`). Legacy tokens 12/16 (`tokens.dart:532-536`). Cards use **shadow only in light** — `black 4%, blur 8, y2` (`tokens.dart:544-550`); dark swaps to 1px white-10% border, zero elevation (`theme.dart:94-104`). Sheet: top radius 25 + backdrop blur σ3 + scrim 26% (`local_sheet.dart:40-66`).

### Spacing / density
Page inset 17 (`foundations.dart:7`); scale 4/6/8/12/16/20/24/32 (`:13`). List row: `minHeight 65`, vertical 9, icon slot 36 + gap 10, 2 text baselines, 3rd line only when needed (`transaction_row.dart:479-489,503-505`). Tag pill 21 tall, r20, text 10 (`tag.dart:38-58`).

### Navigation / IA
5-slot floating capsule, 56 tall + 12 gap, side inset 16, r28, shadow `black 8% blur 20 y4` (`ledger_tab_bar.dart:64-79`; `tokens.dart:477-483`). Slots: Home / Stats / Record / Assets / Mine(avatar). Active = `primary@12%`, r22, icon 22, label 10 w600; animation 200ms (`ledger_tab_bar.dart:139-145,155-172`). Record is *inline*, not a raised FAB (`:197`).

### Three signature patterns
1. **Hero number card**: card padding 18/17 → month+currency header 13/11 → label 12 → 36 w600 tabular → income/balance 15 → 1px divider → budget bar (`home_summary.dart:49-124`).
2. **Threshold-colored budget bar**: green ≤~70%, gold 70–90%, red >90% (screenshot 05-budgets: 45% green, 85% gold, 91% red).
3. **Onboarding stepper**: 21 side pad, title 25 / height 1.45 / tracking −0.7, 5 segment bars 3px tall, "01 / 05" 11px (`onboarding_components.dart:36-133`).

**Don't copy:** 27 user-selectable accent colors (breaks identity, `lib/pages/settings/appearance/bindings/theme_color_options.dart:6-114`); 4 competing radius scales (12/16/22/25); light shadow + dark border systems diverge; 5-tab nav with a non-modal center button is ambiguous.

---

## 2. Cashew (Flutter, open source, navy + Avenir)

**Identity.** A chunky, tactile budgeting toy: deep navy on warm white, very large extrabold headings, circular category icons, and cards lifted by a wide ambient halo. Signature device: **circular category icon + thick capsule progress bar inside a 20dp card**, and a user-reorderable home.

### Palette
| Role | Light | Dark | Source |
|---|---|---|---|
| Default accent | `#1B447A` navy | same | `lib/struct/defaultPreferences.dart:32` |
| Canvas | `#FFFFFF`, container `#EBEBEB` | `#000000`, container `#242424` | `lib/colors.dart:60-61,96` |
| Card "lightDarkAccent" | `#F7F7F7` | `#161616` | `colors.dart:56-58,92-94` |
| Text secondary | `#888888` | `#494949` | `colors.dart:51-55,87-91` |
| Income / expense | `#59A849` / `#CA5A5A` | `#62CA77` / `#DA7272` | `colors.dart:66-67,104-105` |
| Warning / star | `#CA995A` / `#FFD723` | `#DA9C72` / yellow | `colors.dart:68-69,106-107` |
| Divider | `#F0F0F0` | `#6F363636` | `colors.dart:70-72,108-110` |

Material-You mode derives everything from the seed via `lightenPastel(accent, .92)` (`colors.dart:29-35`) — palette is *generative*, not fixed.

### Type
`fontFamily: appStateSettings["font"]`, fallback Inter (`getLightTheme`, `colors.dart:622-623`); default **Avenir** (`defaultPreferences.dart:174`). Material 2014 typography (`colors.dart:627`).
Scale in use: onboarding title 25 (`onBoardingPage.dart:286`), sheet title 23–29 bold (`popupFramework.dart:115-118`), row title 15.5–16.5, category 13.5, note 11.5–12.5 (`transactionEntry.dart:380-391,419`), amount **19 bold** (`transactionEntryAmount.dart:66-69`), nav label 13 bold when selected (`bottomNavBar.dart:233-245`). Numbers animate by count-up over 1000ms (`transactionEntryAmount.dart:38`).

### Shape & depth
Card/radius 20 (`budgetContainer.dart:374,392`), inner list block r15 (`homePageBudgets.dart:199`), category icon r18 default / r100 circle (`categoryIcon.dart:25`; `transactionEntry.dart:315`), sheet 20 (iOS 10) (`openBottomSheet.dart:205`), row 12 (iOS 7) (`transactionEntry.dart:620`).
Shadow is the identity: **ambient halo, blur 20, spread 8, offset 0,0, color #2D5A5A5A @ alpha 30** (`functions.dart:864-874`); "sharp" variant blur 2 spread 2 (`:876-886`). Shadows can be toggled off globally (`:900-904`).

### Spacing / density
Row horizontal inset 13, vertical 8, minHeight 45 non-compact (`transactionEntry.dart:449,643-647`); circle icon 27 with 20 padding. Home section gap driven by 8–13dp paddings (`homePage.dart:305-308`). Bottom sheets are drag+snap (`openBottomSheet.dart:124-146`).

### Navigation / IA
Android: M3 `NavigationBar`, 4 destinations, **1000ms** animationDuration (`bottomNavBar.dart:250-252`), icon 27 inside a 52×52 circle when selected (`:571-602`). iOS: custom 5-slot bar with 9/20/20/20/9 flex (`:129-208`). First 3 slots are user-assignable shortcuts chosen by long-press (heavy haptic) (`:363-385`). Home sections are drag-reorderable (`editHomePage.dart`, `homePage.dart:333-335`).

### Three signature patterns
1. **Halo card**: 20 radius, colored fill, shadow blur 20/spread 8 — reads as a sticker, not a panel (`budgetContainer.dart:369-394`).
2. **Timeline date gutter**: grouped by day with sticky `SliverStickyHeader`, day totals right-aligned (`transactionEntries.dart`; screenshots Frame 1).
3. **Illustrated empty state, tinted**: asset gray-scaled + `srcATop` tint at 70%, 270 max width, message 15 (`noResults.dart:36-84`).

**Don't copy:** 1000ms nav animation (sluggish); three simultaneous theming systems (fixed, Material You, gray-scale); emoji-style raster category art (inconsistent weight); user-reorderable home at launch (empty/awkward first run).

---

## 3. PennyWise (KMP + Compose, "Blue Owl")

**Identity.** A calm, editorial M3-Expressive finance OS: deep blue + amber on near-white, Google Sans Flex at a full M3 scale, grouped rounded list blocks, and a floating icon-only pill nav with a **sliding solid-primary indicator** and an owl mascot dock button. Signature device: **owl squircle dock + sliding pill**, AMOLED dark.

### Palette
| Role | Light | Dark | Source |
|---|---|---|---|
| Primary | `#1565C0` | `#90CAF9` | `ui/theme/Color.kt:6,38` |
| Primary container | `#D1E4FF` | `#1E3A5F` | `:8,40` |
| Secondary (amber) | `#F57C00` | `#FFB74D` | `:11,43` |
| Secondary container | `#FFE0B2` | `#5D3200` | `:13,45` |
| Background | `#FFFFFF` | `#000000` | `:22,56` |
| Surface | `#FAFAFA` | `#1E1E1E` | `:24,58` |
| Surface variant | `#F5F5F5` | `#252525` | `:26,60` |
| On-surface | `#1C1B1F` | `#E6E1E5` | `:23,57` |
| Income / expense | `#006E61` / `#BB2525` | `#80CBC4` / `#F1A19E` | `:86-89` |
| Transfer / investment | `#303F9F` / `#37474F` | `#ABB4DF` / `#A9B8C0` | `:90-92` |

Optional accent palettes: Rose Pine Dawn (`D7827E/907AA9/286983/EA9D34/B4637A/56949F`) and Tokyo Night, Catppuccin, Nord, etc. (`colorscheme/*.kt`).

### Type
Default **Google Sans Flex** (M3 Expressive; SN Pro optional) (`data/preferences/AppFont.kt`). Headings use rounder cut, body square, optical size/grade per role (`ui/theme/Type.kt:48-50,217-226`).
`display 57/45/36 · headline 32/28/24 · titleLarge 22 · titleMedium 16 · bodyLarge 16/24 · bodyMedium 14/20 · labelLarge 14 · labelMedium 12 · labelSmall 11` with negative tracking on display (−1 to −0.15) and +0.15–0.5 on labels (`Type.kt:88-194`). Money is `.tabular()` and hero uses `PennyWiseText.heroAmount` (`PennyWiseBottomNavigation.kt:705`).

### Shape & depth
4 / 8 / 12 / 16 / 28, plus 20 / 32 / 48 (`ui/theme/Shape.kt:6-14`). Grouped lists use 2dp gaps so rows read as one block (`Spacing.kt:60-66`). Elevation tokens: bottom bar, raised card (`Dimensions.kt`). Frosted blur on nav via Haze (`PennyWiseBottomNavigation.kt:114,190`).

### Spacing / density
4dp base; `md 16` is card padding + gutter, `lg 24` between blocks, `xl 32` between sections, screen gutter 16 (`Spacing.kt:10-55`). List row vertical padding 12 (`Dimensions.kt:28`); hero numeral 56 (`:106`); floating nav 64 tall, indicator 48×64 (`:195-199`).

### Navigation / IA
Two styles. NORMAL: M3 `NavigationBar`, 50% surface + blur, divider, pill indicator = primaryContainer (`PennyWiseBottomNavigation.kt:184-243`). FLOATING: icon-only circle pill (surfaceContainerHigh 80% + blur), **one indicator slides between slots with defaultSpatialSpec**, solid primary, icon tint lerps on coverage (`:423-481`); owl squircle 64dp on the end, corner morphs circle↔squircle on press/selected (`:369-378`). Labels appear only as tooltips (`:490-491`).

### Three signature patterns
1. **Grouped list block**: 2dp gaps + shared corners → rows read as one card (`Spacing.kt:60-66`, `Dimensions.kt:134`).
2. **Sliding single indicator** instead of per-tab pills, with coverage-based icon tinting (`PennyWiseBottomNavigation.kt:441-479`).
3. **Mascot as state**: the owl swaps shape/mood/value for a 350ms beat after a save, with a reaction chip beside it (`:154-167,343-348,737`).

**Don't copy:** two nav models shipped at once (test surface doubles); emoji-free but mascot-only Chat tab hides meaning; 6 palettes + dynamic color + 3 fonts dilutes brand; blur-on-blur (nav + sheets) costs frames on mid phones.

---

## Comparison

| | BeeCount | Cashew | PennyWise |
|---|---|---|---|
| Canvas L/D | `#F5F6F7` / `#000` | `#FFF` / `#000` | `#FFF` / `#000` |
| Accent | `#F8C91C` honey | `#1B447A` navy | `#1565C0` blue + `#F57C00` amber |
| Type | Roboto 12–36, w400–600 | Avenir 13–25, bold | Google Sans Flex 11–57, M3 scale |
| Radius | 22 card / 25 sheet | 20 card / 100 circles | 4–48, 16 card |
| Density | 65dp rows, 17 inset | 45dp rows, 13 inset | 12dp pad rows, 16 gutter |
| Nav | floating capsule, 5 slot | M3 bar + 3 custom slots | bar **or** floating pill + owl |
| Signature | honey hero + pastel tags | halo cards + circle icons | sliding pill + owl |

---

## 7 directions for KharchaLens

All fonts are Google Fonts (free, bundleable). Each palette = 5 light + 5 dark tokens: `canvas / surface / text / accent / support`.

### 1. Paper Ledger
**North star:** a hand-kept account book that happens to be digital — ink, ruled lines, one warm stamp of color.
**Light:** `#F7F1E3` `#FFFDF7` `#211D18` `#2F5D3A` `#C4622D`
**Dark:** `#14120F` `#1D1A16` `#F3EBDD` `#8FBF9A` `#E08A5B`
**Type:** Fraunces (headings, opsz 72, w600) + Inter (body, tabular numbers). **Radius:** 6 cards, 2 inputs, 0 rules.
**Signature:** hairline ledger ruling every 32dp behind the list; day totals set as a right-column figure in Fraunces.
**Steals:** BeeCount hero amount + Cashew day grouping.

### 2. Transit Timetable
**North star:** money as a departures board — precise, high-contrast, unemotional.
**Light:** `#F4F5F3` `#FFFFFF` `#14161A` `#0B57D0` `#FF5A1F`
**Dark:** `#0B0D10` `#15181D` `#EDEFF2` `#7FB0FF` `#FF7A45`
**Type:** Archivo (UI, w500–700) + Archivo Narrow (amounts). **Radius:** 2 everywhere; 0 on tables.
**Signature:** 44dp schedule rows with a fixed 56dp time gutter, dotted leaders to the amount, and a 3px cobalt status rail on the left.
**Steals:** PennyWise grouped rows + BeeCount's tabular money discipline.

### 3. Night Market
**North star:** after-dark spending as neon signage — saturated, glossy, a little loud.
**Light:** `#FDF3E7` `#FFFFFF` `#241726` `#7A1FA2` `#C6F432`
**Dark:** `#120A18` `#1E1026` `#F6E9F7` `#C77DFF` `#D4FF5E`
**Type:** Bricolage Grotesque (display, w700) + Inter (body). **Radius:** 20 squircle cards, 999 pills.
**Signature:** category tiles as 64dp glossy squircle "stalls" with a 1px inner highlight and a lime price tag clipped to the corner.
**Steals:** Cashew halo cards + BeeCount pastel tag energy, pushed to dark-first.

### 4. Blueprint
**North star:** a drafting table for your money — measured, annotated, technical.
**Light:** `#EAF1F7` `#F8FBFD` `#0E2438` `#123E63` `#F2B705`
**Dark:** `#08131D` `#0F1E2B` `#DCE9F2` `#7FB6E0` `#FFD34D`
**Type:** IBM Plex Sans (UI) + IBM Plex Mono (all numbers). **Radius:** 10, 2 on chips.
**Signature:** 8dp cyan grid on canvas; charts carry dimension arrows and `+18.4%` callouts in mono, like a technical drawing.
**Steals:** PennyWise spacing rigor + BeeCount chart tokens.

### 5. Onsen
**North star:** quiet money care — stone, steam, almost no chrome.
**Light:** `#F1EFEA` `#FAF9F6` `#2B2A26` `#5C6E5A` `#B08968`
**Dark:** `#151513` `#1E1D1A` `#EDEAE2` `#9DB39A` `#C9A483`
**Type:** Zen Kaku Gothic New (headings, w500) + Inter (body). **Radius:** 28 cards, 999 pills; **no shadows, hairlines only** (`#000` 8%).
**Signature:** a single tall "balance stone" card with generous 32dp padding and one thin sage progress arc; everything else is 14px secondary text.
**Steals:** BeeCount dark hairline logic + PennyWise 28dp large radius.

### 6. Arcade Receipt
**North star:** every purchase prints a ticket — playful, mechanical, shareable.
**Light:** `#FFF8E8` `#FFFFFF` `#1A1A1A` `#E02424` `#1F3A93`
**Dark:** `#0F0F0F` `#191919` `#F5F0E4` `#FF6B6B` `#7C93E8`
**Type:** Space Mono (numbers + labels) + Space Grotesk (titles). **Radius:** 0; perforated 8px notch separators.
**Signature:** each transaction expands into a receipt strip with dashed tear line, dot-matrix total, and a red "PAID" stamp rotated −8°.
**Steals:** Cashew bold amount voice + BeeCount transaction row anatomy.

### 7. Civic Almanac
**North star:** a public-service annual report for your household — trustworthy, print-like, warm.
**Light:** `#FBF6E9` `#FFFDF6` `#1C2B25` `#1F5C46` `#B5482E`
**Dark:** `#101714` `#18211D` `#EFE9DA` `#79B79A` `#E0795C`
**Type:** Newsreader (display, italic numerals optional) + Public Sans (UI). **Radius:** 14 cards, 4 bars.
**Signature:** a 12-month heatmap strip at the top of Home, plus an ordinal hero ("₹24,180 — the 3rd-lowest November since 2021").
**Steals:** BeeCount month-context header + PennyWise editorial type scale.

### Direction → reference map
| # | Name | Primary steal | Secondary |
|---|---|---|---|
| 1 | Paper Ledger | BeeCount hero + Cashew day groups | — |
| 2 | Transit Timetable | PennyWise grouped rows | BeeCount tabular money |
| 3 | Night Market | Cashew halo cards | BeeCount tag tints |
| 4 | Blueprint | PennyWise spacing | BeeCount chart tokens |
| 5 | Onsen | BeeCount dark hairlines | PennyWise 28 radius |
| 6 | Arcade Receipt | Cashew amount boldness | BeeCount row anatomy |
| 7 | Civic Almanac | BeeCount header | PennyWise type scale |
