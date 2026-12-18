import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Complications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

class HibiscusView extends WatchUi.WatchFace {
    private var _scale as UiScale?;
    private var _valueFont as FontResource?;
    private var _unitFont as FontResource?;
    private var _dayOfMonthFont as FontResource?;
    private var _dayOfWeekNames as Array<String>?;
    private var _monthNames as Array<String>?;
    private var _isAwake as Boolean = true;
    private var _style as Number = -1;
    private var _hand as BitmapResource?;
    private var _needleShadow as BitmapResource?;
    private var _handShadow as BitmapResource?;
    private var _well as BitmapResource?;
    private var _cap as BitmapResource?;
    // Only one full-screen overlay is needed at a time.
    private var _overlay as BitmapResource?;
    // Icon of each ring's metric (rings 1-3), loaded only for the metrics
    // shown; reloaded when a ring's metric changes.
    // _ringIconKeys = metric id * 2 + 1 for the large icon (see ringIcon()).
    private var _ringIcons as Array<BitmapResource?> =
        [null, null, null] as Array<BitmapResource?>;
    private var _ringIconKeys as Array<Number> = [-1, -1, -1] as Array<Number>;
    private var _statusNotifications as BitmapResource?;
    private var _statusBluetooth as BitmapResource?;

    // ---- Colors ----
    private const COLOR_GRAY_LIGHT = Graphics.COLOR_LT_GRAY; // for gray text on the black half
    private var COLOR_ACCENT as Number = Graphics.COLOR_RED;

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
    private const HUB_INNER_RADIUS = 4;

    // ---- Layout: hour ticks ----
    private const TICK_LENGTH = 15; // px
    private const TICK_EDGE_INSET = 8; // px inward from the clock radius
    private const TICK_WIDTH_ACCENT = 5; // px, cardinal hours (12/3/6/9)
    private const TICK_WIDTH_NORMAL = 3; // px, all other hours

    // ---- Layout: metric rings (right side) ----
    private const RING_X_OFFSET = 114; // px, horizontal offset from center
    private const RING_Y_OFFSET = -85; // px, upper ring
    private const RING_2_Y_OFFSET = 0; // px, middle ring
    private const RING_3_Y_OFFSET = 85; // px, lower ring
    private const RING_RADIUS = 36; // px
    private const RING_WIDTH = 4; // px, arc thickness
    // Inside each ring, top to bottom (px, relative to the ring's own center):
    // Icon, value and unit are stacked with the same gap between the visible
    // ink of each (not the font boxes), and the stack is centered in the ring:
    //   with a unit:                      without a unit:
    //        ( icon  )                       (  ICON  )   <- 25% larger icon
    //          GAP                              GAP
    //        ( 1234  )                       (  1234  )
    //          GAP
    //        ( KCAL  )
    // Icon sizes are in drawables.xml (Icon* and Icon*Large).
    private const RING_GAP = 3; // px, between icon / value / unit ink
    private const RING_STACK_Y_OFFSET = 0; // px, moves the whole stack (+ = down)
    // Short values put their unit next to the value ("36 H") when value + gap +
    // unit fit in INLINE_MAX_WIDTH, otherwise the unit goes below the value.
    private const RING_UNIT_INLINE_GAP = 2; // px, between value and unit
    private const RING_UNIT_INLINE_MAX_WIDTH = 52; // px, widest value + unit line
    // Ink height of digits / capitals as a share of the font's ascent (all
    // glyphs sit on the baseline), measured from the .fnt files of every size.
    private const VALUE_DIGIT_RATIO = 0.7;
    private const UNIT_CAP_RATIO = 0.79;
    private const RING_UNIT_COLOR = 0x666b71; // grey, quieter than the value
    // ---- Layout: status icons ----
    // Right of the rings, in the gaps between them, mirrored around the
    // middle ring (= screen center):
    //     ( ring 1 )
    //                 [bell]  <- STATUS_Y_OFFSET above center
    //     ( ring 2 )
    //                 [BT]    <- STATUS_Y_OFFSET below center
    //     ( ring 3 )
    //               |<-->| STATUS_X_OFFSET from center to the icon center
    // Accent when active (unread notifications / phone connected), dim when not.
    // Icon size: StatusNotifications / StatusBluetooth in drawables.xml.
    private const STATUS_X_OFFSET = 160; // px
    private const STATUS_Y_OFFSET = 42; // px
    private const STATUS_INACTIVE_COLOR = 0x9a9ea3; // grey, a little lighter than the units

    // ---- Layout: date ----
    // Three stacked lines: day-of-week, then the day-of-month number (much
    // bigger, accent-colored), then the month. The day-of-month font is a
    // different bitmap asset per device resolution (64/67/72px — see the
    // resources-round-*/fonts/ overrides), so line spacing is computed from
    // each font's actual measured height rather than guessed constants —
    // otherwise the gaps drift unevenly on resolutions using a differently
    // proportioned font file.
    private const DATE_X_OFFSET = -120; // px, horizontal offset from center
    private const DATE_Y_OFFSET = 0; // px, vertical center of the day-of-month line (the anchor the other two are built around)
    private const DATE_LINE_GAP = -10; // px, visual gap between adjacent lines' ink
    private const DATE_DAY_OF_MONTH_X_NUDGE = 0.0; // px, horizontal fine-tune if a font variant centers off by a pixel or two
    private const DATE_DAY_OF_WEEK_FONT = Graphics.FONT_XTINY;
    // Day-of-month uses the custom _dayOfMonthFont (DateDayOfMonthFont), loaded in onLayout().
    private const DATE_MONTH_FONT = Graphics.FONT_XTINY;

    function initialize() {
        WatchFace.initialize();
    }

    // Load your resources here
    function onLayout(dc as Dc) as Void {
        setLayout(Rez.Layouts.WatchFace(dc));
        _scale = new UiScale(dc);
        _needleShadow =
            WatchUi.loadResource(Rez.Drawables.NeedleShadow) as BitmapResource;
        _well =
            WatchUi.loadResource(Rez.Drawables.MetricWell) as BitmapResource;
        _cap = WatchUi.loadResource(Rez.Drawables.CenterCap) as BitmapResource;
        _overlay = null;
        _valueFont = WatchUi.loadResource(Rez.Fonts.ValueFont) as FontResource;
        _unitFont = WatchUi.loadResource(Rez.Fonts.UnitFont) as FontResource;
        _statusNotifications =
            WatchUi.loadResource(Rez.Drawables.StatusNotifications) as
            BitmapResource;
        _statusBluetooth =
            WatchUi.loadResource(Rez.Drawables.StatusBluetooth) as
            BitmapResource;
        _dayOfMonthFont =
            WatchUi.loadResource(Rez.Fonts.DateDayOfMonthFont) as FontResource;

        // Indexed to match Gregorian.info's FORMAT_SHORT numbering (1-based:
        // day_of_week 1=Sunday..7=Saturday, month 1=January..12=December).
        // Translated ourselves instead of trusting Gregorian.info's own
        // FORMAT_MEDIUM text — some locales (e.g. Chinese) return garbled
        // strings from that API on-device even though the same resource
        // string ids render fine everywhere else in the app.
        _dayOfWeekNames = [
            Application.loadResource(Rez.Strings.DOW1) as String,
            Application.loadResource(Rez.Strings.DOW2) as String,
            Application.loadResource(Rez.Strings.DOW3) as String,
            Application.loadResource(Rez.Strings.DOW4) as String,
            Application.loadResource(Rez.Strings.DOW5) as String,
            Application.loadResource(Rez.Strings.DOW6) as String,
            Application.loadResource(Rez.Strings.DOW7) as String,
        ];
        _monthNames = [
            Application.loadResource(Rez.Strings.MON1) as String,
            Application.loadResource(Rez.Strings.MON2) as String,
            Application.loadResource(Rez.Strings.MON3) as String,
            Application.loadResource(Rez.Strings.MON4) as String,
            Application.loadResource(Rez.Strings.MON5) as String,
            Application.loadResource(Rez.Strings.MON6) as String,
            Application.loadResource(Rez.Strings.MON7) as String,
            Application.loadResource(Rez.Strings.MON8) as String,
            Application.loadResource(Rez.Strings.MON9) as String,
            Application.loadResource(Rez.Strings.MON10) as String,
            Application.loadResource(Rez.Strings.MON11) as String,
            Application.loadResource(Rez.Strings.MON12) as String,
        ];
    }

    // Called when this View is brought to the foreground. Restore
    // the state of this View and prepare it to be shown. This includes
    // loading resources into memory.
    function onShow() as Void {}

    // Update the view
    function onUpdate(dc as Dc) as Void {
        // Touch areas are re-registered by each element as it is drawn (none
        // in always-on mode), so they always match the current layout.
        Touch.clear();

        if (_overlay == null) {
            var id = _isAwake
                ? Rez.Drawables.DialDetails
                : Rez.Drawables.FlowerOutline;
            _overlay = WatchUi.loadResource(id) as BitmapResource;
        }
        var time = System.getClockTime();
        var centerX = dc.getWidth() / 2;
        var centerY = dc.getHeight() / 2;
        var radius = centerX < centerY ? centerX : centerY;
        var scale = _scale as UiScale;
        COLOR_ACCENT = dialAccent();
        loadHands(handStyle());

        if (_isAwake) {
            View.onUpdate(dc);
            dc.drawBitmap(0, 0, _overlay as BitmapResource);
        } else {
            // Shift the whole composition every minute, including the hub.
            var shift = AOD_PIXEL_SHIFTS[time.min % AOD_PIXEL_SHIFTS.size()];
            centerX += shift[0];
            centerY += shift[1];
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
            dc.clear();
            // The final AMOLED dimming pass also covers the flower outlines.
            dc.drawBitmap2(shift[0], shift[1], _overlay as BitmapResource, {
                :tintColor => themeColors()[0],
            });
        }

        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        drawHourTicks(dc, centerX, centerY, radius, scale, !_isAwake);
        if (_isAwake && !Application.Properties.getValue("Minimalist")) {
            drawFields(dc, centerX, centerY, scale);
        }
        drawAnalogHands(dc, centerX, centerY, radius, time);
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(false);
        }
    }

    private function handStyle() as Number {
        var style = Application.Properties.getValue("HandStyle");
        return style == 1 || style == 2 ? style as Number : 0;
    }

    private function loadHands(style as Number) as Void {
        if (style == _style) {
            return;
        }
        var face = Rez.Drawables.ClassicHand;
        var shadow = Rez.Drawables.ClassicShadow;
        if (style == 1) {
            face = Rez.Drawables.SkeletonHand;
            shadow = Rez.Drawables.SkeletonShadow;
        } else if (style == 2) {
            face = Rez.Drawables.ModernHand;
            shadow = Rez.Drawables.ModernShadow;
        }
        _hand = WatchUi.loadResource(face) as BitmapResource;
        _handShadow = WatchUi.loadResource(shadow) as BitmapResource;
        _style = style;
    }

    private function drawHand(
        dc as Dc,
        cx as Number,
        cy as Number,
        angle as Float,
        lengthScale as Float,
        widthScale as Float
    ) as Void {
        // tools/DialArt.cs draws at 2x with a pivot at (36, 256).
        var transform = new Graphics.AffineTransform();
        transform.rotate(angle);
        transform.scale(widthScale / 2.0, lengthScale / 2.0);
        transform.translate(-36.0, -256.0);
        var options = {
            :transform => transform,
            :filterMode => Graphics.FILTER_MODE_BILINEAR,
        };
        var scale = _scale as UiScale;
        if (_isAwake) {
            dc.drawBitmap2(
                cx + scale.x(2),
                cy + scale.y(3),
                _handShadow as BitmapResource,
                options
            );
        }
        dc.drawBitmap2(cx, cy, _hand as BitmapResource, options);

        // A short enamel insert leaves the skeleton opening clear.
        var start = _style == 1 ? 103 : _style == 2 ? 18 : 70;
        var end = _style == 1 ? 109 : _style == 2 ? 79 : 99;
        var dx = lengthScale * Math.sin(angle);
        var dy = -lengthScale * Math.cos(angle);
        dc.setPenWidth(
            Math.round(widthScale * (_style == 2 ? 3 : 2)).toNumber()
        );
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(
            cx + start * dx,
            cy + start * dy,
            cx + end * dx,
            cy + end * dy
        );
    }

    private function drawFields(
        dc as Dc,
        centerX as Number,
        centerY as Number,
        scale as UiScale
    ) as Void {
        if (Application.Properties.getValue("ShowDate")) {
            drawDate(dc, centerX, centerY, scale);
        }

        if (Application.Properties.getValue("ShowMetrics")) {
            var info = ActivityMonitor.getInfo();
            var ring1Metric =
                Application.Properties.getValue("Ring1Metric") as Number;
            var ring2Metric =
                Application.Properties.getValue("Ring2Metric") as Number;
            var ring3Metric =
                Application.Properties.getValue("Ring3Metric") as Number;

            drawMetricRing(
                dc,
                centerX,
                centerY,
                scale,
                RING_Y_OFFSET,
                0,
                ring1Metric,
                info
            );
            drawMetricRing(
                dc,
                centerX,
                centerY,
                scale,
                RING_2_Y_OFFSET,
                1,
                ring2Metric,
                info
            );
            drawMetricRing(
                dc,
                centerX,
                centerY,
                scale,
                RING_3_Y_OFFSET,
                2,
                ring3Metric,
                info
            );
        }

        if (Application.Properties.getValue("ShowStatus")) {
            drawStatusIcons(dc, centerX, centerY, scale);
        }
    }

    // Notifications above, Bluetooth below (see "Layout: status icons").
    private function drawStatusIcons(
        dc as Dc,
        centerX as Number,
        centerY as Number,
        scale as UiScale
    ) as Void {
        var settings = System.getDeviceSettings();
        var x = centerX + Math.round(scale.x(STATUS_X_OFFSET)).toNumber();
        var dy = Math.round(scale.y(STATUS_Y_OFFSET)).toNumber();

        var bell = _statusNotifications as BitmapResource;
        drawStatusIcon(
            dc,
            bell,
            x,
            centerY - dy,
            settings.notificationCount > 0
        );
        Touch.addAround(
            x,
            centerY - dy,
            bell.getWidth() / 2,
            bell.getHeight() / 2,
            Touch.metricType(Metrics.NOTIFICATIONS)
        );

        drawStatusIcon(
            dc,
            _statusBluetooth as BitmapResource,
            x,
            centerY + dy,
            settings.phoneConnected
        );
    }

    private function drawStatusIcon(
        dc as Dc,
        icon as BitmapResource,
        x as Number,
        y as Number,
        active as Boolean
    ) as Void {
        dc.drawBitmap2(
            x - icon.getWidth() / 2,
            y - icon.getHeight() / 2,
            icon,
            { :tintColor => active ? COLOR_ACCENT : STATUS_INACTIVE_COLOR }
        );
    }

    private function drawAnalogHands(
        dc as Dc,
        centerX as Number,
        centerY as Number,
        clockRadius as Number,
        clockTime as System.ClockTime
    ) as Void {
        var scale = _scale as UiScale;
        var hours = clockTime.hour % 12;
        var minutes = clockTime.min;
        var hourAngle = (hours + minutes / 60.0) * ((2 * Math.PI) / 12);
        var minuteAngle = minutes * ((2 * Math.PI) / 60);

        var hourLengthScale =
            (clockRadius * HOUR_HAND_LENGTH_RATIO) / HAND_TIP_LENGTH;
        var minuteLengthScale =
            (clockRadius * MINUTE_HAND_LENGTH_RATIO) / HAND_TIP_LENGTH;

        drawHand(
            dc,
            centerX,
            centerY,
            hourAngle,
            hourLengthScale,
            hourLengthScale
        );
        drawHand(
            dc,
            centerX,
            centerY,
            minuteAngle,
            minuteLengthScale,
            hourLengthScale * MINUTE_HAND_WIDTH_RATIO
        );

        if (_isAwake && Application.Properties.getValue("ShowSeconds")) {
            var secondAngle = clockTime.sec * ((2 * Math.PI) / 60);
            var secondLength = clockRadius * SECOND_HAND_LENGTH_RATIO;
            var secondTail = scale.x(SECOND_HAND_TAIL_LENGTH);
            var shadow = new Graphics.AffineTransform();
            shadow.rotate(secondAngle);
            shadow.scale(scale.scaleX, scale.scaleY);
            shadow.translate(-6.0, -180.0);
            dc.drawBitmap2(
                centerX + scale.x(2),
                centerY + scale.y(3),
                _needleShadow as BitmapResource,
                {
                    :transform => shadow,
                    :filterMode => Graphics.FILTER_MODE_BILINEAR,
                }
            );
            dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(Math.round(scale.x(SECOND_HAND_WIDTH)).toNumber());
            dc.drawLine(
                centerX - secondTail * Math.sin(secondAngle),
                centerY + secondTail * Math.cos(secondAngle),
                centerX + secondLength * Math.sin(secondAngle),
                centerY - secondLength * Math.cos(secondAngle)
            );
        }

        var cap = _cap as BitmapResource;
        dc.drawBitmap(
            centerX - cap.getWidth() / 2,
            centerY - cap.getHeight() / 2,
            cap
        );
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(centerX, centerY, scale.x(HUB_INNER_RADIUS));
        dc.setPenWidth(1);

        // Darken the actual hand artwork and hour markers together for AMOLED.
        if (!_isAwake && dc has :setFill && Graphics has :createColor) {
            dc.setFill(Graphics.createColor(86, 0, 0, 0));
            dc.fillRectangle(0, 0, dc.getWidth(), dc.getHeight());
        }
    }

    // The full dial already contains the metal markers. Inlay only the four
    // cardinal markers, and draw a sparse set of strokes in always-on mode.
    private function drawHourTicks(
        dc as Dc,
        centerX as Number,
        centerY as Number,
        clockRadius as Number,
        scale as UiScale,
        alwaysOn as Boolean
    ) as Void {
        var outerRadius = clockRadius - scale.x(alwaysOn ? TICK_EDGE_INSET : 9);
        var innerRadius = outerRadius - scale.x(alwaysOn ? TICK_LENGTH : 14);
        for (var hour = 1; hour <= 12; hour++) {
            var cardinal = hour % 3 == 0;
            if (!alwaysOn && !cardinal) {
                continue;
            }
            var color = cardinal ? COLOR_ACCENT : COLOR_GRAY_LIGHT;
            var penWidth = scale
                .x(cardinal ? TICK_WIDTH_ACCENT : TICK_WIDTH_NORMAL)
                .toNumber();

            var angle = hour * ((2 * Math.PI) / 12);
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

    // A recessed track carries the colored portion clockwise from twelve.
    // With no reference scale, a small index marks the top of the well.
    private function drawMetricRing(
        dc as Dc,
        centerX as Number,
        centerY as Number,
        scale as UiScale,
        yOffset as Number,
        slot as Number,
        metricId as Number,
        info as ActivityMonitor.Info
    ) as Void {
        var ringX = centerX + Math.round(scale.x(RING_X_OFFSET)).toNumber();
        var ringY = centerY + Math.round(scale.y(yOffset)).toNumber();
        var radius = scale.x(RING_RADIUS);
        var well = _well as BitmapResource;
        dc.drawBitmap(
            ringX - well.getWidth() / 2,
            ringY - well.getHeight() / 2,
            well
        );

        var reading = Metrics.read(metricId, info);
        var progress = reading[1];
        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        if (progress != null && progress > 0) {
            dc.setPenWidth(Math.round(scale.x(RING_WIDTH)).toNumber());
            if (progress >= 1.0) {
                dc.drawCircle(ringX, ringY, radius);
            } else {
                dc.drawArc(
                    ringX,
                    ringY,
                    radius,
                    Graphics.ARC_CLOCKWISE,
                    90,
                    90 - progress * 360
                );
            }
        } else if (progress == null && !reading[0].equals("--")) {
            dc.fillCircle(ringX, ringY - radius, scale.x(2));
        }

        var ink = reading[0].equals("--") ? 0x666b71 : 0x11151a;
        var unit = reading[2];
        var valueFont = _valueFont as FontResource;
        var unitFont = _unitFont as FontResource;
        var valueWidth = dc.getTextWidthInPixels(reading[0], valueFont);
        var unitWidth =
            unit.length() > 0 ? dc.getTextWidthInPixels(unit, unitFont) : 0;
        var inlineGap = Math.round(scale.x(RING_UNIT_INLINE_GAP)).toNumber();
        var inline =
            unitWidth > 0 &&
            valueWidth + inlineGap + unitWidth <=
                scale.x(RING_UNIT_INLINE_MAX_WIDTH);
        // Unit on its own line below the value; otherwise the larger icon
        var hasUnit = unitWidth > 0 && !inline;
        var icon = ringIcon(slot, metricId, !hasUnit);

        // Ink heights; text is drawn from its box top, the ink ends on the baseline
        var gap = scale.y(RING_GAP);
        var valueAscent = Graphics.getFontAscent(valueFont);
        var digitHeight = valueAscent * VALUE_DIGIT_RATIO;
        var unitAscent = Graphics.getFontAscent(unitFont);
        var capHeight = unitAscent * UNIT_CAP_RATIO;
        var total =
            icon.getHeight() +
            gap +
            digitHeight +
            (hasUnit ? gap + capHeight : 0);
        var top = ringY + scale.y(RING_STACK_Y_OFFSET) - total / 2;

        dc.drawBitmap2(
            ringX - icon.getWidth() / 2,
            Math.round(top).toNumber(),
            icon,
            { :tintColor => ink }
        );

        var digitTop = top + icon.getHeight() + gap;
        dc.setColor(ink, Graphics.COLOR_TRANSPARENT);
        var baseline = Math.round(digitTop + digitHeight).toNumber();
        if (inline) {
            // value + unit centered as one line, sharing the baseline
            var x = ringX - (valueWidth + inlineGap + unitWidth) / 2;
            dc.drawText(
                x,
                baseline - valueAscent,
                valueFont,
                reading[0],
                Graphics.TEXT_JUSTIFY_LEFT
            );
            dc.setColor(RING_UNIT_COLOR, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                x + valueWidth + inlineGap,
                baseline - unitAscent,
                unitFont,
                unit,
                Graphics.TEXT_JUSTIFY_LEFT
            );
        } else {
            dc.drawText(
                ringX,
                baseline - valueAscent,
                valueFont,
                reading[0],
                Graphics.TEXT_JUSTIFY_CENTER
            );
        }
        if (hasUnit) {
            var capTop = digitTop + digitHeight + gap;
            dc.setColor(RING_UNIT_COLOR, Graphics.COLOR_TRANSPARENT);
            dc.drawText(
                ringX,
                Math.round(capTop + capHeight - unitAscent).toNumber(),
                unitFont,
                unit,
                Graphics.TEXT_JUSTIFY_CENTER
            );
        }
        Touch.addAround(
            ringX,
            ringY,
            radius,
            radius,
            Touch.metricType(metricId)
        );
    }

    // Icon for a ring's metric (large = the 25% larger variant for rings
    // without a unit), loaded on first use and when the metric or size changes.
    private function ringIcon(
        slot as Number,
        metricId as Number,
        large as Boolean
    ) as BitmapResource {
        var key = metricId * 2 + (large ? 1 : 0);
        var icon = _ringIcons[slot];
        if (icon == null || _ringIconKeys[slot] != key) {
            icon =
                WatchUi.loadResource(Metrics.icon(metricId, large)) as
                BitmapResource;
            _ringIcons[slot] = icon;
            _ringIconKeys[slot] = key;
        }
        return icon;
    }

    // Three-line date: day-of-week, then the day-of-month number (much
    // bigger, accent-colored), then the month. All three are vertically
    // centered around their own Y (not top-anchored), and the day-of-week /
    // month centers are derived from the day-of-month's center plus each
    // font's own measured height, so the gaps stay visually even no matter
    // which day-of-month font file is active for the device's resolution.
    private function drawDate(
        dc as Dc,
        centerX as Number,
        centerY as Number,
        scale as UiScale
    ) as Void {
        // FORMAT_SHORT gives numeric day_of_week (1=Sun..7=Sat) and month
        // (1=Jan..12=Dec) — used purely as an index into our own translated
        // DOW*/MON* strings rather than Gregorian.info's own localized text
        // (which renders garbled on-device for some locales, e.g. Chinese).
        var info = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var dayOfWeekNames = _dayOfWeekNames as Array<String>;
        var monthNames = _monthNames as Array<String>;
        var dayOfWeekText = dayOfWeekNames[info.day_of_week - 1].toUpper();
        var dayOfMonthText = info.day.toString();
        var monthLine = monthNames[info.month - 1].toUpper();
        var dayOfMonthFont = _dayOfMonthFont as FontResource;

        var dateX = centerX + scale.x(DATE_X_OFFSET);
        var dayOfMonthY = centerY + scale.y(DATE_Y_OFFSET);
        var gap = scale.y(DATE_LINE_GAP);

        var dayOfMonthHalfHeight = dc.getFontHeight(dayOfMonthFont) / 2.0;
        var dayOfWeekY =
            dayOfMonthY -
            dayOfMonthHalfHeight -
            gap -
            dc.getFontHeight(DATE_DAY_OF_WEEK_FONT) / 2.0;
        var monthY =
            dayOfMonthY +
            dayOfMonthHalfHeight +
            gap +
            dc.getFontHeight(DATE_MONTH_FONT) / 2.0;

        var centerV =
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;

        dc.setColor(COLOR_GRAY_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            dateX,
            dayOfWeekY + scale.y(6),
            DATE_DAY_OF_WEEK_FONT,
            dayOfWeekText,
            centerV
        );

        dc.setColor(COLOR_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            dateX + DATE_DAY_OF_MONTH_X_NUDGE,
            dayOfMonthY,
            dayOfMonthFont,
            dayOfMonthText,
            centerV
        );

        dc.setColor(COLOR_GRAY_LIGHT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(dateX, monthY, DATE_MONTH_FONT, monthLine, centerV);

        // Touch-and-hold on the whole date block opens the calendar
        var dateWidth = dc.getTextWidthInPixels(
            dayOfWeekText,
            DATE_DAY_OF_WEEK_FONT
        );
        var dayOfMonthWidth = dc.getTextWidthInPixels(
            dayOfMonthText,
            dayOfMonthFont
        );
        var monthWidth = dc.getTextWidthInPixels(monthLine, DATE_MONTH_FONT);
        if (dayOfMonthWidth > dateWidth) {
            dateWidth = dayOfMonthWidth;
        }
        if (monthWidth > dateWidth) {
            dateWidth = monthWidth;
        }
        Touch.add(
            dateX - dateWidth / 2.0,
            dayOfWeekY +
                scale.y(6) -
                dc.getFontHeight(DATE_DAY_OF_WEEK_FONT) / 2.0,
            dateX + dateWidth / 2.0,
            monthY + dc.getFontHeight(DATE_MONTH_FONT) / 2.0,
            Complications.COMPLICATION_TYPE_CALENDAR_EVENTS
        );
    }

    // Called when this View is removed from the screen. Save the
    // state of this View here. This includes freeing resources from
    // memory.
    function onHide() as Void {}

    // The user has just looked at their watch. Timers and animations may be started here.
    function onExitSleep() as Void {
        _overlay = null;
        _isAwake = true;
        WatchUi.requestUpdate();
    }

    // Terminate any active timers and prepare for slow updates.
    function onEnterSleep() as Void {
        _overlay = null;
        _isAwake = false;
        WatchUi.requestUpdate();
    }

    // Small (dx, dy) offsets, all within Garmin's suggested +/-4px burn-in
    // range, cycled by minute so the always-on frame's lit pixels don't sit
    // in the exact same spot for hours at a time.
    private const AOD_PIXEL_SHIFTS = [
        [0, 0],
        [3, 1],
        [-2, 3],
        [-4, 0],
        [-1, -3],
        [2, -2],
    ];
}
