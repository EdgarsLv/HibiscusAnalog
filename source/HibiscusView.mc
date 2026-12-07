import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

// Whether METRIC_* id `metricId` (see HibiscusView's constants) is actually
// available on this device. `ActivityMonitor.Info` fields are not a fixed
// set — e.g. `floorsClimbed` needs a barometric altimeter and is entirely
// absent (not just null) from the compiled API on devices like vivoactive6;
// accessing it directly crashes with "Could not find symbol 'floorsClimbed'".
// Called from both HibiscusView.metricValueText() (render path, falls back to
// "--") and HibiscusSettingsMenu's per-ring picker (filters the choices
// offered) — both must use this same function so they can't drift apart; see
// CLAUDE.md's "API level vs. actual feature support" section.
function isMetricSupported(metricId as Number) as Boolean {
    if (metricId == 1) { // Steps — assumed universal
        return true;
    } else if (metricId == 0) { // Heart Rate
        return Toybox has :SensorHistory && SensorHistory has :getHeartRateHistory;
    } else if (metricId == 3) { // Altitude
        return Toybox has :SensorHistory && SensorHistory has :getElevationHistory;
    } else if (metricId == 8) { // Stress
        return Toybox has :SensorHistory && SensorHistory has :getStressHistory;
    } else if (metricId == 6) { // Notifications
        return System.getDeviceSettings() has :notificationCount;
    } else if (metricId == 9) { // Battery
        return System.getSystemStats() has :battery;
    }

    // ActivityMonitor.Info-backed: 2 Calories, 4 Distance, 5 Floors, 7 Active Minutes
    var info = ActivityMonitor.getInfo();
    if (metricId == 2) {
        return info has :calories;
    } else if (metricId == 4) {
        return info has :distance;
    } else if (metricId == 5) {
        return info has :floorsClimbed;
    } else if (metricId == 7) {
        return info has :activeMinutesDay;
    }

    return false;
}

class HibiscusView extends WatchUi.WatchFace {

    private var _scale as UiScale?;
    private var _valueFont as FontResource?;
    private var _dayOfMonthFont as FontResource?;
    private var _dayOfWeekNames as Array<String>?;
    private var _monthNames as Array<String>?;
    private var _isAwake as Boolean = true;
    // SVG icon bitmaps for the metric rings, indexed by METRIC_* id (one
    // variant per device resolution — see resources-round-*/drawables/).
    private var _metricIcons as Array<BitmapResource>?;

    // Metric ids for the Ring1Metric/Ring2Metric/Ring3Metric properties and
    // HibiscusSettingsMenu.mc's per-ring picker (METRIC_NAMES/METRIC_VALUES
    // there — keep both lists in sync). Index into _metricIcons too.
    private const METRIC_HEART_RATE = 0; // SensorHistory.getHeartRateHistory()
    private const METRIC_STEPS = 1; // ActivityMonitor.Info.steps
    private const METRIC_CALORIES = 2; // ActivityMonitor.Info.calories
    private const METRIC_ALTITUDE = 3; // SensorHistory.getElevationHistory()
    private const METRIC_DISTANCE = 4; // ActivityMonitor.Info.distance (cm -> km/mi)
    private const METRIC_FLOORS = 5; // ActivityMonitor.Info.floorsClimbed
    private const METRIC_NOTIFICATIONS = 6; // System.getDeviceSettings().notificationCount
    private const METRIC_ACTIVE_MINUTES = 7; // ActivityMonitor.Info.activeMinutesDay.total
    private const METRIC_STRESS = 8; // SensorHistory.getStressHistory()
    private const METRIC_BATTERY = 9; // System.getSystemStats().battery (watch battery, not body battery)

    // ---- Colors ----
    private const COLOR_DARK = Graphics.COLOR_BLACK;
    private const COLOR_LIGHT = Graphics.COLOR_WHITE;
    private const COLOR_GRAY_LIGHT = Graphics.COLOR_LT_GRAY; // for gray text on the black half
    // Accent follows the Theme property (0 = red, 1 = orange, 2 = green,
    // 3 = blue), matching the background image swapped in by
    // Background.draw(); updated once per frame in drawAnalogHands() via
    // updateAccentColor().
    private const THEME_COLOR_RED = Graphics.COLOR_RED;
    private const THEME_COLOR_ORANGE = Graphics.COLOR_ORANGE;
    private const THEME_COLOR_GREEN = Graphics.COLOR_GREEN;
    private const THEME_COLOR_BLUE = 0x1370FA;
    private var COLOR_ACCENT as Number = THEME_COLOR_RED;

    // ---- Layout: hour/minute hands ----
    // Hand shape traced from resources/drawables/garmin_lance_clock_hand.svg
    // (pivot at local origin, tip pointing up at y=-120, tail at y=49); all
    // px values below are at the 416px reference resolution (see UiScale).
    private const HAND_TIP_LENGTH = 120.0; // native tip-to-pivot length of the traced points
    private const HOUR_HAND_LENGTH_RATIO = 0.55; // fraction of clockRadius
    private const MINUTE_HAND_LENGTH_RATIO = 0.78; // fraction of clockRadius
    private const MINUTE_HAND_WIDTH_RATIO = 0.8; // relative to the hour hand's width scale

    // ---- Layout: second hand ----
    private const SECOND_HAND_LENGTH_RATIO = 0.85; // fraction of clockRadius
    private const SECOND_HAND_TAIL_LENGTH = 20; // px, behind the pivot
    private const SECOND_HAND_WIDTH = 2; // px

    // ---- Layout: center hub ----
    private const HUB_OUTER_RADIUS = 8; // px, black ring
    private const HUB_INNER_RADIUS = 4; // px, red center

    // ---- Layout: hour ticks ----
    private const TICK_LENGTH = 15; // px
    private const TICK_EDGE_INSET = 8; // px inward from the clock radius
    private const TICK_WIDTH_ACCENT = 5; // px, cardinal hours (12/3/6/9)
    private const TICK_WIDTH_NORMAL = 3; // px, all other hours

    // ---- Layout: metric rings (right side) ----
    // Each metric (heart rate / steps / calories) is one static split ring —
    // a light gray base circle, with the right half colored accent (red) and
    // the left half dark (this side sits on the background artwork's white
    // half) — with the icon bitmap and the metric's value stacked inside it
    // (icon above center, value below).
    private const RING_X_OFFSET = 120; // px, horizontal offset from center
    private const RING_Y_OFFSET = -85; // px, vertical offset from center (heart rate)
    private const RING_2_Y_OFFSET = 0; // px, vertical offset from center (steps)
    private const RING_3_Y_OFFSET = 85; // px, vertical offset from center (calories)
    private const RING_RADIUS = 36; // px
    private const RING_WIDTH = 4; // px, arc thickness
    private const RING_TOP_DEGREES = 90; // math degrees, CCW from 3 o'clock
    private const RING_BOTTOM_GAP_DEGREES = 30; // degrees each side stops short of the bottom (270)
    private const RING_ICON_Y_OFFSET = -14; // px, icon center, relative to the ring's own center
    private const RING_VALUE_Y_OFFSET = -7; // px, value text top, relative to the ring's own center
    // ---- Layout: date ----
    // Three stacked lines: day-of-week, then the day-of-month number (much
    // bigger, accent-colored), then the month. The day-of-month font is a
    // different bitmap asset per device resolution (64/67/72px — see the
    // resources-round-*/fonts/ overrides), so line spacing is computed from
    // each font's actual measured height rather than guessed constants —
    // otherwise the gaps drift unevenly on resolutions using a differently
    // proportioned font file.
    private const DATE_X_OFFSET = -120; // px, horizontal offset from center
    private const DATE_Y_OFFSET = 0; // px, vertical center of the day-of-month line (the anchor the other two are built around)
    private const DATE_LINE_GAP = -10; // px, visual gap between adjacent lines' ink
    private const DATE_DAY_OF_MONTH_X_NUDGE = 0.0; // px, horizontal fine-tune if a font variant centers off by a pixel or two
    private const DATE_DAY_OF_WEEK_FONT = Graphics.FONT_XTINY;
    // Day-of-month uses the custom _dayOfMonthFont (DateDayOfMonthFont), loaded in onLayout().
    private const DATE_MONTH_FONT = Graphics.FONT_XTINY;

    function initialize() {
        WatchFace.initialize();
    }

    // Load your resources here
    function onLayout(dc as Dc) as Void {
        setLayout(Rez.Layouts.WatchFace(dc));
        _scale = new UiScale(dc);
        _valueFont = WatchUi.loadResource(Rez.Fonts.ValueFont) as FontResource;
        _dayOfMonthFont = WatchUi.loadResource(Rez.Fonts.DateDayOfMonthFont) as FontResource;

        // Indexed to match Gregorian.info's FORMAT_SHORT numbering (1-based:
        // day_of_week 1=Sunday..7=Saturday, month 1=January..12=December).
        // Translated ourselves instead of trusting Gregorian.info's own
        // FORMAT_MEDIUM text — some locales (e.g. Chinese) return garbled
        // strings from that API on-device even though the same resource
        // string ids render fine everywhere else in the app.
        _dayOfWeekNames = [
            Application.loadResource(Rez.Strings.DOW1) as String,
            Application.loadResource(Rez.Strings.DOW2) as String,
            Application.loadResource(Rez.Strings.DOW3) as String,
            Application.loadResource(Rez.Strings.DOW4) as String,
            Application.loadResource(Rez.Strings.DOW5) as String,
            Application.loadResource(Rez.Strings.DOW6) as String,
            Application.loadResource(Rez.Strings.DOW7) as String,
        ];
        _monthNames = [
            Application.loadResource(Rez.Strings.MON1) as String,
            Application.loadResource(Rez.Strings.MON2) as String,
            Application.loadResource(Rez.Strings.MON3) as String,
            Application.loadResource(Rez.Strings.MON4) as String,
            Application.loadResource(Rez.Strings.MON5) as String,
            Application.loadResource(Rez.Strings.MON6) as String,
            Application.loadResource(Rez.Strings.MON7) as String,
            Application.loadResource(Rez.Strings.MON8) as String,
            Application.loadResource(Rez.Strings.MON9) as String,
            Application.loadResource(Rez.Strings.MON10) as String,
            Application.loadResource(Rez.Strings.MON11) as String,
            Application.loadResource(Rez.Strings.MON12) as String,
        ];

        // Indexed by METRIC_* id — keep this order in sync with the constants above.
        _metricIcons = [
            WatchUi.loadResource(Rez.Drawables.IconHeart) as BitmapResource,
            WatchUi.loadResource(Rez.Drawables.IconSteps) as BitmapResource,
            WatchUi.loadResource(Rez.Drawables.IconCalories) as BitmapResource,
            WatchUi.loadResource(Rez.Drawables.IconAltitude) as BitmapResource,
            WatchUi.loadResource(Rez.Drawables.IconDistance) as BitmapResource,
            WatchUi.loadResource(Rez.Drawables.IconFloors) as BitmapResource,
            WatchUi.loadResource(Rez.Drawables.IconNotifications) as BitmapResource,
            WatchUi.loadResource(Rez.Drawables.IconActiveMinutes) as BitmapResource,
            WatchUi.loadResource(Rez.Drawables.IconStress) as BitmapResource,
            WatchUi.loadResource(Rez.Drawables.IconBattery) as BitmapResource,
        ];
    }

    // Called when this View is brought to the foreground. Restore
    // the state of this View and prepare it to be shown. This includes
    // loading resources into memory.
    function onShow() as Void {
    }

    // Update the view
    function onUpdate(dc as Dc) as Void {
        // Touch areas are re-registered by each element as it is drawn (none
        // in always-on mode), so they always match the current layout.
        Touch.clear();

        if (!_isAwake) {
            drawAlwaysOn(dc);
            return;
        }

        // Call the parent onUpdate function to redraw the layout (background)
        View.onUpdate(dc);

        drawAnalogHands(dc);
    }

    private const HAND_OUTER_POINTS = [
        [0, -120], [6, -112], [9, -101], [9.5, -88], [8.5, -70], [7, -48], [5, -25], [3, -5],
        [5, 12], [8, 25], [9, 34], [6, 42], [0, 49], [-6, 42], [-9, 34], [-8, 25],
        [-5, 12], [-3, -5], [-5, -25], [-7, -48], [-8.5, -70], [-9.5, -88], [-9, -101], [-6, -112],
    ] as Array<Array<Numeric> >;

    private const HAND_WHITE_POINTS = [
        [0, -117], [5, -110], [7.5, -100], [8, -88], [7, -70], [5.8, -48], [4, -25], [2, -5],
        [4, 12], [6.5, 25], [7.5, 33], [5, 40], [0, 46], [-5, 40], [-7.5, 33], [-6.5, 25],
        [-4, 12], [-2, -5], [-4, -25], [-5.8, -48], [-7, -70], [-8, -88], [-7.5, -100], [-5, -110],
    ] as Array<Array<Numeric> >;

    private const HAND_CORE_POINTS = [
        [0, -114], [4, -108], [6, -99], [6.5, -88], [5.7, -70], [4.5, -48], [3, -25], [1, -5],
        [3, 12], [5, 25], [6, 32], [4, 38], [0, 43], [-4, 38], [-6, 32], [-5, 25],
        [-3, 12], [-1, -5], [-3, -25], [-4.5, -48], [-5.7, -70], [-6.5, -88], [-6, -99], [-4, -108],
    ] as Array<Array<Numeric> >;

    private function updateAccentColor() as Void {
        var theme = Application.Properties.getValue("Theme") as Number;
        if (theme == 1) {
            COLOR_ACCENT = THEME_COLOR_ORANGE;
        } else if (theme == 2) {
            COLOR_ACCENT = THEME_COLOR_GREEN;
        } else if (theme == 3) {
            COLOR_ACCENT = THEME_COLOR_BLUE;
        } else {
            COLOR_ACCENT = THEME_COLOR_RED;
        }
    }

    private function drawAnalogHands(dc as Dc) as Void {
        updateAccentColor();

        var clockTime = System.getClockTime();
        var hours = clockTime.hour % 12;
        var minutes = clockTime.min;
        var seconds = clockTime.sec;

        var centerX = dc.getWidth() / 2;
        var centerY = dc.getHeight() / 2;
        var clockRadius = centerX < centerY ? centerX : centerY;
        var scale = _scale as UiScale;

        drawHourTicks(dc, centerX, centerY, clockRadius, scale, false);

        if (Application.Properties.getValue("ShowDate")) {
            drawDate(dc, centerX, centerY, scale);
        }

        if (Application.Properties.getValue("ShowMetrics")) {
            var ring1Metric = Application.Properties.getValue("Ring1Metric") as Number;
            var ring2Metric = Application.Properties.getValue("Ring2Metric") as Number;
            var ring3Metric = Application.Properties.getValue("Ring3Metric") as Number;

            drawMetricRing(dc, centerX, centerY, scale, RING_Y_OFFSET, ring1Metric);
            drawMetricRing(dc, centerX, centerY, scale, RING_2_Y_OFFSET, ring2Metric);
            drawMetricRing(dc, centerX, centerY, scale, RING_3_Y_OFFSET, ring3Metric);
        }

        var hourAngle = (hours + minutes / 60.0) * (2 * Math.PI / 12);
        var minuteAngle = minutes * (2 * Math.PI / 60);
        var secondAngle = seconds * (2 * Math.PI / 60);

        var hourLengthScale = (clockRadius * HOUR_HAND_LENGTH_RATIO) / HAND_TIP_LENGTH;
        var minuteLengthScale = (clockRadius * MINUTE_HAND_LENGTH_RATIO) / HAND_TIP_LENGTH;

        drawHand(dc, centerX, centerY, hourAngle, hourLengthScale, hourLengthScale);
        drawHand(dc, centerX, centerY, minuteAngle, minuteLengthScale, hourLengthScale * MINUTE_HAND_WIDTH_RATIO);

        if (Application.Properties.getValue("ShowSeconds")) {
            var secondLength = clockRadius * SECOND_HAND_LENGTH_RATIO;
            var secondTail = scale.x(SECOND_HAND_TAIL_LENGTH);
            dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(scale.x(SECOND_HAND_WIDTH).toNumber());
            dc.drawLine(
                centerX - secondTail * Math.sin(secondAngle),
                centerY + secondTail * Math.cos(secondAngle),
                centerX + secondLength * Math.sin(secondAngle),
                centerY - secondLength * Math.cos(secondAngle)
            );
        }

        dc.setColor(COLOR_DARK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, scale.x(HUB_OUTER_RADIUS));

        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, scale.x(HUB_INNER_RADIUS));
    }

    // Short hour marks around the rim: red at the cardinal hours (12/3/6/9),
    // otherwise black on the white half (1/2/4/5) and white on the black half
    // (7/8/10/11), matching the background artwork's split coloring. In
    // always-on mode there's no artwork behind them, so the non-cardinal
    // marks all go light gray instead.
    private function drawHourTicks(dc as Dc, centerX as Number, centerY as Number, clockRadius as Number, scale as UiScale, alwaysOn as Boolean) as Void {
        var tickLength = scale.x(TICK_LENGTH);
        var outerRadius = clockRadius - scale.x(TICK_EDGE_INSET);
        var innerRadius = outerRadius - tickLength;

        for (var hour = 1; hour <= 12; hour++) {
            var color;
            var penWidth;

            if (hour == 12 || hour == 3 || hour == 6 || hour == 9) {
                color = COLOR_ACCENT;
                penWidth = scale.x(TICK_WIDTH_ACCENT).toNumber();
            } else if (alwaysOn) {
                color = COLOR_GRAY_LIGHT;
                penWidth = scale.x(TICK_WIDTH_NORMAL).toNumber();
            } else if (hour == 1 || hour == 2 || hour == 4 || hour == 5) {
                color = COLOR_DARK;
                penWidth = scale.x(TICK_WIDTH_NORMAL).toNumber();
            } else {
                color = COLOR_LIGHT;
                penWidth = scale.x(TICK_WIDTH_NORMAL).toNumber();
            }

            var angle = hour * (2 * Math.PI / 12);
            var sinA = Math.sin(angle);
            var cosA = Math.cos(angle);

            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(penWidth);
            dc.drawLine(
                centerX + innerRadius * sinA,
                centerY - innerRadius * cosA,
                centerX + outerRadius * sinA,
                centerY - outerRadius * cosA
            );
        }
    }

    // One metric: static split-ring (light gray base circle, red on the right
    // half, dark on the left half, both top to almost-bottom) with the
    // metric's icon and value stacked inside it (icon above center, value in
    // xtiny font below). `metricId` selects both the data source and icon —
    // see the METRIC_* constants.
    private function drawMetricRing(dc as Dc, centerX as Number, centerY as Number, scale as UiScale, yOffset as Number, metricId as Number) as Void {
        var ringX = centerX + scale.x(RING_X_OFFSET);
        var ringY = centerY + scale.y(yOffset);
        var radius = scale.x(RING_RADIUS);
        var bottom = RING_TOP_DEGREES + 180;
        var rightEnd = bottom + RING_BOTTOM_GAP_DEGREES;
        var leftEnd = bottom - RING_BOTTOM_GAP_DEGREES;

        dc.setPenWidth(scale.x(RING_WIDTH).toNumber());

        dc.setColor(COLOR_GRAY_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(ringX, ringY, radius, Graphics.ARC_CLOCKWISE, 0, 360);

        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(ringX, ringY, radius, Graphics.ARC_CLOCKWISE, RING_TOP_DEGREES, rightEnd);

        dc.setColor(COLOR_DARK, Graphics.COLOR_TRANSPARENT);
        dc.drawArc(ringX, ringY, radius, Graphics.ARC_CLOCKWISE, leftEnd, RING_TOP_DEGREES);

        var icons = _metricIcons as Array<BitmapResource>;
        var iconBitmap = (metricId >= 0 && metricId < icons.size()) ? icons[metricId] : icons[METRIC_HEART_RATE];
        var iconColor = isMetricSupported(metricId) ? COLOR_DARK : COLOR_GRAY_LIGHT;

        var iconCenterY = ringY + scale.y(RING_ICON_Y_OFFSET);
        dc.drawBitmap2(
            ringX - iconBitmap.getWidth() / 2,
            iconCenterY - iconBitmap.getHeight() / 2,
            iconBitmap,
            { :tintColor => iconColor }
        );

        dc.setColor(iconColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(ringX, ringY + scale.y(RING_VALUE_Y_OFFSET), _valueFont as FontResource, metricValueText(metricId), Graphics.TEXT_JUSTIFY_CENTER);

        // Touch-and-hold opens Garmin's own screen for this metric
        Touch.addAround(ringX, ringY, radius, radius, Touch.metricType(metricId));
    }

    // Formats the current value for a METRIC_* id as display text, or "--"
    // when the data source has nothing available yet.
    private function metricValueText(metricId as Number) as String {
        if (!isMetricSupported(metricId)) {
            return "--";
        }

        if (metricId == METRIC_HEART_RATE) {
            var heartRate = currentHeartRate();
            return heartRate != null ? heartRate.format("%d") : "--";
        } else if (metricId == METRIC_STEPS) {
            var steps = ActivityMonitor.getInfo().steps;
            return steps != null ? steps.format("%d") : "--";
        } else if (metricId == METRIC_CALORIES) {
            var calories = ActivityMonitor.getInfo().calories;
            return calories != null ? calories.format("%d") : "--";
        } else if (metricId == METRIC_ALTITUDE) {
            return altitudeText();
        } else if (metricId == METRIC_DISTANCE) {
            return distanceText();
        } else if (metricId == METRIC_FLOORS) {
            var floors = ActivityMonitor.getInfo().floorsClimbed;
            return floors != null ? floors.format("%d") : "--";
        } else if (metricId == METRIC_NOTIFICATIONS) {
            var count = System.getDeviceSettings().notificationCount;
            return count != null ? count.format("%d") : "--";
        } else if (metricId == METRIC_ACTIVE_MINUTES) {
            var activeMinutes = ActivityMonitor.getInfo().activeMinutesDay;
            return activeMinutes != null ? activeMinutes.total.format("%d") : "--";
        } else if (metricId == METRIC_STRESS) {
            return stressText();
        } else if (metricId == METRIC_BATTERY) {
            return System.getSystemStats().battery.format("%d") + "%";
        }

        return "--";
    }

    // Latest elevation sample, converted to feet if the device is set to
    // statute units (elevation is reported in meters).
    private function altitudeText() as String {
        if (!(Toybox has :SensorHistory) || !(SensorHistory has :getElevationHistory)) {
            return "--";
        }

        var sample = SensorHistory.getElevationHistory({ :period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST }).next();
        if (sample == null || sample.data == null) {
            return "--";
        }

        var meters = sample.data;
        var isStatute = System.getDeviceSettings().elevationUnits == System.UNIT_STATUTE;
        return isStatute ? (meters * 3.28084).format("%d") : meters.format("%d");
    }

    // Today's distance (ActivityMonitor.Info.distance is centimeters),
    // converted to miles if the device is set to statute units.
    private function distanceText() as String {
        var distanceCm = ActivityMonitor.getInfo().distance;
        if (distanceCm == null) {
            return "--";
        }

        var isStatute = System.getDeviceSettings().distanceUnits == System.UNIT_STATUTE;
        return isStatute ? (distanceCm / 160934.4).format("%.1f") : (distanceCm / 100000.0).format("%.1f");
    }

    // Latest stress score sample (0-100), or null if unavailable.
    private function stressText() as String {
        if (!(Toybox has :SensorHistory) || !(SensorHistory has :getStressHistory)) {
            return "--";
        }

        var sample = SensorHistory.getStressHistory({ :period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST }).next();
        return (sample != null && sample.data != null) ? sample.data.format("%d") : "--";
    }

    // Three-line date: day-of-week, then the day-of-month number (much
    // bigger, accent-colored), then the month. All three are vertically
    // centered around their own Y (not top-anchored), and the day-of-week /
    // month centers are derived from the day-of-month's center plus each
    // font's own measured height, so the gaps stay visually even no matter
    // which day-of-month font file is active for the device's resolution.
    private function drawDate(dc as Dc, centerX as Number, centerY as Number, scale as UiScale) as Void {
        // FORMAT_SHORT gives numeric day_of_week (1=Sun..7=Sat) and month
        // (1=Jan..12=Dec) — used purely as an index into our own translated
        // DOW*/MON* strings rather than Gregorian.info's own localized text
        // (which renders garbled on-device for some locales, e.g. Chinese).
        var info = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var dayOfWeekNames = _dayOfWeekNames as Array<String>;
        var monthNames = _monthNames as Array<String>;
        var dayOfWeekText = dayOfWeekNames[info.day_of_week - 1].toUpper();
        var dayOfMonthText = info.day.toString();
        var monthLine = monthNames[info.month - 1].toUpper();
        var dayOfMonthFont = _dayOfMonthFont as FontResource;

        var dateX = centerX + scale.x(DATE_X_OFFSET);
        var dayOfMonthY = centerY + scale.y(DATE_Y_OFFSET);
        var gap = scale.y(DATE_LINE_GAP);

        var dayOfMonthHalfHeight = dc.getFontHeight(dayOfMonthFont) / 2.0;
        var dayOfWeekY = dayOfMonthY - dayOfMonthHalfHeight - gap - dc.getFontHeight(DATE_DAY_OF_WEEK_FONT) / 2.0;
        var monthY = dayOfMonthY + dayOfMonthHalfHeight + gap + dc.getFontHeight(DATE_MONTH_FONT) / 2.0;

        var centerV = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(COLOR_GRAY_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dateX, dayOfWeekY + scale.y(6), DATE_DAY_OF_WEEK_FONT, dayOfWeekText, centerV);

        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dateX + DATE_DAY_OF_MONTH_X_NUDGE, dayOfMonthY, dayOfMonthFont, dayOfMonthText, centerV);

        dc.setColor(COLOR_GRAY_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dateX, monthY, DATE_MONTH_FONT, monthLine, centerV);

        // Touch-and-hold on the whole date block opens the calendar
        var dateWidth = dc.getTextWidthInPixels(dayOfWeekText, DATE_DAY_OF_WEEK_FONT);
        var dayOfMonthWidth = dc.getTextWidthInPixels(dayOfMonthText, dayOfMonthFont);
        var monthWidth = dc.getTextWidthInPixels(monthLine, DATE_MONTH_FONT);
        if (dayOfMonthWidth > dateWidth) { dateWidth = dayOfMonthWidth; }
        if (monthWidth > dateWidth) { dateWidth = monthWidth; }
        Touch.add(
            dateX - dateWidth / 2.0,
            dayOfWeekY + scale.y(6) - dc.getFontHeight(DATE_DAY_OF_WEEK_FONT) / 2.0,
            dateX + dateWidth / 2.0,
            monthY + dc.getFontHeight(DATE_MONTH_FONT) / 2.0,
            Complications.COMPLICATION_TYPE_CALENDAR_EVENTS
        );
    }

    // Latest heart rate sample, or null if the device/sim has none available.
    private function currentHeartRate() as Number? {
        if (!(Toybox has :SensorHistory) || !(SensorHistory has :getHeartRateHistory)) {
            return null;
        }

        var sample = SensorHistory.getHeartRateHistory({ :period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST }).next();
        return sample != null ? sample.data : null;
    }

    // Draws the traced hand shape (black outer rim, white ring, black core)
    // rotated to `angle`, scaled lengthwise by `lengthScale` and crosswise by
    // `widthScale` (kept independent so a longer hand isn't also wider).
    private function drawHand(dc as Dc, centerX as Number, centerY as Number, angle as Float, lengthScale as Float, widthScale as Float) as Void {
        dc.setColor(COLOR_DARK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(transformPoints(HAND_OUTER_POINTS, centerX, centerY, angle, lengthScale, widthScale));

        dc.setColor(COLOR_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(transformPoints(HAND_WHITE_POINTS, centerX, centerY, angle, lengthScale, widthScale));

        dc.setColor(COLOR_DARK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(transformPoints(HAND_CORE_POINTS, centerX, centerY, angle, lengthScale, widthScale));
    }

    private function transformPoints(localPoints as Array<Array<Numeric> >, centerX as Number, centerY as Number, angle as Float, lengthScale as Float, widthScale as Float) as Array {
        var cosA = Math.cos(angle);
        var sinA = Math.sin(angle);

        var points = new [localPoints.size()];
        for (var i = 0; i < localPoints.size(); i++) {
            var lx = localPoints[i][0] * widthScale;
            var ly = localPoints[i][1] * lengthScale;
            points[i] = [
                centerX + lx * cosA - ly * sinA,
                centerY + lx * sinA + ly * cosA,
            ];
        }

        return points;
    }

    // Called when this View is removed from the screen. Save the
    // state of this View here. This includes freeing resources from
    // memory.
    function onHide() as Void {
    }

    // The user has just looked at their watch. Timers and animations may be started here.
    function onExitSleep() as Void {
        _isAwake = true;
        WatchUi.requestUpdate();
    }

    // Terminate any active timers and prepare for slow updates.
    function onEnterSleep() as Void {
        _isAwake = false;
        WatchUi.requestUpdate();
    }

    // Small (dx, dy) offsets, all within Garmin's suggested +/-4px burn-in
    // range, cycled by minute so the always-on frame's lit pixels don't sit
    // in the exact same spot for hours at a time.
    private const AOD_PIXEL_SHIFTS = [
        [0, 0], [3, 1], [-2, 3], [-4, 0], [-1, -3], [2, -2],
    ];

    // Always-on (AMOLED sleep) frame, drawn from onUpdate() while !_isAwake.
    // Garmin caps always-on at ~10% lit pixels, so no background photo, rings,
    // date or seconds: hour marks plus the real hand shapes as thin
    // accent-colored outlines (filled hands would light too much). Everything
    // shifts a few pixels each minute against burn-in.
    private function drawAlwaysOn(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        updateAccentColor();
        COLOR_ACCENT = dimColor(COLOR_ACCENT, AOD_DIM_FACTOR);

        var clockTime = System.getClockTime();
        var hours = clockTime.hour % 12;
        var minutes = clockTime.min;

        var shift = AOD_PIXEL_SHIFTS[minutes % AOD_PIXEL_SHIFTS.size()];
        var centerX = dc.getWidth() / 2 + shift[0];
        var centerY = dc.getHeight() / 2 + shift[1];
        var clockRadius = (dc.getWidth() < dc.getHeight() ? dc.getWidth() : dc.getHeight()) / 2;
        var scale = _scale as UiScale;

        drawHourTicks(dc, centerX, centerY, clockRadius, scale, true);

        var hourAngle = (hours + minutes / 60.0) * (2 * Math.PI / 12);
        var minuteAngle = minutes * (2 * Math.PI / 60);
        var hourLengthScale = (clockRadius * HOUR_HAND_LENGTH_RATIO) / HAND_TIP_LENGTH;
        var minuteLengthScale = (clockRadius * MINUTE_HAND_LENGTH_RATIO) / HAND_TIP_LENGTH;

        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        drawHandOutline(dc, centerX, centerY, hourAngle, hourLengthScale, hourLengthScale);
        drawHandOutline(dc, centerX, centerY, minuteAngle, minuteLengthScale, hourLengthScale * MINUTE_HAND_WIDTH_RATIO);

        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, scale.x(HUB_INNER_RADIUS + 1));
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(centerX, centerY, scale.x(HUB_INNER_RADIUS - 1));
    }

    private const AOD_DIM_FACTOR = 0.7; // always-on accent brightness, fraction of the normal theme color

    private function dimColor(color as Number, factor as Float) as Number {
        var r = (((color >> 16) & 0xFF) * factor).toNumber();
        var g = (((color >> 8) & 0xFF) * factor).toNumber();
        var b = ((color & 0xFF) * factor).toNumber();
        return (r << 16) | (g << 8) | b;
    }

    // Dc has no drawPolygon, so trace the hand's outer contour edge by edge.
    private function drawHandOutline(dc as Dc, centerX as Number, centerY as Number, angle as Float, lengthScale as Float, widthScale as Float) as Void {
        var points = transformPoints(HAND_OUTER_POINTS, centerX, centerY, angle, lengthScale, widthScale);
        var count = points.size();
        for (var i = 0; i < count; i++) {
            var from = points[i] as Array<Numeric>;
            var to = points[(i + 1) % count] as Array<Numeric>;
            dc.drawLine(from[0], from[1], to[0], to[1]);
        }
    }

}
