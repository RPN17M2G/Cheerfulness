# Mood Descriptions — Phase 2 Review Sheet

> Status: **56 of 56 approved.** 0 sentence(s) still need a decision.
>
> The caption on every screen size uses the `short` form. The full `text` appears only in the **Why This Mood?** detail view.
>
> Approve by replying in chat (e.g. "approve all", "approve resting + prime", or list IDs to change), or edit `approved` to `true` in the JSON.

## How the sentence is chosen

1. Compute `stressDelta = stress − meanStress` and `bbDelta = bb − meanBB`.
2. Use the `both` templates when both deltas are meaningful and comparable in standard-deviation units.
3. Otherwise pick the **dominant axis**: whichever delta is larger in standard-deviation units (`|delta| / spread`).
4. Keep templates whose `emphasis` matches the chosen axis and whose `direction` matches the delta sign.
5. If nothing matches, fall back to a `neutral` template, then to a generic sentence.
6. Choose one template deterministically per bucket/day: `index = (dayKey * 48 + bucket) % candidates.size()`.

This guarantees we never say "more relaxed" when stress is actually above your baseline. Small deviations (<5%) fall back to `neutral`.

## Placeholders

| Placeholder | Meaning | Preview |
|---|---|---|
| `{stressDropPct}` | % calmer than baseline | 20 |
| `{stressRisePct}` | % more stressed than baseline | 25 |
| `{bbDropPct}` | % lower energy than baseline | 15 |
| `{bbRisePct}` | % higher energy than baseline | 30 |
| `{timeOfDay}` | morning / afternoon / evening / night | morning |

Percentages are rounded to the nearest 5 and clamped to 5–95, so no sentence can ever show `0%` or a negative number.

## Preview examples

> **Detail view:** "You're **20**% more relaxed than usual for **morning** — enjoy it!"
>
> **Caption:** "**20**% more relaxed — enjoy!"

---

## Resting — stress low, battery low

_14 of 14 approved._

| Approve | ID | Axis | Full sentence (detail view) | Caption (all sizes) |
|---|---|---|---|---|
| [x] | resting_stress_down_01 | stress ↓ | You're {stressDropPct}% more relaxed than usual for {timeOfDay} — enjoy it! | {stressDropPct}% more relaxed — enjoy! |
| [x] | resting_stress_down_02 | stress ↓ | {stressDropPct}% less tension than your {timeOfDay} norm. Nice work! | {stressDropPct}% less tension. Nice! |
| [x] | resting_stress_down_03 | stress ↓ | Stress is {stressDropPct}% below your {timeOfDay} baseline. Enjoy the calm! | {stressDropPct}% calmer — enjoy the calm! |
| [x] | resting_stress_down_04 | stress ↓ | Calmer than most {timeOfDay}s by {stressDropPct}%. You've earned this! | {stressDropPct}% calmer — you earned it! |
| [x] | resting_energy_down_01 | energy ↓ | Battery is {bbDropPct}% below your {timeOfDay} baseline — recharge time! | {bbDropPct}% low — recharge time! |
| [x] | resting_energy_down_02 | energy ↓ | {bbDropPct}% lower charge than usual for {timeOfDay}. Rest up! | {bbDropPct}% low — rest up! |
| [x] | resting_energy_down_03 | energy ↓ | Running {bbDropPct}% under your {timeOfDay} energy. Refuel and reset! | {bbDropPct}% low — refuel and reset! |
| [x] | resting_energy_down_04 | energy ↓ | Low battery for this hour: {bbDropPct}% below baseline. Take the hint! | {bbDropPct}% low — take the hint! |
| [x] | resting_both_down_01 | both ↓↓ | Calm, low battery: stress {stressDropPct}% down, battery {bbDropPct}% down. Rest well! | Calm, battery {bbDropPct}% low — rest! |
| [x] | resting_both_down_02 | both ↓↓ | Stress {stressDropPct}% down, battery {bbDropPct}% down. A low-power hour — rest well! | Low stress, low battery — recharge! |
| [x] | resting_neutral_01 | neutral | A calm read for your {timeOfDay}. Nothing to fix — nice! | Calm read — nothing to fix! |
| [x] | resting_neutral_02 | neutral | Well done staying calm this {timeOfDay}. Keep that streak alive! | Calm streak — keep it alive! |
| [x] | resting_neutral_03 | neutral | A steady, restful {timeOfDay}. Rest is productive — own it! | Restful hour — own it! |
| [x] | resting_learning_01 | learning | Still learning your {timeOfDay} rhythm. Rest when you can — you've got this! | Learning your rhythm — rest up! |

## Prime — stress low, battery high

_14 of 14 approved._

| Approve | ID | Axis | Full sentence (detail view) | Caption (all sizes) |
|---|---|---|---|---|
| [x] | prime_stress_down_01 | stress ↓ | You're {stressDropPct}% calmer than your usual {timeOfDay}. Use that edge! | {stressDropPct}% calmer — use that edge! |
| [x] | prime_stress_down_02 | stress ↓ | {stressDropPct}% less stress than your {timeOfDay} norm. Go make it count! | {stressDropPct}% less stress — go! |
| [x] | prime_stress_down_03 | stress ↓ | Stress is {stressDropPct}% below baseline for {timeOfDay}. Prime time — go! | {stressDropPct}% calmer — prime time! |
| [x] | prime_stress_down_04 | stress ↓ | Calmer by {stressDropPct}% this {timeOfDay}. Take the win and run with it! | {stressDropPct}% calmer — run with it! |
| [x] | prime_energy_up_01 | energy ↑ | Battery is {bbRisePct}% above your {timeOfDay} baseline. You're charged up! | {bbRisePct}% charged — go! |
| [x] | prime_energy_up_02 | energy ↑ | {bbRisePct}% more charge than usual for {timeOfDay}. Put it to work! | {bbRisePct}% more charge — use it! |
| [x] | prime_energy_up_03 | energy ↑ | Battery is {bbRisePct}% above your {timeOfDay} baseline. Make it count! | {bbRisePct}% more charge — make it count! |
| [x] | prime_energy_up_04 | energy ↑ | Charged {bbRisePct}% above your {timeOfDay} norm. Go get it! | {bbRisePct}% charged — go get it! |
| [x] | prime_both_down_up_01 | both ↓↑ | Calm and charged: stress {stressDropPct}% down, battery {bbRisePct}% up. Ride it! | Calm and charged — ride it! |
| [x] | prime_both_down_up_02 | both ↓↑ | {stressDropPct}% less stress, {bbRisePct}% more battery than usual. Own the day! | Less stress, more charge — own it! |
| [x] | prime_neutral_01 | neutral | A steady, capable read for your {timeOfDay}. You're ready! | Steady and ready — go! |
| [x] | prime_neutral_02 | neutral | A calm, charged {timeOfDay}. Well done — now go do something great! | Calm and charged — well done! |
| [x] | prime_neutral_03 | neutral | Your {timeOfDay} looks balanced. Ready when you are — let's go! | Balanced — ready when you are! |
| [x] | prime_learning_01 | learning | Still learning your {timeOfDay} rhythm. Good window — make the most of it! | Learning your rhythm — go for it! |

## Burnout — stress high, battery low

_14 of 14 approved._

| Approve | ID | Axis | Full sentence (detail view) | Caption (all sizes) |
|---|---|---|---|---|
| [x] | burnout_stress_up_01 | stress ↑ | Stress is {stressRisePct}% above your usual {timeOfDay}. Ease off — you've got this! | {stressRisePct}% high — ease off! |
| [x] | burnout_stress_up_02 | stress ↑ | {stressRisePct}% more tension than your {timeOfDay} norm. Breathe — one thing at a time! | {stressRisePct}% more tension — breathe! |
| [x] | burnout_stress_up_03 | stress ↑ | You're {stressRisePct}% above baseline stress for {timeOfDay}. Slow down and reset! | {stressRisePct}% high — slow down! |
| [x] | burnout_stress_up_04 | stress ↑ | Stress is running {stressRisePct}% high for this hour. Protect your energy! | {stressRisePct}% high — protect energy! |
| [x] | burnout_energy_down_01 | energy ↓ | Battery is {bbDropPct}% below your {timeOfDay} baseline. Recharge — you've earned it! | {bbDropPct}% low — recharge! |
| [x] | burnout_energy_down_02 | energy ↓ | {bbDropPct}% lower charge than usual for {timeOfDay}. Rest is a power move! | {bbDropPct}% low — rest is power! |
| [x] | burnout_energy_down_03 | energy ↓ | Running {bbDropPct}% under your {timeOfDay} energy. Refuel — future you says thanks! | {bbDropPct}% low — refuel! |
| [x] | burnout_energy_down_04 | energy ↓ | Low battery for this hour: {bbDropPct}% below baseline. Take five — seriously! | {bbDropPct}% low — take five! |
| [x] | burnout_both_up_down_01 | both ↑↓ | Stress {stressRisePct}% up, battery {bbDropPct}% down this {timeOfDay}. Be gentle! | Stress up, battery down — be gentle! |
| [x] | burnout_both_up_down_02 | both ↑↓ | Heavy load: {stressRisePct}% more stress, {bbDropPct}% less charge. One step at a time! | Heavy load — one step at a time! |
| [x] | burnout_neutral_01 | neutral | A harder-than-usual {timeOfDay}. Go gently — small steps still count! | Harder hour — go gently! |
| [x] | burnout_neutral_02 | neutral | You're carrying a lot this {timeOfDay}. Be kind to yourself — you're doing enough! | Carrying a lot — go easy on yourself! |
| [x] | burnout_neutral_03 | neutral | This {timeOfDay} is asking a lot. Breathe — you don't have to do it all! | Asking a lot — breathe! |
| [x] | burnout_learning_01 | learning | Still learning your {timeOfDay} rhythm. Take the pressure off — rest is data too! | Learning your rhythm — rest is data! |

## Wired — stress high, battery high

_14 of 14 approved._

| Approve | ID | Axis | Full sentence (detail view) | Caption (all sizes) |
|---|---|---|---|---|
| [x] | wired_stress_up_01 | stress ↑ | Stress is {stressRisePct}% above your usual {timeOfDay}. Channel it — you've got fuel! | {stressRisePct}% high — channel it! |
| [x] | wired_stress_up_02 | stress ↑ | {stressRisePct}% more tension than your {timeOfDay} norm. Aim it at one thing! | {stressRisePct}% more tension — aim it! |
| [x] | wired_stress_up_03 | stress ↑ | You're {stressRisePct}% above baseline stress for {timeOfDay}. Turn it into drive! | {stressRisePct}% high — make it drive! |
| [x] | wired_stress_up_04 | stress ↑ | Stress is running {stressRisePct}% high this hour. Use the edge — don't let it use you! | {stressRisePct}% high — use the edge! |
| [x] | wired_energy_up_01 | energy ↑ | Battery is {bbRisePct}% above your {timeOfDay} baseline. Ride the wave! | {bbRisePct}% charged — ride the wave! |
| [x] | wired_energy_up_02 | energy ↑ | {bbRisePct}% more charge than usual for {timeOfDay}. Go make something happen! | {bbRisePct}% more charge — go! |
| [x] | wired_energy_up_03 | energy ↑ | Battery is {bbRisePct}% above your {timeOfDay} baseline. Point it at what matters! | {bbRisePct}% more charge — point it well! |
| [x] | wired_energy_up_04 | energy ↑ | Charged {bbRisePct}% above your {timeOfDay} norm. Big energy — aim it well! | {bbRisePct}% charged — aim it well! |
| [x] | wired_both_up_up_01 | both ↑↑ | Charged and switched on: stress {stressRisePct}% up, battery {bbRisePct}% up. Go! | Charged and switched on — go! |
| [x] | wired_both_up_up_02 | both ↑↑ | {stressRisePct}% more stress, {bbRisePct}% more battery than usual. Channel the buzz! | More stress, more charge — channel it! |
| [x] | wired_neutral_01 | neutral | A lively read for your {timeOfDay}. Channel it — you're on! | Lively hour — you're on! |
| [x] | wired_neutral_02 | neutral | Lots of energy this {timeOfDay}. Point it at one thing and go! | Big energy — point it at one thing! |
| [x] | wired_neutral_03 | neutral | A switched-on {timeOfDay}. Aim it well — momentum is yours! | Switched on — aim it well! |
| [x] | wired_learning_01 | learning | Still learning your {timeOfDay} rhythm. Ride the energy — you're warming up! | Learning your rhythm — ride it! |

---

## Where these sentences appear — Hybrid A + C

The quote is the product, so the description never takes quote space.

```
┌─────────────────────────────┐
│  mood label      CHAOS      │  ← photo area, top 30%
│                             │
│  ┌───────────────────────┐  │
│  │ 20% more relaxed —    │  │  ← opaque caption plate at the
│  │ enjoy!                │  │     bottom of the photo (0 quote loss)
│  └───────────────────────┘  │
├─────────────────────────────┤  ← divider at 30%
│                             │
│  "The quote starts here     │  ← quote area unchanged:
│   and scrolls with          │     top 35%, height 65%
│   UP/DOWN ..."              │
│                             │
└─────────────────────────────┘
```

- **A — caption plate:** opaque near-black plate at the bottom of the photo. Connect IQ's basic `Dc` has no alpha blending, so an opaque plate is used instead of a translucent scrim.
- **C — detail view:** a **Why This Mood?** item in the Options menu opens a full-screen view with the full sentence plus current vs usual stress and battery, the same rounded percentages used by the caption, per-axis learning status, and a time-of-day plus baseline-readiness summary. The body scrolls with UP/DOWN on small displays.
- **Short everywhere:** the plate always uses the `short` form and adapts between one and two lines based on measured text width. The long `text` is never shown on the plate.
- **Stable:** the sentence is deterministic for a given mood, direction, bucket, and day, and is recomputed from the current evaluation, so it does not flicker on redraw and never shows stale numbers.

### Special states

| State | Caption plate | Detail view |
|---|---|---|
| Normal calculated mood | The selected metric sentence | Full sentence + exact numbers |
| Chaos roll | "Chaos roll — not your calculated mood!" | Explains the chaos roll; no metrics |
| Forced mood from menu | A neutral sentence for that mood (no metrics) | Mood name + "forced from menu" |
| Learning (no axis has 4 observed days) | The `learning` sentence (no comparison percentages); label shows "Learning" | "Still learning your baseline" + per-axis progress |
| Absolute mode | A neutral sentence (no baseline comparison) | Current stress/battery only |

### Chaos badge

- Replaces the old tiny `~` in the top-right of the mood banner.
- Text `CHAOS`, `FONT_XTINY`, orange with a dark outline.
- Measured with `dc.getTextWidthInPixels()`. If it would overlap the mood label on a narrow screen, the badge is hidden — the chaos caption still makes it unmistakable.
- Stays visible while the current quotes come from the chaos mood, including after **Next Quote**, and clears on the next `determineMood()`.

---

## Validation

- ✅ 56 entries, 14 per mood.
- ✅ All IDs unique (56 IDs).
- ✅ All full sentences ≤ 90 characters (max 88).
- ✅ All captions ≤ 42 characters (max 41).
- ✅ Every entry contains an exclamation mark.
- ✅ All placeholders are from the known set.
- ✅ 56 of 56 entries approved.
