pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."

// Native blue-light filter: uses hyprsunset if installed, otherwise applies
// Hyprland's built-in GLSL screen_shader with zero external dependencies.
Singleton {
    id: root

    readonly property bool enabled: Config.nightLightEnabled
    readonly property string temp: Config.nightLightTemp

    function parseKelvin(t) {
        const m = String(t || "").trim().match(/^(\d{4})k?$/i);
        if (!m) return 3400;
        const n = parseInt(m[1], 10);
        if (isNaN(n)) return 3400;
        return Math.max(2000, Math.min(6500, n));
    }

    Timer {
        id: applyTimer
        interval: 50
        repeat: false
        onTriggered: root._applyNow()
    }

    function _applyNow() {
        const kelvin = String(root.parseKelvin(root.temp));
        if (root.enabled) {
            Quickshell.execDetached([Config.helperBin, "nightlight", "on", kelvin]);
        } else {
            Quickshell.execDetached([Config.helperBin, "nightlight", "off"]);
        }
    }

    function apply() {
        applyTimer.restart();
    }

    function toggle() {
        Config.set("nightLightEnabled", !Config.nightLightEnabled);
    }

    function setEnabled(on) {
        Config.set("nightLightEnabled", !!on);
    }

    function setTemp(t) {
        const m = String(t || "").trim().match(/^(\d{4})k?$/i);
        if (!m) return;
        const k = parseInt(m[1], 10);
        if (isNaN(k) || k < 2000 || k > 6500) return;
        Config.set("nightLightTemp", String(k) + "K");
    }

    Connections {
        target: Config
        function onNightLightEnabledChanged() { if (Config.isLoaded) root.apply(); }
        function onNightLightTempChanged() { if (Config.isLoaded && Config.nightLightEnabled) root.apply(); }
        function onIsLoadedChanged() { if (Config.isLoaded && Config.nightLightEnabled) root.apply(); }
    }
}
