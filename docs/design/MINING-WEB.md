# Mining: Allo + ezBookkeeping → Kharcha Lens

Scope: read-only extraction from `Temp\allo-mine` and `Temp\ezbookkeeping-mine`. No screenshots, no copied code, no direction exploration.

**Headline finding:** `allo` is a *typeface package only* (npm `allo-font`, v1.2.4). It ships `allo.css` + `allo-friendly.css` containing nothing but `@font-face` rules. There is **no** palette, type scale, radius, shadow, grid, or component CSS to mine. All visual-system numbers below come from ezBookkeeping.

---

## 1. Allo — typography tokens (Allo 1.2.4)

| Item | Value | Evidence |
|---|---|---|
| Family (CSS) | `"Allo"` (both `allo.css` and `allo-friendly.css` declare `"Allo"`) | `allo.css:4`, `allo-friendly.css:4` |
| Friendly variant | `AlloVariableFriendly.woff2`, family also `"Allo"` in CSS; README says `"Allo Variable Friendly"` — trust the CSS | `allo-friendly.css:4-6` vs `README.md:69` |
| License | SIL OFL 1.1, © 2026 Josh Puckett; derivation from Inter © 2016 | `OFL.txt:1-4`, `README.md:145` |
| Weights | 9 static: Thin 100 · ExtraLight 200 · Light 300 · Regular 400 · Medium 500 · SemiBold 600 · Bold 700 · ExtraBold 800 · Black 900 | `allo.css:18-92`, `fonts/otf/` |
| Italics | True drawn obliques (not slanted axis), one per weight | `allo.css:18-92` |
| Axes | `opsz` 9–32 (def 14) · `wght` 100–900 (400) · `ROND` 0–100 (50, non-standard) | `README.md:76-80` |
| Payload | `AlloVariable.woff2` 952 KB · `AlloVariableFriendly.woff2` 385 KB (−60%) | `fonts/webfonts/` |
| Numeric features | `tnum` tabular figures, `zero` slashed zero, `frac`, `sups/subs/numr/dnom` | `README.md:96-98` |
| Alt features | `ss01` single-story a · `ss02` disambiguation (serifed I, tailed l, footed 1, slashed 0) · `ss03` open figures · `ss04` broken-bar currency · `ss05` round dots · `cv01–cv05` | `README.md:88-94` |
| Auto-on | `clig` typed arrows, `calt` raised brackets/signs — both on by default | `README.md:112` |

**Practical read for a money app:** `tnum` + `zero` + `ss02` are the three that matter. Tabular figures stop amount columns jittering as digits change; slashed zero disambiguates `0`/`O` in account codes; `ss02` fixes `1`/`l`/`I` in references. Set `font-optical-sizing: auto` so 32px+ display sizes get tighter, corrected forms, and leave `ROND` at 50 for UI, nudging toward 0 only for big hero numerals.

### Allo signature patterns (5)

| # | Pattern | `path:line` |
|---|---|---|
| 1 | One variable file covers 100–900 weights; oblique weights are separate `@font-face` entries, so italics are opt-in per weight | `allo.css:18-92` |
| 2 | `font-display: swap` on all faces — no FOIT on the amounts screen | `allo.css:9` |
| 3 | "Friendly" build trades the `ROND` axis for 60% payload — ship this in-app, keep full font for marketing | `allo-friendly.css:1-6` |
| 4 | Optical size auto-follows `font-size`; 9 = wider spacing for captions, 32 = display corrections | `README.md:65-67` |
| 5 | OpenType feature block is the entire "type scale" story: `tnum`/`zero`/`ss02` applied per-role, not per-size | `README.md:88-112` |

---

## 2. ezBookkeeping — full visual system

Stack: Vue 3 + Vuetify (desktop) + Framework7 (mobile), tokens in SCSS `:root`, themes in TS.

### 2.1 Palette — light

| Token | Hex / RGBA | Role |
|---|---|---|
| primary | `#C67E48` (198,126,72) | Terracotta brand; identical in dark | 
| primary-darken-1 | `#B67443` | Pressed state |
| on-primary | `#FFFFFF` | Text on primary |
| background | `#FAF8F4` | Warm off-white page |
| surface | `#FFFFFF` | Cards/sheets |
| on-background / on-surface | `#413935` | Warm near-black, **not** grey |
| secondary / secondary-darken-1 | `#8C8C8C` / `#595754` | Muted |
| success / info / warning / error | `#4CD964` / `#2196F3` / `#FF9500` / `#FF3B30` | iOS-derived semantics |
| teal | `#009688` | Extra accent |
| grey 50→900 | `#FAFAFA #F0F2F8 #EEEEEE #E0E0E0 #BDBDBD #9E9E9E #757575 #616161 #424242 #212121` | Ramp |
| border | `#413F3B` @ 0.12 | Themed via `border-opacity` |
| overlay scrim | `#413935` @ 0.20 | Modal dim |

### 2.2 Palette — dark

| Token | Hex / RGBA |
|---|---|
| primary | `#C67E48` (unchanged) |
| background | `#060504` |
| surface | `#1A1A1A` |
| on-surface | `#FCF0E3` (**warm** cream, not `#FFF`) |
| secondary | `#9D9B99` |
| notification bg | `#2E2E2E` |
| skin-bordered surface | `#4B3B2D` |
| grey 50→900 | inverted: `#212121 #424242 #616161 #757575 #909090 #A2A2A2 #C6C6C6 #D8D8D8 #EAEAEA` |

### 2.3 Semantic surfaces, radius, shadow, motion

| Group | Values |
|---|---|
| Surface (light) | surface `255,255,255` · muted `248,247,245` · raised `255,255,255` · auth `250,248,244` |
| Surface (dark) | surface `28,26,24` · muted `35,32,29` · raised `39,36,33` · auth `32,33,34` |
| Shadow color | light `68,48,34` (**brown**, not black) · dark `0,0,0` |
| Radius | sm `0.375rem` (6) · md `0.625rem` (10) · lg `0.75rem` (12) · xl `1rem` (16) |
| Space | `--ebk-space-1..6` = 0.25 / 0.5 / 0.75 / 1 / 1.25 / 1.5 rem (4–24px, 4px base) |
| Shadow sm | `0 1px 2px /.05, 0 3px 10px /.035` (light) |
| Shadow md | `0 7px 24px /.10` light · `0 9px 28px /.28` dark |
| Shadow lg | `0 16px 44px /.16` light · `0 18px 50px /.42` dark |
| Focus ring | `0 0 0 3px rgba(primary, 0.16)` |
| Motion | fast `150ms ease` · base `200ms cubic-bezier(0.2, 0, 0, 1)` |
| Opacities | hover `.08` · focus `.10` · pressed `.14` · selected/activated `.08` · disabled `.40` |

### 2.4 Type scale

| Context | Sizes |
|---|---|
| Desktop family | `Inter, sans-serif, -apple-system, …` first — Allo could replace Inter cleanly |
| Desktop UI | 0.8125rem 13 (caption) · 0.875rem 14 (button/body-sm) · 0.9375rem 15 (body) · 1rem 16 |
| Mobile root | `font-size: 14px` on `:root`; **entire UI is rem-derived** |
| Mobile ladder | 12 label/footer · 13 chip · 14 body/dialog/toast · 15 secondary · 16 input · 17 navbar/list/title/button · 18 sheet+dialog title · 20 action button · 28 login title |
| Amounts | 26 / 32 / 36 / 40 px variants (`extra-small`→`large`) |
| Numpad | value 16/20/22/24 · digits 28 · confirm 20 |
| Accessibility ladder | 7 root steps: small, default(14), large, x-large, xx-large, xxx-large, xxxx-large — each a ~4.6 KB token block re-emitting every `--f7-*`/`--ebk-*` font size |

### 2.5 Layout + nav

| Item | Value | `path:line` |
|---|---|---|
| Desktop sidebar | `16rem`, content padded `padding-inline-start: var(--ebk-sidebar-width)` | `styles/desktop/_variable.scss:19`, `layout/_layout.scss:12` |
| Desktop navbar | `4rem` min-height, `padding-inline: var(--ebk-space-5)` | `_variable.scss:20`, `_layout.scss:35-37` |
| Page gutter | `clamp(0.875rem, 0.6vw, 0.6rem)` | `_variable.scss:21` |
| Sidebar collapse bp | `1145px` (below → off-canvas) | `_layout.scss:241-250` |
| Mobile navbar | `60px` — deliberately overridden down from Framework7's 76px | `styles/mobile/_variable.scss:2` |
| Mobile list row | min-height `52px`, horizontal padding `16px`, media margin `12px` | `styles/mobile/font-size-default.scss:39-41` |
| Dense list variant | min-height drops to `40px`, borders transparent | `override/_framework7.scss:344-357` |
| Tabbar | icon `28px`, icons height `64px`, label `12px` | `font-size-default.scss:6-8` |
| FAB | `44px`, glass background | `_variable.scss:4-8` |
| Safe area | iOS navbar `padding-top: calc(8px + var(--f7-safe-area-top))`, gradient mask accounts for the height override | `override/_framework7.scss:2-9` |

### 2.6 Charts

| Item | Value |
|---|---|
| Palette (10, cycled by index) | `#CC4A66 #E3564A #FC892C #FFC349 #4DD291 #24CEB3 #2AB4D0 #065786 #713670 #8E1D51` |
| Cycle rule | `chartColors[i % chartColors.length]` — user-overridable, stored comma-separated |
| Types | pie / nightingale-rose / sankey / hierarchy / heatmap / calendar-heatmap / axis / monthly income-expense |
| Axis/label color | `#333` light, `#EEE` dark; tooltip bg `#FFF`/`#333` |

### ezBookkeeping signature patterns (5)

| # | Pattern | `path:line` |
|---|---|---|
| 1 | **One root font-size drives ~110 tokens**; the 7-step accessibility ladder is just three scripts re-declaring them at 13/15/16/18/20/22px | `styles/mobile/font-size-default.scss:1-2` |
| 2 | **Brand-tinted neutrals + brown shadow** — page `#FAF8F4`, text `#413935`, shadow `rgba(68,48,34,…)`: zero pure grey anywhere, so light mode reads warm paper not spreadsheet | `styles/desktop/_variable.scss:29-38` |
| 3 | **Glass FAB** — `--f7-fab-bg-color: var(--f7-glass-bg-color)` with brand-colored icon and no solid fill | `styles/mobile/_variable.scss:4-8` |
| 4 | **Indexed chart palette** — fixed 10-hue set, modulo-assigned, persists per-category color across screens and is user-editable | `src/components/base/PieChartBase.ts:86` |
| 5 | **Semantic amount colors as swappable variables** — expense/income each re-bind to green/red/yellow/blue, so "red = spend" is a setting not a constant | `styles/mobile/amount-color.scss:2-11` |
| +6 | Dashboard widget grid: 3-col `repeat(3, minmax(0,1fr))` with 16px gaps, collapses to 1fr | `styles/desktop/components/_overview-widget.scss:193-195` |

---

## 3. Ten highest-leverage ideas for a mobile expense app

1. **Adopt Allo (friendly build) over Inter, with Allo's `tnum` always-on for amounts** — 385 KB, OFL, and it removes all digit-jitter for free.
2. **Copy the warm-neutral trick: never use `#FFFFFF` on `#000000`-derived greys.** Page `#FAF8F4`, text `#413935`, shadows tinted by brand brown — a ledger app instantly stops feeling like Excel.
3. **Lock amounts to tabular figures + slashed zero**, and align the decimal point column across the transaction list; this is the single most "trusted product" detail in the whole reference set.
4. **Build the 7-step type ladder as one variable-not-a-setting**: root font 14 → 22px with every size in rem; accessibility scaling becomes 6 lines of code, not a redesign.
5. **Use 52px list rows (not 40px) for transactions, and only drop to 40px in picker/search contexts** — touch accuracy on the money screen, density everywhere else.
6. **Give expense/income colors names, not hexes** (`expenseColor`, `incomeColor`) and default to neutral-text + colored-amount, so red-for-spend becomes a preference.
7. **10-hue indexed chart palette, persisted per category** — same category keeps its color across pie, trends, and calendar; no rainbow reshuffle per screen.
8. **Shadow color = brand hue at low alpha**, three-step scale (2px/10px/flare 44px), plus a 3px `primary @16%` focus ring; that trio is the whole elevation language.
9. **One radius family (6/10/12/16) tied to component size, not to `borderRadius: 8` everywhere** — sm for chips, md for inputs/cards, lg for sheets, xl for hero cards.
10. **Fast 150ms / base 200ms `cubic-bezier(.2,0,0,1)`** for all state transitions; reserve anything longer for sheet presentation only — money apps should feel instant, not animated.
