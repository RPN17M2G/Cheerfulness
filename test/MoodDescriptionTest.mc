import Toybox.Lang;
import Toybox.Test;

function descriptionSnapshot(
    stress as Float,
    meanStress as Float,
    spreadStress as Float,
    bodyBattery as Float,
    meanBB as Float,
    spreadBB as Float,
    confidence as Float,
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
    result.add(confidence);
    result.add(bucket);
    result.add(dayKey);
    result.add(mode);
    return result;
}

function descriptionSnapshotAxes(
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
    mode as Number
) as Array<Numeric> {
    var result = descriptionSnapshot(
        stress, meanStress, spreadStress,
        bodyBattery, meanBB, spreadBB,
        (stressConfidence + bbConfidence) * 0.5f,
        bucket, dayKey, mode
    );
    result.add(stressConfidence);
    result.add(bbConfidence);
    return result;
}

function descriptionSnapshotWithReadings(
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
    hasBB as Boolean
) as Array<Numeric> {
    var result = descriptionSnapshotAxes(
        stress, meanStress, spreadStress,
        bodyBattery, meanBB, spreadBB,
        stressConfidence, bbConfidence,
        bucket, dayKey, mode
    );
    result.add(hasStress ? 1.0f : 0.0f);
    result.add(hasBB ? 1.0f : 0.0f);
    return result;
}

function refreshDescriptionForTest(
    mood as Number,
    stress as Float,
    meanStress as Float,
    bodyBattery as Float,
    meanBB as Float,
    confidence as Float,
    bucket as Number,
    dayKey as Number
) as String {
    CoreMoodDescription.clear();
    CoreMoodDescription.refresh(
        mood, false, false,
        descriptionSnapshot(
            stress, meanStress, 10.0f,
            bodyBattery, meanBB, 10.0f,
            confidence, bucket, dayKey, 0
        )
    );
    return CoreMoodDescription.activeText;
}

(:test)
function testDescriptionRounding(logger as Test.Logger) as Boolean {
    Test.assertEqual(CoreMoodDescription.roundedPct(0.0f, 50.0f), 5);
    Test.assertEqual(CoreMoodDescription.roundedPct(10.0f, 50.0f), 20);
    Test.assertEqual(CoreMoodDescription.roundedPct(12.0f, 50.0f), 25);
    Test.assertEqual(CoreMoodDescription.roundedPct(-20.0f, 50.0f), 40);
    Test.assertEqual(CoreMoodDescription.roundedPct(100.0f, 50.0f), 95);
    Test.assertEqual(CoreMoodDescription.roundedPct(5.0f, 0.0f), 95);
    return true;
}

(:test)
function testDescriptionTimeOfDay(logger as Test.Logger) as Boolean {
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(0), "night");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(9), "night");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(10), "morning");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(23), "morning");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(24), "afternoon");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(33), "afternoon");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(34), "evening");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(43), "evening");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(44), "night");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(47), "night");
    return true;
}

(:test)
function testDescriptionFormatting(logger as Test.Logger) as Boolean {
    var formatted = CoreMoodDescription.formatText(
        "You're {stressDropPct}% more relaxed for {timeOfDay}!",
        20, 15, "morning"
    );
    Test.assertEqual(formatted, "You're 20% more relaxed for morning!");
    Test.assertMessage(formatted.find("{") == null, "all placeholders resolved");
    return true;
}

(:test)
function testDescriptionStressDownIsTruthful(logger as Test.Logger) as Boolean {
    var text = refreshDescriptionForTest(
        0, 30.0f, 50.0f, 49.0f, 50.0f, 1.0f, 20, 100
    );
    var lower = text.toLower();
    Test.assertMessage(text.length() > 0, "description exists");
    Test.assertMessage(text.find("{") == null, "no unresolved placeholders");
    Test.assertMessage(
        lower.find("above") == null and lower.find("high") == null,
        "down-stress copy never claims stress is high"
    );
    Test.assertMessage(
        lower.find("relaxed") != null or lower.find("calmer") != null or
        lower.find("tension") != null or lower.find("below") != null,
        "down-stress copy states a real drop: " + text
    );
    return true;
}

(:test)
function testDescriptionStressUpIsTruthful(logger as Test.Logger) as Boolean {
    var text = refreshDescriptionForTest(
        2, 70.0f, 50.0f, 49.0f, 50.0f, 1.0f, 20, 100
    );
    Test.assertMessage(text.find("{") == null, "no unresolved placeholders");
    Test.assertMessage(
        text.find("relaxed") == null and text.find("calmer") == null and
        text.find("below") == null,
        "up-stress copy never claims stress is low"
    );
    Test.assertMessage(
        text.find("above") != null or text.find("high") != null or
        text.find("tension") != null,
        "up-stress copy states a real rise"
    );
    return true;
}

(:test)
function testDescriptionEnergyUpIsTruthful(logger as Test.Logger) as Boolean {
    var text = refreshDescriptionForTest(
        1, 49.0f, 50.0f, 70.0f, 50.0f, 1.0f, 20, 100
    );
    Test.assertMessage(text.find("{") == null, "no unresolved placeholders");
    Test.assertMessage(
        text.find("below") == null and text.find("low") == null,
        "up-energy copy never claims battery is low"
    );
    Test.assertMessage(
        text.find("charged") != null or text.find("ahead") != null or
        text.find("charge") != null or text.find("battery") != null,
        "up-energy copy states a real rise"
    );
    return true;
}

(:test)
function testDescriptionEnergyDownIsTruthful(logger as Test.Logger) as Boolean {
    var text = refreshDescriptionForTest(
        0, 49.0f, 50.0f, 30.0f, 50.0f, 1.0f, 20, 100
    );
    Test.assertMessage(text.find("{") == null, "no unresolved placeholders");
    Test.assertMessage(
        text.find("above") == null and text.find("ahead") == null,
        "down-energy copy never claims battery is high"
    );
    Test.assertMessage(
        text.find("battery") != null or text.find("charge") != null or
        text.find("low") != null or text.find("running") != null,
        "down-energy copy states a real drop"
    );
    return true;
}

(:test)
function testDescriptionBothAxes(logger as Test.Logger) as Boolean {
    var text = refreshDescriptionForTest(
        0, 30.0f, 50.0f, 30.0f, 50.0f, 1.0f, 20, 100
    );
    Test.assertMessage(text.find("{") == null, "no unresolved placeholders");
    Test.assertMessage(
        text.find("Calm and low") != null or text.find("Quiet system") != null,
        "both-axis copy is used when stress and battery move together"
    );
    return true;
}

(:test)
function testDescriptionNeutralFallback(logger as Test.Logger) as Boolean {
    var text = refreshDescriptionForTest(
        0, 50.0f, 50.0f, 50.0f, 50.0f, 1.0f, 20, 100
    );
    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_NEUTRAL);
    Test.assertMessage(text.find("{") == null, "no unresolved placeholders");
    Test.assertMessage(text.find("%") == null, "neutral copy has no fake percentages");
    return true;
}

(:test)
function testDescriptionLearningWhenNoBaseline(logger as Test.Logger) as Boolean {
    var text = refreshDescriptionForTest(
        0, 50.0f, 50.0f, 50.0f, 50.0f, 0.0f, 20, 100
    );
    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_LEARNING);
    Test.assertMessage(text.find("Still learning") != null, "learning copy is used");
    Test.assertMessage(text.find("{") == null, "no unresolved placeholders");
    return true;
}

(:test)
function testDescriptionForcedMoodIsNeutral(logger as Test.Logger) as Boolean {
    CoreMoodDescription.clear();
    CoreMoodDescription.refresh(
        2, true, false,
        descriptionSnapshot(
            70.0f, 50.0f, 10.0f,
            30.0f, 50.0f, 10.0f,
            1.0f, 20, 100, 0
        )
    );
    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_FORCED);
    Test.assertMessage(
        CoreMoodDescription.activeText.find("%") == null,
        "forced copy does not use metrics"
    );
    Test.assertMessage(
        CoreMoodDescription.activeText.find("{") == null,
        "no unresolved placeholders"
    );
    return true;
}

(:test)
function testDescriptionChaosCopy(logger as Test.Logger) as Boolean {
    CoreMoodDescription.clear();
    CoreMoodDescription.refresh(
        0, false, true,
        descriptionSnapshot(
            30.0f, 50.0f, 10.0f,
            40.0f, 50.0f, 10.0f,
            1.0f, 20, 100, 0
        )
    );
    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_CHAOS);
    Test.assertEqual(CoreMoodDescription.activeText, CoreMoodDescription.CHAOS_TEXT);
    Test.assertMessage(
        CoreMoodDescription.activeShort.find("Chaos roll") != null,
        "short chaos caption exists"
    );
    return true;
}

(:test)
function testDescriptionDeterministicButNotStale(logger as Test.Logger) as Boolean {
    var first = refreshDescriptionForTest(
        0, 30.0f, 50.0f, 49.0f, 50.0f, 1.0f, 20, 100
    );
    var second = refreshDescriptionForTest(
        0, 30.0f, 50.0f, 49.0f, 50.0f, 1.0f, 20, 100
    );
    Test.assertEqual(first, second);

    // Same mood, bucket, and day, but the live metrics moved: the sentence must
    // stay truthful to the current snapshot instead of restoring stale numbers.
    CoreMoodDescription.refresh(
        0, false, false,
        descriptionSnapshot(
            34.0f, 50.0f, 10.0f,
            45.0f, 50.0f, 10.0f,
            1.0f, 20, 100, 0
        )
    );
    Test.assertMessage(
        CoreMoodDescription.activeShort.find("30%") != null,
        "main caption updates to the new percentage: " +
        CoreMoodDescription.activeShort
    );
    Test.assertMessage(
        CoreMoodDescription.activeText.find("30%") != null,
        "detail sentence uses the same new percentage"
    );
    var lines = CoreMoodDescription.detailLines();
    Test.assertMessage(
        lines[0].find("-30%") != null,
        "detail metrics use the same new percentage: " + lines[0]
    );
    return true;
}

(:test)
function testDetailLinesMatchCaptionPercentage(logger as Test.Logger) as Boolean {
    CoreMoodDescription.clear();
    CoreMoodDescription.refresh(
        0, false, false,
        descriptionSnapshot(
            29.6f, 50.4f, 10.0f,
            49.6f, 50.0f, 10.0f,
            1.0f, 20, 100, 0
        )
    );

    Test.assertMessage(
        CoreMoodDescription.activeShort.find("40%") != null,
        "caption shows the rounded stress drop: " +
        CoreMoodDescription.activeShort
    );
    var lines = CoreMoodDescription.detailLines();
    Test.assertEqual(lines.size(), 3);
    Test.assertMessage(
        lines[0].find("Stress 30") != null and lines[0].find("usual 50") != null and
        lines[0].find("-40%") != null,
        "detail shows the same rounded points and percentage: " + lines[0]
    );
    Test.assertMessage(
        lines[1].find("near usual") != null,
        "small battery delta does not invent a percentage: " + lines[1]
    );
    Test.assertMessage(
        lines[2].find("100% learned") != null,
        "learning confidence is shown: " + lines[2]
    );
    return true;
}

(:test)
function testDetailLinesMatchBothAxisPercentages(logger as Test.Logger) as Boolean {
    CoreMoodDescription.clear();
    CoreMoodDescription.refresh(
        1, false, false,
        descriptionSnapshot(
            30.0f, 50.0f, 10.0f,
            75.0f, 50.0f, 10.0f,
            1.0f, 20, 100, 0
        )
    );

    Test.assertMessage(
        CoreMoodDescription.activeText.find("40%") != null and
        CoreMoodDescription.activeText.find("50%") != null,
        "full sentence uses both axis percentages: " +
        CoreMoodDescription.activeText
    );
    var lines = CoreMoodDescription.detailLines();
    Test.assertMessage(
        lines[0].find("-40%") != null,
        "stress row matches the sentence: " + lines[0]
    );
    Test.assertMessage(
        lines[1].find("+50%") != null,
        "battery row matches the sentence: " + lines[1]
    );
    return true;
}

(:test)
function testUnlearnedAxisIsNotComparedToZero(logger as Test.Logger) as Boolean {
    CoreMoodDescription.clear();
    CoreMoodDescription.refresh(
        0, false, false,
        descriptionSnapshotAxes(
            30.0f, 50.0f, 10.0f,
            70.0f, 0.0f, 10.0f,
            1.0f, 0.0f, 20, 100, 0
        )
    );

    Test.assertMessage(
        CoreMoodDescription.activeText.find("40%") != null,
        "caption uses only the learned stress axis: " +
        CoreMoodDescription.activeText
    );
    Test.assertMessage(
        CoreMoodDescription.activeText.find("95%") == null,
        "unlearned battery axis never produces a 95% claim"
    );
    var lines = CoreMoodDescription.detailLines();
    Test.assertMessage(
        lines[0].find("-40%") != null,
        "learned stress row matches the caption: " + lines[0]
    );
    Test.assertMessage(
        lines[1].find("no baseline yet") != null,
        "unlearned battery row is marked as lacking a baseline: " + lines[1]
    );
    return true;
}

(:test)
function testDescriptionFallsBackToOtherAxisWhenDirectionUnsupported(logger as Test.Logger) as Boolean {
    CoreMoodDescription.clear();
    // Resting with stress slightly above usual and battery below usual. The
    // stress-up direction has no approved Resting copy, so the caption should
    // use the supported battery-down sentence, not neutral "Restful" copy.
    CoreMoodDescription.refresh(
        0, false, false,
        descriptionSnapshotWithReadings(
            44.3f, 39.7f, 15.0f,
            55.0f, 58.4f, 18.4f,
            1.0f, 1.0f, 5, 0, 0, true, true
        )
    );

    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_METRIC);
    Test.assertMessage(
        CoreMoodDescription.activeShort.find("5%") != null and
        CoreMoodDescription.activeShort.find("low") != null,
        "caption uses the truthful battery drop: " + CoreMoodDescription.activeShort
    );
    var lines = CoreMoodDescription.detailLines();
    Test.assertMessage(
        lines[0].find("+10%") != null,
        "detail still reports the stress rise: " + lines[0]
    );
    Test.assertMessage(
        lines[1].find("-5%") != null,
        "detail battery percentage matches the caption: " + lines[1]
    );
    return true;
}

(:test)
function testDescriptionUsesGenericFallbackInsteadOfContradictoryNeutral(logger as Test.Logger) as Boolean {
    CoreMoodDescription.clear();
    // Prime: stress +10%, battery -6%, both without approved Prime copy.
    // Previously this fell back to neutral "Balanced/Steady/Calm" copy.
    CoreMoodDescription.refresh(
        1, false, false,
        descriptionSnapshotWithReadings(
            55.0f, 50.0f, 20.0f,
            47.0f, 50.0f, 20.0f,
            1.0f, 1.0f, 16, 0, 0, true, true
        )
    );

    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_GENERIC);
    Test.assertEqual(CoreMoodDescription.activeText, CoreMoodDescription.FALLBACK_TEXT);
    Test.assertEqual(CoreMoodDescription.activeShort, CoreMoodDescription.FALLBACK_SHORT);
    var lines = CoreMoodDescription.detailLines();
    Test.assertEqual(lines.size(), 3);
    Test.assertMessage(lines[0].find("+10%") != null, "stress rise is still explained: " + lines[0]);
    Test.assertMessage(lines[1].find("-5%") != null, "battery drop is still explained: " + lines[1]);
    return true;
}

(:test)
function testMissingCurrentReadingIsNotShownAsBaselineMatch(logger as Test.Logger) as Boolean {
    CoreMoodDescription.clear();
    // No live stress sample, battery near usual: must not claim calm copy or
    // invent "Stress 50 / usual 50: near usual".
    CoreMoodDescription.refresh(
        0, false, false,
        descriptionSnapshotWithReadings(
            50.0f, 50.0f, 10.0f,
            50.0f, 50.0f, 10.0f,
            1.0f, 1.0f, 20, 0, 0, false, true
        )
    );

    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_GENERIC);
    Test.assertEqual(CoreMoodDescription.activeShort, CoreMoodDescription.FALLBACK_SHORT);
    var lines = CoreMoodDescription.detailLines();
    Test.assertEqual(lines[0], "Stress — · no current reading");
    Test.assertMessage(
        lines[1].find("near usual") != null,
        "available battery reading still renders normally: " + lines[1]
    );
    return true;
}

(:test)
function testMissingAxisStillAllowsAvailableMetricCaption(logger as Test.Logger) as Boolean {
    CoreMoodDescription.clear();
    CoreMoodDescription.refresh(
        0, false, false,
        descriptionSnapshotWithReadings(
            50.0f, 50.0f, 10.0f,
            40.0f, 50.0f, 10.0f,
            1.0f, 1.0f, 20, 0, 0, false, true
        )
    );

    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_METRIC);
    Test.assertMessage(
        CoreMoodDescription.activeShort.find("20%") != null,
        "caption uses the axis that has a live reading: " + CoreMoodDescription.activeShort
    );
    var lines = CoreMoodDescription.detailLines();
    Test.assertEqual(lines[0], "Stress — · no current reading");
    Test.assertMessage(lines[1].find("-20%") != null, "battery row matches caption: " + lines[1]);
    return true;
}

(:test)
function testAbsoluteModeWithMissingReadingUsesGenericCaption(logger as Test.Logger) as Boolean {
    CoreMoodDescription.clear();
    CoreMoodDescription.refresh(
        1, false, false,
        descriptionSnapshotWithReadings(
            50.0f, 0.0f, 0.0f,
            50.0f, 0.0f, 0.0f,
            0.0f, 0.0f, 20, 0, 1, false, true
        )
    );

    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_ABSOLUTE);
    Test.assertEqual(CoreMoodDescription.activeShort, CoreMoodDescription.FALLBACK_SHORT);
    var lines = CoreMoodDescription.detailLines();
    Test.assertEqual(lines.size(), 2);
    Test.assertEqual(lines[0], "Absolute mode — no personal baseline.");
    Test.assertEqual(lines[1], "Stress — · Battery 50");

    // With both live readings present, absolute mode keeps its neutral copy
    // and shows both numbers.
    CoreMoodDescription.refresh(
        1, false, false,
        descriptionSnapshotWithReadings(
            50.0f, 0.0f, 0.0f,
            50.0f, 0.0f, 0.0f,
            0.0f, 0.0f, 20, 0, 1, true, true
        )
    );
    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_ABSOLUTE);
    Test.assertMessage(
        CoreMoodDescription.activeShort != CoreMoodDescription.FALLBACK_SHORT,
        "absolute mode with readings uses mood copy"
    );
    var fullLines = CoreMoodDescription.detailLines();
    Test.assertEqual(fullLines[1], "Stress 50 · Battery 50");
    return true;
}

(:test)
function testDescriptionApprovedCounts(logger as Test.Logger) as Boolean {
    for (var mood = 0; mood < CoreMoodDescriptions.MOOD_COUNT; mood++) {
        var texts = CoreMoodDescriptions.TEXTS[mood] as Array<String>;
        Test.assertMessage(texts.size() >= 10, "at least 10 approved entries");
        Test.assertMessage(texts.size() <= 20, "at most 20 approved entries");
    }
    return true;
}

(:test)
function testCaptionOnMainScreenPreference(logger as Test.Logger) as Boolean {
    var original = CoreBiometrics.captionOnMainScreen();

    CoreBiometrics.setCaptionOnMainScreen(false);
    Test.assertMessage(
        !CoreBiometrics.captionOnMainScreen(), "preference turns off"
    );

    CoreBiometrics.setCaptionOnMainScreen(true);
    Test.assertMessage(
        CoreBiometrics.captionOnMainScreen(), "preference turns on"
    );

    // Clearing the cached description must not reset a display preference.
    CoreBiometrics.setCaptionOnMainScreen(false);
    CoreMoodDescription.clear();
    Test.assertMessage(
        !CoreBiometrics.captionOnMainScreen(), "preference survives clear()"
    );

    CoreBiometrics.setCaptionOnMainScreen(original);
    return true;
}

(:test)
function testTextWrapSplitsOnSpaces(logger as Test.Logger) as Boolean {
    var words = UiTextWrap.splitWords(
        "Still learning your morning rhythm. Rest when you can!"
    );
    Test.assertMessage(words.size() == 9, "splits every word");
    Test.assertMessage(words[0].equals("Still"), "first word");
    Test.assertMessage(words[4].equals("rhythm."), "punctuation kept");
    Test.assertMessage(words[8].equals("can!"), "last word");

    // Runs of spaces collapse instead of producing empty words.
    Test.assertMessage(UiTextWrap.splitWords("a  b").size() == 2, "collapses");
    Test.assertMessage(UiTextWrap.splitWords("").size() == 0, "empty text");
    return true;
}

(:test)
function testTextWrapSplitsParagraphs(logger as Test.Logger) as Boolean {
    // Quotes store the attribution after a blank line; the blank line must
    // survive so the quote body and the attribution stay visually separate.
    var parts = UiTextWrap.splitLines("Body text.\n\n- Author, Source");
    Test.assertMessage(parts.size() == 3, "keeps the blank line");
    Test.assertMessage(parts[0].equals("Body text."), "body text");
    Test.assertMessage(parts[1].length() == 0, "blank line is empty");
    Test.assertMessage(parts[2].equals("- Author, Source"), "attribution");

    var crlf = UiTextWrap.splitLines("a\r\nb");
    Test.assertMessage(crlf.size() == 2, "crlf splits into two lines");
    Test.assertMessage(crlf[0].equals("a"), "crlf drops the carriage return");
    Test.assertMessage(crlf[1].equals("b"), "crlf second line");

    Test.assertMessage(UiTextWrap.splitLines("").size() == 1, "empty text");
    return true;
}
