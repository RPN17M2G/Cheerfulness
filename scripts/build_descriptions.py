#!/usr/bin/env python3
"""Validate the phase 2 copy and generate source/Core/MoodDescriptions.mc.

Only entries with ``"approved": true`` are compiled into the app. The JSON file
stays the single source of truth; this script never edits it.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import Any, Dict, List

ROOT = Path(__file__).resolve().parent.parent
SOURCE_JSON = ROOT / "content" / "mood_descriptions.json"
OUTPUT_MC = ROOT / "source" / "Core" / "MoodDescriptions.mc"

MOOD_ORDER = ["resting", "prime", "burnout", "wired"]

EMPHASIS = {
    "stress": 0,
    "energy": 1,
    "both": 2,
    "neutral": 3,
    "learning": 4,
}
DIRECTION = {"down": 0, "up": 1, "any": 2}
ENERGY_DIRECTION = {"down": 0, "up": 1, "any": 2}

KNOWN_PLACEHOLDERS = {
    "stressDropPct",
    "stressRisePct",
    "bbDropPct",
    "bbRisePct",
    "stress",
    "bb",
    "timeOfDay",
}
METRIC_PLACEHOLDERS = KNOWN_PLACEHOLDERS - {"timeOfDay"}

MAX_TEXT = 90
MAX_SHORT = 42
MIN_APPROVED = 10
MAX_APPROVED = 20


def fail(problems: List[str]) -> None:
    print(f"{len(problems)} problem(s):", file=sys.stderr)
    for problem in problems:
        print(f"  - {problem}", file=sys.stderr)
    sys.exit(1)


def placeholders(value: str) -> set[str]:
    return set(re.findall(r"\{(\w+)\}", value))


def validate(data: Dict[str, Any]) -> None:
    problems: List[str] = []
    seen_ids: set[str] = set()

    for mood in MOOD_ORDER:
        if mood not in data.get("moods", {}):
            problems.append(f"missing mood: {mood}")
            continue

        entries = data["moods"][mood]
        approved = [entry for entry in entries if entry.get("approved") is True]

        if not MIN_APPROVED <= len(approved) <= MAX_APPROVED:
            problems.append(
                f"{mood}: {len(approved)} approved entries (need {MIN_APPROVED}-{MAX_APPROVED})"
            )

        neutral = sum(1 for entry in approved if entry.get("emphasis") == "neutral")
        learning = sum(1 for entry in approved if entry.get("emphasis") == "learning")
        if neutral < 1:
            problems.append(f"{mood}: no approved neutral entry")
        if learning != 1:
            problems.append(f"{mood}: need exactly 1 approved learning entry, got {learning}")

        for entry in entries:
            entry_id = entry.get("id", "<missing id>")
            if entry_id in seen_ids:
                problems.append(f"duplicate id: {entry_id}")
            seen_ids.add(entry_id)

            if not entry.get("approved"):
                continue

            emphasis = entry.get("emphasis")
            direction = entry.get("direction")
            if emphasis not in EMPHASIS:
                problems.append(f"{entry_id}: bad emphasis {emphasis!r}")
                continue
            if direction not in DIRECTION:
                problems.append(f"{entry_id}: bad direction {direction!r}")
                continue

            text = entry.get("text", "")
            short = entry.get("short", "")
            if not text:
                problems.append(f"{entry_id}: missing text")
            if not short:
                problems.append(f"{entry_id}: missing short")
            if len(text) > MAX_TEXT:
                problems.append(f"{entry_id}: text is {len(text)} chars (max {MAX_TEXT})")
            if len(short) > MAX_SHORT:
                problems.append(f"{entry_id}: short is {len(short)} chars (max {MAX_SHORT})")
            if "!" not in text:
                problems.append(f"{entry_id}: text has no exclamation mark")
            if "!" not in short:
                problems.append(f"{entry_id}: short has no exclamation mark")

            text_placeholders = placeholders(text)
            short_placeholders = placeholders(short)
            for field, found in (("text", text_placeholders), ("short", short_placeholders)):
                unknown = found - KNOWN_PLACEHOLDERS
                if unknown:
                    problems.append(f"{entry_id}: {field} has unknown placeholders {sorted(unknown)}")

            missing_in_text = short_placeholders - text_placeholders
            if missing_in_text:
                problems.append(
                    f"{entry_id}: short uses placeholders not in text: {sorted(missing_in_text)}"
                )

            if emphasis in ("neutral", "learning"):
                for field, found in (("text", text_placeholders), ("short", short_placeholders)):
                    metric = found & METRIC_PLACEHOLDERS
                    if metric:
                        problems.append(
                            f"{entry_id}: {field} has metric placeholders in {emphasis} copy"
                        )
                continue

            if emphasis == "stress":
                token = "stressDropPct" if direction == "down" else "stressRisePct"
                if token not in text_placeholders:
                    problems.append(f"{entry_id}: stress {direction} text is missing {{{token}}}")
                if "energyDirection" in entry:
                    problems.append(f"{entry_id}: energyDirection on stress entry")

            elif emphasis == "energy":
                token = "bbDropPct" if direction == "down" else "bbRisePct"
                if token not in text_placeholders:
                    problems.append(f"{entry_id}: energy {direction} text is missing {{{token}}}")
                if "energyDirection" in entry:
                    problems.append(f"{entry_id}: energyDirection on energy entry")

            elif emphasis == "both":
                energy_direction = entry.get("energyDirection")
                if energy_direction not in ("down", "up"):
                    problems.append(f"{entry_id}: both entry needs energyDirection down/up")
                    continue
                stress_token = "stressDropPct" if direction == "down" else "stressRisePct"
                bb_token = "bbDropPct" if energy_direction == "down" else "bbRisePct"
                if stress_token not in text_placeholders:
                    problems.append(f"{entry_id}: both text is missing {{{stress_token}}}")
                if bb_token not in text_placeholders:
                    problems.append(f"{entry_id}: both text is missing {{{bb_token}}}")

    if problems:
        fail(problems)


def mc_string(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def render_list(values: List[str], indent: int = 8) -> str:
    pad = " " * indent
    if not values:
        return "[]"
    inner = ",\n".join(f"{pad}    {value}" for value in values)
    return f"[\n{inner}\n{pad}]"


def render_nested(rows: List[List[str]], indent: int = 4) -> str:
    pad = " " * indent
    rendered_rows = []
    for row in rows:
        rendered_rows.append(render_list(row, indent + 4))
    inner = ",\n".join(f"{pad}    {row}" for row in rendered_rows)
    return f"[\n{inner}\n{pad}]"


def generate(data: Dict[str, Any]) -> str:
    texts: List[List[str]] = []
    shorts: List[List[str]] = []
    emphasis_rows: List[List[str]] = []
    direction_rows: List[List[str]] = []
    energy_rows: List[List[str]] = []

    for mood in MOOD_ORDER:
        approved = [entry for entry in data["moods"][mood] if entry.get("approved") is True]
        texts.append([mc_string(entry["text"]) for entry in approved])
        shorts.append([mc_string(entry["short"]) for entry in approved])
        emphasis_rows.append([str(EMPHASIS[entry["emphasis"]]) for entry in approved])
        direction_rows.append([str(DIRECTION[entry["direction"]]) for entry in approved])
        energy_rows.append(
            [
                str(ENERGY_DIRECTION[entry.get("energyDirection", "any")])
                for entry in approved
            ]
        )

    lines = [
        "// GENERATED FILE - do not edit by hand.",
        "// Source: content/mood_descriptions.json",
        "// Regenerate: python scripts/build_descriptions.py",
        "// Only entries with approved=true are compiled into the app.",
        "",
        "import Toybox.Lang;",
        "",
        "module CoreMoodDescriptions {",
        "    const MOOD_COUNT = 4;",
        "",
        "    const EMPHASIS_STRESS = 0;",
        "    const EMPHASIS_ENERGY = 1;",
        "    const EMPHASIS_BOTH = 2;",
        "    const EMPHASIS_NEUTRAL = 3;",
        "    const EMPHASIS_LEARNING = 4;",
        "",
        "    const DIRECTION_DOWN = 0;",
        "    const DIRECTION_UP = 1;",
        "    const DIRECTION_ANY = 2;",
        "",
        "    const TEXTS = " + render_nested(texts) + ";",
        "",
        "    const SHORTS = " + render_nested(shorts) + ";",
        "",
        "    const EMPHASIS = " + render_nested(emphasis_rows) + ";",
        "",
        "    const DIRECTION = " + render_nested(direction_rows) + ";",
        "",
        "    const ENERGY_DIRECTION = " + render_nested(energy_rows) + ";",
        "}",
        "",
    ]
    return "\n".join(lines)


def main() -> None:
    with SOURCE_JSON.open(encoding="utf-8") as handle:
        data = json.load(handle)

    validate(data)
    output = generate(data)
    OUTPUT_MC.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT_MC.write_text(output, encoding="utf-8", newline="\n")

    approved = sum(
        1
        for mood in MOOD_ORDER
        for entry in data["moods"][mood]
        if entry.get("approved") is True
    )
    print(f"Validated {approved} approved entries across {len(MOOD_ORDER)} moods.")
    print(f"Wrote {OUTPUT_MC.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
