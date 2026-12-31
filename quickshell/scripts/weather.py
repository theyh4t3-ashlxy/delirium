#!/usr/bin/env python3
"""
weather.py — Open-Meteo current weather + daily hi/low helper with runtime cache
for Quickshell's Clock & Calendar widget (zero API keys required).
"""
import json
import os
import re
import sys
import time
from pathlib import Path

def _cache_path() -> Path:
    rt = (os.environ.get("XDG_RUNTIME_DIR") or "").strip()
    if rt:
        return Path(rt) / "quickshell_weather_cache.json"
    state_dir = Path.home() / ".local" / "state" / "quickshell"
    state_dir.mkdir(parents=True, exist_ok=True, mode=0o700)
    return state_dir / "weather_cache.json"


CACHE_PATH = _cache_path()
CACHE_TTL = 900  # 15 minutes

_US_STATES = {
    "al": "alabama", "ak": "alaska", "az": "arizona", "ar": "arkansas",
    "ca": "california", "co": "colorado", "ct": "connecticut", "de": "delaware",
    "fl": "florida", "ga": "georgia", "hi": "hawaii", "id": "idaho",
    "il": "illinois", "in": "indiana", "ia": "iowa", "ks": "kansas",
    "ky": "kentucky", "la": "louisiana", "me": "maine", "md": "maryland",
    "ma": "massachusetts", "mi": "michigan", "mn": "minnesota", "ms": "mississippi",
    "mo": "missouri", "mt": "montana", "ne": "nebraska", "nv": "nevada",
    "nh": "new hampshire", "nj": "new jersey", "nm": "new mexico", "ny": "new york",
    "nc": "north carolina", "nd": "north dakota", "oh": "ohio", "ok": "oklahoma",
    "or": "oregon", "pa": "pennsylvania", "ri": "rhode island", "sc": "south carolina",
    "sd": "south dakota", "tn": "tennessee", "tx": "texas", "ut": "utah",
    "vt": "vermont", "va": "virginia", "wa": "washington", "wv": "west virginia",
    "wi": "wisconsin", "wy": "wyoming", "dc": "district of columbia",
}


def _esc(val: str) -> str:
    return (
        str(val or "")
        .replace("\\", "\\\\")
        .replace("\x00", "\\0")
        .replace("\r", "\\r")
        .replace("\n", "\\n")
        .replace("=", "\\e")
        .replace(",", "\\c")
        .replace(";", "\\s")
        .replace("|", "\\p")
    )


def _sanitize_display(val: str) -> str:
    cleaned = re.sub(
        r"\x1b(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\|(?=\x1b)|$)|[ -/]*[@-~]|.?)",
        "",
        str(val or ""),
    )
    cleaned = re.sub(r"[\x00-\x1f\x7f]+", " ", cleaned)
    return " ".join(cleaned.split())


MAX_API_BYTES = 1 * 1024 * 1024


def _is_public_hostname(hostname: str) -> bool:
    import ipaddress
    import socket

    host = (hostname or "").strip().rstrip(".").lower()
    if not host or host in ("localhost", "localhost.localdomain") or host.endswith(".local"):
        return False
    try:
        infos = socket.getaddrinfo(host, None, type=socket.SOCK_STREAM)
    except OSError:
        return False
    if not infos:
        return False
    for info in infos:
        try:
            ip = ipaddress.ip_address(info[4][0])
        except ValueError:
            return False
        if ip.is_private or ip.is_loopback or ip.is_link_local or ip.is_reserved or ip.is_unspecified or ip.is_multicast:
            return False
    return True


def _validate_https_url(url: str) -> None:
    import urllib.parse

    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme.lower() != "https":
        raise ValueError(f"disallowed url scheme '{parsed.scheme or 'none'}'")
    if not parsed.hostname or not _is_public_hostname(parsed.hostname):
        raise ValueError(f"refusing non-public or unresolvable host '{parsed.hostname or ''}'")


def _fetch_json(url: str, timeout: int = 6) -> dict:
    import urllib.parse
    import urllib.request

    _validate_https_url(url)

    class _BoundedHttpsRedirectHandler(urllib.request.HTTPRedirectHandler):
        def __init__(self):
            self._count = 0

        def redirect_request(self, req, fp, code, msg, headers, newurl):
            self._count += 1
            if self._count > 5:
                raise ValueError("too many redirects")
            resolved = urllib.parse.urljoin(req.full_url, newurl)
            _validate_https_url(resolved)
            return super().redirect_request(req, fp, code, msg, headers, resolved)

    opener = urllib.request.build_opener(_BoundedHttpsRedirectHandler())
    req = urllib.request.Request(url, headers={"User-Agent": "quickshell-weather/1.0"})
    with opener.open(req, timeout=timeout) as resp:
        raw = resp.read(MAX_API_BYTES + 1)
        if len(raw) > MAX_API_BYTES:
            raise ValueError("weather api response exceeded size limit")
        return json.loads(raw.decode("utf-8"))


def _wmo_condition(code: int) -> str:
    if code == 0:
        return "clear"
    if code in (1, 2):
        return "partly cloudy"
    if code == 3:
        return "overcast"
    if code in (45, 48):
        return "foggy"
    if code in (51, 53, 55, 56, 57):
        return "drizzle"
    if code in (61, 63, 65, 66, 67, 80, 81, 82):
        return "rain"
    if code in (71, 73, 75, 77, 85, 86):
        return "snow"
    if code in (95, 96, 99):
        return "thunderstorm"
    return "cloudy"


def _pick_geocode_match(results: list[dict], region_hint: str = "") -> dict:
    hint = region_hint.strip().lower()
    if not hint:
        return results[0]
    state_full = _US_STATES.get(hint, hint)
    for r in results:
        admin = str(r.get("admin1") or "").strip().lower()
        cc = str(r.get("country_code") or "").strip().lower()
        if admin == state_full or (len(hint) >= 3 and admin.startswith(hint)) or cc == hint:
            return r
    return results[0]


def _resolve_coords(query: str) -> tuple[float, float, str]:
    import urllib.parse

    q = (query or "").strip()
    if q:
        url = "https://geocoding-api.open-meteo.com/v1/search?count=5&language=en&format=json&name=" + urllib.parse.quote(q)
        data = _fetch_json(url)
        results = data.get("results") or []
        chosen: dict | None = results[0] if results else None

        if not results and "," in q:
            city_part, region_part = [p.strip() for p in q.split(",", 1)]
            if city_part:
                url2 = "https://geocoding-api.open-meteo.com/v1/search?count=8&language=en&format=json&name=" + urllib.parse.quote(city_part)
                data2 = _fetch_json(url2)
                results2 = data2.get("results") or []
                if results2:
                    chosen = _pick_geocode_match(results2, region_part)

        if chosen is not None:
            name = chosen.get("name", q)
            admin = chosen.get("admin1", "")
            label = f"{name}, {admin}" if admin else name
            return float(chosen["latitude"]), float(chosen["longitude"]), label
        raise RuntimeError(f"location not found: {q}")

    # Fallback: IP geolocation (tries ipwho.is then ipapi.co)
    for url in ("https://ipwho.is/", "https://ipapi.co/json/"):
        try:
            geo = _fetch_json(url, timeout=5)
            lat = geo.get("latitude")
            lon = geo.get("longitude")
            city = geo.get("city") or ""
            region = geo.get("region_code") or geo.get("region") or ""
            if lat is not None and lon is not None:
                label = f"{city}, {region}".strip(", ") or "local"
                return float(lat), float(lon), label
        except Exception:
            continue

    raise RuntimeError("could not resolve location (offline or dns failed)")


def get_weather(location: str = "", force: bool = False) -> dict:
    loc_key = (location or "").strip().lower()
    now = time.time()

    if not force and CACHE_PATH.is_file():
        try:
            cached = json.loads(CACHE_PATH.read_text(encoding="utf-8"))
            if cached.get("_key") == loc_key and (now - cached.get("_ts", 0)) < CACHE_TTL:
                return cached
        except Exception:
            pass

    lat, lon, city_label = _resolve_coords(location)
    url = (
        f"https://api.open-meteo.com/v1/forecast?"
        f"latitude={lat:.4f}&longitude={lon:.4f}"
        f"&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
        f"&daily=temperature_2m_max,temperature_2m_min"
        f"&forecast_days=1&timezone=auto"
    )
    data = _fetch_json(url)
    cur = data.get("current") or {}
    daily = data.get("daily") or {}

    def _num(v, default: float) -> float:
        return default if v is None else float(v)

    temp_c = _num(cur.get("temperature_2m"), 0.0)
    feels_c = _num(cur.get("apparent_temperature"), temp_c)
    hi_list = daily.get("temperature_2m_max") or [temp_c]
    lo_list = daily.get("temperature_2m_min") or [temp_c]
    hi_c = _num(hi_list[0], temp_c)
    lo_c = _num(lo_list[0], temp_c)
    code = int(cur.get("weather_code") if cur.get("weather_code") is not None else 0)

    res = {
        "ok": True,
        "_key": loc_key,
        "_ts": now,
        "city": city_label,
        "temp_c": round(temp_c, 1),
        "temp_f": round(temp_c * 9.0 / 5.0 + 32.0, 1),
        "feels_c": round(feels_c, 1),
        "feels_f": round(feels_c * 9.0 / 5.0 + 32.0, 1),
        "high_c": round(hi_c, 1),
        "high_f": round(hi_c * 9.0 / 5.0 + 32.0, 1),
        "low_c": round(lo_c, 1),
        "low_f": round(lo_c * 9.0 / 5.0 + 32.0, 1),
        "humidity": int(cur.get("relative_humidity_2m") if cur.get("relative_humidity_2m") is not None else 0),
        "wind_kmh": round(_num(cur.get("wind_speed_10m"), 0.0), 1),
        "code": code,
        "cond": _wmo_condition(code),
        "is_day": bool(cur.get("is_day") if cur.get("is_day") is not None else 1),
    }

    import tempfile

    tmp = ""
    try:
        CACHE_PATH.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        fd, tmp = tempfile.mkstemp(prefix=".wx_", dir=str(CACHE_PATH.parent))
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(res))
        os.replace(tmp, CACHE_PATH)
        tmp = ""
    except OSError:
        if tmp:
            try:
                os.unlink(tmp)
            except OSError:
                pass
    return res


def _wmo_icon(code: int, is_day: bool = True) -> str:
    if code == 0:
        return "󰖙" if is_day else "󰖔"
    if code in (1, 2):
        return "󰖕" if is_day else "󰼱"
    if code == 3:
        return "󰖐"
    if code in (45, 48):
        return "󰖑"
    if code in (51, 53, 55, 56, 57):
        return "󰖗"
    if code in (61, 63, 65, 66, 67, 80, 81, 82):
        return "󰖖"
    if code in (71, 73, 75, 77, 85, 86):
        return "󰖘"
    if code in (95, 96, 99):
        return "󰖓"
    return "󰖐"


class _FallbackStyle:
    reset = bold = dim = cyan = blue = green = yellow = red = magenta = ""


def _get_ui():
    try:
        from _cli_ui import get_style, is_pretty_cli, render_box, render_help_box, render_kv_tree, term_size
        return get_style, is_pretty_cli, render_box, render_help_box, render_kv_tree, term_size
    except ImportError:
        def _fb_style(force=None):
            return _FallbackStyle()

        def _fb_is_pretty(argv, binary_names, raw_cmds=()):
            flags = argv[:argv.index("--")] if "--" in argv else argv
            if "--kv" in flags:
                return False
            if any(f in flags for f in ("--pretty", "--json", "-h", "--help")):
                return True
            return False

        def _fb_box(lines, width=76, title="", style=None, border_color=""):
            return ([title] if title else []) + list(lines)

        def _fb_help(prog, tagline, sections, icon="", max_width=76, border_color="", style=None):
            out = [f"{prog} - {tagline}"]
            for _t, rows in sections:
                for c, d in rows:
                    out.append(f"  {c:<24} {d}")
            return out

        def _fb_kv(rows, key_width=10, style=None):
            return [f"{k}: {v}" for k, v in rows]

        def _fb_term():
            return (80, 24)

        return _fb_style, _fb_is_pretty, _fb_box, _fb_help, _fb_kv, _fb_term


def _pretty_weather(w: dict, as_json: bool = False) -> None:
    get_style, _, render_box, _, render_kv_tree, term_size = _get_ui()
    if as_json:
        clean = {k: v for k, v in w.items() if not k.startswith("_")}
        print(json.dumps(clean, indent=2))
        return
    st = get_style()
    icon = _wmo_icon(int(w.get("code", 0)), bool(w.get("is_day", True)))
    try:
        tc = float(w.get("temp_c", 0))
        tcol = st.blue if tc <= 5 else (st.green if tc <= 24 else (st.yellow if tc <= 31 else st.red))
    except Exception:
        tcol = st.green
    city_disp = _sanitize_display(w.get("city", "local")).lower()
    cond_disp = _sanitize_display(w.get("cond", ""))
    rows = [
        ("location", f"{st.cyan}{city_disp}{st.reset}"),
        ("now", f"{tcol}{st.bold}{w['temp_c']}°c{st.reset} ({w['temp_f']}°f) · feels {w['feels_c']}°c · {st.magenta}{cond_disp}{st.reset}"),
        ("hi / lo", f"{st.yellow}{w['high_c']}°c{st.reset} / {st.cyan}{w['low_c']}°c{st.reset}"),
        ("air", f"humidity {st.cyan}{w['humidity']}%{st.reset} · wind {w['wind_kmh']} km/h"),
    ]
    lines = render_kv_tree(rows, key_width=10, style=st)
    cols, _ = term_size()
    print("\n".join(render_box(lines, width=min(cols, 76), title=f"{st.blue}{st.bold}{icon} wx · weather{st.reset}", style=st, border_color=st.blue)))


def main() -> None:
    args = sys.argv[1:]
    if "--" in args:
        dash = args.index("--")
        flag_part, tail_part = args[:dash], args[dash + 1:]
    else:
        flag_part, tail_part = args, []

    if any(a in ("-h", "--help") for a in flag_part) or (flag_part and flag_part[0] == "help"):
        get_style, _, _, render_help_box, _, _ = _get_ui()
        st = get_style()
        sections = [
            ("usage", [
                ("wx [status|city]", "show cached or queried open-meteo forecast"),
                ("wx -f | --force", "bypass cache and fetch fresh forecast"),
                ("wx --json | --kv", "json or key=value telemetry output"),
            ]),
        ]
        print("\n".join(render_help_box("wx", "cached open-meteo forecast", sections, icon="󰖐", max_width=76, border_color=st.blue, style=st)))
        return

    known_flags = {"--force", "-f", "--json", "--pretty", "--kv", "--no-color", "--color"}
    for tok in flag_part:
        if tok.startswith("-") and tok not in known_flags:
            print(f"error: unknown flag '{tok}' (run 'wx --help')", file=sys.stderr)
            sys.exit(2)

    as_json = "--json" in flag_part
    if "--kv" in flag_part and "--pretty" not in flag_part and not as_json:
        pretty = False
    else:
        get_style, is_pretty_cli, _, _, _, _ = _get_ui()
        pretty = is_pretty_cli(sys.argv, ("wx", "weather"), raw_cmds=("fetch",))
    force = "--force" in flag_part or "-f" in flag_part
    pos_args = [a for a in flag_part if a not in known_flags] + tail_part
    if pos_args and not tail_part and pos_args[0].lower() in ("fetch", "status", "show"):
        pos_args = pos_args[1:]
    loc = " ".join(pos_args).strip()

    try:
        w = get_weather(loc, force=force)
        if pretty:
            _pretty_weather(w, as_json=as_json)
        else:
            for k, v in w.items():
                if k.startswith("_"):
                    continue
                if isinstance(v, bool):
                    print(f"{k}={'true' if v else 'false'}")
                else:
                    print(f"{k}={_esc(str(v))}")
    except Exception as exc:
        if pretty:
            st = get_style()
            print(f"{st.red}󰅚 {_sanitize_display(str(exc)).lower()}{st.reset}", file=sys.stderr)
            sys.exit(1)
        print("ok=false")
        print(f"error={_esc(str(exc))}")


if __name__ == "__main__":
    main()
