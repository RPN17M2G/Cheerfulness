import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Full-screen explanation opened from "Why This Mood?". It shows the complete
// sentence (not the caption short form) plus the metrics behind it. The body
// scrolls line-by-line on small displays instead of silently clipping text.
class MoodDetailView extends WatchUi.View {

    var _scrollOffset as Number;
    var _maxScroll as Number;

    function initialize() {
        View.initialize();
        _scrollOffset = 0;
        _maxScroll = 0;
    }

    function scrollDown() as Void {
        _scrollOffset = UiScroll.clampOffset(_scrollOffset + 1, _maxScroll);
    }

    function scrollUp() as Void {
        _scrollOffset = UiScroll.clampOffset(_scrollOffset - 1, _maxScroll);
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

        // Build the scrollable body as wrapped lines with a colour per line.
        // The full sentence is wrapped explicitly: WatchUi.TextArea clips
        // instead of wrapping inside a short box, and the approved sentences are
        // wider than the smallest screens.
        //
        // White, not orange: two-colour MIP displays (Instinct family) map
        // orange to black, which made the whole sentence disappear there.
        var entries = [] as Array<String>;
        var colors = [] as Array<Number>;
        var sentence = UiTextWrap.wrap(
            deviceContext, CoreMoodDescription.activeText, font, textWidth
        );
        for (var s = 0; s < sentence.size(); s++) {
            entries.add(sentence[s]);
            colors.add(Graphics.COLOR_WHITE);
        }

        // One blank line separates the sentence from the metric rows.
        entries.add("");
        colors.add(Graphics.COLOR_LT_GRAY);

        var lines = CoreMoodDescription.detailLines();
        for (var index = 0; index < lines.size(); index++) {
            var wrapped = UiTextWrap.wrap(
                deviceContext, lines[index], font, textWidth
            );
            for (var part = 0; part < wrapped.size(); part++) {
                entries.add(wrapped[part]);
                colors.add(Graphics.COLOR_LT_GRAY);
            }
        }

        var contentHeight = footerTop - y;
        var visibleLines = contentHeight > 0 ? contentHeight / lineHeight : 0;
        _maxScroll = UiScroll.maxOffset(entries.size(), visibleLines);
        _scrollOffset = UiScroll.clampOffset(_scrollOffset, _maxScroll);

        for (var lineIndex = _scrollOffset; lineIndex < entries.size(); lineIndex++) {
            if (y + lineHeight > footerTop) {
                break;
            }
            deviceContext.setColor(colors[lineIndex], Graphics.COLOR_TRANSPARENT);
            deviceContext.drawText(
                width / 2, y, font, entries[lineIndex],
                Graphics.TEXT_JUSTIFY_CENTER
            );
            y += lineHeight;
        }

        deviceContext.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        var footer = _maxScroll > 0 ? "UP/DOWN · BACK" : "BACK to return";
        deviceContext.drawText(
            width / 2, footerTop, font, footer,
            Graphics.TEXT_JUSTIFY_CENTER
        );
    }
}

class MoodDetailDelegate extends WatchUi.BehaviorDelegate {

    var _view as MoodDetailView;

    function initialize(view as MoodDetailView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

    function onSelect() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

    function onNextPage() as Boolean {
        _view.scrollDown();
        WatchUi.requestUpdate();
        return true;
    }

    function onPreviousPage() as Boolean {
        _view.scrollUp();
        WatchUi.requestUpdate();
        return true;
    }

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        var direction = evt.getDirection();
        if (direction == WatchUi.SWIPE_UP) {
            _view.scrollDown();
            WatchUi.requestUpdate();
            return true;
        }
        if (direction == WatchUi.SWIPE_DOWN) {
            _view.scrollUp();
            WatchUi.requestUpdate();
            return true;
        }
        return false;
    }
}
