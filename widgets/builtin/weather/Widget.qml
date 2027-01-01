import QtQuick
import QtQuick.Layouts

// Migrated Weather desktop widget using capability-gated `widgetApi.httpGet` + SQLite `widget_kv`.
// Zero direct XMLHttpRequest / Config / RuntimeState imports.
Item {
    id: root

    property var widgetApi: null
    property var widgetMeta: null

    readonly property var th: (widgetApi && widgetApi.theme) ? widgetApi.theme : ({
        foreground: "#eaeaea",
        surface: "#18181b",
        surface_variant: "#27272a",
        on_surface_variant: "#a1a1aa",
        primary: "#60a5fa",
        secondary: "#818cf8",
        warning: "#f59e0b",
        on_warning: "#09090b",
        outline: "#71717a",
        outline_variant: "#3f3f46",
        fontFamily: "monospace",
        fontSize: 12,
        fontSizeSmall: 11,
        cornerRadius: 0
    })

    readonly property int _rev: widgetApi ? widgetApi.revision : 0
    readonly property bool hasNet: { const _r = _rev; return widgetApi ? widgetApi.hasPermission("network") : false; }
    readonly property bool liveActive: widgetApi ? !!widgetApi.liveActive : false
    readonly property bool isCompact: widgetApi ? !!widgetApi.isCompact : false
    readonly property bool isWide: widgetApi ? !!widgetApi.isWide : false
    readonly property bool showExpandedDetails: widgetApi ? (!!widgetApi.expanded || !!widgetApi.isTall) : false

    readonly property string city: {
        const _r = _rev;
        return widgetApi ? String(widgetApi.getSetting("city", "") || "").trim() : "";
    }
    readonly property string units: {
        const _r = _rev;
        return widgetApi ? String(widgetApi.getSetting("units", "c") || "c").toLowerCase() : "c";
    }
    readonly property string unitSuffix: units === "f" ? "°F" : "°C"
    readonly property int cacheTtlMs: 1200000 // 20 min
    readonly property string cacheSignature: city.toLowerCase() + "|" + units

    // Refresh button in WidgetFrame header
    readonly property string headerActionText: hasNet ? "Refresh" : ""
    function onHeaderAction() {
        fetchWeather();
    }

    property bool loading: false
    property string errorText: ""
    property bool errorDenied: false
    property string locationName: ""
    property string tempText: "--"
    property string feelsLikeText: "--"
    property string conditionText: "Loading weather…"
    property string glyph: "cloud"
    property string humidityText: "--"
    property string windText: "--"
    property string uvText: "--"
    property var forecastDays: []
    property string updatedAt: ""
    property string _lastSig: ""
    property double _lastFetchMs: 0
    property string _lastFetchSig: ""

    function alpha(c, a) {
        return widgetApi ? widgetApi.alpha(c, a) : c;
    }

    function syncHydration() {
        if (!widgetApi) return;
        widgetApi.setAsync(true);
        widgetApi.setHasData(tempText !== "--" && errorText.length === 0);
    }

    function weatherGlyph(code) {
        const c = Number(code) || 0;
        if (c === 113) return "sun";
        if (c === 116) return "cloud-sun";
        if (c === 119 || c === 122) return "cloud";
        if (c === 143 || c === 248 || c === 260) return "cloud-fog";
        if (c === 176 || c === 263 || c === 266 || c === 293 || c === 296 || c === 353) return "cloud-rain";
        if (c === 299 || c === 302 || c === 305 || c === 308 || c === 356 || c === 359) return "cloud-rain";
        if (c === 200 || c === 386 || c === 389 || c === 392 || c === 395) return "cloud-lightning";
        if (c === 179 || c === 227 || c === 230 || (c >= 320 && c <= 338) || c === 368 || c === 371) return "snowflake";
        return "cloud";
    }

    function shortDayName(isoDate, idx) {
        if (idx === 0) return "Today";
        const parts = String(isoDate || "").split("-");
        if (parts.length !== 3) return isoDate;
        const d = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
        return Qt.formatDate(d, "ddd");
    }

    function applySnapshot(snap) {
        if (!snap || typeof snap !== "object") return false;
        root.tempText = String(snap.tempText || "--");
        root.feelsLikeText = String(snap.feelsLikeText || "--");
        root.conditionText = String(snap.conditionText || "Clear");
        root.glyph = String(snap.glyph || "cloud");
        root.humidityText = String(snap.humidityText || "--");
        root.windText = String(snap.windText || "--");
        root.uvText = String(snap.uvText || "--");
        root.locationName = String(snap.locationName || "");
        root.forecastDays = Array.isArray(snap.forecastDays) ? snap.forecastDays : [];
        root.updatedAt = String(snap.updatedAt || "");
        root.errorText = "";
        root.errorDenied = false;
        root.syncHydration();
        return true;
    }

    function hydrateAndMaybeFetch(force) {
        if (!widgetApi || (!force && !liveActive)) return;
        const now = Date.now();
        let hitFresh = false;
        if (root._lastFetchSig === root.cacheSignature && root._lastFetchMs > 0
                && (now - root._lastFetchMs) >= 0 && (now - root._lastFetchMs) < root.cacheTtlMs) {
            hitFresh = true;
        }
        const cached = widgetApi.getData("cache", null);
        if (cached && typeof cached === "object" && cached.sig === root.cacheSignature && cached.snap) {
            applySnapshot(cached.snap);
            const age = now - (Number(cached.ts) || 0);
            if (age >= 0 && age < root.cacheTtlMs) hitFresh = true;
        }
        if (force || !hitFresh) {
            fetchWeather();
        }
    }

    function fetchWeather() {
        if (!widgetApi || root.loading) return;
        if (!root.hasNet) {
            root.errorText = "Network permission disabled";
            root.errorDenied = true;
            root.syncHydration();
            return;
        }
        root.loading = true;
        root.errorText = "";
        root.errorDenied = false;
        const url = "https://wttr.in/" + encodeURIComponent(root.city) + "?format=j1";
        widgetApi.httpGet(url, function (res) {
            root.loading = false;
            if (!res || !res.ok) {
                root.errorDenied = !!(res && res.denied);
                root.errorText = (res && res.error) ? String(res.error) : ("Offline (HTTP " + ((res && res.status) || 0) + ")");
                root.syncHydration();
                return;
            }
            try {
                const data = JSON.parse(String(res.body || "{}"));
                const cur = (data.current_condition && data.current_condition[0]) ? data.current_condition[0] : null;
                if (!cur) {
                    root.errorText = "No weather data";
                    root.syncHydration();
                    return;
                }
                const useF = root.units === "f";
                const area = (data.nearest_area && data.nearest_area[0]) ? data.nearest_area[0] : null;
                const cityVal = area && area.areaName && area.areaName[0] ? area.areaName[0].value : "";
                const countryVal = area && area.country && area.country[0] ? area.country[0].value : "";
                const days = Array.isArray(data.weather) ? data.weather.slice(0, 3) : [];
                const snap = {
                    tempText: (useF ? cur.temp_F : cur.temp_C) + root.unitSuffix,
                    feelsLikeText: (useF ? cur.FeelsLikeF : cur.FeelsLikeC) + root.unitSuffix,
                    conditionText: (cur.weatherDesc && cur.weatherDesc[0] && cur.weatherDesc[0].value)
                        ? String(cur.weatherDesc[0].value).trim()
                        : "Clear",
                    glyph: root.weatherGlyph(cur.weatherCode),
                    humidityText: String(cur.humidity || "--") + "%",
                    windText: useF
                        ? (String(cur.windspeedMiles || "--") + " mph")
                        : (String(cur.windspeedKmph || "--") + " km/h"),
                    uvText: "UV " + String(cur.uvIndex || "--"),
                    locationName: root.city.length > 0
                        ? root.city
                        : (cityVal ? (cityVal + (countryVal ? ", " + countryVal : "")) : "Local"),
                    forecastDays: days.map((d, idx) => {
                        const midday = (Array.isArray(d.hourly) && d.hourly.length > 4)
                            ? d.hourly[4]
                            : (Array.isArray(d.hourly) && d.hourly[0] ? d.hourly[0] : {});
                        return {
                            label: root.shortDayName(d.date, idx),
                            glyph: root.weatherGlyph(midday.weatherCode),
                            maxT: (useF ? d.maxtempF : d.maxtempC) + "°",
                            minT: (useF ? d.mintempF : d.mintempC) + "°",
                            rain: String(midday.chanceofrain || "0") + "%"
                        };
                    }),
                    updatedAt: Qt.formatTime(new Date(), "HH:mm")
                };
                root.applySnapshot(snap);
                const nowMs = Date.now();
                root._lastFetchMs = nowMs;
                root._lastFetchSig = root.cacheSignature;
                widgetApi.setData("cache", { sig: root.cacheSignature, ts: nowMs, snap: snap });
            } catch (e) {
                root.errorText = "Parse error";
                root.syncHydration();
            }
        });
    }

    Timer {
        id: hydrateDeferTimer
        interval: 0
        repeat: false
        onTriggered: if (root.liveActive) root.hydrateAndMaybeFetch(false)
    }

    onWidgetApiChanged: {
        root._lastSig = root.cacheSignature;
        if (liveActive) hydrateDeferTimer.restart();
    }
    onLiveActiveChanged: if (liveActive) hydrateDeferTimer.restart()
    onCacheSignatureChanged: {
        if (widgetApi && root._lastSig.length > 0 && root.cacheSignature !== root._lastSig) {
            root._lastSig = root.cacheSignature;
            hydrateAndMaybeFetch(true);
        } else {
            root._lastSig = root.cacheSignature;
        }
    }
    onHasNetChanged: if (hasNet && liveActive) hydrateAndMaybeFetch(false)

    Timer {
        interval: 60000
        running: root.liveActive
        repeat: true
        onTriggered: root.hydrateAndMaybeFetch(false)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                text: root.widgetApi ? root.widgetApi.icon(root.glyph) : ""
                color: root.th.primary
                font.family: root.widgetApi ? root.widgetApi.iconFontFor(root.glyph) : root.th.fontFamily
                font.pixelSize: root.isCompact ? 34 : 42
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text {
                        text: root.tempText
                        color: root.th.foreground
                        font.family: root.th.fontFamily
                        font.pixelSize: root.isCompact ? 24 : 30
                        font.bold: true
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        visible: root.updatedAt.length > 0 && root.isWide
                        text: root.updatedAt
                        color: root.th.outline
                        font.family: root.th.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.errorText.length > 0 ? root.errorText : root.conditionText
                    elide: Text.ElideRight
                    color: root.errorText.length > 0 ? root.th.warning : root.th.on_surface_variant
                    font.family: root.th.fontFamily
                    font.pixelSize: root.th.fontSizeSmall
                }

                RowLayout {
                    visible: root.locationName.length > 0 && !root.errorDenied
                    Layout.fillWidth: true
                    spacing: 4
                    Text {
                        text: root.widgetApi ? root.widgetApi.icon("map-pin") : ""
                        color: root.th.outline
                        font.family: root.widgetApi ? root.widgetApi.iconFontFor("map-pin") : root.th.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.locationName
                        elide: Text.ElideRight
                        color: root.th.outline
                        font.family: root.th.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                    }
                }

                Rectangle {
                    visible: root.errorDenied
                    implicitWidth: wpLbl.implicitWidth + 12
                    implicitHeight: 22
                    radius: root.th.cornerRadius
                    color: root.th.warning
                    Text {
                        id: wpLbl
                        anchors.centerIn: parent
                        text: "Manage Permissions"
                        color: root.th.on_warning
                        font.family: root.th.fontFamily
                        font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                        font.bold: true
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.widgetApi) root.widgetApi.openPermissions()
                    }
                }
            }
        }

        // Metric pills strip
        RowLayout {
            visible: (root.isWide || root.showExpandedDetails) && root.errorText.length === 0
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: [
                    { icon: "thermometer", val: root.feelsLikeText },
                    { icon: "droplets", val: root.humidityText },
                    { icon: "wind", val: root.windText }
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: (root.th.controlRadius !== undefined ? root.th.controlRadius : (root.th.cornerRadius || 0))
                    color: root.alpha(root.th.surface_variant, 0.72)
                    border.width: 1
                    border.color: root.alpha(root.th.outline_variant, 0.7)

                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            text: root.widgetApi ? root.widgetApi.icon(String(parent.parent.modelData.icon)) : ""
                            color: root.th.secondary
                            font.family: root.widgetApi ? root.widgetApi.iconFontFor(String(parent.parent.modelData.icon)) : root.th.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(11) : 11)
                        }
                        Text {
                            text: parent.parent.modelData.val
                            color: root.th.foreground
                            font.family: root.th.fontFamily
                            font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                        }
                    }
                }
            }
        }

        // 3-Day Forecast strip
        ColumnLayout {
            visible: root.showExpandedDetails && root.forecastDays.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: root.th.outline_variant
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6

                Repeater {
                    model: root.forecastDays
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: (root.th.cardRadius !== undefined ? root.th.cardRadius : (root.th.cornerRadius || 0))
                        color: root.alpha(root.th.surface_variant, 0.65)
                        border.width: 1
                        border.color: root.alpha(root.th.outline_variant, 0.75)

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 6
                            spacing: 2

                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: String(parent.parent.modelData.label || "")
                                color: root.th.on_surface_variant
                                font.family: root.th.fontFamily
                                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                                font.bold: true
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: root.widgetApi ? root.widgetApi.icon(String(parent.parent.modelData.glyph || "cloud")) : ""
                                color: root.th.primary
                                font.family: root.widgetApi ? root.widgetApi.iconFontFor(String(parent.parent.modelData.glyph || "cloud")) : root.th.fontFamily
                                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(20) : 20)
                            }
                            Text {
                                Layout.alignment: Qt.AlignHCenter
                                text: String(parent.parent.modelData.maxT || "") + " / " + String(parent.parent.modelData.minT || "")
                                color: root.th.foreground
                                font.family: root.th.fontFamily
                                font.pixelSize: (root.widgetApi ? root.widgetApi.sf(10) : 10)
                            }
                            RowLayout {
                                id: rainRow
                                readonly property var dayData: parent && parent.parent ? parent.parent.modelData : null
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 3
                                Text {
                                    text: root.widgetApi ? root.widgetApi.icon("droplets") : ""
                                    color: root.th.outline
                                    font.family: root.widgetApi ? root.widgetApi.iconFontFor("droplets") : root.th.fontFamily
                                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                                }
                                Text {
                                    text: String(rainRow.dayData ? (rainRow.dayData.rain || "0%") : "0%")
                                    color: root.th.outline
                                    font.family: root.th.fontFamily
                                    font.pixelSize: (root.widgetApi ? root.widgetApi.sf(9) : 9)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
