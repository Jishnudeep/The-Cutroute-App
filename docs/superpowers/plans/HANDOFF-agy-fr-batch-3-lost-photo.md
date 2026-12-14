# Batch 3: do not lose the photo when Android closes the app

Read `HANDOFF-agy-fixes-and-reviews.md` first. Commit message: `fix: bring back a meal photo when Android closed the app during the camera`

Android may kill CutRoute while the camera or the gallery is open. The person takes the picture, the app starts from scratch on Workouts, and the photo and everything typed in the meal form are gone. `image_picker` keeps the result: `ImagePicker().retrieveLostData()` returns it once after the restart (Android only; other platforms throw).

1. **Remember the form before opening the picker.** Just before `pick`, on Android only, store a small draft with the secure storage package already in the app: the day, meal type, and the typed name, numbers and `source`, plus the time. Never the photo. Delete it as soon as `pick` returns in any way (photo, cancelled, error) and when the form closes. A storage failure never stops the photo flow. Put it behind an interface next to `PhotoConsentStore` so tests fake it.
2. **Ask for the lost photo.** Add `retrieveLost()` to `MealImagePicker`: on Android call `retrieveLostData()`, take the image, read its bytes, delete the temporary copy (same rule as `pick`), return null when there is nothing, when it is not an image, or when it fails (log the type only). On every other platform return null without calling the plugin.
3. **Put it back.** Once per app start, after the session is restored and the person is signed in (never before):
   - lost photo and a draft younger than one hour: open Nutrition on the draft's day and the meal form on top of it in add mode, filled with the draft, and run the estimate with the photo exactly as if the picker had just returned it (same size and type checks, same "Replace your numbers with the estimate?" question, same errors, Cancel works). The person already agreed to the Google notice before the picker opened; if the stored consent is missing, show the notice again and send nothing until they agree.
   - no lost photo but a fresh draft (the person cancelled the camera after the app was killed): open the form filled with the draft, without an estimate, only if something had been typed. Otherwise do nothing.
   - draft older than one hour, or a photo without a draft: throw both away and open nothing.
   - signed out at start: throw both away. Sign-out and session expiry clear the draft, the same way consent is cleared.
   The draft's day is the day the form was for, also when midnight has passed.
   If the person has already moved to another screen by the time the photo is read, do not pull them away: skip opening the form and discard.
4. The back button from the restored form goes to Nutrition, with the usual discard question when something was typed.

Where it lives: a small class under `lib/features/nutrition/` with the decision as a pure function (platform, signed in, photo or not, draft, now) and one caller in `CutRouteApp`. No logic in the widget.

Tests, failing first: the decision table as unit tests; `retrieveLost` with a fake `ImagePickerPlatform` for Android and for another platform (never called); a flow test that starts the real app with a fake picker holding a lost photo and a draft, sees the form filled and the estimate applied, and saves it on the right day; signed out at start sends nothing and clears both; an old draft; sign-out clears the draft; a normal pick leaves no draft behind.

Not testable here: a real phone killing the app. Say so in the progress row, with the way to try it by hand (Developer options, "Don't keep activities").
