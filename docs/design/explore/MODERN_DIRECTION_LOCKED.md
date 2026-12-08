# Modern direction — LOCKED (Apple Liquid Glass)

Status: **locked 2026-12-08, 5 tabs chosen.** Supersedes the A/B/C
Passbook-ink Pulse directions (prototypes deleted) for the nav + screens
below. Implemented: modern tokens/radii in `kharchalens_theme.dart`,
Apple glass nav + separate FAB in `app_shell.dart`, donut + daily bars +
insight strip in Insights, needs-you card + recent-as-card + hero footer
on Pulse, day-group cards in Ledger, pill mode switcher in Split,
identity card + stats in Profile. Dart is parse-checked only locally —
full `flutter analyze`/tests run on CI (Flutter 3.35.7).
Source art: `modern-screens.fig` (OpenPencil), PNGs in
`Downloads\kharcha-lens-pulse-directions\*\_apple.png`.
Builder: `modern-screens.ts` (same folder). Phone bezel/status bar in the
PNGs is presentation only — not part of the app UI.

## Bottom navigation (the locked choice)

- Floating pill, inset 16dp sides, 14dp above the bottom edge, height 64dp,
  corner radius 32dp.
- Material: white at ~72% alpha (`#FFFFFFB8`) + backdrop blur 18 + 1px
  white/45% border + soft shadow (Assets in mockups used these values).
- Item: icon 22dp + label 10px under it. Active item gets an oval highlight
  (`#11111114`, 54×36dp) behind the icon, ink icon/text. Inactive: grey icon,
  grey label. Minimum touch target 48dp per item.
- Dark mode equivalent: `#161C22B8` fill, white/8% border, active pill
  `#FFFFFF1A`, icons `#E8EEF5` / `#7C8B9B`.
- **FAB is not in the nav.** Separate glass circle, 64dp, right-aligned 16dp,
  12dp above the nav: white 85% fill + blur 16 + white/55% border + shadow,
  `+` icon 28dp ink. Opens Quick Add. (Android variant rejected; its blue
  rounded-square FAB is not used.)

## Tab decision — 5 tabs (chosen 2026-12-08)

Keep Split inside the pill: Pulse, Ledger, Insights, Split, Profile
(items ~66dp wide in 382dp). Mockup labels say "Home"; app tab stays
"Pulse" unless renamed deliberately.

## Screen system (light, from mockups)

- Screen bg `#F5F5F7`; cards white, radius 24dp, 1px `#ECECF0` border,
  soft shadow; ink `#111827`, secondary `#6B6B72` (AA on white).
- Allo for UI text (tabular figures on amounts). Money stays tabular.
- Segmented controls: `#ECECF0` track, black selected pill, white text.
- Delta badges: lime `#D9F99D` / `#21360A`, only when the % is true.
- Dataset coherence rule: category amounts sum to the month total;
  daily bars sum to the same total.

## Dart implementation checklist (needs Flutter ≥3.35.6 to verify)

1. `lib/app/app_shell.dart`: replace `_KharchaBottomNavBar` with a floating
   glass bar — `ClipRRect(radius 32)` + `BackdropFilter(ImageFilter.blur
   sigma 18)` + translucent fill + border; `extendBody: true` on the
   `Scaffold`, content bottom padding = nav height + 14dp inset.
2. Move Quick Add out of `HomeScreen`'s `floatingActionButton` into the
   shell as the glass FAB above (visible on Pulse + Ledger at minimum);
   keep the 56dp minimum target (use 64dp to match mockup).
3. `IndexedStack` tabs and `LedgerJumpFilter` behaviour unchanged;
   `AppShell` constructors (`pulseBuilder` etc.) unchanged.
4. Apply the same glass tokens to dark via `KharchaColors` extension —
   no hardcoded hex outside the theme.
5. Verify: `flutter analyze`, widget tests, light+dark screenshots at
   412×915, masked mode causes no layout shift.

## Contrast fixes already proven in the mockups

- Light filled warning chip: `#9A5B16` on tint = 4.08:1 (fails AA).
  Darken light-mode text to `#7A460E`. Same fix needed in Dart `LaneChip`.
- Unselected segmented text on `#ECECF0`: use `#55555C` (4.48:1 → AA).
- Avatar initials on tints need darkened variants per tint (pink/green/
  orange in mockups passed after darkening).
