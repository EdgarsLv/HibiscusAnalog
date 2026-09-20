import Toybox.Graphics;
import Toybox.Lang;

// Resolution-independent coordinate scaling. Layout constants throughout the
// view are tuned as literal pixel values against the 416x416 reference
// resolution (venu2); UiScale rescales those same constants to whatever the
// actual device resolution is.
class UiScale {
    private const REFERENCE_SIZE = 416.0;

    var width as Number;
    var height as Number;
    var scaleX as Float;
    var scaleY as Float;

    function initialize(dc as Dc) {
        width = dc.getWidth();
        height = dc.getHeight();
        scaleX = width / REFERENCE_SIZE;
        scaleY = height / REFERENCE_SIZE;
    }

    function x(value as Numeric) as Float {
        return value * scaleX;
    }

    function y(value as Numeric) as Float {
        return value * scaleY;
    }

    function mirrorX(value as Numeric) as Float {
        return width - x(value);
    }
}
