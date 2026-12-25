import Toybox.Application;
import Toybox.WatchUi;
import Toybox.Lang;

class CheerfulnessMenuDelegate extends WatchUi.Menu2InputDelegate {

    var _view as CheerfulnessView;

    private const MOOD_SYMBOLS = [
        :mood_resting, :mood_prime, :mood_burnout, :mood_wired
    ];

    function initialize(view as CheerfulnessView) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item as MenuItem) {
        var identifier = item.getId() as Symbol;

        if (identifier.equals(:next_quote)) {
            onNextQuote();
        } else if (identifier.equals(:why_this_mood)) {
            onWhyThisMood();
        } else if (identifier.equals(:caption_mode)) {
            onCaptionMode();
        } else if (identifier.equals(:select_mood)) {
            onSelectMood();
        } else if (identifier.equals(:settings)) {
            onSettings();
        } else if (identifier.equals(:mood_mode)) {
            onMoodMode();
        } else if (identifier.equals(:reset_baseline)) {
            onResetBaseline();
        } else {
            onForceMood(identifier);
        }
    }

    private function onNextQuote() as Boolean {
        CoreQuoteEngine.advance(_view.moodId);
        _view.scrollOffset = 0;
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        WatchUi.requestUpdate();
        return true;
    }

    private function onWhyThisMood() as Boolean {
        var detailView = new MoodDetailView();
        WatchUi.pushView(
            detailView,
            new MoodDetailDelegate(detailView),
            WatchUi.SLIDE_UP
        );
        return true;
    }

    private function onCaptionMode() as Boolean {
        var showOnMain = CoreBiometrics.captionOnMainScreen();
        var menu = new WatchUi.Menu2({
            :title => WatchUi.loadResource(Rez.Strings.CaptionModeLabel) as String
        });

        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.CaptionModeShow) as String,
            showOnMain ? "(current)" : "",
            :caption_show, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.CaptionModeDetailOnly) as String,
            showOnMain ? "" : "(current)",
            :caption_detail_only, null
        ));

        WatchUi.pushView(
            menu, new CaptionModeInputDelegate(_view), WatchUi.SLIDE_UP
        );
        return true;
    }

    private function onSelectMood() as Boolean {
        var menu = new WatchUi.Menu2({
            :title => WatchUi.loadResource(Rez.Strings.SelectMood) as String
        });

        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.MoodRestingLabel) as String,
            "", :mood_resting, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.MoodPrimeLabel) as String,
            "", :mood_prime, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.MoodBurnoutLabel) as String,
            "", :mood_burnout, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.MoodWiredLabel) as String,
            "", :mood_wired, null
        ));

        WatchUi.pushView(menu, self, WatchUi.SLIDE_UP);
        return true;
    }

    private function onForceMood(identifier as Symbol) as Boolean {
        for (var index = 0; index < MOOD_SYMBOLS.size(); index++) {
            if (identifier.equals(MOOD_SYMBOLS[index])) {
                _view.moodId = index;
                _view.isMoodForced = true;
                CoreBiometrics.clearChaos();
                CoreMoodDescription.clear();
                CoreQuoteEngine.initialize(index);
                _view.loadBitmap(index);
                _view.refreshDescription(true);
                _view.scrollOffset = 0;
                WatchUi.popView(WatchUi.SLIDE_DOWN);
                WatchUi.popView(WatchUi.SLIDE_DOWN);
                WatchUi.requestUpdate();
                return true;
            }
        }
        return false;
    }

    private function onSettings() as Boolean {
        var currentThreshold = CoreBiometrics.stressThreshold();

        var thresholdOptions = [30, 40, 50, 60, 70, 80];
        var menu = new WatchUi.Menu2({
            :title => WatchUi.loadResource(Rez.Strings.StressThresholdLabel) as String
        });

        for (var i = 0; i < thresholdOptions.size(); i++) {
            var optionValue = thresholdOptions[i];
            var sublabel = optionValue == currentThreshold ? "(current)" : "";
            menu.addItem(new WatchUi.MenuItem(
                optionValue.toString(), sublabel, null, null
            ));
        }

        WatchUi.pushView(menu, new SettingsInputDelegate(_view), WatchUi.SLIDE_UP);
        return true;
    }

    private function onMoodMode() as Boolean {
        var currentMode = CoreBiometrics.moodMode();
        var menu = new WatchUi.Menu2({
            :title => WatchUi.loadResource(Rez.Strings.MoodModeLabel) as String
        });

        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.MoodModeTime) as String,
            currentMode == CoreBiometrics.MODE_TIME ? "(current)" : "",
            :mode_time, null
        ));
        menu.addItem(new WatchUi.MenuItem(
            WatchUi.loadResource(Rez.Strings.MoodModeAbsolute) as String,
            currentMode == CoreBiometrics.MODE_ABSOLUTE ? "(current)" : "",
            :mode_absolute, null
        ));

        WatchUi.pushView(menu, new MoodModeInputDelegate(_view), WatchUi.SLIDE_UP);
        return true;
    }

    private function onResetBaseline() as Boolean {
        CoreMoodBaseline.reset();
        CoreBiometrics.clearCachedResult();
        CoreMoodDescription.clear();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        WatchUi.requestUpdate();
        return true;
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class CaptionModeInputDelegate extends WatchUi.Menu2InputDelegate {

    var _view as CheerfulnessView;

    function initialize(view as CheerfulnessView) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item as MenuItem) {
        var identifier = item.getId() as Symbol;
        CoreBiometrics.setCaptionOnMainScreen(
            identifier.equals(:caption_show)
        );

        WatchUi.popView(WatchUi.SLIDE_DOWN);
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        _view.refreshCaptionSetting();
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class MoodModeInputDelegate extends WatchUi.Menu2InputDelegate {

    var _view as CheerfulnessView;

    function initialize(view as CheerfulnessView) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item as MenuItem) {
        var identifier = item.getId() as Symbol;
        if (identifier.equals(:mode_absolute)) {
            CoreBiometrics.setMoodMode(CoreBiometrics.MODE_ABSOLUTE);
        } else {
            CoreBiometrics.setMoodMode(CoreBiometrics.MODE_TIME);
        }
        CoreMoodDescription.clear();

        WatchUi.popView(WatchUi.SLIDE_DOWN);
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        WatchUi.requestUpdate();
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}

class SettingsInputDelegate extends WatchUi.Menu2InputDelegate {

    var _view as CheerfulnessView;

    function initialize(view as CheerfulnessView) {
        Menu2InputDelegate.initialize();
        _view = view;
    }

    function onSelect(item as MenuItem) {
        Application.Storage.setValue("stressThreshold", item.getLabel());
        CoreBiometrics.clearCachedResult();
        CoreMoodDescription.clear();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        WatchUi.requestUpdate();
    }

    function onBack() {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
    }
}
