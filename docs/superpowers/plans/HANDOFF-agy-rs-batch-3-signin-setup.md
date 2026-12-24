# Restyle batch 3: sign-in and setup

Read `HANDOFF-agy-restyle.md` first. The theme and shared widgets are already orange. One commit:
`feat: orange look on sign-in and setup`.

Files: `splash_screen.dart`, `welcome_screen.dart`, `sign_in_screen.dart`, `sign_up_screen.dart`,
`confirm_email_screen.dart`, `onboarding_screen.dart`, `app_purpose_screen.dart`,
`goal_details_screen.dart`, `daily_targets_screen.dart`,
`features/profile/onboarding_widgets.dart`.

- Screen background and app bar from the theme, side padding 20 where the screen uses 16 or 24,
  `OrangeTypography`. No `AppColors` or `AppTypography` left in these files.
- Splash and welcome: the blue gradient logo square becomes a solid accent square with an
  `onAccent` icon. It is a small mark, not an orange block. No gradients anywhere.
- Welcome: the headline is in the display font. Keep the fit-to-width logic so no word breaks.
- No orange block on these screens. One filled orange button per screen; the rest outlined or text.
- Labels in Title Case become sentence case (`Get Started`, `Sign In`). Keep every other word.
- Selected choices are told apart by more than color, as now.
- Setup progress (step header or bar): accent on a neutral track, with its screen reader text.
- Do not change validation, auth, autofill, navigation or saving.

## Tests

- Add every screen above to `test/flows/orange_look_test.dart`, with its error state (wrong
  password, failed save) where it has one. See the new cases fail before you restyle.
- Layout: each screen at 360 wide, 1x and 2x text, no overflow, no cut-off label, primary action
  reachable. An overflow check alone does not catch a truncated label.

## Final message

Test counts, the commit hash, every small fix you made, and anything you noticed and did not fix.
