# Batch 2: Today's header, week strip, status card and past days

Commit message: `feat: Today screen with status card, week strip and past days`. Next and Logged today come in batch 3. Sign-in routing and the dashboard removal come in batch 4.

Put logic in `lib/features/today/` (pure functions and providers) and the screen in `lib/screens/today_screen.dart`. Use `OrangeThemeScope`.

## 1. Route and tab

- Add the route `/today`.
- In `KineticBottomNav`, tab 0 becomes "Today" (calendar-day icon) and goes to `/today`. Today shows the bar with `orangeStyle: true`, `currentIndex: 0`. Leave `/dashboard` and its redirects alone for now.

## 2. One clock, one selected day

- `todayClockProvider` gives the device time; tests fix it.
- The screen shows one selected day, today by default. **A screen left open over midnight moves to the new day** (timer at midnight, and a check on app resume). If the user is looking at a past day, it stays on that date and the week strip moves on.
- Provider state is cleared on sign-out (`user_state_reset.dart`), with a two-user test.

## 3. Header and week strip

- Header: left arrow, title, right arrow, and on the right a round avatar with the user's initial (from the profile name, else email) that opens `/profile`. Its screen-reader label is "Profile".
- Title: "Today", "Yesterday", or the date as "Mon 15 Dec". It is a heading.
- Arrows are labelled "Previous day" and "Next day". Previous is disabled 29 days before today; next is disabled on today.
- Week strip: seven days ending today, weekday letter above a circle. Food logged that day (`GET /api/meals/daily?days=7`): filled circle with a check. No food: empty outline. The selected day has the orange ring and a bold letter. No streak, no warning colour.
- Each day is a button of at least 48 x 48 dp at 360 wide, with a label such as "Monday 15 December, food logged" or "no food logged", and its selected state.
- A day with a meal added or deleted updates its mark when the user comes back.

## 4. Status card

The one solid orange block, from `GET /api/meals/summary?date=`. Match `today.html`.

- Two equal columns, the largest type on the screen: "640" over "kcal left of 2,100", and "62 g" over "protein left of 180 g", each with a straight bar. Under them, smaller: "Carbs 151 of 210 g" and "Fat 43 of 60 g", each with a bar.
- Over the calorie budget: the number is the excess, the line reads "kcal over your 2,100", the bar is full. Over protein the same way: "12 g" and "protein over your 180 g". **No red.**
- **Cardio setting on** (`cardio_adds_to_budget`): budget = calorie target + `cardio_kcal`. The "of" figure is the budget, and a line "includes 140 kcal from cardio" sits under it. No line when `cardio_kcal` is 0 or the setting is off.
- Put the budget rule in one place and use it in Nutrition's totals too, so Today and Nutrition always show the same number. Nutrition shows the same "includes ... from cardio" line. A server that does not send the two new fields means setting off.
- No calorie target: the card is instead "Set your daily targets" with a button that opens `/daily-targets`. Reload on return.
- A single missing macro target shows the amount eaten for that macro ("Carbs 151 g") with no bar.
- The card is read only. Screen readers get one sentence per figure, including "includes ... from cardio".
- At 2x text on 360 wide the two columns stack. No number is ever cut off or ellipsised.

## 5. States

- Loading: skeleton shapes, not a spinner.
- The strip and the status card load and fail **on their own**, each with `ErrorBanner` and Try again.
- Pull to refresh reloads both.
- Returning from `/profile` or `/daily-targets` reloads.

## Tests (first, through the real app and router)

At least:
- the figures for normal, over budget, over protein, no targets, one macro target missing;
- cardio setting on and off, with cardio and with none, on Today **and** Nutrition;
- fixed clock at 23:59 and then 00:01: the screen moves to the new day, and requests use the new date; a past day stays put;
- resume on a new day;
- arrows: limits, and the request date for a past day; tapping a strip day;
- meal failure leaves the strip working and the other way round, and Try again recovers;
- a meal deleted on Nutrition clears the day's mark on Today;
- layout at 360 wide with 1x and 2x text (load a real Roboto under `Inter` as earlier layout tests do): no overflow, targets 48 dp, nothing below 12 sp.

Extend `FakeBackend` with `cardio_adds_to_budget` and `cardio_kcal` on the summary, computed from its stored sessions.

## Final message

The test counts you actually got, the commit hash, and anything you noticed and did not fix.
