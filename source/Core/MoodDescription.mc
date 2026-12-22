import Toybox.Application;
import Toybox.Lang;

// Chooses, formats, and persists the phase 2 mood description. The copy itself
// lives in the generated CoreMoodDescriptions module; this module only applies
// the rules: dominant axis, truthful direction, deterministic pick, and the
// special chaos / forced / learning / absolute states.
module CoreMoodDescription {

    const MODE_METRIC = 0;
    const MODE_NEUTRAL = 1;
    const MODE_LEARNING = 2;
    const MODE_CHAOS = 3;
    const MODE_FORCED = 4;
    const MODE_ABSOLUTE = 5;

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
    const SNAP_CONFIDENCE_BB = 10;

    // Version 3: hourly buckets and per-metric confidence in the snapshot.
    const VERSION = 3;

    // A percentage is only claimed for an axis whose baseline has been
    // observed on at least two days (confidence 0.5), and only when the
    // difference is at least this many points. Below that, neutral or
    // learning copy is used instead of a confident-sounding number derived
    // from a single day.
    const MIN_METRIC_CONFIDENCE = 0.5f;
    const MIN_METRIC_DELTA = 5.0f;

    const KEY_VERSION = "moodDescVersion";
    const KEY_LONG = "moodDescLong";
    const KEY_SHORT = "moodDescShort";
    const KEY_MODE = "moodDescMode";
    const KEY_MOOD = "moodDescMood";
    const KEY_BUCKET = "moodDescBucket";
    const KEY_DAY = "moodDescDay";
    const KEY_FORCED = "moodDescForced";
    const KEY_CHAOS = "moodDescChaos";
    const KEY_TIME = "moodDescTime";
    const KEY_STRESS = "moodDescStress";
    const KEY_MEAN_STRESS = "moodDescMeanStress";
    const KEY_BB = "moodDescBB";
    const KEY_MEAN_BB = "moodDescMeanBB";
    const KEY_CONFIDENCE = "moodDescConfidence";
    const KEY_CONFIDENCE_BB = "moodDescConfidenceBB";
    const KEY_SNAPSHOT_MODE = "moodDescSnapshotMode";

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

        if (_restore(mood, forced, chaotic, bucket, dayKey)) {
            return;
        }

        if (chaotic) {
            _set(
                CHAOS_TEXT, CHAOS_SHORT, MODE_CHAOS,
                mood, bucket, dayKey, forced, true
            );
            return;
        }

        if (forced) {
            _setNeutral(mood, MODE_FORCED, bucket, dayKey, true, false);
            return;
        }

        if (mode == MODE_ABSOLUTE_SETTING) {
            _setNeutral(mood, MODE_ABSOLUTE, bucket, dayKey, false, false);
            return;
        }

        if (_floatAt(snapshot, SNAP_CONFIDENCE, 0.0f) < MIN_METRIC_CONFIDENCE and
            _floatAt(snapshot, SNAP_CONFIDENCE_BB, 0.0f) < MIN_METRIC_CONFIDENCE) {
            _setLearning(mood, bucket, dayKey);
            return;
        }

        if (!_computeMetric(mood, snapshot, bucket, dayKey)) {
            _setNeutral(mood, MODE_NEUTRAL, bucket, dayKey, false, false);
        }
    }

    // Used when the user resets the learned baseline or changes a setting.
    function clear() as Void {
        _writeNumber(KEY_VERSION, 0);
        activeText = "";
        activeShort = "";
        activeMode = MODE_NEUTRAL;
        activeMood = 0;
        _timeOfDay = "morning";
        _snapshot = [] as Array<Numeric>;
    }

    // Wording only. The baseline itself is per hour; this label never
    // decides what a reading is compared against.
    function timeOfDayForBucket(bucket as Number) as String {
        if (bucket >= 5 and bucket <= 11) {
            return "morning";
        }
        if (bucket >= 12 and bucket <= 16) {
            return "afternoon";
        }
        if (bucket >= 17 and bucket <= 21) {
            return "evening";
        }
        return "night";
    }

    // Percentage-point difference from the baseline, rounded to the nearest
    // 5 and clamped to 5-95 so a sentence never shows 0% or a negative
    // number.
    //
    // Stress and body battery are already percentages on a 0-100 scale, so
    // the difference between the current value and the baseline *is* the
    // percentage difference. Dividing by the baseline instead made the
    // number explode whenever the baseline was low: stress of 30 against a
    // usual 15 read as "95% more tension", and body battery of 40 against a
    // usual 20 as "95% more charge", for what is a 15-20 point difference.
    function roundedPct(delta as Float) as Number {
        var absolute = delta < 0.0f ? -delta : delta;
        var rounded = ((absolute + 2.5f) / 5.0f).toNumber() * 5;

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

        var seed = (dayKey * 24 + bucket) % matches.size();
        if (seed < 0) {
            seed += matches.size();
        }
        return matches[seed];
    }

    function timeOfDay() as String {
        return _timeOfDay;
    }

    function snapshot() as Array<Numeric> {
        return _snapshot;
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
        var confidenceStress = _floatAt(snapshot, SNAP_CONFIDENCE, 0.0f);
        var confidenceBB = _floatAt(snapshot, SNAP_CONFIDENCE_BB, 0.0f);

        // An axis only gets a percentage when its own baseline is learned
        // enough and the difference is big enough to claim a direction.
        var stressUsable = confidenceStress >= MIN_METRIC_CONFIDENCE and
            _abs(stressDelta) >= MIN_METRIC_DELTA;
        var bbUsable = confidenceBB >= MIN_METRIC_CONFIDENCE and
            _abs(bbDelta) >= MIN_METRIC_DELTA;

        if (!stressUsable and !bbUsable) {
            return false;
        }

        var stressPct = roundedPct(stressDelta);
        var bbPct = roundedPct(bbDelta);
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
        if (stressUsable and bbUsable and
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
                    MODE_METRIC, bucket, dayKey, false, false
                );
                return true;
            }
        }

        // Otherwise use the dominant usable axis by standard-deviation units.
        var emphasis = CoreMoodDescriptions.EMPHASIS_STRESS;
        var direction = stressDirection;

        if (!stressUsable or (bbUsable and bbZ > stressZ)) {
            emphasis = CoreMoodDescriptions.EMPHASIS_ENERGY;
            direction = bbDirection;
        }

        var index = selectIndex(
            mood, emphasis, direction,
            CoreMoodDescriptions.DIRECTION_ANY,
            bucket, dayKey
        );
        if (index < 0) {
            return false;
        }

        _apply(
            mood, index, stressPct, bbPct, time,
            MODE_METRIC, bucket, dayKey, false, false
        );
        return true;
    }

    function _setNeutral(
        mood as Number,
        mode as Number,
        bucket as Number,
        dayKey as Number,
        forced as Boolean,
        chaotic as Boolean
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
                mood, bucket, dayKey, forced, chaotic
            );
            return false;
        }

        _apply(
            mood, index, 0, 0, timeOfDayForBucket(bucket),
            mode, bucket, dayKey, forced, chaotic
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
                mood, MODE_NEUTRAL, bucket, dayKey, false, false
            );
        }

        _apply(
            mood, index, 0, 0, timeOfDayForBucket(bucket),
            MODE_LEARNING, bucket, dayKey, false, false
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
        dayKey as Number,
        forced as Boolean,
        chaotic as Boolean
    ) as Void {
        var texts = CoreMoodDescriptions.TEXTS[mood] as Array<String>;
        var shorts = CoreMoodDescriptions.SHORTS[mood] as Array<String>;

        if (texts == null or shorts == null or
            index < 0 or index >= texts.size() or index >= shorts.size()) {
            _set(
                FALLBACK_TEXT, FALLBACK_SHORT, mode,
                mood, bucket, dayKey, forced, chaotic
            );
            return;
        }

        var longText = formatText(texts[index], stressPct, bbPct, time);
        var shortText = formatText(shorts[index], stressPct, bbPct, time);
        _set(longText, shortText, mode, mood, bucket, dayKey, forced, chaotic);
    }

    // ---------------------------------------------------------------------
    // Persistence
    // ---------------------------------------------------------------------

    function _set(
        longText as String,
        shortText as String,
        mode as Number,
        mood as Number,
        bucket as Number,
        dayKey as Number,
        forced as Boolean,
        chaotic as Boolean
    ) as Void {
        activeText = longText;
        activeShort = shortText;
        activeMode = mode;
        activeMood = mood;
        _timeOfDay = timeOfDayForBucket(bucket);

        _writeString(KEY_LONG, longText);
        _writeString(KEY_SHORT, shortText);
        _writeNumber(KEY_MODE, mode);
        _writeNumber(KEY_MOOD, mood);
        _writeNumber(KEY_BUCKET, bucket);
        _writeNumber(KEY_DAY, dayKey);
        _writeBoolean(KEY_FORCED, forced);
        _writeBoolean(KEY_CHAOS, chaotic);
        _writeString(KEY_TIME, _timeOfDay);

        _writeFloat(KEY_STRESS, _floatAt(_snapshot, SNAP_STRESS, 0.0f));
        _writeFloat(KEY_MEAN_STRESS, _floatAt(_snapshot, SNAP_MEAN_STRESS, 0.0f));
        _writeFloat(KEY_BB, _floatAt(_snapshot, SNAP_BB, 0.0f));
        _writeFloat(KEY_MEAN_BB, _floatAt(_snapshot, SNAP_MEAN_BB, 0.0f));
        _writeFloat(KEY_CONFIDENCE, _floatAt(_snapshot, SNAP_CONFIDENCE, 0.0f));
        _writeFloat(KEY_CONFIDENCE_BB, _floatAt(_snapshot, SNAP_CONFIDENCE_BB, 0.0f));
        _writeNumber(KEY_SNAPSHOT_MODE, _numAt(_snapshot, SNAP_MODE, MODE_TIME));

        _writeNumber(KEY_VERSION, VERSION);
    }

    function _restore(
        mood as Number,
        forced as Boolean,
        chaotic as Boolean,
        bucket as Number,
        dayKey as Number
    ) as Boolean {
        if (_readNumber(KEY_VERSION, 0) != VERSION) {
            return false;
        }
        if (_readNumber(KEY_MOOD, -1) != mood) {
            return false;
        }
        if (_readNumber(KEY_BUCKET, -1) != bucket) {
            return false;
        }
        if (_readNumber(KEY_DAY, -1) != dayKey) {
            return false;
        }
        if (_readBoolean(KEY_FORCED, false) != forced) {
            return false;
        }
        if (_readBoolean(KEY_CHAOS, false) != chaotic) {
            return false;
        }

        var longText = _readString(KEY_LONG, "");
        var shortText = _readString(KEY_SHORT, "");
        if (longText.length() == 0 or shortText.length() == 0) {
            return false;
        }

        activeText = longText;
        activeShort = shortText;
        activeMode = _readNumber(KEY_MODE, MODE_NEUTRAL);
        activeMood = mood;
        _timeOfDay = _readString(KEY_TIME, timeOfDayForBucket(bucket));

        // Keep the detail view truthful: restore the metrics that produced the
        // persisted sentence, not whatever the sensor reads now.
        var restored = [] as Array<Numeric>;
        restored.add(_readFloat(KEY_STRESS, 0.0f));
        restored.add(_readFloat(KEY_MEAN_STRESS, 0.0f));
        restored.add(5.0f);
        restored.add(_readFloat(KEY_BB, 0.0f));
        restored.add(_readFloat(KEY_MEAN_BB, 0.0f));
        restored.add(5.0f);
        restored.add(_readFloat(KEY_CONFIDENCE, 0.0f));
        restored.add(bucket);
        restored.add(dayKey);
        restored.add(_readNumber(KEY_SNAPSHOT_MODE, MODE_TIME));
        restored.add(_readFloat(KEY_CONFIDENCE_BB, 0.0f));
        _snapshot = restored;
        return true;
    }

    // ---------------------------------------------------------------------
    // Small helpers
    // ---------------------------------------------------------------------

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

    function _writeString(key as String, value as String) as Void {
        try {
            Application.Storage.setValue(key, value);
        } catch (exception) {
            // Storage pressure must not break the widget.
        }
    }

    function _writeNumber(key as String, value as Number) as Void {
        try {
            Application.Storage.setValue(key, value);
        } catch (exception) {
            // Storage pressure must not break the widget.
        }
    }

    function _writeFloat(key as String, value as Float) as Void {
        try {
            Application.Storage.setValue(key, value);
        } catch (exception) {
            // Storage pressure must not break the widget.
        }
    }

    function _writeBoolean(key as String, value as Boolean) as Void {
        try {
            Application.Storage.setValue(key, value);
        } catch (exception) {
            // Storage pressure must not break the widget.
        }
    }

    function _readString(key as String, defaultValue as String) as String {
        var stored = Application.Storage.getValue(key);
        if (stored instanceof String) {
            return stored as String;
        }
        return defaultValue;
    }

    function _readNumber(key as String, defaultValue as Number) as Number {
        var stored = Application.Storage.getValue(key);
        if (stored instanceof Number) {
            return stored as Number;
        }
        if (stored instanceof Float) {
            return (stored as Float).toNumber();
        }
        if (stored instanceof String) {
            var parsed = (stored as String).toNumber();
            if (parsed != null) {
                return parsed as Number;
            }
        }
        return defaultValue;
    }

    function _readFloat(key as String, defaultValue as Float) as Float {
        var stored = Application.Storage.getValue(key);
        if (stored instanceof Float) {
            return stored as Float;
        }
        if (stored instanceof Number) {
            return (stored as Number).toFloat();
        }
        return defaultValue;
    }

    function _readBoolean(key as String, defaultValue as Boolean) as Boolean {
        var stored = Application.Storage.getValue(key);
        if (stored instanceof Boolean) {
            return stored as Boolean;
        }
        return defaultValue;
    }
}
