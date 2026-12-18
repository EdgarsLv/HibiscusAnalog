import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;
import Toybox.Weather;

// Whether Metrics id `metricId` is actually available on this device.
// `ActivityMonitor.Info` fields are not a fixed set — e.g. `floorsClimbed`
// needs a barometric altimeter and is entirely absent (not just null) from
// the compiled API on devices like vivoactive6; accessing it directly crashes
// with "Could not find symbol 'floorsClimbed'". Newer complication types
// (Sleep score) don't exist on older firmware either, so they are checked
// with `has` before use.
// Called from both Metrics.read() (render path, falls back to "--") and
// HibiscusSettingsMenu's per-ring picker (filters the choices offered), so
// they can't drift apart.
function isMetricSupported(metricId as Number) as Boolean {
    var info = ActivityMonitor.getInfo();
    switch (metricId) {
        case Metrics.STEPS:
            return true;
        case Metrics.HEART_RATE:
            return Toybox has :SensorHistory && SensorHistory has :getHeartRateHistory;
        case Metrics.ALTITUDE:
            return Toybox has :SensorHistory && SensorHistory has :getElevationHistory;
        case Metrics.STRESS:
            return Toybox has :SensorHistory && SensorHistory has :getStressHistory;
        case Metrics.NOTIFICATIONS:
            return System.getDeviceSettings() has :notificationCount;
        case Metrics.BATTERY:
            return System.getSystemStats() has :battery;
        case Metrics.CALORIES:
            return info has :calories;
        case Metrics.DISTANCE:
            return info has :distance;
        case Metrics.FLOORS:
            return info has :floorsClimbed;
        case Metrics.INTENSITY_DAY:
            return info has :activeMinutesDay;
        case Metrics.INTENSITY_WEEK:
            return info has :activeMinutesWeek;
        case Metrics.BODY_BATTERY:
            return Metrics.hasComplication(:COMPLICATION_TYPE_BODY_BATTERY)
                || (Toybox has :SensorHistory && SensorHistory has :getBodyBatteryHistory);
        case Metrics.RESPIRATION:
            return Metrics.hasComplication(:COMPLICATION_TYPE_RESPIRATION_RATE) || info has :respirationRate;
        case Metrics.PULSE_OX:
            return Metrics.hasComplication(:COMPLICATION_TYPE_PULSE_OX)
                || (Toybox has :SensorHistory && SensorHistory has :getOxygenSaturationHistory);
        case Metrics.RECOVERY:
            return info has :timeToRecovery;
        case Metrics.SLEEP_SCORE:
            return Metrics.hasComplication(:COMPLICATION_TYPE_SLEEP_SCORE);
        case Metrics.SUNRISE:
            return Metrics.hasComplication(:COMPLICATION_TYPE_SUNRISE) || Metrics.hasWeatherSun();
        case Metrics.SUNSET:
            return Metrics.hasComplication(:COMPLICATION_TYPE_SUNSET) || Metrics.hasWeatherSun();
    }
    return false;
}

// Metrics the user can pick for the three rings (properties Ring1Metric..
// Ring3Metric). Each one has an icon and a reading: the value text and, for
// metrics with a goal or a fixed maximum, the progress that fills the ring.
//
// To add a metric: add a NEW id at the end (saved settings keep their
// numbers), its icon to ICONS and ICONS_LARGE at that index, a case in isMetricSupported()
// and read(), its name in METRIC_NAMES/METRIC_VALUES (HibiscusSettingsMenu.mc,
// menu order), a listEntry for each ring in resources-standard/settings/
// settings.xml (same order), the string in every strings.xml, and its Garmin
// screen in Touch.metricType(). Then add it to METRICS/NEEDS in
// tools/make_device_settings.py and run it, so Garmin Connect only offers it on
// watches that have it.
module Metrics {
    // ---- Adjustable settings ----

    // Heart rate fills toward the max heart rate from the user profile (heart
    // rate zones, else 220 - age); this is used when neither is available.
    const HEART_RATE_MAX_DEFAULT = 190; // bpm
    // Garmin's recovery time counts down from at most 4 days.
    const RECOVERY_MAX_HOURS = 96;

    // ----

    // Metric ids = saved setting values (never renumber; menu order is
    // METRIC_VALUES in HibiscusSettingsMenu.mc)
    const HEART_RATE = 0; // SensorHistory.getHeartRateHistory()
    const STEPS = 1; // ActivityMonitor.Info.steps
    const CALORIES = 2; // ActivityMonitor.Info.calories
    const ALTITUDE = 3; // SensorHistory.getElevationHistory()
    const DISTANCE = 4; // ActivityMonitor.Info.distance (cm -> km/mi)
    const FLOORS = 5; // ActivityMonitor.Info.floorsClimbed
    const NOTIFICATIONS = 6; // System.getDeviceSettings().notificationCount
    const INTENSITY_DAY = 7; // ActivityMonitor.Info.activeMinutesDay.total
    const STRESS = 8; // SensorHistory.getStressHistory()
    const BATTERY = 9; // System.getSystemStats().battery (watch battery, not body battery)
    const INTENSITY_WEEK = 10; // ActivityMonitor.Info.activeMinutesWeek.total
    const BODY_BATTERY = 11; // complication, else SensorHistory
    const RESPIRATION = 12; // complication, else ActivityMonitor.Info.respirationRate
    const PULSE_OX = 13; // complication, else SensorHistory
    const RECOVERY = 14; // ActivityMonitor.Info.timeToRecovery (hours)
    const SLEEP_SCORE = 15; // complication
    const SUNRISE = 16; // complication, else Weather.getSunrise()
    const SUNSET = 17; // complication, else Weather.getSunset()

    // Indexed by id
    const ICONS = [
        Rez.Drawables.IconHeart,
        Rez.Drawables.IconSteps,
        Rez.Drawables.IconCalories,
        Rez.Drawables.IconAltitude,
        Rez.Drawables.IconDistance,
        Rez.Drawables.IconFloors,
        Rez.Drawables.IconNotifications,
        Rez.Drawables.IconActiveMinutes,
        Rez.Drawables.IconStress,
        Rez.Drawables.IconBattery,
        Rez.Drawables.IconActiveMinutes,
        Rez.Drawables.IconBodyBattery,
        Rez.Drawables.IconRespiration,
        Rez.Drawables.IconPulseOx,
        Rez.Drawables.IconRecovery,
        Rez.Drawables.IconSleepScore,
        Rez.Drawables.IconSunrise,
        Rez.Drawables.IconSunset,
    ] as Array<ResourceId>;
    // Same, 25% larger: for rings without a unit line
    const ICONS_LARGE = [
        Rez.Drawables.IconHeartLarge,
        Rez.Drawables.IconStepsLarge,
        Rez.Drawables.IconCaloriesLarge,
        Rez.Drawables.IconAltitudeLarge,
        Rez.Drawables.IconDistanceLarge,
        Rez.Drawables.IconFloorsLarge,
        Rez.Drawables.IconNotificationsLarge,
        Rez.Drawables.IconActiveMinutesLarge,
        Rez.Drawables.IconStressLarge,
        Rez.Drawables.IconBatteryLarge,
        Rez.Drawables.IconActiveMinutesLarge,
        Rez.Drawables.IconBodyBatteryLarge,
        Rez.Drawables.IconRespirationLarge,
        Rez.Drawables.IconPulseOxLarge,
        Rez.Drawables.IconRecoveryLarge,
        Rez.Drawables.IconSleepScoreLarge,
        Rez.Drawables.IconSunriseLarge,
        Rez.Drawables.IconSunsetLarge,
    ] as Array<ResourceId>;

    function icon(id as Number, large as Boolean) as ResourceId {
        var index = id >= 0 && id < ICONS.size() ? id : HEART_RATE;
        return large ? ICONS_LARGE[index] : ICONS[index];
    }

    // [value text, progress 0..1 or null for "no goal", unit]. The displayed
    // text and the progress always come from the same sample. Units are short
    // uppercase abbreviations the same in every language (UnitFont has only
    // Latin letters and "/"); "" for metrics without one.
    function read(id as Number, info as ActivityMonitor.Info) as [String, Float?, String] {
        var unit = unitText(id);
        if (!isMetricSupported(id)) { return ["--", null, unit]; }
        var value = null as Numeric?;
        var goal = null as Numeric?;
        var suffix = "";
        switch (id) {
            case HEART_RATE:
                value = currentHeartRate();
                goal = maxHeartRate();
                break;
            case STEPS:
                value = info.steps;
                if (info has :stepGoal) { goal = info.stepGoal; }
                break;
            case CALORIES:
                value = info.calories;
                goal = Goals.get(Goals.CALORIES);
                break;
            case ALTITUDE:
                return [altitudeText(), null, unit];
            case DISTANCE:
                var distance = distanceInUnits(info.distance);
                if (distance == null) { return ["--", null, unit]; }
                return [distance.format("%.1f"), fraction(distance, Goals.get(Goals.DISTANCE)), unit];
            case FLOORS:
                value = info.floorsClimbed;
                if (info has :floorsClimbedGoal) { goal = info.floorsClimbedGoal; }
                break;
            case NOTIFICATIONS:
                value = System.getDeviceSettings().notificationCount;
                break;
            case INTENSITY_DAY:
                var day = info.activeMinutesDay;
                if (day != null) { value = day.total; }
                // Today's reading against one day's share of the weekly goal
                if (info has :activeMinutesWeekGoal && info.activeMinutesWeekGoal != null) {
                    goal = info.activeMinutesWeekGoal / 7.0;
                }
                break;
            case INTENSITY_WEEK:
                var week = info.activeMinutesWeek;
                if (week != null) { value = week.total; }
                if (info has :activeMinutesWeekGoal) { goal = info.activeMinutesWeekGoal; }
                break;
            case STRESS:
                value = sensorSample(:getStressHistory);
                goal = 100;
                break;
            case BATTERY:
                value = System.getSystemStats().battery;
                goal = 100;
                suffix = "%";
                break;
            case BODY_BATTERY:
                value = hasComplication(:COMPLICATION_TYPE_BODY_BATTERY)
                    ? complication(Complications.COMPLICATION_TYPE_BODY_BATTERY) : null;
                if (value == null) { value = sensorSample(:getBodyBatteryHistory); }
                goal = 100;
                break;
            case RESPIRATION:
                value = hasComplication(:COMPLICATION_TYPE_RESPIRATION_RATE)
                    ? complication(Complications.COMPLICATION_TYPE_RESPIRATION_RATE) : null;
                if (value == null && info has :respirationRate) { value = info.respirationRate; }
                break;
            case PULSE_OX:
                value = hasComplication(:COMPLICATION_TYPE_PULSE_OX)
                    ? complication(Complications.COMPLICATION_TYPE_PULSE_OX) : null;
                if (value == null) { value = sensorSample(:getOxygenSaturationHistory); }
                goal = 100;
                suffix = "%";
                break;
            case RECOVERY:
                value = info.timeToRecovery;
                goal = RECOVERY_MAX_HOURS;
                break;
            case SLEEP_SCORE:
                value = complication(Complications.COMPLICATION_TYPE_SLEEP_SCORE);
                goal = 100;
                break;
            case SUNRISE:
            case SUNSET:
                var moment = sunTime(id == SUNRISE);
                return [timeText(moment), null, amPm(moment)];
        }
        if (value == null || value < 0) { return ["--", null, unit]; }
        return [value.format("%d") + suffix, fraction(value, goal), unit];
    }

    // Unit shown under the value (sunrise/sunset: see amPm())
    function unitText(id as Number) as String {
        var settings = System.getDeviceSettings();
        switch (id) {
            case HEART_RATE: return "BPM";
            case CALORIES: return "KCAL";
            case DISTANCE: return settings.distanceUnits == System.UNIT_STATUTE ? "MI" : "KM";
            case ALTITUDE: return settings.elevationUnits == System.UNIT_STATUTE ? "FT" : "M";
            case FLOORS: return "FL";
            case INTENSITY_DAY: return "MIN";
            case INTENSITY_WEEK: return "MIN/WK";
            case RESPIRATION: return "BRPM";
            case RECOVERY: return "H";
        }
        return "";
    }

    // "AM" / "PM" on watches set to 12 h, else ""
    function amPm(moment as Time.Moment?) as String {
        if (moment == null || System.getDeviceSettings().is24Hour) {
            return "";
        }
        return (Gregorian.info(moment, Time.FORMAT_SHORT).hour as Number) < 12 ? "AM" : "PM";
    }

    // value / goal limited to 0..1, or null when there is no goal
    function fraction(value as Numeric, goal as Numeric?) as Float? {
        if (goal == null || goal <= 0) { return null; }
        return value >= goal ? 1.0 : value.toFloat() / goal;
    }

    function hasComplication(type as Symbol) as Boolean {
        return Toybox has :Complications && Complications has type;
    }

    function hasWeatherSun() as Boolean {
        return Toybox has :Weather && Weather has :getSunrise;
    }

    // Value of a system complication, or null if unavailable.
    function complication(type as Complications.Type) as Number? {
        try {
            var value = Complications.getComplication(new Complications.Id(type)).value;
            if (value instanceof Lang.Number) {
                return value;
            }
            if (value instanceof Lang.Float || value instanceof Lang.Double || value instanceof Lang.Long) {
                return value.toNumber();
            }
        } catch (e) {
            // complication not available on this watch
        }
        return null;
    }

    // Newest sample of a SensorHistory series (e.g. :getStressHistory), or null.
    function sensorSample(history as Symbol) as Number? {
        if (!(Toybox has :SensorHistory) || !(SensorHistory has history)) {
            return null;
        }
        var options = { :period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST };
        var iterator = null;
        if (history == :getStressHistory) {
            iterator = SensorHistory.getStressHistory(options);
        } else if (history == :getBodyBatteryHistory) {
            iterator = SensorHistory.getBodyBatteryHistory(options);
        } else if (history == :getOxygenSaturationHistory) {
            iterator = SensorHistory.getOxygenSaturationHistory(options);
        }
        var sample = iterator != null ? iterator.next() : null;
        if (sample == null || sample.data == null) {
            return null;
        }
        return (sample.data as Numeric).toNumber();
    }

    // Latest heart rate sample, or null if the device/sim has none available.
    function currentHeartRate() as Number? {
        var sample = SensorHistory.getHeartRateHistory({ :period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST }).next();
        return sample != null ? sample.data : null;
    }

    // Max heart rate: top of the user's heart rate zones, else 220 - age,
    // else HEART_RATE_MAX_DEFAULT.
    function maxHeartRate() as Number {
        try {
            var zones = UserProfile.getHeartRateZones(UserProfile.HR_ZONE_SPORT_GENERIC);
            if (zones.size() > 0 && zones[zones.size() - 1] > 0) {
                return zones[zones.size() - 1];
            }
            var birthYear = UserProfile.getProfile().birthYear;
            if (birthYear != null && birthYear > 1900) {
                var year = Gregorian.info(Time.now(), Time.FORMAT_SHORT).year as Number;
                return 220 - (year - birthYear);
            }
        } catch (e) {
            // no user profile on this watch
        }
        return HEART_RATE_MAX_DEFAULT;
    }

    // Latest elevation sample, converted to feet if the device is set to
    // statute units (elevation is reported in meters).
    function altitudeText() as String {
        var sample = SensorHistory.getElevationHistory({ :period => 1, :order => SensorHistory.ORDER_NEWEST_FIRST }).next();
        if (sample == null || sample.data == null) {
            return "--";
        }
        var meters = sample.data as Numeric;
        var isStatute = System.getDeviceSettings().elevationUnits == System.UNIT_STATUTE;
        return isStatute ? (meters * 3.28084).format("%d") : meters.format("%d");
    }

    // Today's distance (ActivityMonitor.Info.distance is centimeters) in km,
    // or miles if the device is set to statute units; null if unknown.
    function distanceInUnits(distanceCm as Numeric?) as Float? {
        if (distanceCm == null) {
            return null;
        }
        var isStatute = System.getDeviceSettings().distanceUnits == System.UNIT_STATUTE;
        return distanceCm / (isStatute ? 160934.4 : 100000.0);
    }

    // Today's sunrise / sunset: the watch's own complication first (needs no
    // location), else calculated from the last weather location.
    function sunTime(rise as Boolean) as Time.Moment? {
        var type = rise ? :COMPLICATION_TYPE_SUNRISE : :COMPLICATION_TYPE_SUNSET;
        if (hasComplication(type)) {
            try {
                var value = Complications.getComplication(new Complications.Id(
                    rise ? Complications.COMPLICATION_TYPE_SUNRISE : Complications.COMPLICATION_TYPE_SUNSET)).value;
                if (value instanceof Lang.Float || value instanceof Lang.Double || value instanceof Lang.Long) {
                    value = value.toNumber();
                }
                if (value instanceof Lang.Number) {
                    // Seconds since local midnight (small numbers) or a timestamp
                    return value < 2 * 86400 ? Time.today().add(new Time.Duration(value)) : new Time.Moment(value);
                }
            } catch (e) {
                // complication not available on this watch
            }
        }
        if (hasWeatherSun()) {
            var current = Weather.getCurrentConditions();
            var location = current != null ? current.observationLocationPosition : null;
            if (location != null) {
                return rise ? Weather.getSunrise(location, Time.now()) : Weather.getSunset(location, Time.now());
            }
        }
        return null;
    }

    // "06:42", following the watch's 12/24 h setting (12 h: 0 -> 12)
    function timeText(moment as Time.Moment?) as String {
        if (moment == null) {
            return "--";
        }
        var info = Gregorian.info(moment, Time.FORMAT_SHORT);
        var hour = info.hour as Number;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) { hour = 12; }
        }
        return hour.format("%02d") + ":" + (info.min as Number).format("%02d");
    }
}
