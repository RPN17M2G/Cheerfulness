import Toybox.Graphics;
import Toybox.Lang;

// Shared word wrapping for the UI. String.split() is unavailable at this API
// level, so words are scanned with substring(). Callers draw the returned lines
// themselves so they keep full control of colour and justification.
module UiTextWrap {

    // Splits on single spaces, collapsing runs of spaces. Exposed separately so
    // the splitting logic can be unit tested without a drawing context.
    //
    // Note: Monkey C compares String references with !=, so a fresh substring
    // never equals the " " literal. equals() compares contents, which is what
    // the split needs; using != here silently produced a single overlong line.
    function splitWords(text as String) as Array<String> {
        var words = [] as Array<String>;
        var wordStart = 0;
        var length = text.length();

        for (var i = 0; i <= length; i++) {
            var atEnd = i == length;
            if (!atEnd and !text.substring(i, i + 1).equals(" ")) {
                continue;
            }
            if (i > wordStart) {
                words.add(text.substring(wordStart, i));
            }
            wordStart = i + 1;
        }

        return words;
    }

    // Splits on newlines so callers can keep a quote and its attribution on
    // separate paragraphs. Empty strings are preserved for blank lines.
    function splitLines(text as String) as Array<String> {
        var lines = [] as Array<String>;
        var lineStart = 0;
        var length = text.length();

        for (var i = 0; i <= length; i++) {
            var atEnd = i == length;
            if (!atEnd and !text.substring(i, i + 1).equals("\n")) {
                continue;
            }
            var line = text.substring(lineStart, i);
            if (line.length() > 0 and
                line.substring(line.length() - 1, line.length()).equals("\r")) {
                line = line.substring(0, line.length() - 1);
            }
            lines.add(line);
            lineStart = i + 1;
        }

        return lines;
    }

    // Greedy word wrap. A single word wider than maxWidth is kept whole; there
    // is nothing useful to break it into at this API level.
    function wrap(
        deviceContext as Dc,
        text as String,
        font as FontDefinition,
        maxWidth as Number
    ) as Array<String> {
        var lines = [] as Array<String>;
        var words = splitWords(text);
        var current = "";

        for (var index = 0; index < words.size(); index++) {
            var word = words[index];
            var candidate = current.length() == 0
                ? word
                : current + " " + word;

            if (deviceContext.getTextWidthInPixels(candidate, font) <= maxWidth) {
                current = candidate;
            } else {
                if (current.length() > 0) {
                    lines.add(current);
                }
                current = word;
            }
        }

        if (current.length() > 0) {
            lines.add(current);
        }

        return lines;
    }
}

// Pure pagination helpers for scrollable text views. Kept separate from the
// drawing code so the clamping rules can be unit tested without a Dc.
module UiScroll {

    // Number of lines that must be scrolled past to reach the final line.
    function maxOffset(totalLines as Number, visibleLines as Number) as Number {
        if (visibleLines <= 0) {
            return totalLines > 0 ? totalLines : 0;
        }
        var extra = totalLines - visibleLines;
        return extra > 0 ? extra : 0;
    }

    function clampOffset(offset as Number, maxOffsetValue as Number) as Number {
        if (offset < 0) {
            return 0;
        }
        if (offset > maxOffsetValue) {
            return maxOffsetValue;
        }
        return offset;
    }
}
