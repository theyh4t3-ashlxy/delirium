#!/usr/bin/env python3
"""
weather.py — Open-Meteo current weather + daily hi/low helper with runtime cache
for Quickshell's Clock & Calendar widget (zero API keys required).
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request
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


def _esc(val: str) -> str:
    return (
        str(val or "")
        .replace("\\", "\\\\")
        .replace("\r", "\\r")
        .replace("\n", "\\n")
        .replace("=", "\\e")
        .replace(",", "\\c")
        .replace(";", "\\s")
        .replace("|", "\\p")
    )


def _fetch_json(url: str, timeout: int = 6) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": "quickshell-weather/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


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


def _resolve_coords(query: str) -> tuple[float, float, str]:
    q = (query or "").strip()
    if q:
        url = "https://geocoding-api.open-meteo.com/v1/search?count=1&language=en&format=json&name=" + urllib.parse.quote(q)
        data = _fetch_json(url)
        results = data.get("results") or []
        if results:
            r = results[0]
            name = r.get("name", q)
            admin = r.get("admin1", "")
            label = f"{name}, {admin}" if admin else name
            return float(r["latitude"]), float(r["longitude"]), label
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

    try:
        import tempfile
        fd, tmp = tempfile.mkstemp(prefix=".wx_", dir=str(CACHE_PATH.parent))
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(json.dumps(res))
        os.replace(tmp, CACHE_PATH)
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


def _pretty_weather(w: dict, as_json: bool = False) -> None:
    from _cli_ui import get_style, render_box, render_kv_tree, term_size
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
    rows = [
        ("location", f"{st.cyan}{str(w['city']).lower()}{st.reset}"),
        ("now", f"{tcol}{st.bold}{w['temp_c']}°c{st.reset} ({w['temp_f']}°f) · feels {w['feels_c']}°c · {st.magenta}{w['cond']}{st.reset}"),
        ("hi / lo", f"{st.yellow}{w['high_c']}°c{st.reset} / {st.cyan}{w['low_c']}°c{st.reset}"),
        ("air", f"humidity {st.cyan}{w['humidity']}%{st.reset} · wind {w['wind_kmh']} km/h"),
    ]
    lines = render_kv_tree(rows, key_width=10, style=st)
    cols, _ = term_size()
    print("\n".join(render_box(lines, width=min(cols, 76), title=f"{st.blue}{st.bold}{icon} wx · weather{st.reset}", style=st, border_color=st.blue)))


def main() -> None:
    from _cli_ui import get_style, is_pretty_cli, render_help_box

    args = sys.argv[1:]
    if any(a in ("-h", "--help", "help") for a in args):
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

    as_json = "--json" in args
    pretty = is_pretty_cli(sys.argv, ("wx", "weather"), raw_cmds=("fetch",))
    force = "--force" in args or "-f" in args
    loc_args = [
        a for a in args
        if a.lower() not in ("--force", "-f", "fetch", "status", "show", "--json", "--pretty", "--kv", "--no-color", "--color")
    ]
    loc = " ".join(loc_args).strip()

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
            print(f"{st.red}󰅚 {str(exc).lower()}{st.reset}", file=sys.stderr)
            sys.exit(1)
        print("ok=false")
        print(f"error={_esc(str(exc))}")


if __name__ == "__main__":
    main()
