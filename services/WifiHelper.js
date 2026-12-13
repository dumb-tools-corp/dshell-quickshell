.pragma library

// Pure NetworkManager, hotspot, VPN, Tailscale parsing, tooltip formatting, and probe script for WifiState.qml.

var DETAILS_PROBE_SCRIPT =
    "nmcli -t -f GENERAL.DEVICE,GENERAL.TYPE,GENERAL.STATE,GENERAL.CONNECTION,IP4.ADDRESS,IP4.GATEWAY,CAPABILITIES.SPEED device show 2>/dev/null; " +
    "echo '===SECTION==='; " +
    "nmcli -t -f NAME,UUID,TYPE,ACTIVE connection show 2>/dev/null; " +
    "echo '===SECTION==='; " +
    "hs_state=''; " +
    "if [ -f /run/dshell-hotspot/state.tab ] && [ -f /run/dshell-hotspot/hostapd.pid ]; then " +
    "  hpid=$(cat /run/dshell-hotspot/hostapd.pid 2>/dev/null); " +
    "  if [ -n \"$hpid\" ] && [ -r \"/proc/$hpid/comm\" ] && [ \"$(cat \"/proc/$hpid/comm\" 2>/dev/null)\" = \"hostapd\" ]; then " +
    "    hs_state=$(cat /run/dshell-hotspot/state.tab 2>/dev/null); " +
    "  fi; " +
    "fi; " +
    "if [ -z \"$hs_state\" ]; then " +
    "  hs_state=$(nmcli -t -f NAME,TYPE,DEVICE connection show --active 2>/dev/null | while IFS= read -r line; do " +
    "    [ -z \"$line\" ] && continue; " +
    "    dev=\"${line##*:}\"; rest=\"${line%:*}\"; typ=\"${rest##*:}\"; nm=\"${rest%:*}\"; " +
    "    [ \"$typ\" != \"802-11-wireless\" ] && continue; " +
    "    cname=$(printf '%s' \"$nm\" | sed 's/\\\\:/:/g'); " +
    "    m=$(nmcli -g 802-11-wireless.mode connection show id \"$cname\" 2>/dev/null); " +
    "    if [ \"$m\" = \"ap\" ]; then " +
    "      s=$(nmcli -g 802-11-wireless.ssid connection show id \"$cname\" 2>/dev/null); " +
    "      printf '%s\\t%s\\t%s\\n' \"$cname\" \"$s\" \"$dev\"; break; " +
    "    fi; " +
    "  done); " +
    "fi; " +
    "if [ -n \"$hs_state\" ]; then " +
    "  printf 'STATE\\t%s\\n' \"$hs_state\"; " +
    "  hs_cname=$(printf '%s' \"$hs_state\" | cut -f1); " +
    "  hs_dev=$(printf '%s' \"$hs_state\" | cut -f3); " +
    "  if [ -n \"$hs_dev\" ]; then " +
    "    hs_ip=$(ip -4 -o addr show dev \"$hs_dev\" 2>/dev/null | awk '{split($4,a,\"/\"); print a[1]; exit}'); " +
    "    [ -n \"$hs_ip\" ] && printf 'IP\\t%s\\n' \"$hs_ip\"; " +
    "    hs_ch=$(iw dev \"$hs_dev\" info 2>/dev/null | awk '/channel /{gsub(/[()]/,\"\",$3); print $2, $3; exit}'); " +
    "    [ -n \"$hs_ch\" ] && printf 'CHAN\\t%s\\n' \"$hs_ch\"; " +
    "    iw dev \"$hs_dev\" station dump 2>/dev/null | awk '/^Station /{if(mac!=\"\") printf \"STA\\t%s\\t%s\\n\", mac, sig; mac=$2; sig=\"\"; next} /signal:/{sig=$2} END{if(mac!=\"\") printf \"STA\\t%s\\t%s\\n\", mac, sig}'; " +
    "  fi; " +
    "  if [ \"$hs_cname\" = \"dshell-hotspot-ap0\" ]; then " +
    "    creds=\"${XDG_RUNTIME_DIR:-/tmp}/dshell-hotspot-creds\"; " +
    "    if [ -r \"$creds\" ]; then pw=$(sed -n '3p' \"$creds\" 2>/dev/null); [ -n \"$pw\" ] && printf 'PASS\\t%s\\n' \"$pw\"; fi; " +
    "    [ -r /run/dshell-hotspot/dnsmasq.leases ] && awk '{printf \"LEASE\\t%s\\t%s\\t%s\\n\", tolower($2), $3, $4}' /run/dshell-hotspot/dnsmasq.leases 2>/dev/null; " +
    "  else " +
    "    pw=$(nmcli -s -g 802-11-wireless-security.psk connection show id \"$hs_cname\" 2>/dev/null); " +
    "    [ -n \"$pw\" ] && printf 'PASS\\t%s\\n' \"$pw\"; " +
    "    for lf in /var/lib/NetworkManager/dnsmasq-*.leases; do " +
    "      [ -r \"$lf\" ] && awk '{printf \"LEASE\\t%s\\t%s\\t%s\\n\", tolower($2), $3, $4}' \"$lf\" 2>/dev/null; " +
    "    done; " +
    "  fi; " +
    "fi; " +
    "echo '===SECTION==='; " +
    "if command -v tailscale >/dev/null 2>&1; then tailscale status --json 2>/dev/null || echo '{}'; else echo '__NONE__'; fi; " +
    "echo '===SECTION==='; " +
    "nmcli networking connectivity 2>/dev/null || echo 'unknown'";

function signalGlyph(strength) {
    var s = Number(strength || 0);
    if (s >= 0.75) return "󰤨";
    if (s >= 0.50) return "󰤥";
    if (s >= 0.25) return "󰤢";
    return "󰤟";
}

function formatChannelInfo(channel, band) {
    if (channel <= 0) return "";
    var bandLabel = band === "a" ? "5 GHz" : (band === "bg" ? "2.4 GHz" : "");
    return bandLabel ? ("Ch " + channel + " (" + bandLabel + ")") : ("Ch " + channel);
}

function buildTooltipText(st) {
    var lines = [];
    if (st.wiredConnected) {
        var wMeta = [];
        if (st.wiredIp) wMeta.push(st.wiredIp);
        if (st.wiredSpeed) wMeta.push(st.wiredSpeed);
        lines.push("Wired: " + (st.wiredConnection || st.wiredInterface || "Ethernet")
            + (wMeta.length > 0 ? (" (" + wMeta.join(" · ") + ")") : ""));
    }
    if (st.isConnected) {
        var meta = [Math.round(st.signalStrength * 100) + "%"];
        if (st.wifiIp) meta.push(st.wifiIp);
        lines.push("Wi-Fi: " + st.ssid + " (" + meta.join(" · ") + ")");
    } else if (!st.wiredConnected) {
        lines.push(st.wifiOn ? "Wi-Fi: Disconnected" : "Wi-Fi: Off");
    }
    if (st.captivePortal) {
        lines.push("Sign-in required (Captive Portal)");
    }
    if (st.hotspotActive) {
        var hsLabel = st.hotspotSsid || st.hotspotName || "Active";
        var hsMeta = [];
        hsMeta.push(st.hotspotClientCount === 1 ? "1 client" : (st.hotspotClientCount + " clients"));
        if (st.hotspotConcurrent) hsMeta.push("Concurrent");
        lines.push("Hotspot: " + hsLabel + " (" + hsMeta.join(" · ") + ")");
    }
    if (st.vpnActive) {
        lines.push("VPN: " + st.activeVpnName);
    }
    if (st.tailscaleActive) {
        lines.push("Tailscale: " + (st.tailscaleIp || "Connected")
            + (st.tailscaleExitNode ? (" · Exit " + st.tailscaleExitNode) : ""));
    }
    return lines.join("\n");
}

function isRelevantNmEvent(line) {
    var raw = String(line || "").trim();
    if (raw.length === 0) return false;
    var low = raw.toLowerCase();
    if (/^(veth|docker|br-|virbr|cni|flannel|cali|podman)/.test(low)) return false;
    if (low.indexOf(": veth") >= 0) return false;
    return /\b(connected|disconnected|connecting|unavailable|enabled|disabled|wifi|wi-fi|ap0|vpn|wireguard|tun\d*|tailscale|added|removed|primary connection|connectivity is now)\b/.test(low);
}

function parseHotspotCaps(raw) {
    try {
        var obj = JSON.parse(String(raw || "{}"));
        return {
            hotspotSupportsConcurrent: !!obj.apStaSupported,
            hotspotSameChannelOnly: obj.sameChannelOnly !== false,
            hotspotStaChannel: Number(obj.staChannel || 0) || 0,
            hotspotStaBand: String(obj.staBand || "")
        };
    } catch (e) {
        return {
            hotspotSupportsConcurrent: false,
            hotspotSameChannelOnly: true,
            hotspotStaChannel: 0,
            hotspotStaBand: ""
        };
    }
}

function parseHotspotSection(hotspotText) {
    var hsName = "", hsSsid = "", hsDev = "", hsIp = "", hsBand = "", hsPass = "";
    var hsChan = 0;
    var staList = [];
    var leaseMap = {};
    if (hotspotText.length > 0) {
        var hsLines = hotspotText.split("\n");
        for (var i = 0; i < hsLines.length; i++) {
            var line = hsLines[i];
            if (!line) continue;
            var p = line.split("\t");
            var tag = (p[0] || "").trim();
            if (tag === "STATE") {
                hsName = (p[1] || "").trim();
                hsSsid = (p[2] || "").trim() || hsName;
                hsDev = (p[3] || "").trim();
            } else if (tag === "IP") {
                hsIp = (p[1] || "").trim();
            } else if (tag === "CHAN") {
                var chParts = String(p[1] || "").trim().split(/\s+/);
                var chNum = parseInt(chParts[0] || "0", 10) || 0;
                var freq = parseFloat(chParts[1] || "0") || 0;
                if (chNum > 0) {
                    hsChan = chNum;
                    hsBand = (freq >= 4900 || chNum > 14) ? "a" : "bg";
                }
            } else if (tag === "PASS") {
                hsPass = p.slice(1).join("\t").trim();
            } else if (tag === "STA") {
                var mac = (p[1] || "").trim().toLowerCase();
                var sig = (p[2] || "").trim();
                if (mac.length > 0) staList.push({ mac: mac, signal: sig });
            } else if (tag === "LEASE") {
                var lmac = (p[1] || "").trim().toLowerCase();
                var ip = (p[2] || "").trim();
                var host = (p[3] || "").trim();
                if (lmac.length > 0) {
                    leaseMap[lmac] = {
                        ip: ip,
                        host: (host && host !== "*") ? host : ""
                    };
                }
            }
        }
    }
    var clients = [];
    for (var j = 0; j < staList.length; j++) {
        var st = staList[j];
        var lease = leaseMap[st.mac];
        clients.push({
            mac: st.mac,
            ip: lease ? lease.ip : "",
            host: lease ? lease.host : "",
            signal: st.signal
        });
    }
    return {
        active: hsName.length > 0,
        name: hsName,
        ssid: hsSsid,
        device: hsDev,
        ip: hsIp,
        channel: hsChan,
        band: hsBand,
        password: hsPass,
        clients: clients
    };
}

function parseDevicesSection(devText, hsDev) {
    var wConn = false, wIf = "", wName = "", wIp = "", wGw = "", wSpd = "";
    var wifiAddr = "", wifiSpd = "";
    var blocks = devText.trim().split(/\n\s*\n/);
    for (var i = 0; i < blocks.length; i++) {
        var lines = blocks[i].split("\n");
        var dev = "", type = "", state = "", conn = "", ip4 = "", gw = "", spd = "";
        for (var j = 0; j < lines.length; j++) {
            var ln = lines[j];
            var idx = ln.indexOf(":");
            if (idx < 0) continue;
            var k = ln.slice(0, idx).trim();
            var v = ln.slice(idx + 1).trim();
            if (k === "GENERAL.DEVICE") dev = v;
            else if (k === "GENERAL.TYPE") type = v;
            else if (k === "GENERAL.STATE") state = v;
            else if (k === "GENERAL.CONNECTION") conn = (v === "--" ? "" : v);
            else if (k.indexOf("IP4.ADDRESS") === 0 && !ip4) ip4 = v.split("/")[0];
            else if (k === "IP4.GATEWAY" && v !== "--") gw = v;
            else if (k === "CAPABILITIES.SPEED" && v !== "unknown" && v !== "--") spd = v;
        }
        var connected = state.indexOf("100") === 0
            || (state.indexOf("connected") !== -1 && state.indexOf("disconnected") === -1);
        if (!connected) continue;

        if (type === "ethernet" || type === "bridge" || type === "bond") {
            if (!wConn) {
                wConn = true;
                wIf = dev;
                wName = conn || dev;
                wIp = ip4;
                wGw = gw;
                wSpd = spd;
            }
        } else if (type === "wifi") {
            if (dev !== "ap0" && (hsDev.length === 0 || dev !== hsDev)) {
                wifiAddr = ip4;
                wifiSpd = spd;
            }
        }
    }
    return {
        wiredConnected: wConn,
        wiredInterface: wIf,
        wiredConnection: wName,
        wiredIp: wIp,
        wiredGateway: wGw,
        wiredSpeed: wSpd,
        wifiIp: wifiAddr,
        wifiSpeed: wifiSpd
    };
}

function parseVpnSection(connText) {
    var vpns = [];
    var activeVpn = "";
    var connLines = connText.trim().split("\n");
    for (var i = 0; i < connLines.length; i++) {
        var line = connLines[i];
        if (!line) continue;
        var parts = line.replace(/\\:/g, "\u0001").split(":").map(function (s) {
            return s.replace(/\u0001/g, ":");
        });
        if (parts.length < 4) continue;
        var name = parts[0];
        var uuid = parts[1];
        var type = parts[2];
        var active = parts[3] === "yes";
        if (type === "vpn" || type === "wireguard") {
            vpns.push({ name: name, uuid: uuid, type: type, active: active });
            if (active && !activeVpn) activeVpn = name;
        }
    }
    vpns.sort(function (a, b) {
        return a.active === b.active ? a.name.localeCompare(b.name) : (a.active ? -1 : 1);
    });
    return { connections: vpns, active: activeVpn.length > 0, activeName: activeVpn };
}

function parseTailscaleSection(tsText) {
    var empty = { available: false, active: false, ip: "", exitNode: "", exitNodes: [], activeExitNodeId: "" };
    if (tsText === "__NONE__" || tsText.length === 0) return empty;
    try {
        var ts = JSON.parse(tsText);
        var running = String(ts.BackendState || "") === "Running";
        var ips = (ts.Self && Array.isArray(ts.Self.TailscaleIPs)) ? ts.Self.TailscaleIPs : [];
        var tsIp = running && ips.length > 0 ? String(ips[0]) : "";
        var exitLabel = "";
        var activeId = "";
        var exitNodes = [];
        var statusExitId = (running && ts.ExitNodeStatus && ts.ExitNodeStatus.ID)
            ? String(ts.ExitNodeStatus.ID)
            : "";
        var peers = ts.Peer || {};
        for (var k in peers) {
            var p = peers[k];
            if (!p) continue;
            var pid = String(p.ID || "");
            var pip = (Array.isArray(p.TailscaleIPs) && p.TailscaleIPs.length > 0)
                ? String(p.TailscaleIPs[0])
                : "";
            var plabel = String(p.HostName || p.DNSName || pip || pid || "Exit node")
                .replace(/\.$/, "")
                .split(".")[0];
            var isActive = running && (p.ExitNode === true || (statusExitId.length > 0 && pid === statusExitId));
            if (p.ExitNodeOption === true || isActive) {
                exitNodes.push({
                    id: pid,
                    label: plabel,
                    ip: pip,
                    online: p.Online !== false,
                    active: isActive
                });
            }
            if (isActive) {
                activeId = pid;
                exitLabel = plabel;
            }
        }
        if (running && statusExitId.length > 0 && !exitLabel) {
            activeId = statusExitId;
            exitLabel = "Active";
        }
        exitNodes.sort(function (a, b) {
            if (a.active !== b.active) return a.active ? -1 : 1;
            if (a.online !== b.online) return a.online ? -1 : 1;
            return a.label.localeCompare(b.label);
        });
        return {
            available: true,
            active: running,
            ip: tsIp,
            exitNode: exitLabel,
            exitNodes: exitNodes,
            activeExitNodeId: activeId
        };
    } catch (e) {
        return { available: true, active: false, ip: "", exitNode: "", exitNodes: [], activeExitNodeId: "" };
    }
}

function parseDetails(raw) {
    var sections = String(raw || "").split("===SECTION===");
    var devText = sections[0] || "";
    var connText = sections[1] || "";
    var hotspotText = (sections[2] || "").trim();
    var tsText = (sections[3] || "").trim();
    var connState = (sections[4] || "").trim().toLowerCase();

    var hs = parseHotspotSection(hotspotText);
    var devs = parseDevicesSection(devText, hs.device);
    var vpn = parseVpnSection(connText);
    var ts = parseTailscaleSection(tsText);

    return {
        hotspot: hs,
        devices: devs,
        vpn: vpn,
        tailscale: ts,
        connectivityState: connState || "unknown",
        captivePortal: connState === "portal"
    };
}

// Apply a parsed details payload onto the WifiState singleton. Kept here so
// WifiState.qml stays lean while the field mapping lives next to the parser.
function applyDetails(root, res) {
    var hs = res.hotspot || {};
    root.hotspotActive = hs.active;
    root.hotspotName = hs.name;
    root.hotspotSsid = hs.ssid;
    root.hotspotDevice = hs.device;
    root.hotspotIp = hs.ip;
    root.hotspotChannel = hs.channel;
    root.hotspotBand = hs.band;
    root.hotspotPassword = hs.password;
    root.hotspotClients = hs.clients;

    var dev = res.devices || {};
    root.wiredConnected = dev.wiredConnected;
    root.wiredInterface = dev.wiredInterface;
    root.wiredConnection = dev.wiredConnection;
    root.wiredIp = dev.wiredIp;
    root.wiredGateway = dev.wiredGateway;
    root.wiredSpeed = dev.wiredSpeed;
    root.wifiIp = dev.wifiIp;
    root.wifiSpeed = dev.wifiSpeed;

    var vpn = res.vpn || {};
    root.vpnConnections = vpn.connections;
    root.vpnActive = vpn.active;
    root.activeVpnName = vpn.activeName;

    var ts = res.tailscale || {};
    root.tailscaleAvailable = ts.available;
    root.tailscaleActive = ts.active;
    root.tailscaleIp = ts.ip;
    root.tailscaleExitNode = ts.exitNode;
    root.tailscaleExitNodes = ts.exitNodes;
    root.activeExitNodeId = ts.activeExitNodeId;

    root.connectivityState = res.connectivityState;
    root.captivePortal = res.captivePortal;
}
