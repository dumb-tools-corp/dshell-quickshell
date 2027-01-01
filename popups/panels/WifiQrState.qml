import QtQuick
import Quickshell
import Quickshell.Io
import "../.."

// Inline Wi-Fi / Hotspot QR Code Share controller state & animation
// (extracted from WifiPanel.qml).
QtObject {
    id: qrState

    property bool active: false
    property bool qrOpen: false
    property bool qrLoading: false
    property string qrTargetConn: ""
    property string qrSsid: ""
    property string qrPassword: ""
    property string qrSvgUri: ""
    property string qrError: ""
    property bool qrShowPass: false
    property var qrCache: ({})
    property real qrReveal: qrOpen ? 1.0 : 0.0

    // When screen recording or screen sharing is active, show a local decoy QR
    // (https://www.youtube.com/watch?v=dQw4w9WgXcQ) and suppress Wi-Fi credentials.
    readonly property bool screenRecorded: ShellState.recording
        || (Array.isArray(ShellState.screenShareApps) && ShellState.screenShareApps.length > 0)
        || PrivacyMonitor.screenActive
    readonly property string decoyQrUri: "file://" + Quickshell.shellPath("assets/qr-rickroll.svg")
    readonly property string effectiveQrSvgUri: qrState.screenRecorded ? qrState.decoyQrUri : qrState.qrSvgUri

    onScreenRecordedChanged: {
        if (qrState.screenRecorded) {
            qrState.qrShowPass = false;
            if (qrProc.running) qrProc.running = false;
            qrState.qrLoading = false;
        } else if (qrState.active && qrState.qrOpen && qrState.qrSvgUri.length === 0) {
            qrState._loadRealQr(qrState.qrTargetConn);
        }
    }

    onActiveChanged: {
        if (!active) {
            qrState.qrOpen = false;
            qrState.qrLoading = false;
            qrState.qrShowPass = false;
            qrState.qrTargetConn = "";
            qrState.qrSsid = "";
            qrState.qrPassword = "";
            qrState.qrSvgUri = "";
            qrState.qrError = "";
            qrState.qrCache = ({});
            if (qrProc.running) qrProc.running = false;
        }
    }

    // Keep qrAnimating true briefly after qrRevealAnim completes so ColumnLayout finishes
    // polishing panel.implicitHeight before PopupSurface re-enables its height Behavior.
    readonly property Timer qrSettleTimer: Timer {
        interval: 64
        repeat: false
    }

    readonly property bool qrAnimating: qrRevealAnim.running || qrSettleTimer.running

    Behavior on qrReveal {
        enabled: qrState.active
        NumberAnimation {
            id: qrRevealAnim
            duration: qrState.qrOpen ? 220 : 240
            easing.type: qrState.qrOpen ? Easing.OutCubic : Easing.InOutCubic
            onRunningChanged: {
                if (running) qrState.qrSettleTimer.stop();
                else if (qrState.active) qrState.qrSettleTimer.restart();
            }
        }
    }

    function _loadRealQr(target) {
        const cacheKey = target.length > 0 ? ("conn:" + target) : ("wifi:" + String(WifiState.ssid || ""));
        const cached = qrState.qrCache && qrState.qrCache[cacheKey];
        if (cached && cached.svgUri) {
            qrState.qrSsid = cached.ssid;
            qrState.qrPassword = cached.password;
            qrState.qrSvgUri = cached.svgUri;
            qrState.qrLoading = false;
            qrState.qrOpen = true;
            return;
        }

        qrState.qrLoading = true;
        qrState.qrSvgUri = "";
        qrState.qrOpen = true;
        if (qrProc.running) qrProc.running = false;
        qrProc.command = target.length > 0
            ? [Config.helperBin, "wifi-qr", target]
            : [Config.helperBin, "wifi-qr"];
        qrTimeoutTimer.restart();
        qrProc.running = true;
    }

    function toggleQr(connName) {
        const target = String(connName || "");
        if (qrState.qrOpen && qrState.qrTargetConn === target) {
            qrState.qrOpen = false;
            return;
        }
        qrState.qrTargetConn = target;
        qrState.qrShowPass = false;
        qrState.qrError = "";

        if (qrState.screenRecorded) {
            qrState.qrLoading = false;
            qrState.qrPassword = "";
            qrState.qrSvgUri = "";
            qrState.qrOpen = true;
            return;
        }

        // Refresh PrivacyMonitor on demand so external CLI screen recorders are also detected.
        PrivacyMonitor.refresh();
        qrState._loadRealQr(target);
    }

    readonly property Timer qrTimeoutTimer: Timer {
        interval: 15000
        repeat: false
        onTriggered: {
            if (qrProc.running) {
                qrProc.running = false;
                qrState.qrLoading = false;
                if (qrState.active) qrState.qrError = "Timed out generating QR code";
            }
        }
    }

    readonly property Process qrProc: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                qrState.qrLoading = false;
                if (!qrState.active) return;
                try {
                    const obj = JSON.parse(String(text || "{}"));
                    if (obj && obj.ok && obj.svgUri) {
                        qrState.qrSsid = String(obj.ssid || "");
                        qrState.qrPassword = String(obj.password || "");
                        qrState.qrSvgUri = String(obj.svgUri || "");
                        qrState.qrError = "";
                        const cacheKey = qrState.qrTargetConn.length > 0
                            ? ("conn:" + qrState.qrTargetConn)
                            : ("wifi:" + String(WifiState.ssid || qrState.qrSsid));
                        const nextCache = Object.assign({}, qrState.qrCache || ({}));
                        nextCache[cacheKey] = {
                            ssid: qrState.qrSsid,
                            password: qrState.qrPassword,
                            svgUri: qrState.qrSvgUri
                        };
                        qrState.qrCache = nextCache;
                    } else {
                        qrState.qrError = String((obj && obj.error) || "Could not read Wi-Fi credentials");
                    }
                } catch (e) {
                    qrState.qrError = "Failed to generate QR code";
                }
            }
        }
        onExited: {
            qrTimeoutTimer.stop();
            qrState.qrLoading = false;
        }
    }
}
