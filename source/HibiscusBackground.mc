import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

class HibiscusBackground extends WatchUi.Drawable {

    // Sampled to match the original petals in Theme order (red, orange, green, blue).
    private const FLOWER_COLORS = [0xFF0000, 0xFF6000, 0x49F000, 0x006FFF] as Array<Number>;
    private var _base as BitmapResource;
    private var _flowers as BitmapResource;

    function initialize() {
        var dictionary = {
            :identifier => "HibiscusBackground"
        };

        Drawable.initialize(dictionary);
        _base = WatchUi.loadResource(Rez.Drawables.BackgroundImage) as BitmapResource;
        _flowers = WatchUi.loadResource(Rez.Drawables.FlowerMask) as BitmapResource;
    }

    function draw(dc as Dc) as Void {
        var theme = Application.Properties.getValue("Theme") as Number;
        if (theme < 0 || theme >= FLOWER_COLORS.size()) {
            theme = 0;
        }

        dc.drawBitmap(0, 0, _base);
        dc.drawBitmap2(0, 0, _flowers, { :tintColor => FLOWER_COLORS[theme] });
    }

}
