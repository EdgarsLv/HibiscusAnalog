import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

class Background extends WatchUi.Drawable {

    private var _image as BitmapResource?;
    private var _loadedTheme as Number?;

    function initialize() {
        var dictionary = {
            :identifier => "Background"
        };

        Drawable.initialize(dictionary);
    }

    function draw(dc as Dc) as Void {
        // Set the background color then call to clear the screen
        dc.setColor(Graphics.COLOR_TRANSPARENT, Application.Properties.getValue("BackgroundColor") as Number);
        dc.clear();

        var theme = Application.Properties.getValue("Theme") as Number;
        if (theme != _loadedTheme) {
            var resource = Rez.Drawables.BackgroundImage;
            if (theme == 1) {
                resource = Rez.Drawables.BackgroundImageOrange;
            } else if (theme == 2) {
                resource = Rez.Drawables.BackgroundImageGreen;
            } else if (theme == 3) {
                resource = Rez.Drawables.BackgroundImageBlue;
            }
            _image = WatchUi.loadResource(resource) as BitmapResource;
            _loadedTheme = theme;
        }

        dc.drawBitmap(0, 0, _image as BitmapResource);
    }

}
