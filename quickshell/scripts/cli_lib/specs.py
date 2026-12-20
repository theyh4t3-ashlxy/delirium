from __future__ import annotations

from typing import Dict, List, Optional, Tuple

from _cli_ui import in_flatpak


class ActionSpec:
    __slots__ = (
        "id", "category", "icon", "label", "desc",
        "aliases", "bs_ipc", "qs_ipc", "cli_hint", "in_menu", "kind",
    )

    def __init__(
        self,
        id: str,
        category: str,
        icon: str,
        label: str,
        desc: str,
        aliases: Tuple[str, ...] = (),
        bs_ipc: Optional[Tuple[str, str]] = None,
        qs_ipc: Optional[Tuple[str, str]] = None,
        cli_hint: str = "",
        in_menu: bool = True,
        kind: str = "ipc",
    ):
        self.id = id
        self.category = category
        self.icon = icon
        self.label = label
        self.desc = desc
        self.aliases = aliases
        self.bs_ipc = bs_ipc
        self.qs_ipc = qs_ipc
        self.cli_hint = cli_hint
        self.in_menu = in_menu
        self.kind = kind


ACTIONS: List[ActionSpec] = [
    ActionSpec("switch", "shell", "󰑐", "switch shell", "toggle between quickshell and brain_shell",
               ("shell", "toggle", "t"), cli_hint="cli shell toggle", kind="lifecycle"),
    ActionSpec("reload", "shell", "󰁕", "reload active shell", "gracefully restart current shell and verify load",
               ("restart", "r"), cli_hint="cli reload", kind="lifecycle"),
    ActionSpec("kill", "shell", "󰅚", "kill running shells", "terminate lingering shell daemons & sweep dead pids",
               ("stop", "k"), cli_hint="cli kill", kind="lifecycle"),
    ActionSpec("status", "system", "󰋼", "shell status", "inspect active shell, pids, ram, uptime, and profile",
               ("info", "current"), cli_hint="cli status", kind="modal"),
    ActionSpec("doctor", "system", "󰚰", "run diagnostics", "health check for shell, ipc, hyprland, pipewire, and theme",
               ("health", "check"), cli_hint="cli doctor [--fix]", kind="modal"),
    ActionSpec("flatpak", "system", "󰏖", "flatpak & sandbox", "inspect flatpak sandbox state, gtk sync & installed apps",
               ("fp",), cli_hint="cli flatpak [--json]", kind="modal"),
    ActionSpec("theme", "system", "󰏘", "inspect theme & palette", "view wallpaper, matugen tokens, and ansi 0..15 blocks",
               ("palette", "colors"), cli_hint="cli theme", kind="modal"),
    ActionSpec("logs", "system", "󰍉", "runtime shell logs", "inspect or live-follow active quickshell runtime log",
               ("log",), cli_hint="cli logs [n|-f|-e]", kind="modal"),

    ActionSpec("launcher", "desktop", "󰍜", "app launcher", "toggle application launcher",
               ("d",), ("dashboard-launcher", "toggle"), ("launcher", "toggle"), "cli launcher"),
    ActionSpec("dashboard", "desktop", "󰕮", "dashboard / quicksettings", "toggle main control center",
               ("dash", "quicksettings", "home"), ("dashboard-home", "toggle"), ("quicksettings", "toggle"), "cli dashboard"),
    ActionSpec("notifs", "desktop", "󰂚", "notification center", "toggle notification history panel",
               ("notifications", "n"), ("notification-toggle", "toggle"), ("notifs", "toggle"), "cli notifs"),
    ActionSpec("dnd", "desktop", "󰂛", "do not disturb / focus", "toggle focus / dnd mode",
               ("focus",), ("focus-toggle", "toggle"), ("notifs", "dnd"), "cli dnd"),
    ActionSpec("clipboard", "desktop", "󰅇", "clipboard history", "open clipboard manager popup",
               ("clip", "v"), ("clipboard-toggle", "toggle"), ("clipboard", "toggle"), "cli clip"),
    ActionSpec("notes", "desktop", "󰎞", "quick notes / kanban", "toggle notes / task board",
               ("quicknotes", "tasks", "todo"), ("dashboard-kanban", "toggle"), ("notes", "toggle"), "cli notes"),
    ActionSpec("files", "desktop", "󰈙", "file manager", "open preferred file manager (yazi / dolphin / etc.)",
               ("filemanager", "fm", "e"), cli_hint="cli files [dir]", kind="special"),
    ActionSpec("wallpaper", "desktop", "󰄛", "roll wallpaper", "randomize wallpaper or open brain_shell picker",
               ("wall", "wp", "w"), cli_hint="cli wp [subcmd...]", kind="special"),
    ActionSpec("pick", "desktop", "󰈊", "color picker", "sample any pixel on screen & copy hex to clipboard",
               ("eyedropper", "colorpicker"), cli_hint="cli pick", kind="special"),
    ActionSpec("audio", "desktop", "󰕾", "audio output", "toggle output volume panel",
               ("volume", "a"), ("audioOut-toggle", "toggle"), ("volume", "toggle"), "cli audio"),
    ActionSpec("mixer", "desktop", "󰺢", "audio mixer", "toggle per-app audio mixer",
               ("audiomix",), ("audioMix-toggle", "toggle"), ("volume", "toggle"), "cli mixer", in_menu=False),
    ActionSpec("mic", "desktop", "󰍬", "audio input / mic", "toggle microphone panel",
               ("audioin",), ("audioIn-toggle", "toggle"), ("volume", "toggle"), "cli mic", in_menu=False),
    ActionSpec("media", "desktop", "󰝚", "media controls", "toggle media player popup",
               (), ("dashboard-home", "toggle"), ("media", "toggle"), "cli media"),
    ActionSpec("nowplaying", "desktop", "󰎈", "now playing", "toggle now playing overlay",
               (), ("dashboard-home", "toggle"), ("media", "toggle"), "cli nowplaying", in_menu=False),
    ActionSpec("wifi", "desktop", "󰤨", "network / wi-fi", "toggle network popup",
               ("network",), ("wifi-toggle", "toggle"), ("network", "toggle"), "cli wifi"),
    ActionSpec("bluetooth", "desktop", "󰂯", "bluetooth", "toggle bluetooth popup",
               ("bt",), ("bluetooth-toggle", "toggle"), ("bluetooth", "toggle"), "cli bt"),
    ActionSpec("vpn", "desktop", "󰖂", "vpn toggle", "toggle vpn popup / state",
               (), ("vpn-toggle", "toggle"), ("network", "vpn"), "cli vpn", in_menu=False),
    ActionSpec("hotspot", "desktop", "󱜠", "hotspot", "toggle wireless hotspot",
               (), ("hotspot-toggle", "toggle"), ("network", "hotspot"), "cli hotspot", in_menu=False),
    ActionSpec("caffeine", "desktop", "󰅶", "caffeine / idle inhibit", "toggle sleep inhibitor",
               ("idle",), ("focus-toggle", "toggle"), ("idle", "toggle"), "cli caffeine"),
    ActionSpec("battery", "desktop", "󰁹", "battery", "toggle battery details popup",
               (), ("dashboard-home", "toggle"), ("battery", "toggle"), "cli battery", in_menu=False),
    ActionSpec("clock", "desktop", "󰥔", "clock", "toggle clock widget",
               (), ("dashboard-home", "toggle"), ("clock", "toggle"), "cli clock", in_menu=False),
    ActionSpec("calendar", "desktop", "󰃭", "calendar", "toggle calendar popup",
               (), ("dashboard-home", "toggle"), ("clock", "toggle"), "cli calendar", in_menu=False),
    ActionSpec("layout", "desktop", "󰕰", "layout switcher", "toggle hyprland / bar layout switcher",
               ("layoutswitcher",), ("layout-toggle", "toggle"), ("layout", "toggle"), "cli layout"),
    ActionSpec("studio", "desktop", "󰏗", "bar studio", "open bar customization studio",
               ("barstudio",), ("studio", "toggle"), ("studio", "toggle"), "cli studio [layout|style|widgets|motion]"),
    ActionSpec("sandbox", "desktop", "󰔟", "motion sandbox", "open bar studio motion lab",
               ("motion",), ("sandbox", "toggle"), ("studio", "tab"), "cli motion"),
    ActionSpec("config", "desktop", "󰒓", "shell settings", "open shell config panel",
               ("settings",), ("dashboard-config", "toggle"), ("quicksettings", "toggle"), "cli settings", in_menu=False),
    ActionSpec("keybinds", "desktop", "󰌌", "keybindings cheatsheet", "view desktop shortcut overlay",
               ("keys", "shortcuts"), ("keybinds", "toggle"), ("keybinds", "toggle"), "cli keybinds"),
    ActionSpec("welcome", "desktop", "󰋽", "welcome / onboarding", "open welcome wizard",
               ("intro", "onboarding"), ("welcome", "toggle"), ("welcome", "toggle"), "cli welcome", in_menu=False),

    ActionSpec("capture", "capture", "󰹑", "screen capture studio", "open unified screenshot & recording panel",
               ("screencapture",), ("capture", "toggle"), ("capture", "toggle"), "cli capture"),
    ActionSpec("screenshot", "capture", "󰄀", "screenshot studio", "open screenshot tool (region/window/full/annotate/ocr/qr)",
               ("ss", "shot"), ("screenshot-toggle", "toggle"), ("screenshot", "open"), "cli ss [region|window|full|ocr|qr|delay|pin]"),
    ActionSpec("ocr", "capture", "󰊄", "screen ocr", "extract text from region/file to clipboard via tesseract",
               (), ("screenshot-ocr", "ocr"), ("screenshot", "ocr"), "cli ocr [file|region|full]"),
    ActionSpec("qr", "capture", "󰐲", "screen qr scanner", "decode qr/barcodes from region/file to clipboard",
               (), ("screenshot-qr", "qr"), ("screenshot", "qr"), "cli qr [file|region|full]"),
    ActionSpec("record", "capture", "󰻃", "screen recording", "toggle or control screen recorder",
               ("rec",), cli_hint="cli record [screen|region|window|stop]", kind="special"),
    ActionSpec("stats", "system", "󰄪", "system monitor (btop)", "open stats dashboard or btop",
               ("system", "btop"), cli_hint="cli stats | btop", kind="special"),
    ActionSpec("fan", "system", "󰈐", "fan control", "open thinkpad fan control gui or forward args to fanctl",
               ("fanctl", "thermals"), cli_hint="cli fan [subcmd...]", kind="special"),
    ActionSpec("lock", "system", "󰌾", "lock session", "lock desktop session immediately",
               (), ("lock-session", "toggle"), ("lock", "lock"), "cli lock"),
    ActionSpec("powermenu", "system", "󰐥", "power menu", "open shutdown / reboot / suspend menu",
               ("power",), ("PowerMenu-toggle", "toggle"), ("powermenu", "toggle"), "cli power"),
]

ACTION_BY_KEY: Dict[str, ActionSpec] = {}
for _a in ACTIONS:
    ACTION_BY_KEY[_a.id] = _a
    for _al in _a.aliases:
        ACTION_BY_KEY[_al] = _a


FLATPAK_SAFE_ACTIONS = frozenset({
    "status", "info", "current",
    "theme", "palette", "colors",
    "doctor", "health", "check",
    "logs", "log",
    "help", "version",
    "ui", "tui", "menu", "hub",
    "flatpak", "fp",
    "wx", "weather",
})


def is_flatpak_action_allowed(action_name: str) -> bool:
    if not in_flatpak():
        return True
    act = (action_name or "").strip().lower()
    return act in FLATPAK_SAFE_ACTIONS
