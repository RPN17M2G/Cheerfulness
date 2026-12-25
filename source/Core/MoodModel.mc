import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

// Pure time-aware mood math. This module must not touch storage or sensors so it
// can be exercised by the Connect IQ unit test runner.
module CoreMoodModel {

    const BUCKETS = 48;
    const BUCKET_SECONDS = 1800;
    const SECONDS_PER_DAY = 86400;
    const HALF_DAY_SECONDS = 43200;

    // Days of observations needed before the personal baseline is fully trusted.
    const N_FULL = 4;
    // Weight of the newest daily mean in the exponentially weighted baseline.
    const ALPHA = 0.2f;
    // Variance used until enough days have been observed.
    const INITIAL_VARIANCE = 100.0f;

    // Time-of-day prior on the energy axis. Negative = easier to be "high" early,
    // positive = harder to be "high" late.
    const PRIOR_Z = 0.4f;
    const PRIOR_PEAK_HOUR = 9.0f;
    const HOURS_PER_DAY = 24.0f;

    const STRESS_Z_THRESHOLD = 0.5f;
    const HYSTERESIS_Z = 0.25f;
    // Same relative-change cutoff the captions and detail rows use. Once an
    // axis has a learned baseline, a move this large always decides the label
    // direction, so the mood label can never contradict the visible numbers.
    const NOTABLE_PCT = 5.0f;

    const MIN_SPREAD = 5.0f;
    const MAX_SPREAD = 40.0f;

    const ABS_BB_MID = 50.0f;
    const ABS_BB_SPREAD = 20.0f;
    const ABS_STRESS_SPREAD = 15.0f;

    const MOOD_RESTING = 0;
    const MOOD_PRIME = 1;
    const MOOD_BURNOUT = 2;
    const MOOD_WIRED = 3;

    function absFloat(value as Float) as Float {
        return value < 0.0f ? -value : value;
    }

    // Relative change in percent, using the same 1.0 baseline floor as the
    // caption formatter. Kept here so model and captions share one definition.
    function relativePct(delta as Float, baseline as Float) as Float {
        var base = baseline;
        if (base < 0.0f) {
            base = -base;
        }
        if (base < 1.0f) {
            base = 1.0f;
        }
        var absolute = delta < 0.0f ? -delta : delta;
        return (absolute / base) * 100.0f;
    }

    function bucketOf(secOfDay as Number) as Number {
        return secOfDay / BUCKET_SECONDS;
    }

    // Local UTC offset derived once per evaluation, so samples can be bucketed
    // with integer math instead of Time.Gregorian.info() per sample.
    function offsetFromSeconds(localSecOfDay as Number, nowSec as Number) as Number {
        var utcSec = nowSec % SECONDS_PER_DAY;
        var offset = localSecOfDay - utcSec;
        if (offset > HALF_DAY_SECONDS) {
            offset -= SECONDS_PER_DAY;
        }
        if (offset < -HALF_DAY_SECONDS) {
            offset += SECONDS_PER_DAY;
        }
        return offset;
    }

    function timezoneOffset(nowSec as Number, clock as System.ClockTime) as Number {
        var localSec = clock.hour * 3600 + clock.min * 60 + clock.sec;
        return offsetFromSeconds(localSec, nowSec);
    }

    function bucketOfSec(sec as Number, offset as Number) as Number {
        var local = (sec + offset) % SECONDS_PER_DAY;
        if (local < 0) {
            local += SECONDS_PER_DAY;
        }
        return local / BUCKET_SECONDS;
    }

    function dayKeyOf(sec as Number, offset as Number) as Number {
        return (sec + offset) / SECONDS_PER_DAY;
    }

    // Returns the z-threshold for the energy axis at the given half-hour bucket.
    // Uses the bucket midpoint so the curve is smooth across boundaries.
    function priorThreshold(bucket as Number) as Float {
        var hour = (bucket.toFloat() + 0.5f) * 0.5f;
        var angle = (2.0f * Math.PI * (hour - PRIOR_PEAK_HOUR) / HOURS_PER_DAY).toFloat();
        return (-PRIOR_Z * Math.cos(angle).toFloat()).toFloat();
    }

    function confidenceFor(n as Number) as Float {
        if (n >= N_FULL) {
            return 1.0f;
        }
        if (n <= 0) {
            return 0.0f;
        }
        return n.toFloat() / N_FULL.toFloat();
    }

    function spreadFor(variance as Float) as Float {
        var spread = Math.sqrt(variance).toFloat();
        if (spread < MIN_SPREAD) {
            return MIN_SPREAD;
        }
        if (spread > MAX_SPREAD) {
            return MAX_SPREAD;
        }
        return spread;
    }

    function blendedZ(
        value as Float,
        mean as Float,
        variance as Float,
        confidence as Float,
        absoluteMid as Float,
        absoluteSpread as Float
    ) as Float {
        var spread = spreadFor(variance);
        var relativeZ = (value - mean) / spread;
        var absoluteZ = (value - absoluteMid) / absoluteSpread;
        return confidence * relativeZ + (1.0f - confidence) * absoluteZ;
    }

    // Returns [mood, zStress, zBB].
    //
    // `lastMood` is the target mood from the previous evaluation (before the
    // chaos roll). Hysteresis only applies within the same local day and within
    // two buckets, so a fresh morning is never anchored to last night's mood.
    function classify(
        stress as Float,
        bodyBattery as Float,
        meanStress as Float,
        varianceStress as Float,
        meanBB as Float,
        varianceBB as Float,
        confidence as Float,
        bucket as Number,
        lastMood as Number,
        lastBucket as Number,
        lastEvalDay as Number,
        todayDayKey as Number,
        absoluteStressMid as Float
    ) as Array<Numeric> {
        return classifyAxes(
            stress, bodyBattery, meanStress, varianceStress,
            meanBB, varianceBB, confidence, confidence,
            bucket, lastMood, lastBucket, lastEvalDay, todayDayKey,
            absoluteStressMid
        );
    }

    // Same as classify(), but each axis carries its own baseline confidence.
    // Stress and Body Battery are recorded independently, so one can have a
    // learned same-time baseline while the other still falls back to absolute.
    function classifyAxes(
        stress as Float,
        bodyBattery as Float,
        meanStress as Float,
        varianceStress as Float,
        meanBB as Float,
        varianceBB as Float,
        stressConfidence as Float,
        bbConfidence as Float,
        bucket as Number,
        lastMood as Number,
        lastBucket as Number,
        lastEvalDay as Number,
        todayDayKey as Number,
        absoluteStressMid as Float
    ) as Array<Numeric> {
        return classifyAxesWithPresence(
            stress, bodyBattery, meanStress, varianceStress,
            meanBB, varianceBB, stressConfidence, bbConfidence,
            bucket, lastMood, lastBucket, lastEvalDay, todayDayKey,
            absoluteStressMid, true, true
        );
    }

    // Presence-aware variant: when an axis has no live sensor sample, its
    // placeholder value must not be treated as a deviation, and it cannot be
    // elevated/high. The other axis still classifies normally.
    function classifyAxesWithPresence(
        stress as Float,
        bodyBattery as Float,
        meanStress as Float,
        varianceStress as Float,
        meanBB as Float,
        varianceBB as Float,
        stressConfidence as Float,
        bbConfidence as Float,
        bucket as Number,
        lastMood as Number,
        lastBucket as Number,
        lastEvalDay as Number,
        todayDayKey as Number,
        absoluteStressMid as Float,
        hasStress as Boolean,
        hasBB as Boolean
    ) as Array<Numeric> {
        var zStress = blendedZ(
            stress, meanStress, varianceStress, stressConfidence,
            absoluteStressMid, ABS_STRESS_SPREAD
        );
        var zBB = blendedZ(
            bodyBattery, meanBB, varianceBB, bbConfidence,
            ABS_BB_MID, ABS_BB_SPREAD
        );

        var thresholdBB = priorThreshold(bucket);
        var stressHigh = zStress > STRESS_Z_THRESHOLD;
        var bbHigh = zBB > thresholdBB;

        // Keep learned axes aligned with what the detail view reports:
        //   - at or below the personal baseline is never elevated/high,
        //   - a move of NOTABLE_PCT or more above baseline is always
        //     elevated/high.
        // Between those (a rise under 5%), the z threshold and time-of-day
        // prior still decide. Locked axes skip hysteresis because their state
        // is no longer a borderline call.
        var stressLocked = false;
        var bbLocked = false;
        if (!hasStress) {
            stressHigh = false;
            stressLocked = true;
        } else if (stressConfidence > 0.0f) {
            if (stress <= meanStress) {
                stressHigh = false;
                stressLocked = true;
            } else if (relativePct(stress - meanStress, meanStress) >= NOTABLE_PCT) {
                stressHigh = true;
                stressLocked = true;
            }
        }
        if (!hasBB) {
            bbHigh = false;
            bbLocked = true;
        } else if (bbConfidence > 0.0f) {
            if (bodyBattery <= meanBB) {
                bbHigh = false;
                bbLocked = true;
            } else if (relativePct(bodyBattery - meanBB, meanBB) >= NOTABLE_PCT) {
                bbHigh = true;
                bbLocked = true;
            }
        }

        var bucketDistance = bucket - lastBucket;
        if (bucketDistance < 0) {
            bucketDistance = -bucketDistance;
        }

        if (lastMood >= 0 and lastEvalDay == todayDayKey and bucketDistance <= 2) {
            var lastStressHigh = lastMood == MOOD_BURNOUT or lastMood == MOOD_WIRED;
            var lastBBHigh = lastMood == MOOD_PRIME or lastMood == MOOD_WIRED;

            if (!stressLocked and stressHigh != lastStressHigh and
                absFloat(zStress - STRESS_Z_THRESHOLD) < HYSTERESIS_Z) {
                stressHigh = lastStressHigh;
            }
            if (!bbLocked and bbHigh != lastBBHigh and
                absFloat(zBB - thresholdBB) < HYSTERESIS_Z) {
                bbHigh = lastBBHigh;
            }
        }

        var mood = MOOD_RESTING;
        if (stressHigh) {
            mood += 2;
        }
        if (bbHigh) {
            mood += 1;
        }

        return [mood, zStress, zBB];
    }

    // Folds one completed day's bucket mean into the exponentially weighted
    // baseline. Returns [mean, variance, n].
    function foldDayMean(
        mean as Float,
        variance as Float,
        n as Number,
        dayMean as Float
    ) as Array<Numeric> {
        if (n == 0) {
            return [dayMean, INITIAL_VARIANCE, 1];
        }

        var delta = dayMean - mean;
        var newMean = mean + ALPHA * delta;
        var newVariance = (1.0f - ALPHA) * variance + ALPHA * delta * delta;
        var newN = n + 1;
        if (newN > N_FULL) {
            newN = N_FULL;
        }
        return [newMean, newVariance, newN];
    }

    // Nearest populated bucket, or -1 when every bucket within maxDistance is
    // empty. Used for time slots the user rarely records (e.g. sleep).
    function nearestBucket(
        bucket as Number,
        n as Array<Number>,
        maxDistance as Number
    ) as Number {
        if (bucket >= 0 and bucket < BUCKETS and n[bucket] > 0) {
            return bucket;
        }

        for (var distance = 1; distance <= maxDistance; distance++) {
            var before = bucket - distance;
            if (before >= 0 and n[before] > 0) {
                return before;
            }
            var after = bucket + distance;
            if (after < BUCKETS and n[after] > 0) {
                return after;
            }
        }

        return -1;
    }

    // Resolves one metric's baseline for a bucket. A missing bucket borrows the
    // nearest populated bucket with reduced confidence. Returns
    // [mean, variance, confidence, ready]. Ready is 1.0f once the source bucket
    // has N_FULL observed days, regardless of distance; confidence still drops
    // for borrowed slots and drives the model blend. With no data at all
    // confidence and ready are both 0 and the caller falls back to absolute.
    function resolveMetric(
        bucket as Number,
        mean as Array<Float>,
        variance as Array<Float>,
        n as Array<Number>,
        maxDistance as Number
    ) as Array<Float> {
        var sourceBucket = nearestBucket(bucket, n, maxDistance);
        if (sourceBucket < 0) {
            return [0.0f, 0.0f, 0.0f, 0.0f];
        }

        var distance = bucket - sourceBucket;
        if (distance < 0) {
            distance = -distance;
        }

        var confidence = confidenceFor(n[sourceBucket]);
        if (distance == 1) {
            confidence = confidence * 0.6f;
        } else if (distance == 2) {
            confidence = confidence * 0.4f;
        } else if (distance > 2) {
            confidence = confidence * 0.25f;
        }

        var ready = n[sourceBucket] >= N_FULL ? 1.0f : 0.0f;
        return [mean[sourceBucket], variance[sourceBucket], confidence, ready];
    }

    // Start of the history window to scan for one metric. A cold start (or a
    // cursor older than the allowed history) scans the full bounded window so
    // the baseline can actually be learned from the recorded history. Partial
    // scans resume from their saved cursor on the next open.
    function scanStart(
        lastFrom as Number,
        nowSec as Number,
        maxScanSeconds as Number
    ) as Number {
        var floor = nowSec - maxScanSeconds;
        if (lastFrom <= 0 or lastFrom > nowSec or lastFrom < floor) {
            return floor;
        }
        return lastFrom;
    }
}
