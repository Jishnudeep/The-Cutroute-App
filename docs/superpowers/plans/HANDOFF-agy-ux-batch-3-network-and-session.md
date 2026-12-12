# Batch 3: bad network, readable errors, expired sessions (review findings H1, H4, H5, H6, H14)

Read `HANDOFF-agy-ux-fixes.md` first. Commit message: `fix: readable plain-language errors, request timeouts and safe session expiry`

## The problem (what a user sees today)

- Every error banner is dark red text on dark red (contrast 1.40:1): `onError 690005` on `errorContainer 93000A`. Wrong password and "no connection" both look like an empty red bar. There are four hand-made copies of the banner (sign-in, sign-up, routine editor, active workout; grep `errorContainer` in `cutroute-ui/lib`).
- `Dio` has no timeouts (`core/api/api_client.dart`, `apiClientProvider`), so a weak connection means a spinner for a minute or more.
- Connection failures show library text ("The connection errored: ... This indicates an error which most likely cannot be solved by the library"), labelled status 500. A 422 shows a raw list `[{type: less_than_equal, loc: [...` and several screens print `ApiException(500): ...`, `Failed to finish: ...`, `Logging error: ...`, `Failed to load workout: ...`.
- `AuthRepository.restore()` clears the saved tokens on ANY error, including offline and 5xx. Opening the app in a gym basement signs the user out and deletes the login. While the check runs, a returning user also sees the welcome screen flash.
- Expired session: the refresh call and the retry run through the same `QueuedInterceptorsWrapper` that is waiting on them (a known deadlock), so with a dead refresh token the screen hangs. The refresh call also sends the stale Bearer token and a junk `_skipAuth` header that nothing reads.
- Logging a set on a bad connection: the screen shows `Logging error: ApiException(500)...` in 12 px inside the scroll area, has no Retry, and rolls back the user's weight/reps edits.

## Acceptance

### A. One place for error wording
1. Give `ApiException` a `kind` (`offline`, `timeout`, `unauthorized`, `validation`, `server`, `unknown`) and a `userMessage` getter. Suggested copy (keep it plain; you may tighten it):
   - offline: "No connection. Check your internet and try again."
   - timeout: "That took too long. Check your connection and try again."
   - unauthorized (401 after refresh failed): "Your session ended. Please sign in again."
   - validation (422/400): the server's `msg` values joined with ". " (parse FastAPI's `detail` list; a plain string `detail` is used as is). Never show the raw list.
   - server (5xx): "Something went wrong on our side. Please try again in a moment."
   - unknown: "Something went wrong. Please try again."
   Real 4xx messages that the backend already words for users (for example the sign-in 401 "Invalid credentials" and conflicts such as 409) must stay specific where the screens already depend on them: keep the existing sign-in and sign-up behaviour and tests passing, only the transport-level cases change.
2. Build the exception in ONE place (`ApiClient`), mapping `DioExceptionType.connectionError`, `connectionTimeout`, `sendTimeout`, `receiveTimeout` and a missing response. Table-driven unit tests for each kind (test file `test/core/api/api_exception_test.dart`).
3. Remove raw exception text from every screen: `grep -rn "\$e\b\|\$err\|toString()\|ApiException(" cutroute-ui/lib/screens cutroute-ui/lib/features` and replace each place that reaches the user with `userMessage` (add a helper `String userMessageFor(Object error)` that returns `userMessage` for `ApiException` and the "unknown" text otherwise). Keep `debugPrint`/logging of the real error. Add a widget or unit test per screen group showing an offline failure renders the plain message and not the library text (sign-in, sign-up, routine list, routine editor, exercise picker, active workout load, log set, finish, rating). A test helper that makes the fake repository throw `ApiException.offline()` is fine.

### B. One readable error banner
4. Add `core/widgets/error_banner.dart` (`ErrorBanner(message, {onRetry})`) and use it everywhere the four hand-made banners were. Requirements: text and icon colour at least 4.5:1 against the banner background (use `AppColors.error` `FFB4AB` on a dark surface, or `onSurface` on `errorContainer`; check the pair), `Semantics(liveRegion: true)` so a screen reader announces it, optional "Try again" button 48 dp, body text at least 14 px that follows the system text size.
5. A test that computes the WCAG contrast ratio of the banner's text colour against its actual background colour from the widget tree and asserts >= 4.5 (write a small `contrastRatio(Color, Color)` helper in `test/test_utils/` and reuse it in batch 4). It must fail on the old pair.

### C. Timeouts
6. In `apiClientProvider` set `connectTimeout: 10s`, `sendTimeout: 20s`, `receiveTimeout: 20s` on `BaseOptions`. Test through a Dio with a fake `HttpClientAdapter` that never answers (use `fakeAsync` or a short injected timeout) and assert the call fails with `ApiException.kind == timeout` within the limit, not never. Expose the timeout durations as constants so the test can build a client with short ones.

### D. Opening the app offline must not sign the user out
7. `AuthRepository.restore()`: clear tokens only on a 401 or 403 from the server (after the refresh attempt has failed). On offline, timeout or 5xx, keep the tokens and report "signed in, server not reachable" so the user lands on Workouts (the router already sends signed-in users there) and the screens show their own retry state. Model it simply, for example `restore()` returns an enum `{signedIn, signedOut, unreachable}` and the controller treats `unreachable` as `signedIn`. Tests: offline keeps the tokens in the store and the state is signedIn; 401/403 clears them and state is signedOut; 5xx keeps them.
8. While the auth state is `unknown` show a simple splash (app name or logo, spinner), not the welcome screen. Test: with a `restore()` that has not completed, the welcome screen's "Get Started" button is not on screen.
9. The Workouts home must show something when it is offline instead of an empty card: in the routine list error state use the shared banner text (already has Try again; only the wording changes). The calendar and Resume card swallow errors silently (review M2): add a small "Couldn't load. Try again" row for each only if it is a few lines; otherwise list it under "Noticed, not fixed".

### E. Expired session
10. In `core/api/api_client.dart`: refresh with a separate bare `Dio` (same baseUrl and timeouts, no auth interceptor) so it cannot deadlock behind the queue; do not send the stale Authorization header or `_skipAuth`; give the refresh and the retry a bound so a dead refresh token ends in sign-out, not a hang. Keep the existing concurrency de-duplication (several 401s at once cause one refresh) and its tests.
11. When the refresh fails with 401/403 (or the stored refresh token is gone): clear tokens, move to `signedOut`, and show the message "Your session ended. Please sign in again." on the sign-in screen (for example a `sessionExpiredMessage` held by `AuthController`, shown once in an `ErrorBanner`/info banner on `/signin` and cleared on the next sign-in attempt). A refresh that fails only because of the network (offline, timeout, 5xx) must NOT sign the user out: the original request fails with the offline/timeout message and the tokens stay.
12. Test (the review saw this hang for more than 13 s): a fake adapter answers every request with 401, including `/api/auth/refresh`. A call to any endpoint must complete (with `unauthorized`) well within a few seconds of fake time, the token store must be empty, `AuthController` must be `signedOut`, and the message above must be visible on the sign-in screen. Also test: 401 on the first call, refresh succeeds, retry succeeds; and: refresh times out, user stays signed in.

### F. Logging a set on a bad connection (H14, messaging part only)
13. In `ActiveWorkoutScreen`/controller: a failed `logSet` shows the shared `ErrorBanner` with the plain message and a "Try again" button (48 dp) next to or directly above the Log set button, outside the scroll area. The weight and reps the user had typed stay as they were (no rollback of the steppers); retrying sends the same set client id with the same numbers; the set dots show the set as not logged. Tests: a failing then succeeding `logSet` through the real Log set button keeps the stepper values and the retry logs once.

## Out of scope
Contrast of buttons and hints, sign-out UI, text scale (batch 4+). Offline queueing of sets (parked in the design doc). The 422 client-side validation in the routine editor (later batch), except that the message must no longer be raw.

## Done when
`flutter analyze` 0 issues, `flutter test` green, one commit with the message above, a progress row naming each of H1, H4, H5, H6, H14 and what test covers it.
