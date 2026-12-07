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

    // Garmin complication for a METRIC_* id (see HibiscusView), or null.
    // Distance has no glance of its own, so it opens Steps.
    function metricType(metricId as Number) as Complications.Type? {
        if (metricId == 0) {
            return Complications.COMPLICATION_TYPE_HEART_RATE;
        } else if (metricId == 1 || metricId == 4) {
            return Complications.COMPLICATION_TYPE_STEPS; // steps, distance
        } else if (metricId == 2) {
            return Complications.COMPLICATION_TYPE_CALORIES;
        } else if (metricId == 3) {
            return Complications.COMPLICATION_TYPE_ALTITUDE;
        } else if (metricId == 5) {
            return Complications.COMPLICATION_TYPE_FLOORS_CLIMBED;
        } else if (metricId == 6) {
            return Complications.COMPLICATION_TYPE_NOTIFICATION_COUNT;
        } else if (metricId == 7) {
            return Complications.COMPLICATION_TYPE_INTENSITY_MINUTES;
        } else if (metricId == 8) {
            return Complications.COMPLICATION_TYPE_STRESS;
        } else if (metricId == 9) {
            return Complications.COMPLICATION_TYPE_BATTERY;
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
