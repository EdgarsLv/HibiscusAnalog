import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Indexed by saved Theme ID. Each row holds the flower tint and the dial
// accent. Use a deeper accent for pale flowers against the white dial.
const THEME_COLORS = [
    [0xFF0000, Graphics.COLOR_RED],    // Red
    [0xFF6000, Graphics.COLOR_ORANGE], // Orange
    [0x49F000, Graphics.COLOR_GREEN],  // Green
    [0x006FFF, 0x1370FA],             // Blue
    [0xFF3983, 0xFF2976],             // Pink
    [0xA64DFF, 0xA64DFF],             // Purple
    [0x00DED1, 0x00B7AE],             // Turquoise
    [0xFFC400, 0xE9A500],             // Gold
    [0xFF6655, 0xFF5947],             // Coral
    [0x56FFAB, 0x23CA81],             // Mint
    [0x42C3FF, 0x1C9FEF],             // Sky blue
    [0xF000D5, 0xF000D5],             // Magenta
    [0xA21946, 0xC22954],             // Burgundy
    [0xEBAD98, 0xD38170],             // Rose gold
    [0xC4A0FF, 0xAC80EE],             // Lavender
    [0x00AB62, 0x00AB62],             // Emerald
    [0x2946D9, 0x4261E6],             // Sapphire
    [0xAEEDFF, 0x64BCD9]              // Ice blue
] as Array<Array<Number> >;

function themeColors() as Array<Number> {
    var theme = Application.Properties.getValue("Theme");
    if (theme instanceof Lang.Number && theme >= 0 && theme < THEME_COLORS.size()) {
        return THEME_COLORS[theme];
    }
    return THEME_COLORS[0];
}

// -1 keeps the original behavior of following the flower theme.
function dialAccent() as Number {
    var accent = Application.Properties.getValue("Accent");
    if (accent instanceof Lang.Number && accent >= 0 && accent < THEME_COLORS.size()) {
        return THEME_COLORS[accent][1];
    }
    return themeColors()[1];
}

class HibiscusBackground extends WatchUi.Drawable {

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
        dc.drawBitmap(0, 0, _base);
        dc.drawBitmap2(0, 0, _flowers, { :tintColor => themeColors()[0] });
    }

}
