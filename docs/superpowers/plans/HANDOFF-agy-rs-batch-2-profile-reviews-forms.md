# Restyle batch 2: Profile, AI Reviews and the forms

Read `HANDOFF-agy-restyle.md` first, then `HANDOFF-agy-rs-batch-1-shared-and-tabs.md` to see what
batch 1 did. The theme and the shared widgets are already orange. Use them; do not wrap screens
in their own theme, and drop per-widget color overrides the theme already covers. Three commits:

1. `fix: the Cardio tab follows the calorie setting and keeps step counts neutral`
2. `feat: orange look on Profile and AI Reviews`
3. `feat: orange look on the meal, routine, cardio and feedback forms`

## 1. Cardio tab fixes

- The week summary always says "This doesn't change your food allowance." That is wrong when the
  profile setting `cardioAddsToBudget` is on. Take the setting from the saved profile
  (`profileProvider`). On: "They raise that day's calorie budget." Off: the current sentence.
  Profile still loading or failed: leave the second sentence out. The tab must follow a change of
  the setting without an app restart. Test all three states and the change.
- The step counts in the 7-day list are accent orange, which reads as tappable. Use the normal
  text color (`textSecondary` when not typed in, as now). Today's row stays marked as it is.

- Also in this commit, a test gap from batch 1: removing the dot under a workout day in
  `calendar_strip.dart` fails no test. The dot is how a workout day is told apart without color.
  Test that a workout day shows it and a day without a workout does not.

## 2. Profile and AI Reviews

Files: `profile_screen.dart`, `features/profile/daily_targets_card.dart`,
`your_details_screen.dart`, `ai_reviews_hub_screen.dart`, `review_detail_screen.dart`,
`features/reviews/review_widgets.dart`.

- Default app bar, screen background from the theme, side padding 20, content in cards, sentence
  case, sheets through `showOrangeModalBottomSheet`, orange dialogs, default snackbars.
- Daily targets card: protein, carbs and fat lose their own colors. Text labels, values in the
  normal text color; any bar is accent on a neutral track.
- AI Reviews hub: one filled orange button per view at most. No orange block unless one item is
  clearly the headline; if you add one, say why.
- Destructive actions (sign out, delete) keep their current confirmation and are the only red.

## 3. Forms

Files: `meal_form_screen.dart`, `routine_editor_screen.dart`, `cardio_session_form_screen.dart`,
`workout_feedback_screen.dart`.

- Inputs come from the theme: no hand-set fills or borders, except where a field truly needs to
  differ (say which). Chips, segmented choices and switches: selected state is accent and is told
  apart by more than color (check mark, weight or border), as it is now.
- The primary save action is the filled orange button. Other actions are outlined or text.
- Green (`secondary`), pink (`tertiary`), blue and amber (`warning`) go. Where a color carried
  meaning (AI estimate, confidence, "no sets logged"), keep the icon and words and use `text`,
  `textSecondary` or `accent`.
- `workout_feedback_screen.dart` uses the Fraunces and Manrope fonts. Use `OrangeTypography`.
  Labels in capitals (`DURATION`, `SETS`) become sentence case. Keep every other word.
- Do not change validation, saving, drafts, photo handling, AI consent or navigation.

## 4. Tests

- Add each screen above to `test/flows/orange_look_test.dart`, including the dialogs and sheets
  they open (meal form's AI consent and replace-numbers dialogs, the discard dialogs, the
  exercise picker). See the new cases fail before you restyle.
- Make the font check stricter: any text whose font family is not Inter, Bricolage Grotesque or
  an icon font fails, not only Manrope.
- Layout: each screen at 360 wide, 1x and 2x text, with long names and large numbers, no
  overflow, and the primary action reachable.

## Final message

Test counts, commit hashes, every small fix you made, and anything you noticed and did not fix.
