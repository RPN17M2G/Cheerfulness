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
    // 9pm: zBB is 0.40, just barely above the +0.399 threshold. The previous
    // target was Resting (low energy), so the deadband keeps it low.
    var result = CoreMoodModel.classify(
        40.0f, 34.0f, 40.0f, 100.0f, 30.0f, 100.0f,
        1.0f, 42, CoreMoodModel.MOOD_RESTING, 42, 0, 0, 50.0f
    );
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_RESTING);
    return true;
}

(:test)
function testHysteresisDisabledAcrossDays(logger as Test.Logger) as Boolean {
    var result = CoreMoodModel.classify(
        40.0f, 34.0f, 40.0f, 100.0f, 30.0f, 100.0f,
        1.0f, 42, CoreMoodModel.MOOD_RESTING, 42, 1, 0, 50.0f
    );
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testHysteresisDisabledAcrossBuckets(logger as Test.Logger) as Boolean {
    var result = CoreMoodModel.classify(
        40.0f, 34.0f, 40.0f, 100.0f, 30.0f, 100.0f,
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

    var bbAt10 = CoreMoodModel.resolveMetric(
        10, meanBB, varBB, nBB, 3
    );
    assertClose(bbAt10[0], 70.0f, 0.001f, "battery borrows its own nearest bucket");
    assertClose(bbAt10[2], 0.4f, 0.001f, "borrowed bucket confidence is reduced");

    var stressAt12 = CoreMoodModel.resolveMetric(
        12, meanStress, varStress, nStress, 3
    );
    assertClose(stressAt12[0], 40.0f, 0.001f, "stress borrows its own nearest bucket");
    assertClose(stressAt12[2], 0.4f, 0.001f, "borrowed stress confidence is reduced");

    var empty = CoreMoodModel.resolveMetric(24, meanStress, varStress, zeroN, 3);
    assertClose(empty[2], 0.0f, 0.001f, "no data means zero confidence");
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
