import json
import signal
import sys
import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, Gio, GLib, Gtk

from fanctl.config import DBUS_NAME, DBUS_PATH
from fanctl.ui.views import (
    CurveConfigGroup,
    EmergencyGroup,
    ManualSliderGroup,
    PresetsGroup,
    SensorsExpander,
    VitalsGroup,
)

UI_CSS = """
.tabular {
    font-variant-numeric: tabular-nums;
}
.thermal-bar trough {
    min-height: 7px;
    border-radius: 999px;
}
.thermal-bar progress {
    min-height: 7px;
    border-radius: 999px;
}
.thermal-bar.bar-cool progress {
    background-color: @accent_bg_color;
}
.thermal-bar.bar-warm progress {
    background-color: @warning_color;
}
.thermal-bar.bar-hot progress {
    background-color: @error_color;
}
.status-pill {
    border-radius: 9999px;
    padding: 3px 10px;
    font-size: 0.82em;
    font-weight: 600;
    background-color: alpha(@window_fg_color, 0.08);
    color: alpha(@window_fg_color, 0.85);
}
.pill-accent {
    background-color: alpha(@accent_bg_color, 0.22);
    color: @accent_color;
}
.pill-warn {
    background-color: alpha(@error_color, 0.22);
    color: @error_color;
}
.metric-chip {
    border-radius: 10px;
    padding: 5px 8px;
    font-size: 0.84em;
    font-weight: 600;
    background-color: alpha(@window_fg_color, 0.06);
}
.curve-chip {
    border-radius: 8px;
    padding: 4px 3px;
    font-size: 0.77em;
    background-color: alpha(@window_fg_color, 0.06);
    color: alpha(@window_fg_color, 0.78);
}
.curve-chip-active {
    background-color: alpha(@accent_bg_color, 0.24);
    color: @accent_color;
    font-weight: 700;
}
.preset-btn {
    padding-top: 7px;
    padding-bottom: 7px;
}
"""


class FanControlWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)

        self.set_title("fan control")
        self.set_default_size(530, 740)

        self._install_css()

        self.toast_overlay = Adw.ToastOverlay()
        self.set_content(self.toast_overlay)
        self._active_toast: Adw.Toast | None = None

        self.dbus_proxy: Gio.DBusProxy | None = None
        self._connect_inflight = False
        self._poll_inflight = False
        self.last_status_text = "daemon offline"

        toolbar = Adw.ToolbarView()
        self.toast_overlay.set_child(toolbar)

        header = Adw.HeaderBar()
        self.title_widget = Adw.WindowTitle(title="fan control", subtitle="thinkpad fan control")
        header.set_title_widget(self.title_widget)

        btn_copy = Gtk.Button(icon_name="edit-copy-symbolic")
        btn_copy.set_tooltip_text("copy live vitals to clipboard")
        btn_copy.connect("clicked", self.on_copy_vitals)
        header.pack_end(btn_copy)
        toolbar.add_top_bar(header)

        self.banner = Adw.Banner()
        self.banner.set_revealed(False)
        self.banner.connect("button-clicked", self._on_banner_action)
        self._banner_kind = ""
        toolbar.add_top_bar(self.banner)

        self.scroll = Gtk.ScrolledWindow()
        self.scroll.set_vexpand(True)
        toolbar.set_content(self.scroll)

        clamp = Adw.Clamp(maximum_size=510, tightening_threshold=390)
        clamp.set_margin_top(12)
        clamp.set_margin_bottom(20)
        clamp.set_margin_start(14)
        clamp.set_margin_end(14)
        self.scroll.set_child(clamp)

        page_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        clamp.set_child(page_box)

        self.vitals_group = VitalsGroup()
        page_box.append(self.vitals_group)

        self.presets_group = PresetsGroup(on_set_level_cb=self.set_level)
        page_box.append(self.presets_group)

        self.curve_config_group = CurveConfigGroup(on_profile_changed_cb=self.set_curve_profile)
        page_box.append(self.curve_config_group)

        self.slider_group = ManualSliderGroup(on_slider_changed_cb=self.set_level)
        page_box.append(self.slider_group)

        self.emergency_group = EmergencyGroup(
            on_unstick_cb=self.trigger_unstick,
            on_toggle_watchdog_cb=self.toggle_watchdog,
            on_toggle_policy_cb=self.toggle_policy,
        )
        page_box.append(self.emergency_group)

        self.sensors_expander = SensorsExpander()
        page_box.append(self.sensors_expander)

        self._connect_dbus_async()
        GLib.timeout_add(1200, self.poll_status)

    @staticmethod
    def _install_css():
        display = Gdk.Display.get_default()
        if not display:
            return
        provider = Gtk.CssProvider()
        provider.load_from_string(UI_CSS)
        Gtk.StyleContext.add_provider_for_display(
            display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

    def _show_toast(self, message: str):
        if self._active_toast is not None:
            self._active_toast.dismiss()
        toast = Adw.Toast(title=message, timeout=2)
        self._active_toast = toast
        self.toast_overlay.add_toast(toast)

    def _connect_dbus_async(self):
        if self._connect_inflight:
            return
        self._connect_inflight = True
        Gio.DBusProxy.new_for_bus(
            Gio.BusType.SYSTEM,
            Gio.DBusProxyFlags.NONE,
            None,
            DBUS_NAME,
            DBUS_PATH,
            DBUS_NAME,
            None,
            self._on_proxy_ready,
        )

    def _on_proxy_ready(self, _source, res):
        self._connect_inflight = False
        try:
            self.dbus_proxy = Gio.DBusProxy.new_for_bus_finish(res)
            self.poll_status()
        except Exception:
            self.dbus_proxy = None
            self._apply_offline_state()

    def _on_banner_action(self, _banner):
        if self._banner_kind == "locked":
            self.trigger_unstick()
        elif self._banner_kind == "offline":
            self._connect_dbus_async()

    def _apply_offline_state(self):
        self.last_status_text = "daemon offline"
        self.title_widget.set_subtitle("fan-control.service disconnected")
        self.vitals_group.set_offline()
        self._banner_kind = "offline"
        self.banner.set_title("fan daemon offline")
        self.banner.set_button_label("retry")
        self.banner.set_revealed(True)

    def set_level(self, level_str: str):
        if not self.dbus_proxy:
            self._show_toast("daemon disconnected")
            return
        self.dbus_proxy.call(
            "SetLevel",
            GLib.Variant("(s)", (level_str,)),
            Gio.DBusCallFlags.NONE,
            2000,
            None,
            lambda proxy, res: self._finish_action(proxy, res, f"fan mode: {level_str}"),
        )

    def set_curve_profile(self, profile: str):
        if not self.dbus_proxy:
            self._show_toast("daemon disconnected")
            return
        # set profile and switch active mode to curve so selection takes effect immediately
        self.dbus_proxy.call(
            "SetCurveProfile",
            GLib.Variant("(s)", (profile,)),
            Gio.DBusCallFlags.NONE,
            2000,
            None,
            lambda proxy, res: self._on_curve_profile_written(proxy, res, profile),
        )

    def _on_curve_profile_written(self, proxy, res, profile: str):
        try:
            proxy.call_finish(res)
        except Exception as e:
            self._show_toast(f"curve error: {e}")
            return
        proxy.call(
            "SetLevel",
            GLib.Variant("(s)", ("curve",)),
            Gio.DBusCallFlags.NONE,
            2000,
            None,
            lambda p2, r2: self._finish_action(p2, r2, f"curve active: {profile}"),
        )

    def trigger_unstick(self):
        if not self.dbus_proxy:
            self._show_toast("daemon disconnected")
            return
        self.dbus_proxy.call(
            "TriggerUnstick",
            None,
            Gio.DBusCallFlags.NONE,
            2000,
            None,
            lambda proxy, res: self._finish_action(proxy, res, "400 mhz unstick burst engaged"),
        )

    def toggle_watchdog(self, enable: bool):
        if not self.dbus_proxy:
            return
        state_text = "enabled" if enable else "disabled"
        self.dbus_proxy.call(
            "EnableAutoUnstick",
            GLib.Variant("(b)", (enable,)),
            Gio.DBusCallFlags.NONE,
            2000,
            None,
            lambda proxy, res: self._finish_action(proxy, res, f"watchdog {state_text}"),
        )

    def toggle_policy(self, enable: bool):
        if not self.dbus_proxy:
            return
        state_text = "enabled" if enable else "disabled"
        self.dbus_proxy.call(
            "SetAutoPowerPolicy",
            GLib.Variant("(b)", (enable,)),
            Gio.DBusCallFlags.NONE,
            2000,
            None,
            lambda proxy, res: self._finish_action(proxy, res, f"ac/bat auto policy {state_text}"),
        )

    def _finish_action(self, proxy, res, ok_msg: str):
        try:
            out = proxy.call_finish(res)
            ok = out.unpack()[0] if out else True
            self._show_toast(ok_msg if ok else f"ec rejected: {ok_msg}")
        except Exception as e:
            self._show_toast(f"dbus error: {e}")
        self.poll_status()

    def on_copy_vitals(self, _button):
        display = Gdk.Display.get_default()
        if display:
            display.get_clipboard().set(f"fan vitals: {self.last_status_text}")
            self._show_toast("copied vitals to clipboard")

    def poll_status(self):
        if self._poll_inflight:
            return True
        if not self.dbus_proxy:
            self._connect_dbus_async()
            return True
        self._poll_inflight = True
        self.dbus_proxy.call(
            "GetStatus",
            None,
            Gio.DBusCallFlags.NONE,
            1500,
            None,
            self._on_status_reply,
        )
        return True

    def _on_status_reply(self, proxy, res):
        self._poll_inflight = False
        try:
            variant = proxy.call_finish(res)
            raw = variant.unpack()[0] if variant else ""
            data = json.loads(raw)
        except Exception:
            self._apply_offline_state()
            return

        self.apply_status(data)

    def apply_status(self, data: dict):
        temp = float(data.get("temp", 0.0))
        rpm = int(data.get("speed_rpm", 0))
        cpu = int(data.get("cpu_mhz", 0))
        mode = str(data.get("mode", "unknown"))
        level = str(data.get("level", "unknown"))
        curve_prof = str(data.get("curve_profile", "balanced"))
        auto_unstick = bool(data.get("auto_unstick", True))
        auto_policy = bool(data.get("auto_power_policy", True))
        is_locked = bool(data.get("is_locked", False))
        is_shocking = bool(data.get("is_shocking", False))

        self.last_status_text = f"{temp:.1f}°c | {rpm} rpm | {cpu} mhz | mode: {mode} (lvl {level})"
        src_tag = " · ac" if data.get("ac_online") is True else (" · bat" if data.get("ac_online") is False else "")
        self.title_widget.set_subtitle(f"{temp:.1f}°c · {rpm} rpm · {mode}{src_tag}")

        if is_locked:
            self._banner_kind = "locked"
            self.banner.set_title("cpu locked near 400 mhz (bd prochot)")
            self.banner.set_button_label("unstick")
            self.banner.set_revealed(True)
        elif is_shocking:
            self._banner_kind = "shocking"
            self.banner.set_title("unstick burst running (holding max fan)")
            self.banner.set_button_label("")
            self.banner.set_revealed(True)
        else:
            self._banner_kind = ""
            self.banner.set_revealed(False)

        self.vitals_group.update(data)
        self.presets_group.sync_state(mode, level)
        self.curve_config_group.sync_state(curve_prof, temp, mode)
        self.slider_group.sync_state(mode, level)
        self.emergency_group.sync_state(auto_unstick, is_shocking, auto_policy)
        self.sensors_expander.update(data)


class FanControlApp(Adw.Application):
    def __init__(self):
        super().__init__(
            application_id="io.github.fancontrol",
            flags=Gio.ApplicationFlags.FLAGS_NONE,
        )

    def do_activate(self):
        win = self.props.active_window
        if not win:
            win = FanControlWindow(application=self)
        win.present()


def main():
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    app = FanControlApp()
    app.run(sys.argv)


if __name__ == "__main__":
    main()
