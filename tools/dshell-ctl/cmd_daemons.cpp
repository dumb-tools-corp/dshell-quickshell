#include "commands.hpp"
#include "common.hpp"
#include "json_mini.hpp"
#include "sd_bus_dyn.hpp"

#include <algorithm>
#include <cctype>
#include <chrono>
#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <iostream>
#include <map>
#include <poll.h>
#include <sys/prctl.h>
#include <string>
#include <string_view>
#include <thread>
#include <unistd.h>
#include <utility>
#include <vector>

namespace dshell {
namespace {

volatile std::sig_atomic_t g_daemon_stop = 0;

void on_daemon_signal(int /*sig*/) {
    g_daemon_stop = 1;
}

constexpr const char* kBluezAgentInterface = "org.bluez.Agent1";
constexpr const char* kBluezAgentManagerInterface = "org.bluez.AgentManager1";
constexpr const char* kBluezDeviceInterface = "org.bluez.Device1";
constexpr const char* kDbusPropsInterface = "org.freedesktop.DBus.Properties";
constexpr const char* kBluezService = "org.bluez";
constexpr const char* kBluezAgentPath = "/org/dshell/BluetoothAgent";
constexpr const char* kBluezCapability = "KeyboardDisplay";
constexpr int kBluezRequestTimeoutSec = 60;

void emit_agent_json(const std::string& json) {
    std::cout << json << "\n" << std::flush;
}

std::string fallback_address_from_path(std::string_view device_path) {
    size_t pos = device_path.rfind("dev_");
    if (pos == std::string_view::npos) return "";
    std::string_view tail = device_path.substr(pos + 4);
    if (tail.size() < 17) return "";
    tail = tail.substr(0, 17);
    std::string addr;
    addr.reserve(17);
    for (size_t i = 0; i < 17; ++i) {
        char c = tail[i];
        if ((i % 3) == 2) {
            if (c != '_') return "";
            addr.push_back(':');
        } else {
            if (!std::isxdigit(static_cast<unsigned char>(c))) return "";
            addr.push_back(static_cast<char>(std::toupper(static_cast<unsigned char>(c))));
        }
    }
    return addr;
}

std::pair<std::string, std::string> resolve_device_info(const SdBusApi& api, sd_bus* bus, const std::string& device_path) {
    std::string addr = fallback_address_from_path(device_path);
    std::string alias;
    std::string dev_name;

    sd_bus_error err{};
    sd_bus_message* reply = nullptr;
    int r = api.call_method(
        bus, kBluezService, device_path.c_str(), kDbusPropsInterface, "GetAll",
        &err, &reply, "s", kBluezDeviceInterface
    );
    if (r >= 0 && reply) {
        if (api.message_enter_container(reply, 'a', "{sv}") > 0) {
            while (api.message_enter_container(reply, 'e', "sv") > 0) {
                const char* key = nullptr;
                if (api.message_read_basic(reply, 's', &key) >= 0 && key) {
                    std::string_view k(key);
                    if (k == "Address" || k == "Alias" || k == "Name") {
                        if (api.message_enter_container(reply, 'v', "s") > 0) {
                            const char* val = nullptr;
                            if (api.message_read_basic(reply, 's', &val) >= 0 && val) {
                                if (k == "Address" && *val) addr = val;
                                else if (k == "Alias") alias = trim(val);
                                else if (k == "Name") dev_name = trim(val);
                            }
                            api.message_exit_container(reply);
                        } else {
                            api.message_skip(reply, "v");
                        }
                    } else {
                        api.message_skip(reply, "v");
                    }
                } else {
                    api.message_skip(reply, "v");
                }
                api.message_exit_container(reply);
            }
            api.message_exit_container(reply);
        }
    }
    if (reply) api.message_unref(reply);
    api.error_free(&err);

    std::string name = !dev_name.empty() ? dev_name : alias;
    if (name.empty()) {
        name = !addr.empty() ? addr : "Bluetooth Device";
    }
    return {name, addr};
}

struct PendingAgentReq {
    std::string kind;
    std::string device_path;
    sd_bus_message* msg = nullptr;
    std::chrono::steady_clock::time_point deadline;
};

struct BluezAgentCtx {
    const SdBusApi* api = nullptr;
    sd_bus* bus = nullptr;
    int next_id = 1;
    std::map<int, PendingAgentReq> pending;
    std::map<int, std::string> display_requests;
    std::map<std::string, int> device_display_id;

    int alloc_id() {
        return next_id++;
    }

    void cancel_all(const char* reason, bool notify_ui) {
        std::vector<int> ids;
        ids.reserve(pending.size());
        for (const auto& kv : pending) ids.push_back(kv.first);

        for (int req_id : ids) {
            auto it = pending.find(req_id);
            if (it == pending.end()) continue;
            if (it->second.msg) {
                api->reply_method_errorf(it->second.msg, "org.bluez.Error.Canceled", "%s", reason);
                api->message_unref(it->second.msg);
            }
            pending.erase(it);
            if (notify_ui) {
                emit_agent_json("{\"type\":\"cancel\",\"id\":" + std::to_string(req_id) + "}");
            }
        }

        std::vector<int> disp_ids;
        disp_ids.reserve(display_requests.size());
        for (const auto& kv : display_requests) disp_ids.push_back(kv.first);
        display_requests.clear();
        device_display_id.clear();

        if (notify_ui) {
            for (int req_id : disp_ids) {
                emit_agent_json("{\"type\":\"cancel\",\"id\":" + std::to_string(req_id) + "}");
            }
            if (ids.empty() && disp_ids.empty()) {
                emit_agent_json("{\"type\":\"cancel\",\"id\":0}");
            }
        }
    }

    void check_timeouts() {
        auto now = std::chrono::steady_clock::now();
        std::vector<int> expired;
        for (const auto& kv : pending) {
            if (now >= kv.second.deadline) expired.push_back(kv.first);
        }
        for (int req_id : expired) {
            auto it = pending.find(req_id);
            if (it == pending.end()) continue;
            if (it->second.msg) {
                api->reply_method_errorf(it->second.msg, "org.bluez.Error.Canceled", "Pairing request timed out");
                api->message_unref(it->second.msg);
            }
            pending.erase(it);
            emit_agent_json("{\"type\":\"cancel\",\"id\":" + std::to_string(req_id) + "}");
        }
    }

    void handle_response(const JsonVal& msg) {
        int req_id = static_cast<int>(msg.get_number("id", 0.0));
        bool accept = msg.get_bool("accept", false);
        std::string value = msg.get_string("value", "");

        auto disp_it = display_requests.find(req_id);
        if (disp_it != display_requests.end()) {
            std::string dev_path = std::move(disp_it->second);
            display_requests.erase(disp_it);
            auto dmap_it = device_display_id.find(dev_path);
            if (dmap_it != device_display_id.end() && dmap_it->second == req_id) {
                device_display_id.erase(dmap_it);
            }
            if (!accept && !dev_path.empty()) {
                sd_bus_error err{};
                sd_bus_message* reply = nullptr;
                api->call_method(bus, kBluezService, dev_path.c_str(), kBluezDeviceInterface, "CancelPairing", &err, &reply, "");
                if (reply) api->message_unref(reply);
                api->error_free(&err);
            }
            return;
        }

        auto it = pending.find(req_id);
        if (it == pending.end()) return;
        PendingAgentReq entry = std::move(it->second);
        pending.erase(it);

        if (!entry.msg) return;

        if (!accept) {
            api->reply_method_errorf(entry.msg, "org.bluez.Error.Rejected", "Pairing rejected by user");
            api->message_unref(entry.msg);
            return;
        }

        if (entry.kind == "confirm_passkey" || entry.kind == "authorize") {
            api->reply_method_return(entry.msg, "");
        } else if (entry.kind == "request_pin") {
            std::string pin = trim(value);
            if (pin.empty()) {
                api->reply_method_errorf(entry.msg, "org.bluez.Error.Rejected", "Empty PIN");
            } else {
                api->reply_method_return(entry.msg, "s", pin.c_str());
            }
        } else if (entry.kind == "request_passkey") {
            std::string raw = trim(value);
            bool all_digits = !raw.empty();
            for (char c : raw) {
                if (!std::isdigit(static_cast<unsigned char>(c))) all_digits = false;
            }
            if (!all_digits) {
                api->reply_method_errorf(entry.msg, "org.bluez.Error.Rejected", "Passkey must be numeric");
            } else {
                long long num = std::strtoll(raw.c_str(), nullptr, 10);
                if (num < 0 || num > 999999) {
                    api->reply_method_errorf(entry.msg, "org.bluez.Error.Rejected", "Passkey out of range");
                } else {
                    uint32_t u = static_cast<uint32_t>(num);
                    api->reply_method_return(entry.msg, "u", u);
                }
            }
        } else {
            api->reply_method_errorf(entry.msg, "org.bluez.Error.Rejected", "Unsupported request type");
        }
        api->message_unref(entry.msg);
    }
};

std::string format_passkey6(uint32_t pk) {
    char buf[16];
    std::snprintf(buf, sizeof(buf), "%06u", pk);
    return buf;
}

int on_bluez_agent_method(sd_bus_message* m, void* userdata, sd_bus_error* /*ret_error*/) {
    auto* ctx = static_cast<BluezAgentCtx*>(userdata);
    if (!ctx || !ctx->api) return 0;
    const auto& api = *ctx->api;

    const char* iface = api.message_get_interface(m);
    const char* member = api.message_get_member(m);
    if (!iface || !member || std::string_view(iface) != kBluezAgentInterface) return 0;

    std::string_view meth(member);
    if (meth == "Release") {
        ctx->cancel_all("Agent released", true);
        api.reply_method_return(m, "");
        g_daemon_stop = 1;
        return 1;
    }

    if (meth == "Cancel") {
        ctx->cancel_all("Canceled by BlueZ", true);
        api.reply_method_return(m, "");
        return 1;
    }

    if (meth == "RequestPinCode") {
        const char* dev = nullptr;
        if (api.message_read_basic(m, 'o', &dev) < 0 || !dev) return 0;
        auto [name, addr] = resolve_device_info(api, ctx->bus, dev);
        int req_id = ctx->alloc_id();
        ctx->pending[req_id] = PendingAgentReq{
            "request_pin", dev, api.message_ref(m),
            std::chrono::steady_clock::now() + std::chrono::seconds(kBluezRequestTimeoutSec)
        };
        emit_agent_json(
            "{\"type\":\"request_pin\",\"id\":" + std::to_string(req_id) +
            ",\"device\":\"" + json_escape(name) +
            "\",\"address\":\"" + json_escape(addr) + "\"}"
        );
        return 1;
    }

    if (meth == "DisplayPinCode") {
        const char* dev = nullptr;
        const char* pincode = nullptr;
        if (api.message_read_basic(m, 'o', &dev) < 0 || !dev) return 0;
        if (api.message_read_basic(m, 's', &pincode) < 0 || !pincode) return 0;
        auto [name, addr] = resolve_device_info(api, ctx->bus, dev);
        std::string dev_key(dev);
        int req_id = 0;
        auto it = ctx->device_display_id.find(dev_key);
        if (it == ctx->device_display_id.end()) {
            req_id = ctx->alloc_id();
            ctx->device_display_id[dev_key] = req_id;
        } else {
            req_id = it->second;
        }
        ctx->display_requests[req_id] = dev_key;
        emit_agent_json(
            "{\"type\":\"display_passkey\",\"id\":" + std::to_string(req_id) +
            ",\"device\":\"" + json_escape(name) +
            "\",\"address\":\"" + json_escape(addr) +
            "\",\"passkey\":\"" + json_escape(pincode) + "\",\"entered\":0}"
        );
        api.reply_method_return(m, "");
        return 1;
    }

    if (meth == "RequestPasskey") {
        const char* dev = nullptr;
        if (api.message_read_basic(m, 'o', &dev) < 0 || !dev) return 0;
        auto [name, addr] = resolve_device_info(api, ctx->bus, dev);
        int req_id = ctx->alloc_id();
        ctx->pending[req_id] = PendingAgentReq{
            "request_passkey", dev, api.message_ref(m),
            std::chrono::steady_clock::now() + std::chrono::seconds(kBluezRequestTimeoutSec)
        };
        emit_agent_json(
            "{\"type\":\"request_passkey\",\"id\":" + std::to_string(req_id) +
            ",\"device\":\"" + json_escape(name) +
            "\",\"address\":\"" + json_escape(addr) + "\"}"
        );
        return 1;
    }

    if (meth == "DisplayPasskey") {
        const char* dev = nullptr;
        uint32_t passkey = 0;
        uint16_t entered = 0;
        if (api.message_read_basic(m, 'o', &dev) < 0 || !dev) return 0;
        if (api.message_read_basic(m, 'u', &passkey) < 0) return 0;
        if (api.message_read_basic(m, 'q', &entered) < 0) return 0;
        auto [name, addr] = resolve_device_info(api, ctx->bus, dev);
        std::string dev_key(dev);
        int req_id = 0;
        auto it = ctx->device_display_id.find(dev_key);
        if (it == ctx->device_display_id.end()) {
            req_id = ctx->alloc_id();
            ctx->device_display_id[dev_key] = req_id;
        } else {
            req_id = it->second;
        }
        ctx->display_requests[req_id] = dev_key;
        emit_agent_json(
            "{\"type\":\"display_passkey\",\"id\":" + std::to_string(req_id) +
            ",\"device\":\"" + json_escape(name) +
            "\",\"address\":\"" + json_escape(addr) +
            "\",\"passkey\":\"" + format_passkey6(passkey) +
            "\",\"entered\":" + std::to_string(entered) + "}"
        );
        api.reply_method_return(m, "");
        return 1;
    }

    if (meth == "RequestConfirmation") {
        const char* dev = nullptr;
        uint32_t passkey = 0;
        if (api.message_read_basic(m, 'o', &dev) < 0 || !dev) return 0;
        if (api.message_read_basic(m, 'u', &passkey) < 0) return 0;
        auto [name, addr] = resolve_device_info(api, ctx->bus, dev);
        int req_id = ctx->alloc_id();
        ctx->pending[req_id] = PendingAgentReq{
            "confirm_passkey", dev, api.message_ref(m),
            std::chrono::steady_clock::now() + std::chrono::seconds(kBluezRequestTimeoutSec)
        };
        emit_agent_json(
            "{\"type\":\"confirm_passkey\",\"id\":" + std::to_string(req_id) +
            ",\"device\":\"" + json_escape(name) +
            "\",\"address\":\"" + json_escape(addr) +
            "\",\"passkey\":\"" + format_passkey6(passkey) + "\"}"
        );
        return 1;
    }

    if (meth == "RequestAuthorization") {
        const char* dev = nullptr;
        if (api.message_read_basic(m, 'o', &dev) < 0 || !dev) return 0;
        auto [name, addr] = resolve_device_info(api, ctx->bus, dev);
        int req_id = ctx->alloc_id();
        ctx->pending[req_id] = PendingAgentReq{
            "authorize", dev, api.message_ref(m),
            std::chrono::steady_clock::now() + std::chrono::seconds(kBluezRequestTimeoutSec)
        };
        emit_agent_json(
            "{\"type\":\"authorize\",\"id\":" + std::to_string(req_id) +
            ",\"device\":\"" + json_escape(name) +
            "\",\"address\":\"" + json_escape(addr) + "\",\"uuid\":\"\"}"
        );
        return 1;
    }

    if (meth == "AuthorizeService") {
        const char* dev = nullptr;
        const char* uuid = nullptr;
        if (api.message_read_basic(m, 'o', &dev) < 0 || !dev) return 0;
        if (api.message_read_basic(m, 's', &uuid) < 0 || !uuid) return 0;
        auto [name, addr] = resolve_device_info(api, ctx->bus, dev);
        int req_id = ctx->alloc_id();
        ctx->pending[req_id] = PendingAgentReq{
            "authorize", dev, api.message_ref(m),
            std::chrono::steady_clock::now() + std::chrono::seconds(kBluezRequestTimeoutSec)
        };
        emit_agent_json(
            "{\"type\":\"authorize\",\"id\":" + std::to_string(req_id) +
            ",\"device\":\"" + json_escape(name) +
            "\",\"address\":\"" + json_escape(addr) +
            "\",\"uuid\":\"" + json_escape(uuid) + "\"}"
        );
        return 1;
    }

    return 0;
}

constexpr const char* kSsBusName = "org.freedesktop.ScreenSaver";
constexpr const char* kSsIfaceName = "org.freedesktop.ScreenSaver";
constexpr const char* kCaffeineFlag = "/tmp/caffeine_on";

struct InhibitEntry {
    std::string sender;
    std::string app;
    std::string reason;
};

struct ScreenSaverCtx {
    const SdBusApi* api = nullptr;
    sd_bus* session_bus = nullptr;
    fs::path inhibit_state_file;
    uint32_t next_cookie = 1;
    std::map<uint32_t, InhibitEntry> inhibits;
    bool inhibited = false;
    bool active = false;
    std::chrono::steady_clock::time_point active_since;

    void stop_hypridle() {
        run_sync({"systemctl", "--user", "stop", "hypridle.service"}, true);
    }

    void start_hypridle() {
        std::error_code ec;
        if (fs::exists(kCaffeineFlag, ec)) return;
        run_sync({"systemctl", "--user", "start", "hypridle.service"}, true);
    }

    void sync_inhibit_state() {
        std::error_code ec;
        if (!inhibits.empty()) {
            std::string lines;
            for (const auto& kv : inhibits) {
                lines += kv.second.app + ": " + kv.second.reason + "\n";
            }
            atomic_write_bytes(inhibit_state_file, lines, false, 0644);
            if (!inhibited) {
                inhibited = true;
                stop_hypridle();
            }
        } else {
            fs::remove(inhibit_state_file, ec);
            if (inhibited) {
                inhibited = false;
                start_hypridle();
            }
        }
    }

    void do_lock() {
        active = true;
        active_since = std::chrono::steady_clock::now();
        run_sync({"loginctl", "lock-session"}, true);
    }

    void cleanup() {
        inhibits.clear();
        sync_inhibit_state();
    }
};

int on_screensaver_method(sd_bus_message* m, void* userdata, sd_bus_error* /*ret_error*/) {
    auto* ctx = static_cast<ScreenSaverCtx*>(userdata);
    if (!ctx || !ctx->api) return 0;
    const auto& api = *ctx->api;

    const char* iface = api.message_get_interface(m);
    const char* member = api.message_get_member(m);
    if (!iface || !member || std::string_view(iface) != kSsIfaceName) return 0;

    std::string_view meth(member);
    if (meth == "Inhibit") {
        const char* app_raw = nullptr;
        const char* reason_raw = nullptr;
        if (api.message_read_basic(m, 's', &app_raw) < 0) return 0;
        if (api.message_read_basic(m, 's', &reason_raw) < 0) return 0;
        const char* sender_raw = api.message_get_sender(m);

        uint32_t cookie = ctx->next_cookie++;
        if (ctx->next_cookie >= 0x7FFFFFFFu) ctx->next_cookie = 1;

        std::string app = trim(app_raw ? app_raw : "");
        if (app.empty()) app = "unknown";
        std::string reason = trim(reason_raw ? reason_raw : "");
        if (reason.empty()) reason = "inhibit";
        std::string sender = sender_raw ? sender_raw : "";

        ctx->inhibits[cookie] = InhibitEntry{std::move(sender), std::move(app), std::move(reason)};
        ctx->sync_inhibit_state();
        api.reply_method_return(m, "u", cookie);
        return 1;
    }

    if (meth == "UnInhibit") {
        uint32_t cookie = 0;
        if (api.message_read_basic(m, 'u', &cookie) < 0) return 0;
        if (ctx->inhibits.erase(cookie) > 0) {
            ctx->sync_inhibit_state();
        }
        api.reply_method_return(m, "");
        return 1;
    }

    if (meth == "GetActive") {
        int b = ctx->active ? 1 : 0;
        api.reply_method_return(m, "b", b);
        return 1;
    }

    if (meth == "GetActiveTime") {
        uint32_t secs = 0;
        if (ctx->active) {
            auto diff = std::chrono::steady_clock::now() - ctx->active_since;
            auto s = std::chrono::duration_cast<std::chrono::seconds>(diff).count();
            if (s > 0) secs = static_cast<uint32_t>(s);
        }
        api.reply_method_return(m, "u", secs);
        return 1;
    }

    if (meth == "SetActive") {
        int val = 0;
        if (api.message_read_basic(m, 'b', &val) < 0) return 0;
        if (val) {
            ctx->do_lock();
            int b = 1;
            api.reply_method_return(m, "b", b);
        } else {
            ctx->active = false;
            int b = 0;
            api.reply_method_return(m, "b", b);
        }
        return 1;
    }

    if (meth == "Lock") {
        ctx->do_lock();
        api.reply_method_return(m, "");
        return 1;
    }

    if (meth == "SimulateUserActivity") {
        ctx->active = false;
        api.reply_method_return(m, "");
        return 1;
    }

    if (meth == "GetInhibitors") {
        sd_bus_message* reply = nullptr;
        if (api.message_new_method_return(m, &reply) < 0 || !reply) return 0;
        api.message_open_container(reply, 'a', "(ss)");
        for (const auto& kv : ctx->inhibits) {
            api.message_open_container(reply, 'r', "ss");
            api.message_append_basic(reply, 's', kv.second.app.c_str());
            api.message_append_basic(reply, 's', kv.second.reason.c_str());
            api.message_close_container(reply);
        }
        api.message_close_container(reply);
        api.send(ctx->session_bus, reply, nullptr);
        api.message_unref(reply);
        return 1;
    }

    return 0;
}

int on_name_owner_changed(sd_bus_message* m, void* userdata, sd_bus_error* /*ret_error*/) {
    auto* ctx = static_cast<ScreenSaverCtx*>(userdata);
    if (!ctx || !ctx->api) return 0;
    const auto& api = *ctx->api;

    const char* name = nullptr;
    const char* old_owner = nullptr;
    const char* new_owner = nullptr;
    if (api.message_read_basic(m, 's', &name) < 0) return 0;
    if (api.message_read_basic(m, 's', &old_owner) < 0) return 0;
    if (api.message_read_basic(m, 's', &new_owner) < 0) return 0;

    if (!old_owner || !*old_owner || (new_owner && *new_owner)) return 0;

    std::string_view old_sv(old_owner);
    bool removed = false;
    for (auto it = ctx->inhibits.begin(); it != ctx->inhibits.end();) {
        if (it->second.sender == old_sv) {
            it = ctx->inhibits.erase(it);
            removed = true;
        } else {
            ++it;
        }
    }
    if (removed) ctx->sync_inhibit_state();
    return 0;
}

void pause_all_mpris(const SdBusApi& api, sd_bus* session_bus) {
    sd_bus_error err{};
    sd_bus_message* reply = nullptr;
    if (api.call_method(
            session_bus, "org.freedesktop.DBus", "/org/freedesktop/DBus",
            "org.freedesktop.DBus", "ListNames", &err, &reply, "") < 0 || !reply) {
        api.error_free(&err);
        return;
    }

    std::vector<std::string> players;
    if (api.message_enter_container(reply, 'a', "s") > 0) {
        const char* name = nullptr;
        while (api.message_read_basic(reply, 's', &name) > 0) {
            if (name && std::string_view(name).rfind("org.mpris.MediaPlayer2.", 0) == 0) {
                players.emplace_back(name);
            }
        }
        api.message_exit_container(reply);
    }
    api.message_unref(reply);
    api.error_free(&err);

    for (const auto& dest : players) {
        sd_bus_error perr{};
        sd_bus_message* preply = nullptr;
        api.call_method(
            session_bus, dest.c_str(), "/org/mpris/MediaPlayer2",
            "org.mpris.MediaPlayer2.Player", "Pause", &perr, &preply, ""
        );
        if (preply) api.message_unref(preply);
        api.error_free(&perr);
    }
}

std::vector<std::string> suspend_all_sinks(bool suspend) {
    std::vector<std::string> touched;
    std::string out;
    int rc = 0;
    if (!run_capture_timeout({"pactl", "list", "short", "sinks"}, 3000, out, rc) || rc != 0) {
        return touched;
    }
    const char* flag = suspend ? "1" : "0";
    size_t pos = 0;
    while (pos < out.size()) {
        size_t nl = out.find('\n', pos);
        std::string_view ln = (nl == std::string_view::npos)
            ? std::string_view(out).substr(pos)
            : std::string_view(out).substr(pos, nl - pos);
        pos = (nl == std::string_view::npos) ? out.size() : nl + 1;

        std::string t = trim(ln);
        if (t.empty()) continue;
        size_t ws = t.find_first_of(" \t");
        std::string sink_id = (ws == std::string::npos) ? t : t.substr(0, ws);
        if (!sink_id.empty()) {
            run_sync({"pactl", "suspend-sink", sink_id, flag}, true);
            touched.push_back(std::move(sink_id));
        }
    }
    return touched;
}

struct SleepAudioGuardCtx {
    const SdBusApi* api = nullptr;
    sd_bus* session_bus = nullptr;
    sd_bus* system_bus = nullptr;
    int lock_fd = -1;
    std::vector<std::string> suspended_sinks;
    bool pending_resume = false;
    std::chrono::steady_clock::time_point resume_at;

    void acquire_delay_lock() {
        if (!system_bus || lock_fd >= 0) return;
        sd_bus_error err{};
        sd_bus_message* reply = nullptr;
        int r = api->call_method(
            system_bus, "org.freedesktop.login1", "/org/freedesktop/login1",
            "org.freedesktop.login1.Manager", "Inhibit",
            &err, &reply, "ssss",
            "sleep", "dshell-screensaver", "Pause media and drain audio sinks before suspend", "delay"
        );
        if (r >= 0 && reply) {
            int fd = -1;
            if (api->message_read_basic(reply, 'h', &fd) >= 0 && fd >= 0) {
                lock_fd = ::dup(fd);
            }
        }
        if (reply) api->message_unref(reply);
        api->error_free(&err);
    }

    void release_delay_lock() {
        if (lock_fd >= 0) {
            ::close(lock_fd);
            lock_fd = -1;
        }
    }

    void check_resume_timer() {
        if (!pending_resume) return;
        if (std::chrono::steady_clock::now() < resume_at) return;
        pending_resume = false;
        if (!suspended_sinks.empty()) {
            for (const auto& id : suspended_sinks) {
                run_sync({"pactl", "suspend-sink", id, "0"}, true);
            }
            suspended_sinks.clear();
        } else {
            suspend_all_sinks(false);
        }
        acquire_delay_lock();
    }
};

int on_prepare_for_sleep(sd_bus_message* m, void* userdata, sd_bus_error* /*ret_error*/) {
    auto* guard = static_cast<SleepAudioGuardCtx*>(userdata);
    if (!guard || !guard->api) return 0;
    int going = 0;
    if (guard->api->message_read_basic(m, 'b', &going) < 0) return 0;

    if (going) {
        guard->pending_resume = false;
        pause_all_mpris(*guard->api, guard->session_bus);
        guard->suspended_sinks = suspend_all_sinks(true);
        std::this_thread::sleep_for(std::chrono::milliseconds(250));
        guard->release_delay_lock();
    } else {
        guard->pending_resume = true;
        guard->resume_at = std::chrono::steady_clock::now() + std::chrono::milliseconds(300);
    }
    return 0;
}

} // namespace

int cmd_bluez_agent(int /*argc*/, char** /*argv*/) {
    const auto& api = SdBusApi::instance();
    if (!api.ok) {
        std::cerr << "bluez_agent: libsystemd D-Bus library not available\n";
        return 1;
    }

    sd_bus* bus = nullptr;
    if (api.open_system(&bus) < 0 || !bus) {
        std::cerr << "bluez_agent: failed to connect to system D-Bus\n";
        return 1;
    }

    BluezAgentCtx ctx;
    ctx.api = &api;
    ctx.bus = bus;

    sd_bus_slot* obj_slot = nullptr;
    if (api.add_object(bus, &obj_slot, kBluezAgentPath, on_bluez_agent_method, &ctx) < 0) {
        api.flush_close_unref(bus);
        std::cerr << "bluez_agent: failed to register object path\n";
        return 1;
    }

    {
        sd_bus_error err{};
        sd_bus_message* reply = nullptr;
        int r = api.call_method(
            bus, kBluezService, "/org/bluez", kBluezAgentManagerInterface, "RegisterAgent",
            &err, &reply, "os", kBluezAgentPath, kBluezCapability
        );
        if (reply) api.message_unref(reply);
        if (r < 0) {
            std::cerr << "bluez_agent: failed to register agent: "
                      << (err.message ? err.message : "D-Bus error") << "\n";
            api.error_free(&err);
            api.slot_unref(obj_slot);
            api.flush_close_unref(bus);
            return 1;
        }
        api.error_free(&err);
    }

    {
        sd_bus_error err{};
        sd_bus_message* reply = nullptr;
        int r = api.call_method(
            bus, kBluezService, "/org/bluez", kBluezAgentManagerInterface, "RequestDefaultAgent",
            &err, &reply, "o", kBluezAgentPath
        );
        if (reply) api.message_unref(reply);
        if (r < 0) {
            std::cerr << "bluez_agent: RequestDefaultAgent warning: "
                      << (err.message ? err.message : "D-Bus error") << "\n";
        }
        api.error_free(&err);
    }

    g_daemon_stop = 0;
    std::signal(SIGTERM, on_daemon_signal);
    std::signal(SIGINT, on_daemon_signal);

    int flags = ::fcntl(STDIN_FILENO, F_GETFL, 0);
    if (flags >= 0) ::fcntl(STDIN_FILENO, F_SETFL, flags | O_NONBLOCK);
    std::string stdin_buf;

    while (!g_daemon_stop) {
        while (api.process(bus, nullptr) > 0) {}
        ctx.check_timeouts();
        if (g_daemon_stop) break;

        int bus_fd = api.get_fd(bus);
        int bus_events = api.get_events(bus);
        if (bus_fd < 0) break;

        struct pollfd pfds[2]{};
        pfds[0].fd = bus_fd;
        pfds[0].events = static_cast<short>(bus_events);
        pfds[1].fd = STDIN_FILENO;
        pfds[1].events = POLLIN;

        int pr = ::poll(pfds, 2, 250);
        if (pr > 0 && (pfds[1].revents & (POLLIN | POLLHUP | POLLERR))) {
            char tmp[4096];
            ssize_t n = ::read(STDIN_FILENO, tmp, sizeof(tmp));
            if (n <= 0) {
                g_daemon_stop = 1;
                break;
            }
            stdin_buf.append(tmp, static_cast<size_t>(n));
            size_t nl = 0;
            while ((nl = stdin_buf.find('\n')) != std::string::npos) {
                std::string raw_line = trim(std::string_view(stdin_buf.data(), nl));
                stdin_buf.erase(0, nl + 1);
                if (raw_line.empty()) continue;
                JsonVal msg;
                if (parse_json(raw_line, msg) && msg.is_object()) {
                    ctx.handle_response(msg);
                } else {
                    std::cerr << "bluez_agent: invalid stdin JSON\n";
                }
            }
        }
    }

    ctx.cancel_all("Agent shutting down", false);
    {
        sd_bus_error err{};
        sd_bus_message* reply = nullptr;
        api.call_method(
            bus, kBluezService, "/org/bluez", kBluezAgentManagerInterface, "UnregisterAgent",
            &err, &reply, "o", kBluezAgentPath
        );
        if (reply) api.message_unref(reply);
        api.error_free(&err);
    }
    api.slot_unref(obj_slot);
    api.flush_close_unref(bus);
    return 0;
}

int cmd_screensaver_bridge(int /*argc*/, char** /*argv*/) {
    const auto& api = SdBusApi::instance();
    if (!api.ok) {
        std::cerr << "screensaver_bridge: libsystemd D-Bus library not available\n";
        return 1;
    }

    sd_bus* session_bus = nullptr;
    if (api.open_user(&session_bus) < 0 || !session_bus) {
        std::cerr << "screensaver_bridge: failed to connect to session D-Bus\n";
        return 1;
    }

    bool owns_screensaver = (api.request_name(session_bus, kSsBusName, 0) >= 0);
    if (!owns_screensaver) {
        std::cerr << "screensaver_bridge: org.freedesktop.ScreenSaver already owned; running pre-sleep audio guard only\n";
    }

    std::string runtime = get_env_str("XDG_RUNTIME_DIR");
    if (runtime.empty()) runtime = "/run/user/" + std::to_string(::getuid());

    ScreenSaverCtx ss_ctx;
    ss_ctx.api = &api;
    ss_ctx.session_bus = session_bus;
    ss_ctx.inhibit_state_file = fs::path(runtime) / "dshell_screensaver_inhibit";

    sd_bus_slot* slot1 = nullptr;
    sd_bus_slot* slot2 = nullptr;
    sd_bus_slot* noc_slot = nullptr;

    if (owns_screensaver) {
        api.add_object(session_bus, &slot1, "/org/freedesktop/ScreenSaver", on_screensaver_method, &ss_ctx);
        api.add_object(session_bus, &slot2, "/ScreenSaver", on_screensaver_method, &ss_ctx);
        api.match_signal(
            session_bus, &noc_slot,
            "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameOwnerChanged",
            on_name_owner_changed, &ss_ctx
        );
    }

    sd_bus* system_bus = nullptr;
    sd_bus_slot* sleep_slot = nullptr;
    SleepAudioGuardCtx guard;
    guard.api = &api;
    guard.session_bus = session_bus;

    if (api.open_system(&system_bus) >= 0 && system_bus) {
        guard.system_bus = system_bus;
        api.match_signal(
            system_bus, &sleep_slot,
            "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "PrepareForSleep",
            on_prepare_for_sleep, &guard
        );
        guard.acquire_delay_lock();
    }

    g_daemon_stop = 0;
    std::signal(SIGTERM, on_daemon_signal);
    std::signal(SIGINT, on_daemon_signal);

    while (!g_daemon_stop) {
        while (api.process(session_bus, nullptr) > 0) {}
        if (system_bus) {
            while (api.process(system_bus, nullptr) > 0) {}
        }
        guard.check_resume_timer();
        if (g_daemon_stop) break;

        struct pollfd pfds[2]{};
        nfds_t nfds = 0;
        int sfd = api.get_fd(session_bus);
        if (sfd >= 0) {
            pfds[nfds].fd = sfd;
            pfds[nfds].events = static_cast<short>(api.get_events(session_bus));
            ++nfds;
        }
        if (system_bus) {
            int yfd = api.get_fd(system_bus);
            if (yfd >= 0) {
                pfds[nfds].fd = yfd;
                pfds[nfds].events = static_cast<short>(api.get_events(system_bus));
                ++nfds;
            }
        }
        if (nfds == 0) break;
        ::poll(pfds, nfds, 100);
    }

    ss_ctx.cleanup();
    guard.release_delay_lock();

    if (sleep_slot) api.slot_unref(sleep_slot);
    if (system_bus) api.flush_close_unref(system_bus);
    if (noc_slot) api.slot_unref(noc_slot);
    if (slot2) api.slot_unref(slot2);
    if (slot1) api.slot_unref(slot1);
    if (owns_screensaver) api.release_name(session_bus, kSsBusName);
    api.flush_close_unref(session_bus);
    return 0;
}

int cmd_nm_monitor(int /*argc*/, char** /*argv*/) {
    pid_t orig_ppid = ::getppid();
    ::prctl(PR_SET_PDEATHSIG, SIGTERM);
    if (::getppid() != orig_ppid) return 0;
    ::execlp("nmcli", "nmcli", "monitor", static_cast<char*>(nullptr));
    return 127;
}

} // namespace dshell
