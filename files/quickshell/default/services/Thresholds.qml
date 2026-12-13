pragma Singleton

import QtQuick

import "../config"

// Where a metric stops being fine. The thresholds are the numbers; the
// colours are the theme's.
//
// `warn` and `crit` were `#ffb020` and `#ff3b3b` here, which made this file
// a third palette nobody knew about — a gauge went amber at 75% in a shade
// that existed nowhere else in the shell and followed no theme. They are the
// ordinary warning and danger accents now, so a gauge crossing a threshold
// goes the same colour as every other warning on the screen.
QtObject {
    readonly property color warn: Config.warningColor
    readonly property color crit: Config.dangerColor

    function color(value, base) {
        return value >= 90 ? crit : value >= 75 ? warn : base;
    }

    // The terminal 100% state is deliberately steady rather than pulsing.
    function glow(value) {
        const rounded = Math.round(value);
        return rounded >= 90 && rounded < 100;
    }

    function tempColor(celsius, base) {
        return celsius >= 85 ? crit : celsius >= 70 ? warn : base;
    }

    function batteryColor(percent, charging, base) {
        return charging ? base : percent <= 10 ? crit : percent <= 20 ? warn : base;
    }
}
