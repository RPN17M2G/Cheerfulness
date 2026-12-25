# Cheerfulness

![app-icon](app_icon.png)

A Garmin Connect IQ widget that delivers motivational quotes matched to your current physiological state. Reads stress and body battery metrics, selects content for your real-time nervous system condition, and appears in the watch face glance loop.

## Description

A motivational quotes glance widget matched to your body's real-time Stress & Energy levels.

Cheerfulness reads your Garmin watch's Stress and Body Battery sensors to classify your nervous system into one of four mood quadrants - Wired, Prime, Burnout, or Resting - and serves a relevant motivational quote.

Key Features:

- Smart Biometrics: Compares your current stress and body battery against your own half-hour-of-day baseline, so "high energy at 8am" is judged against your normal 8am - not a fixed threshold. A manual override and an absolute-threshold mode are always available.
- Massive Offline Library: Features 64,000 curated quotes stored directly on your watch - no phone connection needed. Giving you around 60 years of daily inspiration right on your wrist.
- The "Chaos Roll": Includes a 3% chance for a randomized quote to give you unexpected, fresh perspectives.
- Mood Caption + "Why This Mood?": A one-line caption explains the mood without shrinking the quote, and a detail view shows the full sentence plus the numbers behind it.
- Battery Friendly: All baseline learning happens lazily when you open the widget. There is no background service, timer, or polling.

Built in the Open. Completely free to use, no ads, and 100% open source.

## How It Works

Each time you open the widget, Cheerfulness reads your recent stress and body battery data and compares it to your own recent history for the same half-hour of the day:

The quadrants use "elevated", and they always agree with the numbers shown in **Why This Mood?**. Once an axis has a full baseline (four observed days), a reading at or below your usual level is never elevated/high, and a rise of 5% or more above your usual level is always elevated/high. Between 0% and 5% above baseline, a standard-deviation threshold (stress) or the time-of-day energy threshold (body battery) makes the call. This keeps the mood label from contradicting a visible "+X%" or "-X%" row.

| Mood | Stress | Body Battery | Content |
|------|--------|--------------|---------|
| **Wired** | Elevated | High for this time of day | Tactical, sharp, execution-focused |
| **Prime** | Not elevated | High for this time of day | Expansive, visionary, proactive |
| **Burnout** | Elevated | Not high for this time of day | Grounding, resilient, compassionate |
| **Resting** | Not elevated | Not high for this time of day | Restorative, calm, validating |

The energy axis also carries a gentle time-of-day prior: being above the threshold is easier to reach in the morning and harder late in the evening. That preserves the natural rhythm - most mornings lean Wired/Prime, most evenings lean Resting/Burnout - while still letting a genuinely bad morning register as Burnout.

On first open, the widget backfills up to 7 days of recorded stress and body battery history (bounded, streamed, oldest-first across resumable opens). Each later open folds the newest samples into a per-half-hour exponentially weighted mean and variance. Each metric keeps its own baseline and confidence, so stress and body battery never share counts or compare against each other's data. It never compares a reading against itself: the current day and current half-hour are excluded from the baseline. A 5-minute evaluation cache and a 60-second scan gap keep sensor reads minimal.

Learning takes four observed days per half-hour before an axis is treated as a usable baseline: before that the widget does not say "usual", show a baseline percentage, or claim a comparison. While no axis is ready, the main-screen label shows **Learning** and the caption uses approved learning copy; the detail view shows each axis separately (`learning 25%`, `no baseline yet`, or `no current reading`) instead of an averaged confidence number. One axis can start making real comparisons as soon as it has its own four days.

A 3% chaos roll occasionally serves a quote from a random mood to introduce fresh perspectives.

### Mood Captions

Each mood carries a set of approved one-line captions. The widget picks one deterministically per mood, half-hour bucket, and day, then shows it on an opaque plate at the bottom of the photo area. The plate uses the short form on every screen size, wraps to as many lines as the text needs, and never reduces the quote area. Both the caption and the quote are wrapped to the chord of the round display, so no line hides behind the bezel.

The full sentence is always available from **Options → Why This Mood?**, together with current vs. usual stress and body battery, the same rounded percentages used by the caption, per-axis learning status, and a time-of-day plus baseline-readiness summary. The detail body scrolls line-by-line with **UP/DOWN** (or swipe) on small round displays, including 176×176 devices, so long sentences and rows never clip; **BACK** or **SELECT** returns. It is recomputed from the current evaluation rather than restored from an older one, so the caption and detail always describe the same numbers. A small white `CHAOS` badge replaces the old `~` marker whenever the current quote came from a chaos roll; it hides itself if it would overlap the mood label.

Prefer the original, text-free main screen? **Options → Main Screen Text → Detail only** keeps the sentence exclusively in "Why This Mood?"; **Show caption** (the default) puts the short form back on the photo. Very small displays hide the plate automatically when it would collide with the mood label, and the sentence stays in the detail view.

Captions are truthful by construction: a sentence is only used when its direction matches the actual delta from a full four-day baseline, small deviations (under 5%) fall back to neutral copy, and percentages are rounded to the nearest 5 and clamped to 5–95. The same 5% cutoff and percentage helper drive both the caption and the "Why This Mood?" rows, and the model label agrees with any learned axis moving 5% or more in either direction. When a noticeable movement has no approved sentence in that mood (for example, stress rising while the quadrant is Prime), the widget shows a neutral "Your mood is set. Keep going!" fallback instead of contradictory calm/ready copy. If a sensor has no recent sample, the detail view says "no current reading" instead of substituting a baseline or threshold value.

### Modes

- **Time-aware** (default): personal same-time-of-day baseline plus the time prior.
- **Absolute**: the original fixed thresholds (stress threshold setting, body battery 50). Use this if you prefer a single global rule.

The stress threshold setting is still the absolute anchor used when no personal baseline exists yet.

### Controls

- **UP/DOWN** - Scroll quote text vertically; in "Why This Mood?" scroll the full sentence and metric rows
- **SELECT** - Open menu: next quote, "Why This Mood?", main screen text, force a mood, stress threshold, mood mode, or reset the learned baseline; in "Why This Mood?" it closes the detail view
- **BACK** - Close "Why This Mood?" and return to the quote
- The widget appears in the watch face scroll loop via `GlanceView`

## Architecture

### 64,000 Quotes, On-Device

Quotes are stored as 642 JSON string shard files (225 per Resting/Prime, 100 for Burnout, 92 for Wired; 100 quotes per shard, ~24 KB each). The engine loads one shard at a time, extracts a single quote via `\n|\n` separator scanning, and immediately nulls the buffer - peak heap usage stays under ~50 KB. Quote persists in `Application.Storage` across widget restarts until the mood changes or the user selects "Next Quote".

### Quote Selection

Per-mood counts are unequal - the Python pipeline dynamically sets each mood's target to `max(10000, keyword_matched_quotes)` capped at 22500. If keyword-matched quotes in the DB are insufficient, random-fill from the general pool brings the mood to 10000. The last shard of each mood may contain fewer than 100 quotes; `_readQuoteFromShard` relies on the retry loop when the random index exceeds the actual shard count.

### Project Structure

```
source/
  CheerfulnessApp.mc              - App entry point (extends AppBase)
  Core/
    Biometrics.mc                   - Orchestration: time-aware + absolute paths, chaos roll
    MoodModel.mc                    - Pure baseline math, time prior, hysteresis, classification
    MoodBaseline.mc                 - Storage + lazy SensorHistory backfill and folding
    MoodDescription.mc              - Caption and detail-line selection, formatting, special states
    MoodDescriptions.mc             - Generated approved copy tables (do not edit)
    Mood.mc                         - Mood enum, labels, bitmap IDs
    QuoteEngine.mc                  - Random quote picker with shard scanning
    ShardIndex.mc                   - Auto-generated ResourceId lookup table
  UI/
    CheerfulnessView.mc           - 30/70 viewport with mood photo, caption plate, chord-wrapped quote
    CheerfulnessDelegate.mc       - UP/DOWN scroll, SELECT menu trigger
    CheerfulnessMenuDelegate.mc   - Menu2 handler (advance, why-this-mood, caption mode, settings)
    MoodDetailView.mc             - Scrollable full sentence + per-axis metrics behind the current mood
    TextWrap.mc                   - Word splitting, greedy wrapping, and scroll-offset bounds for the UI
    CheerfulnessGlanceView.mc     - Title text for watch face glance loop
test/
    MoodModelTest.mc                - Unit tests for the pure mood math
    MoodDescriptionTest.mc          - Caption selection, rounding, truthfulness, special states
    MoodSimulationTest.mc           - 100 deterministic two-month simulations with daily evaluations
scripts/
    build_descriptions.py           - Validate approved copy + generate MoodDescriptions.mc
    build_review_sheet.py           - Render content/mood_descriptions_review.md from JSON
    build_shards.py                 - Pipeline: extract + pack + index
    extract_quotes.py               - Keyword-score 286K quotes into 4 moods
content/
    mood_descriptions.json          - Source of truth for caption copy and approvals
    mood_descriptions_review.md     - Generated review sheet
resources/
    quotes/*.json                   - 642 JSON string shard files
    drawables/*.png                 - 4 mood photos + launcher icon
```

## Building & Running

### Prerequisites

- Connect IQ SDK 5.2.0+
- A Garmin developer key (`.der` file)
- Python 3.11+ with `requests`

### Data Pipeline

```bash
python scripts/build_shards.py
```

Downloads the quotes database on first run (~114 MB, cached in `%TEMP%`), extracts ~64K quotes scored by mood keywords, and generates the JSON shard files + `resources/resources.xml` + `source/Core/ShardIndex.mc`.

### Mood Copy

```bash
python scripts/build_descriptions.py
python scripts/build_review_sheet.py
```

`content/mood_descriptions.json` is the source of truth. The first command validates every approved entry (10–20 per mood, length limits, placeholder validity, direction truthfulness) and regenerates `source/Core/MoodDescriptions.mc`. Only `approved: true` entries are compiled. The second command refreshes the review sheet so its checkboxes and sentence text match the JSON.

### Compile

```bash
monkeyc -d fr255m_sim -f monkey.jungle -o bin/Cheerfulness.prg -y /path/to/developer_key.der
```

Or build from VS Code with the Connect IQ extension.

### Verification

Build the test variant and run it in the Connect IQ simulator (with the simulator open):

```bash
monkeyc -d fr255m -f monkey.jungle -o bin/test.prg -y /path/to/developer_key.der -t
monkeydo bin/test.prg fr255m /t
```

The verification stage compiles and runs every `(:test)` function, including the 100 deterministic two-month simulations in `test/MoodSimulationTest.mc`. Each simulation feeds 60 days of synthetic stress and body battery history through the production baseline folding path and evaluates the widget every day from day 1 through day 61 (6,100 evaluations total). It checks the learning progression (`0% -> 25% -> 50% -> 75% -> 100%`), that days 1–4 stay in the learning state with no comparison percentages, baseline accuracy at every day, per-axis confidence and readiness independence, stable mood classification, that no learned axis moving 5% or more ever contradicts the mood label, repeated-refresh determinism, and exact consistency between caption percentages and the "Why This Mood?" rows. Passing verification requires all tests to report `PASSED`.

### Supported Devices

53 watches with stress + body battery sensors (Connect IQ 5.2.0+):

- **D2:** Mach 1, Mach 2, Mach 2 Pro
- **Enduro:** 3
- **Epix:** (Gen 2), Epix 2 Pro (42/47/51mm)
- **Fenix:** 7, 7 Pro, 7S, 7S Pro, 7X, 7X Pro (incl. no-wifi variants), 8 (43/47mm, Solar 47/51mm, Pro 47mm), E
- **Forerunner:** 165, 165 Music, 170, 170 Music, 255, 255 Music, 255s, 255s Music, 265, 265s, 570 (42/47mm), 70, 955, 965, 970
- **Instinct:** 3 AMOLED (45/50mm), 3 Solar (45mm), Crossover AMOLED, E (40/45mm)
- **MARQ:** (Gen 2), (Gen 2) Aviator
- **Venu:** 3, 3S, 4 (41/45mm), X1
- **Vivoactive:** 5, 6

## License & Attribution

### Quotes Dataset

All quotes are sourced from [quotes_library](https://github.com/mymi14s/quotes_library) by **Anthony Emmanuel** (mymi14s), used under the MIT License.

```
MIT License
Copyright (c) 2024 Anthony Emmanuel
Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:
The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.
```

### Background Images

Mood photographs are under a free-to-use commercial license.
