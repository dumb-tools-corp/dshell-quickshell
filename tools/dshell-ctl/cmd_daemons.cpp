#include "commands.hpp"
#include "common.hpp"
#include "json_mini.hpp"
#include "sd_bus_dyn.hpp"

#include <algorithm>
#include <cctype>
#include <cerrno>
#include <chrono>
#include <climits>
#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <dirent.h>
#include <fcntl.h>
#include <functional>
#include <iostream>
#include <map>
#include <poll.h>
#include <sys/inotify.h>
#include <sys/prctl.h>
#include <sys/stat.h>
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
constexpr uint64_t kBluezCallTimeoutUsec = 3000000ULL;

int call_dbus_timeout(
    const SdBusApi& api,
    sd_bus* bus,
    const char* dest,
    const char* path,
    const char* iface,
    const char* member,
    uint64_t timeout_usec,
    sd_bus_error* err,
    sd_bus_message** reply,
    const std::function<bool(sd_bus_message*)>& append_args = {}
) {
    if (!bus) return -1;
    sd_bus_message* msg = nullptr;
    int r = api.message_new_method_call(bus, &msg, dest, path, iface, member);
    if (r < 0 || !msg) return r < 0 ? r : -1;
    if (append_args && !append_args(msg)) {
        api.message_unref(msg);
        return -1;
    }
    r = api.call(bus, msg, timeout_usec, err, reply);
    api.message_unref(msg);
    return r;
}

int merge_sdbus_timeout_ms(const SdBusApi& api, sd_bus* bus, int cur_ms) {
    if (!bus) return cur_ms;
    uint64_t timeout_us = UINT64_MAX;
    if (api.get_timeout(bus, &timeout_us) < 0 || timeout_us == UINT64_MAX) return cur_ms;
    struct timespec ts {};
    if (::clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return cur_ms;
    uint64_t now_us = static_cast<uint64_t>(ts.tv_sec) * 1000000ULL + static_cast<uint64_t>(ts.tv_nsec) / 1000ULL;
    int rem_ms = 0;
    if (timeout_us > now_us) {
        uint64_t diff_ms = (timeout_us - now_us + 999ULL) / 1000ULL;
        rem_ms = (diff_ms > static_cast<uint64_t>(INT_MAX)) ? INT_MAX : static_cast<int>(diff_ms);
    }
    return (cur_ms < 0) ? rem_ms : std::min(cur_ms, rem_ms);
}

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
    int r = call_dbus_timeout(
        api, bus, kBluezService, device_path.c_str(), kDbusPropsInterface, "GetAll",
        kBluezCallTimeoutUsec, &err, &reply,
        [&](sd_bus_message* m) { return api.message_append_basic(m, 's', kBluezDeviceInterface) >= 0; }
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
                call_dbus_timeout(
                    *api, bus, kBluezService, dev_path.c_str(), kBluezDeviceInterface, "CancelPairing",
                    kBluezCallTimeoutUsec, &err, &reply
                );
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
constexpr uint64_t kSdBusNameAllowReplacement = 1ULL << 1;
constexpr uint64_t kPreSleepDbusTimeoutUsec = 500000ULL;
constexpr uint64_t kLogindCallTimeoutUsec = 1000000ULL;
constexpr int kPreSleepCmdTimeoutMs = 800;
constexpr int kPreSleepBudgetMs = 2500;

struct InhibitEntry {
    std::string sender;
    std::string app;
    std::string reason;
};

bool dbus_name_has_owner(const SdBusApi& api, sd_bus* session_bus, const char* bus_name) {
    sd_bus_error err{};
    sd_bus_message* reply = nullptr;
    int r = call_dbus_timeout(
        api, session_bus,
        "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner",
        kPreSleepDbusTimeoutUsec, &err, &reply,
        [&](sd_bus_message* m) {
            return api.message_append_basic(m, 's', bus_name) >= 0;
        }
    );
    bool owned = false;
    if (r >= 0 && reply) {
        int val = 0;
        if (api.message_read_basic(reply, 'b', &val) >= 0) {
            owned = (val != 0);
        }
    }
    if (reply) api.message_unref(reply);
    api.error_free(&err);
    return owned;
}

bool is_process_running(std::string_view comm_name) {
    DIR* dir = ::opendir("/proc");
    if (!dir) return false;
    bool found = false;
    struct dirent* ent = nullptr;
    while ((ent = ::readdir(dir)) != nullptr) {
        if (!ent->d_name[0] || !std::isdigit(static_cast<unsigned char>(ent->d_name[0]))) continue;
        std::string comm_path = std::string("/proc/") + ent->d_name + "/comm";
        bool ok = false;
        std::string comm = read_file_trimmed(comm_path, &ok);
        if (ok && comm == comm_name) {
            found = true;
            break;
        }
    }
    ::closedir(dir);
    return found;
}

int acquire_logind_inhibit(
    const SdBusApi& api,
    sd_bus* system_bus,
    const char* what,
    const char* who,
    const char* why,
    const char* mode
) {
    if (!system_bus) return -1;
    sd_bus_error err{};
    sd_bus_message* reply = nullptr;
    int r = call_dbus_timeout(
        api, system_bus,
        "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "Inhibit",
        kLogindCallTimeoutUsec, &err, &reply,
        [&](sd_bus_message* m) {
            return api.message_append_basic(m, 's', what) >= 0 &&
                   api.message_append_basic(m, 's', who) >= 0 &&
                   api.message_append_basic(m, 's', why) >= 0 &&
                   api.message_append_basic(m, 's', mode) >= 0;
        }
    );
    int out_fd = -1;
    if (r >= 0 && reply) {
        int fd = -1;
        if (api.message_read_basic(reply, 'h', &fd) >= 0 && fd >= 0) {
            out_fd = ::fcntl(fd, F_DUPFD_CLOEXEC, 0);
        }
    }
    if (reply) api.message_unref(reply);
    api.error_free(&err);
    return out_fd;
}

std::string resolve_logind_session_path(const SdBusApi& api, sd_bus* system_bus) {
    if (!system_bus) return "";
    std::string session_id = trim(get_env_str("XDG_SESSION_ID"));
    if (!session_id.empty()) {
        sd_bus_error err{};
        sd_bus_message* reply = nullptr;
        int r = call_dbus_timeout(
            api, system_bus,
            "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "GetSession",
            kLogindCallTimeoutUsec, &err, &reply,
            [&](sd_bus_message* m) {
                return api.message_append_basic(m, 's', session_id.c_str()) >= 0;
            }
        );
        std::string path;
        if (r >= 0 && reply) {
            const char* p = nullptr;
            if (api.message_read_basic(reply, 'o', &p) >= 0 && p) path = p;
        }
        if (reply) api.message_unref(reply);
        api.error_free(&err);
        if (!path.empty()) return path;
    }

    sd_bus_error err{};
    sd_bus_message* reply = nullptr;
    uint32_t pid = static_cast<uint32_t>(::getpid());
    int r = call_dbus_timeout(
        api, system_bus,
        "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "GetSessionByPID",
        kLogindCallTimeoutUsec, &err, &reply,
        [&](sd_bus_message* m) {
            return api.message_append_basic(m, 'u', &pid) >= 0;
        }
    );
    std::string path;
    if (r >= 0 && reply) {
        const char* p = nullptr;
        if (api.message_read_basic(reply, 'o', &p) >= 0 && p) path = p;
    }
    if (reply) api.message_unref(reply);
    api.error_free(&err);
    return path;
}

struct ScreenSaverCtx {
    const SdBusApi* api = nullptr;
    sd_bus* session_bus = nullptr;
    sd_bus* system_bus = nullptr;
    fs::path inhibit_state_file;
    uint32_t next_cookie = 1;
    std::map<uint32_t, InhibitEntry> inhibits;
    int idle_lock_fd = -1;
    bool active = false;
    std::chrono::steady_clock::time_point active_since;

    void acquire_idle_lock(const std::string& reason) {
        if (!api || !system_bus || idle_lock_fd >= 0) return;
        const char* why = reason.empty() ? "Application idle inhibit active" : reason.c_str();
        idle_lock_fd = acquire_logind_inhibit(*api, system_bus, "idle", "dshell-screensaver", why, "block");
    }

    void release_idle_lock() {
        if (idle_lock_fd >= 0) {
            ::close(idle_lock_fd);
            idle_lock_fd = -1;
        }
    }

    void sync_inhibit_state() {
        std::error_code ec;
        if (!inhibits.empty()) {
            std::string lines;
            std::string summary;
            int count = 0;
            for (const auto& kv : inhibits) {
                std::string entry = kv.second.app + ": " + kv.second.reason;
                lines += entry + "\n";
                if (count < 3) {
                    if (!summary.empty()) summary += "; ";
                    summary += entry;
                }
                ++count;
            }
            atomic_write_bytes(inhibit_state_file, lines, false, 0644);
            acquire_idle_lock(summary);
        } else {
            fs::remove(inhibit_state_file, ec);
            release_idle_lock();
        }
    }

    void do_lock() {
        active = true;
        active_since = std::chrono::steady_clock::now();
        std::string out;
        int rc = 0;
        run_capture_timeout({"loginctl", "lock-session"}, 1000, out, rc);
    }

    void cleanup() {
        inhibits.clear();
        sync_inhibit_state();
    }
};

int on_session_lock_signal(sd_bus_message* /*m*/, void* userdata, sd_bus_error* /*ret_error*/) {
    auto* ctx = static_cast<ScreenSaverCtx*>(userdata);
    if (ctx && !ctx->active) {
        ctx->active = true;
        ctx->active_since = std::chrono::steady_clock::now();
    }
    return 0;
}

int on_session_unlock_signal(sd_bus_message* /*m*/, void* userdata, sd_bus_error* /*ret_error*/) {
    auto* ctx = static_cast<ScreenSaverCtx*>(userdata);
    if (ctx) {
        ctx->active = false;
    }
    return 0;
}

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
        const char* sender_raw = api.message_get_sender(m);
        std::string_view sender = sender_raw ? std::string_view(sender_raw) : std::string_view();
        auto it = ctx->inhibits.find(cookie);
        if (it != ctx->inhibits.end()) {
            if (it->second.sender.empty() || sender.empty() || it->second.sender == sender) {
                ctx->inhibits.erase(it);
                ctx->sync_inhibit_state();
            }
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

void pause_all_mpris(
    const SdBusApi& api,
    sd_bus* session_bus,
    std::chrono::steady_clock::time_point deadline
) {
    auto rem_usec = [&]() -> uint64_t {
        auto now = std::chrono::steady_clock::now();
        if (now >= deadline) return 0;
        auto us = std::chrono::duration_cast<std::chrono::microseconds>(deadline - now).count();
        return us > 0 ? std::min<uint64_t>(kPreSleepDbusTimeoutUsec, static_cast<uint64_t>(us)) : 0;
    };

    uint64_t list_timeout = rem_usec();
    if (list_timeout == 0) return;

    sd_bus_error err{};
    sd_bus_message* reply = nullptr;
    if (call_dbus_timeout(
            api, session_bus,
            "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "ListNames",
            list_timeout, &err, &reply) < 0 || !reply) {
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
        uint64_t call_timeout = rem_usec();
        if (call_timeout < 50000ULL) break;
        sd_bus_error perr{};
        sd_bus_message* preply = nullptr;
        call_dbus_timeout(
            api, session_bus,
            dest.c_str(), "/org/mpris/MediaPlayer2", "org.mpris.MediaPlayer2.Player", "Pause",
            call_timeout, &perr, &preply
        );
        if (preply) api.message_unref(preply);
        api.error_free(&perr);
    }
}

std::vector<std::string> suspend_all_sinks(
    bool suspend,
    bool has_deadline = false,
    std::chrono::steady_clock::time_point deadline = {}
) {
    std::vector<std::string> touched;
    auto next_timeout_ms = [&]() -> int {
        if (!has_deadline) return kPreSleepCmdTimeoutMs;
        auto now = std::chrono::steady_clock::now();
        if (now >= deadline) return 0;
        auto rem = std::chrono::duration_cast<std::chrono::milliseconds>(deadline - now).count();
        if (rem <= 100) return 0;
        return static_cast<int>(std::min<long long>(kPreSleepCmdTimeoutMs, rem));
    };

    int list_timeout = next_timeout_ms();
    if (list_timeout <= 0) return touched;

    std::string out;
    int rc = 0;
    if (!run_capture_timeout({"pactl", "list", "short", "sinks"}, list_timeout, out, rc) || rc != 0) {
        return touched;
    }
    const char* flag = suspend ? "1" : "0";
    size_t pos = 0;
    while (pos < out.size()) {
        int cmd_timeout = next_timeout_ms();
        if (cmd_timeout <= 0) break;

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
            std::string sink_out;
            int sink_rc = 0;
            run_capture_timeout({"pactl", "suspend-sink", sink_id, flag}, cmd_timeout, sink_out, sink_rc);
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
        if (!api || !system_bus || lock_fd >= 0) return;
        lock_fd = acquire_logind_inhibit(
            *api, system_bus,
            "sleep", "dshell-screensaver", "Pause media and drain audio sinks before suspend", "delay"
        );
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
                std::string sink_out;
                int sink_rc = 0;
                run_capture_timeout({"pactl", "suspend-sink", id, "0"}, kPreSleepCmdTimeoutMs, sink_out, sink_rc);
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
        auto deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(kPreSleepBudgetMs);
        pause_all_mpris(*guard->api, guard->session_bus, deadline);
        guard->suspended_sinks = suspend_all_sinks(true, true, deadline);
        auto now = std::chrono::steady_clock::now();
        if (!guard->suspended_sinks.empty() && now < deadline) {
            auto rem = std::chrono::duration_cast<std::chrono::milliseconds>(deadline - now).count();
            if (rem > 50) {
                std::this_thread::sleep_for(std::chrono::milliseconds(std::min<long long>(150, rem)));
            }
        }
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
        int r = call_dbus_timeout(
            api, bus, kBluezService, "/org/bluez", kBluezAgentManagerInterface, "RegisterAgent",
            kBluezCallTimeoutUsec, &err, &reply,
            [&](sd_bus_message* m) {
                return api.message_append_basic(m, 'o', kBluezAgentPath) >= 0 &&
                       api.message_append_basic(m, 's', kBluezCapability) >= 0;
            }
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
        int r = call_dbus_timeout(
            api, bus, kBluezService, "/org/bluez", kBluezAgentManagerInterface, "RequestDefaultAgent",
            kBluezCallTimeoutUsec, &err, &reply,
            [&](sd_bus_message* m) { return api.message_append_basic(m, 'o', kBluezAgentPath) >= 0; }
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

        int poll_ms = merge_sdbus_timeout_ms(api, bus, -1);
        if (!ctx.pending.empty()) {
            auto now = std::chrono::steady_clock::now();
            for (const auto& kv : ctx.pending) {
                int rem = 0;
                if (kv.second.deadline > now) {
                    auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(kv.second.deadline - now).count();
                    rem = static_cast<int>(std::min<long long>(ms + 1, INT_MAX));
                }
                poll_ms = (poll_ms < 0) ? rem : std::min(poll_ms, rem);
            }
        }

        struct pollfd pfds[2]{};
        pfds[0].fd = bus_fd;
        pfds[0].events = static_cast<short>(bus_events);
        pfds[1].fd = STDIN_FILENO;
        pfds[1].events = POLLIN;

        int pr = ::poll(pfds, 2, poll_ms);
        if (pr > 0 && (pfds[1].revents & (POLLIN | POLLHUP | POLLERR))) {
            char tmp[4096];
            ssize_t n = ::read(STDIN_FILENO, tmp, sizeof(tmp));
            if (n < 0) {
                if (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR) continue;
                g_daemon_stop = 1;
                break;
            }
            if (n == 0) {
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
        call_dbus_timeout(
            api, bus, kBluezService, "/org/bluez", kBluezAgentManagerInterface, "UnregisterAgent",
            kBluezCallTimeoutUsec, &err, &reply,
            [&](sd_bus_message* m) { return api.message_append_basic(m, 'o', kBluezAgentPath) >= 0; }
        );
        if (reply) api.message_unref(reply);
        api.error_free(&err);
    }
    api.slot_unref(obj_slot);
    api.flush_close_unref(bus);
    return 0;
}

// ---------------------------------------------------------------------------
// Native UDisks2 removable-media automounter (replaces Python udiskie)
// ---------------------------------------------------------------------------
namespace {

struct UdisksAutomountCtx {
    const SdBusApi* api = nullptr;
    sd_bus* system_bus = nullptr;
    std::vector<std::string> pending_mounts;

    // Inspect an a{sa{sv}} interfaces map at current cursor position in `m`.
    // Returns true if the object is an unmounted, auto-mountable removable filesystem.
    bool parse_interfaces_mountable(sd_bus_message* m) {
        bool has_block = false;
        bool has_fs = false;
        bool id_usage_fs = false;
        bool hint_ignore = false;
        bool hint_system = false;
        bool hint_auto = false;
        bool already_mounted = false;

        if (api->message_enter_container(m, 'a', "{sa{sv}}") <= 0) return false;
        while (api->message_enter_container(m, 'e', "sa{sv}") > 0) {
            const char* iface = nullptr;
            if (api->message_read_basic(m, 's', &iface) >= 0 && iface) {
                std::string_view ifv(iface);
                if (ifv == "org.freedesktop.UDisks2.Block") {
                    has_block = true;
                    if (api->message_enter_container(m, 'a', "{sv}") > 0) {
                        while (api->message_enter_container(m, 'e', "sv") > 0) {
                            const char* key = nullptr;
                            if (api->message_read_basic(m, 's', &key) >= 0 && key) {
                                std::string_view kv(key);
                                if (kv == "IdUsage") {
                                    if (api->message_enter_container(m, 'v', "s") > 0) {
                                        const char* val = nullptr;
                                        if (api->message_read_basic(m, 's', &val) >= 0 && val) {
                                            id_usage_fs = (std::string_view(val) == "filesystem");
                                        }
                                        api->message_exit_container(m);
                                    } else {
                                        api->message_skip(m, "v");
                                    }
                                } else if (kv == "HintIgnore" || kv == "HintSystem" || kv == "HintAuto") {
                                    if (api->message_enter_container(m, 'v', "b") > 0) {
                                        int bval = 0;
                                        if (api->message_read_basic(m, 'b', &bval) >= 0) {
                                            if (kv == "HintIgnore") hint_ignore = (bval != 0);
                                            else if (kv == "HintSystem") hint_system = (bval != 0);
                                            else if (kv == "HintAuto") hint_auto = (bval != 0);
                                        }
                                        api->message_exit_container(m);
                                    } else {
                                        api->message_skip(m, "v");
                                    }
                                } else {
                                    api->message_skip(m, "v");
                                }
                            } else {
                                api->message_skip(m, "v");
                            }
                            api->message_exit_container(m);
                        }
                        api->message_exit_container(m);
                    } else {
                        api->message_skip(m, "a{sv}");
                    }
                } else if (ifv == "org.freedesktop.UDisks2.Filesystem") {
                    has_fs = true;
                    if (api->message_enter_container(m, 'a', "{sv}") > 0) {
                        while (api->message_enter_container(m, 'e', "sv") > 0) {
                            const char* key = nullptr;
                            if (api->message_read_basic(m, 's', &key) >= 0 && key &&
                                std::string_view(key) == "MountPoints") {
                                if (api->message_enter_container(m, 'v', "aay") > 0) {
                                    if (api->message_enter_container(m, 'a', "ay") > 0) {
                                        while (api->message_enter_container(m, 'a', "y") > 0) {
                                            already_mounted = true;
                                            uint8_t byte = 0;
                                            while (api->message_read_basic(m, 'y', &byte) > 0) {}
                                            api->message_exit_container(m);
                                        }
                                        api->message_exit_container(m);
                                    }
                                    api->message_exit_container(m);
                                } else {
                                    api->message_skip(m, "v");
                                }
                            } else {
                                api->message_skip(m, "v");
                            }
                            api->message_exit_container(m);
                        }
                        api->message_exit_container(m);
                    } else {
                        api->message_skip(m, "a{sv}");
                    }
                } else {
                    api->message_skip(m, "a{sv}");
                }
            } else {
                api->message_skip(m, "a{sv}");
            }
            api->message_exit_container(m);
        }
        api->message_exit_container(m);

        return has_block && has_fs && id_usage_fs && hint_auto && !hint_ignore && !hint_system && !already_mounted;
    }

    void scan_existing() {
        if (!api || !system_bus) return;
        sd_bus_error err{};
        sd_bus_message* reply = nullptr;
        int r = call_dbus_timeout(
            *api, system_bus,
            "org.freedesktop.UDisks2", "/org/freedesktop/UDisks2",
            "org.freedesktop.DBus.ObjectManager", "GetManagedObjects",
            5000000ULL, &err, &reply
        );
        if (r >= 0 && reply) {
            if (api->message_enter_container(reply, 'a', "{oa{sa{sv}}}") > 0) {
                while (api->message_enter_container(reply, 'e', "oa{sa{sv}}") > 0) {
                    const char* obj_path = nullptr;
                    if (api->message_read_basic(reply, 'o', &obj_path) >= 0 && obj_path) {
                        if (parse_interfaces_mountable(reply)) {
                            pending_mounts.emplace_back(obj_path);
                        }
                    } else {
                        api->message_skip(reply, "a{sa{sv}}");
                    }
                    api->message_exit_container(reply);
                }
                api->message_exit_container(reply);
            }
        }
        if (reply) api->message_unref(reply);
        api->error_free(&err);
    }

    void flush_mounts() {
        if (!api || !system_bus || pending_mounts.empty()) return;
        std::vector<std::string> batch;
        batch.swap(pending_mounts);
        for (const auto& obj_path : batch) {
            sd_bus_error err{};
            sd_bus_message* reply = nullptr;
            call_dbus_timeout(
                *api, system_bus,
                "org.freedesktop.UDisks2", obj_path.c_str(),
                "org.freedesktop.UDisks2.Filesystem", "Mount",
                8000000ULL, &err, &reply,
                [&](sd_bus_message* m) {
                    return api->message_open_container(m, 'a', "{sv}") >= 0 &&
                           api->message_close_container(m) >= 0;
                }
            );
            if (reply) api->message_unref(reply);
            api->error_free(&err);
        }
    }
};

int on_udisks_interfaces_added(sd_bus_message* m, void* userdata, sd_bus_error* /*ret_error*/) {
    auto* ctx = static_cast<UdisksAutomountCtx*>(userdata);
    if (!ctx || !ctx->api) return 0;
    const char* obj_path = nullptr;
    if (ctx->api->message_read_basic(m, 'o', &obj_path) < 0 || !obj_path) return 0;
    if (ctx->parse_interfaces_mountable(m)) {
        ctx->pending_mounts.emplace_back(obj_path);
    }
    return 0;
}

void serialize_json_compact(const JsonVal& v, std::string& out) {
    switch (v.type) {
        case JsonVal::Type::Null:
            out.append("null");
            break;
        case JsonVal::Type::Bool:
            out.append(v.b ? "true" : "false");
            break;
        case JsonVal::Type::Number: {
            char buf[64];
            if (std::floor(v.num) == v.num && std::abs(v.num) < 1e15) {
                std::snprintf(buf, sizeof(buf), "%.0f", v.num);
            } else {
                std::snprintf(buf, sizeof(buf), "%.15g", v.num);
            }
            out.append(buf);
            break;
        }
        case JsonVal::Type::String:
            out.push_back('"');
            out.append(json_escape(v.str));
            out.push_back('"');
            break;
        case JsonVal::Type::Array:
            out.push_back('[');
            for (size_t i = 0; i < v.arr.size(); ++i) {
                if (i > 0) out.push_back(',');
                serialize_json_compact(v.arr[i], out);
            }
            out.push_back(']');
            break;
        case JsonVal::Type::Object:
            out.push_back('{');
            bool first = true;
            for (const auto& kv : v.obj) {
                if (!first) out.push_back(',');
                first = false;
                out.push_back('"');
                out.append(json_escape(kv.first));
                out.append("\":");
                serialize_json_compact(kv.second, out);
            }
            out.push_back('}');
            break;
    }
}

} // namespace

int cmd_screensaver_bridge(int argc, char** argv) {
    bool enable_automount = true;
    for (int i = 0; i < argc; ++i) {
        if (argv[i] && std::string_view(argv[i]) == "--no-automount") {
            enable_automount = false;
        }
    }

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

    g_daemon_stop = 0;
    std::signal(SIGTERM, on_daemon_signal);
    std::signal(SIGINT, on_daemon_signal);

    sd_bus* system_bus = nullptr;
    sd_bus_slot* sleep_slot = nullptr;
    sd_bus_slot* udisks_slot = nullptr;
    SleepAudioGuardCtx guard;
    guard.api = &api;
    guard.session_bus = session_bus;

    UdisksAutomountCtx udisks_ctx;
    udisks_ctx.api = &api;

    if (api.open_system(&system_bus) >= 0 && system_bus) {
        guard.system_bus = system_bus;
        api.match_signal(
            system_bus, &sleep_slot,
            "org.freedesktop.login1", "/org/freedesktop/login1", "org.freedesktop.login1.Manager", "PrepareForSleep",
            on_prepare_for_sleep, &guard
        );
        guard.acquire_delay_lock();

        if (enable_automount) {
            udisks_ctx.system_bus = system_bus;
            api.match_signal(
                system_bus, &udisks_slot,
                "org.freedesktop.UDisks2", "/org/freedesktop/UDisks2",
                "org.freedesktop.DBus.ObjectManager", "InterfacesAdded",
                on_udisks_interfaces_added, &udisks_ctx
            );
            udisks_ctx.scan_existing();
            udisks_ctx.flush_mounts();
        }
    }

    // If hypridle is starting in parallel, give it a brief window to claim
    // org.freedesktop.ScreenSaver natively so it doesn't log a D-Bus conflict.
    if (!dbus_name_has_owner(api, session_bus, kSsBusName) && is_process_running("hypridle")) {
        for (int i = 0; i < 10 && !g_daemon_stop; ++i) {
            std::this_thread::sleep_for(std::chrono::milliseconds(50));
            if (dbus_name_has_owner(api, session_bus, kSsBusName)) break;
        }
    }

    std::string runtime = user_runtime_dir();

    ScreenSaverCtx ss_ctx;
    ss_ctx.api = &api;
    ss_ctx.session_bus = session_bus;
    ss_ctx.system_bus = system_bus;
    ss_ctx.inhibit_state_file = fs::path(runtime) / "dshell_screensaver_inhibit";

    bool owns_screensaver = (api.request_name(session_bus, kSsBusName, kSdBusNameAllowReplacement) >= 0);
    if (!owns_screensaver) {
        std::error_code ec;
        fs::remove(ss_ctx.inhibit_state_file, ec);
        std::cerr << "screensaver_bridge: org.freedesktop.ScreenSaver already owned; running pre-sleep audio guard only\n";
    }

    sd_bus_slot* slot1 = nullptr;
    sd_bus_slot* slot2 = nullptr;
    sd_bus_slot* noc_slot = nullptr;
    sd_bus_slot* lost_slot = nullptr;
    sd_bus_slot* lock_slot = nullptr;
    sd_bus_slot* unlock_slot = nullptr;

    struct NameLostCtx {
        ScreenSaverCtx* ss = nullptr;
        bool* owns = nullptr;
    } lost_ctx{&ss_ctx, &owns_screensaver};

    auto on_name_lost = +[](sd_bus_message* m, void* userdata, sd_bus_error* /*ret_error*/) -> int {
        auto* lc = static_cast<NameLostCtx*>(userdata);
        if (!lc || !lc->ss || !lc->ss->api) return 0;
        const char* lost_name = nullptr;
        if (lc->ss->api->message_read_basic(m, 's', &lost_name) >= 0 && lost_name &&
            std::string_view(lost_name) == kSsBusName) {
            if (lc->owns) *lc->owns = false;
            lc->ss->cleanup();
        }
        return 0;
    };

    if (owns_screensaver) {
        api.add_object(session_bus, &slot1, "/org/freedesktop/ScreenSaver", on_screensaver_method, &ss_ctx);
        api.add_object(session_bus, &slot2, "/ScreenSaver", on_screensaver_method, &ss_ctx);
        api.match_signal(
            session_bus, &noc_slot,
            "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameOwnerChanged",
            on_name_owner_changed, &ss_ctx
        );
        api.match_signal(
            session_bus, &lost_slot,
            "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameLost",
            on_name_lost, &lost_ctx
        );
        if (system_bus) {
            std::string sess_path = resolve_logind_session_path(api, system_bus);
            const char* sp = sess_path.empty() ? nullptr : sess_path.c_str();
            api.match_signal(
                system_bus, &lock_slot,
                "org.freedesktop.login1", sp, "org.freedesktop.login1.Session", "Lock",
                on_session_lock_signal, &ss_ctx
            );
            api.match_signal(
                system_bus, &unlock_slot,
                "org.freedesktop.login1", sp, "org.freedesktop.login1.Session", "Unlock",
                on_session_unlock_signal, &ss_ctx
            );
        }
    }

    while (!g_daemon_stop) {
        while (api.process(session_bus, nullptr) > 0) {}
        if (system_bus) {
            while (api.process(system_bus, nullptr) > 0) {}
            udisks_ctx.flush_mounts();
        }
        guard.check_resume_timer();
        if (g_daemon_stop) break;

        int poll_ms = merge_sdbus_timeout_ms(api, session_bus, -1);
        poll_ms = merge_sdbus_timeout_ms(api, system_bus, poll_ms);
        if (guard.pending_resume) {
            auto now = std::chrono::steady_clock::now();
            int rem = 0;
            if (guard.resume_at > now) {
                auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(guard.resume_at - now).count();
                rem = static_cast<int>(std::min<long long>(ms + 1, INT_MAX));
            }
            poll_ms = (poll_ms < 0) ? rem : std::min(poll_ms, rem);
        }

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
        ::poll(pfds, nfds, poll_ms);
    }

    ss_ctx.cleanup();
    guard.release_delay_lock();

    if (unlock_slot) api.slot_unref(unlock_slot);
    if (lock_slot) api.slot_unref(lock_slot);
    if (udisks_slot) api.slot_unref(udisks_slot);
    if (sleep_slot) api.slot_unref(sleep_slot);
    if (system_bus) api.flush_close_unref(system_bus);
    if (lost_slot) api.slot_unref(lost_slot);
    if (noc_slot) api.slot_unref(noc_slot);
    if (slot2) api.slot_unref(slot2);
    if (slot1) api.slot_unref(slot1);
    if (owns_screensaver) api.release_name(session_bus, kSsBusName);
    api.flush_close_unref(session_bus);
    return 0;
}

int cmd_automount(int /*argc*/, char** /*argv*/) {
    const auto& api = SdBusApi::instance();
    if (!api.ok) {
        std::cerr << "automount: libsystemd D-Bus library not available\n";
        return 1;
    }
    sd_bus* system_bus = nullptr;
    if (api.open_system(&system_bus) < 0 || !system_bus) {
        std::cerr << "automount: failed to connect to system D-Bus\n";
        return 1;
    }
    g_daemon_stop = 0;
    std::signal(SIGTERM, on_daemon_signal);
    std::signal(SIGINT, on_daemon_signal);

    UdisksAutomountCtx ctx;
    ctx.api = &api;
    ctx.system_bus = system_bus;

    sd_bus_slot* slot = nullptr;
    api.match_signal(
        system_bus, &slot,
        "org.freedesktop.UDisks2", "/org/freedesktop/UDisks2",
        "org.freedesktop.DBus.ObjectManager", "InterfacesAdded",
        on_udisks_interfaces_added, &ctx
    );
    ctx.scan_existing();
    ctx.flush_mounts();

    while (!g_daemon_stop) {
        while (api.process(system_bus, nullptr) > 0) {}
        ctx.flush_mounts();
        if (g_daemon_stop) break;
        int fd = api.get_fd(system_bus);
        if (fd < 0) break;
        struct pollfd pfd{};
        pfd.fd = fd;
        pfd.events = static_cast<short>(api.get_events(system_bus));
        int poll_ms = merge_sdbus_timeout_ms(api, system_bus, -1);
        ::poll(&pfd, 1, poll_ms);
    }

    if (slot) api.slot_unref(slot);
    api.flush_close_unref(system_bus);
    return 0;
}

int cmd_dtheme_host(int /*argc*/, char** /*argv*/) {
    std::signal(SIGPIPE, SIG_IGN);
    g_daemon_stop = 0;
    std::signal(SIGTERM, on_daemon_signal);
    std::signal(SIGINT, on_daemon_signal);

    std::string theme_env = get_env_str("DTHEME_FIREFOX_JSON");
    if (theme_env.empty()) theme_env = get_env_str("GEIST_THEME_JSON");
    if (theme_env.empty()) theme_env = "~/.config/theme/firefox/theme.json";
    fs::path theme_path = expand_home(theme_env);
    fs::path theme_dir = theme_path.parent_path();
    std::string theme_name = theme_path.filename().string();

    int ifd = ::inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
    if (ifd >= 0) {
        std::error_code ec;
        fs::create_directories(theme_dir, ec);
        if (::inotify_add_watch(ifd, theme_dir.c_str(), IN_CLOSE_WRITE | IN_MOVED_TO | IN_CREATE) < 0) {
            ::close(ifd);
            ifd = -1;
        }
    }

    auto read_stamp = [&](int64_t& mtime_ns, int64_t& size_b) -> bool {
        struct stat st{};
        if (::stat(theme_path.c_str(), &st) != 0) return false;
        mtime_ns = static_cast<int64_t>(st.st_mtim.tv_sec) * 1000000000LL + static_cast<int64_t>(st.st_mtim.tv_nsec);
        size_b = static_cast<int64_t>(st.st_size);
        return true;
    };

    auto build_payload = [&]() -> std::string {
        bool ok = false;
        std::string raw = read_file_trimmed(theme_path, &ok);
        if (!ok || raw.empty()) return {};
        JsonVal doc;
        if (!parse_json(raw, doc) || !doc.is_object()) return {};
        const JsonVal* colors = doc.get("colors");
        if (!colors || !colors->is_object() || colors->obj.empty()) return {};

        std::string out;
        out.reserve(raw.size() + 48);
        out.append("{\"type\":\"theme\",\"theme\":{\"colors\":");
        serialize_json_compact(*colors, out);
        const JsonVal* props = doc.get("properties");
        if (props && props->is_object()) {
            out.append(",\"properties\":");
            serialize_json_compact(*props, out);
        }
        out.append("}}");
        return out;
    };

    std::string last_sent;
    bool has_stamp = false;
    int64_t last_mtime = 0;
    int64_t last_size = 0;

    auto push = [&]() -> bool {
        has_stamp = read_stamp(last_mtime, last_size);
        std::string payload = build_payload();
        if (payload.empty() || payload == last_sent) return true;
        uint32_t len = static_cast<uint32_t>(payload.size());
        if (!write_all(STDOUT_FILENO, reinterpret_cast<const char*>(&len), sizeof(len)) ||
            !write_all(STDOUT_FILENO, payload.data(), payload.size())) {
            return false;
        }
        last_sent = std::move(payload);
        return true;
    };

    if (!push()) {
        if (ifd >= 0) ::close(ifd);
        return 0;
    }

    bool due_active = false;
    auto due_at = std::chrono::steady_clock::now();

    while (!g_daemon_stop) {
        int timeout_ms = 1000;
        if (due_active) {
            auto now = std::chrono::steady_clock::now();
            if (now >= due_at) {
                timeout_ms = 0;
            } else {
                auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(due_at - now).count();
                timeout_ms = static_cast<int>(std::max<long long>(1, std::min<long long>(ms, 1000)));
            }
        }

        struct pollfd pfds[2]{};
        nfds_t nfds = 1;
        pfds[0].fd = STDIN_FILENO;
        pfds[0].events = POLLIN;
        if (ifd >= 0) {
            pfds[1].fd = ifd;
            pfds[1].events = POLLIN;
            nfds = 2;
        }

        int pr = ::poll(pfds, nfds, timeout_ms);
        if (pr < 0) {
            if (errno == EINTR) continue;
            break;
        }

        if (pr > 0 && (pfds[0].revents & (POLLIN | POLLHUP | POLLERR))) {
            char sink[4096];
            ssize_t n = ::read(STDIN_FILENO, sink, sizeof(sink));
            if (n <= 0) break;
        }

        if (ifd >= 0 && pr > 0 && (pfds[1].revents & POLLIN)) {
            alignas(struct inotify_event) char buf[8192];
            bool hit = false;
            while (true) {
                ssize_t n = ::read(ifd, buf, sizeof(buf));
                if (n <= 0) break;
                ssize_t off = 0;
                while (off + static_cast<ssize_t>(sizeof(struct inotify_event)) <= n) {
                    const auto* ev = reinterpret_cast<const struct inotify_event*>(buf + off);
                    if (ev->len > 0 && std::string_view(ev->name) == theme_name) {
                        hit = true;
                    }
                    off += static_cast<ssize_t>(sizeof(struct inotify_event)) + static_cast<ssize_t>(ev->len);
                }
            }
            if (hit) {
                due_active = true;
                due_at = std::chrono::steady_clock::now() + std::chrono::milliseconds(80);
            }
        }

        if (due_active && std::chrono::steady_clock::now() >= due_at) {
            due_active = false;
            if (!push()) break;
        } else if (pr == 0) {
            int64_t m = 0, s = 0;
            bool ok = read_stamp(m, s);
            if (ok != has_stamp || (ok && (m != last_mtime || s != last_size))) {
                if (!push()) break;
            }
        }
    }

    if (ifd >= 0) ::close(ifd);
    return 0;
}

int cmd_nm_monitor(int /*argc*/, char** /*argv*/) {
    pid_t orig_ppid = ::getppid();
    ::prctl(PR_SET_PDEATHSIG, SIGTERM);
    if (::getppid() != orig_ppid) return 0;

    const auto& api = SdBusApi::instance();
    sd_bus* bus = nullptr;
    if (!api.ok || api.open_system(&bus) < 0 || !bus) {
        // Fallback to nmcli if libsystemd/system D-Bus is unavailable.
        ::execlp("nmcli", "nmcli", "monitor", static_cast<char*>(nullptr));
        return 127;
    }

    g_daemon_stop = 0;
    std::signal(SIGTERM, on_daemon_signal);
    std::signal(SIGINT, on_daemon_signal);
    std::signal(SIGPIPE, SIG_IGN);

    struct NmMonCtx {
        bool dirty = false;
        const char* pending_line = "connectivity is now changed";
    } ctx;

    auto on_nm_sig = +[](sd_bus_message* m, void* userdata, sd_bus_error* /*ret_error*/) -> int {
        auto* c = static_cast<NmMonCtx*>(userdata);
        if (!c) return 0;
        c->dirty = true;
        const auto& a = SdBusApi::instance();
        const char* member = a.message_get_member ? a.message_get_member(m) : nullptr;
        if (member) {
            std::string_view mv(member);
            if (mv == "DeviceAdded") c->pending_line = "device added";
            else if (mv == "DeviceRemoved") c->pending_line = "device removed";
            else if (mv == "StateChanged") c->pending_line = "connectivity is now connected";
            else c->pending_line = "primary connection changed";
        }
        return 0;
    };

    std::vector<sd_bus_slot*> slots;
    auto add_match = [&](const char* path, const char* iface, const char* member) {
        sd_bus_slot* s = nullptr;
        if (api.match_signal(bus, &s, "org.freedesktop.NetworkManager", path, iface, member, on_nm_sig, &ctx) >= 0 && s) {
            slots.push_back(s);
        }
    };
    add_match("/org/freedesktop/NetworkManager", "org.freedesktop.NetworkManager", "StateChanged");
    add_match("/org/freedesktop/NetworkManager", "org.freedesktop.NetworkManager", "PropertiesChanged");
    add_match("/org/freedesktop/NetworkManager", "org.freedesktop.NetworkManager", "DeviceAdded");
    add_match("/org/freedesktop/NetworkManager", "org.freedesktop.NetworkManager", "DeviceRemoved");
    add_match(nullptr, "org.freedesktop.NetworkManager.Device", "StateChanged");
    add_match(nullptr, "org.freedesktop.NetworkManager.Connection.Active", "StateChanged");

    bool emit_scheduled = false;
    auto emit_at = std::chrono::steady_clock::now();

    while (!g_daemon_stop) {
        while (api.process(bus, nullptr) > 0) {}
        if (ctx.dirty) {
            ctx.dirty = false;
            if (!emit_scheduled) {
                emit_scheduled = true;
                emit_at = std::chrono::steady_clock::now() + std::chrono::milliseconds(150);
            }
        }
        if (emit_scheduled && std::chrono::steady_clock::now() >= emit_at) {
            emit_scheduled = false;
            std::string line = std::string(ctx.pending_line) + "\n";
            if (!write_all(STDOUT_FILENO, line.data(), line.size())) break;
        }
        if (g_daemon_stop) break;

        int bus_fd = api.get_fd(bus);
        if (bus_fd < 0) break;
        int poll_ms = merge_sdbus_timeout_ms(api, bus, -1);
        if (emit_scheduled) {
            auto now = std::chrono::steady_clock::now();
            int rem = 0;
            if (emit_at > now) {
                auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(emit_at - now).count();
                rem = static_cast<int>(std::min<long long>(ms + 1, INT_MAX));
            }
            poll_ms = (poll_ms < 0) ? rem : std::min(poll_ms, rem);
        }
        struct pollfd pfd{};
        pfd.fd = bus_fd;
        pfd.events = static_cast<short>(api.get_events(bus));
        ::poll(&pfd, 1, poll_ms);
    }

    for (auto* s : slots) api.slot_unref(s);
    api.flush_close_unref(bus);
    return 0;
}

namespace {
std::string generate_uuid_v4() {
    uint8_t b[16]{};
    int fd = ::open("/dev/urandom", O_RDONLY | O_CLOEXEC);
    if (fd >= 0) {
        ssize_t got = 0;
        while (got < 16) {
            ssize_t n = ::read(fd, b + got, static_cast<size_t>(16 - got));
            if (n <= 0) break;
            got += n;
        }
        ::close(fd);
    }
    b[6] = static_cast<uint8_t>((b[6] & 0x0F) | 0x40);
    b[8] = static_cast<uint8_t>((b[8] & 0x3F) | 0x80);
    char buf[40];
    std::snprintf(buf, sizeof(buf),
        "%02x%02x%02x%02x-%02x%02x-%02x%02x-%02x%02x-%02x%02x%02x%02x%02x%02x",
        b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
        b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]);
    return std::string(buf);
}

bool append_sv_str(const SdBusApi& api, sd_bus_message* m, const char* key, const std::string& val) {
    const char* v = val.c_str();
    return api.message_open_container(m, 'e', "sv") >= 0 &&
           api.message_append_basic(m, 's', key) >= 0 &&
           api.message_open_container(m, 'v', "s") >= 0 &&
           api.message_append_basic(m, 's', v) >= 0 &&
           api.message_close_container(m) >= 0 &&
           api.message_close_container(m) >= 0;
}

bool append_sv_bool(const SdBusApi& api, sd_bus_message* m, const char* key, bool val) {
    int b = val ? 1 : 0;
    return api.message_open_container(m, 'e', "sv") >= 0 &&
           api.message_append_basic(m, 's', key) >= 0 &&
           api.message_open_container(m, 'v', "b") >= 0 &&
           api.message_append_basic(m, 'b', &b) >= 0 &&
           api.message_close_container(m) >= 0 &&
           api.message_close_container(m) >= 0;
}

bool append_sv_bytes(const SdBusApi& api, sd_bus_message* m, const char* key, const std::string& bytes) {
    if (api.message_open_container(m, 'e', "sv") < 0 ||
        api.message_append_basic(m, 's', key) < 0 ||
        api.message_open_container(m, 'v', "ay") < 0 ||
        api.message_open_container(m, 'a', "y") < 0) return false;
    for (unsigned char c : bytes) {
        if (api.message_append_basic(m, 'y', &c) < 0) return false;
    }
    return api.message_close_container(m) >= 0 &&
           api.message_close_container(m) >= 0 &&
           api.message_close_container(m) >= 0;
}

bool append_sv_str_array(const SdBusApi& api, sd_bus_message* m, const char* key, const std::vector<std::string>& vals) {
    if (api.message_open_container(m, 'e', "sv") < 0 ||
        api.message_append_basic(m, 's', key) < 0 ||
        api.message_open_container(m, 'v', "as") < 0 ||
        api.message_open_container(m, 'a', "s") < 0) return false;
    for (const auto& s : vals) {
        const char* cs = s.c_str();
        if (api.message_append_basic(m, 's', cs) < 0) return false;
    }
    return api.message_close_container(m) >= 0 &&
           api.message_close_container(m) >= 0 &&
           api.message_close_container(m) >= 0;
}
} // namespace

// nm-connect: reads Wi-Fi credentials strictly from environment (never argv/disk),
// creates a NetworkManager connection over system D-Bus, activates by UUID, and cleans up on failure.
int cmd_nm_connect(int /*argc*/, char** /*argv*/) {
    std::string ssid = trim(get_env_str("NM_SSID"));
    std::string pw = get_env_str("NM_PASS");
    std::string sec = to_lower(trim(get_env_str("NM_SEC", "wpa-psk")));
    std::string ident = trim(get_env_str("NM_IDENT"));
    std::string anon = trim(get_env_str("NM_ANON_IDENT"));
    std::string eap = to_lower(trim(get_env_str("NM_EAP", "peap")));
    if (eap != "peap" && eap != "ttls" && eap != "pwd") eap = "peap";
    bool hidden = (get_env_str("NM_HIDDEN", "0") == "1");
    std::string ifname = trim(get_env_str("NM_IFNAME"));

    if (ssid.empty()) {
        std::cerr << "Missing SSID\n";
        return 1;
    }
    if (ifname.empty()) {
        std::string dev_out;
        int drc = 0;
        if (run_capture_timeout({"nmcli", "-t", "-f", "DEVICE,TYPE", "dev"}, 5000, dev_out, drc) && drc == 0) {
            size_t pos = 0;
            while (pos < dev_out.size()) {
                size_t nl = dev_out.find('\n', pos);
                std::string_view ln = (nl == std::string::npos)
                    ? std::string_view(dev_out).substr(pos)
                    : std::string_view(dev_out).substr(pos, nl - pos);
                size_t colon = ln.find(':');
                if (colon != std::string_view::npos) {
                    std::string dev = trim(ln.substr(0, colon));
                    std::string typ = trim(ln.substr(colon + 1));
                    if (typ == "wifi" && !dev.empty() && dev != "ap0") {
                        ifname = dev;
                        break;
                    }
                }
                if (nl == std::string::npos) break;
                pos = nl + 1;
            }
        }
    }
    if (ifname.empty()) {
        std::cerr << "No Wi-Fi interface found\n";
        return 1;
    }

    const auto& api = SdBusApi::instance();
    if (!api.ok) {
        std::cerr << "libsystemd D-Bus library not available\n";
        return 1;
    }
    sd_bus* bus = nullptr;
    if (api.open_system(&bus) < 0 || !bus) {
        std::cerr << "Failed to connect to system D-Bus\n";
        return 1;
    }

    std::string con_uuid = generate_uuid_v4();
    sd_bus_message* msg = nullptr;
    if (api.message_new_method_call(
            bus, &msg,
            "org.freedesktop.NetworkManager",
            "/org/freedesktop/NetworkManager/Settings",
            "org.freedesktop.NetworkManager.Settings",
            "AddConnection") < 0 || !msg) {
        api.flush_close_unref(bus);
        std::cerr << "Failed to build AddConnection message\n";
        return 1;
    }

    bool built = (api.message_open_container(msg, 'a', "{sa{sv}}") >= 0);

    // connection section
    built = built &&
        api.message_open_container(msg, 'e', "sa{sv}") >= 0 &&
        api.message_append_basic(msg, 's', "connection") >= 0 &&
        api.message_open_container(msg, 'a', "{sv}") >= 0 &&
        append_sv_str(api, msg, "id", ssid) &&
        append_sv_str(api, msg, "uuid", con_uuid) &&
        append_sv_str(api, msg, "type", "802-11-wireless") &&
        append_sv_str(api, msg, "interface-name", ifname) &&
        api.message_close_container(msg) >= 0 &&
        api.message_close_container(msg) >= 0;

    // 802-11-wireless section
    built = built &&
        api.message_open_container(msg, 'e', "sa{sv}") >= 0 &&
        api.message_append_basic(msg, 's', "802-11-wireless") >= 0 &&
        api.message_open_container(msg, 'a', "{sv}") >= 0 &&
        append_sv_bytes(api, msg, "ssid", ssid) &&
        append_sv_str(api, msg, "mode", "infrastructure") &&
        (!hidden || append_sv_bool(api, msg, "hidden", true)) &&
        api.message_close_container(msg) >= 0 &&
        api.message_close_container(msg) >= 0;

    // ipv4 & ipv6 sections
    built = built &&
        api.message_open_container(msg, 'e', "sa{sv}") >= 0 &&
        api.message_append_basic(msg, 's', "ipv4") >= 0 &&
        api.message_open_container(msg, 'a', "{sv}") >= 0 &&
        append_sv_str(api, msg, "method", "auto") &&
        api.message_close_container(msg) >= 0 &&
        api.message_close_container(msg) >= 0 &&
        api.message_open_container(msg, 'e', "sa{sv}") >= 0 &&
        api.message_append_basic(msg, 's', "ipv6") >= 0 &&
        api.message_open_container(msg, 'a', "{sv}") >= 0 &&
        append_sv_str(api, msg, "method", "auto") &&
        api.message_close_container(msg) >= 0 &&
        api.message_close_container(msg) >= 0;

    if (sec == "wpa-psk") {
        built = built &&
            api.message_open_container(msg, 'e', "sa{sv}") >= 0 &&
            api.message_append_basic(msg, 's', "802-11-wireless-security") >= 0 &&
            api.message_open_container(msg, 'a', "{sv}") >= 0 &&
            append_sv_str(api, msg, "key-mgmt", "wpa-psk") &&
            append_sv_str(api, msg, "psk", pw) &&
            api.message_close_container(msg) >= 0 &&
            api.message_close_container(msg) >= 0;
    } else if (sec == "wpa-eap") {
        built = built &&
            api.message_open_container(msg, 'e', "sa{sv}") >= 0 &&
            api.message_append_basic(msg, 's', "802-11-wireless-security") >= 0 &&
            api.message_open_container(msg, 'a', "{sv}") >= 0 &&
            append_sv_str(api, msg, "key-mgmt", "wpa-eap") &&
            api.message_close_container(msg) >= 0 &&
            api.message_close_container(msg) >= 0 &&
            api.message_open_container(msg, 'e', "sa{sv}") >= 0 &&
            api.message_append_basic(msg, 's', "802-1x") >= 0 &&
            api.message_open_container(msg, 'a', "{sv}") >= 0 &&
            append_sv_str_array(api, msg, "eap", {eap}) &&
            append_sv_str(api, msg, "identity", ident) &&
            append_sv_str(api, msg, "password", pw) &&
            (eap != "peap" || append_sv_str(api, msg, "phase2-auth", "mschapv2")) &&
            (eap != "ttls" || append_sv_str(api, msg, "phase2-auth", "pap")) &&
            (anon.empty() || eap == "pwd" || append_sv_str(api, msg, "anonymous-identity", anon)) &&
            api.message_close_container(msg) >= 0 &&
            api.message_close_container(msg) >= 0;
    }

    built = built && (api.message_close_container(msg) >= 0);

    std::string conn_path;
    if (built) {
        sd_bus_error err{};
        sd_bus_message* reply = nullptr;
        int r = api.call(bus, msg, 10000000ULL, &err, &reply);
        if (r < 0 || !reply) {
            std::cerr << "Failed to create profile: " << (err.message ? err.message : "D-Bus error") << "\n";
            if (reply) api.message_unref(reply);
            api.error_free(&err);
            api.message_unref(msg);
            api.flush_close_unref(bus);
            return 1;
        }
        const char* cp = nullptr;
        if (api.message_read_basic(reply, 'o', &cp) >= 0 && cp) conn_path = cp;
        api.message_unref(reply);
        api.error_free(&err);
    }
    api.message_unref(msg);
    if (!built || conn_path.empty()) {
        api.flush_close_unref(bus);
        std::cerr << "Failed to create NetworkManager profile\n";
        return 1;
    }

    auto cleanup_profile = [&]() {
        bool deleted = false;
        sd_bus_error derr{};
        sd_bus_message* dreply = nullptr;
        if (call_dbus_timeout(
                api, bus,
                "org.freedesktop.NetworkManager", conn_path.c_str(),
                "org.freedesktop.NetworkManager.Settings.Connection", "Delete",
                5000000ULL, &derr, &dreply) >= 0) {
            deleted = true;
        }
        if (dreply) api.message_unref(dreply);
        api.error_free(&derr);
        if (!deleted) {
            std::string tmp;
            int trc = 0;
            run_capture_timeout({"nmcli", "connection", "delete", "uuid", con_uuid}, 5000, tmp, trc, true);
        }
    };

    std::string up_out;
    int up_rc = 0;
    if (!run_capture_timeout({"nmcli", "connection", "up", "uuid", con_uuid}, 35000, up_out, up_rc, true)) {
        cleanup_profile();
        api.flush_close_unref(bus);
        std::cerr << "Connection timed out\n";
        return 1;
    }
    if (up_rc != 0) {
        cleanup_profile();
        api.flush_close_unref(bus);
        std::string first = trim(up_out);
        size_t nl = first.find('\n');
        if (nl != std::string::npos) first = trim(first.substr(0, nl));
        std::cerr << (first.empty() ? "Connection failed" : first) << "\n";
        return 1;
    }

    api.flush_close_unref(bus);
    return 0;
}

} // namespace dshell
