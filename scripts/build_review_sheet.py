#!/usr/bin/env python3
"""Render content/mood_descriptions_review.md from content/mood_descriptions.json.

The JSON is the single source of truth. This keeps the review sheet's approval
checkboxes and sentence text in sync with what the app will actually compile.
"""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any, Dict, List

ROOT = Path(__file__).resolve().parent.parent
SOURCE_JSON = ROOT / "content" / "mood_descriptions.json"
OUTPUT_MD = ROOT / "content" / "mood_descriptions_review.md"

MOODS = [
    ("resting", "Resting — stress low, battery low"),
    ("prime", "Prime — stress low, battery high"),
    ("burnout", "Burnout — stress high, battery low"),
    ("wired", "Wired — stress high, battery high"),
]

AXIS_LABEL = {
    ("stress", "down"): "stress ↓",
    ("stress", "up"): "stress ↑",
    ("energy", "down"): "energy ↓",
    ("energy", "up"): "energy ↑",
    ("neutral", "any"): "neutral",
    ("learning", "any"): "learning",
}

MAX_TEXT = 90
MAX_SHORT = 42
PLACEHOLDER = re.compile(r"\{(\w+)\}")


def axis_label(entry: Dict[str, Any]) -> str:
    emphasis = entry["emphasis"]
    if emphasis == "both":
        stress = "↓" if entry["direction"] == "down" else "↑"
        energy = "↓" if entry["energyDirection"] == "down" else "↑"
        return f"both {stress}{energy}"
    return AXIS_LABEL.get((emphasis, entry["direction"]), emphasis)


def cell(value: str) -> str:
    return value.replace("|", "\\|")


def render(data: Dict[str, Any]) -> str:
    moods = data["moods"]
    total = sum(len(entries) for entries in moods.values())
    approved = sum(
        1 for entries in moods.values() for entry in entries if entry.get("approved")
    )
    pending = [
        entry
        for entries in moods.values()
        for entry in entries
        if not entry.get("approved")
    ]

    lines: List[str] = []
    lines.append("# Mood Descriptions — Phase 2 Review Sheet")
    lines.append("")
    lines.append(
        f"> Status: **{approved} of {total} approved.** "
        f"{len(pending)} sentence(s) still need a decision."
    )
    lines.append(">")
    lines.append(
        "> The caption on every screen size uses the `short` form. The full "
        "`text` appears only in the **Why This Mood?** detail view."
    )
    lines.append(">")
    lines.append(
        "> Approve by replying in chat (e.g. \"approve all\", \"approve resting + "
        "prime\", or list IDs to change), or edit `approved` to `true` in the "
        "JSON."
    )
    lines.append("")

    if pending:
        lines.append("### Pending approval")
        lines.append("")
        lines.append("| ID | Full sentence | Caption |")
        lines.append("|---|---|---|")
        for entry in pending:
            lines.append(
                f"| {entry['id']} | {cell(entry['text'])} | {cell(entry['short'])} |"
            )
        lines.append("")

    lines.append("## How the sentence is chosen")
    lines.append("")
    lines.append(
        "1. Compute `stressDelta = stress − meanStress` and "
        "`bbDelta = bb − meanBB`."
    )
    lines.append(
        "2. Use the `both` templates when both deltas are meaningful and "
        "comparable in standard-deviation units."
    )
    lines.append(
        "3. Otherwise pick the **dominant axis**: whichever delta is larger in "
        "standard-deviation units (`|delta| / spread`)."
    )
    lines.append(
        "4. Keep templates whose `emphasis` matches the chosen axis and whose "
        "`direction` matches the delta sign."
    )
    lines.append(
        "5. If nothing matches, fall back to a `neutral` template, then to a "
        "generic sentence."
    )
    lines.append(
        "6. Choose one template deterministically per bucket/day: "
        "`index = (dayKey * 48 + bucket) % candidates.size()`."
    )
    lines.append("")
    lines.append(
        "This guarantees we never say \"more relaxed\" when stress is actually "
        "above your baseline. Small deviations (<5%) fall back to `neutral`."
    )
    lines.append("")
    lines.append("## Placeholders")
    lines.append("")
    lines.append("| Placeholder | Meaning | Preview |")
    lines.append("|---|---|---|")
    lines.append("| `{stressDropPct}` | % calmer than baseline | 20 |")
    lines.append("| `{stressRisePct}` | % more stressed than baseline | 25 |")
    lines.append("| `{bbDropPct}` | % lower energy than baseline | 15 |")
    lines.append("| `{bbRisePct}` | % higher energy than baseline | 30 |")
    lines.append(
        "| `{timeOfDay}` | morning / afternoon / evening / night | morning |"
    )
    lines.append("")
    lines.append(
        "Percentages are rounded to the nearest 5 and clamped to 5–95, so no "
        "sentence can ever show `0%` or a negative number."
    )
    lines.append("")
    lines.append("## Preview examples")
    lines.append("")
    lines.append(
        "> **Detail view:** \"You're **20**% more relaxed than usual for "
        "**morning** — enjoy it!\""
    )
    lines.append(">")
    lines.append("> **Caption:** \"**20**% more relaxed — enjoy!\"")
    lines.append("")
    lines.append("---")
    lines.append("")

    for key, title in MOODS:
        entries = moods[key]
        approved_count = sum(1 for entry in entries if entry.get("approved"))
        lines.append(f"## {title}")
        lines.append("")
        lines.append(
            f"_{approved_count} of {len(entries)} approved._"
        )
        lines.append("")
        lines.append("| Approve | ID | Axis | Full sentence (detail view) | Caption (all sizes) |")
        lines.append("|---|---|---|---|---|")
        for entry in entries:
            mark = "x" if entry.get("approved") else " "
            lines.append(
                f"| [{mark}] | {entry['id']} | {axis_label(entry)} | "
                f"{cell(entry['text'])} | {cell(entry['short'])} |"
            )
        lines.append("")

    lines.append("---")
    lines.append("")
    lines.append("## Where these sentences appear — Hybrid A + C")
    lines.append("")
    lines.append(
        "The quote is the product, so the description never takes quote space."
    )
    lines.append("")
    lines.append("```")
    lines.append("┌─────────────────────────────┐")
    lines.append("│  mood label      CHAOS      │  ← photo area, top 30%")
    lines.append("│                             │")
    lines.append("│  ┌───────────────────────┐  │")
    lines.append("│  │ 20% more relaxed —    │  │  ← opaque caption plate at the")
    lines.append("│  │ enjoy!                │  │     bottom of the photo (0 quote loss)")
    lines.append("│  └───────────────────────┘  │")
    lines.append("├─────────────────────────────┤  ← divider at 30%")
    lines.append("│                             │")
    lines.append("│  \"The quote starts here     │  ← quote area unchanged:")
    lines.append("│   and scrolls with          │     top 35%, height 65%")
    lines.append("│   UP/DOWN ...\"              │")
    lines.append("│                             │")
    lines.append("└─────────────────────────────┘")
    lines.append("```")
    lines.append("")
    lines.append(
        "- **A — caption plate:** opaque near-black plate at the bottom of the "
        "photo. Connect IQ's basic `Dc` has no alpha blending, so an opaque "
        "plate is used instead of a translucent scrim."
    )
    lines.append(
        "- **C — detail view:** a **Why This Mood?** item in the Options menu "
        "opens a full-screen view with the full sentence plus current vs usual "
        "stress and battery, the same rounded percentages used by the caption, "
        "per-axis learning status, and a time-of-day plus baseline-readiness "
        "summary. The body scrolls with UP/DOWN on small displays."
    )
    lines.append(
        "- **Short everywhere:** the plate always uses the `short` form and "
        "adapts between one and two lines based on measured text width. The "
        "long `text` is never shown on the plate."
    )
    lines.append(
        "- **Stable:** the sentence is deterministic for a given mood, "
        "direction, bucket, and day, and is recomputed from the current "
        "evaluation, so it does not flicker on redraw and never shows stale "
        "numbers."
    )
    lines.append("")
    lines.append("### Special states")
    lines.append("")
    lines.append("| State | Caption plate | Detail view |")
    lines.append("|---|---|---|")
    lines.append(
        "| Normal calculated mood | The selected metric sentence | Full "
        "sentence + exact numbers |"
    )
    lines.append(
        "| Chaos roll | \"Chaos roll — not your calculated mood!\" | Explains "
        "the chaos roll; no metrics |"
    )
    lines.append(
        "| Forced mood from menu | A neutral sentence for that mood (no "
        "metrics) | Mood name + \"forced from menu\" |"
    )
    lines.append(
        "| Learning (no axis has 4 observed days) | The `learning` sentence (no "
        "comparison percentages); label shows \"Learning\" | \"Still learning "
        "your baseline\" + per-axis progress |"
    )
    lines.append(
        "| Absolute mode | A neutral sentence (no baseline comparison) | "
        "Current stress/battery only |"
    )
    lines.append("")
    lines.append("### Chaos badge")
    lines.append("")
    lines.append(
        "- Replaces the old tiny `~` in the top-right of the mood banner."
    )
    lines.append("- Text `CHAOS`, `FONT_XTINY`, orange with a dark outline.")
    lines.append(
        "- Measured with `dc.getTextWidthInPixels()`. If it would overlap the "
        "mood label on a narrow screen, the badge is hidden — the chaos caption "
        "still makes it unmistakable."
    )
    lines.append(
        "- Stays visible while the current quotes come from the chaos mood, "
        "including after **Next Quote**, and clears on the next "
        "`determineMood()`."
    )
    lines.append("")
    lines.append("---")
    lines.append("")
    lines.append("## Validation")
    lines.append("")

    all_entries = [entry for entries in moods.values() for entry in entries]
    max_text = max(len(entry["text"]) for entry in all_entries)
    max_short = max(len(entry["short"]) for entry in all_entries)
    unknown = sorted(
        {
            token
            for entry in all_entries
            for field in ("text", "short")
            for token in PLACEHOLDER.findall(entry[field])
            if token
            not in {
                "stressDropPct",
                "stressRisePct",
                "bbDropPct",
                "bbRisePct",
                "stress",
                "bb",
                "timeOfDay",
            }
        }
    )
    missing_bang = [
        entry["id"]
        for entry in all_entries
        if "!" not in entry["text"] or "!" not in entry["short"]
    ]
    duplicate_ids = sorted(
        {
            entry["id"]
            for entry in all_entries
            if sum(1 for other in all_entries if other["id"] == entry["id"]) > 1
        }
    )

    checks = [
        (f"{total} entries, {total // len(MOODS)} per mood.", True),
        (f"All IDs unique ({len({entry['id'] for entry in all_entries})} IDs).", not duplicate_ids),
        (f"All full sentences ≤ {MAX_TEXT} characters (max {max_text}).", max_text <= MAX_TEXT),
        (f"All captions ≤ {MAX_SHORT} characters (max {max_short}).", max_short <= MAX_SHORT),
        ("Every entry contains an exclamation mark.", not missing_bang),
        ("All placeholders are from the known set.", not unknown),
        (
            f"{approved} of {total} entries approved.",
            approved == total,
        ),
    ]
    for text, ok in checks:
        lines.append(f"- {'✅' if ok else '❌'} {text}")
    lines.append("")

    if pending:
        lines.append("## Next step")
        lines.append("")
        lines.append(
            "Approve or revise the pending sentence(s) above. Once every entry "
            "is approved, run:"
        )
        lines.append("")
        lines.append("```")
        lines.append("python scripts/build_descriptions.py")
        lines.append("```")
        lines.append("")
        lines.append(
            "That validates the copy and regenerates "
            "`source/Core/MoodDescriptions.mc`. Only `approved: true` entries "
            "are compiled into the app."
        )
        lines.append("")

    return "\n".join(lines).rstrip() + "\n"


def main() -> None:
    with SOURCE_JSON.open(encoding="utf-8") as handle:
        data = json.load(handle)

    OUTPUT_MD.write_text(render(data), encoding="utf-8", newline="\n")
    print(f"Wrote {OUTPUT_MD.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
