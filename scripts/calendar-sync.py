#!/usr/bin/env python3
"""Cloud calendar sync for dshell (CalDAV / ICS / WebCal / local), stdlib only.

Commands (all print a single JSON object on stdout, never a traceback):
  list-accounts
  add-account    --name N --type <caldav|ics|local> --url U [--username U] [--password P] [--color C]
  remove-account --id ID
  test-account   --type T --url U [--username U] [--password P]
  sync           [--days 60]
  create-event   --title T --date YYYY-MM-DD [--start HH:MM] [--end HH:MM] [--allday]
                 [--location L] [--description D] [--account-id ID] [--meeting-url U]

Accounts live in ~/.config/dshell/calendars.json (0600). The merged event cache
is written to ~/.local/state/dshell/calendar-cache.json. Passwords may be
passed via --password or the DSHELL_CAL_PW environment variable (the QML side
uses the environment so secrets never appear in /proc/<pid>/cmdline).
"""
import argparse
import base64
import json
import os
import re
import ssl
import sys
import urllib.error
import urllib.request
import uuid
import xml.etree.ElementTree as ET
from datetime import datetime, timedelta, timezone

try:
    from zoneinfo import ZoneInfo
except Exception:  # pragma: no cover - very old Python
    ZoneInfo = None  # type: ignore

HOME = os.path.expanduser("~")
CONFIG_DIR = os.path.join(HOME, ".config", "dshell")
ACCOUNTS_FILE = os.path.join(CONFIG_DIR, "calendars.json")
STATE_DIR = os.path.join(HOME, ".local", "state", "dshell")
CACHE_FILE = os.path.join(STATE_DIR, "calendar-cache.json")
LOCAL_ICS = os.path.join(STATE_DIR, "local-calendar.ics")
USER_AGENT = "dshell-calendar/1.0"
HTTP_TIMEOUT = 15

DAY_MAP = {"MO": 0, "TU": 1, "WE": 2, "TH": 3, "FR": 4, "SA": 5, "SU": 6}

MEETING_PATTERNS = [
    r"https?://[A-Za-z0-9.\-]*meet\.google\.com/[A-Za-z0-9\-]+[^\s<>\"')\]]*",
    r"https?://[A-Za-z0-9.\-]*zoom\.us/j/[^\s<>\"')\]]+",
    r"https?://teams\.microsoft\.com/l/meetup-join/[^\s<>\"')\]]+",
    r"https?://[A-Za-z0-9.\-]*webex\.com/[^\s<>\"')\]]+",
    r"https?://meet\.jit\.si/[^\s<>\"')\]]+",
    r"https?://[A-Za-z0-9.\-]*jit\.si/[^\s<>\"')\]]+",
    r"https?://whereby\.com/[^\s<>\"')\]]+",
    r"https?://discord\.gg/[^\s<>\"')\]]+",
    r"https?://discord(?:app)?\.com/channels/[^\s<>\"')\]]+",
]
MEETING_RE = re.compile("|".join("(?:%s)" % p for p in MEETING_PATTERNS), re.IGNORECASE)

CALDAV_PRESETS = {
    "icloud": "https://caldav.icloud.com",
    "google": "https://apidata.googleusercontent.com/caldav/v2/",
    "google-caldav": "https://apidata.googleusercontent.com/caldav/v2/",
}


def emit(obj):
    sys.stdout.write(json.dumps(obj) + "\n")
    sys.stdout.flush()


def ensure_dir(path, mode=0o700):
    os.makedirs(path, exist_ok=True)
    try:
        os.chmod(path, mode)
    except OSError:
        pass


def write_json0600(path, obj):
    ensure_dir(os.path.dirname(path))
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(obj, f, indent=2)
        f.write("\n")
    try:
        os.chmod(tmp, 0o600)
    except OSError:
        pass
    os.replace(tmp, path)
    try:
        os.chmod(path, 0o600)
    except OSError:
        pass


def load_accounts():
    try:
        with open(ACCOUNTS_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
        accts = data.get("accounts") if isinstance(data, dict) else data
        return accts if isinstance(accts, list) else []
    except Exception:
        return []


def save_accounts(accounts):
    write_json0600(ACCOUNTS_FILE, {"accounts": accounts})


def mask_account(a):
    out = dict(a)
    if out.get("password"):
        out["password"] = "***"
    return out


def norm_type(raw):
    t = str(raw or "").strip().lower()
    if t in ("webcal", "webcals", "ics", "google-ics"):
        return "ics"
    if t in ("local",):
        return "local"
    if t in ("icloud", "google", "google-caldav", "nextcloud", "radicale", "caldav"):
        return "caldav"
    return t or "ics"


def norm_url(url):
    u = str(url or "").strip()
    if u.lower().startswith("webcal://"):
        u = "https://" + u[len("webcal://"):]
    elif u.lower().startswith("webcals://"):
        u = "https://" + u[len("webcals://"):]
    return u


def resolve_password(cli_pw):
    return cli_pw or os.environ.get("DSHELL_CAL_PW", "") or ""


def auth_headers(username, password):
    h = {"User-Agent": USER_AGENT}
    if username and password:
        tok = base64.b64encode(("%s:%s" % (username, password)).encode("utf-8")).decode("ascii")
        h["Authorization"] = "Basic " + tok
    return h


def http_request(method, url, username="", password="", body=None, extra_headers=None, timeout=HTTP_TIMEOUT):
    """Returns (status, headers_dict_lower, body_bytes). HTTPError is data, not raised."""
    headers = auth_headers(username, password)
    if extra_headers:
        headers.update(extra_headers)
    data = body.encode("utf-8") if isinstance(body, str) else body
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    ctx = ssl.create_default_context()
    try:
        with urllib.request.urlopen(req, timeout=timeout, context=ctx) as resp:
            return resp.status, {k.lower(): v for k, v in resp.headers.items()}, resp.read()
    except urllib.error.HTTPError as e:
        try:
            b = e.read()
        except Exception:
            b = b""
        hdrs = {}
        try:
            hdrs = {k.lower(): v for k, v in e.headers.items()}
        except Exception:
            pass
        return e.code, hdrs, b
    except Exception as e:  # URLError, ssl, timeout...
        raise RuntimeError(str(e) or e.__class__.__name__)


# ---------------------------------------------------------------- ICS parsing
def unfold(text):
    text = text.replace("\r\n", "\n").replace("\r", "\n")
    return re.sub(r"\n[ \t]", "", text)


def parse_prop(line):
    if ":" not in line:
        return line.strip().upper(), {}, ""
    left, value = line.split(":", 1)
    parts = left.split(";")
    name = parts[0].strip().upper()
    params = {}
    for p in parts[1:]:
        if "=" in p:
            k, v = p.split("=", 1)
            params[k.strip().upper()] = v.strip().strip('"')
    return name, params, value


def unescape_text(v):
    if v is None:
        return ""
    return (v.replace("\\n", "\n").replace("\\N", "\n")
             .replace("\\,", ",").replace("\\;", ";").replace("\\\\", "\\"))


def local_tz():
    return datetime.now().astimezone().tzinfo


def parse_dt(value, params=None):
    params = params or {}
    v = str(value or "").strip()
    if not v:
        return None, False
    # Date only
    m = re.match(r"^(\d{4})(\d{2})(\d{2})$", v)
    if m:
        y, mo, d = (int(x) for x in m.groups())
        return datetime(y, mo, d, tzinfo=local_tz()), True
    m = re.match(r"^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z)?$", v)
    if not m:
        # Tolerate ISO-ish values from nonstandard feeds
        try:
            dt = datetime.fromisoformat(v.replace("Z", "+00:00"))
            if dt.tzinfo is None:
                dt = dt.replace(tzinfo=local_tz())
            return dt, False
        except Exception:
            return None, False
    y, mo, d, hh, mm, ss, z = m.groups()
    tz = timezone.utc if z else None
    tzid = params.get("TZID", "")
    if not z and tzid and ZoneInfo is not None:
        try:
            tz = ZoneInfo(tzid)
        except Exception:
            tz = None
    if tz is None and not z:
        tz = local_tz()
    return datetime(int(y), int(mo), int(d), int(hh), int(mm), int(ss), tzinfo=tz), False


def parse_duration(v):
    m = re.match(r"^[+-]?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$", str(v or "").strip())
    if not m:
        return None
    w, d, h, mi, s = (int(x or 0) for x in m.groups())
    return timedelta(weeks=w, days=d, hours=h, minutes=mi, seconds=s)


def parse_rrule(value):
    out = {}
    for part in str(value or "").split(";"):
        if "=" in part:
            k, v = part.split("=", 1)
            out[k.strip().upper()] = v.strip()
    return out


def find_meeting_url(props):
    for key in ("X-GOOGLE-CONFERENCE", "URL"):
        for val in props.get(key, []):
            cand = (val[2] or "").strip()
            if key == "X-GOOGLE-CONFERENCE" and cand.lower().startswith(("http://", "https://")):
                return clean_url(cand)
            m = MEETING_RE.search(cand)
            if m:
                return clean_url(m.group(0))
    for key in ("LOCATION", "DESCRIPTION"):
        for val in props.get(key, []):
            m = MEETING_RE.search(val[2] or "")
            if m:
                return clean_url(m.group(0))
    return ""


def clean_url(u):
    return u.strip().rstrip(").,;\"'<>")


def split_vevents(text):
    text = unfold(text or "")
    blocks = []
    for m in re.finditer(r"BEGIN:VEVENT(.*?)END:VEVENT", text, flags=re.S | re.I):
        props = {}
        for line in m.group(1).split("\n"):
            if not line.strip():
                continue
            name, params, value = parse_prop(line)
            props.setdefault(name, []).append((name, params, value))
        blocks.append(props)
    return blocks


def first_prop(props, *names):
    for n in names:
        if props.get(n):
            return props[n][0]
    return None


def occurrence_starts(start, rrule, window_start, window_end):
    """Yield occurrence start datetimes (simple RRULE expansion)."""
    if not rrule:
        return [start]
    freq = (rrule.get("FREQ") or "").upper()
    interval = max(1, int(rrule.get("INTERVAL") or 1))
    count = int(rrule["COUNT"]) if rrule.get("COUNT", "").isdigit() else None
    until = None
    if rrule.get("UNTIL"):
        until, _ = parse_dt(rrule["UNTIL"])
        if until is not None and until.tzinfo is None:
            until = until.replace(tzinfo=local_tz())
    out = []
    seen = 0
    cap = 20000

    def ok(occ):
        nonlocal seen
        if until is not None and occ > until:
            return False
        seen += 1
        if count is not None and seen > count:
            return False
        if window_start <= occ <= window_end:
            out.append(occ)
        return True

    if freq == "DAILY":
        occ = start
        while occ <= window_end and seen <= cap:
            if not ok(occ):
                break
            occ = occ + timedelta(days=interval)
    elif freq == "WEEKLY":
        byday_raw = rrule.get("BYDAY") or rrule.get("BYDAY".lower()) or ""
        days = sorted(set(DAY_MAP[d] for d in re.findall(r"(MO|TU|WE|TH|FR|SA|SU)", byday_raw.upper()) if d in DAY_MAP))
        if not days:
            days = [start.weekday()]
        monday = start - timedelta(days=start.weekday())
        week = 0
        stop = False
        while not stop and seen <= cap:
            base = monday + timedelta(weeks=week * interval)
            if base > window_end and week > 0:
                break
            for wd in days:
                occ = base + timedelta(days=wd)
                occ = occ.replace(hour=start.hour, minute=start.minute, second=start.second, microsecond=0)
                if occ < start:
                    continue
                if occ > window_end and occ > start:
                    # Later weekdays this week also exceed the window.
                    if wd == days[-1]:
                        stop = True
                    continue
                if not ok(occ):
                    stop = True
                    break
            week += 1
            if count is not None and seen >= count:
                break
            if base + timedelta(weeks=interval) > window_end and monday + timedelta(weeks=(week) * interval) > window_end:
                # One more guard against unbounded loops for far-future masters.
                if monday + timedelta(weeks=week * interval) > window_end + timedelta(days=7):
                    break
    elif freq == "MONTHLY":
        occ = start
        idx = 0
        while occ <= window_end and seen <= cap:
            if not ok(occ):
                break
            idx += 1
            total = (start.year * 12 + (start.month - 1)) + idx * interval
            y, mo = divmod(total, 12)
            mo += 1
            # Clamp day to month length
            import calendar as _cal
            day = min(start.day, _cal.monthrange(y, mo)[1])
            occ = start.replace(year=y, month=mo, day=day)
    elif freq == "YEARLY":
        occ = start
        idx = 0
        while occ <= window_end and seen <= cap:
            if not ok(occ):
                break
            idx += 1
            try:
                occ = start.replace(year=start.year + idx * interval)
            except ValueError:  # Feb 29 -> Feb 28
                occ = start.replace(year=start.year + idx * interval, day=28)
    else:
        return [start]
    return out


def parse_ics_events(text, account, window_start, window_end):
    events = []
    for props in split_vevents(text):
        title_p = first_prop(props, "SUMMARY")
        start_p = first_prop(props, "DTSTART")
        if not start_p:
            continue
        start, all_day = parse_dt(start_p[2], start_p[1])
        if start is None:
            continue
        end_p = first_prop(props, "DTEND")
        end = None
        if end_p:
            end, _ = parse_dt(end_p[2], end_p[1])
        if end is None:
            dur_p = first_prop(props, "DURATION")
            dur = parse_duration(dur_p[2]) if dur_p else None
            if dur is not None:
                end = start + dur
            elif all_day:
                end = start + timedelta(days=1)
            else:
                end = start + timedelta(hours=1)
        uid_p = first_prop(props, "UID")
        uid = (uid_p[2].strip() if uid_p else uuid.uuid4().hex)
        desc_p = first_prop(props, "DESCRIPTION")
        loc_p = first_prop(props, "LOCATION")
        url_p = first_prop(props, "URL")
        description = unescape_text(desc_p[2]) if desc_p else ""
        location = unescape_text(loc_p[2]) if loc_p else ""
        url = (url_p[2].strip() if url_p else "")
        meeting = find_meeting_url(props)
        if not meeting and location.lower().startswith(("http://", "https://")) and MEETING_RE.search(location):
            meeting = clean_url(location.strip())

        exdates = set()
        for _n, params, val in props.get("EXDATE", []):
            for piece in val.split(","):
                dt, _ad = parse_dt(piece.strip(), params)
                if dt is not None:
                    exdates.add(dt.astimezone(timezone.utc).isoformat())

        rrule_p = first_prop(props, "RRULE")
        rrule = parse_rrule(rrule_p[2]) if rrule_p else {}
        starts = occurrence_starts(start, rrule, window_start, window_end)
        # RDATE additions
        for _n, params, val in props.get("RDATE", []):
            for piece in val.split(","):
                dt, _ad = parse_dt(piece.strip(), params)
                if dt is not None and window_start <= dt <= window_end and dt not in starts:
                    starts.append(dt)
        duration = end - start
        for occ in sorted(set(starts)):
            if occ.astimezone(timezone.utc).isoformat() in exdates:
                continue
            occ_end = occ + duration
            if occ_end < window_start or occ > window_end:
                continue
            occ_id = uid if occ == start and not rrule else "%s@%s" % (uid, occ.astimezone(timezone.utc).isoformat())
            s_ms = int(occ.timestamp() * 1000)
            e_ms = int(occ_end.timestamp() * 1000)
            events.append({
                "id": occ_id,
                "uid": uid,
                "title": unescape_text(title_p[2]) if title_p else "Event",
                "start": occ.astimezone().isoformat(),
                "end": occ_end.astimezone().isoformat(),
                "startMs": s_ms,
                "endMs": e_ms,
                "allDay": bool(all_day),
                "description": description,
                "location": location,
                "url": url,
                "meetingUrl": meeting,
                "accountId": account.get("id", "") if account else "",
                "accountName": account.get("name", "") if account else "",
                "source": account.get("type", "ics") if account else "ics",
            })
    return events


# ------------------------------------------------------------------ CalDAV
def _localname(tag):
    return tag.rsplit("}", 1)[-1] if "}" in tag else tag


def _parse_xml(body):
    try:
        return ET.fromstring(body)
    except Exception:
        return None


def _hrefs(root):
    out = []
    for el in root.iter():
        if _localname(el.tag) == "href" and el.text and el.text.strip():
            out.append(el.text.strip())
    return out


def _find_href_after(root, marker_local):
    """First href inside a response/prop element whose subtree mentions marker (best-effort)."""
    for el in root.iter():
        if _localname(el.tag) == marker_local:
            for sub in el.iter():
                if _localname(sub.tag) == "href" and sub.text:
                    return sub.text.strip()
    return ""


def _responses(root):
    return [el for el in root.iter() if _localname(el.tag) == "response"]


def _response_href_and_types(resp):
    href = ""
    types = set()
    for el in resp.iter():
        ln = _localname(el.tag)
        if ln == "href" and el.text and not href:
            href = el.text.strip()
        if ln == "resourcetype":
            for sub in el:
                types.add(_localname(sub.tag))
    return href, types


def propfind(url, username, password, depth="0", body=None, timeout=HTTP_TIMEOUT):
    if body is None:
        body = ('<?xml version="1.0" encoding="utf-8" ?>'
                '<D:propfind xmlns:D="DAV:"><D:prop>'
                '<D:current-user-principal/><D:resourcetype/><D:displayname/>'
                '</D:prop></D:propfind>')
    return http_request("PROPFIND", url, username, password, body=body,
                        extra_headers={"Depth": depth, "Content-Type": "application/xml; charset=utf-8"},
                        timeout=timeout)


def absolute_href(base_url, href):
    if not href:
        return ""
    if href.startswith(("http://", "https://")):
        return href
    from urllib.parse import urljoin
    return urljoin(base_url if base_url.endswith("/") else base_url + "/", href.lstrip("/")) if href.startswith("/") else urljoin(base_url, href)


def discover_calendars(base_url, username, password):
    """Return (list_of_calendar_collection_urls, error_or_None)."""
    base_url = norm_url(base_url).rstrip("/")
    if not base_url:
        return [], "Missing CalDAV URL"
    # 1) PROPFIND on the given URL itself (may already be a calendar/principal/home-set)
    status, _h, body = propfind(base_url + "/", username, password, depth="0")
    if status in (401, 403):
        return [], "Authentication failed (HTTP %d)" % status
    if status >= 400:
        return [], "CalDAV server returned HTTP %d" % status
    root = _parse_xml(body)
    if root is None:
        return [base_url + "/"], None
    # If the URL itself is a calendar collection, use it directly.
    for resp in _responses(root):
        href, types = _response_href_and_types(resp)
        if "calendar" in types:
            return [absolute_href(base_url, href or base_url + "/")], None
    principal_href = _find_href_after(root, "current-user-principal")
    principal_url = absolute_href(base_url, principal_href) if principal_href else ""
    home_url = ""
    # 2) PROPFIND principal for calendar-home-set
    if principal_url:
        s2, _h2, b2 = propfind(principal_url, username, password, depth="0",
                               body=('<?xml version="1.0" encoding="utf-8" ?>'
                                     '<D:propfind xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav"><D:prop>'
                                     '<C:calendar-home-set/><D:resourcetype/>'
                                     '</D:prop></D:propfind>'))
        if s2 < 400:
            r2 = _parse_xml(b2)
            if r2 is not None:
                home_href = _find_href_after(r2, "calendar-home-set")
                if home_href:
                    home_url = absolute_href(principal_url, home_href)
    search_url = home_url or principal_url or (base_url + "/")
    # 3) PROPFIND depth 1 on home-set (or base) collecting calendar collections
    collections = []
    s3, _h3, b3 = propfind(search_url, username, password, depth="1",
                           body=('<?xml version="1.0" encoding="utf-8" ?>'
                                 '<D:propfind xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav"><D:prop>'
                                 '<D:resourcetype/><C:supported-calendar-component-set/>'
                                 '</D:prop></D:propfind>'))
    if s3 < 400:
        r3 = _parse_xml(b3)
        if r3 is not None:
            for resp in _responses(r3):
                href, types = _response_href_and_types(resp)
                if "calendar" in types and href:
                    collections.append(absolute_href(search_url, href))
    if collections:
        # De-dupe preserving order
        seen = set()
        uniq = []
        for c in collections:
            if c not in seen:
                seen.add(c)
                uniq.append(c)
        return uniq, None
    # Fallback: REPORT directly against the supplied URL / principal.
    return [search_url.rstrip("/") + "/"], None


def caldav_report(url, username, password, window_start, window_end):
    def fmt(dt):
        return dt.astimezone(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    body = ('<?xml version="1.0" encoding="utf-8" ?>'
            '<C:calendar-query xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">'
            '<D:prop><D:getetag/><C:calendar-data/></D:prop>'
            '<C:filter><C:comp-filter name="VCALENDAR"><C:comp-filter name="VEVENT">'
            '<C:time-range start="%s" end="%s"/>'
            '</C:comp-filter></C:comp-filter></C:filter></C:calendar-query>' % (fmt(window_start), fmt(window_end)))
    status, _h, resp_body = http_request(
        "REPORT", url, username, password, body=body,
        extra_headers={"Depth": "1", "Content-Type": "application/xml; charset=utf-8"})
    if status in (401, 403):
        raise RuntimeError("Authentication failed (HTTP %d)" % status)
    if status >= 400:
        raise RuntimeError("REPORT failed with HTTP %d" % status)
    texts = []
    root = _parse_xml(resp_body)
    if root is not None:
        for el in root.iter():
            if _localname(el.tag) == "calendar-data" and el.text and "BEGIN:VCALENDAR" in el.text:
                texts.append(el.text)
    if not texts:
        decoded = resp_body.decode("utf-8", errors="ignore")
        if "BEGIN:VCALENDAR" in decoded:
            texts.append(decoded)
    return texts


# -------------------------------------------------------------------- sync
def fetch_account_events(account, window_start, window_end, errors):
    atype = norm_type(account.get("type", "ics"))
    url = norm_url(account.get("url", ""))
    username = account.get("username", "") or ""
    password = account.get("password", "") or ""
    out = []
    try:
        if atype == "local":
            path = os.path.expanduser(url or LOCAL_ICS)
            if os.path.isfile(path):
                with open(path, "r", encoding="utf-8", errors="replace") as f:
                    out = parse_ics_events(f.read(), account, window_start, window_end)
            return out
        if atype == "caldav":
            collections, err = discover_calendars(url, username, password)
            if err:
                errors.append({"account": account.get("name", url), "error": err})
                return out
            for coll in collections:
                try:
                    for text in caldav_report(coll, username, password, window_start, window_end):
                        out.extend(parse_ics_events(text, account, window_start, window_end))
                except Exception as e:
                    errors.append({"account": account.get("name", url), "error": str(e)})
            return out
        # ics / webcal
        if not url:
            errors.append({"account": account.get("name", ""), "error": "Missing URL"})
            return out
        status, _h, body = http_request("GET", url, username, password,
                                        extra_headers={"Accept": "text/calendar, text/plain, */*"})
        if status in (401, 403):
            errors.append({"account": account.get("name", url), "error": "Authentication failed (HTTP %d)" % status})
            return out
        if status >= 400:
            errors.append({"account": account.get("name", url), "error": "HTTP %d" % status})
            return out
        out = parse_ics_events(body.decode("utf-8", errors="replace"), account, window_start, window_end)
        return out
    except Exception as e:
        errors.append({"account": account.get("name", url), "error": str(e)})
        return out


def do_sync(days):
    ensure_dir(STATE_DIR, 0o700)
    ensure_dir(CONFIG_DIR, 0o700)
    now = datetime.now().astimezone()
    window_start = now - timedelta(days=31)
    window_end = now + timedelta(days=max(1, int(days)))
    accounts = load_accounts()
    errors = []
    events = []
    seen_local = False
    for a in accounts:
        if a.get("enabled") is False:
            continue
        if norm_type(a.get("type")) == "local":
            seen_local = True
        events.extend(fetch_account_events(a, window_start, window_end, errors))
    # Always include the local calendar file when it exists and no local
    # account already covered it.
    if not seen_local and os.path.isfile(LOCAL_ICS):
        local_acct = {"id": "local", "name": "Local", "type": "local", "url": LOCAL_ICS}
        events.extend(fetch_account_events(local_acct, window_start, window_end, errors))
    # De-dupe by uid+start (fall back to title+start).
    dedup = {}
    for ev in events:
        key = (ev.get("uid") or ev.get("id") or "", ev.get("start", ""))
        if ev.get("uid"):
            dedup[key] = ev
        else:
            dedup[(ev.get("title", ""), ev.get("start", ""))] = ev
    events = sorted(dedup.values(), key=lambda e: e.get("startMs", 0))
    synced_at = datetime.now(timezone.utc).astimezone().isoformat()
    cache = {"syncedAt": synced_at, "count": len(events), "errors": errors, "events": events}
    try:
        write_json0600(CACHE_FILE, cache)
    except Exception as e:
        errors.append({"account": "", "error": "Could not write cache: %s" % e})
        cache["errors"] = errors
    emit({"ok": True, "syncedAt": synced_at, "count": len(events), "errors": errors, "events": events})
    return 0


# ------------------------------------------------------------------ commands
def cmd_list_accounts(_args):
    accounts = load_accounts()
    emit({"ok": True, "count": len(accounts), "accounts": [mask_account(a) for a in accounts]})
    return 0


def cmd_add_account(args):
    atype = norm_type(args.type)
    url = norm_url(args.url or "")
    name = (args.name or "").strip()
    password = resolve_password(args.password)
    preset_key = str(args.type or "").strip().lower()
    if atype == "local":
        if not url:
            url = LOCAL_ICS
        if not name:
            name = "Local"
    elif atype == "caldav":
        if not url and preset_key in CALDAV_PRESETS:
            url = CALDAV_PRESETS[preset_key]
        if preset_key == "icloud" and not name:
            name = "iCloud"
        elif preset_key in ("nextcloud", "radicale") and not name:
            name = "Nextcloud"
        elif not name:
            name = "CalDAV"
    else:
        if not name:
            name = "Google Calendar" if "google" in preset_key else "ICS Calendar"
    accounts = load_accounts()
    existing = None
    for a in accounts:
        if a.get("name") == name and norm_type(a.get("type")) == atype and norm_url(a.get("url", "")) == url:
            existing = a
            break
    if existing is None:
        existing = {"id": uuid.uuid4().hex}
        accounts.append(existing)
    existing.update({
        "name": name,
        "type": atype,
        "url": url,
        "username": args.username or existing.get("username", ""),
        "enabled": True,
    })
    if password:
        existing["password"] = password
    if args.color:
        existing["color"] = args.color
    save_accounts(accounts)
    if atype == "local":
        # Make sure the backing file exists so later syncs/tests see it.
        try:
            ensure_dir(os.path.dirname(os.path.expanduser(url)), 0o700)
            if not os.path.exists(os.path.expanduser(url)):
                new_local_ics(os.path.expanduser(url))
        except Exception:
            pass
    emit({"ok": True, "account": mask_account(existing), "accounts": [mask_account(a) for a in accounts]})
    return 0


def cmd_remove_account(args):
    accounts = load_accounts()
    target = str(args.id or "").strip()
    before = len(accounts)
    kept = [a for a in accounts if str(a.get("id")) != target and a.get("name") != target]
    removed = len(kept) != before
    if removed:
        save_accounts(kept)
    emit({"ok": removed, "error": "" if removed else "Account not found",
          "accounts": [mask_account(a) for a in kept]})
    return 0


def cmd_test_account(args):
    atype = norm_type(args.type)
    url = norm_url(args.url or "")
    username = args.username or ""
    password = resolve_password(args.password)
    try:
        if atype == "local":
            path = os.path.expanduser(url or LOCAL_ICS)
            if os.path.isfile(path):
                with open(path, "r", encoding="utf-8", errors="replace") as f:
                    n = len(split_vevents(f.read()))
                emit({"ok": True, "message": "Local calendar found (%d event(s))" % n, "calendarCount": 1})
            else:
                emit({"ok": True, "message": "Local calendar will be created on first event", "calendarCount": 1})
            return 0
        if atype == "caldav":
            if not url and str(args.type).lower() in CALDAV_PRESETS:
                url = CALDAV_PRESETS[str(args.type).lower()]
            collections, err = discover_calendars(url, username, password)
            if err:
                emit({"ok": False, "message": err, "calendarCount": 0})
                return 0
            # Probe one REPORT to prove read access (best-effort count of events).
            now = datetime.now().astimezone()
            probe = 0
            try:
                texts = caldav_report(collections[0], username, password,
                                      now - timedelta(days=1), now + timedelta(days=30))
                for t in texts:
                    probe += len(split_vevents(t))
            except Exception:
                probe = 0
            emit({"ok": True, "message": "Connected · %d calendar(s) discovered" % len(collections),
                  "calendarCount": len(collections), "eventCount": probe})
            return 0
        # ICS / WebCal
        if not url:
            emit({"ok": False, "message": "Missing URL", "calendarCount": 0})
            return 0
        status, _h, body = http_request("GET", url, username, password,
                                        extra_headers={"Accept": "text/calendar, text/plain, */*"})
        if status in (401, 403):
            emit({"ok": False, "message": "Authentication failed (HTTP %d)" % status, "calendarCount": 0})
            return 0
        if status >= 400:
            emit({"ok": False, "message": "HTTP %d" % status, "calendarCount": 0})
            return 0
        text = body.decode("utf-8", errors="replace")
        if "BEGIN:VCALENDAR" not in text.upper():
            emit({"ok": False, "message": "Response is not an iCalendar feed", "calendarCount": 0})
            return 0
        ncal = max(1, text.upper().count("BEGIN:VCALENDAR"))
        nev = len(split_vevents(text))
        emit({"ok": True, "message": "Connected · %d event(s) in feed" % nev,
              "calendarCount": ncal, "eventCount": nev})
        return 0
    except RuntimeError as e:
        emit({"ok": False, "message": str(e), "calendarCount": 0})
        return 0
    except Exception as e:
        emit({"ok": False, "message": str(e) or "Connection failed", "calendarCount": 0})
        return 0


def escape_text(v):
    return (str(v or "").replace("\\", "\\\\").replace(";", "\\;")
            .replace(",", "\\,").replace("\r\n", "\\n").replace("\n", "\\n").replace("\r", "\\n"))


def fold_line(line):
    # Fold at 73 chars with a leading space on continuations (ASCII-safe enough).
    if len(line) <= 75:
        return line
    parts = [line[:73]]
    rest = line[73:]
    while rest:
        parts.append(" " + rest[:72])
        rest = rest[72:]
    return "\r\n".join(parts)


def new_local_ics(path):
    ensure_dir(os.path.dirname(path), 0o700)
    header = ("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//dshell//calendar-sync//EN\r\n"
              "CALSCALE:GREGORIAN\r\nMETHOD:PUBLISH\r\n")
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(header)
        f.write("END:VCALENDAR\r\n")


def append_to_local_ics(path, vevent_lines):
    ensure_dir(os.path.dirname(path), 0o700)
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        new_local_ics(path)
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        content = f.read()
    block = "\r\n".join(fold_line(l) for l in vevent_lines) + "\r\n"
    if "END:VCALENDAR" in content:
        content = content.replace("END:VCALENDAR", block + "END:VCALENDAR", 1)
    else:
        content = content.rstrip("\r\n") + "\r\n" + block + "END:VCALENDAR\r\n"
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(content)


def cmd_create_event(args):
    title = (args.title or "").strip()
    if not title:
        emit({"ok": False, "error": "Title is required"})
        return 0
    date_s = (args.date or "").strip()
    m = re.match(r"^(\d{4})-(\d{2})-(\d{2})$", date_s)
    if not m:
        emit({"ok": False, "error": "Date must be YYYY-MM-DD"})
        return 0
    y, mo, dd = (int(x) for x in m.groups())
    all_day = bool(args.allday) or not (args.start or "").strip()
    def parse_hm(v, default_h, default_m):
        v = (v or "").strip()
        if not v:
            return default_h, default_m
        mm = re.match(r"^(\d{1,2}):(\d{2})$", v)
        if not mm:
            raise ValueError("Time must be HH:MM")
        return int(mm.group(1)), int(mm.group(2))
    try:
        sh, sm = parse_hm(args.start, 9, 0)
        eh, em = parse_hm(args.end, sh + 1 if sh < 23 else sh, sm)
    except ValueError as e:
        emit({"ok": False, "error": str(e)})
        return 0
    tz = local_tz()
    try:
        start_dt = datetime(y, mo, dd, tzinfo=tz) if all_day else datetime(y, mo, dd, sh, sm, tzinfo=tz)
        if all_day:
            end_dt = start_dt + timedelta(days=1)
        else:
            end_dt = datetime(y, mo, dd, eh, em, tzinfo=tz)
            if end_dt <= start_dt:
                end_dt = start_dt + timedelta(hours=1)
    except ValueError as e:
        emit({"ok": False, "error": str(e)})
        return 0

    meeting_url = clean_url(args.meeting_url or "")
    location = (args.location or "").strip()
    # A meeting URL typed into the location box becomes the meeting link.
    if not meeting_url and location:
        found = MEETING_RE.search(location)
        if found:
            meeting_url = clean_url(found.group(0))
            if location.strip().lower().startswith(("http://", "https://")):
                location = ""
    description = (args.description or "").strip()
    if meeting_url:
        line = "Meeting: " + meeting_url
        description = (line + "\n\n" + description).strip() if description else line

    uid = "%s@dshell" % uuid.uuid4().hex
    stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    lines = ["BEGIN:VEVENT", "UID:" + uid, "DTSTAMP:" + stamp]
    if all_day:
        lines.append("DTSTART;VALUE=DATE:" + start_dt.strftime("%Y%m%d"))
        lines.append("DTEND;VALUE=DATE:" + end_dt.strftime("%Y%m%d"))
    else:
        lines.append("DTSTART:" + start_dt.strftime("%Y%m%dT%H%M%S"))
        lines.append("DTEND:" + end_dt.strftime("%Y%m%dT%H%M%S"))
    lines.append("SUMMARY:" + escape_text(title))
    if location:
        lines.append("LOCATION:" + escape_text(location))
    if description:
        lines.append("DESCRIPTION:" + escape_text(description))
    if meeting_url:
        lines.append("URL:" + meeting_url)
    lines.append("END:VEVENT")
    ics_block = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//dshell//calendar-sync//EN\r\n" + \
                "\r\n".join(fold_line(l) for l in lines) + "\r\nEND:VCALENDAR\r\n"

    account = None
    if args.account_id:
        for a in load_accounts():
            if str(a.get("id")) == str(args.account_id):
                account = a
                break
        if account is None:
            emit({"ok": False, "error": "Account not found"})
            return 0

    where = "local"
    try:
        if account is not None and norm_type(account.get("type")) == "caldav" and account.get("url"):
            base = norm_url(account["url"]).rstrip("/")
            put_url = base + "/" + uid + ".ics"
            status, _h, _b = http_request(
                "PUT", put_url, account.get("username", ""), account.get("password", ""),
                body=ics_block.encode("utf-8"),
                extra_headers={"Content-Type": "text/calendar; charset=utf-8"})
            if status >= 400:
                emit({"ok": False, "error": "CalDAV PUT failed with HTTP %d" % status})
                return 0
            where = "caldav"
        else:
            path = LOCAL_ICS
            if account is not None and norm_type(account.get("type")) == "local" and account.get("url"):
                path = os.path.expanduser(norm_url(account["url"]))
            append_to_local_ics(path, lines)
    except Exception as e:
        emit({"ok": False, "error": str(e) or "Could not create event"})
        return 0

    event = {
        "id": uid, "uid": uid, "title": title,
        "start": start_dt.astimezone().isoformat(), "end": end_dt.astimezone().isoformat(),
        "startMs": int(start_dt.timestamp() * 1000), "endMs": int(end_dt.timestamp() * 1000),
        "allDay": all_day, "description": description, "location": location,
        "url": meeting_url, "meetingUrl": meeting_url,
        "accountId": account.get("id", "") if account else "local",
        "accountName": account.get("name", "Local") if account else "Local",
        "source": where,
    }
    # Refresh the merged cache (without printing a second JSON line).
    try:
        _refresh_cache_quietly()
    except Exception:
        pass
    emit({"ok": True, "message": "Event created", "where": where, "event": event})
    return 0


def _refresh_cache_quietly(days=60):
    now = datetime.now().astimezone()
    window_start = now - timedelta(days=31)
    window_end = now + timedelta(days=max(1, int(days)))
    events = []
    errors = []
    seen_local = False
    for a in load_accounts():
        if a.get("enabled") is False:
            continue
        if norm_type(a.get("type")) == "local":
            seen_local = True
        events.extend(fetch_account_events(a, window_start, window_end, errors))
    if not seen_local and os.path.isfile(LOCAL_ICS):
        events.extend(fetch_account_events(
            {"id": "local", "name": "Local", "type": "local", "url": LOCAL_ICS},
            window_start, window_end, errors))
    dedup = {}
    for ev in events:
        dedup[(ev.get("uid") or ev.get("title", ""), ev.get("start", ""))] = ev
    events = sorted(dedup.values(), key=lambda e: e.get("startMs", 0))
    write_json0600(CACHE_FILE, {
        "syncedAt": datetime.now(timezone.utc).astimezone().isoformat(),
        "count": len(events), "errors": errors, "events": events})


def cmd_update_account(args):
    accounts = load_accounts()
    target = None
    for a in accounts:
        if str(a.get("id")) == str(args.id):
            target = a
            break
    if target is None:
        emit({"ok": False, "error": "Account not found"})
        return 0
    if args.name is not None and str(args.name).strip():
        target["name"] = str(args.name).strip()
    if args.url is not None and str(args.url).strip():
        target["url"] = norm_url(args.url)
    if args.color is not None:
        target["color"] = str(args.color).strip()
    if args.username is not None:
        target["username"] = str(args.username).strip()
    pw = resolve_password(args.password)
    if pw:
        target["password"] = pw
    if args.enabled is not None:
        val = str(args.enabled).strip().lower()
        target["enabled"] = val not in ("false", "0", "no", "off")
    save_accounts(accounts)
    emit({"ok": True, "account": mask_account(target), "accounts": [mask_account(x) for x in accounts]})
    return 0


def cmd_clear_cache(_args):
    try:
        if os.path.isfile(CACHE_FILE):
            os.remove(CACHE_FILE)
    except OSError as e:
        emit({"ok": False, "error": str(e)})
        return 0
    emit({"ok": True, "message": "Calendar cache cleared"})
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description="dshell cloud calendar sync")
    sub = parser.add_subparsers(dest="command")

    sub.add_parser("list-accounts")

    p_add = sub.add_parser("add-account")
    p_add.add_argument("--name", default="")
    p_add.add_argument("--type", default="ics", dest="type")
    p_add.add_argument("--url", default="")
    p_add.add_argument("--username", default="")
    p_add.add_argument("--password", default="")
    p_add.add_argument("--color", default="")

    p_rm = sub.add_parser("remove-account")
    p_rm.add_argument("--id", required=True)

    p_upd = sub.add_parser("update-account")
    p_upd.add_argument("--id", required=True)
    p_upd.add_argument("--name", default=None)
    p_upd.add_argument("--url", default=None)
    p_upd.add_argument("--color", default=None)
    p_upd.add_argument("--username", default=None)
    p_upd.add_argument("--password", default="")
    p_upd.add_argument("--enabled", default=None)

    sub.add_parser("clear-cache")

    p_test = sub.add_parser("test-account")
    p_test.add_argument("--type", default="ics", dest="type")
    p_test.add_argument("--url", default="")
    p_test.add_argument("--username", default="")
    p_test.add_argument("--password", default="")

    p_sync = sub.add_parser("sync")
    p_sync.add_argument("--days", type=int, default=60)

    p_create = sub.add_parser("create-event")
    p_create.add_argument("--title", required=True)
    p_create.add_argument("--date", required=True)
    p_create.add_argument("--start", default="")
    p_create.add_argument("--end", default="")
    p_create.add_argument("--allday", action="store_true")
    p_create.add_argument("--location", default="")
    p_create.add_argument("--description", default="")
    p_create.add_argument("--account-id", default="")
    p_create.add_argument("--meeting-url", default="")

    args = parser.parse_args(argv)
    handlers = {
        "list-accounts": cmd_list_accounts,
        "add-account": cmd_add_account,
        "update-account": cmd_update_account,
        "remove-account": cmd_remove_account,
        "clear-cache": cmd_clear_cache,
        "test-account": cmd_test_account,
        "create-event": cmd_create_event,
    }
    try:
        if args.command == "sync":
            return do_sync(args.days)
        handler = handlers.get(args.command)
        if handler is None:
            emit({"ok": False, "error": "Unknown command: %s" % (args.command or "")})
            return 2
        return handler(args)
    except BrokenPipeError:
        return 0
    except Exception as e:  # JSON, never a traceback
        try:
            emit({"ok": False, "error": str(e) or e.__class__.__name__})
        except Exception:
            pass
        return 1


if __name__ == "__main__":
    sys.exit(main())
