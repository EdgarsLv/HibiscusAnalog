import Toybox.Complications;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Touch-and-hold on a metric ring or the date block opens Garmin's own screen
// (glance) for it via its native complication. Each element registers its
// on-screen box while drawing (HibiscusView), so the touch areas always match
// the current layout and settings (hidden elements register nothing).
module Touch {
    // ---- Adjustable settings ----
    const PAD = 0.015; // (S) extra touch margin around each box, fraction of screen size

    var _boxes as Array<Array<Numeric>> = [] as Array<Array<Numeric>>;
    var _types as Array<Complications.Type> = [] as Array<Complications.Type>;

    // Called at the start of every redraw.
    function clear() as Void {
        _boxes = [] as Array<Array<Numeric>>;
        _types = [] as Array<Complications.Type>;
    }

    // Registers a box (screen pixels) that opens the given complication.
    function add(
        x0 as Numeric,
        y0 as Numeric,
        x1 as Numeric,
        y1 as Numeric,
        type as Complications.Type?
    ) as Void {
        if (type != null) {
            _boxes.add([x0, y0, x1, y1]);
            _types.add(type);
        }
    }

    // Box of halfW x halfH around a center point.
    function addAround(
        cx as Numeric,
        cy as Numeric,
        halfW as Numeric,
        halfH as Numeric,
        type as Complications.Type?
    ) as Void {
        add(cx - halfW, cy - halfH, cx + halfW, cy + halfH, type);
    }

    // Complication under a screen point (with PAD margin), or null.
    function typeAt(
        x as Number,
        y as Number,
        size as Number
    ) as Complications.Type? {
        var pad = PAD * size;
        // Last drawn wins when boxes overlap
        for (var i = _boxes.size() - 1; i >= 0; i--) {
            var b = _boxes[i];
            if (
                x >= b[0] - pad &&
                x <= b[2] + pad &&
                y >= b[1] - pad &&
                y <= b[3] + pad
            ) {
                return _types[i];
            }
        }
        return null;
    }

    // Garmin screen for a Metrics id (see HibiscusMetrics.mc), or null.
    // Distance has no glance of its own, so it opens Steps. Newer types are
    // checked with `has`: referencing one older firmware lacks crashes.
    function metricType(metricId as Number) as Complications.Type? {
        switch (metricId) {
            case Metrics.HEART_RATE: return Complications.COMPLICATION_TYPE_HEART_RATE;
            case Metrics.STEPS:
            case Metrics.DISTANCE: return Complications.COMPLICATION_TYPE_STEPS;
            case Metrics.CALORIES: return Complications.COMPLICATION_TYPE_CALORIES;
            case Metrics.ALTITUDE: return Complications.COMPLICATION_TYPE_ALTITUDE;
            case Metrics.FLOORS: return Complications.COMPLICATION_TYPE_FLOORS_CLIMBED;
            case Metrics.NOTIFICATIONS: return Complications.COMPLICATION_TYPE_NOTIFICATION_COUNT;
            case Metrics.INTENSITY_DAY:
            case Metrics.INTENSITY_WEEK: return Complications.COMPLICATION_TYPE_INTENSITY_MINUTES;
            case Metrics.STRESS: return Complications.COMPLICATION_TYPE_STRESS;
            case Metrics.BATTERY: return Complications.COMPLICATION_TYPE_BATTERY;
            case Metrics.BODY_BATTERY: return Complications.COMPLICATION_TYPE_BODY_BATTERY;
            case Metrics.SUNRISE: return Complications.COMPLICATION_TYPE_SUNRISE;
            case Metrics.SUNSET: return Complications.COMPLICATION_TYPE_SUNSET;
        }
        if (metricId == Metrics.RESPIRATION && Metrics.hasComplication(:COMPLICATION_TYPE_RESPIRATION_RATE)) {
            return Complications.COMPLICATION_TYPE_RESPIRATION_RATE;
        } else if (metricId == Metrics.PULSE_OX && Metrics.hasComplication(:COMPLICATION_TYPE_PULSE_OX)) {
            return Complications.COMPLICATION_TYPE_PULSE_OX;
        } else if (metricId == Metrics.RECOVERY && Metrics.hasComplication(:COMPLICATION_TYPE_RECOVERY_TIME)) {
            return Complications.COMPLICATION_TYPE_RECOVERY_TIME;
        } else if (metricId == Metrics.SLEEP_SCORE && Metrics.hasComplication(:COMPLICATION_TYPE_SLEEP_SCORE)) {
            return Complications.COMPLICATION_TYPE_SLEEP_SCORE;
        }
        return null;
    }
}

class HibiscusDelegate extends WatchUi.WatchFaceDelegate {
    function initialize() {
        WatchFaceDelegate.initialize();
    }

    function onPress(clickEvent as ClickEvent) as Boolean {
        var xy = clickEvent.getCoordinates();
        var settings = System.getDeviceSettings();
        var size =
            settings.screenWidth < settings.screenHeight
                ? settings.screenWidth
                : settings.screenHeight;
        var type = Touch.typeAt(xy[0], xy[1], size);
        if (type == null) {
            return false;
        }
        try {
            Complications.exitTo(new Complications.Id(type));
        } catch (e) {
            // This watch has no screen for it
            return false;
        }
        return true;
    }
}
