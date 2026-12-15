# Batch 5: the AI Reviews tab

Read `HANDOFF-agy-fixes-and-reviews.md` first, then `HANDOFF-agy-fr-batch-4-reviews-backend.md` for the server contract (it is built). Commit message: `feat: AI Reviews tab`

Replace `ComingSoonScreen` on `/ai-reviews` with a real screen. Delete the old sample in `lib/screens/ai_reviews_hub_screen.dart` and write the new one in its place. Delete `ComingSoonScreen`, its test, `MockData`, and the model classes in `lib/core/models/models.dart` that nothing uses any more (check with a search; the tab bar checks in `coming_soon_screen_test.dart` that still matter move to another test).

## Code

1. `lib/features/reviews/`: models (`ReviewType`, `Review`), repository (`list(days: 7)`, `create(type, date, redo)`), logic (titles, day labels, splitting the text into blocks), providers (`reviewsControllerProvider`, following `CardioController`: load on tab entry, at midnight and on resume, drop late answers for another person, `_active` guard; added to `user_state_reset.dart`).
2. The app sends the phone's day (`formatWireDate`). `create` waits up to 25 seconds in the app.

## Tab screen (title "AI Reviews", tab index 4)

3. Intro: "Get a short written review of what you logged." Three rows, each at least 56 dp, with a title and one line under it:
   - "Review today's workout" / "Looks at the sets you logged and how hard it felt."
   - "Review today's meals" / "Looks at what you ate and your daily targets."
   - "Review this week" / "Looks at the last 7 days."
   When today's review of that type is already in the list, the line says "Ready. Tap to read it." and tapping opens it without a request.
4. Under the rows, always: "Reviews are written by AI (Google's Gemini) from what you logged. They can be wrong."
5. **One-time notice before the first request**, the same way as the photo notice (remember it with the same storage approach, under its own key, forget it on sign-out and session expiry; generalise `PhotoConsentStore` rather than copying it). Title "Your log is sent to Google". Text: "To write a review, CutRoute sends what you logged for that day or week (workouts, meals, cardio, steps, weight, your goal and daily targets) to Google's Gemini service. Google may keep it, use it to improve its products, and have people review it. Your private workout notes are never sent." Buttons "Not now" and "Continue".
6. While a review is being written: that row shows a spinner and "Writing your review. This can take up to 20 seconds.", all three rows are off. When it is done, open it. If the person has moved to another tab or screen meanwhile, do not pull them back; it is in the list when they return.
7. "Last 7 days": past reviews, newest first, each row with the title ("Workout review", "Meal review", "Weekly review"), the day ("Today", "Yesterday", "Friday 11 December"; weekly: "7 days to Friday 11 December"), and the start of the text in two lines at most. Tap opens it.
8. New person, empty list: "No reviews yet. Log a workout or a meal first, then ask for a review here." with "Go to Workouts" and "Go to Nutrition". Show it only after a successful load.
9. Failures. A 422 (too little data) is not an error: show the server's message in a plain notice by the rows, without "Try again", and clear it on the next tap or tab entry. 429: server's message, without "Try again". 503: "Reviews aren't available right now. Please try again later." with Try again (`userMessageFor` hides 5xx text, see `estimateErrorMessage`). Offline and timeout: the usual words with Try again; after a timeout reload the list as well, because the server may have finished. A failed list load: `ErrorBanner` with Try again, and the three rows keep working. A failed refresh keeps the old list.

## Review screen (`/ai-reviews/review`, opened with the review; without one it goes to `/ai-reviews`)

10. Title and day as in the list, a label "Written by AI" (text with an icon, not colour alone), the text with "What went well" and "Try next" as headings for screen readers too and the items as a list, then "This review can be wrong. It is not medical advice."
11. "Redo" button: asks "Write this review again?" with "The new review replaces this one." (Cancel / Redo; reuse the confirm dialog, with the button text as a parameter if needed). While it runs: spinner, button off. Success replaces the text here and in the list. Failure keeps the old text and shows the message as in item 9. Back works at any time; a late answer still updates the list and touches nothing else.
12. Never show an exact time the server did not give. Under the label: "Written today" or "Written yesterday" or the day, from `updated_at` in the phone's timezone.

## Look

Primary blue family (the tab has no own colour), `KineticCard`, no glow, no gradient text, no side stripes, no all-caps labels, no score rings, no remote images, no "Intelligence", "insights" or "coach". Follow the Cardio and Nutrition tabs for spacing, app bar and pull to refresh.

## Tests

Through the real router and screens with `FakeBackend` (teach it `/api/reviews`: list, create, redo, 422, 429, 503, held open, timeout): first use with the notice, "Not now" sends nothing, the second time no notice, sign-out brings it back; each type sends the right type and day; an existing review opens without a request; double tap sends one request; empty state for a new person and its buttons; every failure in item 9; redo confirm, replace, failure keeps the text, leaving while it runs; leaving the tab while writing; midnight; two people with a held request. Unit tests for the logic. Layout at 360x640 and 1.0, 1.3, 2.0 for both screens and the notice, with a long review. Semantics (row names, headings, live regions) and contrast.
