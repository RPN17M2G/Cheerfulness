import Toybox.WatchUi;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

class CheerfulnessView extends WatchUi.View {

    var scrollOffset as Number;
    var activeBitmap as BitmapResource?;
    var moodId as Number;
    var isMoodForced as Boolean;
    var displayQuote as String;
    var descriptionText as String;
    var descriptionShort as String;
    var captionOnMain as Boolean;

    private const SCROLL_STEP = 25;
    private const SCROLL_MAX_OFFSET = -600;
    private const VIEWPORT_SPLIT_RATIO = 0.3f;
    private const TEXT_AREA_TOP_RATIO = 0.35f;
    private const QUOTE_LINE_GAP = 1;
    private const QUOTE_BOTTOM_MARGIN = 4;
    private const QUOTE_EDGE_MARGIN = 6;
    // The printed bezel covers a thin ring inside the geometric circle, so the
    // usable chord is a little smaller than the display radius.
    private const QUOTE_BEZEL_RATIO = 0.022f;
    private const BANNER_TEXT_Y = 3;
    private const SHADOW_OFFSET = 1;
    private const CHAOS_INDICATOR_RIGHT_MARGIN = 8;
    private const CHAOS_INDICATOR_Y = 4;
    private const CAPTION_MARGIN = 8;
    private const CAPTION_PADDING = 2;

    function initialize() {
        View.initialize();
        scrollOffset = 0;
        activeBitmap = null;
        moodId = 0;
        isMoodForced = false;
        displayQuote = "Loading...";
        descriptionText = "";
        descriptionShort = "";
        captionOnMain = true;
    }

    function onLayout(deviceContext as Dc) as Void {
    }

    function onShow() as Void {
        var forced = isMoodForced;
        if (!forced) {
            moodId = CoreBiometrics.determineMood();
        }
        isMoodForced = false;

        refreshDescription(forced);
        CoreQuoteEngine.initialize(moodId);
        loadBitmap(moodId);
        displayQuote = CoreQuoteEngine.activeQuote;
        captionOnMain = CoreBiometrics.captionOnMainScreen();
        scrollOffset = 0;
        WatchUi.requestUpdate();
    }

    // Re-reads the "main screen text" preference after the Options menu changes
    // it, so the caption appears or disappears without reopening the widget.
    function refreshCaptionSetting() as Void {
        captionOnMain = CoreBiometrics.captionOnMainScreen();
        WatchUi.requestUpdate();
    }

    function refreshDescription(forced as Boolean) as Void {
        CoreMoodDescription.refresh(
            moodId,
            forced,
            CoreBiometrics.isChaotic(),
            CoreBiometrics.lastSnapshot()
        );
        descriptionText = CoreMoodDescription.activeText;
        descriptionShort = CoreMoodDescription.activeShort;
    }

    function onHide() as Void {
        activeBitmap = null;
    }

    function loadBitmap(moodIdentifier as Number) as Void {
        activeBitmap = WatchUi.loadResource(
            CoreMood.MOOD_BITMAPS[moodIdentifier]
        ) as BitmapResource;
    }

    function onUpdate(deviceContext as Dc) as Void {
        deviceContext.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        deviceContext.clear();

        var screenWidth = deviceContext.getWidth();
        var screenHeight = deviceContext.getHeight();
        var splitY = (screenHeight * VIEWPORT_SPLIT_RATIO).toNumber();

        deviceContext.setClip(0, 0, screenWidth, splitY);

        if (activeBitmap != null) {
            deviceContext.drawBitmap(0, 0, activeBitmap);
        }
        drawCaptionPlate(deviceContext, screenWidth, screenHeight, splitY);
        drawMoodBanner(deviceContext, screenWidth);
        deviceContext.clearClip();

        deviceContext.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        deviceContext.drawLine(0, splitY, screenWidth, splitY);

        deviceContext.setClip(0, splitY + 1, screenWidth, screenHeight - splitY - 1);
        drawQuote(deviceContext, screenWidth, screenHeight);
        deviceContext.clearClip();
    }

    // Draws the quote by hand instead of using WatchUi.TextArea so each line can
    // be wrapped to the chord of the round display at its own height. A single
    // fixed width (what TextArea gives) makes the bottom lines run under the
    // bezel on large round screens.
    private function drawQuote(
        deviceContext as Dc,
        screenWidth as Number,
        screenHeight as Number
    ) as Void {
        var font = Graphics.FONT_XTINY;
        var lineHeight = deviceContext.getFontHeight(font) + QUOTE_LINE_GAP;
        var centerY = screenHeight / 2.0f;
        var radius = (screenWidth < screenHeight ? screenWidth : screenHeight) / 2.0f -
            screenWidth * QUOTE_BEZEL_RATIO;
        var bottom = screenHeight - QUOTE_BOTTOM_MARGIN;
        var y = (screenHeight * TEXT_AREA_TOP_RATIO).toNumber() + scrollOffset;
        var paragraphs = UiTextWrap.splitLines(displayQuote);

        deviceContext.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);

        for (var p = 0; p < paragraphs.size(); p++) {
            var paragraph = paragraphs[p];
            if (paragraph.length() == 0) {
                // Quotes store the attribution after a blank line. Half a line
                // of separation keeps it visually distinct without spending
                // space the quote needs.
                if (p + 1 < paragraphs.size()) {
                    y += lineHeight / 2;
                }
                continue;
            }

            var words = UiTextWrap.splitWords(paragraph);
            var current = "";
            var index = 0;
            while (index < words.size()) {
                var word = words[index];
                var candidate = current.length() == 0 ? word : current + " " + word;
                var available = quoteWidthAt(deviceContext, radius, centerY, y,
                    lineHeight, screenWidth);

                if (available <= 0) {
                    return;
                }
                if (deviceContext.getTextWidthInPixels(candidate, font) <= available) {
                    current = candidate;
                    index++;
                    continue;
                }

                // The candidate does not fit at this height. Flush the line and
                // retry the same word on the next line, where the circle chord
                // is narrower again; if even one word cannot fit, stop rather
                // than drawing underneath the bezel.
                if (current.length() == 0) {
                    return;
                }
                if (y + lineHeight > bottom) {
                    return;
                }
                deviceContext.drawText(
                    screenWidth / 2, y, font, current,
                    Graphics.TEXT_JUSTIFY_CENTER
                );
                y += lineHeight;
                current = "";
            }

            if (current.length() > 0) {
                var finalAvailable = quoteWidthAt(deviceContext, radius, centerY, y,
                    lineHeight, screenWidth);
                if (finalAvailable <= 0 or
                    deviceContext.getTextWidthInPixels(current, font) > finalAvailable or
                    y + lineHeight > bottom) {
                    return;
                }
                deviceContext.drawText(
                    screenWidth / 2, y, font, current,
                    Graphics.TEXT_JUSTIFY_CENTER
                );
                y += lineHeight;
            }
        }
    }

    private function quoteWidthAt(
        deviceContext as Dc,
        radius as Float,
        centerY as Float,
        lineY as Number,
        lineHeight as Number,
        screenWidth as Number
    ) as Number {
        var lineCenter = lineY.toFloat() + (lineHeight / 2).toFloat();
        var dy = CoreMoodModel.absFloat(centerY - lineCenter);
        if (dy >= radius) {
            return 0;
        }
        var chord = 2.0f * Math.sqrt(radius * radius - dy * dy);
        var available = chord.toNumber() - QUOTE_EDGE_MARGIN * 2;
        var widest = screenWidth - QUOTE_EDGE_MARGIN * 2;
        return available < widest ? available : widest;
    }

    private function drawCaptionPlate(
        deviceContext as Dc,
        screenWidth as Number,
        screenHeight as Number,
        splitY as Number
    ) as Void {
        var text = descriptionShort;
        if (!captionOnMain or text == null or text.length() == 0) {
            return;
        }

        var font = Graphics.FONT_XTINY;
        var lineHeight = deviceContext.getFontHeight(font);
        var widest = screenWidth - CAPTION_MARGIN * 2;
        var lines = UiTextWrap.wrap(deviceContext, text, font, widest);

        // The approved short strings are not guaranteed to fit one line on the
        // smallest screens, and WatchUi.TextArea clips rather than wraps when the
        // box is only a couple of lines tall. Wrapping explicitly keeps the copy
        // readable; the plate simply grows upward for a rare third line.
        var plateHeight = lines.size() * lineHeight + CAPTION_PADDING * 2;
        var plateY = splitY - plateHeight;
        if (plateY < 0) {
            plateY = 0;
        }

        // Round displays are much narrower near the top edge, and the plate sits
        // high above the centre. Narrow the wrap to the chord of the circle at
        // the first line so no letter hides behind the bezel. Two or three passes
        // are enough because tightening the width can only add a line.
        var radius = (screenWidth < screenHeight ? screenWidth : screenHeight) / 2.0f -
            screenWidth * QUOTE_BEZEL_RATIO;
        var centerY = screenHeight / 2.0f;
        for (var pass = 0; pass < 3; pass++) {
            var lineCenter = plateY + CAPTION_PADDING + lineHeight / 2;
            var dy = centerY - lineCenter.toFloat();
            if (dy >= radius) {
                return;
            }
            var chord = 2.0f * Math.sqrt(radius * radius - dy * dy);
            var safeWidth = chord.toNumber() - CAPTION_MARGIN * 2;
            if (safeWidth >= widest) {
                break;
            }
            if (safeWidth < lineHeight * 3) {
                return;
            }
            var tightened = UiTextWrap.wrap(deviceContext, text, font, safeWidth);
            var tightenedHeight = tightened.size() * lineHeight +
                CAPTION_PADDING * 2;
            var tightenedY = splitY - tightenedHeight;
            if (tightenedY < 0) {
                tightenedY = 0;
            }
            lines = tightened;
            plateHeight = tightenedHeight;
            plateY = tightenedY;
        }

        // Very small displays cannot hold the mood label and the caption in the
        // photo band without them colliding. Rather than covering the label or
        // stealing space from the quote, the caption is left to the detail view
        // on those devices, so the main screen stays clean.
        var bannerBottom = BANNER_TEXT_Y +
            deviceContext.getFontHeight(Graphics.FONT_SMALL) + SHADOW_OFFSET;
        if (plateY < bannerBottom) {
            return;
        }

        deviceContext.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        deviceContext.fillRectangle(0, plateY, screenWidth, plateHeight);

        deviceContext.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        deviceContext.drawLine(0, plateY, screenWidth, plateY);

        deviceContext.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var y = plateY + CAPTION_PADDING;
        for (var i = 0; i < lines.size(); i++) {
            deviceContext.drawText(
                screenWidth / 2, y, font, lines[i],
                Graphics.TEXT_JUSTIFY_CENTER
            );
            y += lineHeight;
        }
    }

    private function drawMoodBanner(
        deviceContext as Dc,
        screenWidth as Number
    ) as Void {
        var label = CoreMoodDescription.displayMoodLabel(moodId);
        var centerX = screenWidth / 2;

        drawShadowedText(
            deviceContext, centerX, BANNER_TEXT_Y,
            Graphics.FONT_SMALL, label,
            Graphics.COLOR_WHITE, Graphics.COLOR_BLACK,
            false
        );

        if (CoreBiometrics.isChaotic()) {
            var chaosText = "CHAOS";
            var chaosWidth = deviceContext.getTextWidthInPixels(
                chaosText, Graphics.FONT_XTINY
            );
            var labelWidth = deviceContext.getTextWidthInPixels(
                label, Graphics.FONT_SMALL
            );
            var chaosLeft = screenWidth - CHAOS_INDICATOR_RIGHT_MARGIN - chaosWidth;
            var labelRight = centerX + labelWidth / 2;

            if (chaosLeft > labelRight + 4) {
                drawShadowedText(
                    deviceContext,
                    screenWidth - CHAOS_INDICATOR_RIGHT_MARGIN,
                    CHAOS_INDICATOR_Y,
                    Graphics.FONT_XTINY, chaosText,
                    Graphics.COLOR_WHITE, Graphics.COLOR_BLACK,
                    true
                );
            }
        }
    }

    private function drawShadowedText(
        deviceContext as Dc,
        x as Number, y as Number,
        font as FontDefinition, text as String,
        foregroundColor as Number, shadowColor as Number,
        rightAligned as Boolean
    ) as Void {
        var justifyFlag = rightAligned
            ? Graphics.TEXT_JUSTIFY_RIGHT
            : Graphics.TEXT_JUSTIFY_CENTER;

        deviceContext.setColor(shadowColor, Graphics.COLOR_TRANSPARENT);

        for (var dx = -SHADOW_OFFSET; dx <= SHADOW_OFFSET; dx += SHADOW_OFFSET) {
            for (var dy = -SHADOW_OFFSET; dy <= SHADOW_OFFSET; dy += SHADOW_OFFSET) {
                if (dx == 0 && dy == 0) { continue; }
                deviceContext.drawText(x + dx, y + dy, font, text, justifyFlag);
            }
        }

        deviceContext.setColor(foregroundColor, Graphics.COLOR_TRANSPARENT);
        deviceContext.drawText(x, y, font, text, justifyFlag);
    }

    function clampScrollOffset() as Void {
        if (scrollOffset > 0) {
            scrollOffset = 0;
        }
        if (scrollOffset < SCROLL_MAX_OFFSET) {
            scrollOffset = SCROLL_MAX_OFFSET;
        }
    }

    function scrollDown() as Void {
        scrollOffset -= SCROLL_STEP;

        if (scrollOffset < SCROLL_MAX_OFFSET) {
            scrollOffset = SCROLL_MAX_OFFSET;
        }
    }

    function scrollUp() as Void {
        scrollOffset += SCROLL_STEP;

        if (scrollOffset > 0) {
            scrollOffset = 0;
        }
    }
}
