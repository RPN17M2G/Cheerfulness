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
function testDescriptionDeterministicAndStable(logger as Test.Logger) as Boolean {
    var first = refreshDescriptionForTest(
        0, 30.0f, 50.0f, 49.0f, 50.0f, 1.0f, 20, 100
    );
    var second = refreshDescriptionForTest(
        0, 30.0f, 50.0f, 49.0f, 50.0f, 1.0f, 20, 100
    );
    Test.assertEqual(first, second);

    // Same mood, bucket, and day: the persisted sentence wins even if the live
    // metrics move slightly. This prevents flicker on redraw.
    CoreMoodDescription.refresh(
        0, false, false,
        descriptionSnapshot(
            34.0f, 50.0f, 10.0f,
            45.0f, 50.0f, 10.0f,
            1.0f, 20, 100, 0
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
