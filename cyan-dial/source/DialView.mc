import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;
import Toybox.WatchUi;
import Toybox.Weather;

// The watch face. The screen is 390 x 390 pixels, the centre is (195, 195).
class DialView extends WatchUi.WatchFace {

    const CYAN = 0x00C8DC;
    const DIM_CYAN = 0x008C9A;   // clock colour when the wrist is down
    const WHITE = 0xFFFFFF;
    const PALE = 0xC8C8DC;       // empty battery segments

    var timeFont = null;
    var smallFont = null;
    var isSleeping = false;

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc) {
        timeFont = WatchUi.loadResource(Rez.Fonts.TimeFont);
        smallFont = WatchUi.loadResource(Rez.Fonts.SmallFont);
    }

    // Wrist down: the watch goes into low power mode
    function onEnterSleep() {
        isSleeping = true;
        WatchUi.requestUpdate();
    }

    // Wrist up again
    function onExitSleep() {
        isSleeping = false;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        if (isSleeping) {
            drawSleepClock(dc);
            return;
        }

        drawDateAndWeather(dc);
        drawHeartRate(dc);
        drawText(dc, 195, 192, timeFont, getTimeText(), CYAN);
        drawBattery(dc);
        drawActivity(dc);
        drawWeight(dc);
    }

    // ---------- Clock ----------

    function getTimeText() {
        var clock = System.getClockTime();
        var minutes = clock.min.format("%02d");
        if (System.getDeviceSettings().is24Hour) {
            return clock.hour.format("%02d") + ":" + minutes;
        }
        var hour = clock.hour % 12;
        if (hour == 0) {
            hour = 12;
        }
        return hour.format("%d") + ":" + minutes;
    }

    // Wrist down (always-on screen): only a dim clock in the middle.
    // Every other pixel row is blacked out, and the rows swap each minute,
    // so no pixel stays lit for more than one minute (protects the screen from burn-in).
    function drawSleepClock(dc) {
        drawText(dc, 195, 128, smallFont, getDateText(), PALE);
        drawText(dc, 195, 195, timeFont, getTimeText(), DIM_CYAN);

        if (dc has :setAntiAlias) {
            dc.setAntiAlias(false);   // keep the black lines exactly 1 pixel thin
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        var firstRow = 114 + System.getClockTime().min % 2;
        for (var y = firstRow; y < 230; y += 2) {
            dc.drawLine(40, y, 350, y);
        }
    }

    // ---------- Date ----------

    // For example "Tue 8 Dec"
    function getDateText() {
        var weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        var today = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var weekdayNumber = today.day_of_week as Number;   // 1 = Sunday
        var monthNumber = today.month as Number;
        return weekdays[weekdayNumber - 1] + " " + today.day.format("%d") + " " + months[monthNumber - 1];
    }

    // ---------- Date and weather on one line ----------
    // Looks like:  Tue 8 Dec  |  (cloud) 12°

    function drawDateAndWeather(dc) {
        var y = 85;
        var gap = 14;         // space on each side of the divider line
        var iconWidth = 26;
        var dateText = getDateText();
        var temperatureText = "--";
        var condition = -1;
        var weather = Weather.getCurrentConditions();
        if (weather != null) {
            if (weather.temperature != null) {
                // Always Celsius
                temperatureText = Math.round(weather.temperature.toFloat()).toNumber().format("%d");
            }
            if (weather.condition != null) {
                condition = weather.condition;
            }
        }
        if (temperatureText != "--") {
            temperatureText = temperatureText + "°";
        }

        // Measure everything so the whole line can be centred
        var dateWidth = dc.getTextWidthInPixels(dateText, smallFont);
        var temperatureWidth = dc.getTextWidthInPixels(temperatureText, smallFont);
        var totalWidth = dateWidth + gap + 2 + gap + iconWidth + 6 + temperatureWidth;
        var x = 195 - totalWidth / 2;

        var leftMiddle = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, smallFont, dateText, leftMiddle);
        x = x + dateWidth + gap;

        // Thin divider line
        dc.setColor(DIM_CYAN, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(x, y - 10, 2, 20);
        x = x + 2 + gap;

        drawWeatherIcon(dc, x + iconWidth / 2, y - 3, condition);
        x = x + iconWidth + 6;

        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, smallFont, temperatureText, leftMiddle);
    }

    function drawWeatherIcon(dc, x, y, condition) {
        var sunny = [Weather.CONDITION_CLEAR, Weather.CONDITION_MOSTLY_CLEAR, Weather.CONDITION_FAIR];
        var partlyCloudy = [Weather.CONDITION_PARTLY_CLOUDY, Weather.CONDITION_PARTLY_CLEAR, Weather.CONDITION_THIN_CLOUDS];
        var rain = [Weather.CONDITION_RAIN, Weather.CONDITION_LIGHT_RAIN, Weather.CONDITION_HEAVY_RAIN,
                    Weather.CONDITION_SHOWERS, Weather.CONDITION_LIGHT_SHOWERS, Weather.CONDITION_HEAVY_SHOWERS,
                    Weather.CONDITION_SCATTERED_SHOWERS, Weather.CONDITION_CHANCE_OF_SHOWERS,
                    Weather.CONDITION_CLOUDY_CHANCE_OF_RAIN, Weather.CONDITION_DRIZZLE,
                    Weather.CONDITION_FREEZING_RAIN, Weather.CONDITION_UNKNOWN_PRECIPITATION];
        var snow = [Weather.CONDITION_SNOW, Weather.CONDITION_LIGHT_SNOW, Weather.CONDITION_HEAVY_SNOW,
                    Weather.CONDITION_RAIN_SNOW, Weather.CONDITION_LIGHT_RAIN_SNOW, Weather.CONDITION_HEAVY_RAIN_SNOW,
                    Weather.CONDITION_WINTRY_MIX, Weather.CONDITION_FLURRIES, Weather.CONDITION_SLEET,
                    Weather.CONDITION_ICE, Weather.CONDITION_ICE_SNOW, Weather.CONDITION_HAIL,
                    Weather.CONDITION_CHANCE_OF_SNOW, Weather.CONDITION_CHANCE_OF_RAIN_SNOW,
                    Weather.CONDITION_CLOUDY_CHANCE_OF_SNOW, Weather.CONDITION_CLOUDY_CHANCE_OF_RAIN_SNOW];
        var storm = [Weather.CONDITION_THUNDERSTORMS, Weather.CONDITION_SCATTERED_THUNDERSTORMS,
                     Weather.CONDITION_CHANCE_OF_THUNDERSTORMS, Weather.CONDITION_TORNADO,
                     Weather.CONDITION_HURRICANE, Weather.CONDITION_TROPICAL_STORM, Weather.CONDITION_SQUALL];

        dc.setColor(CYAN, Graphics.COLOR_TRANSPARENT);
        if (sunny.indexOf(condition) >= 0) {
            drawSun(dc, x, y, 7);
            return;
        }
        if (partlyCloudy.indexOf(condition) >= 0) {
            drawSun(dc, x + 6, y - 6, 5);
            // black edge so the cloud stands out in front of the sun
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            drawCloud(dc, x, y, 2);
            dc.setColor(CYAN, Graphics.COLOR_TRANSPARENT);
        }
        drawCloud(dc, x, y, 0);

        dc.setPenWidth(2);
        if (rain.indexOf(condition) >= 0) {
            for (var i = -1; i <= 1; i++) {
                dc.drawLine(x + i * 6, y + 9, x + i * 6 - 3, y + 15);
            }
        } else if (snow.indexOf(condition) >= 0) {
            for (var i = -1; i <= 1; i++) {
                dc.fillCircle(x + i * 6, y + 12, 2);
            }
        } else if (storm.indexOf(condition) >= 0) {
            dc.fillPolygon([[x + 2, y + 7], [x - 4, y + 14], [x, y + 14], [x - 2, y + 20], [x + 4, y + 12], [x, y + 12]]);
        }
    }

    // Cloud made of three circles and a box. "grow" makes it a bit bigger (used for the black edge).
    function drawCloud(dc, x, y, grow) {
        dc.fillCircle(x - 7, y + 1, 5 + grow);
        dc.fillCircle(x, y - 3, 7 + grow);
        dc.fillCircle(x + 7, y + 1, 5 + grow);
        dc.fillRectangle(x - 7, y + 1, 14, 5 + grow);
    }

    // Sun: a circle with 8 short rays
    function drawSun(dc, x, y, radius) {
        dc.fillCircle(x, y, radius);
        dc.setPenWidth(2);
        for (var i = 0; i < 8; i++) {
            var angle = i * Math.PI / 4;
            var dx = Math.cos(angle);
            var dy = Math.sin(angle);
            dc.drawLine(x + dx * (radius + 2), y + dy * (radius + 2), x + dx * (radius + 5), y + dy * (radius + 5));
        }
    }

    // ---------- Heart rate ----------

    function drawHeartRate(dc) {
        var heartRate = null;
        var activity = Activity.getActivityInfo();
        if (activity != null && activity.currentHeartRate != null) {
            heartRate = activity.currentHeartRate;
        }
        // No live value: use the latest saved one
        if (heartRate == null) {
            var sample = ActivityMonitor.getHeartRateHistory(1, true).next();
            if (sample != null && sample.heartRate != ActivityMonitor.INVALID_HR_SAMPLE) {
                heartRate = sample.heartRate;
            }
        }

        var text = "--";
        if (heartRate != null) {
            text = heartRate.format("%d");
        }
        drawHeart(dc, 152, 145);
        drawText(dc, 210, 147, smallFont, text, WHITE);
    }

    // Heart outline: two half circles on top, a V below
    function drawHeart(dc, x, y) {
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawArc(x - 6, y - 4, 6, Graphics.ARC_COUNTER_CLOCKWISE, 0, 210);
        dc.drawArc(x + 6, y - 4, 6, Graphics.ARC_COUNTER_CLOCKWISE, 330, 180);
        dc.drawLine(x - 11, y - 1, x, y + 11);
        dc.drawLine(x + 11, y - 1, x, y + 11);
    }

    // ---------- Battery ----------

    function drawBattery(dc) {
        var y = 247;
        var battery = System.getSystemStats().battery;   // 0 to 100

        // Bar with 8 segments, centred under the clock.
        // The segments are taller in the middle, so the bar looks like a bulb.
        var heights = [8, 10, 12, 14, 14, 12, 10, 8];
        var segmentWidth = 18;
        var left = 195 - 86;   // the bar is 8 segments x 18 + 7 gaps x 4 = 172 pixels wide
        for (var i = 0; i < 8; i++) {
            var x = left + i * (segmentWidth + 4);
            var top = y - heights[i] / 2;

            // Each segment is 12.5% of the battery. The last one can be partly filled.
            var fill = (battery - i * 12.5) / 12.5;
            if (fill < 0) {
                fill = 0;
            }
            if (fill > 1) {
                fill = 1;
            }
            var fillWidth = Math.round(segmentWidth * fill).toNumber();

            // Empty (pale) segment
            if (fillWidth < segmentWidth) {
                dc.setColor(PALE, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(x, top, segmentWidth, heights[i], 4);
            }
            // Filled (cyan) part, from the left
            if (fillWidth > 0) {
                dc.setClip(x, top, fillWidth, heights[i]);
                dc.setColor(CYAN, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(x, top, segmentWidth, heights[i], 4);
                dc.clearClip();
            }
        }

        // Percent on the right, its right edge just inside the round screen
        dc.setColor(WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(378, y, smallFont, Math.round(battery).toNumber().format("%d") + "%",
                    Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // ---------- Steps, distance, active calories ----------

    function drawActivity(dc) {
        var info = ActivityMonitor.getInfo();
        var steps = "--";
        var distance = "--";
        var calories = "--";

        if (info.steps != null) {
            steps = info.steps.format("%d");
        }
        if (info.distance != null) {
            // distance is in centimetres, always shown in km
            distance = (info.distance / 100000.0).format("%.1f") + "km";
        }
        if (info.calories != null) {
            calories = getActiveCalories(info.calories).format("%d");
        }

        drawColumn(dc, 97, steps);
        drawColumn(dc, 195, distance);
        drawColumn(dc, 293, calories);

        dc.setColor(CYAN, Graphics.COLOR_TRANSPARENT);
        drawFootsteps(dc, 97, 323);
        drawRunner(dc, 195, 323);
        drawFlame(dc, 293, 323);
    }

    // A number with a short white line under it
    function drawColumn(dc, x, text) {
        drawText(dc, x, 285, smallFont, text, WHITE);
        dc.setPenWidth(2);
        dc.drawLine(x - 20, 302, x + 20, 302);
    }

    // The watch only gives total calories (resting + moving).
    // Active calories = total minus the resting calories burned so far today.
    function getActiveCalories(totalCalories) {
        var profile = UserProfile.getProfile();
        if (profile == null || profile.weight == null || profile.height == null || profile.birthYear == null) {
            return totalCalories;
        }
        var now = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var age = now.year - profile.birthYear;
        var weightKg = profile.weight / 1000.0;

        // Resting calories for a whole day (formula used by Garmin)
        var restingPerDay;
        if (profile.gender == UserProfile.GENDER_MALE) {
            restingPerDay = 5.2 - 6.116 * age + 7.628 * profile.height + 12.2 * weightKg;
        } else {
            restingPerDay = -197.6 - 6.116 * age + 7.628 * profile.height + 12.2 * weightKg;
        }
        var minutesToday = now.hour * 60 + now.min;
        var active = totalCalories - restingPerDay * minutesToday / 1440.0;
        if (active < 0) {
            active = 0;
        }
        return Math.round(active).toNumber();
    }

    function drawFootsteps(dc, x, y) {
        dc.fillEllipse(x - 4, y - 1, 3, 5);
        dc.fillCircle(x - 4, y + 7, 2);
        dc.fillEllipse(x + 4, y - 5, 3, 5);
        dc.fillCircle(x + 4, y + 3, 2);
    }

    function drawRunner(dc, x, y) {
        dc.setPenWidth(3);
        dc.fillCircle(x + 3, y - 9, 3);              // head
        dc.drawLine(x + 1, y - 4, x - 2, y + 3);     // body
        dc.drawLine(x - 6, y - 2, x + 1, y - 4);     // back arm
        dc.drawLine(x + 1, y - 4, x + 6, y);         // front arm
        dc.drawLine(x - 2, y + 3, x - 8, y + 6);     // back leg
        dc.drawLine(x - 2, y + 3, x + 3, y + 7);     // front leg
        dc.drawLine(x + 3, y + 7, x + 3, y + 12);
    }

    // Flame with a small black hole inside
    function drawFlame(dc, x, y) {
        dc.fillPolygon([[x, y - 11], [x + 6, y - 3], [x + 7, y + 3], [x + 4, y + 8], [x, y + 10],
                        [x - 4, y + 8], [x - 7, y + 3], [x - 6, y - 3], [x - 3, y]]);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[x, y - 1], [x + 3, y + 4], [x + 2, y + 7], [x - 2, y + 7], [x - 3, y + 4]]);
    }

    // ---------- Body weight ----------

    function drawWeight(dc) {
        var text = "--";
        var profile = UserProfile.getProfile();
        if (profile != null && profile.weight != null) {
            // weight is in grams, always shown in kg
            text = (profile.weight / 1000.0).format("%.1f");
        }
        dc.setColor(CYAN, Graphics.COLOR_TRANSPARENT);
        drawDumbbell(dc, 145, 357);
        drawText(dc, 205, 357, smallFont, text, WHITE);
    }

    function drawDumbbell(dc, x, y) {
        dc.fillRectangle(x - 9, y - 1, 18, 3);     // handle
        dc.fillRectangle(x - 11, y - 7, 4, 15);    // big weights
        dc.fillRectangle(x + 7, y - 7, 4, 15);
        dc.fillRectangle(x - 14, y - 4, 3, 9);     // small weights
        dc.fillRectangle(x + 11, y - 4, 3, 9);
    }

    // ---------- Helper ----------

    function drawText(dc, x, y, font, text, color) {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
