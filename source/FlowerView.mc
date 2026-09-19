import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

class FlowerView extends WatchUi.WatchFace {

    function initialize() {
        WatchFace.initialize();
    }

    // Load your resources here
    function onLayout(dc as Dc) as Void {
        setLayout(Rez.Layouts.WatchFace(dc));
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

    private const HAND_OUTLINE_WIDTH = 3.0;

    private function drawAnalogHands(dc as Dc) as Void {
        var clockTime = System.getClockTime();
        var hours = clockTime.hour % 12;
        var minutes = clockTime.min;

        var centerX = dc.getWidth() / 2;
        var centerY = dc.getHeight() / 2;
        var clockRadius = centerX < centerY ? centerX : centerY;

        var hourAngle = (hours + minutes / 60.0) * (2 * Math.PI / 12);
        var minuteAngle = minutes * (2 * Math.PI / 60);

        drawBladeHand(dc, centerX, centerY, hourAngle, clockRadius * 0.45, 14.0, 8.0);
        drawBladeHand(dc, centerX, centerY, minuteAngle, clockRadius * 0.78, 16.0, 6.0);

        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, 8);
    }

    // Draws a thin dagger-shaped hand (black fill, white outline, pointed tip
    // and a short pointed tail behind the pivot) to match the hands painted
    // into the background artwork.
    private function drawBladeHand(dc as Dc, centerX as Number, centerY as Number, angle as Float, length as Float, tailLength as Float, halfWidth as Float) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(bladePoints(centerX, centerY, angle, length + HAND_OUTLINE_WIDTH, tailLength + HAND_OUTLINE_WIDTH, halfWidth + HAND_OUTLINE_WIDTH));

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(bladePoints(centerX, centerY, angle, length, tailLength, halfWidth));
    }

    private function bladePoints(centerX as Number, centerY as Number, angle as Float, length as Float, tailLength as Float, halfWidth as Float) as Array {
        var cosA = Math.cos(angle);
        var sinA = Math.sin(angle);

        var localPoints = [
            [0.0, -length],
            [halfWidth, -length * 0.88],
            [halfWidth, tailLength * 0.4],
            [0.0, tailLength],
            [-halfWidth, tailLength * 0.4],
            [-halfWidth, -length * 0.88],
        ];

        var points = new [localPoints.size()];
        for (var i = 0; i < localPoints.size(); i++) {
            var lx = localPoints[i][0];
            var ly = localPoints[i][1];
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
