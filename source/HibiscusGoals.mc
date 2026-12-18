import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// Custom goals: daily targets the watch doesn't provide itself, set by the user
// (watch menu: Custom goals > Distance goal / Calories goal, or the Garmin
// Connect app settings). They fill the progress arc of the distance and
// calories rings. Same approach as Parallax (ParallaxGoals.mc) / Sparkler.
module Goals {
    // ---- Adjustable settings ----

    // Distance, in the watch's units (km or mi)
    const DISTANCE_DEFAULT = 8.0; // used when the setting is missing
    const DISTANCE_STEP = 0.5; // picker step on the watch
    const DISTANCE_MAX = 60.0; // picker range: DISTANCE_STEP .. DISTANCE_MAX

    // Calories, in kcal
    const CALORIES_DEFAULT = 2000;
    const CALORIES_STEP = 100;
    const CALORIES_MAX = 10000;

    // ----

    const DISTANCE = 0;
    const CALORIES = 1;

    function key(goal as Number) as String {
        return goal == DISTANCE ? "DistanceGoal" : "CaloriesGoal";
    }

    function title(goal as Number) as ResourceId {
        return goal == DISTANCE ? Rez.Strings.DistanceGoalTitle : Rez.Strings.CaloriesGoalTitle;
    }

    function step(goal as Number) as Float {
        return goal == DISTANCE ? DISTANCE_STEP : CALORIES_STEP.toFloat();
    }

    function max(goal as Number) as Float {
        return goal == DISTANCE ? DISTANCE_MAX : CALORIES_MAX.toFloat();
    }

    // Saved goal, or the default when missing / not positive
    function get(goal as Number) as Float {
        var value = Application.Properties.getValue(key(goal));
        if (value instanceof Lang.Float || value instanceof Lang.Number || value instanceof Lang.Double) {
            if (value > 0) {
                return value.toFloat();
            }
        }
        return goal == DISTANCE ? DISTANCE_DEFAULT : CALORIES_DEFAULT.toFloat();
    }

    function set(goal as Number, value as Float) as Void {
        // Property types: DistanceGoal is a float, CaloriesGoal a number
        Application.Properties.setValue(key(goal), goal == DISTANCE ? value : value.toNumber());
    }

    // "8.0 km" / "2000 kcal"
    function format(goal as Number, value as Float) as String {
        if (goal == DISTANCE) {
            var statute = System.getDeviceSettings().distanceUnits == System.UNIT_STATUTE;
            return value.format("%.1f") + (statute ? " mi" : " km");
        }
        return value.toNumber().toString() + " kcal";
    }

    // Menu item showing the current goal; the settings delegate opens the picker.
    function menuItem(goal as Number, id as Symbol) as WatchUi.MenuItem {
        return new WatchUi.MenuItem(title(goal), format(goal, get(goal)), id, {});
    }

    function pushPicker(goal as Number, item as WatchUi.MenuItem) as Void {
        WatchUi.pushView(new GoalPicker(goal), new GoalPickerDelegate(goal, item), WatchUi.SLIDE_LEFT);
    }
}

// Scroll picker for one goal: step .. max in steps of the goal's step size
class GoalPicker extends WatchUi.Picker {
    function initialize(goal as Number) {
        var factory = new GoalFactory(goal);
        var title = new WatchUi.Text({
            :text => WatchUi.loadResource(Goals.title(goal)) as String,
            :color => Graphics.COLOR_WHITE,
            :font => Graphics.FONT_SMALL,
            :locX => WatchUi.LAYOUT_HALIGN_CENTER,
            :locY => WatchUi.LAYOUT_VALIGN_BOTTOM,
        });
        Picker.initialize({
            :title => title,
            :pattern => [factory],
            :defaults => [factory.getIndex(Goals.get(goal))],
        });
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        Picker.onUpdate(dc);
    }
}

class GoalFactory extends WatchUi.PickerFactory {
    private var _goal as Number;
    private var _step as Float;

    function initialize(goal as Number) {
        PickerFactory.initialize();
        _goal = goal;
        _step = Goals.step(goal);
    }

    function getSize() as Number {
        return (Goals.max(_goal) / _step).toNumber();
    }

    function getValue(index as Number) as Object? {
        return (index + 1) * _step;
    }

    // Closest picker entry for a value
    function getIndex(value as Float) as Number {
        var index = Math.round(value / _step).toNumber() - 1;
        return index < 0 ? 0 : (index >= getSize() ? getSize() - 1 : index);
    }

    function getDrawable(index as Number, selected as Boolean) as Drawable? {
        return new WatchUi.Text({
            :text => Goals.format(_goal, getValue(index) as Float),
            :color => Graphics.COLOR_WHITE,
            :font => Graphics.FONT_MEDIUM,
            :locX => WatchUi.LAYOUT_HALIGN_CENTER,
            :locY => WatchUi.LAYOUT_VALIGN_CENTER,
        });
    }
}

// Saves the picked goal and updates the menu item's sub-label
class GoalPickerDelegate extends WatchUi.PickerDelegate {
    private var _goal as Number;
    private var _item as WatchUi.MenuItem;

    function initialize(goal as Number, item as WatchUi.MenuItem) {
        PickerDelegate.initialize();
        _goal = goal;
        _item = item;
    }

    function onAccept(values as Array) as Boolean {
        var value = values[0] as Float;
        Goals.set(_goal, value);
        _item.setSubLabel(Goals.format(_goal, value));
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        WatchUi.requestUpdate();
        return true;
    }

    function onCancel() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }
}
