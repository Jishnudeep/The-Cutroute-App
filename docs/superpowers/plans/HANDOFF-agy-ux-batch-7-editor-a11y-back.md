# Batch 7: routine editor, screen-reader labels, honest recovery, back button (review findings H9, H13, H15, H17)

Read `HANDOFF-agy-ux-fixes.md` first (the rules apply to whoever codes). Commit message: `fix: routine editor draft and validation, screen-reader labels, honest recovery empty state, back handling`

Earlier batches already added: shared `ErrorBanner`, `userMessageFor`, 48 dp targets (batch 5), disabled Save reason text (batch 4), profile/sign-out and confirmed discards (batch 6, if committed). Reuse them.

## Acceptance

### A. Routine editor (H9)
1. The draft is a global provider that is never reset: after saving, the next "Add" opens the old routine's name and exercises and a second Save creates a duplicate. Reset (or auto-dispose) the draft on a successful save, on leaving the editor, and on sign-out. Test through the real editor: save, open "new routine" again, the name and list are empty; Save twice quickly creates one routine (button disabled while saving).
2. Editing: tapping a routine's preview sheet gets "Edit" and "Delete routine" actions (48 dp). Edit opens `/routine/:id` loaded with that routine (name, notes, exercises, targets) and Save updates it with the existing update endpoint (check `backend/routers/routines.py` and `routine_repository.dart`; if no update/delete endpoint exists in the repository, add the repository method only if the endpoint exists on the backend; otherwise STOP and report, no backend change). Delete asks for confirmation ("Delete <name>? Past workouts keep their history.", use the shared confirm dialog from batch 6 if present) and shows an error on failure. Tests for edit-save, delete-confirm, delete-cancel.
3. Validation: sets 1 to 20 and reps 0 to 100 (read the real limits in `backend/schemas/routines.py` and `common.py`; use those), weight non-negative with one comma or dot decimal accepted ("62,5" parses as 62.5), reps digits only. Out-of-range input shows an inline plain message and keeps Save disabled. A server 422 must never show raw JSON (batch 3 maps it; verify through a test).
4. Leaving the editor with unsaved changes asks "Discard changes?" (system back and the close button). Use `PopScope`. Test: type a name, press back, dialog appears, Keep editing stays, Discard leaves; no dialog when nothing changed.

### B. Screen readers (H13) (not heard on a device: say so)
5. Every text field has a `labelText` (or `Semantics(label:)`) tied to the field, not only a visible Text above it: sign-in, sign-up (all four), routine name, notes, exercise search, number fields, weight/reps stepper dialog, rating notes.
6. Every `IconButton` in the real screens has a `tooltip` (back, close, gear/profile, drag handle, delete, overview, finish). Test: walk the widget tree of each real screen and assert no `IconButton` has a null tooltip (list the exceptions you cannot fix).
7. `NumberStepper`: expose `Semantics(value: '62.5 kilograms', increasedValue, decreasedValue, onIncrease, onDecrease)` so swipe up/down changes it; the +/- buttons are excluded from the semantics tree to avoid reading twice. Test with `SemanticsTester`/`tester.getSemantics`.
8. Exercise strip chips: semantics label "Exercise 3 of 6: Bench press, 2 of 3 sets done" with selected state. Set dots: a single label "Set 2 of 4". Calendar day: label "Tuesday 9 December, workout done" / "no workout". The RPE levels already have semantics: keep them. Recovery body-map colours: each region has a text label via semantics.
9. Error banners already announce (live region). Check the sign-in field errors and snackbars do too (`SnackBar` does by default).
10. A test file `test/a11y/semantics_test.dart` covering 5 to 8 with real screens.

### C. Honest recovery (H15)
11. With no logged workouts (backend returns all 16 groups at 100%), the recovery screen must not say "Target Chest and Back, all primed" or recommend training. Show "No data yet. Finish a workout and rate it to see a rough estimate." in place of the advice, and show the groups as "No data yet" rather than "Fresh 100%" until at least one completed workout exists (use what the endpoint returns: check `backend/routers/workouts.py` recovery for a way to tell untrained from recovered; if the response cannot tell them apart, STOP and report instead of guessing, no backend change).
12. The advice sentence for the selected muscle currently comes from a fixed list by muscle name; derive it from the recovery percentage bucket (below 40%: "Still recovering. Give it more rest."; 40 to 80: "Mostly recovered."; above 80: "Ready to train."), same text for every muscle. Use one page name ("Recovery estimate") everywhere. Replace Latin subtitles ("Pectorals", "Triceps Brachii") with plain names or drop them. Tests for each bucket and for the empty state.

### D. Back button (H17)
13. Screens reached after sign-in are swapped with `go()`, so Android back on the rating screen, sign-in, sign-up or any tab leaves the app. Use `push` for drill-in screens (routine editor, active workout, rating, recovery, profile) so back returns to the previous one; tab roots exit the app on back (expected). `PopScope` on the active workout: back asks "Leave this workout? It stays open and you can resume it from Workouts." with "Stay" and "Leave" (the workout is NOT discarded); on the rating screen back goes to Workouts. Enable predictive back: `android:enableOnBackInvokedCallback="true"` in `cutroute-ui/android/app/src/main/AndroidManifest.xml` `<application>` (a manifest change only, no new dependency).
14. Tests with `GoRouter`: from Workouts push the editor, back returns to Workouts; on the active workout system back shows the dialog, Stay keeps it, Leave returns to Workouts and the Resume card is there; rating back goes to Workouts.

## Out of scope
Rest timer sound/wake lock (M5), picker polish (M6), calendar month view (M7), fonts (M8), avatars (M9), account deletion.

## Done when
`flutter analyze` 0 issues, `flutter test` green, one commit with the message above, progress row. List anything you had to stop on.
