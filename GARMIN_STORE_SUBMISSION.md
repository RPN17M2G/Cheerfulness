# Garmin Connect IQ Store Submission Guide — Cheerfulness

## Prerequisites

- [Garmin Developer Account](https://developer.garmin.com) (one-time $30 USD fee)
- [Connect IQ SDK 5.2.0+](https://developer.garmin.com/connect-iq/sdk/)
- A developer key (`.der` file) generated via the Garmin Developer portal
- Python 3.11+ (for the data pipeline)

---

## Step 1 — Generate Quote Shards

```bash
python scripts/build_shards.py
```

This downloads the quotes database (~114 MB first run, cached in `%TEMP%`), extracts ~64K mood-scored quotes, and produces:
- `resources/quotes/*.json` — 642 shard files
- `resources/resources.xml` — auto-generated resource manifest
- `source/Core/ShardIndex.mc` — auto-generated lookup table

**Re-run this script any time you need to regenerate the quote data.**

### Mood copy

```bash
python scripts/build_descriptions.py
python scripts/build_review_sheet.py
```

`content/mood_descriptions.json` is the source of truth for the phase 2 captions. The first command validates every `approved: true` entry and regenerates `source/Core/MoodDescriptions.mc`; the second refreshes `content/mood_descriptions_review.md`. **The store build must not ship with unapproved copy** — the generator enforces 10–20 approved entries per mood.

---

## Step 2 — Build the `.prg` (Simulator Test)

```bash
monkeyc -d fr265_sim -f monkey.jungle -o bin/Cheerfulness.prg -y /path/to/developer_key.der
```

Test on the simulator:
```bash
monkeydo bin/Cheerfulness.prg fr265_sim
```

Verify:
- The glance view shows "Cheerfulness" text in the watch face scroll loop
- Opening the widget shows a mood photo banner, a caption plate, a divider line, and a quote
- The caption plate sits over the photo and leaves the quote area unchanged
- "Why This Mood?" shows the full sentence plus current vs. usual stress and battery, the same percentages used by the caption, per-axis learning status, and a time-of-day plus baseline-readiness summary
- The white `CHAOS` badge appears only when the quote came from a chaos roll
- UP/DOWN scroll the quote, and scroll long content in "Why This Mood?" on small displays (BACK or SELECT closes it)
- SELECT opens the Options menu
- "Next Quote" advances the quote
- "Main Screen Text" → "Detail only" removes the caption from the photo and leaves the main screen text-free; "Show caption" restores it
- "Select Mood" → pick a mood forces that mood
- "Mood Mode" switches between Time-aware (personal same-time baseline) and Absolute (fixed thresholds)
- "Reset Learned Baseline" clears the learned history and falls back to absolute thresholds
- Opening/closing the widget restores the last quote for the same mood and recomputes the caption from the current evaluation

---

## Step 3 — Build the `.iq` (Store Package)

```bash
monkeyc -e -o bin/Cheerfulness.iq -f monkey.jungle -y /path/to/developer_key.der -t 0
```

The `-t 0` sets a 0-second timeout (no watch display timeout during debug). Omit for production builds.

**Flags:**
- `-e` — export package (not a debug PRG)
- `-o bin/Cheerfulness.iq` — output file
- `-f monkey.jungle` — project file
- `-y path/to/developer_key.der` — your signing key

The output `bin/Cheerfulness.iq` is what you upload to the store.

---

## Step 4 — Upload to Connect IQ Store

1. Go to [developer.garmin.com/apps](https://developer.garmin.com/apps)
2. Click **"Add New Application"**
3. Fill in the form:

### Required Fields

| Field | Value |
|-------|-------|
| Application Name | Cheerfulness |
| Category | Lifestyle |
| Type | Widget |
| Short Description | Motivational quotes matched to your body's real-time stress & energy levels. |
| Long Description | Cheerfulness reads your Garmin watch's stress and body battery sensors and compares them to your own half-hour-of-day baseline to classify your nervous system into one of four mood quadrants — Wired, Prime, Burnout, or Resting — and serves a relevant motivational quote. A short caption explains the mood without shrinking the quote (and can be hidden from the main screen entirely), and "Why This Mood?" shows the full sentence plus the numbers behind it. A gentle time-of-day prior keeps mornings energising and evenings restful. Features 64,000 curated quotes, fully offline storage, a 3% "chaos roll" for fresh perspectives, manual mood override, and an absolute-threshold mode. All baseline learning happens on-device, only when you open the widget; there is no background service or polling. |
| Keywords | quotes, motivation, stress, body battery, wellness, mindfulness, inspiration |
| Supported Languages | English |
| Min API Level | 5.2.0 |
| Application Icon | `app_icon.png` |
| Screenshots (at least 2) | Simulator screenshots showing the main view with a quote visible |
| Changelog | Initial release — 64,000 quotes across 4 mood states, with time-aware captions, a "Main Screen Text" toggle, and a "Why This Mood?" detail view |

### Screenshots to Capture

1. **Main view** — mood banner + caption plate + quote visible
2. **Why This Mood?** — full sentence with current vs. usual numbers and matching percentages
3. **Options Menu** — "Next Quote", "Why This Mood?", "Main Screen Text", and "Select Mood" items
4. **Mood Selection sub-menu** — the 4 mood options
5. **Glance view** — appearing in the watch face scroll loop
6. **Chaos badge** — optional, if a chaos roll triggers while capturing

Capture these from the Connect IQ simulator using the `fr265m_sim` device for best visuals.

### Upload the `.iq` File

Upload the `bin/Cheerfulness.iq` produced in Step 3.

---

## Versioning

Update the `changelog` entry each release. No version number is stored in `manifest.xml` — the store manages versions automatically based on your uploads.

---

## Frequently Asked Questions

**Q: Why does the widget need the SensorHistory permission?**
A: The widget reads your stress and body battery history to build a private, on-device baseline for the current time of day and to determine your current mood quadrant. It backfills at most 7 days of history, only when you open the widget. No data leaves the device.

**Q: Does the widget run in the background or drain battery?**
A: No. There is no background service, temporal event, or timer. The widget reads the watch's existing stress/body-battery recording lazily on open, with a 5-minute evaluation cache and a 60-second scan gap.

**Q: Does the widget use internet?**
A: No. All quotes are stored locally on the device. The widget works fully offline.

**Q: Why are some devices excluded?**
A: The widget requires stress and body battery sensors. Entry-level and older watches (e.g., Forerunner 45, 55, Vivoactive 3) lack one or both sensors. Also, the glance view and widget type require CIQ API level 5.2.0+.

**Q: Can I change the quotes?**
A: Yes — run `python scripts/build_shards.py` after modifying the keyword lists in `scripts/extract_quotes.py`.

**Q: How is the caption under the photo chosen?**
A: It compares your current stress and body battery to your same-time-of-day baseline, then picks an approved sentence whose direction matches the actual change. Small deviations fall back to neutral copy, and percentages are rounded to the nearest 5 (clamped to 5-95). The short form is used on the photo plate; the full sentence, the current vs usual numbers, and the same rounded percentages are in **Options → Why This Mood?**.

**Q: Can I keep the main screen free of text?**
A: Yes. Open **Options → Main Screen Text → Detail only**. The main screen then shows only the photo, mood banner, and quote, and the sentence appears exclusively in "Why This Mood?". The choice is remembered across restarts; **Show caption** restores the plate on the photo.

---

## Troubleshooting

| Problem | Solution |
|---------|----------|
| `monkeyc: command not found` | Add the Connect IQ SDK bin directory to your PATH |
| Build fails with "Invalid developer key" | Generate a new key at developer.garmin.com and ensure the `.der` path is correct |
| Error: "Unable to load resource" | Re-run `python scripts/build_shards.py` — stale shards cause resource mismatches |
| Stress/BB return 50 on simulator | The simulator always returns default values; test on real hardware |
| Widget crashes on open | Ensure `minApiLevel="5.2.0"` matches the device's SDK version |

---

## File Checklist Before Submission

- [ ] `scripts/build_shards.py` has been run (shards are up-to-date)
- [ ] `scripts/build_descriptions.py` has been run (all 56 captions approved and generated)
- [ ] `scripts/build_review_sheet.py` has been run (review sheet matches the JSON)
- [ ] `resources/resources.xml` lists all 642 shards
- [ ] `source/Core/ShardIndex.mc` contains `MOOD_SHARD_COUNTS` matching actual shard files
- [ ] `manifest.xml` lists all 53 supported device product IDs
- [ ] `app_icon.png` exists at project root (116×116 PNG)
- [ ] Launcher icon exists at `resources/drawables/launcher_icon.png` (40×40 or 52×52 PNG)
- [ ] 4 mood bitmaps exist at `resources/drawables/mood_*.png`
- [ ] `.prg` passes simulator test
- [ ] `.iq` exports without errors
- [ ] 3+ simulator screenshots are ready (recapture after the phase 2 caption/detail changes)