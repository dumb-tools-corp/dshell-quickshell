#pragma once

#include <cstdint>
#include <dlfcn.h>

namespace dshell {

struct sd_bus;
struct sd_bus_slot;
struct sd_bus_message;

struct sd_bus_error {
    const char* name = nullptr;
    const char* message = nullptr;
    int _need_free = 0;
};

using sd_bus_message_handler_t = int (*)(sd_bus_message* m, void* userdata, sd_bus_error* ret_error);

struct SdBusApi {
    void* handle = nullptr;
    bool ok = false;

    int (*open_system)(sd_bus** ret) = nullptr;
    int (*open_user)(sd_bus** ret) = nullptr;
    sd_bus* (*flush_close_unref)(sd_bus* bus) = nullptr;
    int (*request_name)(sd_bus* bus, const char* name, uint64_t flags) = nullptr;
    int (*release_name)(sd_bus* bus, const char* name) = nullptr;
    int (*get_unique_name)(sd_bus* bus, const char** unique) = nullptr;
    int (*add_object)(sd_bus* bus, sd_bus_slot** slot, const char* path, sd_bus_message_handler_t callback, void* userdata) = nullptr;
    int (*match_signal)(sd_bus* bus, sd_bus_slot** ret, const char* sender, const char* path, const char* interface, const char* member, sd_bus_message_handler_t callback, void* userdata) = nullptr;
    sd_bus_slot* (*slot_unref)(sd_bus_slot* slot) = nullptr;
    int (*process)(sd_bus* bus, sd_bus_message** r) = nullptr;
    int (*wait)(sd_bus* bus, uint64_t timeout_usec) = nullptr;
    int (*get_fd)(sd_bus* bus) = nullptr;
    int (*get_events)(sd_bus* bus) = nullptr;
    int (*get_timeout)(sd_bus* bus, uint64_t* timeout_usec) = nullptr;
    int (*flush)(sd_bus* bus) = nullptr;

    sd_bus_message* (*message_ref)(sd_bus_message* m) = nullptr;
    sd_bus_message* (*message_unref)(sd_bus_message* m) = nullptr;
    const char* (*message_get_interface)(sd_bus_message* m) = nullptr;
    const char* (*message_get_member)(sd_bus_message* m) = nullptr;
    const char* (*message_get_sender)(sd_bus_message* m) = nullptr;
    int (*message_read_basic)(sd_bus_message* m, char type, void* p) = nullptr;
    int (*message_enter_container)(sd_bus_message* m, char type, const char* contents) = nullptr;
    int (*message_exit_container)(sd_bus_message* m) = nullptr;
    int (*message_skip)(sd_bus_message* m, const char* types) = nullptr;

    int (*message_new_method_return)(sd_bus_message* call, sd_bus_message** m) = nullptr;
    int (*send)(sd_bus* bus, sd_bus_message* m, uint64_t* cookie) = nullptr;
    int (*reply_method_return)(sd_bus_message* call, const char* types, ...) = nullptr;
    int (*reply_method_errorf)(sd_bus_message* call, const char* name, const char* format, ...) = nullptr;
    int (*call_method)(sd_bus* bus, const char* destination, const char* path, const char* interface, const char* member, sd_bus_error* ret_error, sd_bus_message** reply, const char* types, ...) = nullptr;
    void (*error_free)(sd_bus_error* e) = nullptr;

    int (*message_new_method_call)(sd_bus* bus, sd_bus_message** m, const char* destination, const char* path, const char* interface, const char* member) = nullptr;
    int (*message_append_basic)(sd_bus_message* m, char type, const void* p) = nullptr;
    int (*message_open_container)(sd_bus_message* m, char type, const char* contents) = nullptr;
    int (*message_close_container)(sd_bus_message* m) = nullptr;
    int (*call)(sd_bus* bus, sd_bus_message* m, uint64_t usec, sd_bus_error* ret_error, sd_bus_message** reply) = nullptr;

    template <typename Fn>
    bool load_sym(Fn& fn, const char* name) {
        void* p = ::dlsym(handle, name);
        if (!p) return false;
        fn = reinterpret_cast<Fn>(p);
        return true;
    }

    static const SdBusApi& instance() {
        static SdBusApi api = []() {
            SdBusApi a;
            a.handle = ::dlopen("libsystemd.so.0", RTLD_LAZY | RTLD_LOCAL);
            if (!a.handle) a.handle = ::dlopen("libsystemd.so", RTLD_LAZY | RTLD_LOCAL);
            if (!a.handle) return a;
            a.ok =
                a.load_sym(a.open_system, "sd_bus_open_system") &&
                a.load_sym(a.open_user, "sd_bus_open_user") &&
                a.load_sym(a.flush_close_unref, "sd_bus_flush_close_unref") &&
                a.load_sym(a.request_name, "sd_bus_request_name") &&
                a.load_sym(a.release_name, "sd_bus_release_name") &&
                a.load_sym(a.get_unique_name, "sd_bus_get_unique_name") &&
                a.load_sym(a.add_object, "sd_bus_add_object") &&
                a.load_sym(a.match_signal, "sd_bus_match_signal") &&
                a.load_sym(a.slot_unref, "sd_bus_slot_unref") &&
                a.load_sym(a.process, "sd_bus_process") &&
                a.load_sym(a.wait, "sd_bus_wait") &&
                a.load_sym(a.get_fd, "sd_bus_get_fd") &&
                a.load_sym(a.get_events, "sd_bus_get_events") &&
                a.load_sym(a.get_timeout, "sd_bus_get_timeout") &&
                a.load_sym(a.flush, "sd_bus_flush") &&
                a.load_sym(a.message_ref, "sd_bus_message_ref") &&
                a.load_sym(a.message_unref, "sd_bus_message_unref") &&
                a.load_sym(a.message_get_interface, "sd_bus_message_get_interface") &&
                a.load_sym(a.message_get_member, "sd_bus_message_get_member") &&
                a.load_sym(a.message_get_sender, "sd_bus_message_get_sender") &&
                a.load_sym(a.message_read_basic, "sd_bus_message_read_basic") &&
                a.load_sym(a.message_enter_container, "sd_bus_message_enter_container") &&
                a.load_sym(a.message_exit_container, "sd_bus_message_exit_container") &&
                a.load_sym(a.message_skip, "sd_bus_message_skip") &&
                a.load_sym(a.message_new_method_return, "sd_bus_message_new_method_return") &&
                a.load_sym(a.send, "sd_bus_send") &&
                a.load_sym(a.reply_method_return, "sd_bus_reply_method_return") &&
                a.load_sym(a.reply_method_errorf, "sd_bus_reply_method_errorf") &&
                a.load_sym(a.call_method, "sd_bus_call_method") &&
                a.load_sym(a.error_free, "sd_bus_error_free") &&
                a.load_sym(a.message_new_method_call, "sd_bus_message_new_method_call") &&
                a.load_sym(a.message_append_basic, "sd_bus_message_append_basic") &&
                a.load_sym(a.message_open_container, "sd_bus_message_open_container") &&
                a.load_sym(a.message_close_container, "sd_bus_message_close_container") &&
                a.load_sym(a.call, "sd_bus_call");
            return a;
        }();
        return api;
    }
};

} // namespace dshell
