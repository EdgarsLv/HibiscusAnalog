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
// Called from both HibiscusView.metricReading() (render path, falls back to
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
    private var _style as Number = -1;
    private var _hand as BitmapResource?;
    private var _needleShadow as BitmapResource?;
    private var _handShadow as BitmapResource?;
    private var _well as BitmapResource?;
    private var _cap as BitmapResource?;
    // Only one full-screen overlay is needed at a time.
    private var _overlay as BitmapResource?;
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
    private var COLOR_ACCENT as Number = Graphics.COLOR_RED;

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
    private const HUB_INNER_RADIUS = 4;

    // ---- Layout: hour ticks ----
    private const TICK_LENGTH = 15; // px
    private const TICK_EDGE_INSET = 8; // px inward from the clock radius
    private const TICK_WIDTH_ACCENT = 5; // px, cardinal hours (12/3/6/9)
    private const TICK_WIDTH_NORMAL = 3; // px, all other hours

    // ---- Layout: metric rings (right side) ----
    private const RING_X_OFFSET = 114; // px, horizontal offset from center
    private const RING_Y_OFFSET = -85; // px, upper ring
    private const RING_2_Y_OFFSET = 0; // px, middle ring
    private const RING_3_Y_OFFSET = 85; // px, lower ring
    private const RING_RADIUS = 36; // px
    private const RING_WIDTH = 4; // px, arc thickness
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
        _needleShadow = WatchUi.loadResource(Rez.Drawables.NeedleShadow) as BitmapResource;
        _well = WatchUi.loadResource(Rez.Drawables.MetricWell) as BitmapResource;
        _cap = WatchUi.loadResource(Rez.Drawables.CenterCap) as BitmapResource;
        _overlay = null;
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

        if (_overlay == null) {
            var id = _isAwake ? Rez.Drawables.DialDetails : Rez.Drawables.FlowerOutline;
            _overlay = WatchUi.loadResource(id) as BitmapResource;
        }
        var time = System.getClockTime();
        var centerX = dc.getWidth() / 2;
        var centerY = dc.getHeight() / 2;
        var radius = centerX < centerY ? centerX : centerY;
        var scale = _scale as UiScale;
        COLOR_ACCENT = dialAccent();
        loadHands(handStyle());

        if (_isAwake) {
            View.onUpdate(dc);
            dc.drawBitmap(0, 0, _overlay as BitmapResource);
        } else {
            // Shift the whole composition every minute, including the hub.
            var shift = AOD_PIXEL_SHIFTS[time.min % AOD_PIXEL_SHIFTS.size()];
            centerX += shift[0];
            centerY += shift[1];
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            dc.drawBitmap2(shift[0], shift[1], _overlay as BitmapResource,
                { :tintColor => dimColor(themeColors()[0], 0.55) });
        }

        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        drawHourTicks(dc, centerX, centerY, radius, scale, !_isAwake);
        if (_isAwake && !Application.Properties.getValue("Minimalist")) {
            drawFields(dc, centerX, centerY, scale);
        }
        drawAnalogHands(dc, centerX, centerY, radius, time);
        if (dc has :setAntiAlias) { dc.setAntiAlias(false); }
    }

    private function handStyle() as Number {
        var style = Application.Properties.getValue("HandStyle");
        return (style == 1 || style == 2) ? style as Number : 0;
    }

    private function loadHands(style as Number) as Void {
        if (style == _style) { return; }
        var face = Rez.Drawables.ClassicHand;
        var shadow = Rez.Drawables.ClassicShadow;
        if (style == 1) {
            face = Rez.Drawables.SkeletonHand;
            shadow = Rez.Drawables.SkeletonShadow;
        } else if (style == 2) {
            face = Rez.Drawables.ModernHand;
            shadow = Rez.Drawables.ModernShadow;
        }
        _hand = WatchUi.loadResource(face) as BitmapResource;
        _handShadow = WatchUi.loadResource(shadow) as BitmapResource;
        _style = style;
    }

    private function drawHand(dc as Dc, cx as Number, cy as Number, angle as Float,
                              lengthScale as Float, widthScale as Float) as Void {
        // tools/DialArt.cs draws at 2x with a pivot at (36, 256).
        var transform = new Graphics.AffineTransform();
        transform.rotate(angle);
        transform.scale(widthScale / 2.0, lengthScale / 2.0);
        transform.translate(-36.0, -256.0);
        var options = { :transform => transform, :filterMode => Graphics.FILTER_MODE_BILINEAR };
        var scale = _scale as UiScale;
        if (_isAwake) {
            dc.drawBitmap2(cx + scale.x(2), cy + scale.y(3), _handShadow as BitmapResource, options);
        }
        dc.drawBitmap2(cx, cy, _hand as BitmapResource, options);

        // A short enamel insert leaves the skeleton opening clear.
        var start = _style == 1 ? 103 : (_style == 2 ? 18 : 70);
        var end = _style == 1 ? 109 : (_style == 2 ? 79 : 99);
        var dx = lengthScale * Math.sin(angle);
        var dy = -lengthScale * Math.cos(angle);
        dc.setPenWidth(Math.round(widthScale * (_style == 2 ? 3 : 2)).toNumber());
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx + start * dx, cy + start * dy, cx + end * dx, cy + end * dy);
    }

    private function drawFields(dc as Dc, centerX as Number, centerY as Number, scale as UiScale) as Void {
        if (Application.Properties.getValue("ShowDate")) {
            drawDate(dc, centerX, centerY, scale);
        }

        if (Application.Properties.getValue("ShowMetrics")) {
            var info = ActivityMonitor.getInfo();
            var ring1Metric = Application.Properties.getValue("Ring1Metric") as Number;
            var ring2Metric = Application.Properties.getValue("Ring2Metric") as Number;
            var ring3Metric = Application.Properties.getValue("Ring3Metric") as Number;

            drawMetricRing(dc, centerX, centerY, scale, RING_Y_OFFSET, ring1Metric, info);
            drawMetricRing(dc, centerX, centerY, scale, RING_2_Y_OFFSET, ring2Metric, info);
            drawMetricRing(dc, centerX, centerY, scale, RING_3_Y_OFFSET, ring3Metric, info);
        }
    }

    private function drawAnalogHands(dc as Dc, centerX as Number, centerY as Number,
                                     clockRadius as Number, clockTime as System.ClockTime) as Void {
        var scale = _scale as UiScale;
        var hours = clockTime.hour % 12;
        var minutes = clockTime.min;
        var hourAngle = (hours + minutes / 60.0) * (2 * Math.PI / 12);
        var minuteAngle = minutes * (2 * Math.PI / 60);

        var hourLengthScale = (clockRadius * HOUR_HAND_LENGTH_RATIO) / HAND_TIP_LENGTH;
        var minuteLengthScale = (clockRadius * MINUTE_HAND_LENGTH_RATIO) / HAND_TIP_LENGTH;

        drawHand(dc, centerX, centerY, hourAngle, hourLengthScale, hourLengthScale);
        drawHand(dc, centerX, centerY, minuteAngle, minuteLengthScale, hourLengthScale * MINUTE_HAND_WIDTH_RATIO);

        if (_isAwake && Application.Properties.getValue("ShowSeconds")) {
            var secondAngle = clockTime.sec * (2 * Math.PI / 60);
            var secondLength = clockRadius * SECOND_HAND_LENGTH_RATIO;
            var secondTail = scale.x(SECOND_HAND_TAIL_LENGTH);
            var shadow = new Graphics.AffineTransform();
            shadow.rotate(secondAngle);
            shadow.scale(scale.scaleX, scale.scaleY);
            shadow.translate(-6.0, -180.0);
            dc.drawBitmap2(centerX + scale.x(2), centerY + scale.y(3), _needleShadow as BitmapResource,
                { :transform => shadow, :filterMode => Graphics.FILTER_MODE_BILINEAR });
            dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(Math.round(scale.x(SECOND_HAND_WIDTH)).toNumber());
            dc.drawLine(
                centerX - secondTail * Math.sin(secondAngle),
                centerY + secondTail * Math.cos(secondAngle),
                centerX + secondLength * Math.sin(secondAngle),
                centerY - secondLength * Math.cos(secondAngle)
            );
        }

        var cap = _cap as BitmapResource;
        dc.drawBitmap(centerX - cap.getWidth() / 2, centerY - cap.getHeight() / 2, cap);
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, scale.x(HUB_INNER_RADIUS));
        dc.setPenWidth(1);

        // Darken the actual hand artwork and hour markers together for AMOLED.
        if (!_isAwake && dc has :setFill && Graphics has :createColor) {
            dc.setFill(Graphics.createColor(86, 0, 0, 0));
            dc.fillRectangle(0, 0, dc.getWidth(), dc.getHeight());
        }
    }

    // The full dial already contains the metal markers. Inlay only the four
    // cardinal markers, and draw a sparse set of strokes in always-on mode.
    private function drawHourTicks(dc as Dc, centerX as Number, centerY as Number, clockRadius as Number, scale as UiScale, alwaysOn as Boolean) as Void {
        var outerRadius = clockRadius - scale.x(alwaysOn ? TICK_EDGE_INSET : 9);
        var innerRadius = outerRadius - scale.x(alwaysOn ? TICK_LENGTH : 14);
        for (var hour = 1; hour <= 12; hour++) {
            var cardinal = hour % 3 == 0;
            if (!alwaysOn && !cardinal) { continue; }
            var color = cardinal ? COLOR_ACCENT : COLOR_GRAY_LIGHT;
            var penWidth = scale.x(cardinal ? TICK_WIDTH_ACCENT : TICK_WIDTH_NORMAL).toNumber();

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

    // A recessed track carries the colored portion clockwise from twelve.
    // With no reference scale, a small index marks the top of the well.
    private function drawMetricRing(dc as Dc, centerX as Number, centerY as Number, scale as UiScale,
                                    yOffset as Number, metricId as Number, info as ActivityMonitor.Info) as Void {
        var ringX = centerX + Math.round(scale.x(RING_X_OFFSET)).toNumber();
        var ringY = centerY + Math.round(scale.y(yOffset)).toNumber();
        var radius = scale.x(RING_RADIUS);
        var well = _well as BitmapResource;
        dc.drawBitmap(ringX - well.getWidth() / 2, ringY - well.getHeight() / 2, well);

        var reading = metricReading(metricId, info);
        var progress = reading[1];
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        if (progress != null && progress > 0) {
            dc.setPenWidth(Math.round(scale.x(RING_WIDTH)).toNumber());
            if (progress >= 1.0) {
                dc.drawCircle(ringX, ringY, radius);
            } else {
                dc.drawArc(ringX, ringY, radius, Graphics.ARC_CLOCKWISE, 90, 90 - progress * 360);
            }
        } else if (progress == null && !reading[0].equals("--")) {
            dc.fillCircle(ringX, ringY - radius, scale.x(2));
        }

        var icons = _metricIcons as Array<BitmapResource>;
        var icon = (metricId >= 0 && metricId < icons.size()) ? icons[metricId] : icons[METRIC_HEART_RATE];
        var ink = reading[0].equals("--") ? 0x666B71 : 0x11151A;
        dc.drawBitmap2(ringX - icon.getWidth() / 2,
            ringY + scale.y(RING_ICON_Y_OFFSET) - icon.getHeight() / 2,
            icon, { :tintColor => ink });

        dc.setColor(ink, Graphics.COLOR_TRANSPARENT);
        var font = _valueFont as FontResource;
        var valueY = ringY + scale.y(RING_VALUE_Y_OFFSET);
        if (dc.getTextWidthInPixels(reading[0], font) > scale.x(51)) {
            valueY -= scale.y(3);
        }
        dc.drawText(ringX, valueY, font, reading[0], Graphics.TEXT_JUSTIFY_CENTER);
        Touch.addAround(ringX, ringY, radius, radius, Touch.metricType(metricId));
    }

    private function fraction(value as Numeric?, goal as Numeric?) as Float? {
        if (value == null || goal == null || goal <= 0 || value < 0) { return null; }
        return value >= goal ? 1.0 : value.toFloat() / goal;
    }

    // The displayed text and progress always come from the same sample.
    private function metricReading(id as Number, info as ActivityMonitor.Info) as [String, Float?] {
        if (!isMetricSupported(id)) { return ["--", null]; }
        var value = null as Numeric?;
        var goal = null as Numeric?;
        if (id == METRIC_HEART_RATE) {
            value = currentHeartRate();
        } else if (id == METRIC_STEPS) {
            value = info.steps;
            if (info has :stepGoal) { goal = info.stepGoal; }
        } else if (id == METRIC_CALORIES) {
            value = info.calories;
            goal = Application.Properties.getValue("CalorieScale") as Number;
        } else if (id == METRIC_ALTITUDE) {
            return [altitudeText(), null];
        } else if (id == METRIC_DISTANCE) {
            return [distanceText(info.distance), null];
        } else if (id == METRIC_FLOORS) {
            value = info.floorsClimbed;
            if (info has :floorsClimbedGoal) { goal = info.floorsClimbedGoal; }
        } else if (id == METRIC_NOTIFICATIONS) {
            value = System.getDeviceSettings().notificationCount;
        } else if (id == METRIC_ACTIVE_MINUTES) {
            var active = info.activeMinutesDay;
            if (active != null) { value = active.total; }
            // Today's reading against one day's share of the weekly goal.
            if (info has :activeMinutesWeekGoal && info.activeMinutesWeekGoal != null) {
                goal = info.activeMinutesWeekGoal / 7.0;
            }
        } else if (id == METRIC_STRESS) {
            var sample = SensorHistory.getStressHistory({ :period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST }).next();
            if (sample != null && sample.data != null && sample.data >= 0) { value = sample.data; }
            goal = 100;
        } else if (id == METRIC_BATTERY) {
            value = System.getSystemStats().battery;
            goal = 100;
        }
        if (value == null) { return ["--", null]; }
        var text = value.format("%d");
        if (id == METRIC_BATTERY) { text += "%"; }
        return [text, fraction(value, goal)];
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
    private function distanceText(distanceCm as Numeric?) as String {
        if (distanceCm == null) {
            return "--";
        }

        var isStatute = System.getDeviceSettings().distanceUnits == System.UNIT_STATUTE;
        return isStatute ? (distanceCm / 160934.4).format("%.1f") : (distanceCm / 100000.0).format("%.1f");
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

    // Called when this View is removed from the screen. Save the
    // state of this View here. This includes freeing resources from
    // memory.
    function onHide() as Void {
    }

    // The user has just looked at their watch. Timers and animations may be started here.
    function onExitSleep() as Void {
        _overlay = null;
        _isAwake = true;
        WatchUi.requestUpdate();
    }

    // Terminate any active timers and prepare for slow updates.
    function onEnterSleep() as Void {
        _overlay = null;
        _isAwake = false;
        WatchUi.requestUpdate();
    }

    // Small (dx, dy) offsets, all within Garmin's suggested +/-4px burn-in
    // range, cycled by minute so the always-on frame's lit pixels don't sit
    // in the exact same spot for hours at a time.
    private const AOD_PIXEL_SHIFTS = [
        [0, 0], [3, 1], [-2, 3], [-4, 0], [-1, -3], [2, -2],
    ];

    private function dimColor(color as Number, factor as Float) as Number {
        var r = (((color >> 16) & 0xFF) * factor).toNumber();
        var g = (((color >> 8) & 0xFF) * factor).toNumber();
        var b = ((color & 0xFF) * factor).toNumber();
        return (r << 16) | (g << 8) | b;
    }
}
