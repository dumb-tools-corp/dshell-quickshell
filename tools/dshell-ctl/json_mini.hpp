#pragma once

#include <cctype>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <string>
#include <string_view>
#include <vector>

namespace dshell {

struct JsonVal {
    enum class Type { Null, Bool, Number, String, Array, Object };
    Type type = Type::Null;
    bool b = false;
    double num = 0.0;
    std::string str;
    std::vector<JsonVal> arr;
    std::map<std::string, JsonVal> obj;

    bool is_null() const { return type == Type::Null; }
    bool is_bool() const { return type == Type::Bool; }
    bool is_number() const { return type == Type::Number; }
    bool is_string() const { return type == Type::String; }
    bool is_array() const { return type == Type::Array; }
    bool is_object() const { return type == Type::Object; }

    const JsonVal* get(const std::string& k) const {
        if (type != Type::Object) return nullptr;
        auto it = obj.find(k);
        return it == obj.end() ? nullptr : &it->second;
    }

    std::string get_string(const std::string& k, const std::string& def = "") const {
        const auto* v = get(k);
        if (!v) return def;
        if (v->type == Type::String) return v->str;
        if (v->type == Type::Number) {
            char buf[64];
            if (std::floor(v->num) == v->num && std::abs(v->num) < 1e15) {
                std::snprintf(buf, sizeof(buf), "%.0f", v->num);
            } else {
                std::snprintf(buf, sizeof(buf), "%g", v->num);
            }
            return buf;
        }
        if (v->type == Type::Bool) return v->b ? "true" : "false";
        return def;
    }

    double get_number(const std::string& k, double def = 0.0) const {
        const auto* v = get(k);
        if (!v) return def;
        if (v->type == Type::Number) return v->num;
        if (v->type == Type::String && !v->str.empty()) {
            char* endp = nullptr;
            double d = std::strtod(v->str.c_str(), &endp);
            if (endp && endp != v->str.c_str()) return d;
        }
        return def;
    }

    bool get_bool(const std::string& k, bool def = false) const {
        const auto* v = get(k);
        if (!v) return def;
        if (v->type == Type::Bool) return v->b;
        if (v->type == Type::Number) return v->num != 0.0;
        if (v->type == Type::String) return v->str == "true" || v->str == "1";
        return def;
    }
};

class JsonParser {
public:
    explicit JsonParser(std::string_view src) : s_(src), i_(0) {}

    bool parse(JsonVal& out) {
        skip_ws();
        if (!parse_value(out)) return false;
        skip_ws();
        return i_ == s_.size();
    }

private:
    std::string_view s_;
    size_t i_;

    void skip_ws() {
        while (i_ < s_.size()) {
            unsigned char c = static_cast<unsigned char>(s_[i_]);
            if (c == ' ' || c == '\t' || c == '\n' || c == '\r') ++i_;
            else break;
        }
    }

    bool parse_value(JsonVal& out) {
        skip_ws();
        if (i_ >= s_.size()) return false;
        char c = s_[i_];
        if (c == '{') return parse_object(out);
        if (c == '[') return parse_array(out);
        if (c == '"') {
            out = JsonVal{};
            out.type = JsonVal::Type::String;
            return parse_string(out.str);
        }
        if (c == 't' && s_.substr(i_, 4) == "true") {
            i_ += 4; out = JsonVal{}; out.type = JsonVal::Type::Bool; out.b = true; return true;
        }
        if (c == 'f' && s_.substr(i_, 5) == "false") {
            i_ += 5; out = JsonVal{}; out.type = JsonVal::Type::Bool; out.b = false; return true;
        }
        if (c == 'n' && s_.substr(i_, 4) == "null") {
            i_ += 4; out = JsonVal{}; out.type = JsonVal::Type::Null; return true;
        }
        if (c == '-' || (c >= '0' && c <= '9')) return parse_number(out);
        return false;
    }

    static void append_utf8(std::string& dst, unsigned int cp) {
        if (cp <= 0x7F) {
            dst.push_back(static_cast<char>(cp));
        } else if (cp <= 0x7FF) {
            dst.push_back(static_cast<char>(0xC0 | ((cp >> 6) & 0x1F)));
            dst.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else if (cp <= 0xFFFF) {
            dst.push_back(static_cast<char>(0xE0 | ((cp >> 12) & 0x0F)));
            dst.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            dst.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        } else if (cp <= 0x10FFFF) {
            dst.push_back(static_cast<char>(0xF0 | ((cp >> 18) & 0x07)));
            dst.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
            dst.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
            dst.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
        }
    }

    bool parse_hex4(unsigned int& out) {
        if (i_ + 4 > s_.size()) return false;
        out = 0;
        for (int k = 0; k < 4; ++k) {
            char c = s_[i_++];
            out <<= 4;
            if (c >= '0' && c <= '9') out |= static_cast<unsigned int>(c - '0');
            else if (c >= 'a' && c <= 'f') out |= static_cast<unsigned int>(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') out |= static_cast<unsigned int>(c - 'A' + 10);
            else return false;
        }
        return true;
    }

    bool parse_string(std::string& out) {
        if (i_ >= s_.size() || s_[i_] != '"') return false;
        ++i_;
        out.clear();
        while (i_ < s_.size()) {
            char c = s_[i_++];
            if (c == '"') return true;
            if (c == '\\') {
                if (i_ >= s_.size()) return false;
                char esc = s_[i_++];
                switch (esc) {
                    case '"': out.push_back('"'); break;
                    case '\\': out.push_back('\\'); break;
                    case '/': out.push_back('/'); break;
                    case 'b': out.push_back('\b'); break;
                    case 'f': out.push_back('\f'); break;
                    case 'n': out.push_back('\n'); break;
                    case 'r': out.push_back('\r'); break;
                    case 't': out.push_back('\t'); break;
                    case 'u': {
                        unsigned int cp = 0;
                        if (!parse_hex4(cp)) return false;
                        if (cp >= 0xD800 && cp <= 0xDBFF && i_ + 2 <= s_.size() && s_[i_] == '\\' && s_[i_ + 1] == 'u') {
                            i_ += 2;
                            unsigned int low = 0;
                            if (parse_hex4(low) && low >= 0xDC00 && low <= 0xDFFF) {
                                cp = 0x10000 + (((cp - 0xD800) << 10) | (low - 0xDC00));
                            }
                        }
                        append_utf8(out, cp);
                        break;
                    }
                    default: out.push_back(esc); break;
                }
            } else {
                out.push_back(c);
            }
        }
        return false;
    }

    bool parse_number(JsonVal& out) {
        size_t start = i_;
        if (s_[i_] == '-') ++i_;
        if (i_ >= s_.size() || !std::isdigit(static_cast<unsigned char>(s_[i_]))) return false;
        while (i_ < s_.size() && std::isdigit(static_cast<unsigned char>(s_[i_]))) ++i_;
        if (i_ < s_.size() && s_[i_] == '.') {
            ++i_;
            if (i_ >= s_.size() || !std::isdigit(static_cast<unsigned char>(s_[i_]))) return false;
            while (i_ < s_.size() && std::isdigit(static_cast<unsigned char>(s_[i_]))) ++i_;
        }
        if (i_ < s_.size() && (s_[i_] == 'e' || s_[i_] == 'E')) {
            ++i_;
            if (i_ < s_.size() && (s_[i_] == '+' || s_[i_] == '-')) ++i_;
            if (i_ >= s_.size() || !std::isdigit(static_cast<unsigned char>(s_[i_]))) return false;
            while (i_ < s_.size() && std::isdigit(static_cast<unsigned char>(s_[i_]))) ++i_;
        }
        std::string tmp(s_.substr(start, i_ - start));
        char* endp = nullptr;
        double d = std::strtod(tmp.c_str(), &endp);
        out = JsonVal{};
        out.type = JsonVal::Type::Number;
        out.num = d;
        return endp != tmp.c_str();
    }

    bool parse_array(JsonVal& out) {
        ++i_;
        out = JsonVal{};
        out.type = JsonVal::Type::Array;
        skip_ws();
        if (i_ < s_.size() && s_[i_] == ']') { ++i_; return true; }
        while (i_ < s_.size()) {
            JsonVal elem;
            if (!parse_value(elem)) return false;
            out.arr.push_back(std::move(elem));
            skip_ws();
            if (i_ >= s_.size()) return false;
            if (s_[i_] == ']') { ++i_; return true; }
            if (s_[i_] != ',') return false;
            ++i_;
        }
        return false;
    }

    bool parse_object(JsonVal& out) {
        ++i_;
        out = JsonVal{};
        out.type = JsonVal::Type::Object;
        skip_ws();
        if (i_ < s_.size() && s_[i_] == '}') { ++i_; return true; }
        while (i_ < s_.size()) {
            skip_ws();
            std::string key;
            if (!parse_string(key)) return false;
            skip_ws();
            if (i_ >= s_.size() || s_[i_] != ':') return false;
            ++i_;
            JsonVal val;
            if (!parse_value(val)) return false;
            out.obj[std::move(key)] = std::move(val);
            skip_ws();
            if (i_ >= s_.size()) return false;
            if (s_[i_] == '}') { ++i_; return true; }
            if (s_[i_] != ',') return false;
            ++i_;
        }
        return false;
    }
};

inline bool parse_json(std::string_view src, JsonVal& out) {
    JsonParser p(src);
    return p.parse(out);
}

} // namespace dshell
