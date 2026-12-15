# Batch 3 review: fix these before batch 4

Read `HANDOFF-agy-nutrition-cardio.md` first. The director read the whole batch 3 diff. Endpoint, limiter, output checks and logging are good; mutations of metadata stripping, the total bound, the day rollover and `store` all turned a test red. Fix the points below, each with a test that fails before the fix. Commit message: `fix: batch 3 review fixes`

## Must fix

1. **The picker can delete the user's own photo.** `DeviceMealImagePicker` deletes `file.path` after reading on every platform except web. On Android and iOS that path is a temporary copy. On Windows, macOS and Linux (the repo has those runners) `image_picker` returns the path of the **original file the user chose**, so we would delete their photo. Delete only on Android and iOS. Make the rule a small pure function (`shouldDeletePickedCopy(TargetPlatform platform, {required bool isWeb})`) tested for all six platforms, use it in `pick`, and test `pick` itself with a fake `ImagePickerPlatform`/`ImagePicker`: on Windows the file is still there afterwards, on Android it is gone.

2. **An estimate that lands while the meal is saving closes the wrong thing.** Start an estimate, type the numbers, press Save: the estimate answers while the save is running, the form changes after it was sent and the "Replace your numbers" dialog opens, and then the save's `context.pop()` closes the dialog instead of the form. When Save passes validation, cancel the running estimate (same path as Cancel), and disable the three estimate buttons while saving. Test with both answers controlled: no dialog, form closed, the saved values are the typed ones.

3. **A second photo is sent with the first photo's name.** After a photo fills the empty name with "Rice, Dal", taking another photo sends "Rice, Dal" as the description of the new photo, so the new estimate is pushed towards the old meal, and the old name stays. Remember the name the estimate itself filled in. While the name still equals it: do not send it with a new **photo**, and let the new estimate replace it. A name the user typed or edited is still sent and never replaced. Test both.

4. **Double tap on "Take a photo".** `_isEstimating` is only true once the upload starts, so a second tap during the consent check, the notice or the picker opens a second notice or a second picker (the plugin then throws `already_active` and we show "Couldn't open that photo"). One guard from the first tap until the flow ends on every path (Not now, picker cancelled, error). Test: two taps, one notice, one `pick`.

5. **The estimate card stays after the numbers came from somewhere else.** Clear the name after an estimate, tap a recent meal: `source` becomes repeat but the "Estimate" card still describes the old dishes. `_applyRecent` clears the applied estimate, its error and any running estimate.

6. **The server reads a body of any size into memory.** `/api/meals/estimate` calls `request.json()` before any size check. Add a limit a little above the largest valid request (2,000,000 base64 characters plus the text, so about 2,100,000 bytes): refuse on `Content-Length` before reading, and also count while reading `request.stream()` because the header can be missing. Answer 413 with "That photo is too large. Try another one." Test both ways, and that the provider is not called and no quota is used. The app already shows the server's message for a 4xx; check that 413 does.

7. **Metadata stripping blocks the event loop.** The JPEG scan walks pixel data byte by byte in Python. Find the next `0xFF` with `bytes.find` and copy slices, and run the decode-and-strip step with `asyncio.to_thread`. The existing strip tests must pass unchanged.

8. `max_output_tokens` is 2048 and thinking tokens count against it, so a plate with many dishes can come back cut off and look like an outage. Use 4096.

9. **Test gap.** Removing `seq != _estimateSeq` from the success path of `_runEstimate` leaves all tests green, because the fake always honours the cancel token. Add a case where the repository ignores the token and answers successfully after Cancel (and after a second estimate was started): nothing in the form changes.

## Carry into batch 4

Batch 2 and 3 needed these fixes afterwards; build the Cardio tab with them from the start:
- Reload on tab entry and when the day changes at midnight or on resume; an answer for another day or user is dropped.
- Nothing uses `ref` or `context` after dispose; capture what a late answer needs before the `await`.
- A pop after saving must close the thing that was saved: the steps sheet cannot be dismissed while saving, and if it is gone by then nothing else is popped.
- Refresh the list after a failed create too, because the server may have saved it.
- Move focus to the first invalid field on Save.
- A failed refresh that keeps old data shows the error with Try again.
