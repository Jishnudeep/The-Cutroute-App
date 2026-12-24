# Product

<!-- impeccable:product-schema 1 -->

## Platform

android

One Material-based design ships on both Android and iPhone (Flutter). The design follows Material conventions on both; it does not adapt its look per OS.

## Users

- **First user: the owner**, an active lifter on a cut. Then a handful of friends who type in their own bodies and goals. There is no public store launch.
- They open the app several times a day:
  - in the morning to weigh in and see what is left today
  - at meals to log food, often a repeat or a photo
  - in the gym to log every set one-handed, between sets, under bright light
  - in the evening to check the day and sometimes ask for an AI review

## Product Purpose

CutRoute tracks workouts, meals, cardio, steps and body weight for someone cutting fat while training. Success is that the owner uses it for a full training week instead of a notes app:
- every set logged one-handed in the gym
- every meal logged in a few taps
- weight logged
- one glance each morning shows what is left today and whether the cut is on track

## Positioning

One app closes the whole cutting loop: plan (routines, daily targets), train (sets with rest timer), log (meals with photo/text estimates, cardio, steps, weight), recover (effort rating, muscle recovery estimate), and see progress (today's remaining budget, weight route to target, per-lift history and PRs). AI only estimates or reviews what the user logged. It never invents metrics.

## Operating Context

- **Gym floor:** one hand, sweaty, phone face-up on a bench, glare, rest periods of 1 to 3 minutes, and the screen should not sleep mid-workout.
- **Meals:** quick entry, repeats are common (the usual coffee), and a photo or short description can pre-fill an editable form.
- **Weigh-ins:** daily or near-daily. One entry per day; a second entry replaces the first. The trend matters more than any single day.
- **Days** are calendar days in the user's local timezone.

## Capabilities and Constraints

- **Stack:** Flutter app (`cutroute-ui/`) with Riverpod and go_router, backed by FastAPI and Supabase (`backend/`), with row-level security per user.
- **Units:** metric only (kg, cm, km). No unit setting.
- **Dark theme only** for now. No light theme or multi-language in this release.
- **AI features** (meal estimates, reviews) use Google Gemini and are disabled cleanly when no key is set. A one-time notice comes before a photo estimate or a review. Private workout notes are never sent.
- **Limits:**
  - 10 AI reviews per day by default
  - meal estimates capped per minute and per day
  - health inputs are range-checked: age 18 to 100, weight 35 to 300 kg, and so on
- **Decided, still open in the app:**
  - whether cardio calories add to the day's calorie budget is a user setting, off by default
  - weight trend: smoothed (EWMA), weekly rate, and a projected date only when there is enough data; never a made-up date
- **Parked:** offline logging in the gym, and reading the phone's step counter.

## Brand Commitments

- Name: CutRoute.
- Voice: plain, direct, sentence case. No marketing copy ("elite athlete", "neural analysis") and no jargon where a plain word works ("effort 1 to 10", not "RPE").
- **Visual direction decided by the owner (2026-12-21):** one brand accent replaces the per-tab colour scheme. Tab categories become quiet markers, macros get their own data palette, and errors get a true red. The accent is orange (`#ff9240` on a near-black warm background), chosen 2026-12-22.

## Evidence on Hand

- Real product data only comes from the user's own logs.
- No testimonials, customers or benchmarks exist; none should be invented.
- No image assets ship in the app today.

## Product Principles

1. **Today first.** Every open should answer "what's left today and am I on track?" within one glance.
2. **Logging beats browsing.** The daily habits are sets and meals; every extra tap on those paths is a cost.
3. **Only show what is measured.** No metrics the app cannot collect, no AI-invented numbers. Estimates are labelled as estimates.
4. **Built for the gym floor.** Thumb-zone actions, large readable numbers, glare-proof contrast, no surprises mid-set.
5. **Safe with bodies.** Range checks and kind validation; never push users below safe intake.

## Accessibility & Inclusion

- Text no smaller than 12sp, touch targets at least 48dp, and WCAG AA contrast.
- Meaning is never carried by colour alone.
- Screen-reader labels on icons and live regions for errors.
