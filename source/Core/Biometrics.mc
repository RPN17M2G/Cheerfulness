import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;

module CoreBiometrics {

    const DEFAULT_STRESS_THRESHOLD = 50;
    const BODY_BATTERY_THRESHOLD = 50;
    const CHAOS_ROLL_PERCENT = 3;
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
    const SNAP_CONFIDENCE_STRESS = 10;
    const SNAP_CONFIDENCE_BB = 11;
    const SNAP_HAS_STRESS = 12;
    const SNAP_HAS_BB = 13;
    const SNAP_READY_STRESS = 14;
    const SNAP_READY_BB = 15;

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
            var stressReading = _latestStress();
            var bbReading = _latestBodyBattery();
            var hasStress = stressReading >= 0.0f;
            var hasBB = bbReading >= 0.0f;
            var stress = hasStress ? stressReading : stressThreshold().toFloat();
            var bodyBattery = hasBB ? bbReading : BODY_BATTERY_THRESHOLD.toFloat();
            _lastSnapshot = _makeSnapshot(
                stress, 0.0f, 0.0f, bodyBattery, 0.0f, 0.0f,
                0.0f, 0.0f, bucket, dayKey, MODE_ABSOLUTE,
                hasStress, hasBB, false, false
            );
            target = _classifyMood(
                stress > stressThreshold().toFloat(), bodyBattery.toNumber()
            );
        } else {
            target = _determineTimeAwareMood(nowSec, clock, bucket, dayKey);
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
        bucket as Number,
        dayKey as Number
    ) as Number {
        // Read the live values before folding history. The baseline scan skips
        // the current bucket, so the two steps cannot contaminate each other.
        var stress = CoreMoodBaseline.currentStress(nowSec);
        var bodyBattery = CoreMoodBaseline.currentBodyBattery();

        CoreMoodBaseline.refresh(nowSec, clock, bucket);
        var base = CoreMoodBaseline.resolve(bucket);

        // base = [meanStress, varianceStress, meanBB, varianceBB,
        //         confidenceStress, confidenceBB, readyStress, readyBB]
        var stressConfidence = base[4];
        var bbConfidence = base[5];
        var stressReady = base[6] > 0.5f;
        var bbReady = base[7] > 0.5f;
        // A missing reading is not evidence of a personal-level deviation, so
        // classification falls back to the neutral absolute midpoint. The
        // snapshot flags let the UI show a dash instead of this placeholder.
        var currentStress = stress != null
            ? stress
            : stressThreshold().toFloat();
        var currentBodyBattery = bodyBattery != null
            ? bodyBattery
            : BODY_BATTERY_THRESHOLD.toFloat();

        _lastSnapshot = _makeSnapshot(
            currentStress, base[0], CoreMoodModel.spreadFor(base[1]),
            currentBodyBattery, base[2], CoreMoodModel.spreadFor(base[3]),
            stressConfidence, bbConfidence, bucket, dayKey, MODE_TIME,
            stress != null, bodyBattery != null, stressReady, bbReady
        );

        var last = CoreMoodBaseline.lastEvaluation();

        var result = CoreMoodModel.classifyAxesWithPresence(
            currentStress,
            currentBodyBattery,
            base[0],
            base[1],
            base[2],
            base[3],
            stressConfidence,
            bbConfidence,
            bucket,
            last[0],
            last[1],
            last[2],
            dayKey,
            stressThreshold().toFloat(),
            stress != null,
            bodyBattery != null
        );

        return result[0] as Number;
    }

    // ---------------------------------------------------------------------
    // Absolute (legacy) classification
    // ---------------------------------------------------------------------

    function _latestStress() as Float {
        var latest = CoreMoodBaseline.currentStress(Time.now().value());
        if (latest != null) {
            return latest as Float;
        }
        return -1.0f;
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
        stressConfidence as Float,
        bbConfidence as Float,
        bucket as Number,
        dayKey as Number,
        mode as Number,
        hasStress as Boolean,
        hasBB as Boolean,
        stressReady as Boolean,
        bbReady as Boolean
    ) as Array<Numeric> {
        var result = [] as Array<Numeric>;
        result.add(stress);
        result.add(meanStress);
        result.add(spreadStress);
        result.add(bodyBattery);
        result.add(meanBB);
        result.add(spreadBB);
        // Overall confidence kept for compatibility; captions and detail now
        // use the per-axis confidences and ready flags below.
        result.add((stressConfidence + bbConfidence) * 0.5f);
        result.add(bucket);
        result.add(dayKey);
        result.add(mode);
        result.add(stressConfidence);
        result.add(bbConfidence);
        result.add(hasStress ? 1.0f : 0.0f);
        result.add(hasBB ? 1.0f : 0.0f);
        result.add(stressReady ? 1.0f : 0.0f);
        result.add(bbReady ? 1.0f : 0.0f);
        return result;
    }

    function _latestBodyBattery() as Float {
        var latest = CoreMoodBaseline.currentBodyBattery();
        if (latest != null) {
            return latest as Float;
        }
        return -1.0f;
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
