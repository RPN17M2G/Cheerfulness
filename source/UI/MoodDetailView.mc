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
        var top = height > 300 ? 32 : 6;

        deviceContext.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        deviceContext.drawText(
            width / 2, top, Graphics.FONT_SMALL,
            WatchUi.loadResource(Rez.Strings.WhyThisMood) as String,
            Graphics.TEXT_JUSTIFY_CENTER
        );

        var sentenceTop = top + 24;
        var sentenceHeight = height > 300 ? 90 : 64;
        var sentenceArea = new WatchUi.TextArea({
            :text => CoreMoodDescription.activeText,
            :color => Graphics.COLOR_ORANGE,
            :font => [Graphics.FONT_XTINY],
            :locX => WatchUi.LAYOUT_HALIGN_CENTER,
            :locY => sentenceTop,
            :width => width - 20,
            :height => sentenceHeight
        });
        sentenceArea.draw(deviceContext);

        var lines = detailLines();
        var y = sentenceTop + sentenceHeight + 4;
        var lineHeight = deviceContext.getFontHeight(Graphics.FONT_XTINY) + 2;
        deviceContext.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);

        for (var index = 0; index < lines.size(); index++) {
            deviceContext.drawText(
                width / 2, y, Graphics.FONT_XTINY,
                lines[index], Graphics.TEXT_JUSTIFY_CENTER
            );
            y += lineHeight;
        }

        deviceContext.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        deviceContext.drawText(
            width / 2, height - 18, Graphics.FONT_XTINY,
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
            lines.add(
                CoreMoodDescription.timeOfDay() + " · " +
                (_floatValue(snapshot, 6) * 100.0f).toNumber().toString() +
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
