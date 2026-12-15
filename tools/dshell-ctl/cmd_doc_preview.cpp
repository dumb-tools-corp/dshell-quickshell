#include "commands.hpp"
#include "common.hpp"
#include "json_mini.hpp"

#include <algorithm>
#include <array>
#include <cctype>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iostream>
#include <set>
#include <string>
#include <string_view>
#include <sys/stat.h>
#include <unistd.h>
#include <utility>
#include <vector>

namespace dshell {
namespace {

std::string cache_key_hex(std::string_view input) {
    uint64_t h1 = 14695981039346656037ULL;
    uint64_t h2 = 1099511628211ULL;
    for (unsigned char c : input) {
        h1 ^= c;
        h1 *= 1099511628211ULL;
        h2 = (h2 ^ c) * 14695981039346656037ULL + 0x9e3779b97f4a7c15ULL;
    }
    char buf[32];
    std::snprintf(buf, sizeof(buf), "%016llx%04x",
                  static_cast<unsigned long long>(h1),
                  static_cast<unsigned int>(h2 & 0xFFFFu));
    return buf;
}

bool in_ext_set(std::string_view ext, const std::initializer_list<std::string_view>& list) {
    for (auto item : list) {
        if (ext == item) return true;
    }
    return false;
}

bool is_image_ext(std::string_view ext) {
    return in_ext_set(ext, {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg", ".ico", ".avif", ".tif", ".tiff"});
}
bool is_transcoded_image_ext(std::string_view ext) {
    return in_ext_set(ext, {".webp", ".avif", ".tif", ".tiff"});
}
bool is_html_ext(std::string_view ext) {
    return in_ext_set(ext, {".html", ".htm", ".xhtml"});
}
bool is_pdf_ext(std::string_view ext) { return ext == ".pdf"; }
bool is_ps_ext(std::string_view ext) { return ext == ".ps" || ext == ".eps"; }
bool is_note_ext(std::string_view ext) {
    return in_ext_set(ext, {".scrvn", ".xopp", ".rnote", ".svgz"});
}
bool is_office_ext(std::string_view ext) {
    return in_ext_set(ext, {".docx", ".odt", ".pptx", ".odp", ".xlsx", ".ods", ".odg", ".odf", ".epub", ".rtf"});
}
bool is_archive_ext(std::string_view ext) {
    return in_ext_set(ext, {".zip", ".tar", ".gz", ".tgz", ".xz", ".bz2", ".zst", ".7z", ".rar"});
}
bool is_video_ext(std::string_view ext) {
    return in_ext_set(ext, {".mp4", ".mkv", ".webm", ".mov", ".avi", ".m4v", ".flv", ".wmv"});
}
bool is_audio_ext(std::string_view ext) {
    return in_ext_set(ext, {".mp3", ".flac", ".ogg", ".opus", ".wav", ".m4a", ".aac"});
}
bool is_known_text_ext(std::string_view ext) {
    return in_ext_set(ext, {
        ".txt", ".md", ".markdown", ".rst", ".org", ".tex", ".csv", ".tsv", ".log",
        ".json", ".toml", ".yaml", ".yml", ".xml", ".ini", ".conf", ".cfg", ".env",
        ".py", ".rs", ".js", ".ts", ".jsx", ".tsx", ".qml", ".c", ".h", ".cpp", ".hpp",
        ".go", ".java", ".kt", ".rb", ".php", ".lua", ".sh", ".bash", ".fish", ".zsh",
        ".css", ".scss", ".html", ".htm", ".sql", ".nix", ".vim", ".el", ".zig",
        ".dockerfile", ".makefile", ".gitignore", ".editorconfig"
    });
}

fs::path thumb_cache_dir() {
    fs::path d = fs::path(user_runtime_dir()) / "qs-thumbs";
    std::error_code ec;
    fs::create_directories(d, ec);
    (void)::chmod(d.c_str(), 0700);
    // Bounded LRU eviction so RAM-backed XDG_RUNTIME_DIR cannot grow unbounded
    std::vector<std::pair<fs::file_time_type, fs::path>> files;
    for (const auto& ent : fs::directory_iterator(d, ec)) {
        if (ent.is_regular_file(ec)) {
            files.emplace_back(ent.last_write_time(ec), ent.path());
        }
    }
    if (files.size() > 64) {
        std::sort(files.begin(), files.end(), [](const auto& a, const auto& b) { return a.first < b.first; });
        size_t to_remove = files.size() - 48;
        for (size_t i = 0; i < to_remove; ++i) {
            fs::remove(files[i].second, ec);
        }
    }
    return d;
}

std::string file_cache_key(const std::string& path, const struct stat& st, int page, int scale);

std::string render_transcoded_image_thumb(const std::string& path, const struct stat& st, int scale) {
    fs::path cache_dir = thumb_cache_dir();
    std::string key = file_cache_key(path, st, 1, scale);
    fs::path out_png = cache_dir / ("img-" + key + ".png");
    std::error_code ec;
    if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
        return out_png.string();
    }
    fs::path tmp_png = cache_dir / ("img-" + key + "." + std::to_string(::getpid()) + ".tmp.png");
    std::string dim = std::to_string(std::max(120, scale)) + "x" + std::to_string(std::max(120, scale)) + ">";
    std::string cap;
    int rc = -1;
    if (command_exists("magick")) {
        run_capture_timeout({"magick", path + "[0]", "-auto-orient", "-thumbnail", dim, tmp_png.string()}, 5000, cap, rc, true);
    } else if (command_exists("convert")) {
        run_capture_timeout({"convert", path + "[0]", "-auto-orient", "-thumbnail", dim, tmp_png.string()}, 5000, cap, rc, true);
    } else if (command_exists("ffmpeg")) {
        run_capture_timeout({"ffmpeg", "-y", "-v", "error", "-i", path, "-frames:v", "1", tmp_png.string()}, 5000, cap, rc, true);
    }
    if (rc == 0 && fs::is_regular_file(tmp_png, ec) && fs::file_size(tmp_png, ec) > 0) {
        fs::rename(tmp_png, out_png, ec);
        if (!ec) return out_png.string();
    }
    fs::remove(tmp_png, ec);
    return path;
}

std::string file_cache_key(const std::string& path, const struct stat& st, int page, int scale) {
    long long mtime_ns = static_cast<long long>(st.st_mtim.tv_sec) * 1000000000LL +
                         static_cast<long long>(st.st_mtim.tv_nsec);
    std::string raw = path + "|" + std::to_string(st.st_size) + "|" +
                      std::to_string(mtime_ns) + "|p" + std::to_string(page) + "|s" + std::to_string(scale);
    return cache_key_hex(raw);
}

std::string human_size(long long size) {
    static constexpr const char* kUnits[] = {"B", "KB", "MB", "GB", "TB"};
    double val = static_cast<double>(std::max(0LL, size));
    for (int i = 0; i < 5; ++i) {
        if (val < 1024.0 || i == 4) {
            if (i == 0) return std::to_string(static_cast<long long>(val)) + " B";
            char buf[32];
            std::snprintf(buf, sizeof(buf), "%.1f %s", val, kUnits[i]);
            return buf;
        }
        val /= 1024.0;
    }
    return std::to_string(size) + " B";
}

std::string clean_excerpt(std::string_view text, size_t max_chars = 1800) {
    std::vector<std::string> out;
    bool blank = false;
    size_t i = 0;
    while (i <= text.size()) {
        size_t nl = text.find('\n', i);
        std::string_view raw_ln = (nl == std::string_view::npos) ? text.substr(i) : text.substr(i, nl - i);
        if (!raw_ln.empty() && raw_ln.back() == '\r') raw_ln.remove_suffix(1);

        std::string ln;
        bool in_sp = false;
        for (char c : raw_ln) {
            if (c == ' ' || c == '\t') {
                if (!in_sp && !ln.empty()) {
                    ln.push_back(' ');
                    in_sp = true;
                }
            } else {
                ln.push_back(c);
                in_sp = false;
            }
        }
        while (!ln.empty() && ln.back() == ' ') ln.pop_back();

        if (ln.empty()) {
            if (!blank && !out.empty()) {
                out.emplace_back("");
                blank = true;
            }
        } else {
            out.push_back(std::move(ln));
            blank = false;
        }

        if (nl == std::string_view::npos) break;
        i = nl + 1;
    }

    while (!out.empty() && out.back().empty()) out.pop_back();

    std::string joined;
    for (size_t idx = 0; idx < out.size(); ++idx) {
        if (idx > 0) joined.push_back('\n');
        joined += out[idx];
    }

    if (joined.size() > max_chars) {
        size_t cut = max_chars;
        while (cut > 0 && (static_cast<unsigned char>(joined[cut]) & 0xC0u) == 0x80u) {
            --cut;
        }
        joined.resize(cut);
        while (!joined.empty() && (joined.back() == ' ' || joined.back() == '\n' || joined.back() == '\t')) {
            joined.pop_back();
        }
        joined += "\xE2\x80\xA6";
    }
    return joined;
}

std::vector<std::string> first_non_empty_lines(std::string_view text, size_t max_lines = 8) {
    std::vector<std::string> res;
    size_t i = 0;
    while (i <= text.size() && res.size() < max_lines) {
        size_t nl = text.find('\n', i);
        std::string_view ln = (nl == std::string_view::npos) ? text.substr(i) : text.substr(i, nl - i);
        if (!ln.empty()) res.emplace_back(ln);
        if (nl == std::string_view::npos) break;
        i = nl + 1;
    }
    return res;
}

std::string render_pdf_thumb(const std::string& path, const struct stat& st, int page, int scale) {
    if (!command_exists("pdftoppm")) return "";
    int p = std::max(1, page);
    std::string key = file_cache_key(path, st, p, scale);
    fs::path out_base = thumb_cache_dir() / ("pdf-" + key);
    fs::path out_png(out_base.string() + ".png");

    std::error_code ec;
    if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
        return out_png.string();
    }

    std::string out;
    int rc = 0;
    run_capture_timeout(
        {"pdftoppm", "-singlefile", "-png",
         "-f", std::to_string(p), "-l", std::to_string(p),
         "-scale-to", std::to_string(scale),
         "--", path, out_base.string()},
        6000, out, rc
    );
    if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
        return out_png.string();
    }
    return "";
}

std::string render_ps_thumb(const std::string& path, const struct stat& st, int scale) {
    if (!command_exists("gs")) return "";
    std::string key = file_cache_key(path, st, 1, scale);
    fs::path out_png = thumb_cache_dir() / ("ps-" + key + ".png");

    std::error_code ec;
    if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
        return out_png.string();
    }

    std::string out;
    int rc = 0;
    run_capture_timeout(
        {"gs", "-dSAFER", "-dBATCH", "-dNOPAUSE", "-sDEVICE=png16m",
         "-r96", "-dFirstPage=1", "-dLastPage=1",
         "-sOutputFile=" + out_png.string(), "--", path},
        6000, out, rc
    );
    if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
        return out_png.string();
    }
    return "";
}

void pdf_info_and_text(const std::string& path, int page, bool want_text, int& out_pages, std::string& out_excerpt) {
    out_pages = 0;
    out_excerpt.clear();

    if (command_exists("pdfinfo")) {
        std::string info_out;
        int rc = 0;
        if (run_capture_timeout({"pdfinfo", "--", path}, 3000, info_out, rc) && rc == 0) {
            size_t pos = 0;
            while (pos < info_out.size()) {
                size_t nl = info_out.find('\n', pos);
                std::string_view ln = (nl == std::string_view::npos)
                    ? std::string_view(info_out).substr(pos)
                    : std::string_view(info_out).substr(pos, nl - pos);
                if (ln.rfind("Pages:", 0) == 0) {
                    std::string num = trim(ln.substr(6));
                    out_pages = std::atoi(num.c_str());
                    break;
                }
                if (nl == std::string_view::npos) break;
                pos = nl + 1;
            }
        }
    }

    if (want_text && command_exists("pdftotext")) {
        int p = std::max(1, page);
        int upper = std::min(p + 1, std::max(p, out_pages > 0 ? out_pages : p));
        std::string txt_out;
        int rc = 0;
        if (run_capture_timeout(
                {"pdftotext", "-q", "-f", std::to_string(p), "-l", std::to_string(upper), "--", path, "-"},
                3000, txt_out, rc) && rc == 0) {
            out_excerpt = clean_excerpt(txt_out, 2400);
        }
    }
}

std::string decode_xml_entities(std::string_view s) {
    std::string out;
    out.reserve(s.size());
    size_t i = 0;
    while (i < s.size()) {
        if (s[i] == '&') {
            size_t semi = s.find(';', i + 1);
            if (semi != std::string_view::npos && semi - i <= 10) {
                std::string_view ent = s.substr(i + 1, semi - (i + 1));
                if (ent == "amp") { out.push_back('&'); i = semi + 1; continue; }
                if (ent == "lt") { out.push_back('<'); i = semi + 1; continue; }
                if (ent == "gt") { out.push_back('>'); i = semi + 1; continue; }
                if (ent == "quot") { out.push_back('"'); i = semi + 1; continue; }
                if (ent == "apos") { out.push_back('\''); i = semi + 1; continue; }
                if (ent == "nbsp") { out.push_back(' '); i = semi + 1; continue; }
                if (!ent.empty() && ent[0] == '#') {
                    unsigned int cp = 0;
                    if (ent.size() > 2 && (ent[1] == 'x' || ent[1] == 'X')) {
                        std::sscanf(std::string(ent.substr(2)).c_str(), "%x", &cp);
                    } else {
                        cp = static_cast<unsigned int>(std::atoi(std::string(ent.substr(1)).c_str()));
                    }
                    if (cp > 0 && cp <= 0x7F) {
                        out.push_back(static_cast<char>(cp));
                        i = semi + 1;
                        continue;
                    }
                }
            }
        }
        out.push_back(s[i++]);
    }
    return out;
}

std::string extract_xml_paragraphs(std::string_view xml, const std::vector<std::string_view>& para_tags) {
    std::vector<std::string> paras;
    std::string cur_para;
    bool in_para = false;
    size_t i = 0;

    while (i < xml.size() && paras.size() < 80) {
        if (xml[i] == '<') {
            size_t gt = xml.find('>', i + 1);
            if (gt == std::string_view::npos) break;
            std::string_view tag_inner = trim(xml.substr(i + 1, gt - (i + 1)));
            i = gt + 1;

            if (tag_inner.empty() || tag_inner[0] == '?' || tag_inner[0] == '!') continue;
            bool is_close = (tag_inner[0] == '/');
            if (is_close) tag_inner.remove_prefix(1);
            bool self_close = (!tag_inner.empty() && tag_inner.back() == '/');
            if (self_close) tag_inner.remove_suffix(1);

            size_t sp = tag_inner.find_first_of(" \t\r\n");
            std::string_view qname = (sp == std::string_view::npos) ? tag_inner : tag_inner.substr(0, sp);
            size_t colon = qname.rfind(':');
            std::string_view local = (colon == std::string_view::npos) ? qname : qname.substr(colon + 1);

            bool is_para_tag = false;
            for (auto pt : para_tags) {
                if (local == pt) {
                    is_para_tag = true;
                    break;
                }
            }
            if (is_para_tag) {
                if (is_close) {
                    std::string t = trim(decode_xml_entities(cur_para));
                    if (!t.empty()) paras.push_back(std::move(t));
                    cur_para.clear();
                    in_para = false;
                } else if (!self_close) {
                    cur_para.clear();
                    in_para = true;
                }
            }
        } else {
            size_t lt = xml.find('<', i);
            std::string_view chunk = (lt == std::string_view::npos) ? xml.substr(i) : xml.substr(i, lt - i);
            if (in_para) cur_para.append(chunk.data(), chunk.size());
            if (lt == std::string_view::npos) break;
            i = lt;
        }
    }

    std::string out;
    for (size_t idx = 0; idx < paras.size(); ++idx) {
        if (idx > 0) out.push_back('\n');
        out += paras[idx];
    }
    return out;
}

bool prefer_dark_theme() {
    std::ifstream ifs(expand_home("~/.config/theme/state/mode"));
    std::string mode;
    if (ifs && std::getline(ifs, mode)) {
        return to_lower(trim(mode)) != "light";
    }
    return true;
}

std::string resolve_scrvn2write_bin() {
    if (command_exists("scrvn2write")) return "scrvn2write";
    std::string local = expand_home("~/.local/bin/scrvn2write");
    if (::access(local.c_str(), X_OK) == 0) return local;
    return "";
}

std::string percent_decode_href(std::string_view s) {
    std::string out;
    out.reserve(s.size());
    auto hex = [](char c) -> int {
        if (c >= '0' && c <= '9') return c - '0';
        if (c >= 'a' && c <= 'f') return c - 'a' + 10;
        if (c >= 'A' && c <= 'F') return c - 'A' + 10;
        return -1;
    };
    for (size_t i = 0; i < s.size(); ++i) {
        if (s[i] == '%' && i + 2 < s.size()) {
            int hi = hex(s[i + 1]);
            int lo = hex(s[i + 2]);
            if (hi >= 0 && lo >= 0) {
                out.push_back(static_cast<char>((hi << 4) | lo));
                i += 2;
                continue;
            }
        }
        out.push_back(s[i]);
    }
    return out;
}

std::string strip_all_tags(std::string_view html_src) {
    std::string raw;
    raw.reserve(html_src.size());
    size_t i = 0;
    int skip_depth = 0;
    while (i < html_src.size()) {
        if (html_src[i] == '<') {
            size_t gt = html_src.find('>', i + 1);
            if (gt == std::string_view::npos) break;
            std::string_view inner = trim(html_src.substr(i + 1, gt - (i + 1)));
            bool is_close = !inner.empty() && inner[0] == '/';
            if (is_close) inner.remove_prefix(1);
            bool self_close = !inner.empty() && inner.back() == '/';
            if (self_close) inner.remove_suffix(1);
            size_t sp = inner.find_first_of(" \t\r\n");
            std::string tag = to_lower(std::string(sp == std::string_view::npos ? inner : inner.substr(0, sp)));
            if (tag == "head" || tag == "style" || tag == "script") {
                if (is_close && skip_depth > 0) --skip_depth;
                else if (!is_close && !self_close) ++skip_depth;
            } else if (skip_depth == 0) {
                if (tag == "p" || tag == "div" || tag == "br" || tag == "li" ||
                    tag == "h1" || tag == "h2" || tag == "h3" || tag == "h4" || tag == "tr") {
                    raw.push_back('\n');
                }
            }
            i = gt + 1;
        } else {
            if (skip_depth == 0) raw.push_back(html_src[i]);
            ++i;
        }
    }
    return decode_xml_entities(raw);
}

std::vector<std::string> list_zip_entries(const std::string& path) {
    std::vector<std::string> names;
    if (!command_exists("unzip")) return names;
    std::string out;
    int rc = 0;
    if (!run_capture_timeout({"unzip", "-Z1", "--", path}, 3000, out, rc) || rc != 0) return names;
    size_t pos = 0;
    while (pos < out.size()) {
        size_t nl = out.find('\n', pos);
        std::string_view ln = (nl == std::string_view::npos)
            ? std::string_view(out).substr(pos)
            : std::string_view(out).substr(pos, nl - pos);
        if (!ln.empty() && ln.back() == '\r') ln.remove_suffix(1);
        if (!ln.empty()) names.emplace_back(ln);
        if (nl == std::string_view::npos) break;
        pos = nl + 1;
    }
    return names;
}

std::string read_zip_member(const std::string& zip_path, const std::string& member) {
    std::string out;
    int rc = 0;
    if (command_exists("unzip") &&
        run_capture_timeout({"unzip", "-p", "--", zip_path, member}, 3000, out, rc, false, 4u * 1024u * 1024u) &&
        rc == 0 && !out.empty() && out.size() < 4u * 1024u * 1024u) {
        return out;
    }
    // Fallback for Zstd-compressed ZIP entries (method 93, used by Scrivano .scrvn files)
    out.clear();
    rc = 0;
    if (command_exists("bsdtar") &&
        run_capture_timeout({"bsdtar", "-xOf", zip_path, member}, 3000, out, rc, false, 4u * 1024u * 1024u) &&
        rc == 0 && !out.empty() && out.size() < 4u * 1024u * 1024u) {
        return out;
    }
    return "";
}

std::string render_note_thumb(const std::string& path, std::string_view ext, const struct stat& st, int page, int scale) {
    int p = std::max(1, page);
    std::error_code ec;

    // Fast path: .scrvn files are ZIP archives with thumbnail.png / thumbnail_dark.png at the ZIP root.
    if (ext == ".scrvn" && p == 1) {
        bool dark = prefer_dark_theme();
        std::string key = file_cache_key(path, st, 1, dark ? 1 : 0);
        fs::path out_png = thumb_cache_dir() / (std::string(dark ? "scrvn-dark-" : "scrvn-light-") + key + ".png");
        if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
            return out_png.string();
        }
        auto names = list_zip_entries(path);
        std::set<std::string> name_set(names.begin(), names.end());
        const char* first = dark ? "thumbnail_dark.png" : "thumbnail.png";
        const char* second = dark ? "thumbnail.png" : "thumbnail_dark.png";
        for (const char* cand : {first, second}) {
            if (name_set.count(cand)) {
                std::string data = read_zip_member(path, cand);
                if (data.size() > 64) {
                    atomic_write_bytes(out_png, data, false, 0644);
                    if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
                        return out_png.string();
                    }
                }
            }
        }
    }

    std::string bin = resolve_scrvn2write_bin();
    if (bin.empty()) return "";
    std::string key = file_cache_key(path, st, p, scale);
    fs::path out_png = thumb_cache_dir() / ("note-" + key + ".png");
    if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
        return out_png.string();
    }
    std::string out;
    int rc = 0;
    run_capture_timeout(
        {bin, "render", path, "-p", std::to_string(p), "-o", out_png.string(), "--scale-to", std::to_string(scale)},
        8000, out, rc
    );
    if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
        return out_png.string();
    }
    return "";
}

void note_info_and_text(const std::string& path, int page, bool want_text, int& out_pages, std::string& out_excerpt) {
    out_pages = 0;
    out_excerpt.clear();
    std::string bin = resolve_scrvn2write_bin();
    if (bin.empty()) return;

    std::string info_out;
    int rc = 0;
    if (run_capture_timeout({bin, "info", path}, 4000, info_out, rc) && rc == 0) {
        JsonVal parsed;
        if (parse_json(info_out, parsed) && parsed.is_object()) {
            out_pages = static_cast<int>(parsed.get_number("pages", 0.0));
        }
    }

    if (want_text) {
        std::string txt_out;
        int trc = 0;
        if (run_capture_timeout({bin, "text", path}, 4000, txt_out, trc) && trc == 0) {
            // Pick requested page (\f-delimited) if present, else full text
            int p = std::max(1, page);
            std::vector<std::string_view> pages;
            size_t start = 0;
            while (start <= txt_out.size()) {
                size_t ff = txt_out.find('\f', start);
                pages.push_back(ff == std::string::npos
                    ? std::string_view(txt_out).substr(start)
                    : std::string_view(txt_out).substr(start, ff - start));
                if (ff == std::string::npos) break;
                start = ff + 1;
            }
            if (static_cast<size_t>(p - 1) < pages.size()) {
                std::string page_clean(pages[static_cast<size_t>(p - 1)]);
                std::replace(page_clean.begin(), page_clean.end(), '\f', '\n');
                std::string cleaned = clean_excerpt(page_clean, 2400);
                if (!cleaned.empty()) {
                    out_excerpt = std::move(cleaned);
                    return;
                }
            }
            std::replace(txt_out.begin(), txt_out.end(), '\f', '\n');
            out_excerpt = clean_excerpt(txt_out, 2400);
        }
    }
}

std::string extract_epub_cover_thumbnail(const std::vector<std::string>& names, const std::string& path, const struct stat& st) {
    std::set<std::string> name_set(names.begin(), names.end());
    std::string opf_path;
    for (const auto& n : names) {
        std::string low = to_lower(n);
        if (low.size() >= 4 && low.compare(low.size() - 4, 4, ".opf") == 0) {
            opf_path = n;
            break;
        }
    }
    std::string cover_member;
    if (!opf_path.empty()) {
        std::string base_dir;
        size_t sl = opf_path.rfind('/');
        if (sl != std::string::npos) base_dir = opf_path.substr(0, sl + 1);
        std::string opf = read_zip_member(path, opf_path);
        // Look for EPUB3 properties="cover-image" or EPUB2 <meta name="cover" content="id">
        std::string cover_id;
        size_t mpos = opf.find("name=\"cover\"");
        if (mpos == std::string::npos) mpos = opf.find("name='cover'");
        if (mpos != std::string::npos) {
            size_t line_start = opf.rfind('<', mpos);
            size_t line_end = opf.find('>', mpos);
            if (line_start != std::string::npos && line_end != std::string::npos) {
                std::string_view tag(opf.data() + line_start, line_end - line_start);
                size_t cpos = tag.find("content=\"");
                if (cpos != std::string_view::npos) {
                    size_t cend = tag.find('"', cpos + 9);
                    if (cend != std::string_view::npos) cover_id = std::string(tag.substr(cpos + 9, cend - (cpos + 9)));
                }
            }
        }
        auto extract_href_from_tag = [](std::string_view tag) -> std::string {
            size_t hp = tag.find("href=\"");
            if (hp == std::string_view::npos) return "";
            size_t he = tag.find('"', hp + 6);
            if (he == std::string_view::npos) return "";
            return percent_decode_href(tag.substr(hp + 6, he - (hp + 6)));
        };
        size_t ci = opf.find("cover-image");
        if (ci != std::string::npos) {
            size_t ts = opf.rfind('<', ci);
            size_t te = opf.find('>', ci);
            if (ts != std::string::npos && te != std::string::npos) {
                std::string href = extract_href_from_tag(std::string_view(opf.data() + ts, te - ts));
                if (!href.empty()) cover_member = base_dir + href;
            }
        }
        if (cover_member.empty() && !cover_id.empty()) {
            std::string pat = "id=\"" + cover_id + "\"";
            size_t ip = opf.find(pat);
            if (ip != std::string::npos) {
                size_t ts = opf.rfind('<', ip);
                size_t te = opf.find('>', ip);
                if (ts != std::string::npos && te != std::string::npos) {
                    std::string href = extract_href_from_tag(std::string_view(opf.data() + ts, te - ts));
                    if (!href.empty()) cover_member = base_dir + href;
                }
            }
        }
    }
    if (cover_member.empty() || !name_set.count(cover_member)) {
        cover_member.clear();
        for (const auto& n : names) {
            std::string low = to_lower(n);
            size_t sl = low.rfind('/');
            std::string fn = (sl == std::string::npos) ? low : low.substr(sl + 1);
            if (fn.find("cover") != std::string::npos &&
                (low.ends_with(".jpg") || low.ends_with(".jpeg") || low.ends_with(".png") || low.ends_with(".webp"))) {
                cover_member = n;
                break;
            }
        }
    }
    if (cover_member.empty()) return "";
    std::string ext = fs::path(cover_member).extension().string();
    if (ext.empty()) ext = ".jpg";
    std::string key = file_cache_key(path, st, 1, 0);
    fs::path out_path = thumb_cache_dir() / ("epub-" + key + ext);
    std::error_code ec;
    if (!fs::is_regular_file(out_path, ec) || fs::file_size(out_path, ec) == 0) {
        std::string data = read_zip_member(path, cover_member);
        if (data.size() > 64) {
            atomic_write_bytes(out_path, data, false, 0644);
        }
    }
    if (fs::is_regular_file(out_path, ec) && fs::file_size(out_path, ec) > 0) {
        return out_path.string();
    }
    return "";
}

std::string extract_zip_thumbnail(const std::vector<std::string>& names, const std::string& path, const struct stat& st) {
    static constexpr const char* kCandidates[] = {
        "Thumbnails/thumbnail.png",
        "docProps/thumbnail.png",
        "docProps/thumbnail.jpeg",
        "docProps/thumbnail.jpg",
        "thumbnail.png",
    };
    std::set<std::string> name_set(names.begin(), names.end());
    std::error_code ec;
    for (const char* cand : kCandidates) {
        if (name_set.count(cand)) {
            std::string ext = fs::path(cand).extension().string();
            if (ext.empty()) ext = ".png";
            std::string key = file_cache_key(path, st, 1, 0);
            fs::path out_path = thumb_cache_dir() / ("doc-" + key + ext);
            if (!fs::is_regular_file(out_path, ec) || fs::file_size(out_path, ec) == 0) {
                std::string data = read_zip_member(path, cand);
                if (data.size() > 64) {
                    atomic_write_bytes(out_path, data, false, 0644);
                }
            }
            if (fs::is_regular_file(out_path, ec) && fs::file_size(out_path, ec) > 0) {
                return out_path.string();
            }
        }
    }
    return "";
}

void extract_office_preview(const std::string& path, std::string_view ext, const struct stat& st,
                            size_t max_chars, std::string& out_thumb, std::string& out_excerpt, int& out_count) {
    out_thumb.clear();
    out_excerpt.clear();
    out_count = 0;

    if (ext == ".rtf") {
        std::ifstream ifs(path, std::ios::binary);
        if (!ifs) return;
        std::string raw(65536, '\0');
        ifs.read(raw.data(), static_cast<std::streamsize>(raw.size()));
        raw.resize(static_cast<size_t>(ifs.gcount()));

        std::string txt;
        txt.reserve(raw.size());
        size_t i = 0;
        while (i < raw.size()) {
            if (raw[i] == '\\') {
                if (i + 1 < raw.size() && raw[i + 1] == '\'') {
                    txt.push_back(' ');
                    i += std::min<size_t>(4, raw.size() - i);
                } else {
                    size_t j = i + 1;
                    while (j < raw.size() && std::isalpha(static_cast<unsigned char>(raw[j]))) ++j;
                    std::string_view word(raw.data() + i + 1, j - (i + 1));
                    if (word == "par" || word == "pard") txt.push_back('\n');
                    if (j < raw.size() && (raw[j] == '-' || std::isdigit(static_cast<unsigned char>(raw[j])))) {
                        if (raw[j] == '-') ++j;
                        while (j < raw.size() && std::isdigit(static_cast<unsigned char>(raw[j]))) ++j;
                    }
                    if (j < raw.size() && raw[j] == ' ') ++j;
                    i = j;
                }
            } else if (raw[i] == '{' || raw[i] == '}') {
                ++i;
            } else {
                txt.push_back(raw[i++]);
            }
        }
        out_excerpt = clean_excerpt(txt, max_chars);
        return;
    }

    auto names = list_zip_entries(path);
    if (names.empty()) return;
    std::set<std::string> name_set(names.begin(), names.end());
    out_thumb = extract_zip_thumbnail(names, path, st);

    if (ext == ".docx") {
        if (name_set.count("word/document.xml")) {
            std::string xml = read_zip_member(path, "word/document.xml");
            out_excerpt = clean_excerpt(extract_xml_paragraphs(xml, {"p"}), max_chars);
        }
        if (name_set.count("docProps/app.xml")) {
            std::string app = read_zip_member(path, "docProps/app.xml");
            size_t p1 = app.find("<Pages>");
            size_t p2 = app.find("</Pages>");
            if (p1 != std::string::npos && p2 != std::string::npos && p2 > p1 + 7) {
                out_count = std::atoi(app.substr(p1 + 7, p2 - (p1 + 7)).c_str());
            }
        }
    } else if (ext == ".odt" || ext == ".odp" || ext == ".ods" || ext == ".odg" || ext == ".odf") {
        if (name_set.count("content.xml")) {
            std::string xml = read_zip_member(path, "content.xml");
            out_excerpt = clean_excerpt(extract_xml_paragraphs(xml, {"p", "h", "table-row"}), max_chars);
        }
        if (name_set.count("meta.xml")) {
            std::string meta = read_zip_member(path, "meta.xml");
            static constexpr std::string_view kKey = "meta:page-count=\"";
            size_t p1 = meta.find(kKey);
            if (p1 != std::string::npos) {
                out_count = std::atoi(meta.substr(p1 + kKey.size()).c_str());
            }
        }
    } else if (ext == ".pptx") {
        std::vector<std::pair<int, std::string>> slides;
        for (const auto& n : names) {
            if (n.rfind("ppt/slides/slide", 0) == 0 && n.size() > 20 &&
                n.compare(n.size() - 4, 4, ".xml") == 0) {
                std::string num_s = n.substr(16, n.size() - 20);
                int slide_num = 0;
                if (parse_int_safe(num_s, slide_num)) slides.emplace_back(slide_num, n);
            }
        }
        std::sort(slides.begin(), slides.end());
        out_count = static_cast<int>(slides.size());
        std::string chunks;
        for (size_t i = 0; i < slides.size() && i < 6; ++i) {
            std::string xml = read_zip_member(path, slides[i].second);
            std::string txt = extract_xml_paragraphs(xml, {"p"});
            if (!txt.empty()) {
                if (!chunks.empty()) chunks += "\n\n";
                chunks += "Slide " + std::to_string(i + 1) + "\n" + txt;
            }
        }
        out_excerpt = clean_excerpt(chunks, max_chars);
    } else if (ext == ".xlsx") {
        int sheets = 0;
        for (const auto& n : names) {
            if (n.rfind("xl/worksheets/sheet", 0) == 0 && n.size() > 23 &&
                n.compare(n.size() - 4, 4, ".xml") == 0) {
                ++sheets;
            }
        }
        out_count = sheets;
        if (name_set.count("xl/sharedStrings.xml")) {
            std::string ss = read_zip_member(path, "xl/sharedStrings.xml");
            std::string vals_nl = extract_xml_paragraphs(ss, {"si"});
            std::string joined;
            size_t pos = 0;
            while (pos < vals_nl.size()) {
                size_t nl = vals_nl.find('\n', pos);
                std::string_view v = (nl == std::string_view::npos)
                    ? std::string_view(vals_nl).substr(pos)
                    : std::string_view(vals_nl).substr(pos, nl - pos);
                if (!v.empty()) {
                    if (!joined.empty()) joined += " \xC2\xB7 ";
                    joined.append(v.data(), v.size());
                }
                if (nl == std::string_view::npos) break;
                pos = nl + 1;
            }
            out_excerpt = clean_excerpt(joined, max_chars);
        }
    } else if (ext == ".epub") {
        if (out_thumb.empty()) {
            out_thumb = extract_epub_cover_thumbnail(names, path, st);
        }
        std::vector<std::string> htmls;
        for (const auto& n : names) {
            std::string low = to_lower(n);
            if ((low.size() >= 6 && low.compare(low.size() - 6, 6, ".xhtml") == 0) ||
                (low.size() >= 5 && low.compare(low.size() - 5, 5, ".html") == 0) ||
                (low.size() >= 4 && low.compare(low.size() - 4, 4, ".htm") == 0)) {
                htmls.push_back(n);
            }
        }
        out_count = static_cast<int>(htmls.size());
        std::string chunks;
        for (size_t i = 0; i < htmls.size() && i < 6; ++i) {
            std::string raw = read_zip_member(path, htmls[i]);
            std::string stripped = trim(strip_all_tags(raw));
            if (!stripped.empty()) {
                if (!chunks.empty()) chunks += "\n\n";
                chunks += stripped;
            }
        }
        out_excerpt = clean_excerpt(chunks, max_chars);
    }
}

struct DesktopInfo {
    std::string name;
    std::string icon;
    std::string exec;
    std::string comment;
    std::string type;
};

DesktopInfo parse_desktop_file(const std::string& path) {
    DesktopInfo info;
    std::ifstream ifs(path);
    if (!ifs) return info;
    bool in_entry = false;
    std::string line;
    while (std::getline(ifs, line)) {
        std::string s = trim(line);
        if (s.empty() || s[0] == '#') continue;
        if (s[0] == '[') {
            in_entry = (s == "[Desktop Entry]");
            continue;
        }
        if (!in_entry) continue;
        size_t eq = s.find('=');
        if (eq == std::string::npos) continue;
        std::string k = trim(std::string_view(s).substr(0, eq));
        std::string v = trim(std::string_view(s).substr(eq + 1));
        if (k == "Name" && info.name.empty()) info.name = std::move(v);
        else if (k == "Icon" && info.icon.empty()) info.icon = std::move(v);
        else if (k == "Exec" && info.exec.empty()) info.exec = std::move(v);
        else if (k == "Comment" && info.comment.empty()) info.comment = std::move(v);
        else if (k == "Type" && info.type.empty()) info.type = std::move(v);
    }
    return info;
}

bool is_valid_utf8(std::string_view s) {
    size_t i = 0;
    while (i < s.size()) {
        unsigned char c = static_cast<unsigned char>(s[i]);
        if (c == 0) return false;
        if (c <= 0x7F) {
            ++i;
        } else if ((c & 0xE0u) == 0xC0u) {
            if (i + 1 >= s.size() || (static_cast<unsigned char>(s[i + 1]) & 0xC0u) != 0x80u) return false;
            i += 2;
        } else if ((c & 0xF0u) == 0xE0u) {
            if (i + 2 >= s.size() ||
                (static_cast<unsigned char>(s[i + 1]) & 0xC0u) != 0x80u ||
                (static_cast<unsigned char>(s[i + 2]) & 0xC0u) != 0x80u) return false;
            i += 3;
        } else if ((c & 0xF8u) == 0xF0u) {
            if (i + 3 >= s.size() ||
                (static_cast<unsigned char>(s[i + 1]) & 0xC0u) != 0x80u ||
                (static_cast<unsigned char>(s[i + 2]) & 0xC0u) != 0x80u ||
                (static_cast<unsigned char>(s[i + 3]) & 0xC0u) != 0x80u) return false;
            i += 4;
        } else {
            return false;
        }
    }
    return true;
}

bool is_probably_text(const std::string& path, std::string_view ext) {
    if (is_known_text_ext(ext)) return true;
    std::string name = to_lower(fs::path(path).filename().string());
    if (name == "makefile" || name == "dockerfile" || name == "readme" ||
        name == "license" || name == "cargo.toml" || name == "cmakelists.txt" || name == "pkgbuild") {
        return true;
    }
    std::ifstream ifs(path, std::ios::binary);
    if (!ifs) return false;
    char buf[1024];
    ifs.read(buf, sizeof(buf));
    std::streamsize n = ifs.gcount();
    if (n <= 0) return true;
    std::string_view sample(buf, static_cast<size_t>(n));
    while (!sample.empty() && (static_cast<unsigned char>(sample.back()) & 0xC0u) == 0x80u) {
        sample.remove_suffix(1);
    }
    if (!sample.empty() && (static_cast<unsigned char>(sample.back()) & 0x80u) != 0) {
        sample.remove_suffix(1);
    }
    return is_valid_utf8(sample);
}

std::string read_text_excerpt(const std::string& path, size_t max_chars) {
    std::ifstream ifs(path, std::ios::binary);
    if (!ifs) return "";
    std::string buf(max_chars + 400, '\0');
    ifs.read(buf.data(), static_cast<std::streamsize>(buf.size()));
    buf.resize(static_cast<size_t>(ifs.gcount()));
    return clean_excerpt(buf, max_chars);
}

std::string encode_file_url_path(const std::string& path) {
    static constexpr char kHex[] = "0123456789ABCDEF";
    std::string out = "file://";
    out.reserve(path.size() + 16);
    for (unsigned char c : path) {
        if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ||
            c == '/' || c == '-' || c == '_' || c == '.' || c == '~') {
            out.push_back(static_cast<char>(c));
        } else {
            out.push_back('%');
            out.push_back(kHex[(c >> 4) & 0x0F]);
            out.push_back(kHex[c & 0x0F]);
        }
    }
    return out;
}

std::string resolve_headless_browser() {
    static constexpr const char* kBrowsers[] = {
        "helium-browser", "chromium", "chromium-browser",
        "google-chrome", "google-chrome-stable", "brave", "brave-browser", "vivaldi"
    };
    for (const char* b : kBrowsers) {
        if (command_exists(b)) return b;
    }
    return "";
}

std::string extract_html_title(std::string_view html_src) {
    std::string low = to_lower(std::string(html_src));
    size_t t1 = low.find("<title");
    if (t1 == std::string::npos) return "";
    size_t gt = low.find('>', t1 + 6);
    if (gt == std::string::npos) return "";
    size_t t2 = low.find("</title>", gt + 1);
    if (t2 == std::string::npos || t2 <= gt + 1) return "";
    return clean_excerpt(decode_xml_entities(html_src.substr(gt + 1, t2 - (gt + 1))), 160);
}

std::string render_html_thumb(const std::string& path, const struct stat& st, int scale) {
    std::string browser = resolve_headless_browser();
    if (browser.empty()) return "";

    std::string key = file_cache_key(path, st, 1, scale);
    fs::path out_png = thumb_cache_dir() / ("html-" + key + ".png");
    std::error_code ec;
    if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
        return out_png.string();
    }

    fs::path abs_path = fs::weakly_canonical(fs::path(path), ec);
    std::string file_url = encode_file_url_path(ec ? path : abs_path.string());

    std::string tmpl = (fs::path(user_runtime_dir()) / "dshell-html-XXXXXX").string();
    std::vector<char> tmpl_buf(tmpl.begin(), tmpl.end());
    tmpl_buf.push_back('\0');
    char* created = ::mkdtemp(tmpl_buf.data());
    if (!created) return "";
    std::string tmp_prof(created);

    int w = std::max(640, std::min(1280, scale * 2));
    int h = std::max(480, (w * 3) / 4);
    std::string out;
    int rc = 0;
    run_capture_timeout(
        {browser, "--headless=new", "--disable-gpu", "--no-first-run",
         "--disable-extensions", "--disable-background-networking", "--disable-sync",
         "--metrics-recording-only",
         "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE localhost",
         "--user-data-dir=" + tmp_prof,
         "--window-size=" + std::to_string(w) + "," + std::to_string(h),
         "--hide-scrollbars", "--virtual-time-budget=1200",
         "--screenshot=" + out_png.string(), file_url},
        5500, out, rc
    );
    fs::remove_all(tmp_prof, ec);

    if (fs::is_regular_file(out_png, ec) && fs::file_size(out_png, ec) > 0) {
        return out_png.string();
    }
    return "";
}

struct EntryInfo {
    std::string name;
    std::string displayName;
    std::string path;
    std::string kind = "file";
    bool isDir = false;
    std::string format;
    std::string title;
    long long size = 0;
    std::string sizeText;
    long long mtime = 0;
    std::string thumbPath;
    std::string excerpt;
    std::string sourceExcerpt;
    std::vector<std::string> lines;
    int pageCount = 0;
    std::string icon;
    std::string exec;
    int childCount = 0;
};

EntryInfo inspect_entry(const std::string& path, bool want_thumb, bool want_text, int page, int scale, size_t max_chars) {
    fs::path p(path);
    std::string name = p.filename().string();
    if (name.empty()) name = p.string();
    std::string ext = to_lower(p.extension().string());

    std::string fmt_upper = ext.empty() ? "FILE" : ext.substr(1);
    for (char& c : fmt_upper) c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));

    EntryInfo item;
    item.name = name;
    item.displayName = name;
    item.path = p.string();
    item.format = ext.empty() ? "" : fmt_upper;

    struct stat st{};
    if (::stat(path.c_str(), &st) != 0) {
        item.kind = "missing";
        return item;
    }

    bool is_dir = S_ISDIR(st.st_mode);
    item.isDir = is_dir;
    item.format = ext.empty() ? "FILE" : fmt_upper;
    item.size = is_dir ? 0 : static_cast<long long>(st.st_size);
    item.sizeText = is_dir ? "" : human_size(static_cast<long long>(st.st_size));
    item.mtime = static_cast<long long>(st.st_mtim.tv_sec);

    if (is_dir) {
        item.kind = "dir";
        item.format = "DIR";
        std::vector<std::string> children;
        int count = 0;
        std::error_code ec;
        for (const auto& ent : fs::directory_iterator(p, ec)) {
            std::string fn = ent.path().filename().string();
            if (!fn.empty() && fn[0] == '.') continue;
            ++count;
            if (children.size() < 12) {
                bool sub_dir = ent.is_symlink(ec) ? false : ent.is_directory(ec);
                children.push_back(fn + (sub_dir ? "/" : ""));
            }
            if (count >= 200) break;
        }
        std::sort(children.begin(), children.end());
        item.childCount = count;
        item.sizeText = std::to_string(count) + (count == 1 ? " item" : " items");
        for (size_t i = 0; i < children.size() && i < 8; ++i) item.lines.push_back(children[i]);
        for (size_t i = 0; i < children.size(); ++i) {
            if (i > 0) item.excerpt.push_back('\n');
            item.excerpt += children[i];
        }
        return item;
    }

    if (ext == ".desktop") {
        DesktopInfo di = parse_desktop_file(p.string());
        item.kind = "desktop";
        item.format = "APP";
        if (!di.name.empty()) item.displayName = di.name;
        item.icon = di.icon;
        item.exec = di.exec;
        item.excerpt = !di.comment.empty() ? di.comment : di.exec;
        return item;
    }

    if (is_image_ext(ext)) {
        item.kind = "image";
        item.thumbPath = (want_thumb && is_transcoded_image_ext(ext))
            ? render_transcoded_image_thumb(p.string(), st, scale)
            : p.string();
        return item;
    }

    if (is_html_ext(ext)) {
        item.kind = "html";
        item.format = "HTML";
        if (want_thumb) item.thumbPath = render_html_thumb(p.string(), st, scale);
        if (want_text) {
            std::ifstream ifs(p.string(), std::ios::binary);
            if (ifs) {
                std::string raw(65536, '\0');
                ifs.read(raw.data(), static_cast<std::streamsize>(raw.size()));
                raw.resize(static_cast<size_t>(ifs.gcount()));
                item.title = extract_html_title(raw);
                item.excerpt = clean_excerpt(strip_all_tags(raw), max_chars);
                item.sourceExcerpt = clean_excerpt(raw, max_chars);
                item.lines = first_non_empty_lines(item.excerpt.empty() ? item.sourceExcerpt : item.excerpt, 8);
            }
        }
        return item;
    }

    if (is_pdf_ext(ext)) {
        item.kind = "pdf";
        item.format = "PDF";
        if (want_thumb) item.thumbPath = render_pdf_thumb(p.string(), st, page, scale);
        pdf_info_and_text(p.string(), page, want_text, item.pageCount, item.excerpt);
        item.lines = first_non_empty_lines(item.excerpt, 8);
        return item;
    }

    if (is_ps_ext(ext)) {
        item.kind = "pdf";
        if (want_thumb) item.thumbPath = render_ps_thumb(p.string(), st, scale);
        return item;
    }

    if (is_note_ext(ext)) {
        item.kind = "note";
        if (want_thumb) item.thumbPath = render_note_thumb(p.string(), ext, st, page, scale);
        note_info_and_text(p.string(), page, want_text, item.pageCount, item.excerpt);
        item.lines = first_non_empty_lines(item.excerpt, 8);
        return item;
    }

    if (is_office_ext(ext)) {
        item.kind = "doc";
        extract_office_preview(p.string(), ext, st, max_chars, item.thumbPath, item.excerpt, item.pageCount);
        item.lines = first_non_empty_lines(item.excerpt, 8);
        return item;
    }

    if (is_video_ext(ext)) {
        item.kind = "video";
        return item;
    }

    if (is_audio_ext(ext)) {
        item.kind = "audio";
        return item;
    }

    if (is_archive_ext(ext)) {
        item.kind = "archive";
        if (want_text && ext == ".zip") {
            auto names = list_zip_entries(p.string());
            for (size_t i = 0; i < names.size() && i < 8; ++i) item.lines.push_back(names[i]);
            for (size_t i = 0; i < names.size() && i < 30; ++i) {
                if (i > 0) item.excerpt.push_back('\n');
                item.excerpt += names[i];
            }
        }
        return item;
    }

    if (is_probably_text(p.string(), ext)) {
        item.kind = "doc";
        if (ext.empty()) item.format = "TXT";
        item.excerpt = want_text ? read_text_excerpt(p.string(), max_chars) : "";
        item.lines = first_non_empty_lines(item.excerpt, 8);
        return item;
    }

    return item;
}

std::string serialize_entry(const EntryInfo& it) {
    std::string out = "{";
    out += "\"name\": \"" + json_escape(it.name) + "\", ";
    out += "\"displayName\": \"" + json_escape(it.displayName) + "\", ";
    out += "\"path\": \"" + json_escape(it.path) + "\", ";
    out += "\"kind\": \"" + json_escape(it.kind) + "\", ";
    out += "\"isDir\": " + std::string(it.isDir ? "true" : "false") + ", ";
    out += "\"format\": \"" + json_escape(it.format) + "\", ";
    out += "\"title\": \"" + json_escape(it.title) + "\", ";
    out += "\"size\": " + std::to_string(it.size) + ", ";
    out += "\"sizeText\": \"" + json_escape(it.sizeText) + "\", ";
    out += "\"mtime\": " + std::to_string(it.mtime) + ", ";
    out += "\"thumbPath\": \"" + json_escape(it.thumbPath) + "\", ";
    out += "\"excerpt\": \"" + json_escape(it.excerpt) + "\", ";
    out += "\"source\": \"" + json_escape(it.sourceExcerpt) + "\", ";
    out += "\"lines\": [";
    for (size_t i = 0; i < it.lines.size(); ++i) {
        if (i > 0) out += ", ";
        out += "\"" + json_escape(it.lines[i]) + "\"";
    }
    out += "], ";
    out += "\"pageCount\": " + std::to_string(it.pageCount) + ", ";
    out += "\"icon\": \"" + json_escape(it.icon) + "\", ";
    out += "\"exec\": \"" + json_escape(it.exec) + "\", ";
    out += "\"childCount\": " + std::to_string(it.childCount) + "}";
    return out;
}

int run_doc_list(int argc, char** argv) {
    if (argc < 1 || !argv[0]) return 2;
    std::string raw_path = argv[0];
    bool show_hidden = false;
    int limit = 48;
    bool thumbs = false;
    int thumb_scale = 280;

    for (int i = 1; i < argc; ++i) {
        std::string_view a = argv[i] ? argv[i] : "";
        if (a == "--show-hidden") show_hidden = true;
        else if (a == "--thumbs") thumbs = true;
        else if (a == "--limit" && i + 1 < argc) limit = std::max(1, std::atoi(argv[++i]));
        else if (a == "--thumb-scale" && i + 1 < argc) thumb_scale = std::max(32, std::atoi(argv[++i]));
    }

    std::string target = expand_home(raw_path);
    fs::path p(target);
    std::error_code ec;
    if (!fs::is_directory(p, ec)) {
        std::cout << "{\"ok\": false, \"error\": \"Not a directory\", \"path\": \"" << json_escape(target) << "\", \"entries\": []}\n";
        return 0;
    }

    struct RawEnt {
        bool is_file;
        std::string lower_name;
        fs::path path;
    };
    std::vector<RawEnt> raw_entries;
    for (const auto& ent : fs::directory_iterator(p, ec)) {
        std::string fn = ent.path().filename().string();
        if (!show_hidden && !fn.empty() && fn[0] == '.') continue;
        bool is_d = ent.is_directory(ec);
        raw_entries.push_back(RawEnt{!is_d, to_lower(fn), ent.path()});
    }
    if (ec) {
        std::cout << "{\"ok\": false, \"error\": \"" << json_escape(ec.message()) << "\", \"path\": \"" << json_escape(p.string()) << "\", \"entries\": []}\n";
        return 0;
    }

    std::sort(raw_entries.begin(), raw_entries.end(), [](const RawEnt& a, const RawEnt& b) {
        if (a.is_file != b.is_file) return a.is_file < b.is_file;
        return a.lower_name < b.lower_name;
    });

    size_t total = raw_entries.size();
    size_t cap = std::min(total, static_cast<size_t>(limit));
    std::vector<EntryInfo> entries;
    entries.reserve(cap);
    int pdf_rendered = 0;

    for (size_t i = 0; i < cap; ++i) {
        const auto& ep = raw_entries[i].path;
        std::string ext = to_lower(ep.extension().string());
        bool allow_thumb = thumbs && !is_html_ext(ext) && ((!is_pdf_ext(ext) && !is_note_ext(ext)) || pdf_rendered < 16);
        bool want_txt = is_office_ext(ext) || is_known_text_ext(ext) || ext == ".desktop";
        EntryInfo item = inspect_entry(ep.string(), allow_thumb, want_txt, 1, thumb_scale, 480);
        if ((is_pdf_ext(ext) || is_note_ext(ext)) && !item.thumbPath.empty()) ++pdf_rendered;
        entries.push_back(std::move(item));
    }

    std::string parent = (p.has_parent_path() && p.parent_path() != p) ? p.parent_path().string() : "";
    std::string dir_name = p.filename().string();
    if (dir_name.empty()) dir_name = p.string();

    std::string out = "{\"ok\": true, \"path\": \"" + json_escape(p.string()) +
                      "\", \"parent\": \"" + json_escape(parent) +
                      "\", \"name\": \"" + json_escape(dir_name) +
                      "\", \"total\": " + std::to_string(total) + ", \"entries\": [";
    for (size_t i = 0; i < entries.size(); ++i) {
        if (i > 0) out += ", ";
        out += serialize_entry(entries[i]);
    }
    out += "]}\n";
    std::cout << out;
    return 0;
}

int run_doc_file(int argc, char** argv) {
    if (argc < 1 || !argv[0]) return 2;
    std::string raw_path = argv[0];
    int page = 1;
    int scale = 600;

    for (int i = 1; i < argc; ++i) {
        std::string_view a = argv[i] ? argv[i] : "";
        if (a == "--page" && i + 1 < argc) page = std::max(1, std::atoi(argv[++i]));
        else if (a == "--scale" && i + 1 < argc) scale = std::max(32, std::atoi(argv[++i]));
    }

    std::string target = expand_home(raw_path);
    EntryInfo item = inspect_entry(target, true, true, page, scale, 4000);
    std::cout << serialize_entry(item) << "\n";
    return 0;
}

} // namespace

int cmd_doc_preview(int argc, char** argv) {
    if (argc < 1 || !argv[0]) return 2;
    std::string_view sub = argv[0];
    if (sub == "list") return run_doc_list(argc - 1, argv + 1);
    if (sub == "file") return run_doc_file(argc - 1, argv + 1);
    return 2;
}

} // namespace dshell
