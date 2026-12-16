//@ pragma UseQApplication

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "widgets"

ShellRoot {
    id: rootShell

    readonly property bool _unsupportedGnome: {
        let desk = ((Quickshell.env("XDG_CURRENT_DESKTOP") || "") + " " + (Quickshell.env("XDG_SESSION_DESKTOP") || "")).toLowerCase();
        return desk.indexOf("gnome") !== -1 && (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") || "").trim() === "";
    }

    Component.onCompleted: {
        if (_unsupportedGnome) {
            console.warn("[quickshell] GNOME/Mutter lacks wlr-layer-shell and ext-session-lock; refusing to spawn broken fallback windows. Run inside Hyprland.");
            Quickshell.execDetached([
                "notify-send", "-a", "quickshell",
                "Quickshell skipped on GNOME",
                "Mutter lacks wlr-layer-shell (which turns panel windows white/broken). Use Hyprland for Quickshell."
            ]);
            Qt.callLater(() => Qt.quit());
        }
    }

    // the bar: dynamic edges, liquid fillets, and zero electron baggage
    Variants {
        model: rootShell._unsupportedGnome ? [] : Quickshell.screens
        StatusBar {}
    }

    // liquid concave screen corners: sharp 90-degree corners are an illegal felony
    Variants {
        model: rootShell._unsupportedGnome ? [] : Quickshell.screens
        ScreenCorners {}
    }

    // toast alerts that actually respect physics and dismiss on drag
    Variants {
        model: rootShell._unsupportedGnome ? [] : Quickshell.screens
        NotificationToasts {}
    }

    // bar studio: layout & presets, bar style, widget options, and motion lab (lazy-loaded on toggle)
    Variants {
        model: (!rootShell._unsupportedGnome && typeof Settings !== "undefined" && Settings?.showBarStudio) ? Quickshell.screens : []
        BarStudio {}
    }

    // on-screen volume & brightness pills so you know your keys aren't broken
    Variants {
        model: rootShell._unsupportedGnome ? [] : Quickshell.screens
        OSD {}
    }

    // first-run onboarding & vibe calibration monolith (lazy-loaded on request)
    Variants {
        model: (!rootShell._unsupportedGnome && typeof Settings !== "undefined" && Settings?.showWelcomeWizard) ? Quickshell.screens : []
        WelcomeWizard {}
    }

    // pam-authenticated layer-shell vault to keep out the uninitiated (skipped on GNOME)
    Loader {
        id: globalLockScreenLoader
        active: !rootShell._unsupportedGnome
        sourceComponent: LockScreen {}
    }
    readonly property var globalLockScreen: globalLockScreenLoader.item

    // native polkit authentication agent dialog (skipped on GNOME)
    Loader {
        id: globalPolkitDialogLoader
        active: !rootShell._unsupportedGnome
        sourceComponent: PolkitDialog {}
    }
    readonly property var globalPolkitDialog: globalPolkitDialogLoader.item

    // notifications IPC: route alerts to dbus or nuke them into the void
    IpcHandler {
        target: "notifs"
        function toggle(): void { NotificationService.toggle(); }
        function open(): void { NotificationService.open(); }
        function close(): void { NotificationService.close(); }
        function clear(): void { NotificationService.clearAll(); }
        function dnd(): void { Settings.dnd = !Settings.dnd; }
    }

    IpcHandler {
        target: "notifications"
        function toggle(): void { NotificationService.toggle(); }
        function open(): void { NotificationService.open(); }
        function close(): void { NotificationService.close(); }
        function clear(): void { NotificationService.clearAll(); }
        function dnd(): void { Settings.dnd = !Settings.dnd; }
    }

    // bar studio IPC
    IpcHandler {
        target: "studio"
        function toggle(): void { Settings.showBarStudio = !Settings.showBarStudio; }
        function open(): void { Settings.showBarStudio = true; }
        function close(): void { Settings.showBarStudio = false; }
        function tab(name: string): void {
            if (["layout", "style", "widgets", "motion"].indexOf(name) !== -1) {
                Settings.barStudioTab = name;
            }
            Settings.showBarStudio = true;
        }
    }

    // motion lab IPC: routes directly to Bar Studio's motion tab
    IpcHandler {
        target: "sandbox"
        function toggle(): void {
            if (Settings.showBarStudio && Settings.barStudioTab === "motion") {
                Settings.showBarStudio = false;
            } else {
                Settings.barStudioTab = "motion";
                Settings.showBarStudio = true;
            }
        }
        function open(): void {
            Settings.barStudioTab = "motion";
            Settings.showBarStudio = true;
        }
        function close(): void { Settings.showBarStudio = false; }
    }

    // app launcher IPC: fuzzy search apps at lightspeed
    IpcHandler {
        target: "launcher"
        function toggle(): void { Settings.requestLauncherToggle(); }
        function open(): void { Settings.requestLauncherOpen(); }
        function close(): void { Settings.requestLauncherClose(); }
    }

    // layout switcher IPC: toggle tiling layout or popup
    IpcHandler {
        target: "layout"
        function toggle(): void { Settings.requestLayoutSwitcherToggle(); }
        function open(): void { Settings.requestLayoutSwitcherOpen(); }
        function close(): void { Settings.requestLayoutSwitcherClose(); }
    }

    // screenshot IPC: digital kleptomania and receipts for the group chat (lazy-mounted while open)
    Variants {
        model: (!rootShell._unsupportedGnome && ScreenshotService.isOpen) ? Quickshell.screens : []
        ScreenshotOverlay {}
    }

    Variants {
        model: rootShell._unsupportedGnome ? [] : Quickshell.screens
        ScreenshotHud {}
    }

    Variants {
        model: rootShell._unsupportedGnome ? [] : ScreenshotService.pinnedShots
        ScreenshotPinLayer {}
    }

    IpcHandler {
        target: "screenshot"
        function open(): void { ScreenshotService.open("region"); }
        function region(): void { ScreenshotService.open("region"); }
        function close(): void { ScreenshotService.close(); }
        function toggle(): void { ScreenshotService.toggle("region"); }
        function full(): void { ScreenshotService.captureFullscreen(ScreenshotService.getFocusedScreen(), Settings?.screenshotDefaultAction || "both"); }
        function window(): void { ScreenshotService.open("window"); }
        function annotate(): void { ScreenshotService.openAnnotate(); }
        function picker(): void { ScreenshotService.openEyedropper(); }
        function ocr(): void { ScreenshotService.openOcr(); }
        function qr(): void { ScreenshotService.openQr(); }
        function delay(sec: int): void { ScreenshotService.openDelayed("region", sec > 0 ? sec : (Settings?.screenshotDelay || 3)); }
        function editFile(path: string): void { ScreenshotService.editFile(path); }
        function editLast(): void { ScreenshotService.editLast(); }
        function editClipboard(): void { ScreenshotService.editClipboard(); }
        function pinFile(path: string): void { ScreenshotService.pinFile(path, 520, 320, ScreenshotService.getFocusedScreen()?.name ?? ""); }
        function pinLast(): void { ScreenshotService.pinLast(); }
        function clearPins(): void { ScreenshotService.clearPins(); }
    }

    // screen recording IPC: hardware-accelerated video capture with native multi-source audio
    IpcHandler {
        target: "record"
        function toggle(): void { ScreenRecService.toggle(); }
        function start(): void { ScreenRecService.startRecording(); }
        function stop(): void { ScreenRecService.stopRecording(); }
        function screen(): void { ScreenRecService.startRecording("screen"); }
        function region(): void { ScreenRecService.startRecording("region"); }
        function window(): void { ScreenRecService.startRecording("window"); }
        function discard(): void { ScreenRecService.discardRecording(); }
    }

    // quick settings IPC: control center, sliders, and vibe toggles
    IpcHandler {
        target: "quicksettings"
        function toggle(): void { Settings.requestQuickSettingsToggle(); }
        function open(): void { Settings.requestQuickSettingsOpen(); }
        function close(): void { Settings.requestQuickSettingsClose(); }
    }

    IpcHandler {
        target: "settings"
        function toggle(): void { Settings.requestQuickSettingsToggle(); }
        function open(): void { Settings.requestQuickSettingsOpen(); }
        function close(): void { Settings.requestQuickSettingsClose(); }
    }

    // battery IPC: monitor laptop power depletion panic
    IpcHandler {
        target: "battery"
        function toggle(): void { Settings.requestBatteryToggle(); }
        function open(): void { Settings.requestBatteryOpen(); }
        function close(): void { Settings.requestBatteryClose(); }
    }

    // window title IPC: active client telemetry
    IpcHandler {
        target: "window"
        function toggle(): void { Settings.requestWindowTitleToggle(); }
        function open(): void { Settings.requestWindowTitleOpen(); }
        function close(): void { Settings.requestWindowTitleClose(); }
    }

    // volume & pipewire mixer IPC: decibels exceeding osha recommendations
    IpcHandler {
        target: "volume"
        function toggle(): void { Settings.requestVolumeToggle(); }
        function open(): void { Settings.requestVolumeOpen(); }
        function close(): void { Settings.requestVolumeClose(); }
        function mute(): void {
            let sink = Pipewire.defaultAudioSink;
            if (sink && sink.audio) sink.audio.muted = !sink.audio.muted;
        }
        function up(delta: real): void {
            let d = Number.isFinite(delta) && delta > 0 ? delta : (Settings?.volumeStep ?? 5);
            let maxRatio = Math.max(1.0, (Settings?.volumeMax ?? 150) / 100.0);
            let step = d / 100.0;
            let sink = Pipewire.defaultAudioSink;
            if (sink && sink.audio) {
                let cur = Number.isFinite(sink.audio.volume) ? sink.audio.volume : 0.0;
                sink.audio.volume = Math.min(maxRatio, cur + step);
                sink.audio.muted = false;
            }
        }
        function down(delta: real): void {
            let d = Number.isFinite(delta) && delta > 0 ? delta : (Settings?.volumeStep ?? 5);
            let step = d / 100.0;
            let sink = Pipewire.defaultAudioSink;
            if (sink && sink.audio) {
                let cur = Number.isFinite(sink.audio.volume) ? sink.audio.volume : 0.0;
                sink.audio.volume = Math.max(0.0, cur - step);
            }
        }
    }

    IpcHandler {
        target: "audio"
        function toggle(): void { Settings.requestVolumeToggle(); }
        function open(): void { Settings.requestVolumeOpen(); }
        function close(): void { Settings.requestVolumeClose(); }
        function mute(): void {
            let sink = Pipewire.defaultAudioSink;
            if (sink && sink.audio) sink.audio.muted = !sink.audio.muted;
        }
        function up(delta: real): void {
            let d = Number.isFinite(delta) && delta > 0 ? delta : (Settings?.volumeStep ?? 5);
            let maxRatio = Math.max(1.0, (Settings?.volumeMax ?? 150) / 100.0);
            let step = d / 100.0;
            let sink = Pipewire.defaultAudioSink;
            if (sink && sink.audio) {
                let cur = Number.isFinite(sink.audio.volume) ? sink.audio.volume : 0.0;
                sink.audio.volume = Math.min(maxRatio, cur + step);
                sink.audio.muted = false;
            }
        }
        function down(delta: real): void {
            let d = Number.isFinite(delta) && delta > 0 ? delta : (Settings?.volumeStep ?? 5);
            let step = d / 100.0;
            let sink = Pipewire.defaultAudioSink;
            if (sink && sink.audio) {
                let cur = Number.isFinite(sink.audio.volume) ? sink.audio.volume : 0.0;
                sink.audio.volume = Math.max(0.0, cur - step);
            }
        }
    }

    // network & wifi IPC: wifi, ethernet, vpn, hotspot, and disconnecting from reality
    IpcHandler {
        target: "network"
        function toggle(): void { Settings.requestNetworkToggle(); }
        function open(): void { Settings.requestNetworkOpen(); }
        function close(): void { Settings.requestNetworkClose(); }
        function vpn(): void { Settings.requestNetworkTab("vpn"); }
        function hotspot(): void { Settings.requestNetworkTab("hotspot"); }
        function tab(name: string): void { Settings.requestNetworkTab(name || "wifi"); }
    }

    IpcHandler {
        target: "wifi"
        function toggle(): void { Settings.requestNetworkToggle(); }
        function open(): void { Settings.requestNetworkOpen(); }
        function close(): void { Settings.requestNetworkClose(); }
        function vpn(): void { Settings.requestNetworkTab("vpn"); }
        function hotspot(): void { Settings.requestNetworkTab("hotspot"); }
    }

    // bluetooth IPC: rf packets screaming into the void
    IpcHandler {
        target: "bluetooth"
        function toggle(): void { Settings.requestBluetoothToggle(); }
        function open(): void { Settings.requestBluetoothOpen(); }
        function close(): void { Settings.requestBluetoothClose(); }
    }

    IpcHandler {
        target: "bt"
        function toggle(): void { Settings.requestBluetoothToggle(); }
        function open(): void { Settings.requestBluetoothOpen(); }
        function close(): void { Settings.requestBluetoothClose(); }
    }

    // media player IPC: skip bad tracks with extreme prejudice
    IpcHandler {
        target: "media"
        function toggle(): void { Settings.requestMediaToggle(); }
        function open(): void { Settings.requestMediaOpen(); }
        function close(): void { Settings.requestMediaClose(); }
        function playPause(): void {
            let list = Mpris.players?.values ?? [];
            let player = list.find(p => p.canTogglePlaying) ?? list.find(p => p.canPlay || p.canPause);
            if (player) {
                if (player.canTogglePlaying) {
                    player.togglePlaying();
                } else if (player.isPlaying && player.canPause) {
                    player.pause();
                } else if (player.canPlay) {
                    player.play();
                }
            }
        }
        function next(): void {
            let list = Mpris.players?.values ?? [];
            let player = list.find(p => p.canGoNext);
            if (player) player.next();
        }
        function previous(): void {
            let list = Mpris.players?.values ?? [];
            let player = list.find(p => p.canGoPrevious);
            if (player) player.previous();
        }
    }

    IpcHandler {
        target: "nowplaying"
        function toggle(): void { Settings.requestMediaToggle(); }
        function open(): void { Settings.requestMediaOpen(); }
        function close(): void { Settings.requestMediaClose(); }
    }

    // power menu IPC: shutdown, reboot, or cowards way out
    IpcHandler {
        target: "power"
        function toggle(): void { Settings.requestPowerMenuToggle(); }
        function open(): void { Settings.requestPowerMenuOpen(); }
        function close(): void { Settings.requestPowerMenuClose(); }
    }

    IpcHandler {
        target: "powermenu"
        function toggle(): void { Settings.requestPowerMenuToggle(); }
        function open(): void { Settings.requestPowerMenuOpen(); }
        function close(): void { Settings.requestPowerMenuClose(); }
    }

    // clock & calendar IPC: watch your mortal lifespan tick away in real time
    IpcHandler {
        target: "clock"
        function toggle(): void { Settings.requestClockToggle(); }
        function open(): void { Settings.requestClockOpen(); }
        function close(): void { Settings.requestClockClose(); }
    }

    IpcHandler {
        target: "calendar"
        function toggle(): void { Settings.requestClockToggle(); }
        function open(): void { Settings.requestClockOpen(); }
        function close(): void { Settings.requestClockClose(); }
    }

    // clipboard manager IPC: saving your accidental ctrl+c disasters
    IpcHandler {
        target: "clipboard"
        function toggle(): void { Settings.requestClipboardToggle(); }
        function open(): void { Settings.requestClipboardOpen(); }
        function close(): void { Settings.requestClipboardClose(); }
    }

    IpcHandler {
        target: "clip"
        function toggle(): void { Settings.requestClipboardToggle(); }
        function open(): void { Settings.requestClipboardOpen(); }
        function close(): void { Settings.requestClipboardClose(); }
    }

    // wallpaper browser IPC: live matugen color extraction roulette
    IpcHandler {
        target: "wallpaper"
        function toggle(): void { Settings.requestWallpaperToggle(); }
        function open(): void { Settings.requestWallpaperOpen(); }
        function close(): void { Settings.requestWallpaperClose(); }
    }

    // quick notes IPC: late-night thoughts storage
    IpcHandler {
        target: "notes"
        function toggle(): void { Settings.requestQuickNotesToggle(); }
        function open(): void { Settings.requestQuickNotesOpen(); }
        function close(): void { Settings.requestQuickNotesClose(); }
    }

    IpcHandler {
        target: "quicknotes"
        function toggle(): void { Settings.requestQuickNotesToggle(); }
        function open(): void { Settings.requestQuickNotesOpen(); }
        function close(): void { Settings.requestQuickNotesClose(); }
    }

    // tasks & to-do list IPC: flex on brain_shell kanban without bash subshells
    IpcHandler {
        target: "tasks"
        function toggle(): void { Settings.requestQuickNotesToggle(); }
        function open(): void { Settings.requestQuickNotesOpen(); }
        function close(): void { Settings.requestQuickNotesClose(); }
    }

    IpcHandler {
        target: "todo"
        function toggle(): void { Settings.requestQuickNotesToggle(); }
        function open(): void { Settings.requestQuickNotesOpen(); }
        function close(): void { Settings.requestQuickNotesClose(); }
    }

    // screen capture & recorder hub IPC
    IpcHandler {
        target: "capture"
        function toggle(): void { Settings.requestCaptureToggle(); }
        function open(): void { Settings.requestCaptureOpen(); }
        function close(): void { Settings.requestCaptureClose(); }
    }

    // workspaces overview IPC: hyprland workspace hyperjump
    IpcHandler {
        target: "workspaces"
        function toggle(): void { Settings.requestWorkspacesToggle(); }
        function open(): void { Settings.requestWorkspacesOpen(); }
        function close(): void { Settings.requestWorkspacesClose(); }
    }

    IpcHandler {
        target: "overview"
        function toggle(): void { Settings.requestWorkspacesToggle(); }
        function open(): void { Settings.requestWorkspacesOpen(); }
        function close(): void { Settings.requestWorkspacesClose(); }
    }

    // idle & caffeine IPC: pumping intravenous espresso straight into wayland
    IpcHandler {
        target: "caffeine"
        function toggle(): bool {
            IdleService.enabled = !IdleService.enabled;
            return !IdleService.enabled;
        }
        function open(): void { Settings.requestIdleOpen(); }
        function close(): void { Settings.requestIdleClose(); }
        function status(): bool { return !IdleService.enabled; }
    }

    IpcHandler {
        target: "idle"
        function toggle(): bool {
            IdleService.enabled = !IdleService.enabled;
            return IdleService.enabled;
        }
        function open(): void { Settings.requestIdleOpen(); }
        function close(): void { Settings.requestIdleClose(); }
        function status(): bool { return IdleService.enabled; }
        function set(state: bool): bool {
            IdleService.enabled = state;
            return IdleService.enabled;
        }
    }

    // keybinds preview IPC: muscle memory or bust
    IpcHandler {
        target: "keybinds"
        function toggle(): void { Settings.requestKeybindsToggle(); }
        function open(): void { Settings.requestKeybindsOpen(); }
        function close(): void { Settings.requestKeybindsClose(); }
    }

    // welcome wizard IPC: onboarding the newly initiated into the asylum
    IpcHandler {
        target: "welcome"
        function toggle(): void { Settings.requestWelcomeToggle(); }
        function open(): void { Settings.requestWelcomeOpen(); }
        function close(): void { Settings.requestWelcomeClose(); }
    }

    // whole-shell, bar, and lockscreen presets IPC
    IpcHandler {
        target: "presets"
        function saveShell(name: string): bool { return PresetService.saveShellPreset(name, ""); }
        function applyShell(id: string): bool { return PresetService.applyShellPresetById(id); }
        function saveLock(name: string): bool { return PresetService.saveLockPreset(name, ""); }
        function applyLock(id: string): bool { return PresetService.applyLockPresetById(id); }
        function saveBar(name: string): bool { return PresetService.exportCurrentAsPreset(name, ""); }
        function applyBar(id: string): bool { return PresetService.applyPresetById(id); }
    }
}



