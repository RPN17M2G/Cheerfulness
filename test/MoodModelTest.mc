import Toybox.Lang;
import Toybox.Test;

function assertClose(
    actual as Float,
    expected as Float,
    tolerance as Float,
    message as String
) as Void {
    var delta = actual - expected;
    if (delta < 0.0f) {
        delta = -delta;
    }
    Test.assertMessage(delta <= tolerance, message);
}

function classifyAt(
    bucket as Number,
    stress as Float,
    bb as Float,
    meanStress as Float,
    varStress as Float,
    meanBB as Float,
    varBB as Float,
    confidence as Float
) as Array<Numeric> {
    return CoreMoodModel.classify(
        stress, bb, meanStress, varStress, meanBB, varBB,
        confidence, bucket, -1, bucket, 0, 0, 50.0f
    );
}

(:test)
function testBucketBoundaries(logger as Test.Logger) as Boolean {
    Test.assertEqual(CoreMoodModel.bucketOf(0), 0);
    Test.assertEqual(CoreMoodModel.bucketOf(1799), 0);
    Test.assertEqual(CoreMoodModel.bucketOf(1800), 1);
    Test.assertEqual(CoreMoodModel.bucketOf(86399), 47);
    return true;
}

(:test)
function testOffsetFromSeconds(logger as Test.Logger) as Boolean {
    Test.assertEqual(CoreMoodModel.offsetFromSeconds(13600, 100000), 0);
    Test.assertEqual(CoreMoodModel.offsetFromSeconds(17200, 100000), 3600);
    Test.assertEqual(CoreMoodModel.offsetFromSeconds(82000, 100000), -18000);
    return true;
}

(:test)
function testBucketOfSec(logger as Test.Logger) as Boolean {
    Test.assertEqual(CoreMoodModel.bucketOfSec(0, 0), 0);
    Test.assertEqual(CoreMoodModel.bucketOfSec(1799, 0), 0);
    Test.assertEqual(CoreMoodModel.bucketOfSec(1800, 0), 1);
    Test.assertEqual(CoreMoodModel.bucketOfSec(86399, 0), 47);
    Test.assertEqual(CoreMoodModel.bucketOfSec(0, 3600), 2);
    Test.assertEqual(CoreMoodModel.bucketOfSec(0, -3600), 46);
    return true;
}

(:test)
function testDayKey(logger as Test.Logger) as Boolean {
    Test.assertEqual(CoreMoodModel.dayKeyOf(0, 0), 0);
    Test.assertEqual(CoreMoodModel.dayKeyOf(86399, 0), 0);
    Test.assertEqual(CoreMoodModel.dayKeyOf(86400, 0), 1);
    Test.assertEqual(CoreMoodModel.dayKeyOf(82800, 3600), 1);
    return true;
}

(:test)
function testPriorThreshold(logger as Test.Logger) as Boolean {
    // 9:00-9:30 bucket midpoint is easiest to be "high".
    assertClose(CoreMoodModel.priorThreshold(18), -0.4f, 0.01f, "9am prior");
    // 21:00-21:30 midpoint is hardest to be "high".
    assertClose(CoreMoodModel.priorThreshold(42), 0.4f, 0.01f, "9pm prior");
    // 15:00-15:30 is the crossover.
    assertClose(CoreMoodModel.priorThreshold(30), 0.0f, 0.05f, "3pm prior");
    return true;
}

(:test)
function testConfidence(logger as Test.Logger) as Boolean {
    assertClose(CoreMoodModel.confidenceFor(0), 0.0f, 0.001f, "n=0");
    assertClose(CoreMoodModel.confidenceFor(2), 0.5f, 0.001f, "n=2");
    assertClose(CoreMoodModel.confidenceFor(4), 1.0f, 0.001f, "n=4");
    assertClose(CoreMoodModel.confidenceFor(10), 1.0f, 0.001f, "n=10");
    return true;
}

(:test)
function testSpreadClamp(logger as Test.Logger) as Boolean {
    assertClose(CoreMoodModel.spreadFor(0.0f), 5.0f, 0.001f, "zero variance");
    assertClose(CoreMoodModel.spreadFor(100.0f), 10.0f, 0.001f, "normal variance");
    assertClose(CoreMoodModel.spreadFor(10000.0f), 40.0f, 0.001f, "huge variance");
    return true;
}

(:test)
function testFoldFirstDay(logger as Test.Logger) as Boolean {
    var result = CoreMoodModel.foldDayMean(0.0f, 0.0f, 0, 80.0f);
    assertClose(result[0] as Float, 80.0f, 0.001f, "first mean");
    assertClose(result[1] as Float, 100.0f, 0.001f, "initial variance");
    Test.assertEqual(result[2] as Number, 1);
    return true;
}

(:test)
function testFoldConverges(logger as Test.Logger) as Boolean {
    var result = CoreMoodModel.foldDayMean(80.0f, 100.0f, 1, 60.0f);
    assertClose(result[0] as Float, 76.0f, 0.001f, "ew mean");
    assertClose(result[1] as Float, 160.0f, 0.001f, "ew variance");
    Test.assertEqual(result[2] as Number, 2);
    return true;
}

(:test)
function testNearestBucket(logger as Test.Logger) as Boolean {
    var n = [] as Array<Number>;
    for (var i = 0; i < CoreMoodModel.BUCKETS; i++) {
        n.add(0);
    }
    n[10] = 1;

    Test.assertEqual(CoreMoodModel.nearestBucket(10, n, 3), 10);
    Test.assertEqual(CoreMoodModel.nearestBucket(12, n, 3), 10);
    Test.assertEqual(CoreMoodModel.nearestBucket(13, n, 3), 10);
    Test.assertEqual(CoreMoodModel.nearestBucket(30, n, 3), -1);
    return true;
}

(:test)
function testBadMorningIsLowEnergy(logger as Test.Logger) as Boolean {
    // Normal 8am BB is 85; today is 65. Same-time spread is 10.
    var result = classifyAt(16, 30.0f, 65.0f, 35.0f, 100.0f, 85.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_RESTING);
    return true;
}

(:test)
function testBadMorningBurnout(logger as Test.Logger) as Boolean {
    var result = classifyAt(16, 60.0f, 65.0f, 35.0f, 100.0f, 85.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_BURNOUT);
    return true;
}

(:test)
function testGoodMorningIsPrime(logger as Test.Logger) as Boolean {
    var result = classifyAt(16, 30.0f, 88.0f, 35.0f, 100.0f, 85.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testMorningRushIsWired(logger as Test.Logger) as Boolean {
    var result = classifyAt(16, 60.0f, 88.0f, 35.0f, 100.0f, 85.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_WIRED);
    return true;
}

(:test)
function testNormalEveningIsResting(logger as Test.Logger) as Boolean {
    var result = classifyAt(42, 40.0f, 30.0f, 40.0f, 100.0f, 30.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_RESTING);
    return true;
}

(:test)
function testHighEveningIsPrime(logger as Test.Logger) as Boolean {
    var result = classifyAt(42, 40.0f, 50.0f, 40.0f, 100.0f, 30.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testAbsoluteFallbackMatchesLegacy(logger as Test.Logger) as Boolean {
    var result = classifyAt(16, 30.0f, 65.0f, 50.0f, 0.0f, 50.0f, 0.0f, 0.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testHysteresisKeepsMood(logger as Test.Logger) as Boolean {
    // 9pm with a high usual battery (85): 88.6 is +4.2% (under the 5% notable
    // cutoff), while zBB is 0.402, just above the +0.399 threshold. The
    // previous Resting target keeps it low through the deadband.
    var result = CoreMoodModel.classify(
        40.0f, 88.6f, 40.0f, 100.0f, 85.0f, 80.0f,
        1.0f, 42, CoreMoodModel.MOOD_RESTING, 42, 0, 0, 50.0f
    );
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_RESTING);
    return true;
}

(:test)
function testHysteresisDisabledAcrossDays(logger as Test.Logger) as Boolean {
    var result = CoreMoodModel.classify(
        40.0f, 88.6f, 40.0f, 100.0f, 85.0f, 80.0f,
        1.0f, 42, CoreMoodModel.MOOD_RESTING, 42, 1, 0, 50.0f
    );
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testHysteresisDisabledAcrossBuckets(logger as Test.Logger) as Boolean {
    var result = CoreMoodModel.classify(
        40.0f, 88.6f, 40.0f, 100.0f, 85.0f, 80.0f,
        1.0f, 42, CoreMoodModel.MOOD_RESTING, 30, 0, 0, 50.0f
    );
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testFoldCapsAtFullConfidence(logger as Test.Logger) as Boolean {
    // Once N_FULL days are observed, n stays at N_FULL but the mean still adapts.
    var result = CoreMoodModel.foldDayMean(80.0f, 100.0f, 4, 60.0f);
    assertClose(result[0] as Float, 76.0f, 0.001f, "ew mean after full");
    assertClose(result[1] as Float, 160.0f, 0.001f, "ew variance after full");
    Test.assertEqual(result[2] as Number, CoreMoodModel.N_FULL);
    return true;
}

(:test)
function testPartialConfidenceBlendsAxes(logger as Test.Logger) as Boolean {
    // confidence 0.5: stress z = half relative (2.0) + half absolute (0.667)
    // = 1.333; BB z = half relative (1.0) + half absolute (0.5) = 0.75.
    var result = CoreMoodModel.classify(
        60.0f, 60.0f, 40.0f, 100.0f, 50.0f, 100.0f,
        0.5f, 30, -1, 30, 0, 0, 50.0f
    );
    assertClose(result[1] as Float, 1.3333f, 0.01f, "blended stress z");
    assertClose(result[2] as Float, 0.75f, 0.01f, "blended BB z");
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_WIRED);
    return true;
}

(:test)
function testNearestBucketBoundaries(logger as Test.Logger) as Boolean {
    var n = [] as Array<Number>;
    for (var i = 0; i < CoreMoodModel.BUCKETS; i++) {
        n.add(0);
    }
    n[1] = 1;
    n[46] = 1;

    Test.assertEqual(CoreMoodModel.nearestBucket(0, n, 1), 1);
    Test.assertEqual(CoreMoodModel.nearestBucket(47, n, 1), 46);
    Test.assertEqual(CoreMoodModel.nearestBucket(24, n, 5), -1);
    return true;
}

(:test)
function testScanStartUsesFullWeekOnColdStart(logger as Test.Logger) as Boolean {
    var now = 1000000;
    var week = 7 * CoreMoodModel.SECONDS_PER_DAY;

    Test.assertEqual(
        CoreMoodModel.scanStart(0, now, week), now - week
    );
    Test.assertEqual(
        CoreMoodModel.scanStart(now - 100, now, week), now - 100
    );
    Test.assertEqual(
        CoreMoodModel.scanStart(now - week - 500, now, week), now - week
    );
    Test.assertEqual(
        CoreMoodModel.scanStart(now + 50, now, week), now - week
    );
    return true;
}

(:test)
function testResolveMetricKeepsAxesIndependent(logger as Test.Logger) as Boolean {
    var meanStress = [] as Array<Float>;
    var varStress = [] as Array<Float>;
    var nStress = [] as Array<Number>;
    var meanBB = [] as Array<Float>;
    var varBB = [] as Array<Float>;
    var nBB = [] as Array<Number>;
    var zeroN = [] as Array<Number>;
    for (var i = 0; i < CoreMoodModel.BUCKETS; i++) {
        meanStress.add(0.0f);
        varStress.add(0.0f);
        nStress.add(0);
        meanBB.add(0.0f);
        varBB.add(0.0f);
        nBB.add(0);
        zeroN.add(0);
    }
    // Stress learned at bucket 10 only; Body Battery learned at bucket 12 only.
    meanStress[10] = 40.0f;
    varStress[10] = 25.0f;
    nStress[10] = 4;
    meanBB[12] = 70.0f;
    varBB[12] = 36.0f;
    nBB[12] = 4;

    var stressAt10 = CoreMoodModel.resolveMetric(
        10, meanStress, varStress, nStress, 3
    );
    assertClose(stressAt10[0], 40.0f, 0.001f, "stress mean at own bucket");
    assertClose(stressAt10[2], 1.0f, 0.001f, "stress confidence at own bucket");
    assertClose(stressAt10[3], 1.0f, 0.001f, "stress ready at own bucket");

    var bbAt10 = CoreMoodModel.resolveMetric(
        10, meanBB, varBB, nBB, 3
    );
    assertClose(bbAt10[0], 70.0f, 0.001f, "battery borrows its own nearest bucket");
    assertClose(bbAt10[2], 0.4f, 0.001f, "borrowed bucket confidence is reduced");
    assertClose(bbAt10[3], 1.0f, 0.001f, "borrowed battery is ready after 4 days");

    var stressAt12 = CoreMoodModel.resolveMetric(
        12, meanStress, varStress, nStress, 3
    );
    assertClose(stressAt12[0], 40.0f, 0.001f, "stress borrows its own nearest bucket");
    assertClose(stressAt12[2], 0.4f, 0.001f, "borrowed stress confidence is reduced");
    assertClose(stressAt12[3], 1.0f, 0.001f, "borrowed stress is ready after 4 days");

    var empty = CoreMoodModel.resolveMetric(24, meanStress, varStress, zeroN, 3);
    assertClose(empty[2], 0.0f, 0.001f, "no data means zero confidence");
    assertClose(empty[3], 0.0f, 0.001f, "no data means not ready");

    // Three observed days reduces confidence to 75% and is still not ready.
    nStress[10] = 3;
    var partial = CoreMoodModel.resolveMetric(
        10, meanStress, varStress, nStress, 3
    );
    assertClose(partial[2], 0.75f, 0.001f, "three days gives 75% confidence");
    assertClose(partial[3], 0.0f, 0.001f, "three days is not ready yet");
    return true;
}

(:test)
function testRelativePctUsesBaselineFloor(logger as Test.Logger) as Boolean {
    assertClose(CoreMoodModel.relativePct(10.0f, 50.0f), 20.0f, 0.001f, "normal");
    assertClose(CoreMoodModel.relativePct(-5.0f, 50.0f), 10.0f, 0.001f, "negative delta");
    assertClose(CoreMoodModel.relativePct(5.0f, 0.0f), 500.0f, 0.001f, "zero baseline floor");
    return true;
}

(:test)
function testNotableStressRiseElevatesEvenWithLowZ(logger as Test.Logger) as Boolean {
    // +6.25% stress with a wide spread gives zStress 0.125 (below the 0.5 z
    // threshold), but the visible detail would show +5%. The mood label must
    // agree with that noticeable rise, so stress is elevated (Burnout here).
    var result = CoreMoodModel.classifyAxes(
        85.0f, 20.0f, 80.0f, 1600.0f, 30.0f, 100.0f,
        1.0f, 1.0f, 42, -1, 42, 0, 0, 50.0f
    );
    assertClose(result[1] as Float, 0.125f, 0.001f, "wide-spread z stays small");
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_BURNOUT);
    return true;
}

(:test)
function testNotableBatteryRiseIsHighEvenWithLowZ(logger as Test.Logger) as Boolean {
    // +6.25% battery at night gives zBB 0.125, below the +0.399 night
    // threshold. The noticeable rise still has to read as high (Prime).
    var result = CoreMoodModel.classifyAxes(
        40.0f, 85.0f, 40.0f, 100.0f, 80.0f, 1600.0f,
        1.0f, 1.0f, 42, -1, 42, 0, 0, 50.0f
    );
    assertClose(result[2] as Float, 0.125f, 0.001f, "wide-spread battery z stays small");
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testBatteryBelowUsualIsNeverHighInMorning(logger as Test.Logger) as Boolean {
    // Morning prior makes zBB -0.2 clear the -0.394 threshold, but the
    // reading is below the learned usual (83 < 85). Detail would show a
    // negative change, so the label must not call energy high (Prime).
    var result = CoreMoodModel.classifyAxes(
        40.0f, 83.0f, 40.0f, 100.0f, 85.0f, 100.0f,
        1.0f, 1.0f, 16, -1, 16, 0, 0, 50.0f
    );
    assertClose(result[2] as Float, -0.2f, 0.001f, "below-usual battery z is negative");
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_RESTING);
    return true;
}

(:test)
function testPartialBaselineSignGuardBeatsBlendedAbsolute(logger as Test.Logger) as Boolean {
    // Stress 70 is below its learned usual of 80, but with 25% confidence the
    // blended absolute component gives zStress 0.75. A below-usual reading
    // must still not be elevated, even while the baseline is still learning.
    var result = CoreMoodModel.classifyAxes(
        70.0f, 20.0f, 80.0f, 100.0f, 30.0f, 100.0f,
        0.25f, 1.0f, 20, -1, 20, 0, 0, 50.0f
    );
    assertClose(result[1] as Float, 0.75f, 0.001f, "blended z would have been elevated");
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_RESTING);
    return true;
}

(:test)
function testMissingReadingDoesNotLockLabelToPlaceholder(logger as Test.Logger) as Boolean {
    // No live stress sample: the placeholder 50 against a mean of 35 is +43%,
    // which would lock stress high if treated as a real reading. With stress
    // absent and battery at its usual level, the label must be Resting.
    var result = CoreMoodModel.classifyAxesWithPresence(
        50.0f, 40.0f, 35.0f, 100.0f, 40.0f, 100.0f,
        1.0f, 1.0f, 20, CoreMoodModel.MOOD_BURNOUT, 20, 0, 0, 50.0f,
        false, true
    );
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_RESTING);

    // No live battery sample: the placeholder 50 against a mean of 30 is
    // +67%, which must not lock the energy axis high while stress is low.
    var bbMissing = CoreMoodModel.classifyAxesWithPresence(
        30.0f, 50.0f, 40.0f, 100.0f, 30.0f, 100.0f,
        1.0f, 1.0f, 20, CoreMoodModel.MOOD_PRIME, 20, 0, 0, 50.0f,
        true, false
    );
    Test.assertEqual(bbMissing[0] as Number, CoreMoodModel.MOOD_RESTING);
    return true;
}

(:test)
function testPartialBaselineNotableRiseStillElevates(logger as Test.Logger) as Boolean {
    // Stress +3 points on a 55 baseline is +5.45%: a noticeable rise. With
    // 25% confidence and a wide spread the blended z is only 0.419, but the
    // 5% rule still forces the elevated label (Burnout).
    var result = CoreMoodModel.classifyAxes(
        58.0f, 20.0f, 55.0f, 1600.0f, 30.0f, 100.0f,
        0.25f, 1.0f, 20, -1, 20, 0, 0, 50.0f
    );
    assertClose(result[1] as Float, 0.41875f, 0.002f, "blended z stays below threshold");
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_BURNOUT);
    return true;
}

(:test)
function testClassifyAxesUsesPerAxisConfidence(logger as Test.Logger) as Boolean {
    // Stress has a learned baseline (confidence 1), Body Battery does not
    // (confidence 0), so stress is relative and battery is absolute.
    var result = CoreMoodModel.classifyAxes(
        60.0f, 70.0f, 40.0f, 100.0f, 0.0f, 100.0f,
        1.0f, 0.0f, 20, -1, 20, 0, 0, 50.0f
    );
    assertClose(result[1] as Float, 2.0f, 0.001f, "stress uses relative z");
    assertClose(result[2] as Float, 1.0f, 0.001f, "battery uses absolute z");
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_WIRED);
    return true;
}
