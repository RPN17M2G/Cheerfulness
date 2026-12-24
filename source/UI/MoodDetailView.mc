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
        var lines = CoreMoodDescription.detailLines();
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
