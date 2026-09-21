import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

class FlowerView extends WatchUi.WatchFace {

    private var _scale as UiScale?;
    private var _iconFont as FontResource?;

    // ---- Colors ----
    private const COLOR_DARK = Graphics.COLOR_BLACK;
    private const COLOR_LIGHT = Graphics.COLOR_WHITE;
    private const COLOR_ACCENT = Graphics.COLOR_RED;
    private const COLOR_GRAY = Graphics.COLOR_DK_GRAY; // for gray text on the white half
    private const COLOR_GRAY_LIGHT = Graphics.COLOR_LT_GRAY; // for gray text on the black half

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

    // ---- Layout: activity ring (left, above the date) ----
    // Static (non-progress) split ring: a light gray base circle, with the
    // right half colored accent (red) and the left half white — both starting
    // at the top and stopping just short of the bottom, leaving a small gap
    // there where the gray base shows through. Left is white rather than
    // black since it sits on the background artwork's black half.
    private const RING_X_OFFSET = 120; // px, horizontal offset from center
    private const RING_Y_OFFSET = -98; // px, vertical offset from center
    private const RING_2_Y_OFFSET = -10; // px, vertical offset from center
    private const RING_3_Y_OFFSET = 85; // px, vertical offset from center
    private const RING_RADIUS = 23; // px
    private const RING_WIDTH = 3; // px, arc thickness
    private const RING_TOP_DEGREES = 90; // math degrees, CCW from 3 o'clock
    private const RING_BOTTOM_GAP_DEGREES = 30; // degrees each side stops short of the bottom (270)
    // Heart glyph is char id 51 ('3') in resources/fonts/icons-small.fnt.
    private const RING_ICON = "3";

    // ---- Layout: date ----
    private const DATE_X_OFFSET = -120; // px, horizontal offset from center
    private const DATE_Y_OFFSET = -30; // px, vertical offset from center for "SAT 26" line
    private const DATE_LINE_SPACING = 24; // px between the "SAT 26" and "APR" lines

    // ---- Layout: metrics (heart rate / steps / calories) ----
    // Each metric is drawn as value on top, label below, then (except after
    // the last metric) a separator line before the next value/label pair.
    private const METRICS_X_OFFSET = 120; // px, horizontal offset from center
    private const METRICS_Y_OFFSET = -125;// px, vertical offset from center for the first value line
    private const METRICS_VALUE_LABEL_SPACING = 38; // px, value line to label line
    private const METRICS_LABEL_SEPARATOR_SPACING = 40; // px, label line to separator
    private const METRICS_SEPARATOR_NEXT_SPACING = 20; // px, separator to next value line
    private const METRICS_SEPARATOR_LENGTH = 50; // px, width of the separator line
    private const METRICS_SEPARATOR_WIDTH = 1.5; // px, separator line thickness

    function initialize() {
        WatchFace.initialize();
    }

    // Load your resources here
    function onLayout(dc as Dc) as Void {
        setLayout(Rez.Layouts.WatchFace(dc));
        _scale = new UiScale(dc);
        _iconFont = WatchUi.loadResource(Rez.Fonts.IconsSmall) as FontResource;
    }

    // Called when this View is brought to the foreground. Restore
    // the state of this View and prepare it to be shown. This includes
    // loading resources into memory.
    function onShow() as Void {
    }

    // Update the view
    function onUpdate(dc as Dc) as Void {
        // Call the parent onUpdate function to redraw the layout (background)
        View.onUpdate(dc);

        drawAnalogHands(dc);
    }

    private const HAND_OUTER_POINTS = [
        [0, -120], [6, -112], [9, -101], [9.5, -88], [8.5, -70], [7, -48], [5, -25], [3, -5],
        [5, 12], [8, 25], [9, 34], [6, 42], [0, 49], [-6, 42], [-9, 34], [-8, 25],
        [-5, 12], [-3, -5], [-5, -25], [-7, -48], [-8.5, -70], [-9.5, -88], [-9, -101], [-6, -112],
    ];

    private const HAND_WHITE_POINTS = [
        [0, -117], [5, -110], [7.5, -100], [8, -88], [7, -70], [5.8, -48], [4, -25], [2, -5],
        [4, 12], [6.5, 25], [7.5, 33], [5, 40], [0, 46], [-5, 40], [-7.5, 33], [-6.5, 25],
        [-4, 12], [-2, -5], [-4, -25], [-5.8, -48], [-7, -70], [-8, -88], [-7.5, -100], [-5, -110],
    ];

    private const HAND_CORE_POINTS = [
        [0, -114], [4, -108], [6, -99], [6.5, -88], [5.7, -70], [4.5, -48], [3, -25], [1, -5],
        [3, 12], [5, 25], [6, 32], [4, 38], [0, 43], [-4, 38], [-6, 32], [-5, 25],
        [-3, 12], [-1, -5], [-3, -25], [-4.5, -48], [-5.7, -70], [-6.5, -88], [-6, -99], [-4, -108],
    ];

    private function drawAnalogHands(dc as Dc) as Void {
        var clockTime = System.getClockTime();
        var hours = clockTime.hour % 12;
        var minutes = clockTime.min;
        var seconds = clockTime.sec;

        var centerX = dc.getWidth() / 2;
        var centerY = dc.getHeight() / 2;
        var clockRadius = centerX < centerY ? centerX : centerY;
        var scale = _scale as UiScale;

        drawHourTicks(dc, centerX, centerY, clockRadius, scale);
        drawActivityRing(dc, centerX, centerY, scale, RING_Y_OFFSET);
        drawActivityRing(dc, centerX, centerY, scale, RING_2_Y_OFFSET);
        drawActivityRing(dc, centerX, centerY, scale, RING_3_Y_OFFSET);
        drawDate(dc, centerX, centerY, scale);

        if (Application.Properties.getValue("ShowMetrics")) {
            drawMetrics(dc, centerX, centerY, scale);
        }

        var hourAngle = (hours + minutes / 60.0) * (2 * Math.PI / 12);
        var minuteAngle = minutes * (2 * Math.PI / 60);
        var secondAngle = seconds * (2 * Math.PI / 60);

        var hourLengthScale = (clockRadius * HOUR_HAND_LENGTH_RATIO) / HAND_TIP_LENGTH;
        var minuteLengthScale = (clockRadius * MINUTE_HAND_LENGTH_RATIO) / HAND_TIP_LENGTH;

        drawHand(dc, centerX, centerY, hourAngle, hourLengthScale, hourLengthScale);
        drawHand(dc, centerX, centerY, minuteAngle, minuteLengthScale, hourLengthScale * MINUTE_HAND_WIDTH_RATIO);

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

        dc.setColor(COLOR_DARK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, scale.x(HUB_OUTER_RADIUS));

        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, scale.x(HUB_INNER_RADIUS));
    }

    // Short hour marks around the rim: red at the cardinal hours (12/3/6/9),
    // otherwise black on the white half (1/2/4/5) and white on the black half
    // (7/8/10/11), matching the background artwork's split coloring.
    private function drawHourTicks(dc as Dc, centerX as Number, centerY as Number, clockRadius as Number, scale as UiScale) as Void {
        var tickLength = scale.x(TICK_LENGTH);
        var outerRadius = clockRadius - scale.x(TICK_EDGE_INSET);
        var innerRadius = outerRadius - tickLength;

        for (var hour = 1; hour <= 12; hour++) {
            var color;
            var penWidth;

            if (hour == 12 || hour == 3 || hour == 6 || hour == 9) {
                color = COLOR_ACCENT;
                penWidth = scale.x(TICK_WIDTH_ACCENT).toNumber();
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

    // Static split-ring shape: light gray base circle, red on the right half
    // (top to almost-bottom) and white on the left half (top to almost-bottom),
    // leaving a small gray gap showing at the bottom.
    private function drawActivityRing(dc as Dc, centerX as Number, centerY as Number, scale as UiScale, offset as Number) as Void {
        var ringX = centerX + scale.x(RING_X_OFFSET);
        var ringY = centerY + scale.y(offset);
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

        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(ringX, ringY, _iconFont as FontResource, RING_ICON, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Two-line date: "SAT 26" (day-of-month in red) then "APR" below it.
    private function drawDate(dc as Dc, centerX as Number, centerY as Number, scale as UiScale) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var dayOfWeekText = info.day_of_week.toUpper();
        var dayOfMonthText = info.day.toString();
        var monthLine = info.month.toUpper();

        var dateX = centerX + scale.x(DATE_X_OFFSET);
        var dayLineY = centerY + scale.y(DATE_Y_OFFSET);
        var font = Graphics.FONT_XTINY;

        var dayOfWeekWidth = dc.getTextWidthInPixels(dayOfWeekText, font);
        var spaceWidth = dc.getTextWidthInPixels(" ", font);
        var dayOfMonthWidth = dc.getTextWidthInPixels(dayOfMonthText, font);
        var dayLineX = dateX - (dayOfWeekWidth + spaceWidth + dayOfMonthWidth) / 2;

        dc.setColor(COLOR_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dayLineX, dayLineY, font, dayOfWeekText, Graphics.TEXT_JUSTIFY_LEFT);

        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dayLineX + dayOfWeekWidth + spaceWidth, dayLineY, font, dayOfMonthText, Graphics.TEXT_JUSTIFY_LEFT);

        dc.setColor(COLOR_GRAY_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dateX, dayLineY + scale.y(DATE_LINE_SPACING), font, monthLine, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // Metrics stack: each entry drawn as value on top, label below, with a
    // separator line between consecutive entries (heart rate, steps, calories).
    private function drawMetrics(dc as Dc, centerX as Number, centerY as Number, scale as UiScale) as Void {
        var activityInfo = ActivityMonitor.getInfo();
        var heartRate = currentHeartRate();

        var heartRateValue = heartRate != null ? heartRate.toString() : "--";
        var stepsValue = activityInfo.steps != null ? activityInfo.steps.toString() : "--";
        var caloriesValue = activityInfo.calories != null ? activityInfo.calories.toString() : "--";

        var metrics = [
            [heartRateValue, "BPM"],
            [stepsValue, "STEPS"],
            [caloriesValue, "CAL"],
        ];

        var metricsX = centerX + scale.x(METRICS_X_OFFSET);
        var y = centerY + scale.y(METRICS_Y_OFFSET);
        var halfSeparator = scale.x(METRICS_SEPARATOR_LENGTH) / 2;

        for (var i = 0; i < metrics.size(); i++) {
            dc.setColor(COLOR_DARK, Graphics.COLOR_TRANSPARENT);
            dc.drawText(metricsX, y, Graphics.FONT_SMALL, metrics[i][0], Graphics.TEXT_JUSTIFY_CENTER);
            y += scale.y(METRICS_VALUE_LABEL_SPACING);

            dc.setColor(COLOR_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(metricsX, y, Graphics.FONT_XTINY, metrics[i][1], Graphics.TEXT_JUSTIFY_CENTER);

            if (i < metrics.size() - 1) {
                y += scale.y(METRICS_LABEL_SEPARATOR_SPACING);

                dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
                dc.setPenWidth(scale.x(METRICS_SEPARATOR_WIDTH).toNumber());
                dc.drawLine(metricsX - halfSeparator, y, metricsX + halfSeparator, y);

                y += scale.y(METRICS_SEPARATOR_NEXT_SPACING);
            }
        }
    }

    // Latest heart rate sample, or null if the device/sim has none available.
    private function currentHeartRate() as Number? {
        if (!(Toybox has :SensorHistory) || !(SensorHistory has :getHeartRateHistory)) {
            return null;
        }

        var iterator = SensorHistory.getHeartRateHistory({ :period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST });
        var sample = iterator != null ? iterator.next() : null;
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
    }

    // Terminate any active timers and prepare for slow updates.
    function onEnterSleep() as Void {
    }

}
