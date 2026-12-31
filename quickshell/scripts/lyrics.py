#!/usr/bin/env python3

from __future__ import annotations

import hashlib
import ipaddress
import json
import os
import re
import socket
import stat
import struct
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path


# fallback cleanly when xdg env vars exist as "" (yes, desktop sessions really do this)
def _xdg_dir(env_name: str, default_rel: str) -> Path:
    val = os.environ.get(env_name, "").strip()
    return Path(os.path.expanduser(val)) if val else (Path.home() / default_rel)


DATA_DIR = _xdg_dir("XDG_DATA_HOME", ".local/share") / "quickshell"
LYRICS_DIR = DATA_DIR / "lyrics"
CACHE_DIR = _xdg_dir("XDG_CACHE_HOME", ".cache") / "quickshell" / "lyrics"

MAX_LYRICS_BYTES = 512 * 1024
MAX_BROWSE_ENTRIES = 400
POS_CACHE_TTL_SEC = 14 * 24 * 3600
NEG_CACHE_TTL_SEC = 10 * 60
ERR_CACHE_TTL_SEC = 60
NET_BUDGET_SEC = 7.5
USER_AGENT = "QuickshellNowPlaying/1.1 (local desktop player)"

JUNK_PAREN_RE = re.compile(
    r"\s*[\(\[【「]\s*(?:"
    r"official(?:\s+(?:music|lyric|lyrics|audio|hd|4k|hq|mv))*\s*(?:video|audio|visualizer|mv)?"
    r"|lyric(?:s)?\s*(?:video)?"
    r"|music\s+video"
    r"|visualizer|audio|m/?v|hd|4k|hq|explicit|clean|single\s+version|album\s+version|radio\s+edit"
    r"|deluxe(?:\s+edition)?|bonus\s+track|mono|stereo"
    r"|(?:\d{4}\s+)?remaster(?:ed)?(?:\s+(?:version|edition|\d{4}))*"
    r"|(?:feat\.?|ft\.?|featuring|with|prod\.?)\s+[^)\]】」]+"
    r")\s*[\)\]】」]",
    re.IGNORECASE,
)

JUNK_DASH_RE = re.compile(
    r"\s+[-–—]\s+(?:"
    r"(?:\d{4}\s+)?remaster(?:ed)?(?:\s+(?:version|edition|\d{4}))*"
    r"|radio\s+edit|single\s+version|album\s+version|explicit|clean|deluxe(?:\s+edition)?"
    r"|official\s+(?:video|audio|lyric\s+video|visualizer)"
    r"|live(?:\s+.*)?|acoustic(?:\s+.*)?"
    r")$",
    re.IGNORECASE,
)

FEAT_OUTSIDE_RE = re.compile(r"\s+(?:feat\.?|ft\.?|featuring)\s+.+$", re.IGNORECASE)
TRACK_NUM_RE = re.compile(r"^\d{1,2}\s*[.\-]\s+(?=\S)")
TOPIC_RE = re.compile(r"\s+-\s+topic$", re.IGNORECASE)
ARTIST_SPLIT_RE = re.compile(r"\s*(?:,|;|&|\bx\b|×|\bfeat\.?\b|\bft\.?\b|\bwith\b)\s*", re.IGNORECASE)


def safe_str(raw: object) -> str:
    s = "" if raw is None else str(raw)
    # cursed non-utf8 filenames on linux carry surrogateescape bytes that nuke stdout
    return s.encode("utf-8", errors="replace").decode("utf-8").replace("\x00", "")


def normalize_newlines(s: str) -> str:
    return re.sub(r"\r\n?", "\n", safe_str(s))


def escape_field(raw: object) -> str:
    s = safe_str(raw)
    return (
        s.replace("\\", "\\\\")
        .replace("\r", "\\r")
        .replace("\n", "\\n")
        .replace("=", "\\e")
        .replace(",", "\\c")
        .replace(";", "\\s")
        .replace("|", "\\p")
    )


def emit_kv(data: dict[str, str], comment: str = "# quickshell lyrics response") -> None:
    lines = [comment]
    for k, v in data.items():
        lines.append(f"{k}={escape_field(v)}")
    sys.stdout.write("\n".join(lines) + "\n")


def _truncate_utf8(s: str, max_bytes: int) -> str:
    raw = s.encode("utf-8")
    if len(raw) <= max_bytes:
        return s
    cut = raw[:max_bytes]
    while cut:
        try:
            return cut.decode("utf-8").rstrip()
        except UnicodeDecodeError:
            cut = cut[:-1]
    return "untitled"


def sanitize_slug(artist: str, title: str) -> str:
    a = re.sub(r'[\\/:*?"<>|\x00-\x1f]+', " ", safe_str(artist).strip()).strip()
    t = re.sub(r'[\\/:*?"<>|\x00-\x1f]+', " ", safe_str(title).strip()).strip()
    a = re.sub(r"\s+", " ", a)
    t = re.sub(r"\s+", " ", t)
    base = f"{a} - {t}".lower() if (a and t) else (t or a or "untitled").lower()
    # don't accidentally mint hidden dotfiles or "." / ".."
    cleaned = base.lstrip(". ") or "untitled"
    # linux NAME_MAX is 255 bytes; cjk/emoji titles smash past that way before 255 chars
    if len(cleaned.encode("utf-8")) > 200:
        digest = hashlib.sha1(base.encode("utf-8")).hexdigest()[:10]
        cleaned = f"{_truncate_utf8(cleaned, 185)}-{digest}"
    return cleaned


def _slug_candidates(artist: str, title: str) -> list[str]:
    return [sanitize_slug(artist, title)]


def read_text_safe(p: Path) -> str:
    try:
        with p.open("rb") as f:
            raw = f.read(MAX_LYRICS_BYTES + 1)
    except OSError:
        return ""

    truncated = len(raw) > MAX_LYRICS_BYTES
    if truncated:
        raw = raw[:MAX_LYRICS_BYTES]
    if not raw:
        return ""

    text = ""
    decoded = False

    # check 4-byte utf-32 boms before 2-byte utf-16 because ff fe 00 00 collides
    if raw.startswith((b"\xff\xfe\x00\x00", b"\x00\x00\xfe\xff")):
        text = raw.decode("utf-32", errors="replace")
        decoded = True
    elif raw.startswith((b"\xff\xfe", b"\xfe\xff")):
        text = raw.decode("utf-16", errors="replace")
        decoded = True
    elif raw.startswith(b"\xef\xbb\xbf"):
        text = raw.decode("utf-8-sig", errors="replace")
        decoded = True

    if not decoded:
        # latin-1 never fails, so keep it strictly last unless you love utf-16 mojibake
        for enc in ("utf-8", "cp1252", "latin-1"):
            try:
                text = raw.decode(enc)
                decoded = True
                break
            except UnicodeDecodeError:
                continue

    text = normalize_newlines(text)
    if truncated:
        nl = text.rfind("\n")
        if nl > 0:
            text = text[:nl]
    return text


def find_custom_lyrics(artist: str, title: str) -> Path | None:
    if not LYRICS_DIR.is_dir():
        return None
    for slug in _slug_candidates(artist, title):
        for ext in (".lrc", ".LRC", ".txt", ".TXT"):
            p = LYRICS_DIR / f"{slug}{ext}"
            try:
                if p.is_file():
                    return p
            except OSError:
                continue
    return None


def _allowed_local_roots() -> list[Path]:
    roots: list[Path] = []
    for cand in (LYRICS_DIR, Path.home() / "Music"):
        try:
            roots.append(cand.resolve())
        except OSError:
            continue
    return roots


def _is_within_allowed_roots(path: Path) -> bool:
    try:
        resolved = path.resolve()
    except OSError:
        return False
    return any(resolved.is_relative_to(root) for root in _allowed_local_roots())


def _is_public_hostname(hostname: str) -> bool:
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
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme.lower() != "https":
        raise ValueError(f"disallowed url scheme '{parsed.scheme or 'none'}'")
    if not parsed.hostname or not _is_public_hostname(parsed.hostname):
        raise ValueError(f"refusing non-public or unresolvable host '{parsed.hostname or ''}'")


def _build_https_opener(max_redirects: int = 5):
    class _BoundedHttpsRedirectHandler(urllib.request.HTTPRedirectHandler):
        def __init__(self):
            self._count = 0

        def redirect_request(self, req, fp, code, msg, headers, newurl):
            self._count += 1
            if self._count > max_redirects:
                raise ValueError("too many redirects")
            resolved = urllib.parse.urljoin(req.full_url, newurl)
            _validate_https_url(resolved)
            return super().redirect_request(req, fp, code, msg, headers, resolved)

    return urllib.request.build_opener(_BoundedHttpsRedirectHandler())


def _file_url_candidates(track_url: str) -> list[Path]:
    if not track_url or not track_url.lower().startswith("file://"):
        return []

    raw_cands: list[Path] = []
    # direct unquote rescues sloppy players that leave "#" unencoded in file:// urls
    raw_tail = track_url[7:]
    if raw_tail.lower().startswith("localhost/"):
        raw_tail = raw_tail[9:]
    if raw_tail.startswith("/"):
        raw_cands.append(Path(urllib.parse.unquote(raw_tail)))

    parsed = urllib.parse.urlsplit(track_url)
    if parsed.netloc in ("", "localhost") and parsed.path:
        p = Path(urllib.parse.unquote(parsed.path))
        if p not in raw_cands:
            raw_cands.append(p)
    return [p for p in raw_cands if _is_within_allowed_roots(p)]


def find_sidecar_lyrics(track_url: str) -> Path | None:
    for track_path in _file_url_candidates(track_url):
        try:
            if not track_path.parent.is_dir():
                continue
        except OSError:
            continue

        candidates: list[Path] = []
        for ext in (".lrc", ".LRC", ".txt", ".TXT"):
            candidates.append(track_path.with_suffix(ext))
            candidates.append(Path(f"{track_path}{ext}"))

        for cand in candidates:
            try:
                if cand.is_file():
                    return cand
            except OSError:
                continue
    return None


def _read_flac_embedded_lyrics(audio_path: Path) -> str:
    try:
        with audio_path.open("rb") as f:
            if f.read(4) != b"fLaC":
                return ""
            for _ in range(64):
                hdr = f.read(4)
                if len(hdr) < 4:
                    break
                is_last = (hdr[0] & 0x80) != 0
                btype = hdr[0] & 0x7F
                blen = int.from_bytes(hdr[1:4], "big")
                if btype == 4:
                    if blen > 2 * 1024 * 1024:
                        break
                    data = f.read(blen)
                    if len(data) < 8:
                        return ""
                    vlen = struct.unpack_from("<I", data, 0)[0]
                    pos = 4 + vlen
                    if pos + 4 > len(data):
                        return ""
                    count = struct.unpack_from("<I", data, pos)[0]
                    pos += 4
                    found: dict[str, str] = {}
                    for _ in range(min(count, 512)):
                        if pos + 4 > len(data):
                            break
                        clen = struct.unpack_from("<I", data, pos)[0]
                        pos += 4
                        if pos + clen > len(data):
                            break
                        entry = data[pos : pos + clen].decode("utf-8", errors="replace")
                        pos += clen
                        if "=" in entry:
                            k, v = entry.split("=", 1)
                            k_up = k.strip().upper()
                            if k_up in ("SYNCEDLYRICS", "LYRICS", "UNSYNCEDLYRICS", "UNSYNCED LYRICS"):
                                if v.strip():
                                    found[k_up] = normalize_newlines(v).strip()
                    for key in ("SYNCEDLYRICS", "LYRICS", "UNSYNCEDLYRICS", "UNSYNCED LYRICS"):
                        if key in found:
                            return found[key]
                    return ""
                else:
                    f.seek(blen, os.SEEK_CUR)
                if is_last:
                    break
    except OSError:
        return ""
    return ""


def _fmt_lrc_ms(ms: int) -> str:
    total_cs = (max(0, int(ms)) + 5) // 10
    total_s, centis = divmod(total_cs, 100)
    mins, secs = divmod(total_s, 60)
    return f"[{mins:02d}:{secs:02d}.{centis:02d}]"


def find_embedded_lyrics(track_url: str) -> tuple[Path | None, str]:
    audio_path: Path | None = None
    for cand in _file_url_candidates(track_url):
        try:
            if cand.is_file():
                audio_path = cand
                break
        except OSError:
            continue
    if not audio_path:
        return None, ""

    if audio_path.suffix.lower() == ".flac":
        txt = _read_flac_embedded_lyrics(audio_path)
        if txt:
            return audio_path, txt

    # free bonus if mutagen happens to exist on the box, zero hard dependency otherwise
    try:
        import mutagen  # type: ignore

        mf = mutagen.File(str(audio_path))
        tags = getattr(mf, "tags", None)
        if tags:
            if hasattr(tags, "getall"):
                for frame in tags.getall("SYLT"):
                    lines = [f"{_fmt_lrc_ms(ms)}{str(t).strip()}" for t, ms in (frame.text or []) if str(t).strip()]
                    if lines:
                        return audio_path, "\n".join(lines)
                for frame in tags.getall("USLT"):
                    txt = normalize_newlines(getattr(frame, "text", "")).strip()
                    if txt:
                        return audio_path, txt
            for key in ("SYNCEDLYRICS", "syncedlyrics", "LYRICS", "lyrics", "UNSYNCEDLYRICS", "©lyr"):
                if key in tags:
                    val = tags[key]
                    txt = val[0] if isinstance(val, (list, tuple)) and val else val
                    txt = normalize_newlines(txt).strip()
                    if txt:
                        return audio_path, txt
    except Exception:
        pass

    return None, ""


def _strip_title_junk(title: str) -> str:
    t = safe_str(title).strip()
    for _ in range(4):
        nxt = JUNK_PAREN_RE.sub("", t).strip()
        nxt = JUNK_DASH_RE.sub("", nxt).strip()
        if nxt == t:
            break
        t = nxt
    t = FEAT_OUTSIDE_RE.sub("", t).strip()
    return re.sub(r"\s+", " ", t).strip()


def build_query_variants(artist: str, title: str) -> list[tuple[str, str]]:
    raw_a = re.sub(r"\s+", " ", safe_str(artist).strip())
    raw_t = re.sub(r"\s+", " ", safe_str(title).strip())
    variants: list[tuple[str, str]] = []

    def add(a: str, t: str) -> None:
        a = re.sub(r"\s+", " ", a).strip()
        t = re.sub(r"\s+", " ", t).strip()
        if t and (a, t) not in variants:
            variants.append((a, t))

    add(raw_a, raw_t)

    ca = TOPIC_RE.sub("", raw_a).strip()
    if ca.lower() in ("unknown", "unknown artist", "various artists"):
        ca = ""

    inferred_pair = False
    ct = raw_t
    if not ca:
        m = re.match(r"^(.{1,60}?)\s+[-–—]\s+(.+)$", raw_t)
        if m:
            ca, ct = m.group(1).strip(), m.group(2).strip()
            inferred_pair = True

    ct_clean = _strip_title_junk(ct)
    ct_no_num = TRACK_NUM_RE.sub("", ct_clean).strip()

    if ct_clean:
        add(ca, ct_clean)
    if ct_no_num and ct_no_num != ct_clean:
        add(ca, ct_no_num)
    if inferred_pair:
        raw_clean = _strip_title_junk(raw_t)
        if raw_clean:
            add("", raw_clean)

    # don't chop ", the" in half (sorry tyler, the creator)
    if ca and not re.search(r",\s+the\b", ca, re.IGNORECASE):
        parts = [p.strip() for p in ARTIST_SPLIT_RE.split(ca) if p.strip()]
        if len(parts) > 1:
            add(parts[0], ct_no_num or ct_clean or raw_t)

    return variants


def _norm_cmp(s: str) -> str:
    import unicodedata

    s = unicodedata.normalize("NFKD", safe_str(s))
    s = "".join(ch for ch in s if unicodedata.category(ch) != "Mn")
    s = s.lower()
    s = re.sub(r"[^\w\s]", " ", s)
    return re.sub(r"\s+", " ", s).strip()


def _sim(a: str, b: str) -> float:
    na, nb = _norm_cmp(a), _norm_cmp(b)
    if not na or not nb:
        return 0.0
    if na == nb:
        return 1.0
    from difflib import SequenceMatcher

    r = SequenceMatcher(None, na, nb).ratio()
    if na in nb or nb in na:
        r = max(r, 0.85 * min(len(na), len(nb)) / max(len(na), len(nb)) + 0.15)
    return r


def score_candidate(item: dict, variants: list[tuple[str, str]], duration_sec: float = 0.0) -> float:
    synced = normalize_newlines(item.get("syncedLyrics") or "").strip()
    plain = normalize_newlines(item.get("plainLyrics") or "").strip()
    if not (synced or plain):
        return -1.0

    cand_title_raw = safe_str(item.get("trackName") or "")
    cand_title_clean = _strip_title_junk(cand_title_raw)
    cand_artist = safe_str(item.get("artistName") or "")

    best_pair_score = -1.0
    for idx, (va, vt) in enumerate(variants):
        t_sim = max(_sim(cand_title_raw, vt), _sim(cand_title_clean, vt))
        # be way pickier about titles if we don't even have an artist name
        if t_sim < (0.55 if va else 0.72):
            continue

        a_sim = 0.0
        if va:
            a_sim = _sim(cand_artist, va)
            if a_sim < 0.45:
                continue

        pair_score = t_sim * 50.0 + a_sim * 40.0 - (idx * 1.5)
        if pair_score > best_pair_score:
            best_pair_score = pair_score

    if best_pair_score <= 0.0:
        return -1.0

    score = best_pair_score + (22.0 if synced else 0.0)

    cand_dur = item.get("duration") or 0
    if duration_sec > 0 and cand_dur > 0:
        diff = abs(float(cand_dur) - duration_sec)
        if diff <= 2.5:
            score += 25.0
        elif diff <= 6.0:
            score += 15.0
        elif diff <= 12.0:
            score += 5.0
        elif diff > 30.0:
            score -= 35.0

    return max(0.1, score) if score > 0 else -1.0


MAX_API_BYTES = 2 * 1024 * 1024


def _http_json(url: str, timeout_sec: float) -> tuple[object, str]:
    headers = {"User-Agent": USER_AGENT, "Accept": "application/json"}
    try:
        _validate_https_url(url)
        opener = _build_https_opener(max_redirects=5)
        req = urllib.request.Request(url, headers=headers)
        with opener.open(req, timeout=max(1.0, timeout_sec)) as resp:
            raw_bytes = resp.read(MAX_API_BYTES + 1)
            if len(raw_bytes) > MAX_API_BYTES:
                return None, "http_err"
            raw = raw_bytes.decode("utf-8", errors="replace")
            return json.loads(raw), "ok"
    except urllib.error.HTTPError as e:
        if e.code in (400, 404):
            return None, "not_found"
        return None, "http_err"
    except (urllib.error.URLError, TimeoutError, OSError):
        return None, "net_err"
    except Exception:
        return None, "parse_err"


def _pick_from_get(obj: object) -> tuple[str, bool, bool]:
    if not isinstance(obj, dict):
        return "", False, False
    synced = normalize_newlines(obj.get("syncedLyrics") or "").strip()
    if synced:
        return synced, True, False
    plain = normalize_newlines(obj.get("plainLyrics") or "").strip()
    if plain:
        return plain, False, False
    return "", False, bool(obj.get("instrumental"))


def fetch_lrclib(artist: str, title: str, duration_sec: float = 0.0, album: str = "") -> tuple[str, bool]:
    import urllib.parse

    variants = build_query_variants(artist, title)
    if not variants:
        return "", True

    deadline = time.monotonic() + NET_BUDGET_SEC
    fallback_plain = ""
    had_net_error = False

    def rem_timeout() -> float:
        return min(4.5, deadline - time.monotonic())

    for va, vt in variants[:2]:
        if not va or rem_timeout() <= 0.4:
            continue
        params: dict[str, object] = {"artist_name": va, "track_name": vt}
        if album.strip():
            params["album_name"] = album.strip()
        if duration_sec > 0:
            params["duration"] = int(round(duration_sec))

        url = f"https://lrclib.net/api/get?{urllib.parse.urlencode(params)}"
        obj, status = _http_json(url, rem_timeout())
        if status == "net_err":
            return "", False
        if status == "http_err":
            had_net_error = True
            break

        txt, is_synced, is_inst = _pick_from_get(obj)
        if is_inst:
            return "", True
        if txt and is_synced:
            return txt, True
        if txt and not fallback_plain:
            fallback_plain = txt

        # lrclib /api/get rejects duration off by >2s or deluxe album mismatches, so retry without them
        if status == "not_found" and ("duration" in params or "album_name" in params) and rem_timeout() > 0.4:
            params.pop("duration", None)
            params.pop("album_name", None)
            url2 = f"https://lrclib.net/api/get?{urllib.parse.urlencode(params)}"
            obj2, status2 = _http_json(url2, rem_timeout())
            if status2 == "net_err":
                return fallback_plain, bool(fallback_plain)
            txt2, is_synced2, is_inst2 = _pick_from_get(obj2)
            if is_inst2:
                return "", True
            if txt2 and is_synced2:
                return txt2, True
            if txt2 and not fallback_plain:
                fallback_plain = txt2

    # fallback search: rank results instead of blindly eating item[0]
    search_queries: list[dict[str, str]] = []
    for va, vt in variants[:3]:
        if va:
            search_queries.append({"artist_name": va, "track_name": vt})
    prim_a, prim_t = variants[min(1, len(variants) - 1)]
    q_broad = f"{prim_a} {prim_t}".strip()
    if q_broad:
        search_queries.append({"q": q_broad})

    best_score = 0.0
    best_txt = ""
    best_synced = False

    for sq in search_queries:
        if rem_timeout() <= 0.4:
            break
        surl = f"https://lrclib.net/api/search?{urllib.parse.urlencode(sq)}"
        arr, status = _http_json(surl, rem_timeout())
        if status in ("net_err", "http_err"):
            had_net_error = True
            break
        if not isinstance(arr, list) or not arr:
            continue

        for item in arr:
            if not isinstance(item, dict):
                continue
            sc = score_candidate(item, variants, duration_sec)
            if sc > best_score:
                synced = normalize_newlines(item.get("syncedLyrics") or "").strip()
                plain = normalize_newlines(item.get("plainLyrics") or "").strip()
                cand_txt = synced or plain
                if cand_txt:
                    best_score = sc
                    best_txt = cand_txt
                    best_synced = bool(synced)
        if best_synced and best_score >= 90.0:
            break

    if best_txt:
        return best_txt, True
    if fallback_plain:
        return fallback_plain, True
    return "", (not had_net_error)


def _cache_file(artist: str, title: str, duration_sec: float) -> Path:
    dur_bucket = int(round(duration_sec / 5.0) * 5) if duration_sec > 0 else 0
    key_raw = f"{safe_str(artist).strip().lower()}\0{safe_str(title).strip().lower()}\0{dur_bucket}"
    h = hashlib.sha256(key_raw.encode("utf-8")).hexdigest()[:24]
    return CACHE_DIR / f"{h}.json"


def _read_cache(artist: str, title: str, duration_sec: float) -> tuple[bool, str]:
    cp = _cache_file(artist, title, duration_sec)
    try:
        if not cp.is_file():
            return False, ""
        obj = json.loads(cp.read_text(encoding="utf-8"))
        if not isinstance(obj, dict):
            return False, ""
        ts = float(obj.get("ts", 0))
        kind = obj.get("kind", "")
        ttl = POS_CACHE_TTL_SEC if kind == "ok" else (NEG_CACHE_TTL_SEC if kind == "miss" else ERR_CACHE_TTL_SEC)
        if (time.time() - ts) > ttl:
            return False, ""
        return True, safe_str(obj.get("content", ""))
    except Exception:
        return False, ""


def _write_cache(artist: str, title: str, duration_sec: float, content: str, clean_miss: bool) -> None:
    try:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        cp = _cache_file(artist, title, duration_sec)
        payload = {
            "ts": time.time(),
            "kind": "ok" if content else ("miss" if clean_miss else "err"),
            "content": content,
        }
        fd, tmp = tempfile.mkstemp(dir=str(CACHE_DIR), prefix=".tmp-", suffix=".json")
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                json.dump(payload, f)
            os.replace(tmp, cp)
        except Exception:
            try:
                os.unlink(tmp)
            except OSError:
                pass
    except OSError:
        pass


def cmd_lookup(
    artist: str,
    title: str,
    track_url: str,
    force_online: bool,
    duration_sec: float = 0.0,
    album: str = "",
) -> None:
    if not force_online:
        custom = find_custom_lyrics(artist, title)
        if custom:
            emit_kv({"source": "custom", "path": str(custom), "content": read_text_safe(custom)})
            return

        sidecar = find_sidecar_lyrics(track_url)
        if sidecar:
            emit_kv({"source": "sidecar", "path": str(sidecar), "content": read_text_safe(sidecar)})
            return

        emb_path, emb_txt = find_embedded_lyrics(track_url)
        if emb_txt and emb_path:
            emit_kv({"source": "sidecar", "path": str(emb_path), "content": emb_txt})
            return

        hit, cached_txt = _read_cache(artist, title, duration_sec)
        if hit:
            if cached_txt:
                emit_kv({"source": "lrclib", "path": "", "content": cached_txt})
            else:
                emit_kv({"source": "none", "path": "", "content": ""})
            return

    online, clean_miss = fetch_lrclib(artist, title, duration_sec, album)
    _write_cache(artist, title, duration_sec, online, clean_miss)
    if online:
        emit_kv({"source": "lrclib", "path": "", "content": online})
    else:
        emit_kv({"source": "none", "path": "", "content": ""})


def cmd_save(artist: str, title: str, content: str) -> None:
    LYRICS_DIR.mkdir(parents=True, exist_ok=True)
    slug = sanitize_slug(artist, title)
    dest = LYRICS_DIR / f"{slug}.lrc"
    clean = normalize_newlines(content)

    # atomic replace so killing quickshell mid-save doesn't leave a half-eaten file
    fd, tmp = tempfile.mkstemp(dir=str(LYRICS_DIR), prefix=".tmp-", suffix=".lrc")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(clean)
        os.replace(tmp, dest)
    except Exception:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise

    for stale_ext in (".txt", ".TXT", ".LRC"):
        stale = LYRICS_DIR / f"{slug}{stale_ext}"
        if stale != dest:
            try:
                stale.unlink(missing_ok=True)
            except OSError:
                pass

    emit_kv({"source": "custom", "path": str(dest), "content": clean})


def cmd_delete(artist: str, title: str) -> None:
    if LYRICS_DIR.is_dir():
        for slug in _slug_candidates(artist, title):
            for ext in (".lrc", ".LRC", ".txt", ".TXT"):
                try:
                    (LYRICS_DIR / f"{slug}{ext}").unlink(missing_ok=True)
                except OSError:
                    pass
    emit_kv({"source": "none", "path": "", "content": ""})


def cmd_browse(dir_arg: str) -> None:
    LYRICS_DIR.mkdir(parents=True, exist_ok=True)
    home = Path.home()
    if dir_arg:
        # abspath keeps symlinks intact while normalizing ".." cleanly
        cur = Path(os.path.abspath(os.path.expanduser(dir_arg)))
    elif (home / "Music").is_dir():
        cur = home / "Music"
    else:
        cur = LYRICS_DIR

    try:
        if not cur.is_dir():
            cur = home
    except OSError:
        cur = home

    entries: list[dict[str, str]] = []
    if cur.parent != cur:
        entries.append({"name": "..", "path": str(cur.parent), "isDir": "true"})

    dirs: list[Path] = []
    files: list[Path] = []
    try:
        with os.scandir(cur) as it:
            for entry in it:
                try:
                    name = entry.name
                    # bye bye macos ._ resource fork garbage
                    if name.startswith("._"):
                        continue
                    is_dir = entry.is_dir()
                    if is_dir:
                        if name.startswith(".") and cur != LYRICS_DIR:
                            continue
                        dirs.append(Path(entry.path))
                    elif entry.is_file() and name.lower().endswith((".lrc", ".txt")):
                        files.append(Path(entry.path))
                except OSError:
                    continue
    except OSError:
        pass

    for d in sorted(dirs, key=lambda x: safe_str(x.name).lower()):
        entries.append({"name": safe_str(d.name), "path": safe_str(d), "isDir": "true"})
    for f in sorted(files, key=lambda x: safe_str(x.name).lower()):
        entries.append({"name": safe_str(f.name), "path": safe_str(f), "isDir": "false"})

    entries = entries[:MAX_BROWSE_ENTRIES]

    lines = [
        "# quickshell lyrics browser",
        f"cwd={escape_field(str(cur))}",
        f"count={len(entries)}",
    ]
    for i, ent in enumerate(entries):
        lines.append(f"entry.{i}.name={escape_field(ent['name'])}")
        lines.append(f"entry.{i}.path={escape_field(ent['path'])}")
        lines.append(f"entry.{i}.isDir={ent['isDir']}")
    sys.stdout.write("\n".join(lines) + "\n")


def cmd_read(file_arg: str) -> None:
    raw_p = Path(os.path.abspath(os.path.expanduser(file_arg)))
    if raw_p.suffix.lower() not in (".lrc", ".txt") or raw_p.is_symlink() or not _is_within_allowed_roots(raw_p):
        emit_kv({"source": "none", "path": "", "content": ""})
        return
    try:
        fd = os.open(str(raw_p), os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0))
    except OSError:
        emit_kv({"source": "none", "path": "", "content": ""})
        return
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode):
            emit_kv({"source": "none", "path": "", "content": ""})
            return
        with os.fdopen(fd, "rb") as fh:
            fd = -1
            raw = fh.read(MAX_LYRICS_BYTES + 1)
    except OSError:
        if fd >= 0:
            os.close(fd)
        emit_kv({"source": "none", "path": "", "content": ""})
        return

    truncated = len(raw) > MAX_LYRICS_BYTES
    if truncated:
        raw = raw[:MAX_LYRICS_BYTES]
    text = ""
    decoded = False
    if raw.startswith((b"\xff\xfe\x00\x00", b"\x00\x00\xfe\xff")):
        text = raw.decode("utf-32", errors="replace")
        decoded = True
    elif raw.startswith((b"\xff\xfe", b"\xfe\xff")):
        text = raw.decode("utf-16", errors="replace")
        decoded = True
    elif raw.startswith(b"\xef\xbb\xbf"):
        text = raw.decode("utf-8-sig", errors="replace")
        decoded = True
    if not decoded:
        for enc in ("utf-8", "cp1252", "latin-1"):
            try:
                text = raw.decode(enc)
                break
            except UnicodeDecodeError:
                continue
    text = normalize_newlines(text)
    if truncated:
        nl = text.rfind("\n")
        if nl > 0:
            text = text[:nl]
    emit_kv({"source": "file", "path": safe_str(raw_p), "content": text})


def main() -> int:
    if len(sys.argv) < 2:
        return 1
    act = sys.argv[1]
    if act == "lookup":
        artist = sys.argv[2] if len(sys.argv) > 2 else ""
        title = sys.argv[3] if len(sys.argv) > 3 else ""
        url = sys.argv[4] if len(sys.argv) > 4 else ""
        force = (sys.argv[5] == "1") if len(sys.argv) > 5 else False
        try:
            duration_sec = float(sys.argv[6]) if len(sys.argv) > 6 and sys.argv[6] else 0.0
        except ValueError:
            duration_sec = 0.0
        album = sys.argv[7] if len(sys.argv) > 7 else ""
        cmd_lookup(artist, title, url, force, duration_sec, album)
        return 0
    if act == "save" and len(sys.argv) >= 5:
        cmd_save(sys.argv[2], sys.argv[3], sys.argv[4])
        return 0
    if act == "delete" and len(sys.argv) >= 4:
        cmd_delete(sys.argv[2], sys.argv[3])
        return 0
    if act == "browse":
        cmd_browse(sys.argv[2] if len(sys.argv) > 2 else "")
        return 0
    if act == "read" and len(sys.argv) >= 3:
        cmd_read(sys.argv[2])
        return 0
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
