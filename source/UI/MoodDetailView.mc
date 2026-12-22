import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Full-screen explanation opened from "Why This Mood?". It shows the complete
// sentence (not the caption short form) plus the metrics behind it.
class MoodDetailView extends WatchUi.View {

    function initialize() {
        View.initialize();
    }

    function onUpdate(deviceContext as Dc) as Void {
        deviceContext.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        deviceContext.clear();

        var width = deviceContext.getWidth();
        var height = deviceContext.getHeight();
        var font = Graphics.FONT_XTINY;
        var lineHeight = deviceContext.getFontHeight(font) + 1;
        // Proportional safe area: on a round display the usable width shrinks
        // sharply towards the top and bottom edges.
        var margin = (width * 0.14).toNumber();
        var textWidth = width - margin * 2;
        var footerTop = height - (height * 0.09).toNumber() - 12;

        var y = (height * 0.10).toNumber();
        var title = WatchUi.loadResource(Rez.Strings.WhyThisMood) as String;
        var titleFont = Graphics.FONT_SMALL;
        if (deviceContext.getTextWidthInPixels(title, titleFont) > textWidth) {
            titleFont = Graphics.FONT_XTINY;
        }
        deviceContext.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        deviceContext.drawText(
            width / 2, y, titleFont, title, Graphics.TEXT_JUSTIFY_CENTER
        );
        y += deviceContext.getFontHeight(titleFont) + 4;

        // The full sentence is wrapped explicitly: WatchUi.TextArea clips
        // instead of wrapping inside a short box, and the approved sentences are
        // wider than the smallest screens.
        //
        // White, not orange: two-colour MIP displays (Instinct family) map
        // orange to black, which made the whole sentence disappear there.
        deviceContext.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var sentence = UiTextWrap.wrap(
            deviceContext, CoreMoodDescription.activeText, font, textWidth
        );
        for (var s = 0; s < sentence.size(); s++) {
            if (y + lineHeight > footerTop) {
                break;
            }
            deviceContext.drawText(
                width / 2, y, font, sentence[s],
                Graphics.TEXT_JUSTIFY_CENTER
            );
            y += lineHeight;
        }

        y += 4;
        var lines = detailLines();
        deviceContext.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);

        for (var index = 0; index < lines.size(); index++) {
            var wrapped = UiTextWrap.wrap(
                deviceContext, lines[index], font, textWidth
            );
            for (var part = 0; part < wrapped.size(); part++) {
                if (y + lineHeight > footerTop) {
                    break;
                }
                deviceContext.drawText(
                    width / 2, y, font, wrapped[part],
                    Graphics.TEXT_JUSTIFY_CENTER
                );
                y += lineHeight;
            }
        }

        deviceContext.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        deviceContext.drawText(
            width / 2, footerTop, font,
            "BACK to return", Graphics.TEXT_JUSTIFY_CENTER
        );
    }

    private function detailLines() as Array<String> {
        var lines = [] as Array<String>;
        var mode = CoreMoodDescription.activeMode;
        var snapshot = CoreMoodDescription.snapshot();

        if (mode == CoreMoodDescription.MODE_CHAOS) {
            lines.add("This quote came from a chaos roll.");
            lines.add("Your calculated mood returns next time.");
        } else if (mode == CoreMoodDescription.MODE_FORCED) {
            lines.add("Mood set from the menu.");
            lines.add("Metrics are not used for this quote.");
        } else if (mode == CoreMoodDescription.MODE_LEARNING) {
            lines.add("Still learning your baseline.");
            lines.add("Keep opening the widget over a few days.");
        } else if (mode == CoreMoodDescription.MODE_ABSOLUTE) {
            lines.add("Absolute mode — no personal baseline.");
            lines.add(
                "Stress " + _value(snapshot, 0).toString() +
                " · Battery " + _value(snapshot, 3).toString()
            );
        } else {
            lines.add(
                "Stress " + _value(snapshot, 0).toString() +
                " · usual " + _value(snapshot, 1).toString()
            );
            lines.add(
                "Battery " + _value(snapshot, 3).toString() +
                " · usual " + _value(snapshot, 4).toString()
            );
            // Confidence is per metric; report the less learned axis so the
            // number never overstates what the baseline actually knows.
            var learned = _floatValue(snapshot, 6);
            var learnedBB = _floatValue(snapshot, 10);
            if (learnedBB < learned) {
                learned = learnedBB;
            }
            lines.add(
                CoreMoodDescription.timeOfDay() + " · " +
                (learned * 100.0f).toNumber().toString() +
                "% learned"
            );
        }

        return lines;
    }

    private function _value(snapshot as Array<Numeric>, index as Number) as Number {
        if (index >= 0 and index < snapshot.size()) {
            var value = snapshot[index];
            if (value instanceof Number) {
                return value as Number;
            }
            if (value instanceof Float) {
                return (value as Float).toNumber();
            }
        }
        return 0;
    }

    private function _floatValue(
        snapshot as Array<Numeric>,
        index as Number
    ) as Float {
        if (index >= 0 and index < snapshot.size()) {
            var value = snapshot[index];
            if (value instanceof Float) {
                return value as Float;
            }
            if (value instanceof Number) {
                return (value as Number).toFloat();
            }
        }
        return 0.0f;
    }
}

class MoodDetailDelegate extends WatchUi.BehaviorDelegate {

    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

    function onSelect() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }
}
