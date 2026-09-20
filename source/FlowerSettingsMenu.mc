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
        }
    }

}
