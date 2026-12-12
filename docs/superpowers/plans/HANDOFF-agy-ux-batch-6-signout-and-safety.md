# Batch 6: sign-out, safe discards, sign-up basics (review findings H10, H7, H8)

Read `HANDOFF-agy-ux-fixes.md` first. Commit message: `feat: profile screen with sign-out, confirmed discards, sign-up basics`

## The problem

- **H10 no sign-out.** The gear icon on the Workouts header does nothing. A friend on a shared phone cannot sign out, and the next user inherits the previous user's routine draft and workout state (those providers are never reset). Sign-out awaits a network call with no timeout before it clears state.
- **H7 one-tap destructive actions.** "Discard" inside the Resume card deletes the whole in-progress workout at once. In the finish sheet "Discard workout" is the third button, also one tap. Neither handles a network failure (unhandled exception, nothing shown). "Finish" closes the sheet before the network call, with no progress indicator, so it can be tapped twice. The sheet says "1 sets logged". Deleting an exercise from a routine is one tap with no undo.
- **H8 sign-up dead ends.** If the project requires email confirmation the user gets a small note on the same filled-in form; a "Confirm your email" screen exists (`screens/confirm_email_screen.dart`, route `/confirm-email`) but nothing opens it. No "Resend email", no "Forgot password". The backend returns one generic failure for weak password, existing email or bad email. Fields have no autofill hints, no show-password toggle, the keyboard "Done" does nothing.

## Acceptance

### A. Profile screen and sign-out (H10)
1. New route `/profile` and screen `ProfileScreen` (plain, dark theme, same app bar style as the other real screens): shows the signed-in email (from `GET /api/profiles/me`, through the existing profile repository or a small provider; if it fails show nothing rather than an error), and a "Sign out" button (48 dp). Do not add account deletion or any contact details: list "account deletion needed before a public release" under "Noticed, not fixed".
2. Wire the gear icon on the Workouts header to open it (tooltip "Profile and settings").
3. Sign-out flow (no confirmation dialog: signing out is reversible): clear tokens and state locally FIRST (state goes to `signedOut`, router redirects to welcome), then call the server sign-out fire-and-forget with the normal timeouts (failures only logged). Invalidate/reset every user-scoped provider: routine list, routine editor draft, active workout controller, active-workout-session provider, calendar and recovery providers, profile data (find them: grep `NotifierProvider`, `AsyncNotifierProvider`, `FutureProvider` in `lib/`). Simplest robust approach: key the app's provider scope by the signed-in user (rebuild `ProviderScope` or call `ref.invalidate` for each).
4. Tests (fail on old code): tap the gear on the real Workouts screen opens the profile screen; tapping "Sign out" results in `AuthState.signedOut` and the welcome screen even when the server call hangs or fails; after signing out and signing in as another user, the routine editor draft is empty, the active workout controller is idle and the resume card is not shown (use two fake users).

### B. Safe discards (H7)
5. A reusable `confirmDestructive(context, {title, message, confirmLabel})` dialog (buttons 48 dp; the destructive button visually distinct and labelled with the action; Cancel is the default focus). Use it for: Resume card "Discard" ("Discard this workout? You have logged N sets. This can't be undone."), the finish sheet's "Discard workout", and the zero-sets discard on the rating screen if it is also one tap.
6. The Resume card's "Discard" must not sit in the thumb edge of the tappable card: move it into a clearly separate row or a small overflow button, keep 48 dp, so tapping the card never discards.
7. Every discard handles failure: show the shared `ErrorBanner`/snackbar with the plain message (batch 3) and keep the workout; on success clear the card.
8. Finish: keep the sheet open with a spinner on the Finish button while the request runs (button disabled, so no double finish); on failure show the plain error inside the sheet with "Try again"; only close on success. Make the sheet scrollable if it is not yet (batch 5 may have done it; do not duplicate). Fix plurals everywhere: "1 set", "N sets" (grep `sets logged`, `sets` in the finish sheet, preview sheet, rating screen), via one helper `pluralize(count, 'set')` with a unit test.
9. Exercise delete in the routine editor: remove immediately but show a snackbar "Removed <name>" with an Undo action that restores it in the same position (test it).
10. Tests for each (fail on old code): discard needs the second tap and Cancel keeps the workout; a failing discard shows the message and keeps the card; finish disables the button during the request and a second tap sends one request; "1 set logged".

### C. Sign-up basics (H8)
11. After a sign-up that returns "confirmation required" (the existing `ConfirmationRequired` result), navigate to `/confirm-email` passing the email (use `extra` or a query parameter; the screen shows the address, a "Resend email" button, and "Back to sign in"). The backend has no resend endpoint in the app today: check `backend/routers/auth.py`. If a resend endpoint exists, call it; if not, do NOT invent one: show "Resend email" only if you can call an existing endpoint; otherwise leave it out and list it under "Noticed, not fixed" (a backend change needs the director's approval).
12. Forgot password: same rule: only wire it if the backend already has a reset endpoint. Otherwise list under "Noticed, not fixed".
13. Client checks before the request on sign-up (plain messages shown inline under the field, not only after the server answers): email contains one `@` and a dot after it ("Enter a valid email address"), password at least 8 characters ("Use at least 8 characters"), confirm matches ("Passwords don't match"). On sign-in only: non-empty email and password. The submit button must not fire a request while checks fail.
14. `KineticInput`: add `autofillHints` (username/email, password/newPassword), `textInputAction` (next on email, done on last field), `onSubmitted` triggering the form's submit, wrap each form in `AutofillGroup`, `keyboardType` for email, and a show/hide password toggle (48 dp, tooltip "Show password"/"Hide password", changes `obscureText`).
15. Tests: each client check blocks the request and shows its message; the toggle changes `obscureText`; pressing keyboard Done on the last field submits once; the confirm-email screen opens after a `ConfirmationRequired` result and shows the email.

## Out of scope
Account deletion, social sign-in, any backend change. Policy/terms links (polish).

## Done when
`flutter analyze` 0 issues, `flutter test` green, one commit with the message above. If part C had to be reduced because the backend lacks an endpoint, say exactly which and why in your final message.
