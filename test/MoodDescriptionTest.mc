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
    result.add(confidence);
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
    // Percentage points on the 0-100 scale, not a ratio to the baseline:
    // stress of 30 against a usual 15 is a 15-point difference, not 95%.
    Test.assertEqual(CoreMoodDescription.roundedPct(0.0f), 5);
    Test.assertEqual(CoreMoodDescription.roundedPct(10.0f), 10);
    Test.assertEqual(CoreMoodDescription.roundedPct(12.0f), 10);
    Test.assertEqual(CoreMoodDescription.roundedPct(13.0f), 15);
    Test.assertEqual(CoreMoodDescription.roundedPct(-20.0f), 20);
    Test.assertEqual(CoreMoodDescription.roundedPct(15.0f), 15);
    Test.assertEqual(CoreMoodDescription.roundedPct(100.0f), 95);
    return true;
}

(:test)
function testDescriptionTimeOfDay(logger as Test.Logger) as Boolean {
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(0), "night");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(4), "night");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(5), "morning");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(11), "morning");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(12), "afternoon");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(16), "afternoon");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(17), "evening");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(21), "evening");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(22), "night");
    Test.assertEqual(CoreMoodDescription.timeOfDayForBucket(23), "night");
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
        0, 30.0f, 50.0f, 49.0f, 50.0f, 1.0f, 10, 100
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
        2, 70.0f, 50.0f, 49.0f, 50.0f, 1.0f, 10, 100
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
        1, 49.0f, 50.0f, 70.0f, 50.0f, 1.0f, 10, 100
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
        0, 49.0f, 50.0f, 30.0f, 50.0f, 1.0f, 10, 100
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
        0, 30.0f, 50.0f, 30.0f, 50.0f, 1.0f, 10, 100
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
        0, 50.0f, 50.0f, 50.0f, 50.0f, 1.0f, 10, 100
    );
    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_NEUTRAL);
    Test.assertMessage(text.find("{") == null, "no unresolved placeholders");
    Test.assertMessage(text.find("%") == null, "neutral copy has no fake percentages");
    return true;
}

(:test)
function testDescriptionLearningWhenNoBaseline(logger as Test.Logger) as Boolean {
    var text = refreshDescriptionForTest(
        0, 50.0f, 50.0f, 50.0f, 50.0f, 0.0f, 10, 100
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
            1.0f, 10, 100, 0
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
            1.0f, 10, 100, 0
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
function testDescriptionDeterministicAndStable(logger as Test.Logger) as Boolean {
    var first = refreshDescriptionForTest(
        0, 30.0f, 50.0f, 49.0f, 50.0f, 1.0f, 10, 100
    );
    var second = refreshDescriptionForTest(
        0, 30.0f, 50.0f, 49.0f, 50.0f, 1.0f, 10, 100
    );
    Test.assertEqual(first, second);

    // Same mood, bucket, and day: the persisted sentence wins even if the live
    // metrics move slightly. This prevents flicker on redraw.
    CoreMoodDescription.refresh(
        0, false, false,
        descriptionSnapshot(
            34.0f, 50.0f, 10.0f,
            45.0f, 50.0f, 10.0f,
            1.0f, 10, 100, 0
        )
    );
    Test.assertEqual(CoreMoodDescription.activeText, first);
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

(:test)
function testDescriptionNoPercentageFromOneDay(logger as Test.Logger) as Boolean {
    // Confidence 0.25 is a single observed day. A 20-point difference from
    // that is not a claim worth printing as a percentage.
    var text = refreshDescriptionForTest(
        0, 30.0f, 50.0f, 49.0f, 50.0f, 0.25f, 10, 100
    );
    Test.assertEqual(CoreMoodDescription.activeMode, CoreMoodDescription.MODE_LEARNING);
    Test.assertMessage(text.find("%") == null, "no percentage while learning");
    return true;
}

(:test)
function testDescriptionPercentageIsPoints(logger as Test.Logger) as Boolean {
    // Stress 30 against a usual 15: the caption must say 15%, not 95%.
    var text = refreshDescriptionForTest(
        2, 30.0f, 15.0f, 50.0f, 50.0f, 1.0f, 10, 100
    );
    Test.assertMessage(
        text.find("15%") != null, "percentage points in caption: " + text
    );
    Test.assertMessage(text.find("95%") == null, "no ratio explosion");
    return true;
}
