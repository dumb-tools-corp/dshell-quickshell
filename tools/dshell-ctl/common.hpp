#pragma once

#include <filesystem>
#include <string>
#include <string_view>
#include <vector>

namespace dshell {

namespace fs = std::filesystem;

std::string get_env_str(const char* name, const std::string& fallback = "");
std::string expand_home(const std::string& path);
std::string trim(std::string_view sv);
std::string to_lower(std::string s);
std::string json_escape(std::string_view s);
std::string url_encode(std::string_view s);
std::string url_decode(std::string_view s);
std::string read_file_trimmed(const fs::path& p, bool* ok = nullptr);
bool write_all(int fd, const char* data, size_t len);
bool atomic_write_bytes(const fs::path& target, const std::string& payload, bool has_explicit_mode = false, unsigned int mode = 0644);
bool command_exists(const std::string& bin);
int run_sync(const std::vector<std::string>& argv, bool silence_output = false);
bool run_capture_timeout(const std::vector<std::string>& argv, int timeout_ms, std::string& out_stdout, int& exit_code, bool merge_stderr = false);
std::string resolve_scripts_dir();
int exec_bridge(const std::string& interp, const std::string& script_name, int argc, char** argv);

} // namespace dshell
