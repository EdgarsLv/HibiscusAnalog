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

    private function drawAnalogHands(dc as Dc) as Void {
        var clockTime = System.getClockTime();
        var hours = clockTime.hour % 12;
        var minutes = clockTime.min;
        var seconds = clockTime.sec;

        var centerX = dc.getWidth() / 2;
        var centerY = dc.getHeight() / 2;
        var clockRadius = centerX < centerY ? centerX : centerY;

        var hourAngle = (hours + minutes / 60.0) * (2 * Math.PI / 12);
        var minuteAngle = (minutes + seconds / 60.0) * (2 * Math.PI / 60);
        var secondAngle = seconds * (2 * Math.PI / 60);

        var foregroundColor = Application.Properties.getValue("ForegroundColor") as Number;

        dc.setColor(foregroundColor, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(6);
        drawHand(dc, centerX, centerY, hourAngle, clockRadius * 0.5);

        dc.setPenWidth(4);
        drawHand(dc, centerX, centerY, minuteAngle, clockRadius * 0.75);

        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        drawHand(dc, centerX, centerY, secondAngle, clockRadius * 0.85);

        dc.setColor(foregroundColor, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, 5);
    }

    private function drawHand(dc as Dc, centerX as Number, centerY as Number, angle as Float, length as Float) as Void {
        var endX = centerX + length * Math.sin(angle);
        var endY = centerY - length * Math.cos(angle);
        dc.drawLine(centerX, centerY, endX, endY);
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
