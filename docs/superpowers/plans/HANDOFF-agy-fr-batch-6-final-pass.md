# Batch 6: README and whole-branch pass

Read `HANDOFF-agy-fixes-and-reviews.md` first. Commit message: `docs: README matches the app, plus the final pass on fixes and AI Reviews`

1. Read `git diff 61f4c33..HEAD` as a stranger. Fix real bugs you find, each with a failing test first; list doubtful ones instead of fixing them.
2. Extend `test/contract/backend_contract_test.dart`: review types, the lists used by the profile (gender, goal, activity level) and the profile limits match `backend/schemas/common.py`.
3. Search the changed code for leftover mock data, unused code, `TODO`, `print(`, hard-coded colours, text under 12 sp, copied helpers, and comments that still mention "coming soon" or the sample screens.
4. **README.** Describe what the app does now and nothing else. Read the screens before writing. Things it says today that are not true: a "Modern Dashboard" with analytics (Home shows saved weights and how many days the person trained this month), "Weekly Progress Reports: automated summaries" (reviews are written when the person asks, there is no schedule), `stitch_assets/` if it is not in the repository, "Python 3.9+" (3.12), "Glassmorphism and Modern Typography". Say that reviews and estimates need `GEMINI_API_KEY` and are sent to Google, that private workout notes are not sent, that steps are typed by hand. Add `REVIEW_DAILY_CAP`, how to run the server and both test suites (commands from `CLAUDE.md` and the master brief, run them to check they work; do not start anything against the live database). No marketing words, no emoji in headings. The licence line stays.
5. `backend/.env.example` matches `backend/config.py`.
6. Run everything, record counts, progress row.
