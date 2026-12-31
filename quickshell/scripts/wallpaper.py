#!/usr/bin/env python3
from contextlib import contextmanager
import fcntl
import hashlib
import ipaddress
import json
import math
import os
from pathlib import Path
import random
import re
import secrets
import shutil
import socket
import stat
import subprocess
import sys
import tempfile
import threading
import time
from typing import List, Optional, Tuple
import urllib.error
import urllib.parse
import urllib.request

from _cli_ui import (
    FZF_ANSI_COLORS,
    detect_image_magic_bytes as _detect_image_magic_bytes,
    xdg_dir as _xdg_dir,
)


# disable ansi paint when piped or NO_COLOR is set so logs and scripts stay clean
def _use_color() -> bool:
  if os.environ.get("NO_COLOR") is not None:
    return False
  if os.environ.get("CLICOLOR_FORCE", "0") not in ("", "0"):
    return True
  return sys.stdout.isatty()


USE_COLOR = _use_color()
C_RESET = "\033[0m" if USE_COLOR else ""
C_BOLD = "\033[1m" if USE_COLOR else ""
C_DIM = "\033[2m" if USE_COLOR else ""
C_MAGENTA = "\033[38;5;141m" if USE_COLOR else ""
C_GREEN = "\033[38;5;120m" if USE_COLOR else ""
C_CYAN = "\033[38;5;81m" if USE_COLOR else ""
C_YELLOW = "\033[38;5;221m" if USE_COLOR else ""
C_RED = "\033[38;5;203m" if USE_COLOR else ""
C_MUTED = "\033[38;5;244m" if USE_COLOR else ""


def log_info(msg: str, detail: str = ""):
  suffix = f" {C_CYAN}{detail.lower()}{C_RESET}" if detail else ""
  print(f"{C_MAGENTA}( ✧_✧ ){C_RESET} {msg.lower()}{suffix}")


def log_ok(msg: str, val: str = ""):
  suffix = f" {C_CYAN}{val.lower()}{C_RESET}" if val else ""
  print(f"{C_GREEN}(•̀ᴗ•́)b{C_RESET} {msg.lower()}{suffix}")


def log_warn(msg: str):
  print(f"{C_YELLOW}( ;¬_¬ ) {msg.lower()}{C_RESET}")


def log_err(msg: str):
  sys.stderr.write(f"{C_RED}( ;´Д` ) {msg.lower()}{C_RESET}\n")


XDG_CACHE_HOME = _xdg_dir("XDG_CACHE_HOME", Path.home() / ".cache")
XDG_RUNTIME_DIR = _xdg_dir("XDG_RUNTIME_DIR", Path(f"/run/user/{os.getuid()}"))
XDG_CONFIG_HOME = _xdg_dir("XDG_CONFIG_HOME", Path.home() / ".config")
XDG_STATE_HOME = _xdg_dir("XDG_STATE_HOME", Path.home() / ".local" / "state")

APP_CACHE_DIR = XDG_CACHE_HOME / "quickshell"
APP_STATE_DIR = XDG_STATE_HOME / "quickshell"
THUMB_DIR = APP_CACHE_DIR / "thumbnails"
WALLPAPERS_DIR = Path.home() / ".wallpapers"
EXTRA_WALLPAPER_DIRS = [
    Path.home() / "Pictures" / "Wallpapers",
    Path.home() / "Pictures" / "wallpapers",
    Path.home() / "wallpapers",
]

SETTINGS_CONF = APP_STATE_DIR / "settings.conf"
FALLBACK_SETTINGS_CONF = XDG_CONFIG_HOME / "quickshell" / "settings.conf"
SAVED_WP_FILE = APP_STATE_DIR / "saved_wp"
STATE_LOCK_FILE = APP_STATE_DIR / ".wp_state.lock"

def _ensure_state_dirs() -> None:
  for _d in (APP_CACHE_DIR, APP_STATE_DIR, THUMB_DIR, WALLPAPERS_DIR):
    try:
      if _d == APP_STATE_DIR:
        _d.mkdir(parents=True, exist_ok=True, mode=0o700)
        os.chmod(_d, 0o700)
      else:
        _d.mkdir(parents=True, exist_ok=True)
    except OSError:
      pass
  # keep saved_wp on disk when state is initialized so quickshell's FileView has an inode to watch
  if not SAVED_WP_FILE.exists() and not SAVED_WP_FILE.is_symlink():
    try:
      fd = os.open(str(SAVED_WP_FILE), os.O_CREAT | os.O_EXCL | os.O_WRONLY | getattr(os, "O_NOFOLLOW", 0), 0o600)
      os.close(fd)
    except OSError:
      pass

CURR_WALL_SYMLINK = Path.home() / ".curr_wall"
CURR_WALL_STATIC = Path.home() / ".curr_wall_static.jpg"
CACHE_WALLPAPER = APP_CACHE_DIR / "current_wallpaper"
GLOBAL_CACHE_WALLPAPER = XDG_CACHE_HOME / "current_wallpaper"

# fallback wallpaper lives in ~/.wallpapers/hyprland/ and gets copied from /run/current-system/sw/share/hypr
FALLBACK_WALLPAPER_DIR = WALLPAPERS_DIR / "hyprland"
FALLBACK_WALLPAPER = FALLBACK_WALLPAPER_DIR / "wall0.png"
SYSTEM_HYPR_SHARE_DIRS = [
    Path("/run/current-system/sw/share/hypr"),
    Path(f"/etc/profiles/per-user/{os.environ.get('USER', '')}/share/hypr"),
    Path.home() / ".nix-profile" / "share" / "hypr",
    Path("/usr/share/hypr"),
    Path("/usr/local/share/hypr"),
]

DEFAULT_SETTINGS = {
    "currentWallpaper": str(FALLBACK_WALLPAPER),
    "currentColor": "",
    "matugenMode": "dark",
    "matugenScheme": "scheme-tonal-spot",
    "awwwTransitionType": "wipe",
    "awwwTransitionAngle": 30,
    "awwwTransitionStep": 90,
    "awwwTransitionDuration": 3,
    "awwwTransitionFps": 60,
    "awwwFilter": "Lanczos3",
    "awwwResize": "crop",
    "awwwCropGravity": "center",
    "awwwFillColor": "auto",
    "awwwTransitionPos": "center",
    "awwwTransitionBezier": ".54,0,.34,.99",
    "awwwTransitionWave": "20,20",
    "awwwInvertY": False,
    "mpvPanscan": 1.0,
    "mpvAudio": False,
    "wallhavenApiKey": "",
    "wallhavenRatios": "16x9,16x10,21x9",
    "wallhavenAtleast": "1920x1080",
}

IMAGE_EXTS = {".png", ".jpg", ".jpeg", ".webp", ".avif", ".svg", ".bmp", ".tiff", ".tga", ".pnm"}
ANIM_EXTS = {".gif"}
VIDEO_EXTS = {".mp4", ".webm", ".mkv", ".mov"}
ALL_EXTS = IMAGE_EXTS | ANIM_EXTS | VIDEO_EXTS
RASTERIZE_FOR_STATIC_EXTS = VIDEO_EXTS | ANIM_EXTS | {".svg"}

MIME_TO_EXT = {
    "image/png": ".png", "image/jpeg": ".jpg", "image/jpg": ".jpg",
    "image/webp": ".webp", "image/avif": ".avif", "image/gif": ".gif",
    "image/bmp": ".bmp", "image/tiff": ".tiff",
    "video/mp4": ".mp4", "video/webm": ".webm", "video/x-matroska": ".mkv",
    "video/quicktime": ".mov",
}

SCHEMES = [
    "scheme-tonal-spot", "scheme-smart", "scheme-vibrant", "scheme-expressive",
    "scheme-content", "scheme-fruit-salad", "scheme-rainbow", "scheme-fidelity",
    "scheme-monochrome", "scheme-neutral",
]
VALID_TRANSITIONS = {
    "simple", "fade", "left", "right", "top", "bottom", "wipe", "wave",
    "grow", "center", "any", "outer", "random", "none",
}
VALID_FILTERS = {"Nearest", "Bilinear", "CatmullRom", "Mitchell", "Lanczos3"}
VALID_RESIZES = {"crop", "fit", "stretch", "no"}
VALID_GRAVITIES = {
    "top-left", "top", "top-right", "left", "center", "right",
    "bottom-left", "bottom", "bottom-right",
}
BEZIER_RE = re.compile(r"-?(?:\d+(?:\.\d+)?|\.\d+)(?:,-?(?:\d+(?:\.\d+)?|\.\d+)){3}")
POS_PAIR_RE = re.compile(r"^\s*\d+(?:\.\d+)?\s*,\s*\d+(?:\.\d+)?\s*$")
FZF_COLORS = "bw" if os.environ.get("NO_COLOR") is not None else FZF_ANSI_COLORS


_LOCK_TLS = threading.local()
_LOCK_MUTEX = threading.RLock()


@contextmanager
def state_lock():
  # serialize state & desktop updates without self-deadlocking on nested calls in the same process
  with _LOCK_MUTEX:
    depth = getattr(_LOCK_TLS, "depth", 0)
    if depth > 0:
      _LOCK_TLS.depth = depth + 1
      try:
        yield
      finally:
        _LOCK_TLS.depth = depth
      return

    fd = None
    try:
      STATE_LOCK_FILE.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
      if STATE_LOCK_FILE.parent.is_symlink():
        raise OSError("state directory is a symlink")
      os.chmod(STATE_LOCK_FILE.parent, 0o700)
      fd = os.open(str(STATE_LOCK_FILE), os.O_CREAT | os.O_RDWR | getattr(os, "O_NOFOLLOW", 0), 0o600)
      st = os.fstat(fd)
      if not stat.S_ISREG(st.st_mode):
        raise OSError("lock file is not a regular file")
      fcntl.flock(fd, fcntl.LOCK_EX)
    except OSError as exc:
      if fd is not None:
        try:
          os.close(fd)
        except OSError:
          pass
      log_err(f"could not acquire state lock safely: {exc}")
      raise
    _LOCK_TLS.depth = 1
    try:
      yield
    finally:
      _LOCK_TLS.depth = 0
      for fn in (lambda: fcntl.flock(fd, fcntl.LOCK_UN), lambda: os.close(fd)):
        try:
          fn()
        except OSError:
          pass


def _is_nonempty_file(p: Path) -> bool:
  try:
    return p.is_file() and p.stat().st_size > 0
  except OSError:
    return False


def _find_system_hypr_wallpaper() -> Optional[Path]:
  # deliberately skip lockdead*.png unless you enjoy waking up to a fake crash screen
  preferred = ("wall0.png", "wall1.png", "wall2.png")
  for share_dir in SYSTEM_HYPR_SHARE_DIRS:
    if not share_dir.is_dir():
      continue
    for name in preferred:
      cand = share_dir / name
      if _is_nonempty_file(cand):
        return cand
    try:
      extras = sorted(
          p for p in share_dir.iterdir()
          if p.name.lower().startswith("wall")
          and "lockdead" not in p.name.lower()
          and p.suffix.lower() in IMAGE_EXTS
          and _is_nonempty_file(p)
      )
      if extras:
        return extras[0]
    except OSError:
      continue
  return None


def ensure_fallback_wallpaper(copy_all_walls: bool = False) -> Optional[Path]:
  """Ensure a local writable fallback wallpaper exists, copied from /run/current-system/sw/share/hypr."""
  if _is_nonempty_file(FALLBACK_WALLPAPER):
    return FALLBACK_WALLPAPER

  src = _find_system_hypr_wallpaper()
  if not src:
    return None

  try:
    FALLBACK_WALLPAPER_DIR.mkdir(parents=True, exist_ok=True)
    targets = [src]
    if copy_all_walls:
      for extra_name in ("wall0.png", "wall1.png", "wall2.png"):
        extra = src.parent / extra_name
        if extra != src and _is_nonempty_file(extra):
          targets.append(extra)

    copied_primary: Optional[Path] = None
    for item in targets:
      dest = FALLBACK_WALLPAPER_DIR / item.name
      if not _is_nonempty_file(dest):
        fd, tmp_name = tempfile.mkstemp(prefix=f".{dest.name}.", dir=str(FALLBACK_WALLPAPER_DIR))
        tmp = Path(tmp_name)
        try:
          # copyfileobj + fchmod 0644 because /nix/store assets are 0444 read-only
          with open(item, "rb") as src_fh, os.fdopen(fd, "wb") as dst_fh:
            fd = -1
            shutil.copyfileobj(src_fh, dst_fh)
            dst_fh.flush()
            os.fchmod(dst_fh.fileno(), 0o644)
          os.replace(tmp, dest)
        finally:
          if fd >= 0:
            os.close(fd)
          tmp.unlink(missing_ok=True)
      if copied_primary is None and _is_nonempty_file(dest):
        copied_primary = dest

    return copied_primary
  except OSError as e:
    log_warn(f"could not copy fallback wallpaper from {src}: {e}")
    return src if _is_nonempty_file(src) else None


def sanitize_host_dbus() -> None:
  """Replace leaked Flatpak session bus paths when running directly on the host."""
  if os.path.exists("/.flatpak-info"):
    return
  dbus_addr = os.environ.get("DBUS_SESSION_BUS_ADDRESS", "")
  if "/run/flatpak/bus" not in dbus_addr and dbus_addr:
    return
  host_bus = os.path.join(str(XDG_RUNTIME_DIR), "bus")
  try:
    if stat.S_ISSOCK(os.stat(host_bus).st_mode):
      os.environ["DBUS_SESSION_BUS_ADDRESS"] = f"unix:path={host_bus}"
  except OSError:
    pass


sanitize_host_dbus()


def in_gnome_session() -> bool:
  return any(
      "gnome" in os.environ.get(k, "").lower()
      for k in ("XDG_CURRENT_DESKTOP", "XDG_SESSION_DESKTOP", "DESKTOP_SESSION")
  )


def _read_dconf_str(path: str) -> str:
  if not shutil.which("dconf"):
    return ""
  try:
    r = subprocess.run(["dconf", "read", path], capture_output=True, text=True, timeout=1.5)
    if r.returncode == 0:
      return r.stdout.strip().strip("'").strip('"')
  except Exception:
    pass
  return ""


def _gnome_set_str(schema: str, key: str, dconf_path: str, value: str) -> bool:
  if shutil.which("gsettings"):
    try:
      r = subprocess.run(
          ["gsettings", "set", schema, key, value],
          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2,
      )
      if r.returncode == 0:
        return True
    except Exception:
      pass
  if shutil.which("dconf"):
    escaped = value.replace("\\", "\\\\").replace("'", "\\'")
    try:
      r = subprocess.run(
          ["dconf", "write", dconf_path, f"'{escaped}'"],
          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2,
      )
      return r.returncode == 0
    except Exception:
      pass
  return False


def _gnome_apply_mode(mode: str) -> None:
  _gnome_set_str(
      "org.gnome.desktop.interface",
      "color-scheme",
      "/org/gnome/desktop/interface/color-scheme",
      "prefer-dark" if mode == "dark" else "prefer-light",
  )


def _gnome_apply_picture(img_path: str, mode: str, resize: str = "crop") -> None:
  # encode as a real file:// URI so spaces, # and unicode filenames don't break GNOME backgrounds
  uri = Path(img_path).resolve().as_uri()
  pic_opt = {"crop": "zoom", "fit": "scaled", "stretch": "stretched", "no": "centered"}.get(resize, "zoom")
  for key, val in (("picture-uri", uri), ("picture-uri-dark", uri), ("picture-options", pic_opt)):
    _gnome_set_str("org.gnome.desktop.background", key, f"/org/gnome/desktop/background/{key}", val)
  _gnome_apply_mode(mode)


def _gnome_apply_solid_color(hex_color: str, mode: str) -> None:
  pairs = (
      ("picture-uri", ""),
      ("picture-uri-dark", ""),
      ("picture-options", "none"),
      ("color-shading-type", "solid"),
      ("primary-color", hex_color),
  )
  for key, val in pairs:
    _gnome_set_str("org.gnome.desktop.background", key, f"/org/gnome/desktop/background/{key}", val)
  _gnome_apply_mode(mode)


def sync_gnome_backgrounds(quiet: bool = False) -> bool:
  sync_bin = Path.home() / ".local" / "bin" / "sync-gnome-wallpapers"
  if not sync_bin.exists():
    if not quiet:
      log_warn(f"sync-gnome-wallpapers helper not found at {sync_bin}")
    return False
  try:
    res = subprocess.run([str(sync_bin)], capture_output=quiet, text=True, timeout=15)
    if res.returncode == 0:
      if not quiet:
        log_ok("synced gnome background picker xml from ~/.wallpapers")
      return True
    if not quiet:
      log_err("sync-gnome-wallpapers failed")
  except Exception as e:
    if not quiet:
      log_err(f"sync-gnome-wallpapers failed: {e}")
  return False


def load_settings() -> dict:
  settings = dict(DEFAULT_SETTINGS)
  conf_path = SETTINGS_CONF if SETTINGS_CONF.exists() else FALLBACK_SETTINGS_CONF
  if not conf_path.exists():
    return settings

  try:
    for line in conf_path.read_text(encoding="utf-8").splitlines():
      line = line.strip()
      if not line or line.startswith("#") or "=" not in line:
        continue
      key, val = line.split("=", 1)
      key, val = key.strip(), val.strip()
      if (val.startswith('"') and val.endswith('"')) or (val.startswith("'") and val.endswith("'")):
        val = val[1:-1]

      if key in {"awwwTransitionAngle", "awwwTransitionStep", "awwwTransitionFps"}:
        try:
          settings[key] = int(val)
        except ValueError:
          pass
      elif key in {"mpvPanscan", "awwwTransitionDuration"}:
        try:
          settings[key] = float(val)
        except ValueError:
          pass
      elif key in {"mpvAudio", "awwwInvertY"}:
        settings[key] = val.lower() in ("true", "1", "yes")
      else:
        settings[key] = val
  except Exception as e:
    log_warn(f"could not read {conf_path.name}: {e}")

  return settings


def format_kv_value(v) -> str:
  if isinstance(v, bool):
    return "true" if v else "false"
  if isinstance(v, (int, float)):
    return str(v)
  safe = str(v).replace("\n", "").replace("\r", "")
  return f'"{safe}"'


def _sync_sddm_greeter() -> None:
  try:
    import sddm_sync

    sddm_sync.sync_sddm()
  except Exception:
    pass


def update_settings(updates: dict):
  with state_lock():
    try:
      SETTINGS_CONF.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
      if SETTINGS_CONF.parent.is_symlink():
        log_warn("refusing to update settings.conf inside symlinked state directory")
        return
      try:
        os.chmod(SETTINGS_CONF.parent, 0o700)
      except OSError:
        pass
      state_root = APP_STATE_DIR.resolve()
      if SETTINGS_CONF.is_symlink():
        resolved = SETTINGS_CONF.resolve()
        # only break home-manager read-only symlinks into /nix/store; reject arbitrary symlinks
        if str(resolved).startswith("/nix/store/"):
          lines = (
              resolved.read_text(encoding="utf-8").splitlines()
              if resolved.is_file()
              else [f"{k}={format_kv_value(v)}" for k, v in DEFAULT_SETTINGS.items()]
          )
          SETTINGS_CONF.unlink(missing_ok=True)
          real_conf = SETTINGS_CONF
        else:
          log_warn(f"refusing to follow symlinked settings.conf -> {resolved}")
          return
      elif SETTINGS_CONF.exists():
        real_conf = SETTINGS_CONF.resolve()
        if not real_conf.is_relative_to(state_root):
          log_warn(f"refusing to write settings.conf outside {state_root}")
          return
        lines = real_conf.read_text(encoding="utf-8").splitlines()
      elif FALLBACK_SETTINGS_CONF.exists() and not FALLBACK_SETTINGS_CONF.is_symlink():
        real_conf = SETTINGS_CONF
        lines = FALLBACK_SETTINGS_CONF.read_text(encoding="utf-8").splitlines()
      else:
        real_conf = SETTINGS_CONF
        lines = [f"{k}={format_kv_value(v)}" for k, v in DEFAULT_SETTINGS.items()]

      if not real_conf.resolve(strict=False).is_relative_to(state_root):
        log_warn(f"refusing to write settings.conf outside {state_root}")
        return

      keys_to_update = dict(updates)
      updated_lines = []
      for line in lines:
        trimmed = line.strip()
        if trimmed and not trimmed.startswith("#") and "=" in trimmed:
          k, _ = trimmed.split("=", 1)
          k = k.strip()
          if k in keys_to_update:
            updated_lines.append(f"{k}={format_kv_value(keys_to_update.pop(k))}")
            continue
        updated_lines.append(line)

      for k, v in keys_to_update.items():
        updated_lines.append(f"{k}={format_kv_value(v)}")

      payload = ("\n".join(updated_lines) + "\n").encode("utf-8")
      fd, tmp_name = tempfile.mkstemp(prefix=".settings.conf.", dir=str(real_conf.parent))
      try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "wb") as fh:
          fd = -1
          fh.write(payload)
          fh.flush()
          os.fsync(fh.fileno())
        os.replace(tmp_name, real_conf)
      except BaseException:
        if fd >= 0:
          os.close(fd)
        try:
          os.unlink(tmp_name)
        except OSError:
          pass
        raise
    except Exception as e:
      log_warn(f"failed to update settings.conf: {e}")


def clean_field(val: str) -> str:
  return str(val).replace("|", "_").replace("\n", "").replace("\r", "")


def write_saved_wp(
    wallpapers: Optional[list] = None,
    current_wp: Optional[str] = None,
    mode: Optional[str] = None,
    scheme: Optional[str] = None,
):
  with state_lock():
    cfg = load_settings()
    existing_wps = []

    if wallpapers is None and SAVED_WP_FILE.exists():
      try:
        for line in SAVED_WP_FILE.read_text(encoding="utf-8").splitlines():
          if line.startswith("wp="):
            existing_wps.append(line)
          elif line.startswith("current=") and current_wp is None:
            current_wp = line.split("=", 1)[1].strip()
          elif line.startswith("mode=") and mode is None:
            mode = line.split("=", 1)[1].strip()
          elif line.startswith("scheme=") and scheme is None:
            scheme = line.split("=", 1)[1].strip()
      except Exception:
        pass

    cur = current_wp if current_wp is not None else str(cfg.get("currentWallpaper", ""))
    m = mode if mode is not None else str(cfg.get("matugenMode", "dark"))
    s = scheme if scheme is not None else str(cfg.get("matugenScheme", "scheme-tonal-spot"))

    out_lines = [
        f"current={clean_field(cur)}",
        f"static={clean_field(str(CURR_WALL_STATIC))}",
        f"mode={clean_field(m)}",
        f"scheme={clean_field(s)}",
    ]

    if wallpapers is not None:
      for w in wallpapers:
        p = clean_field(w.get("path", ""))
        thumb = clean_field(w.get("thumb", p))
        name = clean_field(w.get("name", ""))
        ext = clean_field(w.get("ext", ""))
        live = "1" if w.get("isLive") else "0"
        video = "1" if w.get("isVideo") else "0"
        gif = "1" if w.get("isGif") else "0"
        cat = clean_field(w.get("category", "root"))
        parent = clean_field(w.get("parentCategory", "root"))
        sub = clean_field(w.get("subCategory", ""))
        out_lines.append(
            f"wp={p}|thumb={thumb}|name={name}|ext={ext}|live={live}|video={video}|gif={gif}|cat={cat}|parent={parent}|sub={sub}"
        )
    else:
      out_lines.extend(existing_wps)

    try:
      SAVED_WP_FILE.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
      if SAVED_WP_FILE.parent.is_symlink() or SAVED_WP_FILE.is_symlink():
        log_warn("refusing to write saved_wp via symlink")
        return
      payload = ("\n".join(out_lines) + "\n").encode("utf-8")
      fd, tmp_name = tempfile.mkstemp(prefix=".saved_wp.", dir=str(SAVED_WP_FILE.parent))
      try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "wb") as fh:
          fd = -1
          fh.write(payload)
          fh.flush()
          os.fsync(fh.fileno())
        os.replace(tmp_name, SAVED_WP_FILE)
      except BaseException:
        if fd >= 0:
          os.close(fd)
        try:
          os.unlink(tmp_name)
        except OSError:
          pass
        raise
    except Exception as e:
      log_warn(f"failed to write saved_wp: {e}")


def read_saved_wp_list() -> list:
  if not SAVED_WP_FILE.exists():
    return []
  wps = []
  try:
    for line in SAVED_WP_FILE.read_text(encoding="utf-8").splitlines():
      line = line.strip()
      if not line.startswith("wp="):
        continue
      parts = line[3:].split("|")
      if not parts or not parts[0]:
        continue
      item = {
          "path": parts[0], "thumb": parts[0], "name": "", "ext": "",
          "isLive": False, "isVideo": False, "isGif": False,
          "category": "root", "parentCategory": "root", "subCategory": "",
      }
      for kv in parts[1:]:
        if "=" not in kv:
          continue
        k, v = kv.split("=", 1)
        if k == "thumb":
          item["thumb"] = v or parts[0]
        elif k == "name":
          item["name"] = v
        elif k == "ext":
          item["ext"] = v
        elif k == "live":
          item["isLive"] = v == "1"
        elif k == "video":
          item["isVideo"] = v == "1"
        elif k == "gif":
          item["isGif"] = v == "1"
        elif k == "cat":
          item["category"] = v
        elif k == "parent":
          item["parentCategory"] = v
        elif k == "sub":
          item["subCategory"] = v
      wps.append(item)
  except Exception:
    return []
  return wps


def _detect_media_magic(head: bytes, total_size: Optional[int] = None) -> Optional[str]:
  img_fmt = _detect_image_magic_bytes(head, total_size=total_size)
  if img_fmt:
    return img_fmt
  if len(head) >= 12 and head[4:8] == b"ftyp":
    brand = head[8:12]
    if brand in (b"avif", b"avis", b"mif1"):
      return "avif"
    if brand == b"qt  ":
      return "mov"
    return "mp4"
  if head.startswith(b"\x1a\x45\xdf\xa3"):
    return "webm" if b"webm" in head[:128].lower() else "mkv"
  return None


def _looks_like_svg(head: bytes) -> bool:
  sample = head.lstrip()[:512].lower()
  return sample.startswith(b"<svg") or (sample.startswith(b"<?xml") and b"<svg" in sample)


def _thumb_is_fresh(src_path: str, target_thumb: Path) -> bool:
  try:
    if not target_thumb.exists():
      return False
    t_stat = target_thumb.stat()
    return t_stat.st_size > 0 and t_stat.st_mtime >= os.stat(src_path).st_mtime
  except OSError:
    return False


def make_static_thumb(src_path: str, target_thumb: Path) -> bool:
  """Atomically render a static jpg frame from video, gif, or local svg into target_thumb."""
  try:
    resolved_path = Path(src_path).expanduser().resolve(strict=True)
    st = resolved_path.stat()
    if not stat.S_ISREG(st.st_mode) or st.st_size <= 0:
      return False
    with open(resolved_path, "rb") as fh:
      head = fh.read(512)
  except OSError:
    return False

  resolved_src = str(resolved_path)
  if _thumb_is_fresh(resolved_src, target_thumb):
    return True
  target_thumb.parent.mkdir(parents=True, exist_ok=True)
  ext = resolved_path.suffix.lower()
  media_fmt = _detect_media_magic(head, total_size=st.st_size)
  is_local_svg = ext == ".svg" and _looks_like_svg(head)
  if not media_fmt and not is_local_svg:
    return False

  fd, tmp_jpg_name = tempfile.mkstemp(prefix=".thumb_", suffix=".jpg", dir=str(target_thumb.parent))
  os.close(fd)
  tmp_jpg = Path(tmp_jpg_name)

  try:
    if is_local_svg:
      if shutil.which("rsvg-convert"):
        fd_p, tmp_png_name = tempfile.mkstemp(prefix=".thumb_", suffix=".png", dir=str(target_thumb.parent))
        os.close(fd_p)
        tmp_png = Path(tmp_png_name)
        try:
          subprocess.run(
              ["rsvg-convert", "-w", "1920", "-o", str(tmp_png), "--", resolved_src],
              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10, check=True,
          )
          if _is_nonempty_file(tmp_png):
            if shutil.which("magick"):
              subprocess.run(
                  ["magick", f"png:{tmp_png}", f"jpeg:{tmp_jpg}"],
                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=8, check=True,
              )
              if _is_nonempty_file(tmp_jpg):
                os.replace(tmp_jpg, target_thumb)
                return True
            elif shutil.which("ffmpeg"):
              subprocess.run(
                  ["ffmpeg", "-y", "-i", f"file:{tmp_png}", "-vframes", "1", "-q:v", "2", f"file:{tmp_jpg}"],
                  stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=8, check=True,
              )
              if _is_nonempty_file(tmp_jpg):
                os.replace(tmp_jpg, target_thumb)
                return True
        except Exception:
          pass
        finally:
          tmp_png.unlink(missing_ok=True)
      if shutil.which("magick"):
        try:
          subprocess.run(
              ["magick", f"svg:{resolved_src}[0]", f"jpeg:{tmp_jpg}"],
              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10, check=True,
          )
          if _is_nonempty_file(tmp_jpg):
            os.replace(tmp_jpg, target_thumb)
            return True
        except Exception:
          pass
      return False

    if shutil.which("ffmpeg") and (media_fmt in ("gif", "mp4", "mov", "webm", "mkv") or ext in (VIDEO_EXTS | ANIM_EXTS)):
      # skip the 0.5s seek on gifs so short loops don't pay for two ffmpeg spawns
      attempts = (
          [["ffmpeg", "-y", "-i", f"file:{resolved_src}", "-vframes", "1", "-q:v", "2", f"file:{tmp_jpg}"]]
          if media_fmt == "gif" or ext in ANIM_EXTS
          else [
              ["ffmpeg", "-y", "-ss", "00:00:00.5", "-i", f"file:{resolved_src}", "-vframes", "1", "-q:v", "2", f"file:{tmp_jpg}"],
              ["ffmpeg", "-y", "-i", f"file:{resolved_src}", "-vframes", "1", "-q:v", "2", f"file:{tmp_jpg}"],
          ]
      )
      for args in attempts:
        try:
          tmp_jpg.unlink(missing_ok=True)
          subprocess.run(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10, check=True)
          if _is_nonempty_file(tmp_jpg):
            os.replace(tmp_jpg, target_thumb)
            return True
        except Exception:
          pass

    if shutil.which("magick") and media_fmt:
      try:
        tmp_jpg.unlink(missing_ok=True)
        subprocess.run(
            ["magick", f"{media_fmt}:{resolved_src}[0]", f"jpeg:{tmp_jpg}"],
            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10, check=True,
        )
        if _is_nonempty_file(tmp_jpg):
          os.replace(tmp_jpg, target_thumb)
          return True
      except Exception:
        pass
    return False
  finally:
    tmp_jpg.unlink(missing_ok=True)


make_video_thumb = make_static_thumb


def is_live_url(url: str) -> bool:
  clean = url.lower().split("?")[0]
  return (
      any(clean.endswith(ext) for ext in (".gif", ".mp4", ".webm", ".mkv", ".mov"))
      or "giphy.com" in clean
      or "tenor.com" in clean
  )


def extract_filename(url: str, is_live: bool, content_type: str = "") -> str:
  import urllib.parse

  parsed_path = urllib.parse.urlsplit(url).path
  decoded_path = urllib.parse.unquote(parsed_path)
  raw_stem = Path(decoded_path).stem
  suffix = Path(decoded_path).suffix.lower()
  h = hashlib.md5(url.encode("utf-8")).hexdigest()[:10]

  # sanitize pipes (saved_wp delimiter) and cap length well under NAME_MAX
  stem = re.sub(r"[^a-zA-Z0-9._-]+", "_", raw_stem).strip("._-")[:80]
  generic = {"", "giphy", "image", "download", "wallpaper", "thumb", "200", "default", "view"}
  if not suffix or suffix not in ALL_EXTS:
    ct_base = content_type.split(";")[0].strip().lower()
    suffix = MIME_TO_EXT.get(ct_base, ".mp4" if is_live else ".jpg")

  stem = (f"live_{h}" if is_live else f"wp_{h}") if (not stem or stem.lower() in generic) else f"{stem}_{h}"
  return f"{stem}{suffix}"


MAX_DOWNLOAD_BYTES = 200 * 1024 * 1024
MAX_API_BYTES = 4 * 1024 * 1024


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
    addr = info[4][0]
    try:
      ip = ipaddress.ip_address(addr)
    except ValueError:
      return False
    if ip.is_private or ip.is_loopback or ip.is_link_local or ip.is_reserved or ip.is_unspecified or ip.is_multicast:
      return False
  return True


def _validate_remote_url(url: str, allow_http: bool = False) -> None:
  allowed_schemes = ("https", "http") if allow_http else ("https",)
  parsed = urllib.parse.urlsplit(url)
  scheme = parsed.scheme.lower()
  if scheme not in allowed_schemes:
    raise ValueError(f"disallowed url scheme '{scheme or 'none'}'")
  if not parsed.hostname or not _is_public_hostname(parsed.hostname):
    raise ValueError(f"refusing non-public or unresolvable host '{parsed.hostname or ''}'")


def _build_safe_opener(allow_http: bool = False, max_redirects: int = 5):
  class _BoundedSafeRedirectHandler(urllib.request.HTTPRedirectHandler):
    def __init__(self):
      self._count = 0

    def redirect_request(self, req, fp, code, msg, headers, newurl):
      self._count += 1
      if self._count > max_redirects:
        raise ValueError("too many redirects")
      resolved = urllib.parse.urljoin(req.full_url, newurl)
      _validate_remote_url(resolved, allow_http=allow_http)
      return super().redirect_request(req, fp, code, msg, headers, resolved)

  return urllib.request.build_opener(_BoundedSafeRedirectHandler())


def _find_cached_download(dest_path: Path) -> Optional[Path]:
  if _is_nonempty_file(dest_path):
    return dest_path
  if dest_path.parent.is_dir():
    for cand in dest_path.parent.glob(f"{dest_path.stem}.*"):
      if cand.suffix.lower() in (ALL_EXTS - {".svg"}) and _is_nonempty_file(cand):
        return cand
  return None


def stream_download(url: str, dest_path: Path, timeout: int = 30, max_bytes: int = MAX_DOWNLOAD_BYTES, allow_http: bool = False) -> Optional[Path]:
  """Download url atomically with byte/deadline limits, bounded public HTTPS redirects, and media magic checks."""
  try:
    _validate_remote_url(url, allow_http=allow_http)
  except ValueError as e:
    log_err(f"refusing download url: {e}: {url}")
    return None

  url_ext = Path(urllib.parse.unquote(urllib.parse.urlsplit(url).path)).suffix.lower()
  if url_ext == ".svg" or dest_path.suffix.lower() == ".svg":
    log_err(f"refusing remote svg download: {url}")
    return None

  opener = _build_safe_opener(allow_http=allow_http, max_redirects=5)
  dest_path.parent.mkdir(parents=True, exist_ok=True)
  fd, tmp_name = tempfile.mkstemp(prefix=".part_", dir=str(dest_path.parent))
  temp_dest = Path(tmp_name)
  req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) quickshell/1.0"})
  deadline = time.monotonic() + max(90, timeout * 4)
  try:
    with opener.open(req, timeout=timeout) as resp:
      ct = (resp.headers.get("Content-Type") or "").split(";")[0].strip().lower()
      if ct == "image/svg+xml":
        raise ValueError("refusing remote image/svg+xml response")
      if ct and not (ct.startswith(("image/", "video/")) or ct == "application/octet-stream"):
        raise ValueError(f"server returned non-media Content-Type '{ct}'")
      cl_raw = resp.headers.get("Content-Length")
      if cl_raw and cl_raw.isdigit() and int(cl_raw) > max_bytes:
        raise ValueError(f"remote file exceeds {max_bytes // (1024 * 1024)} MiB limit")

      final_dest = dest_path.with_suffix(MIME_TO_EXT[ct]) if (url_ext not in ALL_EXTS and ct in MIME_TO_EXT) else dest_path

      total = 0
      head = bytearray()
      with os.fdopen(fd, "wb") as out_file:
        fd = -1
        while True:
          if time.monotonic() > deadline:
            raise TimeoutError("download exceeded total deadline")
          chunk = resp.read(65536)
          if not chunk:
            break
          if len(head) < 512:
            head.extend(chunk[: 512 - len(head)])
          total += len(chunk)
          if total > max_bytes:
            raise ValueError(f"download exceeded {max_bytes // (1024 * 1024)} MiB limit")
          out_file.write(chunk)

    if total <= 0:
      raise ValueError("downloaded empty file")
    if _looks_like_svg(bytes(head)):
      raise ValueError("refusing remote svg content")
    detected = _detect_media_magic(bytes(head), total_size=total)
    if not detected:
      raise ValueError("downloaded content failed raster/video magic byte verification")
    os.chmod(temp_dest, 0o644)
    os.replace(temp_dest, final_dest)
    return final_dest
  except Exception as e:
    if fd >= 0:
      os.close(fd)
    temp_dest.unlink(missing_ok=True)
    log_err(f"download failed for {url}: {e}")
    return None


def _ensure_wayland_env() -> bool:
  if os.environ.get("WAYLAND_DISPLAY"):
    return True
  # sniff an active wayland socket when invoked from ssh/tmux/systemd
  if XDG_RUNTIME_DIR.is_dir():
    for sock in sorted(XDG_RUNTIME_DIR.glob("wayland-*")):
      if sock.suffix == ".lock":
        continue
      try:
        if stat.S_ISSOCK(sock.stat().st_mode):
          os.environ["WAYLAND_DISPLAY"] = sock.name
          return True
      except OSError:
        continue
  return False


def _awww_running() -> bool:
  if not shutil.which("awww"):
    return False
  try:
    return subprocess.run(
        ["awww", "query"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2
    ).returncode == 0
  except Exception:
    return False


def _find_mpvpaper_pids() -> list[int]:
  pids: list[int] = []
  self_pid = os.getpid()
  my_uid = os.getuid()
  try:
    with os.scandir("/proc") as it:
      for entry in it:
        name = entry.name
        if not name.isdigit():
          continue
        pid = int(name)
        if pid == self_pid:
          continue
        try:
          if entry.stat(follow_symlinks=False).st_uid != my_uid:
            continue
          with open(f"/proc/{name}/comm", "r", encoding="utf-8", errors="replace") as fh:
            comm = fh.read().strip()
          if comm == "mpvpaper" or comm.startswith(".mpvpaper-"):
            pids.append(pid)
            continue
          if "mpv" not in comm:
            continue
          with open(f"/proc/{name}/cmdline", "rb") as fh:
            cmdline = fh.read()
          if cmdline:
            argv0 = cmdline.split(b"\0", 1)[0].decode("utf-8", errors="replace")
            if Path(argv0).name in {"mpvpaper", ".mpvpaper-wrapped"}:
              pids.append(pid)
        except OSError:
          continue
  except OSError:
    return pids
  return pids


def _mpvpaper_running() -> bool:
  return bool(_find_mpvpaper_pids())


def ensure_awww_daemon() -> bool:
  if in_gnome_session():
    return False
  if not shutil.which("awww") or not shutil.which("awww-daemon"):
    log_err("awww / awww-daemon not found in PATH")
    return False
  if not _ensure_wayland_env():
    log_err("no active WAYLAND_DISPLAY found; cannot reach awww-daemon")
    return False
  if _awww_running():
    return True

  try:
    # only clean stale sockets for our WAYLAND_DISPLAY so we don't nuke another session
    wdisp = os.environ.get("WAYLAND_DISPLAY", "")
    if XDG_RUNTIME_DIR.exists() and wdisp:
      for p in XDG_RUNTIME_DIR.glob(f"{wdisp}-awww-daemon*"):
        p.unlink(missing_ok=True)
    subprocess.Popen(
        ["awww-daemon", "--format", "argb"],
        start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
    )
    for _ in range(25):
      time.sleep(0.1)
      if _awww_running():
        return True
  except Exception as e:
    log_err(f"failed to start awww-daemon: {e}")
  return False


def kill_mpvpaper() -> bool:
  pids = _find_mpvpaper_pids()
  if not pids:
    return True
  import signal
  ok = True
  for pid in pids:
    try:
      os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
      pass
    except OSError:
      ok = False

  for _ in range(10):
    time.sleep(0.05)
    if not _find_mpvpaper_pids():
      return True

  for pid in _find_mpvpaper_pids():
    try:
      os.kill(pid, signal.SIGKILL)
    except ProcessLookupError:
      pass
    except OSError:
      ok = False

  time.sleep(0.05)
  return ok and not _find_mpvpaper_pids()


def stop_live_wallpapers() -> bool:
  if not _mpvpaper_running():
    log_ok("no live video wallpaper running")
    return True
  if kill_mpvpaper():
    log_ok("stopped live wallpapers")
    return True
  log_err("failed to stop mpvpaper")
  return False


def _stable_wallpaper_path(p: Path) -> str:
  """Keep logical path for symlinks into /nix/store so nix GC won't snap saved paths."""
  try:
    resolved = p.resolve()
  except Exception:
    return str(p.absolute())
  if str(resolved).startswith("/nix/store/"):
    return os.path.abspath(str(p))
  return str(resolved)


def _allowed_wallpaper_roots(include_nix_store: bool = False) -> list[Path]:
  roots: list[Path] = []
  for r in [WALLPAPERS_DIR, *EXTRA_WALLPAPER_DIRS, *SYSTEM_HYPR_SHARE_DIRS]:
    try:
      if r.exists():
        roots.append(r.resolve())
    except OSError:
      continue
  if include_nix_store:
    roots.append(Path("/nix/store"))
  return roots


def _is_within_roots(path: Path, roots: list[Path]) -> bool:
  try:
    resolved = path.resolve()
  except OSError:
    return False
  return any(resolved.is_relative_to(root) for root in roots)


def _visit_dir_once(path: str, visited: set, allowed_roots: Optional[list[Path]] = None) -> bool:
  try:
    if allowed_roots is not None and not _is_within_roots(Path(path), allowed_roots):
      return False
    st = os.stat(path)
    key = (st.st_dev, st.st_ino)
    if key in visited:
      return False
    visited.add(key)
    return True
  except OSError:
    return False


def scan() -> list:
  # seed fallback from /run/current-system/sw/share/hypr so fresh setups aren't empty
  ensure_fallback_wallpaper()

  wallpapers = []
  seen_inodes, seen_paths, visited_dirs = set(), set(), set()
  videos_to_thumb = []
  walk_roots = _allowed_wallpaper_roots(include_nix_store=False)
  file_roots = _allowed_wallpaper_roots(include_nix_store=True)

  search_roots = [WALLPAPERS_DIR] + [d for d in EXTRA_WALLPAPER_DIRS if d.is_dir()]
  for base_dir in search_roots:
    if not base_dir.is_dir() or not _visit_dir_once(str(base_dir), visited_dirs, walk_roots):
      continue

    for root_dir, dirnames, files in os.walk(base_dir, followlinks=True):
      # skip hidden dirs (.git, .thumbs), symlink loops, and links escaping allowed roots
      dirnames[:] = [
          d for d in dirnames
          if not d.startswith(".") and _visit_dir_once(os.path.join(root_dir, d), visited_dirs, walk_roots)
      ]

      for fname in files:
        if fname.startswith("."):
          continue
        p = Path(root_dir) / fname
        ext = p.suffix.lower()
        if ext not in ALL_EXTS:
          continue
        if not _is_within_roots(p, file_roots):
          continue

        # skip broken symlinks and 0-byte ghosts
        try:
          st = p.stat()
          if not stat.S_ISREG(st.st_mode) or st.st_size <= 0:
            continue
        except OSError:
          continue

        inode_key = (st.st_dev, st.st_ino)
        if inode_key in seen_inodes:
          continue
        seen_inodes.add(inode_key)

        stored_path = _stable_wallpaper_path(p)
        if stored_path in seen_paths:
          continue
        seen_paths.add(stored_path)

        try:
          rel_dir = Path(root_dir).relative_to(base_dir)
          rel_parts = rel_dir.parts
          category = str(rel_dir) if str(rel_dir) != "." else "root"
          parent_category = rel_parts[0] if len(rel_parts) > 0 and rel_parts[0] != "." else "root"
          sub_category = rel_parts[1] if len(rel_parts) > 1 else ""
        except ValueError:
          category, parent_category, sub_category = "general", "general", ""

        is_video = ext in VIDEO_EXTS
        is_gif = ext in ANIM_EXTS
        thumb_path = stored_path

        if is_video or ext == ".svg":
          h = hashlib.md5(stored_path.encode("utf-8")).hexdigest()
          t_file = THUMB_DIR / f"{h}.jpg"
          thumb_path = str(t_file.resolve())
          if not _thumb_is_fresh(stored_path, t_file):
            videos_to_thumb.append((stored_path, t_file))

        wallpapers.append({
            "path": stored_path, "thumb": thumb_path, "name": p.stem,
            "ext": ext.lstrip("."), "isVideo": is_video, "isGif": is_gif,
            "isLive": is_video or is_gif, "category": category,
            "parentCategory": parent_category, "subCategory": sub_category,
        })

  if videos_to_thumb:
    from concurrent.futures import ThreadPoolExecutor

    with ThreadPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as executor:
      results = list(executor.map(lambda item: make_static_thumb(item[0], item[1]), videos_to_thumb))
    ok_thumbs = {str(t.resolve()) for (_, t), ok in zip(videos_to_thumb, results) if ok and _is_nonempty_file(t)}
    for w in wallpapers:
      if w["thumb"] != w["path"] and w["thumb"] not in ok_thumbs and not _is_nonempty_file(Path(w["thumb"])):
        w["thumb"] = w["path"]

  wallpapers.sort(key=lambda w: (w["parentCategory"], w["subCategory"], w["name"].lower()))
  write_saved_wp(wallpapers=wallpapers)
  return wallpapers


def atomic_symlink(target_path: Path, symlink_path: Path):
  # never point a managed symlink at itself
  if os.path.abspath(str(target_path)) == os.path.abspath(str(symlink_path)):
    return
  target_str = _stable_wallpaper_path(target_path)
  if os.path.abspath(target_str) == os.path.abspath(str(symlink_path)):
    target_str = str(target_path.resolve())

  symlink_path.parent.mkdir(parents=True, exist_ok=True)
  tmp_link = symlink_path.parent / f".{symlink_path.name}.{secrets.token_hex(6)}"
  try:
    if tmp_link.is_symlink() or tmp_link.exists():
      tmp_link.unlink()
    tmp_link.symlink_to(target_str)
    os.replace(tmp_link, symlink_path)
  except Exception:
    try:
      if symlink_path.is_symlink() or symlink_path.exists():
        symlink_path.unlink()
      symlink_path.symlink_to(target_str)
    except Exception:
      pass


def _normalize_local_path(raw: str) -> Path:
  if raw.startswith("file://"):
    import urllib.parse

    return Path(urllib.parse.unquote(urllib.parse.urlsplit(raw).path)).expanduser()
  return Path(raw).expanduser()


def resolve_wallpaper_path(path_str: Optional[str] = None, allow_fallback: bool = True) -> Optional[str]:
  if path_str:
    p = _normalize_local_path(path_str)
    if _is_nonempty_file(p):
      if os.path.abspath(str(p)) in (os.path.abspath(str(CURR_WALL_SYMLINK)), os.path.abspath(str(CURR_WALL_STATIC))):
        try:
          return str(p.resolve())
        except Exception:
          return None
      return _stable_wallpaper_path(p)
    if not allow_fallback:
      return None

  if CURR_WALL_SYMLINK.is_symlink() or CURR_WALL_SYMLINK.exists():
    try:
      raw_target = os.readlink(CURR_WALL_SYMLINK) if CURR_WALL_SYMLINK.is_symlink() else str(CURR_WALL_SYMLINK)
      cand = Path(raw_target)
      if not cand.is_absolute():
        cand = CURR_WALL_SYMLINK.parent / cand
      if _is_nonempty_file(cand):
        return _stable_wallpaper_path(cand)
    except Exception:
      pass

  cache_roots = _allowed_wallpaper_roots(include_nix_store=False)
  for cache_p in (CACHE_WALLPAPER, GLOBAL_CACHE_WALLPAPER):
    if cache_p.exists():
      try:
        line = cache_p.read_text(encoding="utf-8").strip()
        cand = Path(line) if line else None
        if cand is not None and _is_nonempty_file(cand) and _is_within_roots(cand, cache_roots):
          return _stable_wallpaper_path(cand)
      except Exception:
        pass

  try:
    cw = load_settings().get("currentWallpaper", "")
    if cw and _is_nonempty_file(Path(cw)):
      return _stable_wallpaper_path(Path(cw))
  except Exception:
    pass

  seeded_fallback = ensure_fallback_wallpaper()
  for c in (
      seeded_fallback,
      FALLBACK_WALLPAPER,
      WALLPAPERS_DIR / "windows" / "10" / "win10-1809-img0_3840x2160.jpg",
      WALLPAPERS_DIR / "windows" / "xp" / "bliss.png",
  ):
    if c is not None and _is_nonempty_file(c):
      return _stable_wallpaper_path(c)

  walk_roots = _allowed_wallpaper_roots(include_nix_store=False)
  file_roots = _allowed_wallpaper_roots(include_nix_store=True)
  for base_dir in [WALLPAPERS_DIR] + EXTRA_WALLPAPER_DIRS:
    if base_dir.is_dir():
      visited = set()
      if not _visit_dir_once(str(base_dir), visited, walk_roots):
        continue
      for root_dir, dirnames, files in os.walk(base_dir, followlinks=True):
        dirnames[:] = [
            d for d in dirnames
            if not d.startswith(".") and _visit_dir_once(os.path.join(root_dir, d), visited, walk_roots)
        ]
        for f in files:
          if not f.startswith(".") and Path(f).suffix.lower() in IMAGE_EXTS:
            cand = Path(root_dir) / f
            if _is_nonempty_file(cand) and _is_within_roots(cand, file_roots):
              return _stable_wallpaper_path(cand)
  return None


def update_wallpaper_symlinks(img_path: str) -> Tuple[bool, bool]:
  """Return (symlinks_updated, static_raster_ready)."""
  target = Path(img_path)
  if not _is_nonempty_file(target):
    fallback = resolve_wallpaper_path(None, allow_fallback=True)
    if not fallback:
      return False, False
    target = Path(fallback)

  stored_target = _stable_wallpaper_path(target)
  atomic_symlink(Path(stored_target), CURR_WALL_SYMLINK)

  static_ready = True
  if target.suffix.lower() in RASTERIZE_FOR_STATIC_EXTS:
    v_hash = hashlib.md5(stored_target.encode("utf-8")).hexdigest()
    v_thumb = THUMB_DIR / f"{v_hash}.jpg"
    if not _thumb_is_fresh(stored_target, v_thumb):
      make_static_thumb(stored_target, v_thumb)
    if _is_nonempty_file(v_thumb):
      atomic_symlink(v_thumb, CURR_WALL_STATIC)
    else:
      static_ready = False
      log_warn(f"could not rasterize {target.name} (missing ffmpeg/rsvg-convert/magick); keeping fallback static thumb")
      fb = ensure_fallback_wallpaper()
      if fb and _is_nonempty_file(fb):
        atomic_symlink(fb, CURR_WALL_STATIC)
  else:
    atomic_symlink(Path(stored_target), CURR_WALL_STATIC)

  for cp in (CACHE_WALLPAPER, GLOBAL_CACHE_WALLPAPER):
    try:
      cp.parent.mkdir(parents=True, exist_ok=True)
      cp.write_text(stored_target + "\n", encoding="utf-8")
    except Exception:
      pass
  return True, static_ready


def ensure_symlinks_valid():
  for link in (CURR_WALL_SYMLINK, CURR_WALL_STATIC):
    try:
      if not link.is_symlink() or not _is_nonempty_file(link.resolve()):
        resolved = resolve_wallpaper_path(None, allow_fallback=True)
        if resolved:
          update_wallpaper_symlinks(resolved)
        return
    except Exception:
      resolved = resolve_wallpaper_path(None, allow_fallback=True)
      if resolved:
        update_wallpaper_symlinks(resolved)
      return


def resolve_fill_color(raw_color: str) -> str:
  raw = (raw_color or "auto").strip()
  if not raw or raw.lower() == "auto":
    palette_css = XDG_CONFIG_HOME / "quickshell" / "palette.css"
    try:
      if palette_css.is_file():
        m = re.search(r"--background\s*:\s*(#[0-9a-fA-F]{6})\b", palette_css.read_text(encoding="utf-8"))
        if m:
          return m.group(1).lstrip("#").lower() + "ff"
    except Exception:
      pass
    return "000000ff"
  cleaned = raw.lstrip("#").lower()
  if re.fullmatch(r"[0-9a-f]{3}", cleaned):
    cleaned = "".join(c * 2 for c in cleaned)
  if re.fullmatch(r"[0-9a-f]{6}", cleaned):
    return cleaned + "ff"
  return cleaned if re.fullmatch(r"[0-9a-f]{8}", cleaned) else "000000ff"


def _normalize_hex_color(raw: str) -> Optional[str]:
  cleaned = raw.strip().lstrip("#").lower()
  if re.fullmatch(r"[0-9a-f]{3}", cleaned):
    cleaned = "".join(c * 2 for c in cleaned)
  return cleaned if re.fullmatch(r"[0-9a-f]{6}", cleaned) else None


def _normalize_scheme(raw: str, default: str = "scheme-tonal-spot") -> str:
  s = (raw or "").strip().lower()
  if not s:
    return default
  s = s if s.startswith("scheme-") else f"scheme-{s}"
  return s if s in SCHEMES else default


def _normalize_mode(raw: str, default: str = "dark") -> str:
  m = (raw or "").strip().lower()
  return m if m in ("dark", "light") else default


def _clamp_int(val: str, lo: int, hi: int, default: int) -> int:
  try:
    f = float(val)
    if not math.isfinite(f):
      return default
    return max(lo, min(hi, int(f)))
  except (ValueError, TypeError, OverflowError):
    return default


def _clamp_float(val: str, lo: float, hi: float, default: float) -> float:
  try:
    f = float(val)
    if not math.isfinite(f):
      return default
    return max(lo, min(hi, f))
  except (ValueError, TypeError, OverflowError):
    return default


def parse_wallpaper_args(raw_args: list) -> dict:
  cfg = load_settings()
  opts = {
      "img_path": "",
      "transition": str(cfg.get("awwwTransitionType", "wipe")),
      "angle": str(cfg.get("awwwTransitionAngle", 30)),
      "step": str(cfg.get("awwwTransitionStep", 90)),
      "duration": str(cfg.get("awwwTransitionDuration", 3)),
      "fps": str(cfg.get("awwwTransitionFps", 60)),
      "filt": str(cfg.get("awwwFilter", "Lanczos3")),
      "mode": str(cfg.get("matugenMode", "dark")),
      "scheme": str(cfg.get("matugenScheme", "scheme-tonal-spot")),
      "target_mon": "all",
      "panscan": str(cfg.get("mpvPanscan", 1.0)),
      "mpv_audio": "true" if cfg.get("mpvAudio", False) else "false",
      "resize": str(cfg.get("awwwResize", "crop")),
      "transition_pos": str(cfg.get("awwwTransitionPos", "center")),
      "crop_gravity": str(cfg.get("awwwCropGravity", "center")),
      "fill_color": str(cfg.get("awwwFillColor", "auto")),
      "bezier": str(cfg.get("awwwTransitionBezier", ".54,0,.34,.99")),
      "wave": str(cfg.get("awwwTransitionWave", "20,20")),
      "invert_y": "true" if cfg.get("awwwInvertY", False) else "false",
  }

  pos_keys = [
      "img_path", "transition", "angle", "step", "duration", "fps", "filt",
      "mode", "scheme", "target_mon", "panscan", "mpv_audio", "resize",
      "transition_pos", "crop_gravity", "fill_color", "bezier", "wave", "invert_y",
  ]
  value_flags = {
      "--transition": "transition", "-t": "transition",
      "--angle": "angle", "-a": "angle",
      "--step": "step", "-s": "step",
      "--duration": "duration", "-d": "duration",
      "--fps": "fps",
      "--filter": "filt", "--filt": "filt", "-f": "filt",
      "--mode": "mode", "-m": "mode",
      "--scheme": "scheme",
      "--monitor": "target_mon", "--mon": "target_mon", "-o": "target_mon",
      "--panscan": "panscan",
      "--resize": "resize", "-r": "resize",
      "--transition-pos": "transition_pos", "--pos": "transition_pos", "-p": "transition_pos",
      "--crop-gravity": "crop_gravity", "--gravity": "crop_gravity", "-g": "crop_gravity",
      "--fill-color": "fill_color", "--fill": "fill_color",
      "--transition-bezier": "bezier", "--bezier": "bezier",
      "--transition-wave": "wave", "--wave": "wave",
  }
  bool_flags = {
      "--audio": ("mpv_audio", "true"), "--no-audio": ("mpv_audio", "false"),
      "--no-resize": ("resize", "no"),
      "--invert-y": ("invert_y", "true"), "--no-invert-y": ("invert_y", "false"),
  }

  # expand --flag=value before scanning, stopping at --
  expanded, after_ddash = [], False
  for raw in raw_args:
    s = str(raw)
    if after_ddash:
      expanded.append(s)
    elif s == "--":
      after_ddash = True
      expanded.append(s)
    elif s.startswith("--") and "=" in s:
      flag, val = s.split("=", 1)
      expanded.extend([flag, val] if flag in value_flags else [s])
    else:
      expanded.append(s)

  explicit_flags, idx, pos_idx, literal_mode = set(), 0, 0, False
  while idx < len(expanded):
    arg = expanded[idx].strip()
    if not literal_mode and arg == "--":
      literal_mode = True
      idx += 1
      continue
    if not literal_mode and arg in value_flags and idx + 1 < len(expanded):
      key = value_flags[arg]
      opts[key] = expanded[idx + 1].strip()
      explicit_flags.add(key)
      idx += 2
    elif not literal_mode and arg in bool_flags:
      key, val = bool_flags[arg]
      opts[key] = val
      explicit_flags.add(key)
      idx += 1
    elif literal_mode or not arg.startswith("-") or re.fullmatch(r"-\d+(?:\.\d+)?", arg):
      while pos_idx < len(pos_keys) and pos_keys[pos_idx] in explicit_flags:
        pos_idx += 1
      if pos_idx < len(pos_keys):
        opts[pos_keys[pos_idx]] = arg
        pos_idx += 1
      idx += 1
    else:
      log_warn(f"ignoring unknown flag: {arg}")
      idx += 1

  return opts


def _last_stderr_line(err_text: str) -> str:
  lines = [ln.strip() for ln in (err_text or "").splitlines() if ln.strip()]
  return lines[-1] if lines else ""


def set_wallpaper(raw_args) -> bool:
  with state_lock():
    return _set_wallpaper_locked(raw_args)


def _set_wallpaper_locked(raw_args) -> bool:
  if not raw_args:
    log_err("usage: wp set <file> [options...]")
    return False

  opts = parse_wallpaper_args(raw_args)
  if not opts["img_path"]:
    log_err("no wallpaper path provided")
    return False

  resolved = resolve_wallpaper_path(opts["img_path"], allow_fallback=False)
  if not resolved:
    log_err(f"wallpaper file does not exist or is empty: {opts['img_path']}")
    return False

  img_path = resolved
  ext_lower = Path(img_path).suffix.lower()
  in_gnome = in_gnome_session()

  # preflight backend checks before mutating symlinks/settings so failed runs don't poison state
  if ext_lower in VIDEO_EXTS:
    if not in_gnome and not shutil.which("mpvpaper"):
      log_err("mpvpaper not found in PATH; refusing to kill awww for a video wallpaper")
      return False
  elif not in_gnome and not ensure_awww_daemon():
    return False

  cfg = load_settings()
  mode = _normalize_mode(opts["mode"], str(cfg.get("matugenMode", "dark")))
  scheme = _normalize_scheme(opts["scheme"], str(cfg.get("matugenScheme", "scheme-tonal-spot")))
  transition = opts["transition"] if opts["transition"] in VALID_TRANSITIONS else "wipe"
  filt = opts["filt"] if opts["filt"] in VALID_FILTERS else "Lanczos3"
  resize = opts["resize"] if opts["resize"] in VALID_RESIZES else "crop"
  crop_gravity = opts["crop_gravity"] if opts["crop_gravity"] in VALID_GRAVITIES else "center"
  fill_color = resolve_fill_color(opts.get("fill_color", "auto"))

  angle = _clamp_int(opts["angle"], -360, 360, 30)
  step = _clamp_int(opts["step"], 1, 255, 90)
  duration = _clamp_float(opts["duration"], 0.0, 60.0, 3.0)
  fps = _clamp_int(opts["fps"], 1, 360, 60)
  panscan = _clamp_float(opts["panscan"], 0.0, 1.0, 1.0)

  raw_bezier = str(opts.get("bezier", ".54,0,.34,.99")).replace(" ", "")
  bezier = raw_bezier if BEZIER_RE.fullmatch(raw_bezier) else ".54,0,.34,.99"
  raw_wave = str(opts.get("wave", "20,20")).replace(" ", "")
  wave = raw_wave if re.fullmatch(r"[1-9]\d*,[1-9]\d*", raw_wave) else "20,20"
  invert_y = str(opts.get("invert_y", "false")).lower() in ("true", "1", "yes")

  pos_map = {
      "center": "center", "top": "0.5,0.0", "bottom": "0.5,1.0",
      "left": "0.0,0.5", "right": "1.0,0.5", "top-left": "0.0,0.0",
      "top-right": "1.0,0.0", "bottom-left": "0.0,1.0", "bottom-right": "1.0,1.0",
  }
  raw_pos = opts["transition_pos"].strip()
  pos = pos_map[raw_pos] if raw_pos in pos_map else (raw_pos.replace(" ", "") if POS_PAIR_RE.fullmatch(raw_pos) else "center")

  has_matugen = bool(shutil.which("matugen"))
  scheme_short = scheme.replace("scheme-", "")

  if ext_lower in VIDEO_EXTS:
    v_hash = hashlib.md5(img_path.encode("utf-8")).hexdigest()
    v_thumb = THUMB_DIR / f"{v_hash}.jpg"
    thumb_ok = make_static_thumb(img_path, v_thumb)
    if in_gnome and not thumb_ok:
      log_err("could not extract a static frame from video (install ffmpeg or imagemagick)")
      return False

    update_wallpaper_symlinks(img_path)
    update_settings({"currentWallpaper": img_path, "currentColor": "", "matugenMode": mode, "matugenScheme": scheme})
    write_saved_wp(current_wp=img_path, mode=mode, scheme=scheme)

    if in_gnome:
      _gnome_apply_picture(str(v_thumb), mode=mode, resize=resize)
      if has_matugen:
        try:
          m_res = subprocess.run(
              ["matugen", "image", str(v_thumb), "-m", mode, "-t", scheme, "--source-color-index", "0"],
              stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, timeout=20,
          )
          if m_res.returncode != 0 and _last_stderr_line(m_res.stderr):
            log_warn(f"matugen warning: {_last_stderr_line(m_res.stderr)}")
        except Exception as e:
          log_warn(f"matugen failed: {e}")
      log_ok("gnome static frame & palette synced from video:", f"{Path(img_path).name} ({mode} • {scheme_short})")
      return True

    if thumb_ok and has_matugen:
      try:
        m_res = subprocess.run(
            ["matugen", "image", str(v_thumb), "-m", mode, "-t", scheme, "--source-color-index", "0"],
            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, timeout=20,
        )
        if m_res.returncode != 0 and _last_stderr_line(m_res.stderr):
          log_warn(f"matugen warning: {_last_stderr_line(m_res.stderr)}")
      except Exception as e:
        log_warn(f"matugen failed: {e}")

    for cmd in (["awww", "kill"], ["pkill", "-x", "awww-daemon"]):
      if shutil.which(cmd[0]):
        try:
          subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=2)
        except Exception:
          pass
    kill_mpvpaper()

    audio_flag = "volume=70" if opts["mpv_audio"].lower() in ("true", "1", "yes") else "no-audio"
    mpv_out = "*" if opts["target_mon"] in {"all", "*", ""} else opts["target_mon"]
    mpv_opts = f"loop-file=inf loop-playlist=inf panscan={panscan} {audio_flag} hwdec=auto-safe keep-open=yes"
    try:
      mpv_proc = subprocess.Popen(
          ["mpvpaper", "-f", "-o", mpv_opts, "--", mpv_out, img_path],
          start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True,
      )
      time.sleep(0.15)
      if mpv_proc.poll() is not None:
        _, mpv_err = mpv_proc.communicate(timeout=1)
        detail = _last_stderr_line(mpv_err)
        log_err(f"mpvpaper exited immediately ({mpv_proc.returncode}){': ' + detail if detail else ''}")
        return False
      log_ok("live video wallpaper applied:", f"{Path(img_path).name} ({mode} • {scheme_short})")
      _sync_sddm_greeter()
      return True
    except Exception as e:
      log_err(f"failed to spawn mpvpaper: {e}")
      return False

  _, static_ok = update_wallpaper_symlinks(img_path)
  update_settings({"currentWallpaper": img_path, "currentColor": "", "matugenMode": mode, "matugenScheme": scheme})
  write_saved_wp(current_wp=img_path, mode=mode, scheme=scheme)

  if not in_gnome:
    kill_mpvpaper()

  if ext_lower in RASTERIZE_FOR_STATIC_EXTS and not static_ok:
    matugen_target = img_path
  else:
    matugen_target = (
        str(CURR_WALL_STATIC.resolve())
        if CURR_WALL_STATIC.is_symlink() and _is_nonempty_file(CURR_WALL_STATIC)
        else img_path
    )
  matugen_cmd = ["matugen", "image", matugen_target, "-m", mode, "-t", scheme, "--source-color-index", "0"]

  if in_gnome:
    if ext_lower in RASTERIZE_FOR_STATIC_EXTS and not static_ok:
      log_err(f"cannot apply {ext_lower} wallpaper in GNOME without rasterized static preview (install ffmpeg/rsvg-convert/magick)")
      return False
    # enforce dconf/gsettings directly and also run matugen so shell/ptyxis hooks fire
    _gnome_apply_picture(matugen_target, mode=mode, resize=resize)
    if has_matugen:
      try:
        m_res = subprocess.run(matugen_cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, timeout=20)
        if m_res.returncode != 0:
          detail = _last_stderr_line(m_res.stderr)
          log_warn(f"matugen exited {m_res.returncode}{': ' + detail if detail else ''}")
      except Exception as e:
        log_err(f"failed to execute matugen: {e}")
        return False
    log_ok("gnome wallpaper & palette synced:", f"{Path(img_path).name} ({mode} • {scheme_short})")
    _sync_sddm_greeter()
    return True

  awww_cmd = ["awww", "img"]
  if opts["target_mon"] not in {"all", "*", ""}:
    awww_cmd.extend(["-o", opts["target_mon"]])

  if resize == "crop":
    awww_cmd.extend(["--resize", "crop", "--crop-gravity", crop_gravity])
  elif resize == "no":
    awww_cmd.extend(["--no-resize", "--fill-color", fill_color])
  elif resize == "fit":
    awww_cmd.extend(["--resize", "fit", "--fill-color", fill_color])
  else:
    awww_cmd.extend(["--resize", resize])

  awww_cmd.extend([
      "--transition-type", transition,
      "--transition-step", str(step), "--transition-duration", str(duration),
      "--transition-fps", str(fps), "--filter", filt,
  ])
  if transition not in {"none", "simple"}:
    awww_cmd.extend(["--transition-bezier", bezier])
  if transition in {"wipe", "wave"}:
    awww_cmd.extend(["--transition-angle", str(angle)])
  if transition == "wave":
    awww_cmd.extend(["--transition-wave", wave])
  if transition in {"grow", "outer"}:
    awww_cmd.extend(["--transition-pos", pos])
    if invert_y:
      awww_cmd.append("--invert-y")
  awww_cmd.extend(["--", img_path])

  # fire awww and matugen in parallel so colors morph during the wipe instead of after
  try:
    awww_proc = subprocess.Popen(awww_cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
  except Exception as e:
    log_err(f"failed to execute awww: {e}")
    return False

  matugen_proc = None
  if has_matugen:
    try:
      matugen_proc = subprocess.Popen(matugen_cmd, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
    except Exception:
      pass

  timed_out = False
  awww_err = ""
  try:
    _, awww_err = awww_proc.communicate(timeout=15)
    success = awww_proc.returncode == 0
  except subprocess.TimeoutExpired:
    timed_out = True
    awww_proc.kill()
    awww_proc.communicate()
    log_err("awww img timed out after 15s")
    success = False
  if not success and not timed_out:
    detail = _last_stderr_line(awww_err)
    log_err(f"awww img failed{': ' + detail if detail else ''}")

  if matugen_proc is not None:
    try:
      _, mat_err = matugen_proc.communicate(timeout=25)
      if matugen_proc.returncode != 0:
        detail = _last_stderr_line(mat_err)
        log_warn(f"matugen exited {matugen_proc.returncode}{': ' + detail if detail else ''}")
    except subprocess.TimeoutExpired:
      matugen_proc.kill()
      matugen_proc.communicate()
      log_warn("matugen timed out after 25s")

  if success:
    log_ok("wallpaper & palette synced:", f"{Path(img_path).name} ({mode} • {scheme_short})")
    _sync_sddm_greeter()
  return success


def random_wallpaper(args) -> bool:
  filter_cat = args[0].lower() if args and not args[0].startswith("-") else "all"
  if filter_cat in ("online", "wallhaven", "wh"):
    return random_wallhaven(args[1:])

  wps = read_saved_wp_list() or scan()
  if not wps:
    log_err("no wallpapers found in library. drop some in ~/.wallpapers first.")
    return False

  cur_wp = resolve_wallpaper_path(None, allow_fallback=False) or ""

  def _filter_paths(items: list) -> Tuple[List[str], bool]:
    fell_back = False
    if filter_cat not in {"all", ""}:
      filtered = [
          w["path"] for w in items
          if filter_cat in w["category"].lower()
          or filter_cat in w["parentCategory"].lower()
          or filter_cat in w["subCategory"].lower()
      ]
      if filtered:
        cands = filtered
      else:
        fell_back = True
        cands = [w["path"] for w in items]
    else:
      cands = [w["path"] for w in items]
    if len(cands) > 1 and cur_wp in cands:
      cands = [p for p in cands if p != cur_wp]
    return cands, fell_back

  def _sample_existing(cands: List[str]) -> Optional[str]:
    pool = list(cands)
    while pool:
      idx = random.randrange(len(pool))
      cand = pool[idx]
      if _is_nonempty_file(Path(cand)):
        return cand
      pool[idx] = pool[-1]
      pool.pop()
    return None

  candidates, fell_back = _filter_paths(wps)
  chosen = _sample_existing(candidates)
  if not chosen:
    wps = scan()
    candidates, fell_back = _filter_paths(wps)
    chosen = _sample_existing(candidates)
  if not chosen:
    log_err("no valid wallpaper files found even after rescanning")
    return False

  if fell_back:
    log_warn(f"no wallpapers matched category '{filter_cat}', rolling from full library")

  rest = args[1:] if (args and not args[0].startswith("-")) else args
  log_info("rolled random wallpaper", filter_cat)
  return set_wallpaper([chosen] + rest)


def _wallhaven_headers(api_key: str = "") -> dict:
  headers = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) quickshell/1.0"}
  if api_key:
    headers["X-API-Key"] = api_key
  return headers


def _wallhaven_page_id(url: str) -> Optional[str]:
  try:
    parsed = urllib.parse.urlsplit(url)
  except Exception:
    return None
  if parsed.scheme.lower() != "https":
    return None
  host = (parsed.hostname or "").lower()
  if host not in ("wallhaven.cc", "www.wallhaven.cc"):
    return None
  m = re.fullmatch(r"/w/([a-zA-Z0-9]+)", parsed.path)
  return m.group(1) if m else None


def _resolve_wallhaven_page_url(url: str) -> Optional[str]:
  """Turn a wallhaven.cc/w/<id> page URL into its direct image URL via the v1 API."""
  wid = _wallhaven_page_id(url)
  if not wid:
    return None

  cfg = load_settings()
  api_key = os.environ.get("WALLHAVEN_API_KEY", "").strip() or str(cfg.get("wallhavenApiKey", "")).strip()
  api_url = f"https://wallhaven.cc/api/v1/w/{wid}"
  try:
    _validate_remote_url(api_url, allow_http=False)
    opener = _build_safe_opener(allow_http=False, max_redirects=5)
    req = urllib.request.Request(api_url, headers=_wallhaven_headers(api_key))
    with opener.open(req, timeout=12) as resp:
      raw = resp.read(MAX_API_BYTES + 1)
      if len(raw) > MAX_API_BYTES:
        raise ValueError("wallhaven api response exceeded limit")
      payload = json.loads(raw.decode("utf-8", errors="ignore"))
      return (payload.get("data") or {}).get("path")
  except Exception as e:
    log_err(f"could not resolve wallhaven page {wid}: {e}")
    return None


def fetch_wallhaven_wallpaper(query: str = "", category: str = "all", sorting: str = "random") -> Optional[str]:
  cfg = load_settings()
  api_key = os.environ.get("WALLHAVEN_API_KEY", "").strip() or str(cfg.get("wallhavenApiKey", "")).strip()
  cat_code = {"all": "111", "general": "100", "anime": "010", "people": "001"}.get(category.lower(), "111")

  params = {
      "sorting": sorting, "purity": "100", "categories": cat_code,
      "ratios": cfg.get("wallhavenRatios", "16x9,16x10,21x9"),
      "atleast": cfg.get("wallhavenAtleast", "1920x1080"),
  }
  if query:
    params["q"] = query

  api_url = f"https://wallhaven.cc/api/v1/search?{urllib.parse.urlencode(params)}"
  try:
    _validate_remote_url(api_url, allow_http=False)
    opener = _build_safe_opener(allow_http=False, max_redirects=5)
    req = urllib.request.Request(api_url, headers=_wallhaven_headers(api_key))
    with opener.open(req, timeout=12) as resp:
      raw = resp.read(MAX_API_BYTES + 1)
      if len(raw) > MAX_API_BYTES:
        raise ValueError("wallhaven api response exceeded limit")
      payload = json.loads(raw.decode("utf-8", errors="ignore"))
      paths = [item["path"] for item in (payload.get("data") or []) if isinstance(item, dict) and item.get("path")]
      return random.choice(paths) if paths else None
  except urllib.error.HTTPError as e:
    if e.code == 429:
      log_err("wallhaven rate-limited us (429); give it a few seconds")
    elif e.code == 401:
      log_err("wallhaven rejected the api key (401)")
    else:
      log_err(f"wallhaven http error: {e.code}")
    return None
  except Exception as e:
    log_err(f"wallhaven api error: {e}")
    return None


def random_wallhaven(args) -> bool:
  q_parts = []
  idx = 0
  while idx < len(args) and not str(args[idx]).startswith("-"):
    q_parts.append(str(args[idx]).strip())
    idx += 1
  query = " ".join(p for p in q_parts if p)
  rest = list(args[idx:])
  log_info("fetching random wallpaper from wallhaven", query or "random")
  img_url = fetch_wallhaven_wallpaper(query=query)
  if not img_url:
    log_err(f"nothing found on wallhaven for '{query or 'random'}'")
    return False

  dest = WALLPAPERS_DIR / "wallhaven" / extract_filename(img_url, is_live=False)
  cached = _find_cached_download(dest)
  if cached:
    return set_wallpaper([str(cached)] + rest)

  saved = stream_download(img_url, dest)
  if saved:
    scan()
    if in_gnome_session():
      sync_gnome_backgrounds(quiet=True)
    return set_wallpaper([str(saved)] + rest)
  return False


def set_color(args) -> bool:
  with state_lock():
    return _set_color_locked(args)


def _set_color_locked(args) -> bool:
  cfg = load_settings()
  raw_input = args[0] if len(args) > 0 and args[0] else "#787756"
  raw_hex = _normalize_hex_color(raw_input)
  if not raw_hex:
    log_err(f"invalid hex color '{raw_input}' (expected #rrggbb or #rgb)")
    return False

  hex_color = f"#{raw_hex}"
  mode = _normalize_mode(args[1] if len(args) > 1 else "", str(cfg.get("matugenMode", "dark")))
  scheme = _normalize_scheme(args[2] if len(args) > 2 else "", str(cfg.get("matugenScheme", "scheme-tonal-spot")))

  if in_gnome_session():
    _gnome_apply_solid_color(hex_color, mode=mode)
  else:
    kill_mpvpaper()
    if ensure_awww_daemon():
      try:
        subprocess.run(["awww", "clear", raw_hex], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
      except Exception:
        pass

  if shutil.which("matugen"):
    try:
      subprocess.run(
          ["matugen", "color", "hex", hex_color, "-m", mode, "-t", scheme],
          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15,
      )
    except Exception:
      pass

  update_settings({"matugenMode": mode, "matugenScheme": scheme, "currentColor": hex_color})
  write_saved_wp(mode=mode, scheme=scheme)
  swatch = _ansi_swatch(hex_color)
  log_ok("applied solid color palette:", f"{swatch} {hex_color} ({mode} • {scheme.replace('scheme-', '')})")
  _sync_sddm_greeter()
  return True


def reapply(args, mode_override: str = "", scheme_override: str = "") -> bool:
  log_info("re-applying current wallpaper & matugen palette...")
  cfg = load_settings()
  mode_val = mode_override
  scheme_val = scheme_override
  extra_flags = []
  i = 0
  while i < len(args):
    a = str(args[i])
    if a in ("--mode", "-m") and i + 1 < len(args):
      mode_val = str(args[i + 1])
      i += 2
      continue
    if a == "--scheme" and i + 1 < len(args):
      scheme_val = str(args[i + 1])
      i += 2
      continue
    if not a.startswith("-"):
      if not mode_val:
        mode_val = a
      elif not scheme_val:
        scheme_val = a
      else:
        extra_flags.append(a)
      i += 1
      continue
    extra_flags.append(a)
    # Forward `--flag value` pairs cleanly without eating `value` as positional mode/scheme
    if "=" not in a and i + 1 < len(args) and not str(args[i + 1]).startswith("-"):
      # Only known bool flags take no value
      if a not in ("--audio", "--no-audio", "--no-resize", "--invert-y", "--no-invert-y"):
        extra_flags.append(str(args[i + 1]))
        i += 2
        continue
    i += 1
  mode = _normalize_mode(mode_val, str(cfg.get("matugenMode", "dark")))
  scheme = _normalize_scheme(scheme_val, str(cfg.get("matugenScheme", "scheme-tonal-spot")))

  # force gtk-themes-reload.zsh to pulse running apps even if palette bytes match
  gtk_stamp = Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local/state")) / "quickshell/.gtk-matugen-sha256"
  gtk_stamp.unlink(missing_ok=True)

  cur_color = str(cfg.get("currentColor", "")).strip()
  if cur_color and _normalize_hex_color(cur_color):
    with state_lock():
      return set_color([cur_color, mode, scheme])

  cur_wp = resolve_wallpaper_path(None, allow_fallback=True)
  if cur_wp and _is_nonempty_file(Path(cur_wp)):
    return set_wallpaper([cur_wp, "--mode", mode, "--scheme", scheme] + extra_flags)

  log_warn("no active or fallback wallpaper found, falling back to solid color")
  return set_color(["#787756", mode, scheme])


def set_mode(args) -> bool:
  cfg = load_settings()
  cur_mode = str(cfg.get("matugenMode", "dark"))
  target_mode = args[0].strip().lower() if args and not args[0].startswith("-") else "toggle"
  extra = args[1:] if args and not args[0].startswith("-") else args

  if target_mode in ("toggle", "t"):
    target_mode = "light" if cur_mode == "dark" else "dark"
  elif target_mode not in ("dark", "light"):
    log_err(f"invalid mode '{target_mode}'. use 'dark', 'light', or 'toggle'.")
    return False

  update_settings({"matugenMode": target_mode})
  log_info("switched theme mode to", target_mode)
  return reapply(extra, mode_override=target_mode, scheme_override=str(cfg.get("matugenScheme", "scheme-tonal-spot")))


def set_scheme(args) -> bool:
  cfg = load_settings()
  cur_scheme = str(cfg.get("matugenScheme", "scheme-tonal-spot"))
  if not args or args[0].startswith("-"):
    if shutil.which("fzf"):
      lines = [f"{'●' if s == cur_scheme else ' '} {s.replace('scheme-', '')}" for s in SCHEMES]
      chosen = fzf_prompt(lines, ["--header=( ✧ω✧ ) select matugen color scheme", "--reverse", "--height=45%"])
      if not chosen:
        return False
      scheme = f"scheme-{chosen.lstrip('● ').strip()}"
      extra = args
    else:
      log_err(f"usage: wp scheme <{' | '.join(s.replace('scheme-', '') for s in SCHEMES)}>")
      return False
  else:
    raw = args[0].strip().lower()
    scheme = raw if raw.startswith("scheme-") else f"scheme-{raw}"
    if scheme not in SCHEMES:
      log_err(f"unknown scheme '{args[0]}'. options: {', '.join(s.replace('scheme-', '') for s in SCHEMES)}")
      return False
    extra = args[1:]

  update_settings({"matugenScheme": scheme})
  log_info("switched color scheme to", scheme)
  return reapply(extra, mode_override=str(cfg.get("matugenMode", "dark")), scheme_override=scheme)


def download(args) -> bool:
  if not args:
    log_err("usage: wp download [--allow-http] [--local] <url>")
    return False
  allow_http = False
  allow_local = False
  clean_args = []
  after_ddash = False
  for a in args:
    if not after_ddash and a == "--":
      after_ddash = True
      continue
    if not after_ddash and a == "--allow-http":
      allow_http = True
      continue
    if not after_ddash and a == "--local":
      allow_local = True
      continue
    clean_args.append(a)
  if not clean_args:
    log_err("usage: wp download [--allow-http] [--local] <url>")
    return False
  raw_url, rest = clean_args[0].strip(), clean_args[1:]

  if raw_url.startswith(("/", "~", "file://")):
    if not allow_local:
      log_err("refusing local path in wp download (pass --local explicitly to apply a local file)")
      return False
    local_path = _normalize_local_path(raw_url)
    if _is_nonempty_file(local_path):
      res = set_wallpaper([str(local_path)] + rest)
      scan()
      return res
    log_err(f"local file not found: {local_path}")
    return False

  allowed_prefixes = ("https://", "http://") if allow_http else ("https://",)
  if not raw_url.startswith(allowed_prefixes):
    log_err(f"unsupported url scheme (https required unless --allow-http): {raw_url}")
    return False

  if _wallhaven_page_id(raw_url):
    log_info("resolving wallhaven page url...", raw_url)
    resolved_url = _resolve_wallhaven_page_url(raw_url)
    if not resolved_url:
      return False
    raw_url = resolved_url

  is_live = is_live_url(raw_url)
  dest = WALLPAPERS_DIR / ("live" if is_live else "wallhaven") / extract_filename(raw_url, is_live)
  cached = _find_cached_download(dest)
  if cached:
    return set_wallpaper([str(cached)] + rest)

  log_info("downloading wallpaper...", raw_url)
  saved = stream_download(raw_url, dest, allow_http=allow_http)
  if saved:
    scan()
    if in_gnome_session():
      sync_gnome_backgrounds(quiet=True)
    return set_wallpaper([str(saved)] + rest)
  return False


def batch_download(args) -> bool:
  allow_http = "--allow-http" in args
  allowed_prefixes = ("https://", "http://") if allow_http else ("https://",)
  seen, urls = set(), []
  for u in args:
    if u == "--allow-http":
      continue
    u = (u or "").strip()
    if u.startswith(allowed_prefixes) and u not in seen:
      seen.add(u)
      urls.append(u)
  if not urls:
    log_err("usage: wp batch-download [--allow-http] <https-url1> [url2 ...]")
    return False

  def _dl(url: str) -> str:
    if _wallhaven_page_id(url):
      url = _resolve_wallhaven_page_url(url) or ""
      if not url:
        return "failed"
    live = is_live_url(url)
    dest = WALLPAPERS_DIR / ("live" if live else "wallhaven") / extract_filename(url, live)
    if _find_cached_download(dest):
      return "skipped"
    return "ok" if stream_download(url, dest, allow_http=allow_http) else "failed"

  from concurrent.futures import ThreadPoolExecutor

  log_info("batch downloading wallpapers", f"{len(urls)} queued")
  with ThreadPoolExecutor(max_workers=min(4, len(urls))) as pool:
    results = list(pool.map(_dl, urls))
  ok_n, skip_n, fail_n = results.count("ok"), results.count("skipped"), results.count("failed")
  if ok_n > 0:
    scan()
    if in_gnome_session():
      sync_gnome_backgrounds(quiet=True)
  log_ok("batch download finished:", f"{ok_n} downloaded • {skip_n} cached • {fail_n} failed")
  return (ok_n + skip_n) > 0


def _active_preview_path(cfg: dict) -> str:
  if CURR_WALL_STATIC.exists():
    try:
      p = str(CURR_WALL_STATIC.resolve())
      if _is_nonempty_file(Path(p)):
        return p
    except Exception:
      pass
  cur = resolve_wallpaper_path(cfg.get("currentWallpaper", ""), allow_fallback=True)
  if cur and _is_nonempty_file(Path(cur)):
    if Path(cur).suffix.lower() in RASTERIZE_FOR_STATIC_EXTS:
      v_thumb = THUMB_DIR / f"{hashlib.md5(cur.encode('utf-8')).hexdigest()}.jpg"
      return str(v_thumb) if _is_nonempty_file(v_thumb) else ""
    return cur
  return ""


def _in_kitty() -> bool:
  try:
    from _cli_ui import in_kitty
    return in_kitty()
  except Exception:
    return bool(os.environ.get("KITTY_WINDOW_ID")) and bool(shutil.which("kitten"))


def _render_terminal_image(img_path: str, max_w: int = 420, max_h: int = 210) -> bool:
  try:
    from _cli_ui import in_kitty, render_kitty_image
    if in_kitty():
      return render_kitty_image(img_path, max_w=max_w, max_h=max_h, align="left")
  except Exception:
    pass
  if os.environ.get("KITTY_WINDOW_ID") and shutil.which("kitten"):
    try:
      return subprocess.run(["kitten", "icat", "--align=left", "--transfer-mode=memory", "--", img_path], timeout=5).returncode == 0
    except Exception:
      pass
  # nice fallback for ptyxis / ghostty / foot on GNOME or Hyprland
  if shutil.which("chafa") and sys.stdout.isatty():
    try:
      return subprocess.run(["chafa", "--size=48x18", "--animate=off", "--", img_path], timeout=5).returncode == 0
    except Exception:
      pass
  return False


def preview_wallpaper(args) -> bool:
  cfg = load_settings()
  raw_target = args[0] if args else _active_preview_path(cfg)
  if not raw_target:
    log_warn("no previewable image found")
    return False
  try:
    resolved = _normalize_local_path(raw_target).resolve(strict=True)
  except OSError:
    log_warn("no previewable image found")
    return False
  target = str(resolved)
  if not _is_nonempty_file(resolved):
    log_warn("no previewable image found")
    return False
  if resolved.suffix.lower() in RASTERIZE_FOR_STATIC_EXTS:
    v_thumb = THUMB_DIR / f"{hashlib.md5(target.encode('utf-8')).hexdigest()}.jpg"
    if not _thumb_is_fresh(target, v_thumb):
      make_static_thumb(target, v_thumb)
    target = str(v_thumb)
  if _render_terminal_image(target, max_w=640, max_h=340):
    return True
  print(target)
  return True


def _ansi_swatch(hex_color: str) -> str:
  if not USE_COLOR:
    return ""
  clean = _normalize_hex_color(hex_color)
  if not clean:
    return ""
  r, g, b = int(clean[0:2], 16), int(clean[2:4], 16), int(clean[4:6], 16)
  return f"\033[48;2;{r};{g};{b}m  \033[0m"


def _read_palette_swatches() -> str:
  if not USE_COLOR:
    return ""
  palette_css = XDG_CONFIG_HOME / "quickshell" / "palette.css"
  if not palette_css.is_file():
    return ""
  try:
    text = palette_css.read_text(encoding="utf-8")
    swatches = []
    for k in ("--background", "--surface", "--primary", "--secondary", "--tertiary", "--error"):
      m = re.search(rf"{re.escape(k)}\s*:\s*(#[0-9a-fA-F]{{6}})\b", text)
      if m:
        swatches.append(_ansi_swatch(m.group(1)))
    return " ".join(s for s in swatches if s)
  except Exception:
    return ""


def _human_size(num_bytes: int) -> str:
  val = float(num_bytes)
  for unit in ("B", "KB", "MB", "GB"):
    if val < 1024.0 or unit == "GB":
      return f"{val:.1f}{unit}" if unit != "B" else f"{int(val)}B"
    val /= 1024.0
  return f"{int(num_bytes)}B"


def _describe_file(path_str: str) -> str:
  p = Path(path_str)
  if not _is_nonempty_file(p):
    return ""
  parts = [p.suffix.lstrip(".").lower() or "file"]
  try:
    parts.append(_human_size(p.stat().st_size))
  except OSError:
    pass
  return " • ".join(parts)


def print_status(show_img: bool = True) -> bool:
  cfg = load_settings()
  wps = read_saved_wp_list()
  cur_color = str(cfg.get("currentColor", "")).strip()
  is_solid = bool(cur_color and _normalize_hex_color(cur_color))
  cur = resolve_wallpaper_path(cfg.get("currentWallpaper", ""), allow_fallback=True) or "none"
  mode = str(cfg.get("matugenMode", "dark")).lower()
  scheme = str(cfg.get("matugenScheme", "scheme-tonal-spot")).replace("scheme-", "").lower()
  trans = str(cfg.get("awwwTransitionType", "wipe")).lower()
  in_gnome = in_gnome_session()
  file_meta = _describe_file(cur) if (cur != "none" and not is_solid) else ""
  meta_tag = f" {C_MUTED}({file_meta}){C_RESET}" if file_meta else ""
  live_count = sum(1 for w in wps if w.get("isLive"))
  swatches = _read_palette_swatches()

  sw = _ansi_swatch(cur_color) if is_solid else ""
  cur_display = (
      f"{sw + ' ' if sw else ''}{C_CYAN}{cur_color}{C_RESET} {C_MUTED}(solid color){C_RESET}"
      if is_solid
      else f"{C_CYAN}{cur}{C_RESET}{meta_tag}"
  )
  live_note = f" ({live_count} live)" if live_count else ""
  rows: List[Tuple[str, str]] = [
      ("current", cur_display),
      ("theme", f"{C_GREEN}{mode}{C_RESET} {C_MUTED}·{C_RESET} {C_GREEN}{scheme}{C_RESET}"),
  ]
  if swatches:
    rows.append(("palette", swatches))
  if in_gnome:
    shell_theme = _read_dconf_str("/org/gnome/shell/extensions/user-theme/name") or "default"
    gnome_scheme = _read_dconf_str("/org/gnome/desktop/interface/color-scheme") or "default"
    accent = _read_dconf_str("/org/gnome/desktop/interface/accent-color") or "default"
    uuid = _read_dconf_str("/org/gnome/Ptyxis/default-profile-uuid")
    ptyxis_pal = _read_dconf_str(f"/org/gnome/Ptyxis/Profiles/{uuid}/palette") if uuid else "default"
    rows.append(("backend", f"gnome {C_MUTED}({gnome_scheme} · accent={accent}){C_RESET}"))
    rows.append(("themes", f"shell={shell_theme} {C_MUTED}·{C_RESET} ptyxis={ptyxis_pal}"))
  else:
    if _mpvpaper_running():
      backend_str = f"{C_GREEN}● mpvpaper{C_RESET} {C_MUTED}(live video){C_RESET}"
    elif _awww_running():
      backend_str = f"{C_GREEN}● awww-daemon{C_RESET} {C_MUTED}(transition={trans}, resize={cfg.get('awwwResize', 'crop')}){C_RESET}"
    else:
      backend_str = f"{C_YELLOW}○ awww-daemon idle{C_RESET} {C_MUTED}(transition={trans}){C_RESET}"
    rows.append(("backend", backend_str))
  rows.append(("library", f"{len(wps)} wallpapers indexed{C_MUTED}{live_note}{C_RESET}"))

  try:
    from _cli_ui import get_style, render_box, render_kv_tree, term_size
    st_ui = get_style(USE_COLOR)
    box_lines = render_kv_tree(rows, key_width=10, style=st_ui)
    cols, _ = term_size()
    title = f"{st_ui.magenta}{st_ui.bold}󰄛 wp · wallpaper & matugen status{st_ui.reset}"
    print("\n".join(render_box(box_lines, width=min(cols, 96), title=title, style=st_ui, border_color=st_ui.magenta)))
  except Exception:
    print(f"{C_MAGENTA}( ⌐■_■ ) {C_BOLD}wallpaper & matugen status{C_RESET}")
    for k, v in rows:
      print(f"  {C_DIM}{k + ':':<11}{C_RESET} {v}")
  if show_img and not is_solid and sys.stdout.isatty():
    p_img = _active_preview_path(cfg)
    if p_img and (_in_kitty() or shutil.which("chafa")):
      print("")
      _render_terminal_image(p_img, max_w=420, max_h=210)
  return True


def fzf_prompt(lines: List[str], fzf_args: List[str]) -> Optional[str]:
  if not shutil.which("fzf"):
    log_warn("fzf not installed. install fzf for interactive pickers.")
    return None
  styled_defaults = [
      f"--color={FZF_COLORS}", "--border=rounded", "--prompt=❯ ",
      "--pointer=▶", "--marker=✓", "--info=inline-right",
  ]
  try:
    proc = subprocess.run(["fzf"] + styled_defaults + fzf_args, input="\n".join(lines), text=True, capture_output=True)
    if proc.returncode == 0:
      return proc.stdout.strip()
  except Exception:
    pass
  return None


def _fzf_preview_cmd(fallback_field: str = "{4}") -> str:
  fb = fallback_field if re.fullmatch(r"\{\d+\}", fallback_field) else "{4}"
  return (
      f'img={{4}}; fb={fb}; '
      'if [ -n "${KITTY_WINDOW_ID:-}" ] && command -v kitten >/dev/null 2>&1 && [ -f "$img" ]; then '
      '  kitten icat --clear --transfer-mode=memory --unicode-placeholder --stdin=no '
      '    --place="${FZF_PREVIEW_COLUMNS}x${FZF_PREVIEW_LINES}@0x0" -- "$img"; '
      'elif command -v chafa >/dev/null 2>&1 && [ -f "$img" ]; then '
      '  chafa --size="${FZF_PREVIEW_COLUMNS}x${FZF_PREVIEW_LINES}" --animate=off -- "$img"; '
      'elif command -v viu >/dev/null 2>&1 && [ -f "$img" ]; then '
      '  viu -w "${FZF_PREVIEW_COLUMNS}" -- "$img"; '
      'else file -b -- "$fb"; fi'
  )


def interactive_picker():
  if not shutil.which("fzf"):
    print_help()
    return

  cur_cfg = load_settings()
  cur_m = str(cur_cfg.get("matugenMode", "dark")).lower()
  cur_s = str(cur_cfg.get("matugenScheme", "scheme-tonal-spot")).replace("scheme-", "").lower()
  wps = read_saved_wp_list() or scan()
  live_n = sum(1 for w in wps if w.get("isLive"))

  options = [
      f"roll       • random local wallpaper ({len(wps)} indexed)",
      "wallhaven  • roll random online wallpaper",
      "library    • browse & filter local wallpapers",
      f"live       • browse video & gif wallpapers ({live_n} found)",
      "color      • apply solid hex color theme",
      f"mode       • toggle dark / light (active: {cur_m})",
      f"scheme     • switch matugen algorithm (active: {cur_s})",
      "reload     • re-apply current wallpaper & palette",
      "scan       • rescan folders & rebuild saved_wp",
      "status     • inspect current state & paths",
  ]
  if in_gnome_session() and (Path.home() / ".local" / "bin" / "sync-gnome-wallpapers").exists():
    options.append("gnome-sync • refresh gnome background picker xml")

  choice = fzf_prompt(options, ["--header=( ✧_✧ ) wp hub • pick an action", "--reverse", "--height=50%"])
  if not choice:
    return
  action = choice.split("•")[0].strip()

  if action == "roll":
    random_wallpaper(["all"])
  elif action == "wallhaven":
    try:
      q = input(f"{C_CYAN}search query (enter for random): {C_RESET}").strip()
    except (EOFError, KeyboardInterrupt):
      return
    random_wallhaven([q] if q else [])
  elif action == "color":
    try:
      hx = input(f"{C_CYAN}hex color (e.g. #1e1e2e): {C_RESET}").strip()
    except (EOFError, KeyboardInterrupt):
      return
    if hx:
      set_color([hx])
  elif action == "library":
    lines = []
    for w in wps:
      badge = "vid" if w.get("isVideo") else ("gif" if w.get("isGif") else "img")
      cat = f"[{w['category'].lower()}]"
      safe_path = w["path"].replace("\t", " ")
      safe_thumb = (w.get("thumb") or w["path"]).replace("\t", " ")
      lines.append(f"{safe_path}\t{badge:<3} {cat:<16}\t{w['name'].lower()}\t{safe_thumb}")
    res = fzf_prompt(lines, [
        "--with-nth=2,3", "--delimiter=\t", "--header=( ✧_✧ ) select wallpaper",
        "--preview", _fzf_preview_cmd("{4}"), "--preview-window=right:55%",
        "--reverse", "--height=70%",
    ])
    if res:
      set_wallpaper([res.split("\t")[0]])
  elif action == "live":
    live = [w for w in wps if w.get("isLive")]
    if not live:
      log_warn("no live video or gif wallpapers found in ~/.wallpapers")
      return
    lines = [
        f"{w['path'].replace(chr(9), ' ')}\t[{w.get('ext', '').lower():<4}]\t{w.get('name', '').lower()}\t{(w.get('thumb') or w['path']).replace(chr(9), ' ')}"
        for w in live
    ]
    res = fzf_prompt(lines, [
        "--with-nth=2,3", "--delimiter=\t", "--header=( ▸‿▸ ) select live wallpaper",
        "--preview", _fzf_preview_cmd("{1}"), "--preview-window=right:55%",
        "--reverse", "--height=65%",
    ])
    if res:
      set_wallpaper([res.split("\t")[0]])
  elif action == "mode":
    set_mode(["toggle"])
  elif action == "scheme":
    set_scheme([])
  elif action == "reload":
    reapply([])
  elif action == "scan":
    found = scan()
    log_ok("rescanned library & updated saved_wp:", f"{len(found)} wallpapers")
  elif action == "status":
    print_status()
  elif action == "gnome-sync":
    sync_gnome_backgrounds()


def print_help():
  try:
    from _cli_ui import get_style, render_help_box
    st_ui = get_style(USE_COLOR)
    sections = [
        ("core", [
            ("wp", "open interactive fzf picker"),
            ("wp set <file> [options...]", "apply image, gif, or video wallpaper"),
            ("wp random [cat|online]", "roll random wallpaper (e.g. wp random anime)"),
            ("wp reload", "re-apply current wallpaper & matugen palette"),
            ("wp status [--no-img]", "show active wallpaper, palette swatches & backend"),
            ("wp preview [file]", "preview wallpaper inline in kitty / chafa"),
            ("wp get", "print current wallpaper path"),
        ]),
        ("theming", [
            ("wp mode [dark|light|toggle]", "switch or toggle dark / light mode"),
            ("wp toggle | dark | light", "quick dark / light shortcuts"),
            ("wp scheme [name]", "switch matugen palette algorithm"),
            ("wp color <#hex>", "apply solid color wallpaper & palette"),
        ]),
        ("library & online", [
            ("wp wh [query]", "roll random online wallpaper from wallhaven"),
            ("wp download <url>", "download image/video/wallhaven link and apply"),
            ("wp batch-download <urls...>", "download multiple wallpapers in parallel"),
            ("wp scan | gnome-sync", "rescan library or sync gnome settings picker"),
        ]),
        ("playback & daemons (hyprland)", [
            ("wp pause | unpause | awww-toggle", "pause/resume gif playback in awww"),
            ("wp clear-cache | stop", "clear awww cache or stop mpvpaper live video"),
        ]),
    ]
    print("\n".join(render_help_box("wp", "wallpaper & matugen control hub (hyprland + gnome)", sections, icon="󰄛", max_width=92, border_color=st_ui.magenta, style=st_ui)))
    return
  except Exception:
    pass
  print(f"""{C_MAGENTA}( ✧_✧ ) {C_BOLD}wp{C_RESET} {C_MUTED}• wallpaper & matugen control hub (hyprland + gnome){C_RESET}

{C_BOLD}core:{C_RESET}
  {C_CYAN}wp{C_RESET}                           open interactive fzf picker
  {C_CYAN}wp set{C_RESET} <file> [options...]   apply image, gif, or video wallpaper
  {C_CYAN}wp random{C_RESET} [cat|online]       roll random wallpaper (e.g. wp random anime)
  {C_CYAN}wp reload{C_RESET}                    re-apply current wallpaper & matugen palette
  {C_CYAN}wp status{C_RESET} [--no-img]         show active wallpaper, palette swatches & backend
  {C_CYAN}wp preview{C_RESET} [file]            preview wallpaper inline in kitty / chafa
  {C_CYAN}wp get{C_RESET}                       print current wallpaper path""")


def _gnome_guard_awww(cmd_name: str) -> bool:
  if in_gnome_session():
    log_warn(f"'{cmd_name}' controls awww/hyprland only (gnome uses static wallpaper frames)")
    return True
  return False


def _run_awww_control(cmd_name: str, subcmd: str, ok_msg: str, need_daemon: bool = True) -> bool:
  if _gnome_guard_awww(cmd_name):
    return False
  if need_daemon and not ensure_awww_daemon():
    return False
  if not shutil.which("awww"):
    log_err("awww not found in PATH")
    return False
  try:
    res = subprocess.run(["awww", subcmd], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, timeout=5)
    if res.returncode == 0:
      log_ok(ok_msg)
      return True
    detail = _last_stderr_line(res.stderr)
    log_err(f"awww {subcmd} failed{': ' + detail if detail else ''}")
    return False
  except Exception as e:
    log_err(f"awww {subcmd} failed: {e}")
    return False


def main():
  if len(sys.argv) < 2:
    interactive_picker()
    sys.exit(0)

  arg = sys.argv[1].lower()
  if arg in ("-h", "--help", "help"):
    print_help()
    sys.exit(0)

  _ensure_state_dirs()
  if arg in ("get", "current", "status", "info", "preview", "img", "reload", "refresh", "reapply", "gnome-sync"):
    ensure_symlinks_valid()
  args = sys.argv[2:]

  dispatch = {
      "scan": lambda: (lambda res: (log_ok("wallpaper library indexed:", f"{len(res)} items"), True)[1])(scan()),
      "gnome-sync": lambda: sync_gnome_backgrounds(),
      "preview": lambda: preview_wallpaper(args),
      "img": lambda: preview_wallpaper(args),
      "status": lambda: print_status(show_img="--no-img" not in args),
      "info": lambda: print_status(show_img="--no-img" not in args),
      "set": lambda: set_wallpaper(args),
      "mode": lambda: set_mode(args),
      "scheme": lambda: set_scheme(args),
      "toggle": lambda: set_mode(["toggle"] + args),
      "dark": lambda: set_mode(["dark"] + args),
      "light": lambda: set_mode(["light"] + args),
      "pick": lambda: (interactive_picker(), True)[1],
      "rand": lambda: random_wallpaper(args),
      "random": lambda: random_wallpaper(args),
      "roll": lambda: random_wallpaper(args),
      "wallhaven": lambda: random_wallhaven(args),
      "wh": lambda: random_wallhaven(args),
      "online": lambda: random_wallhaven(args),
      "reload": lambda: reapply(args),
      "refresh": lambda: reapply(args),
      "reapply": lambda: reapply(args),
      "color": lambda: set_color(args),
      "download": lambda: download(args),
      "batch-download": lambda: batch_download(args),
      "pause": lambda: _run_awww_control("pause", "pause", "paused awww animation"),
      "unpause": lambda: _run_awww_control("unpause", "unpause", "resumed awww animation"),
      "awww-toggle": lambda: _run_awww_control("awww-toggle", "toggle", "toggled awww playback"),
      "clear-cache": lambda: _run_awww_control("clear-cache", "clear-cache", "cleared awww cache", need_daemon=False),
      "stop": stop_live_wallpapers,
      "kill": stop_live_wallpapers,
      "get": lambda: (print(resolve_wallpaper_path(None, allow_fallback=True) or "none"), True)[1],
      "current": lambda: (print(resolve_wallpaper_path(None, allow_fallback=True) or "none"), True)[1],
  }

  if arg in dispatch:
    sys.exit(0 if dispatch[arg]() else 1)

  direct = _normalize_local_path(sys.argv[1])
  if _is_nonempty_file(direct):
    sys.exit(0 if set_wallpaper(sys.argv[1:]) else 1)
  elif direct.is_dir():
    log_err(f"'{direct}' is a directory, not a wallpaper file")
    sys.exit(1)
  else:
    log_err(f"unknown command '{arg}'. run 'wp --help' for usage.")
    sys.exit(1)


if __name__ == "__main__":
  main()
