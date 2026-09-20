import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

class FlowerView extends WatchUi.WatchFace {

    private var _scale as UiScale?;

    function initialize() {
        WatchFace.initialize();
    }

    // Load your resources here
    function onLayout(dc as Dc) as Void {
        setLayout(Rez.Layouts.WatchFace(dc));
        _scale = new UiScale(dc);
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

    // Hand shape traced from resources/drawables/garmin_lance_clock_hand.svg
    // (pivot at local origin, tip pointing up at y=-120, tail at y=49).
    private const HAND_TIP_LENGTH = 120.0;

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

        var hourAngle = (hours + minutes / 60.0) * (2 * Math.PI / 12);
        var minuteAngle = minutes * (2 * Math.PI / 60);
        var secondAngle = seconds * (2 * Math.PI / 60);

        drawHand(dc, centerX, centerY, hourAngle, (clockRadius * 0.45) / HAND_TIP_LENGTH);
        drawHand(dc, centerX, centerY, minuteAngle, (clockRadius * 0.78) / HAND_TIP_LENGTH);

        var scale = _scale as UiScale;

        var secondLength = clockRadius * 0.85;
        var secondTail = scale.x(20);
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(scale.x(2).toNumber());
        dc.drawLine(
            centerX - secondTail * Math.sin(secondAngle),
            centerY + secondTail * Math.cos(secondAngle),
            centerX + secondLength * Math.sin(secondAngle),
            centerY - secondLength * Math.cos(secondAngle)
        );

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, scale.x(10));

        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, scale.x(5));
    }

    // Draws the traced hand shape (black outer rim, white ring, black core)
    // rotated to `angle` and scaled from its native size by `scale`.
    private function drawHand(dc as Dc, centerX as Number, centerY as Number, angle as Float, scale as Float) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(transformPoints(HAND_OUTER_POINTS, centerX, centerY, angle, scale));

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(transformPoints(HAND_WHITE_POINTS, centerX, centerY, angle, scale));

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(transformPoints(HAND_CORE_POINTS, centerX, centerY, angle, scale));
    }

    private function transformPoints(localPoints as Array<Array<Numeric> >, centerX as Number, centerY as Number, angle as Float, scale as Float) as Array {
        var cosA = Math.cos(angle);
        var sinA = Math.sin(angle);

        var points = new [localPoints.size()];
        for (var i = 0; i < localPoints.size(); i++) {
            var lx = localPoints[i][0] * scale;
            var ly = localPoints[i][1] * scale;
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
