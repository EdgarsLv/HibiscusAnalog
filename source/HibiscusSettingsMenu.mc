import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Theme property values, in display order.
const THEME_NAMES = [
    Rez.Strings.ThemeRed, Rez.Strings.ThemeOrange, Rez.Strings.ThemeGreen, Rez.Strings.ThemeBlue,
    Rez.Strings.ThemePink, Rez.Strings.ThemePurple, Rez.Strings.ThemeTurquoise, Rez.Strings.ThemeGold,
    Rez.Strings.ThemeCoral, Rez.Strings.ThemeMint, Rez.Strings.ThemeSkyBlue, Rez.Strings.ThemeMagenta,
    Rez.Strings.ThemeBurgundy, Rez.Strings.ThemeRoseGold, Rez.Strings.ThemeLavender,
    Rez.Strings.ThemeEmerald, Rez.Strings.ThemeSapphire, Rez.Strings.ThemeIceBlue
] as Array<ResourceId>;
const THEME_VALUES = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17] as Array<Number>;
const HAND_NAMES = [Rez.Strings.HandClassic, Rez.Strings.HandSkeleton, Rez.Strings.HandModern] as Array<ResourceId>;
const HAND_VALUES = [0, 1, 2] as Array<Number>;
const CALORIE_NAMES = [
    Rez.Strings.Kcal1500, Rez.Strings.Kcal2000, Rez.Strings.Kcal2500,
    Rez.Strings.Kcal3000, Rez.Strings.Kcal3500, Rez.Strings.Kcal4000
] as Array<ResourceId>;
const CALORIE_VALUES = [1500, 2000, 2500, 3000, 3500, 4000] as Array<Number>;

// Build these only while displaying settings.
function accentNames() as Array<ResourceId> {
    return ([Rez.Strings.MatchTheme] as Array<ResourceId>).addAll(THEME_NAMES);
}

function accentValues() as Array<Number> {
    return ([-1] as Array<Number>).addAll(THEME_VALUES);
}

// Ring1Metric/Ring2Metric/Ring3Metric property values, in display order.
// Must stay in sync with the METRIC_* constants in HibiscusView.mc.
const METRIC_NAMES = [
    Rez.Strings.MetricHeartRate,
    Rez.Strings.MetricSteps,
    Rez.Strings.MetricCalories,
    Rez.Strings.MetricAltitude,
    Rez.Strings.MetricDistance,
    Rez.Strings.MetricFloors,
    Rez.Strings.MetricNotifications,
    Rez.Strings.MetricActiveMinutes,
    Rez.Strings.MetricStress,
    Rez.Strings.MetricBattery,
] as Array<ResourceId>;
const METRIC_VALUES = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9] as Array<Number>;

// METRIC_NAMES/METRIC_VALUES filtered down to what isMetricSupported() (see
// HibiscusView.mc) says this device actually has, so an unsupported metric is
// never selectable in the first place — the other half of the two-places
// guard described in CLAUDE.md; the render-path half lives in
// HibiscusView.metricValueText().
function supportedMetricNames() as Array<ResourceId> {
    var names = [] as Array<ResourceId>;
    for (var i = 0; i < METRIC_VALUES.size(); i++) {
        if (isMetricSupported(METRIC_VALUES[i])) {
            names.add(METRIC_NAMES[i]);
        }
    }
    return names;
}

function supportedMetricValues() as Array<Number> {
    var values = [] as Array<Number>;
    for (var i = 0; i < METRIC_VALUES.size(); i++) {
        if (isMetricSupported(METRIC_VALUES[i])) {
            values.add(METRIC_VALUES[i]);
        }
    }
    return values;
}

// Show the exact tint used by the selected layer.
class HibiscusThemeSwatch extends WatchUi.Drawable {
    private var _id as Number;
    private var _accent as Boolean;

    function initialize(id as Number, accent as Boolean) {
        Drawable.initialize({});
        _id = id;
        _accent = accent;
    }

    function draw(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var radius = (w < h ? w : h) / 3;
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        var colors = _id == -1 ? themeColors() : THEME_COLORS[_id];
        dc.setColor(colors[_accent ? 1 : 0], Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(w / 2, h / 2, radius);
    }
}

class HibiscusSettingsMenu extends WatchUi.Menu2 {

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

        addItem(new WatchUi.ToggleMenuItem(
            Rez.Strings.ShowSecondsTitle,
            null,
            :showSeconds,
            Application.Properties.getValue("ShowSeconds") as Boolean,
            {}
        ));

        addValueItem(Rez.Strings.ThemeTitle, THEME_NAMES, THEME_VALUES, "Theme", :theme);

        addValueItem(Rez.Strings.AccentTitle, accentNames(), accentValues(), "Accent", :accent);
        addValueItem(Rez.Strings.HandStyleTitle, HAND_NAMES, HAND_VALUES, "HandStyle", :handStyle);
        addItem(new WatchUi.ToggleMenuItem(
            Rez.Strings.MinimalistTitle, null, :minimalist,
            Application.Properties.getValue("Minimalist") as Boolean, {}
        ));
        addValueItem(Rez.Strings.CalorieScaleTitle, CALORIE_NAMES, CALORIE_VALUES, "CalorieScale", :calorieScale);

        var metricNames = supportedMetricNames();
        var metricValues = supportedMetricValues();
        addValueItem(Rez.Strings.Ring1Title, metricNames, metricValues, "Ring1Metric", :ring1Metric);
        addValueItem(Rez.Strings.Ring2Title, metricNames, metricValues, "Ring2Metric", :ring2Metric);
        addValueItem(Rez.Strings.Ring3Title, metricNames, metricValues, "Ring3Metric", :ring3Metric);
    }

    // Adds a MenuItem showing the current value's name as its sub-label;
    // HibiscusSettingsMenuDelegate.onSelect() opens the matching picker.
    private function addValueItem(title as ResourceId, names as Array<ResourceId>, values as Array<Number>, propertyKey as String, id as Symbol) as Void {
        var current = Application.Properties.getValue(propertyKey);
        var index = values.indexOf(current);
        if (index < 0) {
            index = 0;
        }
        if (id == :theme || id == :accent) {
            addItem(new WatchUi.IconMenuItem(title, names[index], id, new HibiscusThemeSwatch(values[index], id == :accent), null));
        } else {
            addItem(new WatchUi.MenuItem(title, names[index], id, {}));
        }
    }

}

class HibiscusSettingsMenuDelegate extends WatchUi.Menu2InputDelegate {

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
        } else if (item.getId() == :showSeconds) {
            var toggleItem = item as WatchUi.ToggleMenuItem;
            Application.Properties.setValue("ShowSeconds", toggleItem.isEnabled());
            WatchUi.requestUpdate();
        } else if (item.getId() == :theme) {
            pushValuePicker(Rez.Strings.ThemeTitle, THEME_NAMES, THEME_VALUES, "Theme", item);
        } else if (item.getId() == :accent) {
            pushValuePicker(Rez.Strings.AccentTitle, accentNames(), accentValues(), "Accent", item);
        } else if (item.getId() == :handStyle) {
            pushValuePicker(Rez.Strings.HandStyleTitle, HAND_NAMES, HAND_VALUES, "HandStyle", item);
        } else if (item.getId() == :minimalist) {
            Application.Properties.setValue("Minimalist", (item as WatchUi.ToggleMenuItem).isEnabled());
            WatchUi.requestUpdate();
        } else if (item.getId() == :calorieScale) {
            pushValuePicker(Rez.Strings.CalorieScaleTitle, CALORIE_NAMES, CALORIE_VALUES, "CalorieScale", item);
        } else if (item.getId() == :ring1Metric) {
            pushValuePicker(Rez.Strings.Ring1Title, supportedMetricNames(), supportedMetricValues(), "Ring1Metric", item);
        } else if (item.getId() == :ring2Metric) {
            pushValuePicker(Rez.Strings.Ring2Title, supportedMetricNames(), supportedMetricValues(), "Ring2Metric", item);
        } else if (item.getId() == :ring3Metric) {
            pushValuePicker(Rez.Strings.Ring3Title, supportedMetricNames(), supportedMetricValues(), "Ring3Metric", item);
        }
    }

    private function pushValuePicker(title as ResourceId, names as Array<ResourceId>, values as Array<Number>, propertyKey as String, parentItem as WatchUi.MenuItem) as Void {
        WatchUi.pushView(
            new HibiscusValueMenu(title, names, values, propertyKey),
            new HibiscusValueMenuDelegate(propertyKey, names, values, parentItem),
            WatchUi.SLIDE_LEFT
        );
    }

}

// Reusable "pick one of N" menu: renders `names[i]` for each `values[i]` and
// writes the chosen value back to `propertyKey` on selection.
class HibiscusValueMenu extends WatchUi.Menu2 {

    function initialize(title as ResourceId, names as Array<ResourceId>, values as Array<Number>, propertyKey as String) {
        Menu2.initialize({ :title => title });

        var current = Application.Properties.getValue(propertyKey);
        for (var i = 0; i < names.size(); i++) {
            var subLabel = values[i].equals(current) ? Rez.Strings.Selected : null;
            if (propertyKey.equals("Theme") || propertyKey.equals("Accent")) {
                addItem(new WatchUi.IconMenuItem(names[i], subLabel, i, new HibiscusThemeSwatch(values[i], propertyKey.equals("Accent")), null));
            } else {
                addItem(new WatchUi.MenuItem(names[i], subLabel, i, {}));
            }
        }
    }

}

class HibiscusValueMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _propertyKey as String;
    private var _names as Array<ResourceId>;
    private var _values as Array<Number>;
    // The parent menu's item that opened this picker (e.g. "Theme"), so its
    // sub-label can be refreshed to match the new selection before popping
    // back — otherwise it keeps showing the value it was constructed with.
    private var _parentItem as WatchUi.MenuItem;

    function initialize(propertyKey as String, names as Array<ResourceId>, values as Array<Number>, parentItem as WatchUi.MenuItem) {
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
        if (_parentItem instanceof WatchUi.IconMenuItem) {
            (_parentItem as WatchUi.IconMenuItem).setIcon(new HibiscusThemeSwatch(_values[index], _propertyKey.equals("Accent")));
        }
        WatchUi.requestUpdate();
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
    }

}
