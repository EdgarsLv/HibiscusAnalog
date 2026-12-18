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

// Build these only while displaying settings.
function accentNames() as Array<ResourceId> {
    return ([Rez.Strings.MatchTheme] as Array<ResourceId>).addAll(THEME_NAMES);
}

function accentValues() as Array<Number> {
    return ([-1] as Array<Number>).addAll(THEME_VALUES);
}

// Ring1Metric/Ring2Metric/Ring3Metric property values (Metrics ids, see
// HibiscusMetrics.mc), in menu order; METRIC_NAMES[i] names METRIC_VALUES[i].
const METRIC_NAMES = [
    Rez.Strings.MetricHeartRate,
    Rez.Strings.MetricSteps,
    Rez.Strings.MetricDistance,
    Rez.Strings.MetricCalories,
    Rez.Strings.MetricFloors,
    Rez.Strings.MetricIntensityDay,
    Rez.Strings.MetricIntensityWeek,
    Rez.Strings.MetricBodyBattery,
    Rez.Strings.MetricStress,
    Rez.Strings.MetricSleepScore,
    Rez.Strings.MetricRecovery,
    Rez.Strings.MetricPulseOx,
    Rez.Strings.MetricRespiration,
    Rez.Strings.MetricAltitude,
    Rez.Strings.MetricSunrise,
    Rez.Strings.MetricSunset,
    Rez.Strings.MetricNotifications,
    Rez.Strings.MetricBattery,
] as Array<ResourceId>;
const METRIC_VALUES = [0, 1, 4, 2, 5, 7, 10, 11, 8, 15, 14, 13, 12, 3, 16, 17, 6, 9] as Array<Number>;

// METRIC_NAMES/METRIC_VALUES filtered down to what isMetricSupported() (see
// HibiscusMetrics.mc) says this device actually has, so an unsupported metric is
// never selectable in the first place — the other half of the two-places
// guard; the render-path half lives in Metrics.read().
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

// On-watch settings menu (long press on the watch face > Settings).
// Settings are grouped by kind, each group shown with a summary of its
// current values, so the main menu stays short. Style has only one setting,
// so it is not a group: it keeps its own title ("Hand style") and opens the
// hand list directly (it becomes a Style group when a second shape setting
// is added).
//
//   Colors         Red, Match theme              -> Theme, Accent color
//   Hand style     Classic                       -> hand style list
//   Data Fields    Calories, Steps, Heart Rate   -> Ring 1, Ring 2, Ring 3
//   Display        Metrics, Date, Seconds        -> Show Metrics, Show Date,
//                                                   Show Seconds, Show Status Icons,
//                                                   Minimalist mode
//   Custom goals   8.0 km, 2000 kcal             -> Distance goal, Calories goal
//                                                   (HibiscusGoals.mc)
//   Rate watch face                                 (until Garmin's rating screen has opened)
//
// The same properties, in the same groups and order, are editable in the
// Garmin Connect app: edit resources-standard/settings/settings.xml, then run
// tools/make_device_settings.py (per-watch copies without the metrics that
// watch can't show; this menu hides those at runtime).
class HibiscusSettingsMenu extends WatchUi.Menu2 {

    function initialize() {
        Menu2.initialize({ :title => Rez.Strings.SettingsTitle });
        addItem(new WatchUi.MenuItem(Rez.Strings.ColorsTitle, groupSummary(:colors), :colors, {}));
        addItem(valueItem(Rez.Strings.HandStyleTitle, HAND_NAMES, HAND_VALUES, "HandStyle", :handStyle));
        addItem(new WatchUi.MenuItem(Rez.Strings.FieldsTitle, groupSummary(:fields), :fields, {}));
        addItem(new WatchUi.MenuItem(Rez.Strings.DisplayTitle, groupSummary(:display), :display, {}));
        addItem(new WatchUi.MenuItem(Rez.Strings.GoalsTitle, groupSummary(:goals), :goals, {}));
        // Last, so it doesn't push the real settings down. Hidden once Garmin's
        // rating screen has opened (see RateConfirmDelegate); the Approach S70
        // has no review API.
        if (WatchUi has :makeReviewTokenRequest && Application.Storage.getValue(RATING_SHOWN_KEY) != true) {
            addItem(new WatchUi.MenuItem(Rez.Strings.RateTitle, null, :rate, {}));
        }
    }

}

// Colors group: theme (background + accent) and the accent override.
class HibiscusColorsMenu extends WatchUi.Menu2 {

    function initialize() {
        Menu2.initialize({ :title => Rez.Strings.ColorsTitle });
        addItem(valueItem(Rez.Strings.ThemeTitle, THEME_NAMES, THEME_VALUES, "Theme", :theme));
        addItem(valueItem(Rez.Strings.AccentTitle, accentNames(), accentValues(), "Accent", :accent));
    }

}

// Data Fields group: what each metric ring shows.
class HibiscusFieldsMenu extends WatchUi.Menu2 {

    function initialize() {
        Menu2.initialize({ :title => Rez.Strings.FieldsTitle });
        var metricNames = supportedMetricNames();
        var metricValues = supportedMetricValues();
        addItem(valueItem(Rez.Strings.Ring1Title, metricNames, metricValues, "Ring1Metric", :ring1Metric));
        addItem(valueItem(Rez.Strings.Ring2Title, metricNames, metricValues, "Ring2Metric", :ring2Metric));
        addItem(valueItem(Rez.Strings.Ring3Title, metricNames, metricValues, "Ring3Metric", :ring3Metric));
    }

}

// Custom goals group: the targets that fill the distance and calories rings
// (only those this watch can measure).
class HibiscusGoalsMenu extends WatchUi.Menu2 {

    function initialize() {
        Menu2.initialize({ :title => Rez.Strings.GoalsTitle });
        if (isMetricSupported(4)) { // Distance
            addItem(Goals.menuItem(Goals.DISTANCE, :distanceGoal));
        }
        if (isMetricSupported(2)) { // Calories
            addItem(Goals.menuItem(Goals.CALORIES, :caloriesGoal));
        }
    }

}

// Display group: on/off toggles for what the face shows. Minimalist mode
// hides the metrics and the date.
class HibiscusDisplayMenu extends WatchUi.Menu2 {

    function initialize() {
        Menu2.initialize({ :title => Rez.Strings.DisplayTitle });
        addItem(toggleItem(Rez.Strings.ShowMetricsTitle, "ShowMetrics", :showMetrics));
        addItem(toggleItem(Rez.Strings.ShowDateTitle, "ShowDate", :showDate));
        addItem(toggleItem(Rez.Strings.ShowSecondsTitle, "ShowSeconds", :showSeconds));
        addItem(toggleItem(Rez.Strings.ShowStatusTitle, "ShowStatus", :showStatus));
        addItem(toggleItem(Rez.Strings.MinimalistTitle, "Minimalist", :minimalist));
    }

}

// Main menu sub-label of a group: its most important current values.
function groupSummary(group as Symbol) as String? {
    if (group == :colors) {
        return menuText(currentName(THEME_NAMES, THEME_VALUES, "Theme")) + ", "
            + menuText(currentName(accentNames(), accentValues(), "Accent"));
    } else if (group == :fields) {
        // The three ring metrics, top to bottom
        return menuText(currentName(METRIC_NAMES, METRIC_VALUES, "Ring1Metric")) + ", "
            + menuText(currentName(METRIC_NAMES, METRIC_VALUES, "Ring2Metric")) + ", "
            + menuText(currentName(METRIC_NAMES, METRIC_VALUES, "Ring3Metric"));
    } else if (group == :display) {
        // What is switched on (Minimalist mode replaces metrics and date)
        var parts = [] as Array<ResourceId>;
        if (isOn("Minimalist")) {
            parts.add(Rez.Strings.MinimalistTitle);
        } else {
            if (isOn("ShowMetrics")) { parts.add(Rez.Strings.SummaryMetrics); }
            if (isOn("ShowDate")) { parts.add(Rez.Strings.SummaryDate); }
        }
        if (isOn("ShowSeconds")) { parts.add(Rez.Strings.SummarySeconds); }
        if (isOn("ShowStatus") && !isOn("Minimalist")) { parts.add(Rez.Strings.SummaryStatus); }
        var text = "";
        for (var i = 0; i < parts.size(); i++) {
            text += (i > 0 ? ", " : "") + menuText(parts[i]);
        }
        return text.length() > 0 ? text : null;
    } else if (group == :goals) {
        // "8.0 km, 2000 kcal" (only the goals this watch can measure)
        var text = isMetricSupported(4) ? Goals.format(Goals.DISTANCE, Goals.get(Goals.DISTANCE)) : "";
        if (isMetricSupported(2)) {
            text += (text.length() > 0 ? ", " : "") + Goals.format(Goals.CALORIES, Goals.get(Goals.CALORIES));
        }
        return text.length() > 0 ? text : null;
    }
    return null;
}

function isOn(propertyKey as String) as Boolean {
    return Application.Properties.getValue(propertyKey) == true;
}

function menuText(id as ResourceId) as String {
    return WatchUi.loadResource(id) as String;
}

// Name of the property's current value (first entry if the stored value is unknown).
function currentName(names as Array<ResourceId>, values as Array<Number>, propertyKey as String) as ResourceId {
    var index = values.indexOf(Application.Properties.getValue(propertyKey));
    return names[index < 0 ? 0 : index];
}

// MenuItem showing the current value's name as its sub-label; the delegate
// opens the matching picker.
function valueItem(title as ResourceId, names as Array<ResourceId>, values as Array<Number>, propertyKey as String, id as Symbol) as WatchUi.MenuItem {
    return new WatchUi.MenuItem(title, currentName(names, values, propertyKey), id, {});
}

function toggleItem(title as ResourceId, propertyKey as String, id as Symbol) as WatchUi.ToggleMenuItem {
    return new WatchUi.ToggleMenuItem(title, null, id, Application.Properties.getValue(propertyKey) as Boolean, {});
}

// Handles the main menu and the groups: opens groups and option lists, saves
// toggles in place. groupItem = the main menu item of the open group (null on
// the main menu); its summary is refreshed on back, so a change shows there
// right away.
class HibiscusSettingsMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _groupItem as WatchUi.MenuItem?;

    function initialize(groupItem as WatchUi.MenuItem?) {
        Menu2InputDelegate.initialize();
        _groupItem = groupItem;
    }

    function onBack() as Void {
        var groupItem = _groupItem;
        if (groupItem != null) {
            groupItem.setSubLabel(groupSummary(groupItem.getId() as Symbol));
        }
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :colors) {
            WatchUi.pushView(new HibiscusColorsMenu(), new HibiscusSettingsMenuDelegate(item), WatchUi.SLIDE_LEFT);
        } else if (id == :fields) {
            WatchUi.pushView(new HibiscusFieldsMenu(), new HibiscusSettingsMenuDelegate(item), WatchUi.SLIDE_LEFT);
        } else if (id == :display) {
            WatchUi.pushView(new HibiscusDisplayMenu(), new HibiscusSettingsMenuDelegate(item), WatchUi.SLIDE_LEFT);
        } else if (id == :goals) {
            WatchUi.pushView(new HibiscusGoalsMenu(), new HibiscusSettingsMenuDelegate(item), WatchUi.SLIDE_LEFT);
        } else if (id == :rate) {
            WatchUi.pushView(new WatchUi.Confirmation(menuText(Rez.Strings.RatePrompt)),
                new RateConfirmDelegate(), WatchUi.SLIDE_IMMEDIATE);
        } else if (id == :theme) {
            pushValuePicker(Rez.Strings.ThemeTitle, THEME_NAMES, THEME_VALUES, "Theme", item);
        } else if (id == :accent) {
            pushValuePicker(Rez.Strings.AccentTitle, accentNames(), accentValues(), "Accent", item);
        } else if (id == :handStyle) {
            pushValuePicker(Rez.Strings.HandStyleTitle, HAND_NAMES, HAND_VALUES, "HandStyle", item);
        } else if (id == :distanceGoal) {
            Goals.pushPicker(Goals.DISTANCE, item);
        } else if (id == :caloriesGoal) {
            Goals.pushPicker(Goals.CALORIES, item);
        } else if (id == :ring1Metric) {
            pushValuePicker(Rez.Strings.Ring1Title, supportedMetricNames(), supportedMetricValues(), "Ring1Metric", item);
        } else if (id == :ring2Metric) {
            pushValuePicker(Rez.Strings.Ring2Title, supportedMetricNames(), supportedMetricValues(), "Ring2Metric", item);
        } else if (id == :ring3Metric) {
            pushValuePicker(Rez.Strings.Ring3Title, supportedMetricNames(), supportedMetricValues(), "Ring3Metric", item);
        } else if (id == :showSeconds) {
            saveToggle(item, "ShowSeconds");
        } else if (id == :showStatus) {
            saveToggle(item, "ShowStatus");
        } else if (id == :showMetrics) {
            saveToggle(item, "ShowMetrics");
        } else if (id == :showDate) {
            saveToggle(item, "ShowDate");
        } else if (id == :minimalist) {
            saveToggle(item, "Minimalist");
        }
    }

    private function saveToggle(item as WatchUi.MenuItem, propertyKey as String) as Void {
        Application.Properties.setValue(propertyKey, (item as WatchUi.ToggleMenuItem).isEnabled());
        WatchUi.requestUpdate();
    }

    private function pushValuePicker(title as ResourceId, names as Array<ResourceId>, values as Array<Number>, propertyKey as String, parentItem as WatchUi.MenuItem) as Void {
        WatchUi.pushView(
            new HibiscusValueMenu(title, names, values, propertyKey),
            new HibiscusValueMenuDelegate(propertyKey, names, values, parentItem),
            WatchUi.SLIDE_LEFT
        );
    }

}

// "Leave a rating?" yes/no (same as Turbine / WildCat). On yes, Garmin decides
// whether this app may ask for a review now; if allowed, Garmin's own star
// rating screen opens. Works with the Store version on a real watch, not
// sideloaded builds; the simulator usually reports it as unavailable. Once the
// rating screen has opened, RATING_SHOWN_KEY is saved and the menu item no
// longer shows. Not in the Garmin Connect app: it is an action, not a setting.
const RATING_SHOWN_KEY = "RatingShown";

class RateConfirmDelegate extends WatchUi.ConfirmationDelegate {

    function initialize() {
        ConfirmationDelegate.initialize();
    }

    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            WatchUi.makeReviewTokenRequest(method(:onReviewToken));
        }
        return true;
    }

    function onReviewToken(status as WatchUi.ReviewRequestStatus, token as WatchUi.ReviewResponseToken?) as Void {
        if (status == WatchUi.REVIEW_REQUEST_STATUS_GRANTED && token != null) {
            Application.Storage.setValue(RATING_SHOWN_KEY, true);
            WatchUi.startUserReview(token);
        } else if (WatchUi has :showToast) {
            WatchUi.showToast(Rez.Strings.RateUnavailable, null);
        }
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
        WatchUi.requestUpdate();
        WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
    }

}
