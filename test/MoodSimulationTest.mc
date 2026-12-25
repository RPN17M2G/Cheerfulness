import Toybox.Lang;
import Toybox.System;
import Toybox.Test;

// Deterministic two-month end-to-end simulation.
//
// Each run creates a synthetic watch wearer with a per-bucket stress and Body
// Battery profile and then evaluates the widget once per day for 60 days plus
// a final day-61 evaluation. History is fed through the production baseline
// folding path; evaluation uses the production resolver, classifier, and
// description/detail formatter. It checks that:
//   - day 1 shows the learning state with no invented percentages,
//   - confidence grows 0% -> 25% -> 50% -> 75% -> 100% over the first days,
//   - baseline means match the synthetic history at every checkpoint,
//   - the same current deviation always yields the same mood quadrant,
//   - the caption and "Why This Mood?" rows stay consistent every day,
//   - a repeated refresh on the same day is deterministic.
//
// 100 runs are executed (80 full-data, 10 stress-only, 10 battery-only),
// with 61 daily evaluations per run (6,100 evaluations total).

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

function _simStrEqual(a as String, b as String) as Boolean {
    if (a.length() != b.length()) {
        return false;
    }
    if (a.length() == 0) {
        return true;
    }
    return a.find(b) == 0;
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
    confidence as Float,
    ready as Boolean
) as String {
    var currentText = _simRound(current).toString();
    if (confidence <= 0.0f) {
        return label + " " + currentText + " · no baseline yet";
    }
    if (!ready) {
        return label + " " + currentText + " · learning " +
            _simRound(confidence * 100.0f).toString() + "%";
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

// Checks every percentage token in a user-facing caption against the values
// computed from the live snapshot. Short forms may omit the number entirely.
function _simValidateCaption(
    text as String,
    allowedA as String,
    allowedB as String,
    requireToken as Boolean
) as Boolean {
    var length = text.length();
    var found = false;

    for (var i = 0; i < length; i++) {
        var ch = text.substring(i, i + 1);
        if (!_simStrEqual(ch, "%")) {
            continue;
        }

        var start = i;
        while (start > 0) {
            var prev = text.substring(start - 1, start);
            if ("0123456789".find(prev) == null) {
                break;
            }
            start -= 1;
        }

        var token = text.substring(start, i + 1);
        var matched = false;
        if (allowedA.length() > 0 and _simStrEqual(token, allowedA)) {
            matched = true;
        }
        if (allowedB.length() > 0 and _simStrEqual(token, allowedB)) {
            matched = true;
        }
        if (!matched) {
            return false;
        }
        found = true;
    }

    if (requireToken and !found) {
        return false;
    }
    return true;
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
    var baseTag = "sim " + sim.toString() + " mode " + mode.toString();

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

    // Hold one mood quadrant per simulation so consistency can be checked
    // across every learning stage and all 60 days.
    var quadrant = sim % 4;
    var stressHigh = quadrant == 2 or quadrant == 3;
    var bbHigh = quadrant == 1 or quadrant == 3;

    var expectedStress = 0.0f;
    var expectedBB = 0.0f;

    // Evaluate once per day for 60 days, then once more on day 61 with all
    // 60 completed days in the baseline.
    for (var dayNumber = 1; dayNumber <= SIM_HISTORY_DAYS + 1; dayNumber++) {
        var dayTag = baseTag + " day " + dayNumber.toString();
        var completedDays = dayNumber - 1;
        var expectedConf = hasStress or hasBB
            ? CoreMoodModel.confidenceFor(completedDays)
            : 0.0f;
        var expectedN = completedDays > CoreMoodModel.N_FULL
            ? CoreMoodModel.N_FULL
            : completedDays;

        var currentStress = 0.0f;
        if (hasStress and completedDays > 0) {
            var deltaStress = _simMaxFloat(20.0f, expectedStress * 0.45f);
            var desiredStress = stressHigh
                ? expectedStress + deltaStress
                : expectedStress - deltaStress;
            if (completedDays < CoreMoodModel.N_FULL) {
                // Partial confidence still blends with absolute thresholds, so
                // keep the injected reading unambiguous for both scales.
                if (stressHigh and desiredStress < 80.0f) {
                    desiredStress = 80.0f;
                }
                if (!stressHigh and desiredStress > 20.0f) {
                    desiredStress = 20.0f;
                }
            }
            currentStress = _simClamp(desiredStress);
        } else {
            currentStress = stressHigh ? 80.0f : 20.0f;
        }

        var currentBB = 0.0f;
        if (hasBB and completedDays > 0) {
            var deltaBB = _simMaxFloat(20.0f, expectedBB * 0.45f);
            var desiredBB = bbHigh
                ? expectedBB + deltaBB
                : expectedBB - deltaBB;
            if (completedDays < CoreMoodModel.N_FULL) {
                if (bbHigh and desiredBB < 80.0f) {
                    desiredBB = 80.0f;
                }
                if (!bbHigh and desiredBB > 20.0f) {
                    desiredBB = 20.0f;
                }
            }
            currentBB = _simClamp(desiredBB);
        } else {
            currentBB = bbHigh ? 80.0f : 20.0f;
        }

        // A live reading in the current bucket is skipped from the baseline,
        // but its arrival still folds the previous completed day.
        if (hasStress) {
            var flushed = CoreMoodBaseline._foldSample(
                accSumStress, accNStress, accDayStress,
                meanStress, varStress, nStress,
                targetBucket, dayNumber, currentStress,
                dayNumber, targetBucket
            );
            Test.assertMessage(
                flushed == (completedDays > 0),
                dayTag + ": stress live sample folds prior day exactly when expected"
            );
        }
        if (hasBB) {
            var flushed = CoreMoodBaseline._foldSample(
                accSumBB, accNBB, accDayBB,
                meanBB, varBB, nBB,
                targetBucket, dayNumber, currentBB,
                dayNumber, targetBucket
            );
            Test.assertMessage(
                flushed == (completedDays > 0),
                dayTag + ": battery live sample folds prior day exactly when expected"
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

        if (hasStress and completedDays > 0) {
            assertClose(
                resolvedStress[0], expectedStress, 0.05f,
                dayTag + ": stress baseline matches ongoing history"
            );
            assertClose(
                confStress, expectedConf, 0.001f,
                dayTag + ": stress confidence grows with days"
            );
            Test.assertEqual(nStress[targetBucket], expectedN);
            Test.assertMessage(
                resolvedStress[1] > 0.0f,
                dayTag + ": stress variance is positive"
            );
        } else if (!hasStress) {
            assertClose(confStress, 0.0f, 0.001f, dayTag + ": stress unlearned");
            assertClose(resolvedStress[0], 0.0f, 0.001f, dayTag + ": no stress mean");
            Test.assertEqual(nStress[targetBucket], 0);
        } else {
            assertClose(confStress, 0.0f, 0.001f, dayTag + ": day 1 stress not learned");
            Test.assertEqual(nStress[targetBucket], 0);
        }

        if (hasBB and completedDays > 0) {
            assertClose(
                resolvedBB[0], expectedBB, 0.05f,
                dayTag + ": battery baseline matches ongoing history"
            );
            assertClose(
                confBB, expectedConf, 0.001f,
                dayTag + ": battery confidence grows with days"
            );
            Test.assertEqual(nBB[targetBucket], expectedN);
            Test.assertMessage(
                resolvedBB[1] > 0.0f,
                dayTag + ": battery variance is positive"
            );
        } else if (!hasBB) {
            assertClose(confBB, 0.0f, 0.001f, dayTag + ": battery unlearned");
            assertClose(resolvedBB[0], 0.0f, 0.001f, dayTag + ": no battery mean");
            Test.assertEqual(nBB[targetBucket], 0);
        } else {
            assertClose(confBB, 0.0f, 0.001f, dayTag + ": day 1 battery not learned");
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
            dayNumber,
            50.0f
        );
        var mood = classification[0] as Number;
        Test.assertMessage(
            mood == quadrant,
            dayTag + ": mood " + mood.toString() +
            " matches expected " + quadrant.toString()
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
            dayNumber,
            0
        );

        CoreMoodDescription.clear();
        CoreMoodDescription.refresh(mood, false, false, snapshot);
        var text = CoreMoodDescription.activeText;
        var shortText = CoreMoodDescription.activeShort;
        var activeMode = CoreMoodDescription.activeMode;
        var lines = CoreMoodDescription.detailLines();

        Test.assertMessage(
            text.length() > 0 and shortText.length() > 0,
            dayTag + ": caption exists"
        );
        Test.assertMessage(
            text.find("{") == null and shortText.find("{") == null,
            dayTag + ": caption has no unresolved placeholder"
        );

        var axesReady = completedDays >= CoreMoodModel.N_FULL;
        var expectedStressRow = _simMetricRow(
            "Stress", currentStress, resolvedStress[0], confStress, axesReady
        );
        var expectedBBRow = _simMetricRow(
            "Battery", currentBB, resolvedBB[0], confBB, axesReady
        );

        if (!axesReady) {
            // Days 1-4: no axis has a full four-day baseline yet, so the
            // widget must show the learning state, per-axis progress, and
            // never invent a comparison percentage.
            Test.assertEqual(activeMode, CoreMoodDescription.MODE_LEARNING);
            Test.assertEqual(
                CoreMoodDescription.displayMoodLabel(mood), "Learning"
            );
            Test.assertEqual(lines.size(), 4);
            Test.assertEqual(lines[0], "Still learning your baseline.");
            Test.assertEqual(lines[1], expectedStressRow);
            Test.assertEqual(lines[2], expectedBBRow);
            Test.assertEqual(lines[3], "Keep opening the widget over a few days.");
            Test.assertMessage(
                text.find("%") == null and shortText.find("%") == null,
                dayTag + ": learning captions contain no percentage"
            );
            Test.assertMessage(
                text.find("Still learning") != null,
                dayTag + ": learning caption explains the state"
            );
            if (completedDays == 0) {
                Test.assertMessage(
                    lines[1].find("no baseline yet") != null and
                    lines[2].find("no baseline yet") != null,
                    dayTag + ": day 1 has no baseline on either axis"
                );
            } else {
                Test.assertMessage(
                    expectedStressRow.find("learning ") != null or
                    expectedStressRow.find("no baseline yet") != null,
                    dayTag + ": partial stress axis shows its learning state"
                );
            }
        } else {
            Test.assertEqual(activeMode, CoreMoodDescription.MODE_METRIC);
            Test.assertEqual(
                CoreMoodDescription.displayMoodLabel(mood),
                CoreMood.LABELS[mood]
            );
            Test.assertEqual(lines.size(), 3);
            Test.assertEqual(lines[0], expectedStressRow);
            Test.assertEqual(lines[1], expectedBBRow);

            var stressReady = hasStress and resolvedStress[3] > 0.5f;
            var bbReady = hasBB and resolvedBB[3] > 0.5f;
            Test.assertMessage(
                stressReady == hasStress,
                dayTag + ": stress readiness matches observed days"
            );
            Test.assertMessage(
                bbReady == hasBB,
                dayTag + ": battery readiness matches observed days"
            );

            var readyCount = (stressReady ? 1 : 0) + (bbReady ? 1 : 0);
            var expectedStatus = readyCount == 2
                ? "both baselines ready"
                : (stressReady ? "stress baseline ready" : "battery baseline ready");
            Test.assertEqual(
                lines[2],
                CoreMoodDescription.timeOfDayForBucket(targetBucket) +
                " · " + expectedStatus
            );

            var stressToken = "";
            if (stressReady) {
                stressToken = _simPercentValueToken(
                    currentStress - resolvedStress[0], resolvedStress[0]
                );
            }
            var bbToken = "";
            if (bbReady) {
                bbToken = _simPercentValueToken(
                    currentBB - resolvedBB[0], resolvedBB[0]
                );
            }

            Test.assertMessage(
                _simValidateCaption(text, stressToken, bbToken, true),
                dayTag + ": full caption percentages match live/detail values: " + text
            );
            Test.assertMessage(
                _simValidateCaption(
                    shortText,
                    stressToken,
                    bbToken,
                    shortText.find("%") != null
                ),
                dayTag + ": short caption percentages match live/detail values: " + shortText
            );

            // The label and the detail rows must never contradict each other:
            // a ready axis moving >= 5% in a direction has to agree with the
            // stress/energy half of the mood quadrant.
            var moodStressHigh = mood == CoreMoodModel.MOOD_BURNOUT or
                mood == CoreMoodModel.MOOD_WIRED;
            var moodBBHigh = mood == CoreMoodModel.MOOD_PRIME or
                mood == CoreMoodModel.MOOD_WIRED;
            if (stressReady) {
                if (lines[0].find(": +") != null) {
                    Test.assertMessage(
                        moodStressHigh,
                        dayTag + ": stress rise contradicts low-stress label: " + lines[0]
                    );
                } else if (lines[0].find(": -") != null) {
                    Test.assertMessage(
                        !moodStressHigh,
                        dayTag + ": stress drop contradicts high-stress label: " + lines[0]
                    );
                }
            }
            if (bbReady) {
                if (lines[1].find(": +") != null) {
                    Test.assertMessage(
                        moodBBHigh,
                        dayTag + ": battery rise contradicts low-energy label: " + lines[1]
                    );
                } else if (lines[1].find(": -") != null) {
                    Test.assertMessage(
                        !moodBBHigh,
                        dayTag + ": battery drop contradicts high-energy label: " + lines[1]
                    );
                }
            }

            if (!hasBB) {
                Test.assertMessage(
                    lines[1].find("no baseline yet") != null,
                    dayTag + ": unlearned battery is marked as no baseline"
                );
            }
            if (!hasStress) {
                Test.assertMessage(
                    lines[0].find("no baseline yet") != null,
                    dayTag + ": unlearned stress is marked as no baseline"
                );
            }
        }

        // Redrawing the same evaluation must produce identical user-facing text.
        CoreMoodDescription.refresh(mood, false, false, snapshot);
        Test.assertEqual(CoreMoodDescription.activeText, text);
        Test.assertEqual(CoreMoodDescription.activeShort, shortText);
        Test.assertEqual(CoreMoodDescription.activeMode, activeMode);
        var repeatLines = CoreMoodDescription.detailLines();
        Test.assertEqual(repeatLines.size(), lines.size());
        for (var lineIndex = 0; lineIndex < lines.size(); lineIndex++) {
            Test.assertEqual(repeatLines[lineIndex], lines[lineIndex]);
        }

        // Print a visible learning trace for the first scenario so the ongoing
        // evaluation can be inspected in the verification output.
        if (sim == 0 and
            (dayNumber <= 5 or dayNumber == 10 or dayNumber == 20 or
             dayNumber == 30 or dayNumber == 45 or dayNumber == 60 or
             dayNumber == 61)) {
            System.println(
                "sim0 day " + dayNumber.toString() +
                " learned " + _simRound(((confStress + confBB) * 0.5f) * 100.0f).toString() +
                "% mood " + mood.toString() +
                " mode " + activeMode.toString() +
                " caption: " + shortText
            );
        }

        if (dayNumber > SIM_HISTORY_DAYS) {
            break;
        }

        // Feed the completed day's full synthetic history for future baselines.
        var nextDayKey = dayNumber + 1;
        var targetDayStress = 0.0f;
        var targetDayBB = 0.0f;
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
                    bucket, dayNumber, dayMeanStress,
                    nextDayKey, targetBucket
                );
                if (bucket == targetBucket) {
                    targetDayStress = dayMeanStress;
                }
            }

            if (hasBB) {
                var dayMeanBB = baseBB + pattern +
                    _simInt(-3, 3).toFloat();
                _simFeedDayPair(
                    accSumBB, accNBB, accDayBB,
                    meanBB, varBB, nBB,
                    bucket, dayNumber, dayMeanBB,
                    nextDayKey, targetBucket
                );
                if (bucket == targetBucket) {
                    targetDayBB = dayMeanBB;
                }
            }
        }

        if (hasStress) {
            if (dayNumber == 1) {
                expectedStress = targetDayStress;
            } else {
                expectedStress = expectedStress +
                    CoreMoodModel.ALPHA * (targetDayStress - expectedStress);
            }
        }
        if (hasBB) {
            if (dayNumber == 1) {
                expectedBB = targetDayBB;
            } else {
                expectedBB = expectedBB +
                    CoreMoodModel.ALPHA * (targetDayBB - expectedBB);
            }
        }
    }
}

(:test)
function testHundredTwoMonthSimulations(logger as Test.Logger) as Boolean {
    System.println(
        "Running 100 two-month simulations: 61 daily evaluations each (6100 evaluations)"
    );
    for (var sim = 0; sim < 100; sim++) {
        var mode = 0;
        if (sim >= 80 and sim < 90) {
            mode = 1;
        } else if (sim >= 90) {
            mode = 2;
        }
        _simRun(sim, mode);
    }
    System.println("Two-month simulation verification passed: 100 runs, 6100 evaluations");
    return true;
}
