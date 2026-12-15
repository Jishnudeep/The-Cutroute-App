# Handoff to Antigravity: CutRoute UX fixes (master brief)

Read this first, then the batch brief you are given (`HANDOFF-agy-ux-batch-N-*.md` in this folder). The same rules apply to every batch.

## Source of truth

- `docs/superpowers/notes/ux-review-2026-12.md`: the UX review (findings are named B1, B2, H1 to H17, M1 to M11). Every finding in your batch brief is identified by that name.
- A longer line-by-line report exists outside the repo; the batch brief quotes what you need from it. Do not go looking for other files.
- `CLAUDE.md` and `.claude/CLAUDE.md` at the repo root for coding standards (ignore the Repowise tool instructions; those tools are not available to you). Also read `HANDOFF-antigravity.md` sections 4 and 5 for the environment and working method.

## Where you work

- This worktree only: `D:\Gen AI Projects\CutRoute\.claude\worktrees\objective-cannon-6f2505`, branch `claude/objective-cannon-6f2505`. Do not switch branches, do not work in any other checkout.
- Flutter commands run from `cutroute-ui/`. Flutter is at `C:\src\flutter\bin`; if `flutter` is not found, put that folder on PATH for the command. JDK 17 and Android SDK 36 are installed. No phone is connected.
- Baseline before batch 1: `flutter analyze` 0 issues, `flutter test` 103 passed.

## Rules (every batch)

1. **Tests first.** For each fix write a test that FAILS on the old code, run it and see it fail for the stated reason, then make the smallest fix. The director will revert each fix and check the test goes red again, so a test that passes without the fix is rejected. A test must go through the real user path (tap the real button, build the real screen), not call controller methods directly, unless the brief says otherwise.
2. `flutter analyze` must stay at 0 issues. `flutter test` must stay green. Run `dart format` on files you touch.
3. **No new dependencies.** If you think one is needed, stop and say so in your final message instead of adding it.
4. Do not touch `backend/.env`. Do not run anything against the live Supabase project or any real backend URL. Do not run `backend/scripts/*`. Tests use fakes. Never print or log keys, tokens or passwords.
5. Do not push. Do not switch branches. Do not use `git add -A`; stage files by name. Never amend commits you did not make in this batch.
6. Stay inside the batch. If you notice another problem, list it in your final message under "Noticed, not fixed". Medium and polish items are out of scope unless they sit on the exact lines you are changing anyway.
7. Do not rebuild the sample-data screens (Dashboard, Nutrition, Cardio, AI Reviews): later plans replace them. Only do what the batch brief says about them.
8. Plain-language copy for users who are not technical and not fitness experts. No jargon, no raw exception text, no "sets" when there is one set ("1 set").
9. Accessibility: touch targets at least 48 dp on anything you add or touch; text that follows the system font size (use `Text`, `Text.rich`; not `RichText`, not `FittedBox` scale-down on body text); icon buttons get a `tooltip`; error text readable (at least 4.5:1).
10. Do not change the visual design of the best screens (see section 10 of the review): the one-set-in-focus logging layout, 48 dp steppers, 56 dp Log set button, docked rest bar.

## Process per batch

1. Read the batch brief. Read the code it names. Write the failing tests. Run them and keep the failing output.
2. Fix. Run `flutter analyze` and `flutter test` (full). Read your own diff (`git diff`), check it against the brief and these rules.
3. Add a row to `docs/superpowers/notes/progress.md` under a heading "UX fixes (2026-12)": batch name, what changed, the counts from analyze and test, and anything surprising.
4. Commit on this branch with the message the batch brief gives (stage files by name, include your progress.md edit). One commit per batch; fix-up commits are fine when the director sends you back.
5. Final message: what you changed (file by file, one line each), the failing-then-passing test names, analyze and test counts as you actually saw them, "Noticed, not fixed", and anything you could not do. Do not claim anything you did not run.

## Stop and ask (end your turn with the question, do not guess)

- A fix needs a product decision (what a screen should say or show that the brief does not decide).
- A new dependency, a backend change, a database schema change, or a change to the wire contract.
- Anything involving the live Supabase project.
