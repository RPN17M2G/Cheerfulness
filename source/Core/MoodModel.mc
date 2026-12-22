import Toybox.Lang;
import Toybox.Math;
import Toybox.System;

// Pure time-aware mood math. This module must not touch storage or sensors so it
// can be exercised by the Connect IQ unit test runner.
module CoreMoodModel {

    // One baseline bucket per hour of day. 22:00 and 04:00 are different
    // buckets, and the expected value is interpolated between hour centres
    // (see baselineAt) so there is no cliff at an hour boundary.
    const BUCKETS = 24;
    const BUCKET_SECONDS = 3600;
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

    // Returns the z-threshold for the energy axis at the given hour bucket.
    // Uses the bucket midpoint so the curve is smooth across boundaries.
    function priorThreshold(bucket as Number) as Float {
        var hour = bucket.toFloat() + 0.5f;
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
    // one hour, so a fresh morning is never anchored to last night's mood.
    // Confidence is per metric: stress history and body battery history are
    // learned independently and one may be missing while the other is not.
    function classify(
        stress as Float,
        bodyBattery as Float,
        meanStress as Float,
        varianceStress as Float,
        meanBB as Float,
        varianceBB as Float,
        confidenceStress as Float,
        confidenceBB as Float,
        bucket as Number,
        lastMood as Number,
        lastBucket as Number,
        lastEvalDay as Number,
        todayDayKey as Number,
        absoluteStressMid as Float
    ) as Array<Numeric> {
        var zStress = blendedZ(
            stress, meanStress, varianceStress, confidenceStress,
            absoluteStressMid, ABS_STRESS_SPREAD
        );
        var zBB = blendedZ(
            bodyBattery, meanBB, varianceBB, confidenceBB,
            ABS_BB_MID, ABS_BB_SPREAD
        );

        var thresholdBB = priorThreshold(bucket);
        var stressHigh = zStress > STRESS_Z_THRESHOLD;
        var bbHigh = zBB > thresholdBB;

        var bucketDistance = bucket - lastBucket;
        if (bucketDistance < 0) {
            bucketDistance = -bucketDistance;
        }

        if (lastMood >= 0 and lastEvalDay == todayDayKey and bucketDistance <= 1) {
            var lastStressHigh = lastMood == MOOD_BURNOUT or lastMood == MOOD_WIRED;
            var lastBBHigh = lastMood == MOOD_PRIME or lastMood == MOOD_WIRED;

            if (stressHigh != lastStressHigh and
                absFloat(zStress - STRESS_Z_THRESHOLD) < HYSTERESIS_Z) {
                stressHigh = lastStressHigh;
            }
            if (bbHigh != lastBBHigh and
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
    // empty. Distance wraps around midnight: 23:00 is one hour from 00:00.
    function nearestBucket(
        bucket as Number,
        n as Array<Number>,
        maxDistance as Number
    ) as Number {
        if (bucket >= 0 and bucket < BUCKETS and n[bucket] > 0) {
            return bucket;
        }

        for (var distance = 1; distance <= maxDistance; distance++) {
            var before = (bucket - distance + BUCKETS) % BUCKETS;
            if (n[before] > 0) {
                return before;
            }
            var after = (bucket + distance) % BUCKETS;
            if (n[after] > 0) {
                return after;
            }
        }

        return -1;
    }

    // Expected baseline at a time of day, for one metric. Returns
    // [mean, variance, confidence].
    //
    // An hour bucket's mean describes the middle of that hour, so the value
    // at, say, 22:05 is interpolated between the 21:00 and 22:00 buckets
    // rather than compared against the whole 22:00 hour (which, on previous
    // days, includes 22:30-23:00). Comparing a reading taken now against a
    // bucket average centred half an hour away is what produced a large,
    // systematic difference whenever the metric was trending, as body
    // battery does all day.
    //
    // When one neighbouring hour has never been observed, the other is used
    // with confidence scaled by its interpolation weight. When neither has,
    // the nearest observed hour within one hour is borrowed at reduced
    // confidence; beyond that there is no baseline for this time of day and
    // confidence is 0. A night-time reading is never compared against a
    // morning baseline just because that is where the data is.
    function baselineAt(
        secOfDay as Number,
        mean as Array<Float>,
        variance as Array<Float>,
        n as Array<Number>
    ) as Array<Float> {
        var hour = secOfDay / BUCKET_SECONDS;
        var secInHour = secOfDay % BUCKET_SECONDS;
        var lower as Number;
        var fraction as Float;
        if (secInHour < BUCKET_SECONDS / 2) {
            lower = hour - 1;
            fraction = (secInHour + BUCKET_SECONDS / 2).toFloat() /
                BUCKET_SECONDS.toFloat();
        } else {
            lower = hour;
            fraction = (secInHour - BUCKET_SECONDS / 2).toFloat() /
                BUCKET_SECONDS.toFloat();
        }
        lower = (lower + BUCKETS) % BUCKETS;
        var upper = (lower + 1) % BUCKETS;

        var lowerKnown = n[lower] > 0;
        var upperKnown = n[upper] > 0;

        if (lowerKnown and upperKnown) {
            return [
                mean[lower] + fraction * (mean[upper] - mean[lower]),
                variance[lower] + fraction * (variance[upper] - variance[lower]),
                (1.0f - fraction) * confidenceFor(n[lower]) +
                    fraction * confidenceFor(n[upper])
            ];
        }
        if (lowerKnown) {
            return [
                mean[lower],
                variance[lower],
                (1.0f - fraction) * confidenceFor(n[lower])
            ];
        }
        if (upperKnown) {
            return [
                mean[upper],
                variance[upper],
                fraction * confidenceFor(n[upper])
            ];
        }

        var borrowed = nearestBucket(hour, n, 1);
        if (borrowed < 0) {
            return [0.0f, 0.0f, 0.0f];
        }
        return [
            mean[borrowed],
            variance[borrowed],
            0.6f * confidenceFor(n[borrowed])
        ];
    }
}
