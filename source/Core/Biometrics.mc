import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;

module CoreBiometrics {

    const DEFAULT_STRESS_THRESHOLD = 50;
    const BODY_BATTERY_THRESHOLD = 50;
    const CHAOS_ROLL_PERCENT = 3;
    const STRESS_WINDOW_SECONDS = 600;
    const EVALUATION_COOLDOWN_SECONDS = 300;

    const MODE_TIME = 0;
    const MODE_ABSOLUTE = 1;
    const KEY_MODE = "moodMode";
    const KEY_CAPTION = "captionOnMain";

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

    var _wasChaotic as Boolean = false;
    var _lastResult as Number = -1;
    var _lastBucket as Number = -1;
    var _lastEvalSec as Number = 0;
    var _lastSnapshot as Array<Numeric> = [] as Array<Numeric>;

    function clearCachedResult() as Void {
        _lastResult = -1;
        _lastBucket = -1;
        _lastEvalSec = 0;
        _wasChaotic = false;
    }

    function clearChaos() as Void {
        _wasChaotic = false;
    }

    function lastSnapshot() as Array<Numeric> {
        return _lastSnapshot;
    }

    function stressThreshold() as Number {
        var stored = Application.Storage.getValue("stressThreshold");
        if (stored == null) { return DEFAULT_STRESS_THRESHOLD; }
        if (stored instanceof Number) { return stored as Number; }
        if (stored instanceof String) {
            var parsed = (stored as String).toNumber();
            if (parsed != null) {
                return parsed as Number;
            }
        }
        return DEFAULT_STRESS_THRESHOLD;
    }

    function moodMode() as Number {
        var stored = Application.Storage.getValue(KEY_MODE);
        if (stored instanceof Number and (stored as Number) == MODE_ABSOLUTE) {
            return MODE_ABSOLUTE;
        }
        return MODE_TIME;
    }

    function setMoodMode(mode as Number) as Void {
        var normalized = mode == MODE_ABSOLUTE ? MODE_ABSOLUTE : MODE_TIME;
        try {
            Application.Storage.setValue(KEY_MODE, normalized);
        } catch (exception) {
            // Storage pressure must not break the UI.
        }
        clearCachedResult();
    }

    // Whether the short sentence is drawn over the photo on the main screen.
    // When off, the sentence appears only in the "Why This Mood?" detail view,
    // leaving the main screen as clean as it was before the caption existed.
    function captionOnMainScreen() as Boolean {
        var stored = Application.Storage.getValue(KEY_CAPTION);
        if (stored instanceof Boolean) {
            return stored as Boolean;
        }
        return true;
    }

    function setCaptionOnMainScreen(enabled as Boolean) as Void {
        try {
            Application.Storage.setValue(KEY_CAPTION, enabled);
        } catch (exception) {
            // Storage pressure must not break the UI.
        }
    }

    function determineMood() as Number {
        var nowSec = Time.now().value();
        var clock = System.getClockTime();
        var secOfDay = clock.hour * 3600 + clock.min * 60 + clock.sec;
        var bucket = CoreMoodModel.bucketOf(secOfDay);

        if (_lastResult >= 0 and bucket == _lastBucket and
            nowSec - _lastEvalSec < EVALUATION_COOLDOWN_SECONDS) {
            return _lastResult;
        }

        var offset = CoreMoodModel.timezoneOffset(nowSec, clock);
        var dayKey = CoreMoodModel.dayKeyOf(nowSec, offset);
        var target = CoreMood.RESTING;

        if (moodMode() == MODE_ABSOLUTE) {
            var stress = _latestStress();
            var bodyBattery = _latestBodyBattery();
            _lastSnapshot = _makeSnapshot(
                stress, 0.0f, 0.0f, bodyBattery.toFloat(), 0.0f, 0.0f,
                0.0f, 0.0f, bucket, dayKey, MODE_ABSOLUTE
            );
            target = _classifyMood(
                stress > stressThreshold().toFloat(), bodyBattery
            );
        } else {
            target = _determineTimeAwareMood(nowSec, clock, secOfDay, bucket, dayKey);
        }

        var useChaos = Math.rand() % 100 < CHAOS_ROLL_PERCENT;

        _lastResult = useChaos
            ? (target + 1 + (Math.rand() % (CoreMood.COUNT - 1))) % CoreMood.COUNT
            : target;
        _wasChaotic = useChaos;

        _lastBucket = bucket;
        _lastEvalSec = nowSec;

        CoreMoodBaseline.setLastEvaluation(target, bucket, dayKey);
        return _lastResult;
    }

    function isChaotic() as Boolean {
        return _wasChaotic;
    }

    // ---------------------------------------------------------------------
    // Time-aware classification
    // ---------------------------------------------------------------------

    function _determineTimeAwareMood(
        nowSec as Number,
        clock as System.ClockTime,
        secOfDay as Number,
        bucket as Number,
        dayKey as Number
    ) as Number {
        // Read the live values before folding history. The baseline scan skips
        // the current bucket, so the two steps cannot contaminate each other.
        var stress = CoreMoodBaseline.currentStress(nowSec);
        var bodyBattery = CoreMoodBaseline.currentBodyBattery(nowSec);

        CoreMoodBaseline.refresh(nowSec, clock, bucket);
        var base = CoreMoodBaseline.resolve(secOfDay);

        // base = [meanStress, varianceStress, confidenceStress,
        //         meanBB, varianceBB, confidenceBB]
        // Each axis falls back on its own: a learned stress baseline must not
        // make an unlearned body battery baseline look real, or vice versa.
        var fallbackStress = base[2] > 0.0f
            ? base[0]
            : stressThreshold().toFloat();
        var fallbackBodyBattery = base[5] > 0.0f
            ? base[3]
            : BODY_BATTERY_THRESHOLD.toFloat();

        var currentStress = stress != null ? stress : fallbackStress;
        var currentBodyBattery = bodyBattery != null ? bodyBattery : fallbackBodyBattery;

        _lastSnapshot = _makeSnapshot(
            currentStress, base[0], CoreMoodModel.spreadFor(base[1]),
            currentBodyBattery, base[3], CoreMoodModel.spreadFor(base[4]),
            base[2], base[5], bucket, dayKey, MODE_TIME
        );

        var last = CoreMoodBaseline.lastEvaluation();

        var result = CoreMoodModel.classify(
            currentStress,
            currentBodyBattery,
            base[0],
            base[1],
            base[3],
            base[4],
            base[2],
            base[5],
            bucket,
            last[0],
            last[1],
            last[2],
            dayKey,
            stressThreshold().toFloat()
        );

        return result[0] as Number;
    }

    // ---------------------------------------------------------------------
    // Absolute (legacy) classification
    // ---------------------------------------------------------------------

    function _latestStress() as Float {
        try {
            var iterator = SensorHistory.getStressHistory({});
            if (iterator == null) {
                return stressThreshold().toFloat();
            }

            var total = 0f;
            var count = 0;
            var cutoff = Time.now().value() - STRESS_WINDOW_SECONDS;

            var sample = iterator.next();
            while (sample != null) {
                var timestamp = sample.when.value();
                if (timestamp < cutoff) { break; }

                var value = sample.data;
                if (value != null) {
                    total += value;
                    count++;
                }
                sample = iterator.next();
            }

            if (count == 0) {
                return stressThreshold().toFloat();
            }

            return total / count;

        } catch (exception) {
            return stressThreshold().toFloat();
        }
    }

    function _isStressHigh() as Boolean {
        return _latestStress() > stressThreshold().toFloat();
    }

    function _makeSnapshot(
        stress as Float,
        meanStress as Float,
        spreadStress as Float,
        bodyBattery as Float,
        meanBB as Float,
        spreadBB as Float,
        confidenceStress as Float,
        confidenceBB as Float,
        bucket as Number,
        dayKey as Number,
        mode as Number
    ) as Array<Numeric> {
        var result = [] as Array<Numeric>;
        result.add(stress);
        result.add(meanStress);
        result.add(spreadStress);
        result.add(bodyBattery);
        result.add(meanBB);
        result.add(spreadBB);
        result.add(confidenceStress);
        result.add(bucket);
        result.add(dayKey);
        result.add(mode);
        result.add(confidenceBB);
        return result;
    }

    function _latestBodyBattery() as Number {
        try {
            var iterator = SensorHistory.getBodyBatteryHistory({:period => 1});
            var sample = iterator.next();

            if (sample == null) { return BODY_BATTERY_THRESHOLD; }

            var dataValue = sample.data;
            return dataValue == null ? BODY_BATTERY_THRESHOLD : dataValue.toNumber();

        } catch (exception) {
            return BODY_BATTERY_THRESHOLD;
        }
    }

    // Encodes the mood classification as a 2-bit integer where the bits represent
    // stress and body battery. Wired(3) Prime(1) Burnout(2) Resting(0)
    function _classifyMood(isStressHigh as Boolean, latestBodyBattery as Number) as Number {
        var moodBits = 0;

        if (isStressHigh) {
            moodBits += 2;
        }
        if (latestBodyBattery > BODY_BATTERY_THRESHOLD) {
            moodBits += 1;
        }

        return moodBits;
    }
}
