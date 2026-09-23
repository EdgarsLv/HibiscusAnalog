import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Theme property values, in display order.
const THEME_NAMES = [Rez.Strings.ThemeRed, Rez.Strings.ThemeOrange, Rez.Strings.ThemeGreen, Rez.Strings.ThemeBlue];
const THEME_VALUES = [0, 1, 2, 3];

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
            Rez.Strings.ShowDateTitle,
            null,
            :showDate,
            Application.Properties.getValue("ShowDate") as Boolean,
            {}
        ));

        var theme = Application.Properties.getValue("Theme") as Number;
        var themeIndex = THEME_VALUES.indexOf(theme);
        var themeName = themeIndex >= 0 ? THEME_NAMES[themeIndex] : THEME_NAMES[0];

        addItem(new WatchUi.MenuItem(
            Rez.Strings.ThemeTitle,
            themeName,
            :theme,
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
        } else if (item.getId() == :showDate) {
            var toggleItem = item as WatchUi.ToggleMenuItem;
            Application.Properties.setValue("ShowDate", toggleItem.isEnabled());
            WatchUi.requestUpdate();
        } else if (item.getId() == :theme) {
            WatchUi.pushView(
                new FlowerValueMenu(Rez.Strings.ThemeTitle, THEME_NAMES, THEME_VALUES, "Theme"),
                new FlowerValueMenuDelegate("Theme", THEME_NAMES, THEME_VALUES, item),
                WatchUi.SLIDE_LEFT
            );
        }
    }

}

// Reusable "pick one of N" menu: renders `names[i]` for each `values[i]` and
// writes the chosen value back to `propertyKey` on selection.
class FlowerValueMenu extends WatchUi.Menu2 {

    function initialize(title, names as Array, values as Array, propertyKey as String) {
        Menu2.initialize({ :title => title });

        var current = Application.Properties.getValue(propertyKey);
        for (var i = 0; i < names.size(); i++) {
            addItem(new WatchUi.MenuItem(
                names[i],
                values[i].equals(current) ? "Selected" : null,
                i,
                {}
            ));
        }
    }

}

class FlowerValueMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _propertyKey as String;
    private var _names as Array;
    private var _values as Array;
    // The parent menu's item that opened this picker (e.g. "Theme"), so its
    // sub-label can be refreshed to match the new selection before popping
    // back — otherwise it keeps showing the value it was constructed with.
    private var _parentItem as WatchUi.MenuItem;

    function initialize(propertyKey as String, names as Array, values as Array, parentItem as WatchUi.MenuItem) {
        Menu2InputDelegate.initialize();
        _propertyKey = propertyKey;
        _names = names;
        _values = values;
        _parentItem = parentItem;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var index = item.getId() as Number;
        Application.Properties.setValue(_propertyKey, _values[index]);
        _parentItem.setSubLabel(_names[index]);
        WatchUi.requestUpdate();
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
    }

}
