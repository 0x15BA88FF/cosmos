pragma Singleton

import QtQuick

QtObject {
    readonly property color warn: "#ffb020"
    readonly property color crit: "#ff3b3b"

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
