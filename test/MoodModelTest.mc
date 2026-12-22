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
        confidence, confidence, bucket, -1, bucket, 0, 0, 50.0f
    );
}

(:test)
function testBucketBoundaries(logger as Test.Logger) as Boolean {
    Test.assertEqual(CoreMoodModel.bucketOf(0), 0);
    Test.assertEqual(CoreMoodModel.bucketOf(3599), 0);
    Test.assertEqual(CoreMoodModel.bucketOf(3600), 1);
    // 22:00 and 04:00 are different baseline buckets.
    Test.assertEqual(CoreMoodModel.bucketOf(22 * 3600), 22);
    Test.assertEqual(CoreMoodModel.bucketOf(4 * 3600), 4);
    Test.assertEqual(CoreMoodModel.bucketOf(86399), 23);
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
    Test.assertEqual(CoreMoodModel.bucketOfSec(3599, 0), 0);
    Test.assertEqual(CoreMoodModel.bucketOfSec(3600, 0), 1);
    Test.assertEqual(CoreMoodModel.bucketOfSec(86399, 0), 23);
    Test.assertEqual(CoreMoodModel.bucketOfSec(0, 3600), 1);
    Test.assertEqual(CoreMoodModel.bucketOfSec(0, -3600), 23);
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
    // 9:00 bucket midpoint is easiest to be "high".
    assertClose(CoreMoodModel.priorThreshold(9), -0.4f, 0.01f, "9am prior");
    // 21:00 midpoint is hardest to be "high".
    assertClose(CoreMoodModel.priorThreshold(21), 0.4f, 0.01f, "9pm prior");
    // 15:00 is the crossover.
    assertClose(CoreMoodModel.priorThreshold(15), 0.0f, 0.05f, "3pm prior");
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
    Test.assertEqual(CoreMoodModel.nearestBucket(20, n, 3), -1);
    return true;
}

(:test)
function testBadMorningIsLowEnergy(logger as Test.Logger) as Boolean {
    // Normal 8am BB is 85; today is 65. Same-time spread is 10.
    var result = classifyAt(8, 30.0f, 65.0f, 35.0f, 100.0f, 85.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_RESTING);
    return true;
}

(:test)
function testBadMorningBurnout(logger as Test.Logger) as Boolean {
    var result = classifyAt(8, 60.0f, 65.0f, 35.0f, 100.0f, 85.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_BURNOUT);
    return true;
}

(:test)
function testGoodMorningIsPrime(logger as Test.Logger) as Boolean {
    var result = classifyAt(8, 30.0f, 88.0f, 35.0f, 100.0f, 85.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testMorningRushIsWired(logger as Test.Logger) as Boolean {
    var result = classifyAt(8, 60.0f, 88.0f, 35.0f, 100.0f, 85.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_WIRED);
    return true;
}

(:test)
function testNormalEveningIsResting(logger as Test.Logger) as Boolean {
    var result = classifyAt(21, 40.0f, 30.0f, 40.0f, 100.0f, 30.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_RESTING);
    return true;
}

(:test)
function testHighEveningIsPrime(logger as Test.Logger) as Boolean {
    var result = classifyAt(21, 40.0f, 50.0f, 40.0f, 100.0f, 30.0f, 100.0f, 1.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testAbsoluteFallbackMatchesLegacy(logger as Test.Logger) as Boolean {
    var result = classifyAt(8, 30.0f, 65.0f, 50.0f, 0.0f, 50.0f, 0.0f, 0.0f);
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testHysteresisKeepsMood(logger as Test.Logger) as Boolean {
    // 9pm: zBB is 0.40, just barely above the +0.399 threshold. The previous
    // target was Resting (low energy), so the deadband keeps it low.
    var result = CoreMoodModel.classify(
        40.0f, 34.0f, 40.0f, 100.0f, 30.0f, 100.0f,
        1.0f, 1.0f, 21, CoreMoodModel.MOOD_RESTING, 21, 0, 0, 50.0f
    );
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_RESTING);
    return true;
}

(:test)
function testHysteresisDisabledAcrossDays(logger as Test.Logger) as Boolean {
    var result = CoreMoodModel.classify(
        40.0f, 34.0f, 40.0f, 100.0f, 30.0f, 100.0f,
        1.0f, 1.0f, 21, CoreMoodModel.MOOD_RESTING, 21, 1, 0, 50.0f
    );
    Test.assertEqual(result[0] as Number, CoreMoodModel.MOOD_PRIME);
    return true;
}

(:test)
function testHysteresisDisabledAcrossBuckets(logger as Test.Logger) as Boolean {
    var result = CoreMoodModel.classify(
        40.0f, 34.0f, 40.0f, 100.0f, 30.0f, 100.0f,
        1.0f, 1.0f, 21, CoreMoodModel.MOOD_RESTING, 15, 0, 0, 50.0f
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
        0.5f, 0.5f, 15, -1, 15, 0, 0, 50.0f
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
    n[22] = 1;

    Test.assertEqual(CoreMoodModel.nearestBucket(0, n, 1), 1);
    Test.assertEqual(CoreMoodModel.nearestBucket(23, n, 1), 22);
    // Distance wraps around midnight.
    Test.assertEqual(CoreMoodModel.nearestBucket(23, n, 2), 1);
    Test.assertEqual(CoreMoodModel.nearestBucket(12, n, 5), -1);
    return true;
}

function baselineArrays() as Array {
    var mean = [] as Array<Float>;
    var variance = [] as Array<Float>;
    var n = [] as Array<Number>;
    for (var i = 0; i < CoreMoodModel.BUCKETS; i++) {
        mean.add(0.0f);
        variance.add(100.0f);
        n.add(0);
    }
    return [mean, variance, n];
}

(:test)
function testBaselineAtHourCentre(logger as Test.Logger) as Boolean {
    var arrays = baselineArrays();
    var mean = arrays[0] as Array<Float>;
    var variance = arrays[1] as Array<Float>;
    var n = arrays[2] as Array<Number>;
    mean[21] = 40.0f;
    mean[22] = 60.0f;
    n[21] = 4;
    n[22] = 4;

    // 22:30 is the centre of the 22:00 bucket.
    var result = CoreMoodModel.baselineAt(22 * 3600 + 1800, mean, variance, n);
    assertClose(result[0], 60.0f, 0.001f, "hour centre mean");
    assertClose(result[2], 1.0f, 0.001f, "hour centre confidence");
    return true;
}

(:test)
function testBaselineAtInterpolatesBetweenHours(logger as Test.Logger) as Boolean {
    var arrays = baselineArrays();
    var mean = arrays[0] as Array<Float>;
    var variance = arrays[1] as Array<Float>;
    var n = arrays[2] as Array<Number>;
    mean[21] = 40.0f;
    mean[22] = 60.0f;
    n[21] = 4;
    n[22] = 4;

    // 22:00 is halfway between the 21:30 and 22:30 centres, so the expected
    // value is halfway between the two hourly means -- not the whole
    // 22:00 hour's average.
    var result = CoreMoodModel.baselineAt(22 * 3600, mean, variance, n);
    assertClose(result[0], 50.0f, 0.001f, "interpolated mean");

    // 22:05 is just past that midpoint.
    var early = CoreMoodModel.baselineAt(22 * 3600 + 300, mean, variance, n);
    assertClose(early[0], 51.67f, 0.01f, "early-hour mean");
    return true;
}

(:test)
function testBaselineAtWrapsMidnight(logger as Test.Logger) as Boolean {
    var arrays = baselineArrays();
    var mean = arrays[0] as Array<Float>;
    var variance = arrays[1] as Array<Float>;
    var n = arrays[2] as Array<Number>;
    mean[23] = 80.0f;
    mean[0] = 40.0f;
    n[23] = 4;
    n[0] = 4;

    var result = CoreMoodModel.baselineAt(0, mean, variance, n);
    assertClose(result[0], 60.0f, 0.001f, "midnight interpolation");
    return true;
}

(:test)
function testBaselineAtMissingNeighbourScalesConfidence(
    logger as Test.Logger
) as Boolean {
    var arrays = baselineArrays();
    var mean = arrays[0] as Array<Float>;
    var variance = arrays[1] as Array<Float>;
    var n = arrays[2] as Array<Number>;
    mean[22] = 60.0f;
    n[22] = 4;

    // At 22:00 the 22:00 bucket carries half the weight, so a fully learned
    // bucket there is only half trusted for this time.
    var result = CoreMoodModel.baselineAt(22 * 3600, mean, variance, n);
    assertClose(result[0], 60.0f, 0.001f, "single neighbour mean");
    assertClose(result[2], 0.5f, 0.001f, "single neighbour confidence");
    return true;
}

(:test)
function testBaselineAtNeverBorrowsAcrossTheDay(logger as Test.Logger) as Boolean {
    var arrays = baselineArrays();
    var mean = arrays[0] as Array<Float>;
    var variance = arrays[1] as Array<Float>;
    var n = arrays[2] as Array<Number>;
    // Only a morning baseline exists. A 22:00 reading must not be compared
    // against it.
    mean[8] = 50.0f;
    n[8] = 4;

    var result = CoreMoodModel.baselineAt(22 * 3600, mean, variance, n);
    assertClose(result[2], 0.0f, 0.001f, "no baseline at 22:00");
    return true;
}

(:test)
function testClassifyUsesPerMetricConfidence(logger as Test.Logger) as Boolean {
    // Stress baseline fully learned, body battery not learned at all: the
    // energy axis falls back to the absolute midpoint while stress uses the
    // personal baseline.
    var result = CoreMoodModel.classify(
        60.0f, 60.0f, 40.0f, 100.0f, 0.0f, 0.0f,
        1.0f, 0.0f, 15, -1, 15, 0, 0, 50.0f
    );
    assertClose(result[1] as Float, 2.0f, 0.001f, "relative stress z");
    assertClose(result[2] as Float, 0.5f, 0.001f, "absolute BB z");
    return true;
}
