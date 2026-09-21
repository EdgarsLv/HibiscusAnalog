import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class FlowerSettingsMenu extends WatchUi.Menu2 {

    function initialize() {
        Menu2.initialize({ :title => Rez.Strings.SettingsTitle });

        addItem(new WatchUi.ToggleMenuItem(
            Rez.Strings.ShowMetricsTitle,
            null,
            :showMetrics,
            Application.Properties.getValue("ShowMetrics") as Boolean,
            {}
        ));

        addItem(new WatchUi.ToggleMenuItem(
            Rez.Strings.ThemeOrangeTitle,
            null,
            :orangeTheme,
            (Application.Properties.getValue("Theme") as Number) == 1,
            {}
        ));
    }

}

class FlowerSettingsMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        if (item.getId() == :showMetrics) {
            var toggleItem = item as WatchUi.ToggleMenuItem;
            Application.Properties.setValue("ShowMetrics", toggleItem.isEnabled());
            WatchUi.requestUpdate();
        } else if (item.getId() == :orangeTheme) {
            var toggleItem = item as WatchUi.ToggleMenuItem;
            Application.Properties.setValue("Theme", toggleItem.isEnabled() ? 1 : 0);
            WatchUi.requestUpdate();
        }
    }

}
