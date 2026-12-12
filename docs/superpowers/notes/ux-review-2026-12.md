# CutRoute UX review: is it smooth for someone who is not the owner?

Date: 2026-12-12
Branch reviewed: `claude/stoic-vaughan-1a520c` state (this worktree: `claude/intelligent-greider-56735d`)
Scope: review only. No app or backend code, dependencies or tests were changed. Nothing was run against the live Supabase project, and `backend/.env` was not read.
Starting points: `docs/superpowers/specs/2026-10-22-cutroute-product-review-design.md` and the earlier critique notes (scored 16/40, about 4/10). Earlier findings are not repeated unless their status changed (section 3).

## 1. How this was done, and what to trust

| Evidence | How | Confidence |
|---|---|---|
| **Seen** | The real app code compiled for web (release build) and driven in the built-in browser, in a 360 px wide frame at 100%, 130% and 200% text scale. The harness replaced only the network: a fake HTTP adapter returned canned data and could simulate offline, slow, 500 and 401 (expired session). It also had a "force start" button that is *not* in the app (see B1). The harness was deleted afterwards and nothing from it is committed. | High. Marked **(seen)** below. |
| **Computed** | Contrast ratios by WCAG relative luminance (script output in section 5). | High. |
| **Code-read** | A `flutter-ui-reviewer` pass over every file in `cutroute-ui/lib` and my own reads. Full line-level report with 100+ items: `code-pass-flutter-ui.md` in the shared notes folder. | Medium. Items marked **(verify)** are inferred from framework behaviour and need a phone to confirm. |

Not done: no real phone, no TalkBack or VoiceOver run, no iOS, no real backend. "Web" quirks were excluded on purpose (for example a reps value showing "7.0" in the web build is a JavaScript number artefact, not a bug on Android). Screen-reader findings come from reading the semantics code, not from listening to it.

## 2. Scores (0 to 10, for a first-time, non-technical user)

| Area | Score | One line |
|---|---|---|
| 1. First run (welcome, sign-up, onboarding, empty states) | **3** | Sign-in and sign-up work, but the sign-up path ends on another person's numbers after a questionnaire that saves nothing. |
| 2. Core loop (routine, log, rest, finish, rate, recovery, calendar) | **4** | The logging screen itself is good. But "Start workout" never starts a workout, so the loop cannot be entered from the UI. |
| 3. Interaction states (empty, loading, error, offline, destructive) | **3** | Empty states and the routine "Try again" are good. Everything else is raw errors, no timeouts, one-tap deletes, silent failures. |
| 4. Accessibility (targets, contrast, text scale, screen reader) | **2** | Error text is 1.4:1, button text 1.7 to 3.2:1, hints 1.3:1. Three `Semantics` widgets in the whole app. Several 22 to 40 dp targets on the one-handed path. |
| 5. Copy | **4** | Some good plain lines. Still "elite athlete", "atelier", "Completion Flow", "1 sets", RPE, raw exception text. |
| 6. Consistency | **4** | Tokens exist now but are bypassed (46 font sizes under 12, 25 raw colours, 4 hand-made error banners, 5 copies of the app bar with a stock photo). |
| 7. Platform feel (Android; iOS note) | **4** | No back handling, no autofill or password toggle, no wake lock, nothing for Android back. Sign-out does not exist in the UI. |
| **Overall** | **3.5 / 10** | The earlier 4/10 was a prototype. This is a half-wired app: the new screens are better, but the first-time journey is broken at its most important step. |

## 3. What the earlier critique found, and where it stands now

| Earlier finding | Now | Evidence |
|---|---|---|
| Logging a set is not possible, weight and reps read-only, 32 dp check | **Fixed on the screen** (steppers 48 dp, Log set 56 dp, rest bar, previous numbers, one-hand layout). **But unreachable**, see B1. | seen |
| Finish sends fake 7 of 7 sets; close discards with no prompt | **Fixed** for Finish (real set count, confirm sheet). **Not fixed** for Discard (one tap, no second confirm), H7. | seen |
| Heart rate on the dashboard | **Fixed** (removed). Sleep quality "-3%" and metabolic rate "Stable" remain on the AI hub; dashboard weight, "-1.2 kg" and the AI quote are invented. | code, seen |
| Sign In dead on welcome | **Fixed** (working sign-in). | seen |
| Step counters disagree ("1 of 3", "2 of 4", "3 of 4") | **Not fixed.** | seen |
| Welcome copy and gradient headline, "Define the Line", "atelier" | **Not fixed.** Remote hero image and desktop branches were removed. | seen |
| Remote avatar images and decorative no-ops | **Partly.** Fewer dead buttons (11 literal no-ops remain, was 16). Every tab header still loads a stock "profile photo" from a design-tool URL. | seen, code |
| Low contrast (hint 1.3:1, white on blue 1.7:1) | **Not fixed.** A `hint` and an `onGradient` token were added but the theme and button ignore them. New: error banner text is 1.40:1. | computed |
| Font literals under 12 px (56) | **Partly.** 46 now. Bottom nav is still 10 px. | code |
| `Semantics` in 7 places | **Worse.** 3 now. | code |
| Weight never shown against the cut target | **Not fixed** (dashboard still sample data). | seen |
| `TextEditingController` created in `build` | **Not fixed** in nutrition and cardio (sample screens). | code |
| Account wall before value | **Unchanged** (by design for now). | seen |
| Pure dark theme only | **Unchanged** (decision in the design doc). | |

## 4. Screens that are still on sample data (listed, not judged as bugs)

Dashboard, Nutrition, Cardio, AI Reviews, plus onboarding (gender, age, height, weight), "primary focus" (app purpose) and goal details. The onboarding screens collect numbers and save none of them. Four of the five bottom tabs are in this group, and the first tab (Dashboard) is one of them. The consequence for a first-time user is in B2 and H16.

## 5. Contrast, measured (WCAG relative luminance; text needs 4.5:1, large text and UI parts 3:1)

| Pair | Ratio | Where | Verdict |
|---|---|---|---|
| onError `690005` on errorContainer `93000A` | **1.40** | Every error banner: sign-in, sign-up, routine save, set logging, finish, rating | **Fail.** Seen: the sign-in error is a red bar with no readable text. |
| White on primary `A7C8FF` (button gradient start) | **1.70** | "Get Started", "Sign In", "Sign Up", "Start workout", "Save Routine" | **Fail** |
| White on button gradient middle | about 2.3 | where the label sits | **Fail** |
| White on primaryContainer `3291FF` (gradient end) | 3.17 | same buttons, empty-state "Add New Routine", "Save & Begin Recovery" | Fail for 14 to 18 px text |
| Input hint `414753` (theme uses `outlineVariant`) on field `353534` | **1.32** | every text field, including email, routine name, notes | **Fail.** Seen: hints are close to invisible. |
| `outlineVariant` on background | 1.99 | RPE numerals, card borders, notes hint on the rating screen | Fail |
| Bottom nav unselected (`onSurfaceVariant` at 60%) | 4.20 | 10 px labels | Marginal fail |
| onSurface `E5E2E1` on `131313` | 14.4 | body | Pass |
| onSurfaceVariant `C0C6D5` on `131313` / card `2A2A2A` / field | 10.9 / 8.4 / 7.2 | secondary text | Pass |
| primary `A7C8FF` on `131313` | 10.9 | links, FINISH | Pass |
| onPrimary `003061` on `A7C8FF` | 7.7 | Log set, Finish | Pass |
| onGradient `131313` on `A7C8FF` / `3291FF` | 10.9 / 5.9 | **defined, unused** | Pass. This is the fix for the buttons. |
| `hint` `ADB5BD` on field `353534` | 5.9 | **defined, unused** | Pass. This is the fix for the hints. |
| error `FFB4AB` on `131313` / on `93000A` | 10.9 / 5.5 | error icon, list errors | Pass. This is the fix for the banners. |

Script: `C:\Users\MSI\AppData\Local\Temp\claude\s\370454337044\scratchpad\contrast.py` (the numbers above are reproducible from the hex values in `colors.dart`).

## 6. Findings, ranked by how much they hurt a first-time user

Size: S = under half a day, M = about a day or two, L = more than that.

### BLOCKER

**B1. "Start workout" does not start a workout. (seen, code)**
- Screen: Workouts, then routine preview sheet, then "Start workout" (and the "Resume workout" card).
- What the user experiences: the sheet closes, a black screen with a spinner appears, and it never finishes. No request is sent (the network log showed no `POST /api/workouts/start`). The loading screen has no close button, so the only way out is system back.
- Why: both buttons only `push('/active-workout')`. Nothing in `lib/` calls `ActiveWorkoutController.start(routine)`, and its `build()` waits on a future that never completes. The widget tests call `start()` directly, so they pass. Resuming after the app is killed cannot work for the same reason.
- Fix (S): on "Start workout" call `start(routine)` before navigating. For "Resume", fetch the active session and its routine. Add a Retry and a close button to the loading and error views. Add one test that taps the real button.
- Related (M): `start()` reuses any open session, even from another routine, and fetches "previous" for every exercise one after another, so a failure on one aborts the start. Ask "You have an unfinished Push day. Resume or discard?" and load history in parallel, treating a failure as "no history".

**B2. The first-run journey ends on someone else's numbers. (seen)**
- Screens: Sign up, Onboarding (step 1 of 3), Primary focus (step 2 of 4), Goal (step 3 of 4), Dashboard.
- What the user experiences: they type gender, age, height, weight and a target weight; none is saved. They land on a Dashboard that says "78.5 kg", "-1.2 kg from last week", "Great consistency! You're on track" and "88% daily score". Choosing "Tracking only" skips straight to it. The step counters disagree. The copy talks about "basal metabolic rate", "atelier plan" and "kinetic engine".
- Why it matters: a friend will believe the fake numbers, or learn that the app makes things up. It is the first impression.
- Fix: S now, L later. Now: after sign-up go to Workouts (the only real tab), skip the unwired screens, hide or label the four sample tabs "Coming soon", and remove the invented numbers from anything reachable. Later: wire onboarding to `/api/profiles` and show the plan, as the design doc says.

### HIGH

**H1. Every error message is unreadable. (seen, computed)**
- Screens: sign-in, sign-up, routine save, set logging, finish, rating.
- What the user experiences: a dark red bar with text that is 1.40:1 against it. Wrong password and "no connection" both look like an empty red bar.
- Fix (S): use `error` or `onSurface` text on the error container (5.5:1 or better), add `Semantics(liveRegion: true)`, and make one shared error banner (there are four hand-made copies).

**H2. The main button's label is hard to read. (seen, computed)**
- Screens: welcome "Get Started", sign-in, sign-up, "Start workout", "Save Routine".
- What the user experiences: white text on a light blue to blue gradient, 1.7:1 at the left end. The button also has no button role, and while loading it shows a bare spinner with no label for a screen reader.
- Fix (S): dark text (`onGradient`, 5.9 to 10.9:1) or a darker gradient; wrap in `Semantics(button: true)`; keep the label next to the spinner; give it a disabled look.

**H3. Input hints and notes fields are close to invisible. (seen, computed)**
- Screens: sign-in, sign-up, routine editor, goal target weight, rating notes.
- What the user experiences: empty fields with no visible example. The target-weight field on the goal screen shows just a dark box and "kg". The rating notes field has no border until tapped.
- Fix (S): point `inputDecorationTheme.hintStyle` at the existing `hint` token and give every field an enabled border or fill.

**H4. No timeouts, and raw technical text when the network fails. (seen, code)**
- Screens: all that call the backend.
- What the user experiences: offline sign-in shows "The connection errored: The XMLHttpRequest onError callback was called..." (on Android, a similar library message) in the unreadable banner. A weak connection means a spinner for as long as the operating system waits, often a minute or more. A 422 shows a raw list like `[{type: less_than_equal, loc: [body, ...`, and several screens print `ApiException(500): ...` or `Failed to finish: ...`.
- Fix (M): set connect and receive timeouts (about 10 s and 20 s) on the shared `Dio`; give `ApiException` a kind (offline, timeout, unauthorized, validation, server) and one plain-language message ("No connection. Check your internet and try again."); join the `msg` fields of a 422; use it on every screen.

**H5. Opening the app without signal signs you out. (seen)**
- Screen: app start.
- What the user experiences: a signed-in user opens the app in a gym basement. They see the welcome screen as if logged out, and the saved tokens are deleted, so they cannot get back in until they have a signal and a password. While the check runs, a returning user also sees the welcome screen flash before Workouts.
- Why: `restore()` clears the tokens on any error, including offline and 5xx.
- Fix (S): clear tokens only on a 401 or 403; otherwise keep them and show Workouts with a "can't reach the server" banner and Retry. Show a splash while the state is unknown.

**H6. An expired session hangs instead of saying "sign in again". (seen in the harness; deadlock cause is code-read)**
- Screens: any, after the access token expires and the refresh also fails.
- What the user experiences: with every request answering 401, the screen stayed on Workouts for more than 13 seconds with a blank calendar and no message, and no redirect to sign-in. Only one refresh request was sent.
- Why: the refresh and the retry run through the same queued interceptor that is waiting on them, a known deadlock. The refresh call also sends the stale token and a junk `_skipAuth` header.
- Fix (M): refresh with a separate `Dio`, honour a skip flag, and when refresh fails sign out with the message "Your session ended. Please sign in again."

**H7. Destructive actions are one tap, and the safe path can be cut off. (seen, code)**
- Screens: Resume card "Discard"; finish sheet "Discard workout"; routine exercise delete.
- What the user experiences: "Discard" sits inside the Resume card, at the thumb edge, and deletes the whole in-progress workout at once. In the finish sheet it is the third button; the "End Workout?" sheet at 200% text is not scrollable and "Discard" is pushed off screen. Neither discard handles a failure: a network error is unhandled and nothing is shown. "Finish" closes the sheet before the network call, with no progress indicator, so it can be tapped twice. The sheet says "1 sets logged".
- Fix (S/M): confirm discards ("Discard 4 logged sets? This can't be undone"), wrap in try and show the error, keep the sheet open with a spinner while finishing, make the sheet scrollable, fix the plural, add an undo snackbar for exercise delete.

**H8. Account creation edge cases are a dead end. (seen, code)**
- Screens: sign-up, confirm-email, sign-in.
- What the user experiences: if the project asks for email confirmation, they get a small note ("Check your email to confirm, then sign in.") on the same filled-in form. A proper "Confirm your email" screen exists but nothing opens it. There is no "Resend email" and no "Forgot password". The backend gives one generic failure for a weak password, an existing email or a bad email, so the user does not know what to fix. Fields have no autofill hints, no show-password button, the keyboard "Done" does nothing, and a password manager will not fill them. The "Sign Up" and "Sign In" footer links are about 22 dp tall, ignore the system font size, and have no button role.
- Fix (M): route to the confirm screen with the email; add Resend and Forgot password; basic client checks (email format, 8+ characters, passwords match) with plain messages; add `autofillHints`, `textInputAction`, `AutofillGroup` and a show/hide toggle in `KineticInput`; use real `TextButton`s for the footer links.

**H9. The routine editor loses and duplicates work, and cannot edit. (seen, code)**
- Screens: Routine editor.
- What the user experiences: "Save Routine" looks enabled when the form is empty, and tapping it does nothing, with the reason in small print below. After saving, the next "Add" opens the old routine's name and exercises, and a second Save creates a duplicate (the draft is a global provider that is never reset). Nothing opens a routine for editing, deleting or renaming; the `/routine/:id` route is unused. Sets, reps and weight accept 0, 25 sets or decimals, and the server's 422 appears as raw JSON. Each number field is about 66 by 38 dp with a 10 px label and no accessible name.
- Fix (M): reset or auto-dispose the draft; disable Save visibly with an inline reason; add validation and digit-only inputs (or reuse `NumberStepper`); add an Edit and Delete action on the routine sheet; confirm leaving with unsaved changes.

**H10. There is no sign-out, no settings and no way to delete an account. (code, seen)**
- Screens: all.
- What the user experiences: the gear icon on Workouts does nothing. A friend on a shared phone cannot sign out, and the next user inherits the previous user's routine draft and workout state. App stores require in-app account deletion before any public release.
- Fix (M): a small Profile screen with Sign out (clear locally first, reset all providers) and, before any public release, Delete account.

**H11. Bottom sheets and 200% text. (seen, code)**
- Screens: routine preview sheet, finish sheet, exercise picker, Workouts headers, recovery rows, rest bar, rating ladder.
- What the user experiences: at 200% text the welcome headline breaks mid-word ("Your jo / urney", seen). On the workout screen the weight and reps steppers fall below the fold, so each set needs a scroll before the pinned "Log set" (seen). The finish sheet clips its buttons (seen). With six or more exercises, or large text, the routine preview sheet is also not scrollable, so "Start workout" can be pushed off (code). `Row`s with no flexible child overflow at 200% on "My Routines" plus "Add", the calendar header, recovery rows (some at 100%) and the rest bar. Several headlines use `RichText`, which ignores the system font size entirely, and `FittedBox` shrinks the main numbers when text is made bigger.
- Fix (M): make sheets scrollable with a pinned primary button; use `Flexible` or `Wrap` for header rows; `Text.rich` instead of `RichText`; remove `FittedBox` shrinking; decide a text-scale policy and test at 360 px and 200% with a widget test.

**H12. Touch targets under 48 dp on the one-handed path. (code, seen)**

| Control | Size |
|---|---|
| Exercise number chips (active workout) | 40 by 40 |
| Rest "-15s" / "+15s" / skip | visible about 28 to 36 tall, hit areas overlap |
| Rating ladder columns | about 30 wide at 360 px, and "drag or tap" has no drag |
| Routine editor number fields | about 66 by 38 |
| Editor drag handle and delete | 24 and about 40 |
| "Sign In" / "Sign Up" footer links | about 22 tall |
| Recovery back button, tabs | 44, about 35 |
| Body-map hit areas on the Anatomy tab | 9 to 25 dp |
- Fix (M): 48 dp minimum everywhere; one drag-and-tap gesture over the whole rating ladder; keep the Breakdown tab as the default for recovery.

**H13. A screen reader will not cope. (code; not heard on a device)**
- What the user experiences: three `Semantics` widgets in the whole app. Text fields have a visible label that is not tied to the field, so TalkBack says "edit box" and the typed value. Icon buttons (back, close, gear, drag) have no tooltips. Done chips in the exercise strip have no names or "3 of 6". The stepper says "adjustable" but swipe up and down does nothing, and its children are read twice. Calendar dots, set dots, the body map and the RPE colours carry meaning only visually. Error banners are not announced.
- Fix (M): `labelText` on inputs, tooltips on icon buttons, `Semantics(value, onIncrease, onDecrease)` on steppers, `liveRegion` on banners, labels on strip chips and dots.

**H14. Logging a set on a bad connection fails badly. (code)**
- Screen: active workout.
- What the user experiences: when a log fails the screen rolls back to the old state, losing any weight or reps edits made meanwhile, with a raw 12 px "Logging error: ApiException(500)..." inside the scroll area and no Retry button. The disabled Log button is grey and its spinner is about 1.06:1, probably invisible (verify). The button stays blocked for the whole timeout (see H4). A retry reuses the same set id with new numbers, so the server may ignore the change. The design doc parked offline saving; until it is built, this needs honest messages and a Retry.
- Fix (M now, L later): friendly text, a Retry beside the button, a visible pending state, keep the user's edits; later a local queue.

**H15. The recovery screen can mislead a new user. (seen, code)**
- Screen: Muscle recovery.
- What the user experiences: with no workouts, all 16 groups show 100% "Fresh" and the page says "Target Chest and Back, all primed". The advice sentence for the selected muscle comes from a fixed list by muscle name, so "fully primed, high volume squatting recommended" can sit under a muscle at 10%. Latin subtitles ("Pectorals", "Triceps Brachii") and "System-wide recovery status" are jargon, and two names exist for the page ("Recovery estimate" and "Muscle Recovery State").
- Fix (S for the empty state, M for the advice): "No data yet. Finish a workout and rate it to see a rough estimate." Generate advice from the recovery bucket or drop it. Use one name.

**H16. Navigation mixes real and sample tabs. (seen)**
- Screens: bottom nav.
- What the user experiences: five tabs, the first is Dashboard with invented numbers, and four are sample screens. The real feature is the second tab. Nothing says which is which. After sign-in the app lands on Workouts, so tab one is not even "home".
- Fix (S): hide the unwired tabs behind "Coming soon" or remove them until they are real; start on the real tab.

**H17. System back does surprising things. (code)**
- What the user experiences: there is no `PopScope` anywhere. After sign-in, screens are swapped with `go()`, so Android back on the rating screen, sign-in, sign-up or any tab leaves the app. Back from the workout screen leaves the workout running with no warning. Back from the routine editor drops typed changes (accidentally the draft survives, see H9). Predictive back is not enabled in the Android manifest.
- Fix (M): `push` for drill-in screens, `PopScope` on the editor and workout, enable `android:enableOnBackInvokedCallback`.

### MEDIUM

- **M1. Workouts home puts the wrong thing first.** The page opens on a five-day calendar strip and a "Muscle Recovery State" card; the routines, the thing to tap, start about 60% down. A first-timer with no routines sees the strip and the card before the "No routines yet" prompt. Fix (S): routines first (or a "Start" action first), recovery and calendar below, a "Resume" card above all when there is one. (seen)
- **M2. Quiet failures on the Workouts home.** Offline, the calendar becomes an empty card and the Resume card disappears with no message (both errors are swallowed). Seen. Fix (S): a small "Couldn't load, Retry" row.
- **M3. Rating screen defaults to 7 ("Hard").** Pressing Save without touching the ladder records a 7. The words around it are jargon or internal: "RATE OF PERCEIVED EXERTION", "Today · Completion Flow", "FATIGUED MUSCLES IN PROGRAM", "Save & Begin Recovery", "Last-rep warrior", and level 9 says "Max Effort ... you left one in reserve", which contradicts itself. The big number box is 120 px wide for a 130 px digit, so "10" probably wraps (verify). The zero-sets branch has no Skip and an unreadable red "Discard". Seen. Fix (S): "How hard was that? 1 easy, 10 all out", no default, plain level names.
- **M4. Plurals and counts.** "1 sets", "1 sets logged". Seen. Fix (S).
- **M5. Rest timer.** Fixed at 60 s, shown as "57s" not "0:57", no sound, haptic only at zero while the app is in front, and no wake lock, so the screen sleeps between sets and the user must unlock to log. Fix (M).
- **M6. Exercise picker with the keyboard open** leaves about one row of results on a 640 dp phone; each keystroke fires a request and flashes the list. Creating a custom exercise forces a choice among 16 muscle names (rear delts, traps, obliques) with no help. A selected chip may be 1.3:1 (verify). Fix (M).
- **M7. Calendar strip.** Shows five days only, no month view or navigation, a 5 px dot as the only marker, 10 px weekday initials, fixed 64 dp height that overflows at 200%. Fix (M).
- **M8. Fonts are downloaded from Google at run time.** On a first launch with no signal, every screen paints in a fallback font and re-flows. Fraunces is used ad hoc on two screens. Fix (S/M): bundle the fonts and turn off runtime fetching.
- **M9. Fake identity on every tab.** A stock person photo loaded from a design-tool URL on all five headers, two with garbled URLs that always fall back. Fix (S): remove it, or show initials.
- **M10. Weight, reps and unit entry.** A comma decimal keyboard ("62,5") parses as nothing and the dialog closes silently; reps accept "8.5" and truncate; kg only. Fix (S).
- **M11. Stepper dialog and sheets leak controllers** (`TextEditingController` created per dialog, never disposed). Fix (S).

### POLISH

- P1. Welcome headline and copy: "ELITE PERFORMANCE", the gradient word, "break your plateaus". For a beginner, say in one line what the app does ("Track your workouts and see how well you recover").
- P2. Sign-up copy: "Define the Line", "aggressive, calculated caloric deficit". Read as unhealthy to a newcomer.
- P3. Bottom nav labels are 10 px and 4.2:1; a 20-sigma blur on scrolling content costs frames on cheap phones.
- P4. Terms and privacy links are absent from sign-up.
- P5. Naming drift: routine, program, plan; workout, session; Finish, End Workout, Finish workout; five spellings of "recovery". Pick one word each.
- P6. "Last time: 8 @ 62.5kg, 8 @ 62.5kg, 8 @ 62.5kg" is one long line in a 12 px pill. Collapse to "Last time: 3 x 8 at 62.5 kg".
- P7. The set dots have no text ("Set 2 of 4"); the Log button never names the exercise.
- P8. A small success moment is missing on the rating screen (volume, streak, "nice work"). The numbers are real, so a plain line is enough.
- P9. Leftover tablet and desktop branches (`maxWidth` constants, a Linux and Windows runner) and an unreachable second copy of the confirm-email screen, a global `appRouter`, a `/welcome` duplicate route.
- P10. Launcher label is lowercase "cutroute". Release builds without `--dart-define=API_BASE_URL` point at the emulator address and plain HTTP, which Android blocks.

## 7. Journeys at a glance

| Journey | Result |
|---|---|
| Install, first launch, signed out | Welcome works. Text is fine at 100%, breaks mid-word at 200%. Main button low contrast. |
| Sign up | Works against the fake backend. Errors unreadable. No autofill or show-password. Email-confirmation path is weak (H8). |
| Onboarding | Collects data it does not save, step counts disagree, ends on a fake dashboard (B2). |
| Empty Workouts home | A clear "No routines yet. Build your first program to start tracking." with one big button. Good. But calendar and recovery come first (M1). |
| Build a routine | Search and pick an exercise works. Save looks active when it is not, stale draft, cannot edit later (H9). |
| Start, log, rest | **Cannot start (B1).** The screen itself, once started, is the best in the app: big steppers, Log set 56 dp at the thumb, rest bar, last-time hints. At 200% the steppers fall below the fold. |
| Finish and rate | Confirm sheet is right in spirit but one-tap discard and clips at 200% (H7). Rating screen is memorable but its words and targets need work (M3, H12). |
| Recovery | Honest label "Recovery estimate" in the title. Misleading with no data and with static advice (H15). |
| Calendar | Works, small, no history (M7). |
| Offline at launch | Signs you out (H5). |
| Offline mid-session | Spinners without end, raw text, blank cards (H4, M2). |
| Session expired | Silent hang (H6). |
| Sign out | Does not exist (H10). |

## 8. Platform feel

Android: no back handling and no predictive back (H17); no autofill, no password toggle, keyboard Done does not submit (H8); no wake lock during a workout (M5); haptic only at rest end, none when a set is logged; edge-to-edge system-bar contrast relies on defaults (verify on Android 15); a 20-sigma blur in the nav bar is expensive on low-end devices.

iOS (note only, not tested): after `go()` the stack is one page, so swipe-back has nothing to go back to; the active-workout loading screen has no back button, so on iOS the edge swipe is the only way out; the Material look is acceptable, but a password manager and Sign in with Apple expectations apply once iOS ships. Plan 2 should not rely on Android back for any flow.

## 9. The ten changes I would make first

All are inside the screens that already exist. Together they are about 4 to 6 days of work.

1. **Wire "Start workout" and "Resume workout" (B1).** Add a test that taps the real button. (S)
2. **Make errors readable and human (H1, H4).** Shared error banner with readable colours and a live region; timeouts; one plain-language message map; no raw exception text anywhere. (M)
3. **Fix button and hint contrast in the theme (H2, H3).** Dark label on the gradient, theme hint colour, visible field borders. Two small edits that lift every screen. (S)
4. **Stop signing people out when the network is bad, and fix the expired-session hang (H5, H6).** Clear tokens only on 401; separate refresh client; "Your session ended" message; splash while checking. (M)
5. **Make the first run honest (B2, H16).** Go to Workouts after sign-up; skip or remove the unwired onboarding; hide sample tabs or label them; no invented numbers on any reachable screen. (S)
6. **Confirm the discards and keep Finish safe (H7).** Confirm dialogs, error handling, progress while finishing, scrollable sheet, "1 set". (S/M)
7. **Fix the routine editor (H9).** Reset the draft, visibly disabled Save, validation, and Edit and Delete for a routine. (M)
8. **48 dp targets on the one-hand path and labels for screen readers (H12, H13).** Exercise chips, rest buttons, rating ladder, footer links; tooltips, field labels, stepper semantics. (M)
9. **Text scale pass at 360 px and 200% (H11).** Scrollable sheets, flexible header rows, `Text.rich`, no `FittedBox` shrink; add widget tests that fail on overflow at 200%. (M)
10. **Add a Profile screen with Sign out (H10)** and the sign-up basics (H8): confirm-email route, Forgot password, autofill, show-password. (M)

## 10. What I would leave alone

- The one-set-in-focus logging layout, the 48 dp steppers, the 56 dp "Log set" at the bottom, the docked rest bar and the "Last time" hint. This is the best-designed screen and matches decision D1.
- The routine empty state ("No routines yet. Build your first program to start tracking.") and the "Try again" on the routine list and exercise picker.
- Idempotent set logging with a client id, so a retry does not double-log.
- The dark tonal palette and the blue, sage and coral category colours (once the text on them is fixed).
- The RPE ladder idea and its plain-language descriptions (fix the targets and defaults, not the concept).
- Recovery wording "Recovery estimate" and the Breakdown view with text status chips (status is not colour-only there).
- The confirm-before-finish sheet structure (Finish, Keep going, Discard), once Discard is made safe.
- The sample-data screens themselves. They are for later plans; do not polish them now.

## 11. Questions for the owner

1. Do you want the four sample tabs hidden until each is rebuilt, or kept visible with a "Coming soon" label? (Affects H16, B2.)
2. Is a sign-out and delete-account screen part of the next plan, or later? (H10.)
3. Can the target audience be said in one sentence? ("Beginners cutting weight", "lifters who already train") It decides the welcome copy and whether RPE and muscle names need explaining. (P1, M3, H15.)
4. When a phone is plugged in, should the first real-device pass be B1 and the one-handed loop, or the whole first-run journey?
