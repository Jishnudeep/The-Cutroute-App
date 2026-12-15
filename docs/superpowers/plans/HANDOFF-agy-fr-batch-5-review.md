# Batch 5 review: fix these before batch 6

Read `HANDOFF-agy-fixes-and-reviews.md` first. The director read the whole batch 5 diff and used the tab in a browser against the real API code with made-up data: asking, the notice, the review, the too-little-data message and the list all work and look right. Each point below needs a test that fails before the fix. Commit message: `fix: batch 5 review fixes`

1. **Redo can send the log to Google without the notice.** Only the three rows check the consent. Consent is forgotten on sign-out, so a person who signs in again, opens an old review and taps Redo (or Try again after a failed redo) sends their log without being asked. Put the check with its dialog in one shared place and use it for every request that leads to a model call. Order on Redo: the notice first when needed, then the "Write this review again?" question. "Not now" sends nothing and changes nothing. Test through the real router: consent missing, open a past review, Redo, Not now: no request; Redo, Continue, Redo: one request.

2. **A slow list load can wipe a new review, and a failed one can hide old reviews.** In `ReviewsController`:
   - a list request that started before a create or redo finished may come back after it and replace the list without the new review (or with the old text). When a create or redo succeeds while a list load is running, drop that load's answer and load again.
   - when the list never loaded (`reviews` is null), a successful create sets the list to just the new review and clears the error, so the person sees one review and no sign that older ones are missing. Load the list then, and keep the new review visible meanwhile.
   Loading flags must end up off in all cases. Tests with held requests for: create during a load, redo during a refresh, create after a failed load.

3. **Screen readers hear every row twice.** The rows have a `Semantics(label: ...)` and the same texts below it. Make each row one button whose label has each text once (`MergeSemantics`, or exclude the children). Test: the title occurs exactly once in the label of the row's node, in the three rows and in the list. Also announce "Writing your review. This can take up to 20 seconds." (live region) when it starts.

4. **Redo looks like the main thing to do, and dangerous.** Use the secondary button variant on the review screen, and give the confirm dialog's Redo button the normal primary look, not the red delete look (a parameter on `confirmDestructive`, default unchanged; check that the delete dialogs still look the same).

5. The notice box for a 422 is written twice (tab and review screen). Make it one small widget.
