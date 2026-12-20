import re
import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, GLib, Gtk

from fanctl.config import CURVE_PROFILES


def _core_sort_key(label: str) -> tuple[int, int, str]:
    low = label.lower()
    if low == "cpu package":
        return (0, 0, low)
    if "gpu" in low:
        return (1, 0, low)
    if "nvme" in low:
        m = re.search(r"(\d+)", low)
        return (2, int(m.group(1)) if m else 99, low)
    m = re.search(r"(\d+)$", low)
    return (3, int(m.group(1)) if m else 999, low)


def _format_mode_summary(mode: str, level: str, curve_profile: str, is_shocking: bool) -> str:
    if is_shocking:
        return "ec unstick pulse active"
    if mode == "curve":
        lvl_txt = f"lvl {level}" if str(level).isdigit() else str(level)
        return f"curve ({curve_profile} · {lvl_txt})"
    if mode == "auto":
        return f"auto (ec · lvl {level})" if level != "auto" else "auto (bios ec)"
    if mode in ("full-speed", "disengaged"):
        return mode
    if str(mode).isdigit():
        return f"manual (lvl {mode})"
    return f"{mode} (lvl {level})"


class VitalsGroup(Adw.PreferencesGroup):
    def __init__(self):
        super().__init__(title="live vitals")

        self.mode_pill = Gtk.Label(label="connecting")
        self.mode_pill.add_css_class("status-pill")
        self.mode_pill.add_css_class("dim-label")
        self.mode_pill.set_valign(Gtk.Align.CENTER)
        self.set_header_suffix(self.mode_pill)

        # cpu package temperature row
        self.temp_row = Adw.ActionRow(title="cpu temperature", subtitle="waiting for daemon")
        self.temp_val = Gtk.Label(label="--.-°c", xalign=1.0, width_chars=9)
        self.temp_val.add_css_class("tabular")
        self.temp_val.add_css_class("heading")
        self.temp_bar = Gtk.ProgressBar(fraction=0.0, valign=Gtk.Align.CENTER)
        self.temp_bar.add_css_class("thermal-bar")
        self.temp_bar.add_css_class("bar-cool")
        self.temp_bar.set_size_request(124, -1)
        self.temp_bar.set_hexpand(False)
        temp_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10, valign=Gtk.Align.CENTER)
        temp_box.append(self.temp_bar)
        temp_box.append(self.temp_val)
        self.temp_row.add_suffix(temp_box)
        self.add(self.temp_row)

        # fan rpm row
        self.rpm_row = Adw.ActionRow(title="fan tachometer", subtitle="waiting for daemon")
        self.rpm_val = Gtk.Label(label="---- rpm", xalign=1.0, width_chars=9)
        self.rpm_val.add_css_class("tabular")
        self.rpm_val.add_css_class("heading")
        self.rpm_bar = Gtk.ProgressBar(fraction=0.0, valign=Gtk.Align.CENTER)
        self.rpm_bar.add_css_class("thermal-bar")
        self.rpm_bar.add_css_class("bar-cool")
        self.rpm_bar.set_size_request(124, -1)
        self.rpm_bar.set_hexpand(False)
        rpm_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10, valign=Gtk.Align.CENTER)
        rpm_box.append(self.rpm_bar)
        rpm_box.append(self.rpm_val)
        self.rpm_row.add_suffix(rpm_box)
        self.add(self.rpm_row)

        # cpu frequency & load row
        self.cpu_row = Adw.ActionRow(title="cpu clock and load", subtitle="waiting for daemon")
        self.cpu_badge = Gtk.Label(label="--- mhz", xalign=1.0)
        self.cpu_badge.add_css_class("tabular")
        self.cpu_badge.add_css_class("dim-label")
        self.cpu_badge.set_valign(Gtk.Align.CENTER)
        self.cpu_row.add_suffix(self.cpu_badge)
        self.add(self.cpu_row)

        # quick hardware summary strip (package / nvme / dgpu)
        summary_row = Gtk.ListBoxRow(activatable=False, selectable=False)
        self.chip_box = Gtk.Box(
            orientation=Gtk.Orientation.HORIZONTAL,
            spacing=8,
            margin_top=10,
            margin_bottom=10,
            margin_start=12,
            margin_end=12,
        )
        self.chip_pkg = self._make_chip("pkg --°c")
        self.chip_nvme = self._make_chip("nvme --°c")
        self.chip_gpu = self._make_chip("dgpu asleep")
        for ch in (self.chip_pkg, self.chip_nvme, self.chip_gpu):
            self.chip_box.append(ch)
        summary_row.set_child(self.chip_box)
        self.add(summary_row)

    @staticmethod
    def _make_chip(text: str) -> Gtk.Label:
        lbl = Gtk.Label(label=text, hexpand=True)
        lbl.add_css_class("metric-chip")
        lbl.add_css_class("tabular")
        return lbl

    def set_offline(self):
        self.mode_pill.set_label("offline")
        self.mode_pill.remove_css_class("pill-accent")
        self.mode_pill.add_css_class("pill-warn")
        self.temp_row.set_subtitle("daemon inactive (check fan-control.service)")
        self.rpm_row.set_subtitle("dbus unavailable")
        self.cpu_row.set_subtitle("no telemetry")
        self.temp_val.set_label("--.-°c")
        self.rpm_val.set_label("---- rpm")
        self.cpu_badge.set_label("--- mhz")
        self.temp_bar.set_fraction(0.0)
        self.rpm_bar.set_fraction(0.0)

    def update(self, data: dict):
        temp = float(data.get("temp", 0.0))
        max_temp = float(data.get("max_temp", temp))
        pkg_temp = data.get("package_temp")
        rpm = int(data.get("speed_rpm", 0))
        cpu_avg = int(data.get("cpu_mhz", 0))
        cpu_min = int(data.get("cpu_min_mhz", 0))
        cpu_max = int(data.get("cpu_max_mhz", 0))
        load_1m = float(data.get("load_1m", 0.0))
        mode = str(data.get("mode", "unknown"))
        level = str(data.get("level", "unknown"))
        curve_profile = str(data.get("curve_profile", "balanced"))
        is_locked = bool(data.get("is_locked", False))
        is_shocking = bool(data.get("is_shocking", False))

        mode_summary = _format_mode_summary(mode, level, curve_profile, is_shocking)
        if data.get("ac_online") is True:
            mode_summary += " · ac"
        elif data.get("ac_online") is False:
            mode_summary += " · bat"
        self.mode_pill.set_label(mode_summary)
        self.mode_pill.remove_css_class("pill-warn")
        self.mode_pill.remove_css_class("pill-accent")
        self.mode_pill.add_css_class("pill-warn" if (is_locked or is_shocking) else "pill-accent")

        self.temp_val.set_label(f"{temp:.1f}°c")
        self.temp_row.set_subtitle(f"peak core {max_temp:.1f}°c")
        self.temp_bar.set_fraction(min(1.0, max(0.0, temp / 100.0)))

        for cls in ("bar-cool", "bar-warm", "bar-hot"):
            self.temp_bar.remove_css_class(cls)
        if temp < 58.0:
            self.temp_bar.add_css_class("bar-cool")
        elif temp < 78.0:
            self.temp_bar.add_css_class("bar-warm")
        else:
            self.temp_bar.add_css_class("bar-hot")

        self.rpm_val.set_label(f"{rpm} rpm")
        self.rpm_row.set_subtitle(mode_summary)
        self.rpm_bar.set_fraction(min(1.0, max(0.0, rpm / 5200.0)))

        self.cpu_badge.set_label(f"{cpu_avg} mhz")
        if is_locked:
            self.cpu_row.set_subtitle(f"throttled near 400 mhz (min {cpu_min} · load {load_1m:.2f})")
            self.cpu_badge.add_css_class("error")
        else:
            self.cpu_row.set_subtitle(f"range {cpu_min} - {cpu_max} mhz · load {load_1m:.2f}")
            self.cpu_badge.remove_css_class("error")

        pkg_show = pkg_temp if pkg_temp is not None else temp
        self.chip_pkg.set_label(f"pkg {float(pkg_show):.1f}°c")

        nvmes = data.get("nvme_temps") or []
        if nvmes:
            comp = next((n for n in nvmes if "composite" in n.get("label", "").lower()), nvmes[0])
            self.chip_nvme.set_label(f"nvme {float(comp['temp']):.1f}°c")
        else:
            self.chip_nvme.set_label("nvme n/a")

        gpu_temp = data.get("gpu_temp")
        dgpu_state = str(data.get("dgpu_state") or "")
        if gpu_temp is not None:
            self.chip_gpu.set_label(f"dgpu {float(gpu_temp):.1f}°c")
        elif dgpu_state:
            self.chip_gpu.set_label(f"dgpu {dgpu_state}")
        else:
            self.chip_gpu.set_label("dgpu asleep")


class PresetsGroup(Adw.PreferencesGroup):
    _PRESETS = (
        ("auto", "auto", "return fan register to bios ec"),
        ("lvl 2", "2", "hold quiet fixed speed (level 2)"),
        ("lvl 4", "4", "hold medium fixed speed (level 4)"),
        ("lvl 7", "7", "hold max fixed ec speed (level 7)"),
        ("smart curve", "curve", "follow active dynamic temp curve"),
        ("full-speed", "full-speed", "disengage ec cap for max airflow"),
    )

    def __init__(self, on_set_level_cb):
        super().__init__(title="fan modes", description="fixed ec levels, firmware auto, or daemon thermal curve")
        self.on_set_level = on_set_level_cb
        self.buttons: dict[str, Gtk.Button] = {}

        row = Gtk.ListBoxRow(activatable=False, selectable=False)
        grid = Gtk.Grid(
            column_homogeneous=True,
            row_homogeneous=True,
            column_spacing=8,
            row_spacing=8,
            margin_top=10,
            margin_bottom=10,
            margin_start=12,
            margin_end=12,
        )

        for idx, (label, target, tip) in enumerate(self._PRESETS):
            btn = Gtk.Button(label=label)
            btn.add_css_class("preset-btn")
            btn.set_tooltip_text(tip)
            btn.connect("clicked", lambda _b, lvl=target: self.on_set_level(lvl))
            grid.attach(btn, idx % 3, idx // 3, 1, 1)
            self.buttons[target] = btn

        row.set_child(grid)
        self.add(row)

    def sync_state(self, mode: str, level: str):
        active_key = mode if mode in self.buttons else (level if level in self.buttons else "")
        for key, btn in self.buttons.items():
            btn.remove_css_class("suggested-action")
            btn.remove_css_class("destructive-action")
            if key == active_key:
                btn.add_css_class("destructive-action" if key == "full-speed" else "suggested-action")


class CurveConfigGroup(Adw.PreferencesGroup):
    def __init__(self, on_profile_changed_cb):
        super().__init__(title="smart curve", description="hysteresis-smoothed thermal step curves")
        self.on_profile_changed = on_profile_changed_cb
        self.profiles = list(CURVE_PROFILES.keys())
        self._current_profile = "balanced" if "balanced" in self.profiles else self.profiles[0]
        self._last_temp: float | None = None

        self.combo_row = Adw.ComboRow(
            title="curve profile",
            subtitle="picking a preset enables smart curve mode",
        )
        self.combo_row.set_model(Gtk.StringList.new(self.profiles))
        self.combo_row.set_selected(self.profiles.index(self._current_profile))
        self.combo_signal = self.combo_row.connect("notify::selected", self._on_selected)
        self.add(self.combo_row)

        steps_row = Gtk.ListBoxRow(activatable=False, selectable=False)
        self.steps_wrap = Gtk.Box(
            orientation=Gtk.Orientation.HORIZONTAL,
            homogeneous=True,
            spacing=5,
            margin_top=8,
            margin_bottom=8,
            margin_start=10,
            margin_end=10,
        )
        steps_row.set_child(self.steps_wrap)
        self.add(steps_row)

        self._step_labels: list[tuple[int, str, Gtk.Label]] = []
        self._rebuild_steps(self._current_profile, None, False)

    def _on_selected(self, _widget, _param):
        idx = self.combo_row.get_selected()
        if 0 <= idx < len(self.profiles):
            prof = self.profiles[idx]
            self._rebuild_steps(prof, self._last_temp, True)
            self.on_profile_changed(prof)

    def _rebuild_steps(self, profile: str, current_temp: float | None, curve_active: bool):
        child = self.steps_wrap.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            self.steps_wrap.remove(child)
            child = nxt
        self._step_labels.clear()

        points = CURVE_PROFILES.get(profile, CURVE_PROFILES["balanced"])
        for thr, lvl in points:
            lvl_short = "max" if lvl == "full-speed" else f"l{lvl}"
            lbl = Gtk.Label(label=f"{thr}°→{lvl_short}")
            lbl.add_css_class("curve-chip")
            lbl.add_css_class("tabular")
            self.steps_wrap.append(lbl)
            self._step_labels.append((thr, lvl, lbl))
        self._current_profile = profile
        self._sync_step_highlight(current_temp, curve_active)

    def _sync_step_highlight(self, current_temp: float | None, curve_active: bool):
        active_idx = -1
        if curve_active and current_temp is not None and self._step_labels:
            for i, (thr, _lvl, _lbl) in enumerate(self._step_labels):
                if current_temp >= thr:
                    active_idx = i
            if active_idx == -1:
                active_idx = 0

        for i, (_thr, _lvl, lbl) in enumerate(self._step_labels):
            if i == active_idx:
                lbl.add_css_class("curve-chip-active")
            else:
                lbl.remove_css_class("curve-chip-active")

    def sync_state(self, profile: str, temp: float | None, mode: str):
        self._last_temp = temp
        if profile in self.profiles:
            idx = self.profiles.index(profile)
            if self.combo_row.get_selected() != idx:
                self.combo_row.handler_block(self.combo_signal)
                self.combo_row.set_selected(idx)
                self.combo_row.handler_unblock(self.combo_signal)
            if profile != self._current_profile:
                self._rebuild_steps(profile, temp, mode == "curve")
            else:
                self._sync_step_highlight(temp, mode == "curve")


class ManualSliderGroup(Adw.PreferencesGroup):
    def __init__(self, on_slider_changed_cb):
        super().__init__(title="manual level")
        self.on_slider_changed = on_slider_changed_cb
        self._debounce_id: int | None = None
        self._pending_level: str | None = None

        row = Gtk.ListBoxRow(activatable=False, selectable=False)
        outer = Gtk.Box(
            orientation=Gtk.Orientation.VERTICAL,
            spacing=8,
            margin_top=10,
            margin_bottom=10,
            margin_start=14,
            margin_end=14,
        )

        top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        text_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2, hexpand=True)
        title = Gtk.Label(label="direct ec register (0-7)", xalign=0.0)
        title.add_css_class("title")
        self.subtitle_lbl = Gtk.Label(label="drag to pin a fixed rpm step", xalign=0.0)
        self.subtitle_lbl.add_css_class("caption")
        self.subtitle_lbl.add_css_class("dim-label")
        text_box.append(title)
        text_box.append(self.subtitle_lbl)

        self.state_pill = Gtk.Label(label="inactive")
        self.state_pill.add_css_class("status-pill")
        self.state_pill.add_css_class("tabular")
        self.state_pill.set_valign(Gtk.Align.CENTER)

        top.append(text_box)
        top.append(self.state_pill)
        outer.append(top)

        self.scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 7, 1)
        self.scale.set_draw_value(False)
        self.scale.set_hexpand(True)
        for i in range(8):
            self.scale.add_mark(i, Gtk.PositionType.BOTTOM, str(i))

        self.scale_signal_id = self.scale.connect("value-changed", self._on_val_changed)
        outer.append(self.scale)

        row.set_child(outer)
        self.add(row)

    def _flush_slider(self) -> bool:
        self._debounce_id = None
        if self._pending_level is not None:
            val = self._pending_level
            self._pending_level = None
            self.on_slider_changed(val)
        return False

    def _on_val_changed(self, scale):
        val = str(int(round(scale.get_value())))
        self.state_pill.set_label(f"lvl {val}")
        self._pending_level = val
        if self._debounce_id is not None:
            GLib.source_remove(self._debounce_id)
        self._debounce_id = GLib.timeout_add(140, self._flush_slider)

    def sync_state(self, mode: str, level: str):
        # do not fight the user while a drag debounce is pending
        if self._debounce_id is not None:
            return
        if str(mode).isdigit():
            self.state_pill.set_label(f"manual · lvl {mode}")
            self.state_pill.add_css_class("pill-accent")
            self.subtitle_lbl.set_label(f"holding fixed ec level {mode}")
        else:
            lvl_show = f"lvl {level}" if str(level).isdigit() else level
            self.state_pill.set_label(f"overridden ({mode})")
            self.state_pill.remove_css_class("pill-accent")
            self.subtitle_lbl.set_label(f"ec currently at {lvl_show} via {mode}")

        if str(level).isdigit():
            val = int(level)
            if int(round(self.scale.get_value())) != val:
                self.scale.handler_block(self.scale_signal_id)
                self.scale.set_value(val)
                self.scale.handler_unblock(self.scale_signal_id)


class EmergencyGroup(Adw.PreferencesGroup):
    def __init__(self, on_unstick_cb, on_toggle_watchdog_cb, on_toggle_policy_cb=None):
        super().__init__(title="bd prochot watchdog & power policy")
        self.on_unstick = on_unstick_cb
        self.on_toggle_watchdog = on_toggle_watchdog_cb
        self.on_toggle_policy = on_toggle_policy_cb

        self.switch_policy = Adw.SwitchRow(
            title="auto ac / battery power policy",
            subtitle="switches curve (balanced/quiet) and dgpu sleep on power source change",
        )
        self.policy_signal = self.switch_policy.connect("notify::active", self._on_policy_switch)
        self.add(self.switch_policy)

        self.switch_watchdog = Adw.SwitchRow(
            title="auto 400mhz unstick watchdog",
            subtitle="pulses full-speed if clocks stall near 400 mhz under load",
        )
        self.switch_signal = self.switch_watchdog.connect("notify::active", self._on_switch)
        self.add(self.switch_watchdog)

        unstick_row = Adw.ActionRow(
            title="manual ec unstick pulse",
            subtitle="bursts full-speed → level 7 for 3.5s to clear prochot latches",
        )
        self.btn_unstick = Gtk.Button(label="unstick", valign=Gtk.Align.CENTER)
        self.btn_unstick.add_css_class("suggested-action")
        self.btn_unstick.set_tooltip_text("send manual full-speed unstick burst")
        self.btn_unstick.connect("clicked", lambda _b: self.on_unstick())
        unstick_row.add_suffix(self.btn_unstick)
        self.add(unstick_row)

    def _on_policy_switch(self, _widget, _param):
        if self.on_toggle_policy:
            self.on_toggle_policy(self.switch_policy.get_active())

    def _on_switch(self, _widget, _param):
        self.on_toggle_watchdog(self.switch_watchdog.get_active())

    def sync_state(self, active: bool, is_shocking: bool, auto_policy: bool = True):
        if self.switch_policy.get_active() != auto_policy:
            self.switch_policy.handler_block(self.policy_signal)
            self.switch_policy.set_active(auto_policy)
            self.switch_policy.handler_unblock(self.policy_signal)
        if self.switch_watchdog.get_active() != active:
            self.switch_watchdog.handler_block(self.switch_signal)
            self.switch_watchdog.set_active(active)
            self.switch_watchdog.handler_unblock(self.switch_signal)
        self.btn_unstick.set_sensitive(not is_shocking)
        self.btn_unstick.set_label("pulsing..." if is_shocking else "unstick")


class SensorsExpander(Adw.PreferencesGroup):
    def __init__(self):
        super().__init__(title="sensors")

        self.expander = Adw.ExpanderRow(
            title="all hardware thermal sensors",
            subtitle="core, package, nvme, and dgpu readings",
        )
        self.add(self.expander)
        self.rows_cache: dict[str, Adw.ActionRow] = {}
        self.row_values: dict[str, Gtk.Label] = {}

    def update(self, data: dict):
        items: list[tuple[str, str]] = []

        if data.get("package_temp") is not None:
            items.append(("cpu package", f"{float(data['package_temp']):.1f}°c"))
        if data.get("gpu_temp") is not None:
            items.append(("thinkpad gpu", f"{float(data['gpu_temp']):.1f}°c"))

        for nvme in data.get("nvme_temps") or []:
            items.append((f"nvme · {nvme['label'].lower()}", f"{float(nvme['temp']):.1f}°c"))

        for core in data.get("core_temps") or []:
            items.append((core["label"].lower(), f"{float(core['temp']):.1f}°c"))

        items.sort(key=lambda pair: _core_sort_key(pair[0]))
        active_labels = [k for k, _ in items]

        # remove stale dynamic sensors (e.g. dgpu returning to runtime suspend)
        for existing in list(self.rows_cache.keys()):
            if existing not in active_labels:
                self.expander.remove(self.rows_cache.pop(existing))
                self.row_values.pop(existing, None)

        # rebuild cleanly if a new sensor appeared so sort order stays numeric
        if any(lbl not in self.rows_cache for lbl in active_labels):
            for existing in list(self.rows_cache.keys()):
                self.expander.remove(self.rows_cache.pop(existing))
            self.row_values.clear()

        for label, val_str in items:
            if label not in self.rows_cache:
                row = Adw.ActionRow(title=label)
                val_lbl = Gtk.Label(label=val_str, xalign=1.0, valign=Gtk.Align.CENTER)
                val_lbl.add_css_class("tabular")
                val_lbl.add_css_class("dim-label")
                row.add_suffix(val_lbl)
                self.expander.add_row(row)
                self.rows_cache[label] = row
                self.row_values[label] = val_lbl
            else:
                self.row_values[label].set_label(val_str)

        self.expander.set_subtitle(f"{len(items)} active sensors")
