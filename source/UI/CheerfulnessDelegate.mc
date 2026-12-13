import Toybox.WatchUi;
import Toybox.Lang;

class CheerfulnessDelegate extends WatchUi.BehaviorDelegate {

    var _view as CheerfulnessView;

    function initialize(viewParameter as CheerfulnessView) {
        BehaviorDelegate.initialize();
        _view = viewParameter;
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

    function onSelect() as Boolean {
        var menu = new WatchUi.Menu2({
            :title => WatchUi.loadResource(Rez.Strings.MenuTitle) as String
        });

        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.NextQuote) as String,
            "", :next_quote, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.WhyThisMood) as String,
            "", :why_this_mood, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.CaptionModeLabel) as String,
            "", :caption_mode, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.SelectMood) as String,
            "", :select_mood, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.StressThresholdLabel) as String,
            "", :settings, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.MoodModeLabel) as String,
            "", :mood_mode, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.ResetBaselineLabel) as String,
            "", :reset_baseline, null
        ));

        WatchUi.pushView(menu, new CheerfulnessMenuDelegate(_view), WatchUi.SLIDE_UP);
        return true;
    }
}
