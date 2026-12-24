import Toybox.Lang;
import Toybox.Test;

// Deterministic multi-day end-to-end simulation.
//
// Each run creates a synthetic watch wearer with a per-bucket stress and Body
// Battery profile, feeds 60 days (2 months) of history through the production
// baseline folding path, then simulates opening the widget on day 61 for one of
// the four mood quadrants. It checks that:
//   - the learned baseline matches the synthetic 2-month history,
//   - both metrics reach full confidence independently,
//   - the mood matches the injected physiological state,
//   - the caption and "Why This Mood?" rows show the same percentages.
//
// 100 runs are executed (80 full-data, 10 stress-only, 10 battery-only).

const SIM_HISTORY_DAYS = 60;

var _simRngState as Number = 1;

function _simSeed(seed as Number) as Void {
    _simRngState = seed % 65537;
    if (_simRngState < 0) {
        _simRngState += 65537;
    }
    if (_simRngState == 0) {
        _simRngState = 1;
    }
}

function _simRand(limit as Number) as Number {
    _simRngState = (_simRngState * 75 + 74) % 65537;
    return _simRngState % limit;
}

function _simInt(lo as Number, hi as Number) as Number {
    return lo + _simRand(hi - lo + 1);
}

function _simAbs(value as Float) as Float {
    return value < 0.0f ? -value : value;
}

function _simMaxFloat(a as Float, b as Float) as Float {
    return a > b ? a : b;
}

function _simClamp(value as Float) as Float {
    if (value < 0.0f) {
        return 0.0f;
    }
    if (value > 100.0f) {
        return 100.0f;
    }
    return value;
}

function _simRound(value as Float) as Number {
    if (value >= 0.0f) {
        return (value + 0.5f).toNumber();
    }
    return (value - 0.5f).toNumber();
}

function _simZeroFloats() as Array<Float> {
    var result = [] as Array<Float>;
    for (var i = 0; i < CoreMoodModel.BUCKETS; i++) {
        result.add(0.0f);
    }
    return result;
}

function _simZeroNumbers() as Array<Number> {
    var result = [] as Array<Number>;
    for (var i = 0; i < CoreMoodModel.BUCKETS; i++) {
        result.add(0);
    }
    return result;
}

function _simBetweenMealsBucket(bucket as Number) as Boolean {
    return bucket % 6 == 0;
}

function _simBucketPattern(bucket as Number) as Number {
    return (bucket * 7 + 3) % 9 - 4;
}

function _simExpectedMean(dayMeans as Array<Float>) as Float {
    var mean = dayMeans[0];
    for (var i = 1; i < dayMeans.size(); i++) {
        mean = mean + CoreMoodModel.ALPHA * (dayMeans[i] - mean);
    }
    return mean;
}

function _simPercentToken(delta as Float, mean as Float) as String {
    var pct = CoreMoodDescription.roundedPct(delta, mean);
    return (delta >= 0.0f ? "+" : "-") + pct.toString() + "%";
}

function _simPercentValueToken(delta as Float, mean as Float) as String {
    return CoreMoodDescription.roundedPct(delta, mean).toString() + "%";
}

function _simMetricRow(
    label as String,
    current as Float,
    mean as Float,
    confidence as Float
) as String {
    var currentText = _simRound(current).toString();
    if (confidence <= 0.0f) {
        return label + " " + currentText + " · no baseline yet";
    }

    var delta = current - mean;
    var base = _simAbs(mean);
    if (base < 1.0f) {
        base = 1.0f;
    }
    var raw = (_simAbs(delta) / base) * 100.0f;
    var meanText = _simRound(mean).toString();
    if (raw < 5.0f) {
        return label + " " + currentText + " / usual " + meanText + ": near usual";
    }
    return label + " " + currentText + " / usual " + meanText + ": " +
        _simPercentToken(delta, mean);
}

function _simFeedDayPair(
    accSum as Array<Float>,
    accN as Array<Number>,
    accDay as Array<Number>,
    mean as Array<Float>,
    variance as Array<Float>,
    n as Array<Number>,
    bucket as Number,
    dayKey as Number,
    dayMean as Float,
    todayKey as Number,
    currentBucket as Number
) as Void {
    var noise = _simRand(4).toFloat();
    CoreMoodBaseline._foldSample(
        accSum, accN, accDay, mean, variance, n,
        bucket, dayKey, dayMean + noise, todayKey, currentBucket
    );
    CoreMoodBaseline._foldSample(
        accSum, accN, accDay, mean, variance, n,
        bucket, dayKey, dayMean - noise, todayKey, currentBucket
    );
}

function _simRun(sim as Number, mode as Number) as Void {
    // mode 0 = both metrics, 1 = stress only, 2 = battery only
    var hasStress = mode != 2;
    var hasBB = mode != 1;
    var tag = "sim " + sim.toString() + " mode " + mode.toString();

    _simSeed(1000 + sim * 97);

    var accSumStress = _simZeroFloats();
    var accNStress = _simZeroNumbers();
    var accDayStress = _simZeroNumbers();
    var meanStress = _simZeroFloats();
    var varStress = _simZeroFloats();
    var nStress = _simZeroNumbers();

    var accSumBB = _simZeroFloats();
    var accNBB = _simZeroNumbers();
    var accDayBB = _simZeroNumbers();
    var meanBB = _simZeroFloats();
    var varBB = _simZeroFloats();
    var nBB = _simZeroNumbers();

    var baseStress = (30 + _simRand(26)).toFloat();
    var baseBB = (38 + _simRand(33)).toFloat();
    var targetBucket = 14 + _simRand(28);
    var todayKey = SIM_HISTORY_DAYS + 1;
    var evalDayKey = SIM_HISTORY_DAYS + 1;
    var targetStressDays = [] as Array<Float>;
    var targetBBDays = [] as Array<Float>;

    // Feed 60 complete past days (2 months), two samples per day for the target
    // bucket and a representative spread of time-of-day buckets.
    for (var dayIndex = 0; dayIndex < SIM_HISTORY_DAYS; dayIndex++) {
        var dayKey = dayIndex + 1;
        for (var bucket = 0; bucket < CoreMoodModel.BUCKETS; bucket++) {
            if (bucket != targetBucket and !_simBetweenMealsBucket(bucket)) {
                continue;
            }
            var pattern = _simBucketPattern(bucket).toFloat();

            if (hasStress) {
                var dayMeanStress = baseStress + pattern +
                    _simInt(-3, 3).toFloat();
                _simFeedDayPair(
                    accSumStress, accNStress, accDayStress,
                    meanStress, varStress, nStress,
                    bucket, dayKey, dayMeanStress, todayKey, targetBucket
                );
                if (bucket == targetBucket) {
                    targetStressDays.add(dayMeanStress);
                }
            }

            if (hasBB) {
                var dayMeanBB = baseBB + pattern +
                    _simInt(-3, 3).toFloat();
                _simFeedDayPair(
                    accSumBB, accNBB, accDayBB,
                    meanBB, varBB, nBB,
                    bucket, dayKey, dayMeanBB, todayKey, targetBucket
                );
                if (bucket == targetBucket) {
                    targetBBDays.add(dayMeanBB);
                }
            }
        }
    }

    var expectedStress = 0.0f;
    if (hasStress) {
        expectedStress = _simExpectedMean(targetStressDays);
    }
    var expectedBB = 0.0f;
    if (hasBB) {
        expectedBB = _simExpectedMean(targetBBDays);
    }

    // Choose a strong, unambiguous deviation for the requested quadrant.
    var quadrant = sim % 4;
    var stressHigh = quadrant == 2 or quadrant == 3;
    var bbHigh = quadrant == 1 or quadrant == 3;

    var currentStress = 0.0f;
    if (hasStress) {
        var deltaStress = _simMaxFloat(20.0f, expectedStress * 0.45f);
        currentStress = _simClamp(
            stressHigh ? expectedStress + deltaStress : expectedStress - deltaStress
        );
    } else {
        currentStress = stressHigh ? 80.0f : 20.0f;
    }

    var currentBB = 0.0f;
    if (hasBB) {
        var deltaBB = _simMaxFloat(20.0f, expectedBB * 0.45f);
        currentBB = _simClamp(
            bbHigh ? expectedBB + deltaBB : expectedBB - deltaBB
        );
    } else {
        currentBB = bbHigh ? 82.0f : 18.0f;
    }

    // Feed the current day's live bucket sample. The current bucket is skipped
    // from the baseline, but its arrival must still fold the previous day.
    if (hasStress) {
        var flushedStress = CoreMoodBaseline._foldSample(
            accSumStress, accNStress, accDayStress,
            meanStress, varStress, nStress,
            targetBucket, evalDayKey, currentStress, todayKey, targetBucket
        );
        Test.assertMessage(
            flushedStress,
            tag + ": current stress sample folds the previous day"
        );
    }
    if (hasBB) {
        var flushedBB = CoreMoodBaseline._foldSample(
            accSumBB, accNBB, accDayBB,
            meanBB, varBB, nBB,
            targetBucket, evalDayKey, currentBB, todayKey, targetBucket
        );
        Test.assertMessage(
            flushedBB,
            tag + ": current battery sample folds the previous day"
        );
    }

    var resolvedStress = CoreMoodModel.resolveMetric(
        targetBucket, meanStress, varStress, nStress,
        CoreMoodBaseline.NEAREST_BUCKET_DISTANCE
    );
    var resolvedBB = CoreMoodModel.resolveMetric(
        targetBucket, meanBB, varBB, nBB,
        CoreMoodBaseline.NEAREST_BUCKET_DISTANCE
    );
    var confStress = resolvedStress[2];
    var confBB = resolvedBB[2];

    if (hasStress) {
        assertClose(
            resolvedStress[0], expectedStress, 0.05f,
            tag + ": stress baseline matches 2 months of history"
        );
        assertClose(confStress, 1.0f, 0.001f, tag + ": stress fully learned");
        Test.assertEqual(nStress[targetBucket], CoreMoodModel.N_FULL);
    } else {
        assertClose(confStress, 0.0f, 0.001f, tag + ": stress unlearned");
        assertClose(resolvedStress[0], 0.0f, 0.001f, tag + ": no stress mean");
        Test.assertEqual(nStress[targetBucket], 0);
    }

    if (hasBB) {
        assertClose(
            resolvedBB[0], expectedBB, 0.05f,
            tag + ": battery baseline matches 2 months of history"
        );
        assertClose(confBB, 1.0f, 0.001f, tag + ": battery fully learned");
        Test.assertEqual(nBB[targetBucket], CoreMoodModel.N_FULL);
    } else {
        assertClose(confBB, 0.0f, 0.001f, tag + ": battery unlearned");
        assertClose(resolvedBB[0], 0.0f, 0.001f, tag + ": no battery mean");
        Test.assertEqual(nBB[targetBucket], 0);
    }

    var classification = CoreMoodModel.classifyAxes(
        currentStress,
        currentBB,
        resolvedStress[0],
        resolvedStress[1],
        resolvedBB[0],
        resolvedBB[1],
        confStress,
        confBB,
        targetBucket,
        -1,
        targetBucket,
        0,
        evalDayKey,
        50.0f
    );
    var mood = classification[0] as Number;
    Test.assertMessage(
        mood == quadrant,
        tag + ": mood " + mood.toString() + " matches expected " +
        quadrant.toString()
    );

    var spreadStress = CoreMoodModel.spreadFor(resolvedStress[1]);
    var spreadBB = CoreMoodModel.spreadFor(resolvedBB[1]);
    var snapshot = descriptionSnapshotAxes(
        currentStress,
        resolvedStress[0],
        spreadStress,
        currentBB,
        resolvedBB[0],
        spreadBB,
        confStress,
        confBB,
        targetBucket,
        evalDayKey,
        0
    );

    CoreMoodDescription.clear();
    CoreMoodDescription.refresh(mood, false, false, snapshot);
    var text = CoreMoodDescription.activeText;
    var shortText = CoreMoodDescription.activeShort;
    var lines = CoreMoodDescription.detailLines();

    Test.assertMessage(
        text.length() > 0 and shortText.length() > 0,
        tag + ": caption exists"
    );
    Test.assertMessage(
        text.find("{") == null and shortText.find("{") == null,
        tag + ": caption has no unresolved placeholder"
    );
    Test.assertEqual(lines.size(), 3);

    var expectedStressRow = _simMetricRow(
        "Stress", currentStress, resolvedStress[0], confStress
    );
    var expectedBBRow = _simMetricRow(
        "Battery", currentBB, resolvedBB[0], confBB
    );
    Test.assertEqual(lines[0], expectedStressRow);
    Test.assertEqual(lines[1], expectedBBRow);

    var expectedLearned = _simRound(
        ((confStress + confBB) * 0.5f) * 100.0f
    );
    Test.assertMessage(
        lines[2].find(expectedLearned.toString() + "% learned") != null,
        tag + ": learned confidence is " + expectedLearned.toString() +
        "% in '" + lines[2] + "'"
    );

    var stressToken = _simPercentValueToken(
        currentStress - resolvedStress[0], resolvedStress[0]
    );
    var bbToken = _simPercentValueToken(
        currentBB - resolvedBB[0], resolvedBB[0]
    );
    var captionHasMetric = false;
    if (hasStress and text.find(stressToken) != null) {
        captionHasMetric = true;
    }
    if (hasBB and text.find(bbToken) != null) {
        captionHasMetric = true;
    }
    Test.assertMessage(
        captionHasMetric,
        tag + ": caption '" + text + "' matches detail percentages '" +
        expectedStressRow + "' / '" + expectedBBRow + "'"
    );

    // Some approved short forms omit the number entirely (e.g. "Enjoy the lull!").
    // When a short caption does include a percentage it must match the detail.
    if (shortText.find("%") != null) {
        var shortHasMetric = false;
        if (hasStress and shortText.find(stressToken) != null) {
            shortHasMetric = true;
        }
        if (hasBB and shortText.find(bbToken) != null) {
            shortHasMetric = true;
        }
        Test.assertMessage(
            shortHasMetric,
            tag + ": short caption '" + shortText + "' matches detail percentages"
        );
    }

    if (!hasBB) {
        Test.assertMessage(
            lines[1].find("no baseline yet") != null,
            tag + ": unlearned battery is marked as no baseline"
        );
    }
    if (!hasStress) {
        Test.assertMessage(
            lines[0].find("no baseline yet") != null,
            tag + ": unlearned stress is marked as no baseline"
        );
    }
}

(:test)
function testHundredTwoMonthSimulations(logger as Test.Logger) as Boolean {
    for (var sim = 0; sim < 100; sim++) {
        var mode = 0;
        if (sim >= 80 and sim < 90) {
            mode = 1;
        } else if (sim >= 90) {
            mode = 2;
        }
        _simRun(sim, mode);
    }
    return true;
}
