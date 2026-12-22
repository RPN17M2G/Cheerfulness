import Toybox.Application;
import Toybox.Lang;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;

// Persists the per-hour baseline and folds recorded sensor history into it.
// All work happens on demand when the widget is opened; there is no polling and
// no background service.
module CoreMoodBaseline {

    // Version 2: hourly buckets (was half-hourly) and a separate observation
    // count per metric. Old arrays cannot be reinterpreted, so the baseline
    // is relearned rather than silently mixing two bucket widths.
    const VERSION = 2;

    // Never scan more than a week of history, even after a long absence.
    const MAX_SCAN_SECONDS = 604800;
    // Ignore repeated onShow calls within this window.
    const MIN_SCAN_GAP = 60;
    // Keep each onShow scan under the watchdog. Any remaining history resumes
    // from the last processed sample on the next open.
    //
    // The work is bounded by *sample count*, not wall-clock time: the simulator
    // does not advance System.getTimer() while a callback is running, so a time
    // budget never fires there and the whole backfill runs in one callback. A
    // fixed sample cap behaves identically on device and in the simulator.
    const SCAN_MAX_SAMPLES = 300;
    // Secondary wall-clock guard, effective on real hardware.
    const SCAN_BUDGET_MS = 400;
    // First-ever backfill window. Deliberately smaller than MAX_SCAN_SECONDS so
    // a cold start finishes in a couple of opens instead of one huge scan.
    const INITIAL_SCAN_SECONDS = 86400;
    const SCAN_ERROR = -1;
    const SCAN_COMPLETE = 0;
    const SCAN_CHANGED = 1;
    const SCAN_PARTIAL = 2;
    // Current stress is the mean of the last ten minutes.
    const CURRENT_WINDOW_SECONDS = 600;
    // SensorHistory query width for the current reading.
    const CURRENT_QUERY_SECONDS = 1800;
    // Avoid the known crash when the requested period is shorter than the first
    // sample (right after midnight).
    const MIN_QUERY_SECONDS = 3600;

    const KEY_VERSION = "moodModelVersion";
    const KEY_MEAN_STRESS = "moodMeanStress";
    const KEY_MEAN_BB = "moodMeanBB";
    const KEY_VAR_STRESS = "moodVarStress";
    const KEY_VAR_BB = "moodVarBB";
    const KEY_N_STRESS = "moodNStress";
    const KEY_N_BB = "moodNBB";
    const KEY_ACC_STRESS = "moodAccSumStress";
    const KEY_ACC_BB = "moodAccSumBB";
    const KEY_ACC_N_STRESS = "moodAccNStress";
    const KEY_ACC_DAY_STRESS = "moodAccDayStress";
    const KEY_ACC_N_BB = "moodAccNBB";
    const KEY_ACC_DAY_BB = "moodAccDayBB";
    const KEY_LAST_ATTEMPT = "moodLastScanSec";
    const KEY_SCAN_FROM_STRESS = "moodScanFromStress";
    const KEY_SCAN_FROM_BB = "moodScanFromBB";
    const KEY_LAST_TARGET = "moodLastTargetMood";
    const KEY_LAST_BUCKET = "moodLastBucket";
    const KEY_LAST_EVAL_DAY = "moodLastEvalDay";

    var _loaded as Boolean = false;

    var _meanStress as Array<Float> = [] as Array<Float>;
    var _meanBB as Array<Float> = [] as Array<Float>;
    var _varStress as Array<Float> = [] as Array<Float>;
    var _varBB as Array<Float> = [] as Array<Float>;
    // Observation counts are per metric. Sharing one count meant a bucket
    // with stress history but no body battery history (or the reverse) was
    // treated as learned for both, and the missing metric was compared
    // against a mean of 0.
    var _nStress as Array<Number> = [] as Array<Number>;
    var _nBB as Array<Number> = [] as Array<Number>;

    var _accSumStress as Array<Float> = [] as Array<Float>;
    var _accSumBB as Array<Float> = [] as Array<Float>;
    var _accNStress as Array<Number> = [] as Array<Number>;
    var _accDayStress as Array<Number> = [] as Array<Number>;
    var _accNBB as Array<Number> = [] as Array<Number>;
    var _accDayBB as Array<Number> = [] as Array<Number>;

    var _lastAttemptSec as Number = 0;
    var _scanFromStress as Number = 0;
    var _scanFromBB as Number = 0;
    var _lastTargetMood as Number = -1;
    var _lastBucket as Number = 0;
    var _lastEvalDay as Number = 0;

    // ---------------------------------------------------------------------
    // Public API
    // ---------------------------------------------------------------------

    function refresh(
        nowSec as Number,
        clock as System.ClockTime,
        currentBucket as Number
    ) as Void {
        _ensureLoaded();

        if (_lastAttemptSec > nowSec + MIN_SCAN_GAP) {
            // Clock moved backwards (manual change or timezone jump).
            _lastAttemptSec = 0;
        }
        if (_lastAttemptSec > 0 and nowSec - _lastAttemptSec < MIN_SCAN_GAP) {
            return;
        }

        var offset = CoreMoodModel.timezoneOffset(nowSec, clock);
        var todayKey = CoreMoodModel.dayKeyOf(nowSec, offset);
        var worked = false;
        var changed = false;

        var stressFrom = _scanStart(_scanFromStress, nowSec);
        if (stressFrom < nowSec) {
            var stressResult = _scanStress(
                stressFrom, nowSec, offset, todayKey, currentBucket
            );
            var stressStatus = stressResult[0];
            if (stressStatus == SCAN_PARTIAL) {
                _scanFromStress = stressResult[1] + 1;
                worked = true;
                changed = true;
            } else if (stressStatus >= 0) {
                _scanFromStress = nowSec;
                worked = true;
                if (stressStatus > 0) {
                    changed = true;
                }
            }
        }

        var bbFrom = _scanStart(_scanFromBB, nowSec);
        if (bbFrom < nowSec) {
            var bbResult = _scanBodyBattery(
                bbFrom, nowSec, offset, todayKey, currentBucket
            );
            var bbStatus = bbResult[0];
            if (bbStatus == SCAN_PARTIAL) {
                _scanFromBB = bbResult[1] + 1;
                worked = true;
                changed = true;
            } else if (bbStatus >= 0) {
                _scanFromBB = nowSec;
                worked = true;
                if (bbStatus > 0) {
                    changed = true;
                }
            }
        }

        _lastAttemptSec = nowSec;

        // A failed scan keeps its cursor, so the next open retries the same
        // window instead of losing it. A successful scan advances the cursor and
        // must be persisted even when no new bucket mean was produced.
        if (worked and changed) {
            _save();
        } else if (worked) {
            _writeScanCursors();
        }
    }

    // Start of the window to scan for one metric. Never looks back more than
    // MAX_SCAN_SECONDS; a cold start uses the smaller INITIAL_SCAN_SECONDS
    // window so the first backfill stays cheap.
    function _scanStart(lastFrom as Number, nowSec as Number) as Number {
        if (lastFrom <= 0 or lastFrom > nowSec or
            nowSec - lastFrom > MAX_SCAN_SECONDS) {
            var initial = nowSec - INITIAL_SCAN_SECONDS;
            var floor = nowSec - MAX_SCAN_SECONDS;
            return initial > floor ? initial : floor;
        }
        return lastFrom;
    }

    // Both current readings are means over the same last-ten-minutes window.
    // Body battery used to be the single latest sample, which was then
    // compared against an hourly mean: on a metric that trends all day, the
    // end of the window is systematically far from the average of it.
    function currentStress(nowSec as Number) as Float? {
        return _currentAverage(_stressIterator(CURRENT_QUERY_SECONDS), nowSec);
    }

    function currentBodyBattery(nowSec as Number) as Float? {
        return _currentAverage(_bodyBatteryIterator(CURRENT_QUERY_SECONDS), nowSec);
    }

    function _currentAverage(
        iterator as SensorHistory.SensorHistoryIterator?,
        nowSec as Number
    ) as Float? {
        if (iterator == null) {
            return null;
        }

        var cutoff = nowSec - CURRENT_WINDOW_SECONDS;
        var sum = 0.0f;
        var count = 0;
        var latest = -1.0f;

        try {
            var sample = iterator.next();
            while (sample != null) {
                var data = sample.data;
                if (data != null) {
                    var value = data.toNumber();
                    if (value >= 0 and value <= 100) {
                        latest = value.toFloat();
                        if (sample.when.value() >= cutoff) {
                            sum += value.toFloat();
                            count += 1;
                        }
                    }
                }
                sample = iterator.next();
            }
        } catch (exception) {
            return null;
        }

        if (count > 0) {
            return sum / count.toFloat();
        }
        return latest >= 0.0f ? latest : null;
    }

    // Returns [meanStress, varianceStress, confidenceStress,
    //          meanBB, varianceBB, confidenceBB]
    // for this time of day, interpolated between hour buckets per metric.
    // A metric with no nearby observations has confidence 0 and the caller
    // falls back to the absolute thresholds for that axis only.
    function resolve(secOfDay as Number) as Array<Float> {
        _ensureLoaded();

        var stress = CoreMoodModel.baselineAt(
            secOfDay, _meanStress, _varStress, _nStress
        );
        var bodyBattery = CoreMoodModel.baselineAt(
            secOfDay, _meanBB, _varBB, _nBB
        );

        return [
            stress[0], stress[1], stress[2],
            bodyBattery[0], bodyBattery[1], bodyBattery[2]
        ];
    }

    // Returns [lastTargetMood, lastBucket, lastEvalDay].
    function lastEvaluation() as Array<Number> {
        _ensureLoaded();
        return [_lastTargetMood, _lastBucket, _lastEvalDay];
    }

    function setLastEvaluation(
        targetMood as Number,
        bucket as Number,
        dayKey as Number
    ) as Void {
        _ensureLoaded();
        _lastTargetMood = targetMood;
        _lastBucket = bucket;
        _lastEvalDay = dayKey;
        _writeNumber(KEY_LAST_TARGET, targetMood);
        _writeNumber(KEY_LAST_BUCKET, bucket);
        _writeNumber(KEY_LAST_EVAL_DAY, dayKey);
    }

    function reset() as Void {
        _ensureLoaded();
        _resetState();
        _save();
    }

    // ---------------------------------------------------------------------
    // History scanning
    // ---------------------------------------------------------------------

    function _scanStress(
        fromSec as Number,
        toSec as Number,
        offset as Number,
        todayKey as Number,
        currentBucket as Number
    ) as Array<Number> {
        var iterator = _stressIterator(toSec - fromSec);
        if (iterator == null) {
            return [SCAN_ERROR, fromSec];
        }

        var changed = false;
        var lastWhen = fromSec - 1;
        var processed = 0;
        var deadline = System.getTimer() + SCAN_BUDGET_MS;
        try {
            var sample = iterator.next();
            while (sample != null) {
                var when = sample.when.value();
                if (when > toSec) {
                    break;
                }
                lastWhen = when;
                if (when >= fromSec) {
                    var data = sample.data;
                    if (data != null) {
                        var value = data.toNumber();
                        if (value >= 0 and value <= 100) {
                            var bucket = CoreMoodModel.bucketOfSec(when, offset);
                            var dayKey = CoreMoodModel.dayKeyOf(when, offset);
                            if (_foldSample(
                                _accSumStress, _accNStress, _accDayStress,
                                _meanStress, _varStress, _nStress,
                                bucket, dayKey, value.toFloat(),
                                todayKey, currentBucket
                            )) {
                                changed = true;
                            }
                        }
                    }
                }
                processed += 1;
                if (processed >= SCAN_MAX_SAMPLES) {
                    return [SCAN_PARTIAL, lastWhen];
                }
                if (System.getTimer() >= deadline) {
                    return [SCAN_PARTIAL, lastWhen];
                }
                sample = iterator.next();
            }
        } catch (exception) {
            // Keep the cursor when nothing was folded so the window is retried;
            // advance it when samples were folded to avoid double counting.
            return [changed ? SCAN_PARTIAL : SCAN_ERROR, lastWhen];
        }

        return [changed ? SCAN_CHANGED : SCAN_COMPLETE, toSec];
    }

    function _scanBodyBattery(
        fromSec as Number,
        toSec as Number,
        offset as Number,
        todayKey as Number,
        currentBucket as Number
    ) as Array<Number> {
        var iterator = _bodyBatteryIterator(toSec - fromSec);
        if (iterator == null) {
            return [SCAN_ERROR, fromSec];
        }

        var changed = false;
        var lastWhen = fromSec - 1;
        var processed = 0;
        var deadline = System.getTimer() + SCAN_BUDGET_MS;
        try {
            var sample = iterator.next();
            while (sample != null) {
                var when = sample.when.value();
                if (when > toSec) {
                    break;
                }
                lastWhen = when;
                if (when >= fromSec) {
                    var data = sample.data;
                    if (data != null) {
                        var value = data.toNumber();
                        if (value >= 0 and value <= 100) {
                            var bucket = CoreMoodModel.bucketOfSec(when, offset);
                            var dayKey = CoreMoodModel.dayKeyOf(when, offset);
                            if (_foldSample(
                                _accSumBB, _accNBB, _accDayBB,
                                _meanBB, _varBB, _nBB,
                                bucket, dayKey, value.toFloat(),
                                todayKey, currentBucket
                            )) {
                                changed = true;
                            }
                        }
                    }
                }
                processed += 1;
                if (processed >= SCAN_MAX_SAMPLES) {
                    return [SCAN_PARTIAL, lastWhen];
                }
                if (System.getTimer() >= deadline) {
                    return [SCAN_PARTIAL, lastWhen];
                }
                sample = iterator.next();
            }
        } catch (exception) {
            // Keep the cursor when nothing was folded so the window is retried;
            // advance it when samples were folded to avoid double counting.
            return [changed ? SCAN_PARTIAL : SCAN_ERROR, lastWhen];
        }

        return [changed ? SCAN_CHANGED : SCAN_COMPLETE, toSec];
    }

    function _stressIterator(seconds as Number) as SensorHistory.SensorHistoryIterator? {
        var duration = seconds;
        if (duration < MIN_QUERY_SECONDS) {
            duration = MIN_QUERY_SECONDS;
        }
        try {
            return SensorHistory.getStressHistory({
                :period => new Time.Duration(duration),
                :order => SensorHistory.ORDER_OLDEST_FIRST
            });
        } catch (exception) {
            return null;
        }
    }

    function _bodyBatteryIterator(seconds as Number) as SensorHistory.SensorHistoryIterator? {
        var duration = seconds;
        if (duration < MIN_QUERY_SECONDS) {
            duration = MIN_QUERY_SECONDS;
        }
        try {
            return SensorHistory.getBodyBatteryHistory({
                :period => new Time.Duration(duration),
                :order => SensorHistory.ORDER_OLDEST_FIRST
            });
        } catch (exception) {
            return null;
        }
    }

    // Adds one sample to its (day, bucket) accumulator. The current day's current
    // bucket is skipped so a reading is never compared against itself. Returns
    // true when persisted state changed.
    function _foldSample(
        accSum as Array<Float>,
        accN as Array<Number>,
        accDay as Array<Number>,
        mean as Array<Float>,
        variance as Array<Float>,
        n as Array<Number>,
        bucket as Number,
        dayKey as Number,
        value as Float,
        todayKey as Number,
        currentBucket as Number
    ) as Boolean {
        if (dayKey == todayKey and bucket == currentBucket) {
            return false;
        }

        if (accDay[bucket] != dayKey) {
            if (accN[bucket] > 0) {
                _flushBucket(accSum, accN, mean, variance, n, bucket);
            }
            accDay[bucket] = dayKey;
            accSum[bucket] = 0.0f;
            accN[bucket] = 0;
        }

        accSum[bucket] = accSum[bucket] + value;
        accN[bucket] = accN[bucket] + 1;
        return true;
    }

    function _flushBucket(
        accSum as Array<Float>,
        accN as Array<Number>,
        mean as Array<Float>,
        variance as Array<Float>,
        n as Array<Number>,
        bucket as Number
    ) as Void {
        var count = accN[bucket];
        if (count <= 0) {
            return;
        }

        var dayMean = accSum[bucket] / count.toFloat();
        var folded = CoreMoodModel.foldDayMean(
            mean[bucket], variance[bucket], n[bucket], dayMean
        );
        mean[bucket] = folded[0] as Float;
        variance[bucket] = folded[1] as Float;
        n[bucket] = folded[2] as Number;

        accSum[bucket] = 0.0f;
        accN[bucket] = 0;
    }

    // ---------------------------------------------------------------------
    // Persistence
    // ---------------------------------------------------------------------

    function _ensureLoaded() as Void {
        if (_loaded) {
            return;
        }

        var version = _readNumber(KEY_VERSION, 0);
        if (version != VERSION) {
            _resetState();
            // Overwrite every key, not just the version. Otherwise stale arrays
            // from the old schema would be loaded on the next launch if this
            // session never folds new samples.
            _save();
        } else {
            _meanStress = _readFloatArray(KEY_MEAN_STRESS);
            _meanBB = _readFloatArray(KEY_MEAN_BB);
            _varStress = _readFloatArray(KEY_VAR_STRESS);
            _varBB = _readFloatArray(KEY_VAR_BB);
            _nStress = _readNumberArray(KEY_N_STRESS);
            _nBB = _readNumberArray(KEY_N_BB);

            _accSumStress = _readFloatArray(KEY_ACC_STRESS);
            _accSumBB = _readFloatArray(KEY_ACC_BB);
            _accNStress = _readNumberArray(KEY_ACC_N_STRESS);
            _accDayStress = _readNumberArray(KEY_ACC_DAY_STRESS);
            _accNBB = _readNumberArray(KEY_ACC_N_BB);
            _accDayBB = _readNumberArray(KEY_ACC_DAY_BB);

            _lastAttemptSec = _readNumber(KEY_LAST_ATTEMPT, 0);
            _scanFromStress = _readNumber(KEY_SCAN_FROM_STRESS, 0);
            _scanFromBB = _readNumber(KEY_SCAN_FROM_BB, 0);
            _lastTargetMood = _readNumber(KEY_LAST_TARGET, -1);
            _lastBucket = _readNumber(KEY_LAST_BUCKET, 0);
            _lastEvalDay = _readNumber(KEY_LAST_EVAL_DAY, 0);
        }

        _loaded = true;
    }

    function _resetState() as Void {
        _meanStress = _zeroFloats();
        _meanBB = _zeroFloats();
        _varStress = _zeroFloats();
        _varBB = _zeroFloats();
        _nStress = _zeroNumbers();
        _nBB = _zeroNumbers();

        _accSumStress = _zeroFloats();
        _accSumBB = _zeroFloats();
        _accNStress = _zeroNumbers();
        _accDayStress = _zeroNumbers();
        _accNBB = _zeroNumbers();
        _accDayBB = _zeroNumbers();

        _lastAttemptSec = 0;
        _scanFromStress = 0;
        _scanFromBB = 0;
        _lastTargetMood = -1;
        _lastBucket = 0;
        _lastEvalDay = 0;
    }

    function _save() as Void {
        try {
            Application.Storage.setValue(KEY_VERSION, VERSION);
            Application.Storage.setValue(KEY_MEAN_STRESS, _meanStress);
            Application.Storage.setValue(KEY_MEAN_BB, _meanBB);
            Application.Storage.setValue(KEY_VAR_STRESS, _varStress);
            Application.Storage.setValue(KEY_VAR_BB, _varBB);
            Application.Storage.setValue(KEY_N_STRESS, _nStress);
            Application.Storage.setValue(KEY_N_BB, _nBB);

            Application.Storage.setValue(KEY_ACC_STRESS, _accSumStress);
            Application.Storage.setValue(KEY_ACC_BB, _accSumBB);
            Application.Storage.setValue(KEY_ACC_N_STRESS, _accNStress);
            Application.Storage.setValue(KEY_ACC_DAY_STRESS, _accDayStress);
            Application.Storage.setValue(KEY_ACC_N_BB, _accNBB);
            Application.Storage.setValue(KEY_ACC_DAY_BB, _accDayBB);

            Application.Storage.setValue(KEY_LAST_ATTEMPT, _lastAttemptSec);
            Application.Storage.setValue(KEY_SCAN_FROM_STRESS, _scanFromStress);
            Application.Storage.setValue(KEY_SCAN_FROM_BB, _scanFromBB);
            Application.Storage.setValue(KEY_LAST_TARGET, _lastTargetMood);
            Application.Storage.setValue(KEY_LAST_BUCKET, _lastBucket);
            Application.Storage.setValue(KEY_LAST_EVAL_DAY, _lastEvalDay);
        } catch (exception) {
            // Storage pressure must never crash the widget; the in-memory
            // baseline remains usable for this session.
        }
    }

    function _writeScanCursors() as Void {
        _writeNumber(KEY_LAST_ATTEMPT, _lastAttemptSec);
        _writeNumber(KEY_SCAN_FROM_STRESS, _scanFromStress);
        _writeNumber(KEY_SCAN_FROM_BB, _scanFromBB);
    }

    function _writeNumber(key as String, value as Number) as Void {
        try {
            Application.Storage.setValue(key, value);
        } catch (exception) {
            // Ignore storage pressure.
        }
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

    function _readFloatArray(key as String) as Array<Float> {
        var stored = Application.Storage.getValue(key);
        var result = [] as Array<Float>;

        if (stored instanceof Array) {
            var source = stored as Array;
            for (var i = 0; i < CoreMoodModel.BUCKETS; i++) {
                var value = 0.0f;
                if (i < source.size()) {
                    var element = source[i];
                    if (element instanceof Float) {
                        value = element as Float;
                    } else if (element instanceof Number) {
                        value = (element as Number).toFloat();
                    }
                }
                result.add(value);
            }
        } else {
            result = _zeroFloats();
        }

        return result;
    }

    function _readNumberArray(key as String) as Array<Number> {
        var stored = Application.Storage.getValue(key);
        var result = [] as Array<Number>;

        if (stored instanceof Array) {
            var source = stored as Array;
            for (var i = 0; i < CoreMoodModel.BUCKETS; i++) {
                var value = 0;
                if (i < source.size()) {
                    var element = source[i];
                    if (element instanceof Number) {
                        value = element as Number;
                    } else if (element instanceof Float) {
                        value = (element as Float).toNumber();
                    }
                }
                result.add(value);
            }
        } else {
            result = _zeroNumbers();
        }

        return result;
    }

    function _zeroFloats() as Array<Float> {
        var result = [] as Array<Float>;
        for (var i = 0; i < CoreMoodModel.BUCKETS; i++) {
            result.add(0.0f);
        }
        return result;
    }

    function _zeroNumbers() as Array<Number> {
        var result = [] as Array<Number>;
        for (var i = 0; i < CoreMoodModel.BUCKETS; i++) {
            result.add(0);
        }
        return result;
    }
}
