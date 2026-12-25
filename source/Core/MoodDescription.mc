import Toybox.Lang;

// Chooses and formats the phase 2 mood description. The copy itself lives in
// the generated CoreMoodDescriptions module; this module only applies the
// rules: dominant axis, truthful direction, deterministic pick, and the special
// chaos / forced / learning / absolute states. The sentence is recomputed from
// the current snapshot on every refresh so the caption, the full sentence, and
// the "Why This Mood?" numbers always describe the same evaluation.
module CoreMoodDescription {

    const MODE_METRIC = 0;
    const MODE_NEUTRAL = 1;
    const MODE_LEARNING = 2;
    const MODE_CHAOS = 3;
    const MODE_FORCED = 4;
    const MODE_ABSOLUTE = 5;
    // A learned metric moved noticeably, but no approved sentence exists for
    // that direction in this mood. We show a neutral fallback rather than
    // mood copy that would contradict the numbers.
    const MODE_GENERIC = 6;

    const MODE_TIME = 0;
    const MODE_ABSOLUTE_SETTING = 1;

    const SNAP_STRESS = 0;
    const SNAP_MEAN_STRESS = 1;
    const SNAP_SPREAD_STRESS = 2;
    const SNAP_BB = 3;
    const SNAP_MEAN_BB = 4;
    const SNAP_SPREAD_BB = 5;
    const SNAP_CONFIDENCE = 6;
    const SNAP_BUCKET = 7;
    const SNAP_DAY = 8;
    const SNAP_MODE = 9;
    const SNAP_CONFIDENCE_STRESS = 10;
    const SNAP_CONFIDENCE_BB = 11;
    // 1 = a live reading exists, 0 = no recent sensor sample. Older snapshots
    // without these slots are treated as having readings.
    const SNAP_HAS_STRESS = 12;
    const SNAP_HAS_BB = 13;
    // 1 = the axis has at least four observed days and may show percentages.
    // Older snapshots without these slots fall back to confidence >= 1.0.
    const SNAP_READY_STRESS = 14;
    const SNAP_READY_BB = 15;

    const CHAOS_TEXT = "Chaos roll — a random perspective, not your calculated mood.";
    const CHAOS_SHORT = "Chaos roll — not your calculated mood!";
    const FALLBACK_TEXT = "Your mood is set. Keep going!";
    const FALLBACK_SHORT = "Keep going!";

    var activeText as String = "";
    var activeShort as String = "";
    var activeMode as Number = MODE_NEUTRAL;
    var activeMood as Number = 0;

    var _snapshot as Array<Numeric> = [] as Array<Numeric>;
    var _timeOfDay as String = "morning";

    // ---------------------------------------------------------------------
    // Public API
    // ---------------------------------------------------------------------

    function refresh(
        mood as Number,
        forced as Boolean,
        chaotic as Boolean,
        snapshot as Array<Numeric>
    ) as Void {
        _snapshot = snapshot;

        var bucket = _numAt(snapshot, SNAP_BUCKET, 0);
        var dayKey = _numAt(snapshot, SNAP_DAY, 0);
        var mode = _numAt(snapshot, SNAP_MODE, MODE_TIME);

        if (chaotic) {
            _set(CHAOS_TEXT, CHAOS_SHORT, MODE_CHAOS, mood, bucket, dayKey);
            return;
        }

        if (forced) {
            _setNeutral(mood, MODE_FORCED, bucket, dayKey);
            return;
        }

        if (mode == MODE_ABSOLUTE_SETTING) {
            // Absolute mode still needs live readings for its neutral caption
            // to be trustworthy. If either sensor has no recent sample, fall
            // back to a generic line instead of claiming a calm/ready state.
            if (_hasStressReading(snapshot) and _hasBBReading(snapshot)) {
                _setNeutral(mood, MODE_ABSOLUTE, bucket, dayKey);
            } else {
                _set(
                    FALLBACK_TEXT, FALLBACK_SHORT, MODE_ABSOLUTE,
                    mood, bucket, dayKey
                );
            }
            return;
        }

        if (!_hasReadyStress(snapshot) and !_hasReadyBB(snapshot)) {
            _setLearning(mood, bucket, dayKey);
            return;
        }

        if (!_computeMetric(mood, snapshot, bucket, dayKey)) {
            // A ready axis near its usual level would otherwise allow neutral
            // copy while the other axis is still collecting its first four
            // days. Show learning copy until that axis catches up.
            if (_hasPartialLearning(snapshot)) {
                _setLearning(mood, bucket, dayKey);
            } else {
                _setNeutral(mood, MODE_NEUTRAL, bucket, dayKey);
            }
        }
    }

    // Used when the user resets the learned baseline or changes a setting.
    // The sentence is always recomputed from the live snapshot on refresh, so
    // clearing only needs to drop the in-memory selection.
    function clear() as Void {
        activeText = "";
        activeShort = "";
        activeMode = MODE_NEUTRAL;
        activeMood = 0;
        _timeOfDay = "morning";
        _snapshot = [] as Array<Numeric>;
    }

    function timeOfDayForBucket(bucket as Number) as String {
        if (bucket >= 10 and bucket <= 23) {
            return "morning";
        }
        if (bucket >= 24 and bucket <= 33) {
            return "afternoon";
        }
        if (bucket >= 34 and bucket <= 43) {
            return "evening";
        }
        return "night";
    }

    // The main screen banner shows the mood label normally, but while no axis
    // has four observed days yet the label is replaced with "Learning" so the
    // bold word never implies more certainty than the baseline supports.
    function displayMoodLabel(mood as Number) as String {
        if (activeMode == MODE_LEARNING) {
            return "Learning";
        }
        if (mood >= 0 and mood < CoreMood.LABELS.size()) {
            return CoreMood.LABELS[mood] as String;
        }
        return "";
    }

    // Nearest-5 percentage, clamped to 5-95 so a sentence never shows 0% or a
    // negative number.
    function roundedPct(delta as Float, baseline as Float) as Number {
        var base = baseline;
        if (base < 0.0f) {
            base = -base;
        }
        if (base < 1.0f) {
            base = 1.0f;
        }

        var absolute = delta < 0.0f ? -delta : delta;
        var raw = (absolute / base) * 100.0f;
        var rounded = ((raw + 2.5f) / 5.0f).toNumber() * 5;

        if (rounded < 5) {
            rounded = 5;
        }
        if (rounded > 95) {
            rounded = 95;
        }
        return rounded;
    }

    function formatText(
        template as String,
        stressPct as Number,
        bbPct as Number,
        timeOfDay as String
    ) as String {
        var result = template;
        var stressValue = stressPct.toString();
        var bbValue = bbPct.toString();

        result = _replace(result, "{stressDropPct}", stressValue);
        result = _replace(result, "{stressRisePct}", stressValue);
        result = _replace(result, "{bbDropPct}", bbValue);
        result = _replace(result, "{bbRisePct}", bbValue);
        result = _replace(result, "{stress}", stressValue);
        result = _replace(result, "{bb}", bbValue);
        result = _replace(result, "{timeOfDay}", timeOfDay);
        return result;
    }

    // Exposed for the unit tests. Returns the chosen index in the mood's
    // generated arrays, or -1 when no approved template matches.
    function selectIndex(
        mood as Number,
        emphasis as Number,
        direction as Number,
        energyDirection as Number,
        bucket as Number,
        dayKey as Number
    ) as Number {
        if (mood < 0 or mood >= CoreMoodDescriptions.MOOD_COUNT) {
            return -1;
        }

        var texts = CoreMoodDescriptions.TEXTS[mood] as Array<String>;
        var emphasisList = CoreMoodDescriptions.EMPHASIS[mood] as Array<Number>;
        var directionList = CoreMoodDescriptions.DIRECTION[mood] as Array<Number>;
        var energyList = CoreMoodDescriptions.ENERGY_DIRECTION[mood] as Array<Number>;

        if (texts == null or emphasisList == null or
            directionList == null or energyList == null) {
            return -1;
        }

        var matches = [] as Array<Number>;

        for (var index = 0; index < texts.size(); index++) {
            if (emphasisList[index] != emphasis) {
                continue;
            }

            if (emphasis == CoreMoodDescriptions.EMPHASIS_NEUTRAL or
                emphasis == CoreMoodDescriptions.EMPHASIS_LEARNING) {
                matches.add(index);
            } else if (emphasis == CoreMoodDescriptions.EMPHASIS_BOTH) {
                if (directionList[index] == direction and
                    energyList[index] == energyDirection) {
                    matches.add(index);
                }
            } else if (directionList[index] == direction) {
                matches.add(index);
            }
        }

        if (matches.size() == 0) {
            return -1;
        }

        var seed = (dayKey * 48 + bucket) % matches.size();
        if (seed < 0) {
            seed += matches.size();
        }
        return matches[seed];
    }

    // Lines shown under the full sentence in "Why This Mood?". The metric
    // percentages are computed with the same helper and snapshot as the caption,
    // so the two can never disagree.
    function detailLines() as Array<String> {
        var lines = [] as Array<String>;
        var snapshot = _snapshot;

        if (activeMode == MODE_CHAOS) {
            lines.add("This quote came from a chaos roll.");
            lines.add("Your calculated mood returns next time.");
        } else if (activeMode == MODE_FORCED) {
            lines.add("Mood set from the menu.");
            lines.add("Metrics are not used for this quote.");
        } else if (activeMode == MODE_LEARNING) {
            lines.add("Still learning your baseline.");
            lines.add(_metricLine(
                "Stress", snapshot,
                SNAP_STRESS, SNAP_MEAN_STRESS, _stressConfidence(snapshot),
                _hasReadyStress(snapshot), _hasStressReading(snapshot)
            ));
            lines.add(_metricLine(
                "Battery", snapshot,
                SNAP_BB, SNAP_MEAN_BB, _bbConfidence(snapshot),
                _hasReadyBB(snapshot), _hasBBReading(snapshot)
            ));
            lines.add("Keep opening the widget over a few days.");
        } else if (activeMode == MODE_ABSOLUTE) {
            lines.add("Absolute mode — no personal baseline.");
            lines.add(
                "Stress " +
                _valueOrDash(snapshot, SNAP_STRESS, _hasStressReading(snapshot)) +
                " · Battery " +
                _valueOrDash(snapshot, SNAP_BB, _hasBBReading(snapshot))
            );
        } else {
            lines.add(_metricLine(
                "Stress", snapshot,
                SNAP_STRESS, SNAP_MEAN_STRESS, _stressConfidence(snapshot),
                _hasReadyStress(snapshot), _hasStressReading(snapshot)
            ));
            lines.add(_metricLine(
                "Battery", snapshot,
                SNAP_BB, SNAP_MEAN_BB, _bbConfidence(snapshot),
                _hasReadyBB(snapshot), _hasBBReading(snapshot)
            ));
            lines.add(_timeOfDay + " · " + _baselineStatus(snapshot));
        }

        return lines;
    }

    // ---------------------------------------------------------------------
    // Selection
    // ---------------------------------------------------------------------

    function _computeMetric(
        mood as Number,
        snapshot as Array<Numeric>,
        bucket as Number,
        dayKey as Number
    ) as Boolean {
        var stress = _floatAt(snapshot, SNAP_STRESS, 0.0f);
        var meanStress = _floatAt(snapshot, SNAP_MEAN_STRESS, 0.0f);
        var spreadStress = _spread(_floatAt(snapshot, SNAP_SPREAD_STRESS, 5.0f));
        var bodyBattery = _floatAt(snapshot, SNAP_BB, 0.0f);
        var meanBB = _floatAt(snapshot, SNAP_MEAN_BB, 0.0f);
        var spreadBB = _spread(_floatAt(snapshot, SNAP_SPREAD_BB, 5.0f));

        var stressDelta = stress - meanStress;
        var bbDelta = bodyBattery - meanBB;
        var stressKnown = _hasStressReading(snapshot);
        var bbKnown = _hasBBReading(snapshot);
        var stressReady = _hasReadyStress(snapshot);
        var bbReady = _hasReadyBB(snapshot);
        // An axis only makes a percentage claim when it has a full baseline
        // (four observed days) and a live reading. A partial baseline or a
        // missing sensor sample is never treated as a baseline match.
        var stressUsable = stressReady and stressKnown;
        var bbUsable = bbReady and bbKnown;
        var stressRaw = stressUsable
            ? _rawPct(stressDelta, meanStress)
            : 0.0f;
        var bbRaw = bbUsable
            ? _rawPct(bbDelta, meanBB)
            : 0.0f;

        // Too close to the baseline to claim a direction. Neutral copy wins
        // only when both live readings exist; otherwise a calm/ready claim
        // could be made about a metric we cannot see.
        if (stressRaw < CoreMoodModel.NOTABLE_PCT and
            bbRaw < CoreMoodModel.NOTABLE_PCT) {
            if (!stressKnown or !bbKnown) {
                return _setGeneric(mood, bucket, dayKey);
            }
            return false;
        }

        var stressPct = stressUsable
            ? roundedPct(stressDelta, meanStress)
            : 0;
        var bbPct = bbUsable
            ? roundedPct(bbDelta, meanBB)
            : 0;
        var stressDirection = stressDelta >= 0.0f
            ? CoreMoodDescriptions.DIRECTION_UP
            : CoreMoodDescriptions.DIRECTION_DOWN;
        var bbDirection = bbDelta >= 0.0f
            ? CoreMoodDescriptions.DIRECTION_UP
            : CoreMoodDescriptions.DIRECTION_DOWN;
        var stressZ = _abs(stressDelta) / spreadStress;
        var bbZ = _abs(bbDelta) / spreadBB;
        var time = timeOfDayForBucket(bucket);

        // Use the "both" copy when both axes are meaningful and comparable.
        if (stressRaw >= CoreMoodModel.NOTABLE_PCT and
            bbRaw >= CoreMoodModel.NOTABLE_PCT and
            _min(stressZ, bbZ) >= 0.5f * _max(stressZ, bbZ)) {
            var bothIndex = selectIndex(
                mood,
                CoreMoodDescriptions.EMPHASIS_BOTH,
                stressDirection,
                bbDirection,
                bucket,
                dayKey
            );
            if (bothIndex >= 0) {
                _apply(
                    mood, bothIndex, stressPct, bbPct, time,
                    MODE_METRIC, bucket, dayKey
                );
                return true;
            }
        }

        // Otherwise use the dominant axis by standard-deviation units.
        var emphasis = CoreMoodDescriptions.EMPHASIS_STRESS;
        var direction = stressDirection;

        if (stressRaw < CoreMoodModel.NOTABLE_PCT) {
            emphasis = CoreMoodDescriptions.EMPHASIS_ENERGY;
            direction = bbDirection;
        } else if (bbRaw >= CoreMoodModel.NOTABLE_PCT and bbZ > stressZ) {
            emphasis = CoreMoodDescriptions.EMPHASIS_ENERGY;
            direction = bbDirection;
        }

        var index = selectIndex(
            mood, emphasis, direction,
            CoreMoodDescriptions.DIRECTION_ANY,
            bucket, dayKey
        );
        if (index < 0) {
            // The dominant axis moved in a direction this mood has no approved
            // sentence for. Prefer the other axis if it also moved noticeably
            // and has matching copy; otherwise use the truthful generic line
            // instead of neutral copy that would contradict the numbers.
            var altEmphasis = emphasis == CoreMoodDescriptions.EMPHASIS_STRESS
                ? CoreMoodDescriptions.EMPHASIS_ENERGY
                : CoreMoodDescriptions.EMPHASIS_STRESS;
            var altRaw = altEmphasis == CoreMoodDescriptions.EMPHASIS_STRESS
                ? stressRaw
                : bbRaw;
            var altDirection = altEmphasis == CoreMoodDescriptions.EMPHASIS_STRESS
                ? stressDirection
                : bbDirection;
            if (altRaw >= CoreMoodModel.NOTABLE_PCT) {
                index = selectIndex(
                    mood, altEmphasis, altDirection,
                    CoreMoodDescriptions.DIRECTION_ANY,
                    bucket, dayKey
                );
            }
        }
        if (index < 0) {
            return _setGeneric(mood, bucket, dayKey);
        }

        _apply(
            mood, index, stressPct, bbPct, time,
            MODE_METRIC, bucket, dayKey
        );
        return true;
    }

    function _setGeneric(
        mood as Number,
        bucket as Number,
        dayKey as Number
    ) as Boolean {
        _set(
            FALLBACK_TEXT, FALLBACK_SHORT, MODE_GENERIC,
            mood, bucket, dayKey
        );
        return true;
    }

    function _setNeutral(
        mood as Number,
        mode as Number,
        bucket as Number,
        dayKey as Number
    ) as Boolean {
        var index = selectIndex(
            mood,
            CoreMoodDescriptions.EMPHASIS_NEUTRAL,
            CoreMoodDescriptions.DIRECTION_ANY,
            CoreMoodDescriptions.DIRECTION_ANY,
            bucket,
            dayKey
        );

        if (index < 0) {
            _set(
                FALLBACK_TEXT, FALLBACK_SHORT, mode,
                mood, bucket, dayKey
            );
            return false;
        }

        _apply(
            mood, index, 0, 0, timeOfDayForBucket(bucket),
            mode, bucket, dayKey
        );
        return true;
    }

    function _setLearning(
        mood as Number,
        bucket as Number,
        dayKey as Number
    ) as Boolean {
        var index = selectIndex(
            mood,
            CoreMoodDescriptions.EMPHASIS_LEARNING,
            CoreMoodDescriptions.DIRECTION_ANY,
            CoreMoodDescriptions.DIRECTION_ANY,
            bucket,
            dayKey
        );

        if (index < 0) {
            return _setNeutral(
                mood, MODE_NEUTRAL, bucket, dayKey
            );
        }

        _apply(
            mood, index, 0, 0, timeOfDayForBucket(bucket),
            MODE_LEARNING, bucket, dayKey
        );
        return true;
    }

    function _apply(
        mood as Number,
        index as Number,
        stressPct as Number,
        bbPct as Number,
        time as String,
        mode as Number,
        bucket as Number,
        dayKey as Number
    ) as Void {
        var texts = CoreMoodDescriptions.TEXTS[mood] as Array<String>;
        var shorts = CoreMoodDescriptions.SHORTS[mood] as Array<String>;

        if (texts == null or shorts == null or
            index < 0 or index >= texts.size() or index >= shorts.size()) {
            _set(
                FALLBACK_TEXT, FALLBACK_SHORT, mode,
                mood, bucket, dayKey
            );
            return;
        }

        var longText = formatText(texts[index], stressPct, bbPct, time);
        var shortText = formatText(shorts[index], stressPct, bbPct, time);
        _set(longText, shortText, mode, mood, bucket, dayKey);
    }

    function _set(
        longText as String,
        shortText as String,
        mode as Number,
        mood as Number,
        bucket as Number,
        dayKey as Number
    ) as Void {
        activeText = longText;
        activeShort = shortText;
        activeMode = mode;
        activeMood = mood;
        _timeOfDay = timeOfDayForBucket(bucket);
    }

    // ---------------------------------------------------------------------
    // Detail formatting
    // ---------------------------------------------------------------------

    // One metric row for the detail view. The displayed values are rounded to
    // whole points and the percentage uses the exact same roundedPct() result
    // as the caption. Below 5% (what the caption treats as neutral) it says
    // "near usual" instead of inventing a percentage.
    function _metricLine(
        label as String,
        snapshot as Array<Numeric>,
        valueIndex as Number,
        meanIndex as Number,
        confidence as Float,
        ready as Boolean,
        hasReading as Boolean
    ) as String {
        if (!hasReading) {
            return label + " — · no current reading";
        }
        var value = _floatAt(snapshot, valueIndex, 0.0f);
        var rounded = _roundValue(value).toString();
        if (confidence <= 0.0f) {
            return label + " " + rounded + " · no baseline yet";
        }
        // Four observed days are required before we compare against "usual".
        // Before that, show the live reading and per-axis learning progress.
        if (!ready) {
            var progress = _roundValue(confidence * 100.0f).toString();
            return label + " " + rounded + " · learning " + progress + "%";
        }

        var mean = _floatAt(snapshot, meanIndex, 0.0f);
        var delta = value - mean;
        var raw = _rawPct(delta, mean);
        var meanText = _roundValue(mean).toString();
        if (raw < CoreMoodModel.NOTABLE_PCT) {
            return label + " " + rounded + " / usual " + meanText + ": near usual";
        }

        var pct = roundedPct(delta, mean);
        var sign = delta >= 0.0f ? "+" : "-";
        return label + " " + rounded + " / usual " + meanText + ": " +
            sign + pct.toString() + "%";
    }

    function _baselineStatus(snapshot as Array<Numeric>) as String {
        var stressReady = _hasReadyStress(snapshot);
        var bbReady = _hasReadyBB(snapshot);
        if (stressReady and bbReady) {
            return "both baselines ready";
        }
        if (stressReady) {
            return "stress baseline ready";
        }
        if (bbReady) {
            return "battery baseline ready";
        }
        return "baseline still learning";
    }

    // ---------------------------------------------------------------------
    // Small helpers
    // ---------------------------------------------------------------------

    function _hasStressReading(snapshot as Array<Numeric>) as Boolean {
        if (snapshot.size() <= SNAP_HAS_STRESS) {
            return true;
        }
        return _numAt(snapshot, SNAP_HAS_STRESS, 1) > 0;
    }

    function _hasBBReading(snapshot as Array<Numeric>) as Boolean {
        if (snapshot.size() <= SNAP_HAS_BB) {
            return true;
        }
        return _numAt(snapshot, SNAP_HAS_BB, 1) > 0;
    }

    function _hasReadyStress(snapshot as Array<Numeric>) as Boolean {
        if (snapshot.size() <= SNAP_READY_STRESS) {
            return _stressConfidence(snapshot) >= 1.0f;
        }
        return _numAt(snapshot, SNAP_READY_STRESS, 0) > 0;
    }

    function _hasReadyBB(snapshot as Array<Numeric>) as Boolean {
        if (snapshot.size() <= SNAP_READY_BB) {
            return _bbConfidence(snapshot) >= 1.0f;
        }
        return _numAt(snapshot, SNAP_READY_BB, 0) > 0;
    }

    function _hasPartialLearning(snapshot as Array<Numeric>) as Boolean {
        var stressPartial = _stressConfidence(snapshot) > 0.0f and
            !_hasReadyStress(snapshot);
        var bbPartial = _bbConfidence(snapshot) > 0.0f and
            !_hasReadyBB(snapshot);
        return stressPartial or bbPartial;
    }

    function _valueOrDash(
        snapshot as Array<Numeric>,
        index as Number,
        hasReading as Boolean
    ) as String {
        if (!hasReading) {
            return "—";
        }
        return _roundValue(_floatAt(snapshot, index, 0.0f)).toString();
    }

    function _stressConfidence(snapshot as Array<Numeric>) as Float {
        if (snapshot.size() > SNAP_CONFIDENCE_STRESS) {
            return _floatAt(
                snapshot, SNAP_CONFIDENCE_STRESS,
                _floatAt(snapshot, SNAP_CONFIDENCE, 0.0f)
            );
        }
        return _floatAt(snapshot, SNAP_CONFIDENCE, 0.0f);
    }

    function _bbConfidence(snapshot as Array<Numeric>) as Float {
        if (snapshot.size() > SNAP_CONFIDENCE_BB) {
            return _floatAt(
                snapshot, SNAP_CONFIDENCE_BB,
                _floatAt(snapshot, SNAP_CONFIDENCE, 0.0f)
            );
        }
        return _floatAt(snapshot, SNAP_CONFIDENCE, 0.0f);
    }

    function _roundValue(value as Float) as Number {
        if (value >= 0.0f) {
            return (value + 0.5f).toNumber();
        }
        return (value - 0.5f).toNumber();
    }

    function _replace(source as String, token as String, value as String) as String {
        var result = "";
        var remainder = source;
        var position = remainder.find(token);

        while (position != null) {
            result += remainder.substring(0, position);
            result += value;
            remainder = remainder.substring(
                position + token.length(), remainder.length()
            );
            position = remainder.find(token);
        }

        result += remainder;
        return result;
    }

    function _rawPct(delta as Float, baseline as Float) as Float {
        return CoreMoodModel.relativePct(delta, baseline);
    }

    function _spread(value as Float) as Float {
        if (value < 5.0f) {
            return 5.0f;
        }
        if (value > 40.0f) {
            return 40.0f;
        }
        return value;
    }

    function _abs(value as Float) as Float {
        return value < 0.0f ? -value : value;
    }

    function _min(a as Float, b as Float) as Float {
        return a < b ? a : b;
    }

    function _max(a as Float, b as Float) as Float {
        return a > b ? a : b;
    }

    function _numAt(
        values as Array<Numeric>,
        index as Number,
        defaultValue as Number
    ) as Number {
        if (index < 0 or index >= values.size()) {
            return defaultValue;
        }
        var value = values[index];
        if (value instanceof Number) {
            return value as Number;
        }
        if (value instanceof Float) {
            return (value as Float).toNumber();
        }
        return defaultValue;
    }

    function _floatAt(
        values as Array<Numeric>,
        index as Number,
        defaultValue as Float
    ) as Float {
        if (index < 0 or index >= values.size()) {
            return defaultValue;
        }
        var value = values[index];
        if (value instanceof Float) {
            return value as Float;
        }
        if (value instanceof Number) {
            return (value as Number).toFloat();
        }
        return defaultValue;
    }
}
