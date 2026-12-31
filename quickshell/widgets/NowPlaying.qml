// nowplaying.qml
import QtQuick
import QtQuick.Layouts
import ".."
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "../controls"
import "../theme/confFormat.mjs" as ConfFmt

BarPill {
  id: root

  readonly property bool isSharp: Theme.widgetRadius <= 0
  readonly property real cardOuterR: isSharp ? 0 : Math.max(16, Math.min(22, Theme.radiusLgIncreased))
  readonly property real heroArtR: isSharp ? 0 : Theme.innerRadius(cardOuterR, 10)

  function pillR(h) {
    return root.isSharp ? 0 : Math.round(h / 2);
  }

  function surfaceTier(level) {
    if (Theme.isGlass) {
      if (level <= 1) return Theme.alpha(Theme.surface_container_low, 0.56);
      if (level === 2) return Theme.alpha(Theme.surface_container, 0.64);
      return Theme.alpha(Theme.surface_container_high, 0.74);
    }
    return Theme.tonalSurface(level);
  }

  // pipewire audio peak monitor (only awake when something can actually see it)
  PwNodePeakMonitor {
    id: peakMonitor
    node: (typeof Pipewire !== "undefined") ? Pipewire?.defaultAudioSink : null
    enabled: root.isPlaying && (
      (popup.open && root.activeTab === "player")
      || ((Settings?.mediaWaveVisualizer ?? true) && !Theme.isVertical && !root.isCollapsed)
    )
  }

  property var musicApps: [
    { name: "mixtapes", id: "com.pocoguy.Muse", bin: "mixtapes", icon: Theme.iconRadio },
    { name: "amberol", id: "io.bassi.Amberol", bin: "amberol", icon: Theme.iconMusic },
    { name: "spotube", id: "com.github.KRTirtho.Spotube", bin: "spotube", icon: Theme.iconMusic },
    { name: "tauon", id: "com.github.taiko2k.tauonmb", bin: "tauonmb", icon: Theme.iconMusic },
    { name: "g4music", id: "com.github.neithern.g4music", bin: "g4music", icon: Theme.iconMusic },
    { name: "feishin", id: "org.feishin.feishin", bin: "feishin", icon: Theme.iconRadio },
    { name: "spotify", id: "com.spotify.Client", bin: "spotify", icon: Theme.iconMusic }
  ]
  property string preferredAppId: "com.pocoguy.Muse"
  readonly property var selectedApp: musicApps.find(a => a.id === preferredAppId) ?? musicApps[0]

  property bool dropdownOpen: false
  property string manualPlayerBus: ""
  property bool showRemainingTime: false

  // filter out playerctld mirror when real players exist so we don't show ghosts
  readonly property var activeList: {
    let raw = Mpris.players.values ?? [];
    if (raw.length <= 1) return raw;
    let real = raw.filter(p => p && !String(p.dbusName || "").endsWith(".playerctld"));
    return real.length > 0 ? real : raw;
  }

  function playerKey(p) {
    return p ? String(p.dbusName || p.identity || "") : "";
  }

  // respect manual picks even if paused; otherwise prefer playing -> has title -> first
  readonly property var player: {
    if (!activeList || activeList.length === 0) return null;
    if (manualPlayerBus !== "") {
      let manual = activeList.find(p => playerKey(p) === manualPlayerBus);
      if (manual) return manual;
    }
    return activeList.find(p => p.isPlaying)
      ?? activeList.find(p => (p.trackTitle || "").trim() !== "")
      ?? activeList[0]
      ?? null;
  }

  readonly property int currentPlayerIdx: {
    if (!player || !activeList) return 0;
    let idx = activeList.indexOf(player);
    return idx >= 0 ? idx : 0;
  }

  onActiveListChanged: {
    if (!activeList || activeList.length <= 1) {
      manualPlayerBus = "";
    } else if (manualPlayerBus !== "" && !activeList.some(p => playerKey(p) === manualPlayerBus)) {
      manualPlayerBus = "";
    }
  }

  property bool compactMode: false
  readonly property string cleanTitle: (player?.trackTitle || "").trim()
  readonly property string cleanArtist: (player?.trackArtist || "").trim()
  readonly property string cleanAlbum: (player?.trackAlbum || "").trim()
  readonly property bool isPlaying: player?.isPlaying ?? false
  readonly property bool hasTrack: player !== null && Boolean(cleanTitle || cleanArtist)
  // don't tell the user "nothing playing" while a tagless stream is blasting audio
  readonly property bool hasActiveMedia: player !== null && (hasTrack || isPlaying)
  readonly property bool hasLength: (player?.lengthSupported ?? false) && (player?.length ?? 0) > 0
  readonly property bool canControl: player !== null && (player.canControl ?? true)
  readonly property bool canSeekTrack: canControl && (player?.canSeek ?? false) && hasLength
  readonly property bool canChangeRate: canControl && ((player?.maxRate ?? 1.0) > (player?.minRate ?? 1.0))
  readonly property bool canRaisePlayer: player !== null && (player.canRaise ?? false)
  readonly property string coverArtUrl: fixCoverUrl(player?.trackArtUrl)
  readonly property string _runtimeArtDir: {
    let xdg = (Quickshell.env("XDG_RUNTIME_DIR") || "").trim();
    if (xdg !== "") return xdg;
    let home = (Quickshell.env("HOME") || "").trim();
    return home !== "" ? (home + "/.local/state/quickshell/runtime") : "";
  }
  readonly property string _currentUser: Quickshell.env("USER") || Quickshell.env("LOGNAME") || "user"
  readonly property string remoteArtCachePath: _runtimeArtDir !== "" ? (_runtimeArtDir + "/qs_np_art_" + _currentUser + ".img") : ""
  property string lastFetchedRemoteArtUrl: ""
  property string localQuantizerArtUrl: ""
  property string pendingCurlUrl: ""

  Process {
    id: artFetchProc
    command: ["sh", "-c", 'mkdir -m 0700 -p -- "$1" && exec curl -fsSL --proto =https --max-redirs 0 --max-filesize 5242880 --max-time 4 -o "$2" -- "$3"', "--", root._runtimeArtDir, root.remoteArtCachePath, root.pendingCurlUrl]
    onExited: (code) => {
      if (code === 0 && root.coverArtUrl === root.pendingCurlUrl) {
        root.lastFetchedRemoteArtUrl = root.pendingCurlUrl;
        root.localQuantizerArtUrl = "";
        root.localQuantizerArtUrl = "file://" + root.remoteArtCachePath;
      }
    }
  }

  function syncQuantizerArt() {
    if (!coverArtUrl || coverArtUrl === "") {
      localQuantizerArtUrl = "";
      return;
    }
    if (coverArtUrl.startsWith("file://")) {
      localQuantizerArtUrl = coverArtUrl;
      return;
    }
    if (coverArtUrl.startsWith("/")) {
      localQuantizerArtUrl = "file://" + coverArtUrl;
      return;
    }
    if (coverArtUrl.startsWith("https://")
        && (typeof Theme !== "undefined" && Theme?.isSafeRemoteArtUrl && Theme.isSafeRemoteArtUrl(coverArtUrl))) {
      if (root.remoteArtCachePath === "") {
        localQuantizerArtUrl = "";
        return;
      }
      if (coverArtUrl === lastFetchedRemoteArtUrl) {
        localQuantizerArtUrl = "file://" + remoteArtCachePath;
      } else {
        localQuantizerArtUrl = "";
        pendingCurlUrl = coverArtUrl;
        if (artFetchProc.running) artFetchProc.running = false;
        artFetchProc.running = true;
      }
    } else {
      localQuantizerArtUrl = "";
    }
  }

  onCoverArtUrlChanged: syncQuantizerArt()
  Component.onCompleted: syncQuantizerArt()

  // extract accent color from album art via local file Loader so remote/empty URLs never trigger QFSFileEngine warnings
  Loader {
    id: artQuantizerLoader
    active: root.localQuantizerArtUrl !== ""
    sourceComponent: ColorQuantizer {
      depth: 2
      rescaleSize: 64
      source: root.localQuantizerArtUrl
    }
  }

  function colorLuma(c) {
    if (!c) return 0.5;
    return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
  }

  readonly property color artAccent: {
    if (Theme.isMonochrome) return Theme.primary;
    let qColors = artQuantizerLoader.item?.colors;
    if (root.localQuantizerArtUrl !== "" && qColors && qColors.length > 0) {
      for (let i = 0; i < qColors.length; i++) {
        let c = qColors[i];
        if (!c) continue;
        let mx = Math.max(c.r, c.g, c.b);
        let mn = Math.min(c.r, c.g, c.b);
        // skip muddy darks, flat grays, and blinding near-whites
        if (mx > 0.24 && mn < 0.84 && (mx - mn) > 0.14) {
          return Theme.blend(c, Theme.primary, 0.42);
        }
      }
    }
    return Theme.primary;
  }

  // rescue button readability if a wild album cover clashes with on_primary
  readonly property color onArtAccent: {
    let bgL = colorLuma(artAccent);
    let pL = colorLuma(Theme.on_primary);
    let sL = colorLuma(Theme.on_surface);
    if (Math.abs(bgL - pL) >= 0.38) return Theme.on_primary;
    if (Math.abs(bgL - sL) >= 0.38) return Theme.on_surface;
    return bgL > 0.52 ? "#141418" : "#f7f7fa";
  }

  readonly property bool isCollapsed: (!root.hasActiveMedia || root.compactMode) && !npMouse.containsMouse && !popup.open
  readonly property int hPad: Math.round(Theme.widgetPaddingH * Theme.paddingScaleMult) + 4

  active: popup.open
  hovered: npMouse.containsMouse
  pressed: npMouse.pressed
  activeBg: Theme.widgetActive
  activeBorder: Theme.alpha(root.artAccent, 0.55)
  clip: true

  implicitWidth: {
    if (Theme.isVertical) return root.pillSize;
    if (root.isCollapsed) return Theme.isTextIconSet ? Math.max(root.pillSize, barIcon.implicitWidth + 14) : root.pillSize;
    return row.implicitWidth + (root.hPad * 2);
  }
  Behavior on implicitWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }

  // keep popup anchored cleanly while the pill expands/collapses
  onWidthChanged: { if (popup.open) root.syncAnchor(); }
  onHeightChanged: { if (popup.open && Theme.isVertical) root.syncAnchor(); }

  property real trackPosition: 0
  readonly property var zeroBands: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
  property var spectrumBands: zeroBands
  readonly property string spectrumScript: decodeURIComponent(Qt.resolvedUrl("../scripts/spectrum.py").toString().replace(/^file:\/\//, ""))

  readonly property bool wantSpectrum: root.isPlaying
    && (Settings?.mediaWaveVisualizer ?? true)
    && ((popup.open && root.activeTab === "player") || (!Theme.isVertical && !root.isCollapsed))

  function syncTrackPosition() {
    if (!root.player || !(root.player.positionSupported ?? true)) {
      root.trackPosition = 0;
      return;
    }
    root.trackPosition = Math.max(0, root.player.position ?? 0);
  }

  onPlayerChanged: syncTrackPosition()

  onWantSpectrumChanged: {
    if (wantSpectrum) {
      spectrumStopTimer.stop();
      if (!spectrumProc.running) spectrumProc.running = true;
    } else if (!root.isPlaying) {
      spectrumStopTimer.stop();
      spectrumProc.running = false;
      root.spectrumBands = root.zeroBands;
    } else {
      // small cooldown so brushing past the pill doesn't respawn python3 every 100ms
      spectrumStopTimer.restart();
    }
  }

  Timer {
    id: spectrumStopTimer
    interval: 1400
    onTriggered: {
      if (!root.wantSpectrum) {
        spectrumProc.running = false;
        root.spectrumBands = root.zeroBands;
      }
    }
  }

  Connections {
    target: root.player
    function onPositionChanged() { root.syncTrackPosition(); }
  }

  // pipewire sink monitor 24-band fft
  Process {
    id: spectrumProc
    command: ["python3", root.spectrumScript]
    running: false
    onExited: {
      // clear frozen bars if spectrum dies or shuts down
      if (!root.wantSpectrum) root.spectrumBands = root.zeroBands;
    }
    stdout: SplitParser {
      onRead: (data) => {
        let line = (data || "").trim();
        if (!line) return;
        let parts = line.split(",");
        if (parts.length !== 24) return;
        let next = [];
        for (let i = 0; i < 24; i++) {
          let v = parseInt(parts[i], 10);
          next.push(isNaN(v) ? 0 : Math.max(0, Math.min(1, v / 99.0)));
        }
        root.spectrumBands = next;
      }
    }
  }

  Timer {
    id: tracker
    interval: 120
    running: root.isPlaying && popup.open
    repeat: true
    onTriggered: root.syncTrackPosition()
  }

  // brief volume hud feedback when scrolling over pill/cover or using arrow keys
  property bool volumeHudVisible: false
  property real volumeHudValue: 1.0
  Timer {
    id: volumeHudTimer
    interval: 1400
    onTriggered: root.volumeHudVisible = false
  }

  function fixCoverUrl(url) {
    let fixed = String(Theme.fixCoverUrl(url) || "").trim();
    if (!fixed) return "";
    // reject weird protocols from untrusted mpris players
    return /^(https?:|file:|qrc:|data:image\/)/i.test(fixed) ? fixed : "";
  }

  function formatTime(seconds) {
    return Theme.formatTime(Math.max(0, Number(seconds) || 0));
  }

  function adjustPlayerVolume(delta) {
    if (!root.player || !root.canControl || !(root.player.volumeSupported ?? false)) return;
    let cur = (root.player.volume !== undefined && !isNaN(root.player.volume)) ? root.player.volume : 1.0;
    // don't slam vlc/mpv down from 1.4 to 1.0 just because you nudged it down by 0.05
    let ceiling = delta < 0 ? Math.max(1.0, cur) : 1.0;
    let next = Math.max(0.0, Math.min(ceiling, Math.round((cur + delta) * 100) / 100));
    try {
      root.player.volume = next;
      root.volumeHudValue = next;
      root.volumeHudVisible = true;
      volumeHudTimer.restart();
    } catch (e) {}
  }

  function seekBy(offsetSec) {
    if (!root.canSeekTrack) return;
    let target = Math.max(0, Math.min(root.player.length, root.trackPosition + offsetSec));
    try {
      root.player.position = target;
      root.trackPosition = target;
    } catch (e) {}
  }

  // detached fallback launcher (nixos bins -> .desktop -> flatpak) so quickshell never adopts gui apps
  function runPlayer(appId) {
    let app = musicApps.find(a => a.id === appId || a.bin === appId) ?? root.selectedApp;
    let target = appId || app?.id || "";
    if (!target) return;

    if (target.endsWith(".desktop")) {
      Quickshell.execDetached(["gtk-launch", "--", target]);
      return;
    }
    if (!target.includes(".")) {
      Quickshell.execDetached([target]);
      return;
    }

    let bin = app?.bin || "";
    Quickshell.execDetached([
      "sh", "-c",
      'if [ -n "$1" ] && command -v "$1" >/dev/null 2>&1; then exec "$1"; ' +
      'elif command -v gtk-launch >/dev/null 2>&1 && gtk-launch "$2.desktop" >/dev/null 2>&1; then exit 0; ' +
      'elif command -v flatpak >/dev/null 2>&1; then exec flatpak run "$2"; fi',
      "--", bin, target
    ]);
  }

  function togglePlayback() {
    if (!root.player || !root.canControl) return;
    if (root.player.canTogglePlaying) root.player.togglePlaying();
    else if (root.isPlaying && root.player.canPause) root.player.pause();
    else if (!root.isPlaying && root.player.canPlay) root.player.play();
  }

  function cycleLoopState() {
    if (!root.player || !root.canControl || !root.player.loopSupported) return;
    let cur = root.player.loopState;
    if (cur === MprisLoopState.None) root.player.loopState = MprisLoopState.Playlist;
    else if (cur === MprisLoopState.Playlist) root.player.loopState = MprisLoopState.Track;
    else root.player.loopState = MprisLoopState.None;
  }

  function raiseCurrentPlayer() {
    if (root.canRaisePlayer) {
      try { root.player.raise(); } catch (e) {}
    }
  }

  function setPlaybackSpeed(rateVal) {
    if (!root.player || !root.canChangeRate) return;
    let minR = root.player.minRate ?? 0.25;
    let maxR = root.player.maxRate ?? 2.0;
    let r = Math.max(minR, Math.min(maxR, Number(rateVal) || 1.0));
    try { root.player.rate = r; } catch (e) {}
  }

  property string activeTab: "player" // "player" | "lyrics"
  property string lyricsSource: "none" // "custom" | "sidecar" | "lrclib" | "file" | "none"
  property string lyricsPath: ""
  property string lyricsRaw: ""
  property bool lyricsLoading: false
  property bool isEditingLyrics: false
  property bool showLyricsPicker: false
  property string pickerCwd: ""
  property var pickerEntries: []
  property bool pickerLoadedOnce: false
  property string lyricsStatusMsg: ""
  property string lastLyricsTrackKey: ""
  property bool lyricsManualHold: false

  // request tracking so rapid skips never let old python runs stomp new tracks
  property int _lyricsReqId: 0
  property int _activeReqId: 0
  property string _activeReqOp: ""
  property string _activeReqTrackKey: ""

  readonly property string lyricsScript: decodeURIComponent(Qt.resolvedUrl("../scripts/lyrics.py").toString().replace(/^file:\/\//, ""))
  readonly property string currentTrackKey: JSON.stringify([root.cleanArtist, root.cleanTitle])

  readonly property var parsedLrc: parseLrcContent(lyricsRaw)
  readonly property int activeLrcIndex: {
    if (!parsedLrc || !parsedLrc.timed || !parsedLrc.lines || parsedLrc.lines.length === 0) return -1;
    let pos = root.trackPosition + 0.15;
    let active = -1;
    for (let i = 0; i < parsedLrc.lines.length; i++) {
      if (parsedLrc.lines[i].time <= pos) active = i;
      else break;
    }
    return active;
  }

  // debounce track changes slightly because firefox/spotify love streaming title before artist
  Timer {
    id: lyricsDebounceTimer
    interval: 220
    onTriggered: {
      if (popup.open && root.activeTab === "lyrics" && root.hasTrack) {
        root.loadLyrics(false);
      }
    }
  }

  Timer {
    id: lyricsManualTimer
    interval: 4500
    onTriggered: root.lyricsManualHold = false
  }

  function markManualLyricsScroll() {
    if (!root.parsedLrc.timed) return;
    root.lyricsManualHold = true;
    lyricsManualTimer.restart();
  }

  onCurrentTrackKeyChanged: {
    root.isEditingLyrics = false;
    root.showLyricsPicker = false;
    root.lyricsManualHold = false;
    lyricsManualTimer.stop();
    lyricsDebounceTimer.stop();
    root.syncTrackPosition();

    // kill any stale request from the old track right away
    root._lyricsReqId += 1;
    lyricsProc.running = false;
    root.lyricsLoading = false;

    if (popup.open && root.activeTab === "lyrics" && root.hasTrack) {
      lyricsDebounceTimer.restart();
    } else {
      root.lastLyricsTrackKey = "";
      root.lyricsSource = "none";
      root.lyricsPath = "";
      root.lyricsRaw = "";
    }
  }

  function parseLrcContent(raw) {
    let s = (raw || "").replace(/\r\n?/g, "\n");
    if (!s.trim()) return { timed: false, lines: [] };
    let rows = s.split("\n");
    let timedLines = [];
    let plainLines = [];
    let offsetSec = 0;
    const tagRe = /\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]/g;
    const inlineTagRe = /<\d{1,3}:\d{1,2}(?:[.:]\d{1,3})?>/g;

    for (let i = 0; i < rows.length; i++) {
      let line = rows[i];
      let trimmed = line.trim();

      let offMatch = /^\[offset:\s*([+-]?\d+)\s*\]$/i.exec(trimmed);
      if (offMatch) {
        offsetSec = parseInt(offMatch[1], 10) / 1000.0;
        continue;
      }

      let tags = [];
      let m;
      tagRe.lastIndex = 0;
      while ((m = tagRe.exec(line)) !== null) {
        let mins = parseInt(m[1], 10);
        let secs = parseInt(m[2], 10);
        let frac = m[3] ? parseInt(m[3].padEnd(3, "0").slice(0, 3), 10) : 0;
        tags.push(mins * 60 + secs + frac / 1000.0);
      }

      let txt = line.replace(tagRe, "").replace(inlineTagRe, "").trim();
      if (tags.length > 0) {
        for (let j = 0; j < tags.length; j++) {
          let t = Math.max(0, tags[j] - offsetSec);
          // keep empty timestamps as subtle breaks so the last lyric doesn't stay lit through a solo
          timedLines.push({ time: t, text: txt || "♪", isBreak: txt === "" });
        }
      } else if (!/^\[(ar|ti|al|au|length|by|offset|re|ve):/i.test(trimmed)) {
        plainLines.push({ time: -1, text: line, isBreak: trimmed === "" });
      }
    }

    if (timedLines.length > 0) {
      timedLines.sort((a, b) => a.time - b.time);
      return { timed: true, lines: timedLines };
    }
    return { timed: false, lines: plainLines };
  }

  function flashLyricsStatus(msg) { root.lyricsStatusMsg = msg; lyricsStatusTimer.restart(); }

  function _startLyricsProc(op, args) {
    root._lyricsReqId += 1;
    root._activeReqId = root._lyricsReqId;
    root._activeReqOp = op;
    root._activeReqTrackKey = root.currentTrackKey;
    root.lyricsLoading = true;
    lyricsProc.running = false;
    lyricsProc.command = ["python3", root.lyricsScript].concat(args);
    lyricsProc.running = true;
  }

  function ensureLyricsLoaded() {
    if (!root.hasTrack) return;
    if (root.lastLyricsTrackKey !== root.currentTrackKey || (root.lyricsRaw === "" && root.lyricsSource === "none")) {
      loadLyrics(false);
    }
  }

  function loadLyrics(forceOnline) {
    if (!root.hasTrack) {
      root.lyricsRaw = "";
      root.lyricsSource = "none";
      root.lyricsPath = "";
      return;
    }
    let rawUrl = root.player?.metadata?.["xesam:url"] ? String(root.player.metadata["xesam:url"]) : "";
    let trackUrl = /^(https?:|file:)/i.test(rawUrl) ? rawUrl : "";
    root.lastLyricsTrackKey = root.currentTrackKey;
    _startLyricsProc("lookup", ["lookup", root.cleanArtist, root.cleanTitle, trackUrl, forceOnline ? "1" : "0"]);
  }

  function saveCustomLyrics(rawText) {
    if (!root.hasTrack) return;
    root.isEditingLyrics = false;
    _startLyricsProc("save", ["save", root.cleanArtist, root.cleanTitle, rawText || ""]);
  }

  function clearCustomLyrics() {
    if (!root.hasTrack) return;
    _startLyricsProc("delete", ["delete", root.cleanArtist, root.cleanTitle]);
  }

  function browseLyricsDir(dirPath) {
    pickerProc.running = false;
    pickerProc.command = ["python3", root.lyricsScript, "browse", dirPath || ""];
    pickerProc.running = true;
  }

  function loadLyricsFile(filePath) {
    if (!filePath) return;
    root.showLyricsPicker = false;
    root.isEditingLyrics = false;
    root.lastLyricsTrackKey = root.currentTrackKey;
    _startLyricsProc("read", ["read", filePath]);
  }

  function insertCurrentTimestamp() {
    let sec = Math.max(0, root.trackPosition);
    let mins = Math.floor(sec / 60);
    let rem = sec - (mins * 60);
    let whole = Math.floor(rem);
    let centis = Math.floor((rem - whole) * 100);
    let pad2 = (n) => (n < 10 ? "0" : "") + n;
    let tag = "[" + pad2(mins) + ":" + pad2(whole) + "." + pad2(centis) + "] ";
    let pos = lyricsEditorInput.cursorPosition;
    lyricsEditorInput.insert(pos, tag);
    lyricsEditorInput.forceActiveFocus();
  }

  Timer { id: lyricsStatusTimer; interval: 2200; onTriggered: root.lyricsStatusMsg = "" }

  Process {
    id: lyricsProc
    stdout: StdioCollector {
      onStreamFinished: {
        if (root._activeReqId !== root._lyricsReqId) return;
        if (root._activeReqOp === "delete") return;
        if (root._activeReqOp !== "read" && root._activeReqTrackKey !== root.currentTrackKey) return;

        let kv = ConfFmt.parseFlatConf(text || "");
        root.lyricsSource = kv.source ? ConfFmt.unescapeField(kv.source) : "none";
        root.lyricsPath = kv.path ? ConfFmt.unescapeField(kv.path) : "";
        if (kv.content !== undefined) {
          root.lyricsRaw = ConfFmt.unescapeField(kv.content);
        } else if (root._activeReqOp !== "save") {
          root.lyricsRaw = "";
        }
        root.lyricsLoading = false;
      }
    }
    onExited: (code) => {
      if (root._activeReqId !== root._lyricsReqId) return;
      if (root._activeReqOp === "delete") {
        if (code === 0) {
          root.flashLyricsStatus("removed custom override");
          Qt.callLater(() => root.loadLyrics(true));
        } else {
          root.flashLyricsStatus("failed to remove override");
          root.lyricsLoading = false;
        }
        return;
      }
      if (code !== 0) {
        root.flashLyricsStatus("lyrics error");
      } else if (root._activeReqOp === "save") {
        root.flashLyricsStatus("saved custom .lrc");
      } else if (root._activeReqOp === "read") {
        root.flashLyricsStatus("loaded local file");
      }
      root.lyricsLoading = false;
    }
  }

  Process {
    id: pickerProc
    stdout: StdioCollector {
      onStreamFinished: {
        let kv = ConfFmt.parseFlatConf(text || "");
        if (kv.cwd) root.pickerCwd = ConfFmt.unescapeField(kv.cwd);
        root.pickerEntries = ConfFmt.parseRecords(text || "", "entry");
        root.pickerLoadedOnce = true;
      }
    }
    onExited: (code) => {
      if (code !== 0) {
        root.pickerEntries = [];
        root.pickerLoadedOnce = true;
        root.flashLyricsStatus("folder unreadable");
      }
    }
  }

  function syncAnchor() {
    const coords = root.mapToItem(null, 0, 0);
    if (Theme.isVertical) popup.targetRelativeY = coords.y + (root.height / 2);
    else popup.targetRelativeX = coords.x + (root.width / 2);
  }

  Row {
    id: row
    spacing: Theme.widgetSpacing + 2
    anchors.centerIn: parent

    Text {
      id: barIcon
      anchors.verticalCenter: parent.verticalCenter
      text: root.isPlaying
        ? (Theme.iconSet === "kaomoji" ? Theme.kaoJam : Theme.iconMusic)
        : (root.hasActiveMedia ? Theme.iconPause : Theme.iconMusic)
      font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
      font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
      font.weight: Theme.isTextIconSet ? Theme.fontWeightBold : Theme.fontWeightRegular
      color: root.isPlaying ? root.artAccent : Theme.textSecondary
      Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
    }

    Text {
      anchors.verticalCenter: parent.verticalCenter
      visible: !Theme.isVertical && !root.isCollapsed
      textFormat: Text.PlainText
      text: {
        if (root.hasActiveMedia) {
          let artist = root.cleanArtist ? root.cleanArtist + " - " : "";
          let title = root.cleanTitle || (root.player?.identity || "playing");
          return (artist + title).toLowerCase();
        }
        return npMouse.containsMouse
          ? Theme.getFlavor("media_quiet", Theme.getVibe(Theme.kaoShrug + " nothing playing rn", "nothing playing rn", "nothing playing"))
          : Theme.getFlavor("media_quiet", Theme.getVibe(Theme.kaoEmpty + " quiet", "quiet", "quiet"));
      }
      font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
      font.weight: Theme.fontWeightRegular
      font.pixelSize: Theme.fontSizeSm
      color: root.hasActiveMedia ? Theme.textPrimary : Theme.textSecondary
      elide: Text.ElideRight
      width: Math.min(implicitWidth, root.compactMode ? 100 : 170)
    }

    // mini bar equalizer (4 bands from pipewire fft, flat on pause/silence)
    Row {
      visible: root.hasActiveMedia && (Settings?.mediaWaveVisualizer ?? true) && !Theme.isVertical && !root.isCollapsed
      anchors.verticalCenter: parent.verticalCenter
      spacing: 2
      height: 12

      Repeater {
        model: 4
        Rectangle {
          required property int index
          readonly property real bandEnergy: {
            if (!root.isPlaying) return 0;
            let b = (root.spectrumBands && root.spectrumBands.length === 24)
              ? Math.max(root.spectrumBands[index * 6 + 1] ?? 0, root.spectrumBands[index * 6 + 3] ?? 0)
              : 0;
            if (b > 0.01) return b;
            let p = (typeof peakMonitor !== "undefined" && peakMonitor.peak !== undefined) ? peakMonitor.peak : 0;
            return p > 0.01 ? p : 0;
          }
          width: 2
          radius: root.isSharp ? 0 : 1
          color: root.artAccent
          anchors.verticalCenter: parent.verticalCenter
          height: (!root.isPlaying || bandEnergy <= 0.01) ? 2 : Math.max(3, Math.min(12, Math.round(2 + bandEnergy * 10)))
          Behavior on height { NumberAnimation { duration: 75; easing.type: Theme.animColorEasing } }
        }
      }
    }
  }

  HoverFlyoutHandler {
    popup: popup
    mouseArea: npMouse
    updatePos: () => root.syncAnchor()
  }

  MouseArea {
    id: npMouse
    anchors.fill: parent
    hoverEnabled: true; cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onClicked: (mouse) => {
      if (mouse.button === Qt.LeftButton) {
        root.syncAnchor();
        if (!popup.open) { popup.pinned = true; popup.open = true; }
        else if (!popup.pinned) popup.pinned = true;
        else { popup.pinned = false; popup.open = false; }
      } else if (mouse.button === Qt.RightButton) {
        if (root.player?.canGoNext) root.player.next();
      } else if (mouse.button === Qt.MiddleButton) {
        root.togglePlayback();
      }
    }

    onWheel: (wheel) => {
      if (wheel.angleDelta.y === 0) return;
      root.adjustPlayerVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
    }
  }

  Connections {
    target: Settings
    function onRequestMediaToggle() {
      root.syncAnchor();
      if (popup.open) { popup.pinned = false; popup.open = false; }
      else { popup.pinned = true; popup.open = true; }
    }
    function onRequestMediaOpen() {
      root.syncAnchor();
      popup.pinned = true;
      popup.open = true;
    }
    function onRequestMediaClose() {
      popup.pinned = false;
      popup.open = false;
    }
  }

  PopupPanel {
    id: popup
    // only grab keyboard focus when explicitly pinned or editing lyrics (never on passive hover!)
    wantsFocus: popup.open && (popup.pinned || (root.activeTab === "lyrics" && root.isEditingLyrics))
    cardWidth: 412
    cardHeight: Math.max(Theme.popupMinHeight, Math.min(Theme.popupMaxHeight, mediaContentLayout.implicitHeight + (Theme.popupPadding * 2)))
    onOpenChanged: {
      if (!open) {
        root.dropdownOpen = false;
        root.isEditingLyrics = false;
        root.showLyricsPicker = false;
        root.lyricsManualHold = false;
        lyricsManualTimer.stop();
        lyricsDebounceTimer.stop();
      } else {
        root.syncAnchor();
        root.syncTrackPosition();
        if (root.activeTab === "lyrics") {
          root.ensureLyricsLoaded();
          Qt.callLater(() => lyricsReaderBox.scrollToActive(false, true));
        }
        if (popup.pinned && !root.isEditingLyrics) {
          Qt.callLater(() => mediaContentLayout.forceActiveFocus());
        }
      }
    }

    content: ColumnLayout {
      id: mediaContentLayout
      anchors.fill: parent
      spacing: Theme.popupSpacing
      focus: popup.open && !(root.activeTab === "lyrics" && root.isEditingLyrics)

      Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Escape) {
          if (root.showLyricsPicker) root.showLyricsPicker = false;
          else if (root.isEditingLyrics) {
            root.isEditingLyrics = false;
            if (popup.pinned) Qt.callLater(() => mediaContentLayout.forceActiveFocus());
          } else {
            popup.pinned = false;
            popup.open = false;
          }
          event.accepted = true;
          return;
        }

        // don't hijack typing while editing lyrics
        if (root.activeTab === "lyrics" && root.isEditingLyrics) return;

        if (event.key === Qt.Key_Space) {
          root.togglePlayback();
          event.accepted = true;
        } else if (event.key === Qt.Key_Left) {
          if (event.modifiers & Qt.ShiftModifier) {
            if (root.player?.canGoPrevious) root.player.previous();
          } else {
            root.seekBy(-5);
          }
          event.accepted = true;
        } else if (event.key === Qt.Key_Right) {
          if (event.modifiers & Qt.ShiftModifier) {
            if (root.player?.canGoNext) root.player.next();
          } else {
            root.seekBy(5);
          }
          event.accepted = true;
        } else if (event.key === Qt.Key_Up) {
          root.adjustPlayerVolume(0.05);
          event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
          root.adjustPlayerVolume(-0.05);
          event.accepted = true;
        } else if (event.key === Qt.Key_Tab) {
          root.activeTab = root.activeTab === "player" ? "lyrics" : "player";
          if (root.activeTab === "lyrics") {
            root.ensureLyricsLoaded();
            Qt.callLater(() => lyricsReaderBox.scrollToActive(false, true));
          } else {
            root.isEditingLyrics = false;
            root.showLyricsPicker = false;
          }
          event.accepted = true;
        }
      }

      // Header + Connected View Tabs + Player Switcher Pill
      RowLayout {
        Layout.fillWidth: true
        spacing: 6

        RowLayout {
          Layout.fillWidth: true
          spacing: 8

          Rectangle {
            Layout.preferredWidth: 34
            Layout.preferredHeight: 34
            radius: root.isSharp ? 0 : (root.isPlaying ? 10 : 17)
            color: root.isPlaying ? Theme.alpha(root.artAccent, 0.22) : root.surfaceTier(2)
            border.color: Theme.isOutlined ? (root.isPlaying ? root.artAccent : Theme.widgetBorder) : "transparent"
            border.width: Theme.isOutlined ? 1 : 0

            Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
            Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            Text {
              anchors.centerIn: parent
              text: Theme.iconMusic
              font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
              font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
              color: root.isPlaying ? root.artAccent : Theme.textSecondary
            }
          }

          ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            RowLayout {
              Layout.fillWidth: true
              spacing: 6
              Text {
                text: root.isPlaying && Theme.iconSet === "kaomoji" ? "media " + Theme.kaoDJ : "media"
                font.family: Theme.fontDisplay; font.variableAxes: Theme.displayAxes
                font.pixelSize: Theme.fontSizeMd; font.weight: Theme.fontWeightBold
                color: Theme.textPrimary
              }
              Rectangle {
                visible: root.hasActiveMedia
                Layout.preferredWidth: 6; Layout.preferredHeight: 6
                radius: root.pillR(height)
                color: root.isPlaying ? root.artAccent : Theme.textSecondary
                opacity: root.isPlaying ? 1.0 : 0.45
                SequentialAnimation on opacity {
                  running: root.isPlaying && popup.open
                  loops: Animation.Infinite
                  NumberAnimation { from: 1.0; to: 0.35; duration: 900; easing.type: Easing.InOutSine }
                  NumberAnimation { from: 0.35; to: 1.0; duration: 900; easing.type: Easing.InOutSine }
                }
              }
            }

            Text {
              text: !root.hasActiveMedia
                ? "no active mpris player"
                : (root.isPlaying ? "playing live stream" : "playback paused")
              font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
              font.pixelSize: 10
              color: Theme.textSecondary
              elide: Text.ElideRight
              Layout.fillWidth: true
            }
          }
        }

        // Connected Player / Lyrics Tabs (uses dynamic artAccent)
        Row {
          spacing: Theme.connectedGap

          Repeater {
            model: [{ id: "player", label: "player" }, { id: "lyrics", label: "lyrics" }]
            delegate: Rectangle {
              required property var modelData
              required property int index
              readonly property bool isCur: root.activeTab === modelData.id
              readonly property real outerR: root.pillR(26)
              readonly property real seamR: root.isSharp ? 0 : Math.min(outerR, 5)
              readonly property real lR: (isCur || index === 0) ? outerR : seamR
              readonly property real rR: (isCur || index === 1) ? outerR : seamR

              height: 26
              implicitWidth: tTxt.implicitWidth + 16
              topLeftRadius: lR; bottomLeftRadius: lR
              topRightRadius: rR; bottomRightRadius: rR
              color: isCur ? root.artAccent : (tMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2))
              border.color: Theme.isOutlined ? (isCur ? root.artAccent : Theme.widgetBorder) : "transparent"
              border.width: Theme.isOutlined ? 1 : 0

              Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

              Text {
                id: tTxt
                anchors.centerIn: parent; text: modelData.label
                font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
                font.pixelSize: 10; font.weight: isCur ? Theme.fontWeightBold : Theme.fontWeightMedium
                color: isCur ? root.onArtAccent : Theme.textSecondary
              }

              MouseArea {
                id: tMouse
                anchors.fill: parent
                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                  root.activeTab = modelData.id;
                  if (modelData.id === "lyrics") {
                    root.ensureLyricsLoaded();
                    Qt.callLater(() => lyricsReaderBox.scrollToActive(false, true));
                  } else {
                    root.isEditingLyrics = false;
                    root.showLyricsPicker = false;
                  }
                }
              }
            }
          }
        }

        // left-click cycles players (or raises if only 1 player), right/middle-click raises current player
        Rectangle {
          visible: root.activeList.length > 0
          readonly property bool interactive: root.activeList.length > 1 || root.canRaisePlayer
          radius: root.pillR(26)
          color: (interactive && switchHover.containsMouse) ? root.surfaceTier(3) : root.surfaceTier(2)
          border.color: (interactive && switchHover.containsMouse)
            ? Theme.alpha(root.artAccent, 0.5)
            : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
          border.width: ((interactive && switchHover.containsMouse) || Theme.isOutlined) ? 1 : 0
          implicitWidth: Math.min(126, switchRow.implicitWidth + 16)
          implicitHeight: 26

          Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
          Behavior on border.color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

          RowLayout {
            id: switchRow
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 14)
            spacing: 4

            Text {
              textFormat: Text.PlainText
              text: (root.player?.identity || "player").toLowerCase()
              font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
              font.pixelSize: Theme.fontSizeXs; font.weight: Theme.monoWeightBold
              color: root.artAccent
              elide: Text.ElideRight
              Layout.fillWidth: true
            }

            Text {
              visible: root.activeList.length > 1
              text: (root.currentPlayerIdx + 1) + "/" + root.activeList.length
              font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
              font.features: ({ "tnum": 1 })
              font.weight: Theme.monoWeightRegular
              font.pixelSize: Theme.fontSizeXs
              color: Theme.textSecondary
            }

            Text {
              visible: root.activeList.length > 1
              text: Theme.iconChevronRight
              font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
              font.pixelSize: Theme.fontSizeXs
              color: Theme.textSecondary
            }
          }

          MouseArea {
            id: switchHover
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: parent.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: parent.interactive
            onClicked: (mouse) => {
              if (mouse.button === Qt.LeftButton && root.activeList.length > 1) {
                let next = root.activeList[(root.currentPlayerIdx + 1) % root.activeList.length];
                root.manualPlayerBus = root.playerKey(next);
              } else {
                root.raiseCurrentPlayer();
              }
            }
          }
        }

        IconButton {
          icon: Theme.iconClose
          iconSize: Theme.fontSizeXs
          tooltip: "close panel"
          onClicked: { popup.pinned = false; popup.open = false; }
        }
      }

      // Active Playback Section
      ColumnLayout {
        Layout.fillWidth: true
        spacing: 12
        visible: root.activeTab === "player" && root.hasActiveMedia

        // Hero Album Art Card with Concentric Corners
        ClippingRectangle {
          id: heroCard
          Layout.fillWidth: true
          implicitHeight: Math.max(114, heroRow.implicitHeight + 20)
          radius: root.cardOuterR
          color: Theme.blend(root.surfaceTier(1), root.artAccent, root.isPlaying ? 0.14 : 0.04)
          border.color: Theme.isOutlined ? (root.isPlaying ? Theme.alpha(root.artAccent, 0.55) : Theme.cardBorder) : "transparent"
          border.width: Theme.isOutlined ? 1 : 0

          Behavior on color { ColorAnimation { duration: Theme.effectsDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsDefault } }

          // subtle top glass highlight
          Rectangle {
            visible: Theme.isGlass
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: 1; color: Theme.glassHighlight; z: 3
          }

          // soft diagonal accent sheen behind the cover
          Rectangle {
            anchors.fill: parent
            opacity: root.isPlaying ? 0.18 : 0.05
            Behavior on opacity { NumberAnimation { duration: Theme.effectsSlowDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsSlow } }
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0.0; color: root.artAccent }
              GradientStop { position: 0.65; color: "transparent" }
            }
          }

          // 24-band backdrop visualizer / EQ (gated so invisible bars never burn cpu)
          RowLayout {
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.leftMargin: 10; anchors.rightMargin: 10
            height: 48; spacing: 3
            visible: Settings?.mediaWaveVisualizer ?? true
            opacity: root.isPlaying ? 0.26 : 0.08
            Behavior on opacity { NumberAnimation { duration: Theme.effectsDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsDefault } }

            Repeater {
              model: 24
              Rectangle {
                required property int index
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignBottom
                radius: root.isSharp ? 0 : 2
                readonly property bool animActive: popup.open && root.activeTab === "player" && root.isPlaying
                readonly property real bandVal: (!animActive || !root.spectrumBands || root.spectrumBands.length !== 24)
                  ? 0.0
                  : ((root.spectrumBands[index] ?? 0) > 0.008 ? root.spectrumBands[index] : 0.0)
                height: (!animActive || bandVal <= 0.008) ? 3 : Math.max(3, Math.min(46, Math.round(3 + bandVal * 43)))
                color: bandVal > 0.62 ? Theme.tertiary : root.artAccent
                Behavior on height { NumberAnimation { duration: 75; easing.type: Theme.animColorEasing } }
              }
            }
          }

          RowLayout {
            id: heroRow
            anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 10; spacing: 14

            ClippingRectangle {
              Layout.preferredWidth: 94; Layout.preferredHeight: 94
              radius: root.heroArtR
              color: root.surfaceTier(2)
              border.color: Theme.isOutlined ? (root.isPlaying ? Theme.alpha(root.artAccent, 0.5) : Theme.widgetBorder) : "transparent"
              border.width: Theme.isOutlined ? 1 : 0

              Image {
                id: coverImage
                anchors.fill: parent
                source: root.localQuantizerArtUrl
                // players like mpd/amberol overwrite a fixed /tmp/cover.jpg, so skip cache on file://
                cache: !String(source).startsWith("file:")
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                opacity: status === Image.Ready && source !== "" ? 1.0 : 0.0
                scale: coverMouse.containsMouse ? 1.06 : 1.0
                Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              }

              Text {
                anchors.centerIn: parent
                text: Theme.iconSet === "kaomoji" ? Theme.kaoMusic : Theme.iconMusic
                font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeMd : Theme.fontSizeTitle
                color: root.artAccent
                visible: coverImage.status !== Image.Ready
              }

              Rectangle {
                anchors.fill: parent
                color: Theme.alpha(Theme.scrim, coverMouse.containsMouse ? 0.48 : 0.0)
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                  anchors.centerIn: parent
                  opacity: coverMouse.containsMouse ? 1.0 : 0.0
                  scale: coverMouse.containsMouse ? 1.0 : 0.78
                  text: root.isPlaying ? Theme.iconPause : Theme.iconPlay
                  font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                  font.pixelSize: Theme.fontSizeLg
                  color: Theme.on_surface
                  Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                  Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                }
              }

              MouseArea {
                id: coverMouse
                anchors.fill: parent
                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.togglePlayback()
                onWheel: (wheel) => {
                  if (wheel.angleDelta.y === 0) return;
                  root.adjustPlayerVolume(wheel.angleDelta.y > 0 ? 0.05 : -0.05);
                }
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              Layout.alignment: Qt.AlignVCenter
              spacing: 3

              Text {
                textFormat: Text.PlainText
                text: (root.cleanTitle || (root.player?.identity || "untitled stream")).toLowerCase()
                font.family: Theme.fontDisplay; font.variableAxes: Theme.displayAxes
                font.pixelSize: Theme.fontSizeLg; font.weight: Theme.fontWeightBold
                color: Theme.textPrimary; Layout.fillWidth: true
                elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap
              }

              Text {
                textFormat: Text.PlainText
                text: (root.cleanArtist || (root.hasTrack ? "unknown artist" : "live audio")).toLowerCase()
                font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
                font.pixelSize: Theme.fontSizeSm; font.weight: Theme.fontWeightDemiBold
                color: root.artAccent; Layout.fillWidth: true; elide: Text.ElideRight
                Behavior on color { ColorAnimation { duration: Theme.effectsDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsDefault } }
              }

              Text {
                textFormat: Text.PlainText
                text: root.cleanAlbum.toLowerCase()
                font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
                font.weight: Theme.fontWeightRegular; font.pixelSize: Theme.fontSizeXs
                color: Theme.textSecondary; Layout.fillWidth: true; elide: Text.ElideRight
                visible: text !== ""
              }

              Text {
                visible: root.isPlaying && (((Settings?.flavorMode ?? "actions") !== "off") || Theme.iconSet === "kaomoji")
                textFormat: Text.PlainText
                text: Theme.getFlavor("media_playing", Theme.getVibe(Theme.kaoVibe + " vibing", "", ""))
                font.family: Theme.fontVibe; font.variableAxes: Theme.sansAxes
                font.weight: Theme.fontWeightRegular; font.pixelSize: Theme.fontSizeXs
                color: Theme.alpha(Theme.textSecondary, 0.85)
                Layout.fillWidth: true; Layout.topMargin: 2; elide: Text.ElideRight
              }
            }
          }

          // subtle floating volume toast when scrolling or pressing up/down
          Rectangle {
            anchors.top: parent.top; anchors.right: parent.right
            anchors.margins: 8
            height: 22
            implicitWidth: volHudRow.implicitWidth + 14
            radius: root.pillR(height)
            color: Theme.alpha(Theme.scrim, 0.72)
            opacity: root.volumeHudVisible ? 1.0 : 0.0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

            Row {
              id: volHudRow
              anchors.centerIn: parent
              spacing: 5

              Rectangle {
                width: 28; height: 4; radius: root.pillR(height)
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.alpha(Theme.on_surface, 0.25)
                Rectangle {
                  height: parent.height; radius: root.pillR(height)
                  width: Math.max(0, Math.min(parent.width, parent.width * Math.min(1.0, root.volumeHudValue)))
                  color: root.artAccent
                }
              }

              Text {
                text: Math.round(root.volumeHudValue * 100) + "%"
                font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
                font.features: ({ "tnum": 1 })
                font.pixelSize: 9; font.weight: Theme.monoWeightBold
                color: Theme.on_surface
              }
            }
          }
        }

        // Clean WavyProgress Seekbar + Tabular Timestamps
        ColumnLayout {
          Layout.fillWidth: true
          spacing: 2

          WavyProgress {
            id: progressTrack
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            primaryColor: root.artAccent
            trackColor: root.surfaceTier(3)
            from: 0
            to: (root.hasLength && root.player) ? root.player.length : 1
            value: (root.hasLength && root.player) ? Math.min(root.trackPosition, root.player.length) : 0
            playing: root.isPlaying && popup.open
            audioPeak: (typeof peakMonitor !== "undefined" && peakMonitor.peak !== undefined) ? peakMonitor.peak : 0.0
            interactive: root.canSeekTrack
            onSeekRequested: (pos) => {
              if (root.canSeekTrack) {
                root.player.position = pos;
                root.trackPosition = pos;
              }
            }
          }

          RowLayout {
            Layout.fillWidth: true
            Text {
              text: root.formatTime(root.trackPosition)
              font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
              font.features: ({ "tnum": 1 })
              font.weight: Theme.monoWeightRegular; font.pixelSize: Theme.fontSizeXs
              color: Theme.textSecondary
            }

            Item { Layout.fillWidth: true }

            // quiet reminder if player volume is turned way down or muted
            Text {
              visible: (root.player?.volumeSupported ?? false) && (root.player?.volume ?? 1.0) < 0.05
              text: "muted"
              font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
              font.weight: Theme.monoWeightBold; font.pixelSize: 9
              color: Theme.tertiary
              Layout.rightMargin: 6
            }

            Text {
              text: {
                if (!root.hasLength) return "live";
                if (root.showRemainingTime) {
                  return "-" + root.formatTime(Math.max(0, root.player.length - root.trackPosition));
                }
                return root.formatTime(root.player.length);
              }
              font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
              font.features: ({ "tnum": 1 })
              font.weight: root.hasLength ? Theme.monoWeightRegular : Theme.monoWeightBold
              font.pixelSize: Theme.fontSizeXs
              color: root.hasLength ? (remMouse.containsMouse ? Theme.textPrimary : Theme.textSecondary) : root.artAccent
              Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

              MouseArea {
                id: remMouse
                anchors.fill: parent; anchors.margins: -3
                hoverEnabled: root.hasLength
                enabled: root.hasLength
                cursorShape: root.hasLength ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.showRemainingTime = !root.showRemainingTime
              }
            }
          }
        }

        // Expressive Pill / Squircle Transport Dock (play/pause widens, neighbors respond)
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: 60
          radius: root.isSharp ? 0 : Math.min(Theme.radiusLgIncreased, Math.round(height / 2))
          color: root.surfaceTier(1)
          border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
          border.width: Theme.isOutlined ? 1 : 0

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 6

            // Shuffle toggle pill/squircle
            Rectangle {
              readonly property bool supported: root.canControl && (root.player?.shuffleSupported ?? false)
              readonly property bool active: root.player?.shuffle ?? false
              Layout.preferredWidth: 36; Layout.preferredHeight: 36
              radius: root.isSharp ? 0 : (active ? 11 : 18)
              opacity: supported ? 1.0 : 0.0; enabled: supported
              color: active ? Theme.alpha(root.artAccent, 0.22) : (shufMouse.containsMouse ? root.surfaceTier(3) : "transparent")
              scale: shufMouse.pressed ? 0.90 : 1.0

              Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

              Text {
                anchors.centerIn: parent; text: Theme.iconShuffle
                font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                color: parent.active ? root.artAccent : Theme.textSecondary
              }
              MouseArea {
                id: shufMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { if (root.player && root.canControl) root.player.shuffle = !root.player.shuffle; }
              }
            }

            Item { Layout.fillWidth: true }

            // Responsive Connected Cluster: prev | play/pause | next
            RowLayout {
              spacing: 4

              // Prev button (tucks slightly when play/pause widens)
              Rectangle {
                readonly property bool canPrev: root.canControl && (root.player?.canGoPrevious ?? false)
                readonly property real outerR: root.pillR(44)
                readonly property real seamR: root.isSharp ? 0 : (prevMouse.pressed ? outerR : (root.isPlaying ? 10 : 8))
                Layout.preferredWidth: root.isPlaying ? 44 : 52
                Layout.preferredHeight: 44
                topLeftRadius: outerR; bottomLeftRadius: outerR
                topRightRadius: seamR; bottomRightRadius: seamR
                opacity: canPrev ? 1.0 : 0.42
                color: prevMouse.pressed
                  ? root.artAccent
                  : (prevMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2))
                scale: prevMouse.pressed ? 0.94 : 1.0

                Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                  anchors.centerIn: parent
                  text: Theme.iconPrev
                  font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                  font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                  color: prevMouse.pressed ? root.onArtAccent : Theme.on_surface
                }
                MouseArea {
                  id: prevMouse; anchors.fill: parent; hoverEnabled: true
                  enabled: parent.canPrev
                  cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onClicked: root.player?.previous()
                }
              }

              // Hero Play/Pause morphing pill <-> squircle
              Rectangle {
                readonly property bool canPlayToggle: root.canControl && (
                  (root.player?.canTogglePlaying ?? false)
                  || (root.isPlaying ? (root.player?.canPause ?? false) : (root.player?.canPlay ?? false))
                )
                Layout.preferredWidth: root.isPlaying ? 84 : 62
                Layout.preferredHeight: 44
                radius: root.isSharp ? 0 : (root.isPlaying ? 14 : 22)
                opacity: canPlayToggle ? 1.0 : 0.45
                color: playMouse.pressed
                  ? Theme.statePress(root.artAccent, root.onArtAccent)
                  : (playMouse.containsMouse ? Theme.stateHover(root.artAccent, root.onArtAccent) : root.artAccent)
                scale: playMouse.pressed ? 0.94 : 1.0

                Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                  anchors.centerIn: parent
                  text: root.isPlaying ? Theme.iconPause : Theme.iconPlay
                  font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                  font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeSm : Theme.fontSizeXl
                  font.weight: Theme.fontWeightBold
                  color: root.onArtAccent
                }
                MouseArea {
                  id: playMouse; anchors.fill: parent; hoverEnabled: true
                  enabled: parent.canPlayToggle
                  cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onClicked: root.togglePlayback()
                }
              }

              // Next button (responds inversely with prev)
              Rectangle {
                readonly property bool canNext: root.canControl && (root.player?.canGoNext ?? false)
                readonly property real outerR: root.pillR(44)
                readonly property real seamR: root.isSharp ? 0 : (nextMouse.pressed ? outerR : (root.isPlaying ? 10 : 8))
                Layout.preferredWidth: root.isPlaying ? 44 : 52
                Layout.preferredHeight: 44
                topLeftRadius: seamR; bottomLeftRadius: seamR
                topRightRadius: outerR; bottomRightRadius: outerR
                opacity: canNext ? 1.0 : 0.42
                color: nextMouse.pressed
                  ? root.artAccent
                  : (nextMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2))
                scale: nextMouse.pressed ? 0.94 : 1.0

                Behavior on Layout.preferredWidth { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                  anchors.centerIn: parent
                  text: Theme.iconNext
                  font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                  font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeMd
                  color: nextMouse.pressed ? root.onArtAccent : Theme.on_surface
                }
                MouseArea {
                  id: nextMouse; anchors.fill: parent; hoverEnabled: true
                  enabled: parent.canNext
                  cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                  onClicked: root.player?.next()
                }
              }
            }

            Item { Layout.fillWidth: true }

            // Repeat toggle pill/squircle
            Rectangle {
              readonly property bool supported: root.canControl && (root.player?.loopSupported ?? false)
              readonly property bool active: (root.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
              Layout.preferredWidth: 36; Layout.preferredHeight: 36
              radius: root.isSharp ? 0 : (active ? 11 : 18)
              opacity: supported ? 1.0 : 0.0; enabled: supported
              color: active ? Theme.alpha(root.artAccent, 0.22) : (loopMouse.containsMouse ? root.surfaceTier(3) : "transparent")
              scale: loopMouse.pressed ? 0.90 : 1.0

              Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

              Text {
                anchors.centerIn: parent
                text: (root.player?.loopState === MprisLoopState.Track) ? Theme.iconRepeatOne : Theme.iconRepeat
                font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeXs : Theme.fontSizeSm
                color: parent.active ? root.artAccent : Theme.textSecondary
              }
              MouseArea {
                id: loopMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.cycleLoopState()
              }
            }
          }
        }

        // Connected Playback Speed Strip (hidden if player is locked at 1x)
        RowLayout {
          Layout.fillWidth: true
          spacing: 8
          visible: root.canChangeRate

          Text {
            text: "speed"
            font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
            font.weight: Theme.monoWeightRegular; font.pixelSize: 10; color: Theme.textSecondary
          }
          Item { Layout.fillWidth: true }

          Row {
            spacing: Theme.connectedGap

            Repeater {
              model: [0.75, 1.0, 1.25, 1.5, 2.0]
              delegate: Rectangle {
                required property real modelData
                required property int index
                readonly property bool inRange: modelData >= (root.player?.minRate ?? 0.25) - 0.01
                  && modelData <= (root.player?.maxRate ?? 2.0) + 0.01
                readonly property real curRate: root.player?.rate ?? 1.0
                readonly property bool isCur: Math.abs(curRate - modelData) < 0.04
                readonly property real outerR: root.pillR(24)
                readonly property real seamR: root.isSharp ? 0 : Math.min(outerR, 5)
                readonly property real lR: (isCur || index === 0) ? outerR : seamR
                readonly property real rR: (isCur || index === 4) ? outerR : seamR

                visible: inRange
                height: 24; implicitWidth: spdTxt.implicitWidth + 14
                topLeftRadius: lR; bottomLeftRadius: lR
                topRightRadius: rR; bottomRightRadius: rR
                color: isCur ? root.artAccent : (spdMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2))
                border.color: Theme.isOutlined ? (isCur ? root.artAccent : Theme.widgetBorder) : "transparent"
                border.width: Theme.isOutlined ? 1 : 0

                Behavior on topLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on bottomLeftRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on topRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on bottomRightRadius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                Text {
                  id: spdTxt; anchors.centerIn: parent
                  text: modelData === 1.0 ? "1x" : (modelData + "x")
                  font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
                  font.features: ({ "tnum": 1 })
                  font.pixelSize: 10
                  font.weight: isCur ? Theme.monoWeightBold : Theme.monoWeightMedium
                  color: isCur ? root.onArtAccent : Theme.textSecondary
                }
                MouseArea {
                  id: spdMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                  onClicked: root.setPlaybackSpeed(modelData)
                }
              }
            }
          }
        }
      }

      // Lyrics Tab View
      ColumnLayout {
        id: lyricsSection
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: 336
        Layout.maximumHeight: Math.max(200, Theme.popupMaxHeight - 86)
        spacing: 8
        visible: root.activeTab === "lyrics"

        RowLayout {
          Layout.fillWidth: true; spacing: 4

          Rectangle {
            Layout.preferredHeight: 24; implicitWidth: Math.min(132, srcTxt.implicitWidth + 14); radius: root.pillR(24)
            color: (root.lyricsSource === "custom" || root.lyricsStatusMsg !== "") ? Theme.alpha(root.artAccent, 0.22) : root.surfaceTier(2)

            Text {
              id: srcTxt
              anchors.centerIn: parent
              width: Math.min(implicitWidth, parent.width - 10)
              elide: Text.ElideRight
              text: {
                if (root.lyricsStatusMsg !== "") return root.lyricsStatusMsg;
                if (root.lyricsLoading) return "loading...";
                if (root.lyricsSource === "custom") return "custom .lrc";
                if (root.lyricsSource === "sidecar") return "sidecar .lrc";
                if (root.lyricsSource === "lrclib") return "lrclib.net";
                if (root.lyricsSource === "file") return "picked file";
                return "no lyrics";
              }
              font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
              font.pixelSize: 9; font.weight: Theme.monoWeightBold
              color: (root.lyricsSource === "custom" || root.lyricsStatusMsg !== "") ? root.artAccent : Theme.textSecondary
            }
          }

          Item { Layout.fillWidth: true }

          // static id model so clicking a button never nukes its own mousearea mid-click
          Repeater {
            model: ["pick", "edit", "fetch", "savequick", "clear"]

            delegate: Rectangle {
              required property string modelData
              readonly property bool btnVis: {
                if (modelData === "pick") return true;
                if (modelData === "edit" || modelData === "fetch") return root.hasTrack;
                if (modelData === "savequick") return root.hasTrack
                  && (root.lyricsSource === "file" || root.lyricsSource === "lrclib")
                  && root.lyricsRaw !== "" && !root.isEditingLyrics;
                if (modelData === "clear") return root.hasTrack && root.lyricsSource === "custom";
                return false;
              }
              readonly property bool btnActive: (modelData === "pick" && root.showLyricsPicker)
                || (modelData === "edit" && root.isEditingLyrics)
                || modelData === "savequick"
              readonly property string btnLabel: {
                if (modelData === "pick") return "pick .lrc";
                if (modelData === "edit") return root.isEditingLyrics ? "view" : "edit";
                if (modelData === "fetch") return "fetch";
                if (modelData === "savequick") return "save";
                return "reset";
              }

              visible: btnVis; height: 24; implicitWidth: lyrBtnTxt.implicitWidth + 14
              radius: root.isSharp ? 0 : (btnActive ? 8 : Math.round(height / 2))
              color: btnActive ? root.artAccent : (lyrBtnMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2))
              border.color: Theme.isOutlined ? (btnActive ? root.artAccent : Theme.widgetBorder) : "transparent"
              border.width: Theme.isOutlined ? 1 : 0

              Behavior on radius { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

              Text {
                id: lyrBtnTxt; anchors.centerIn: parent; text: parent.btnLabel
                font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes; font.pixelSize: 9
                font.weight: parent.btnActive ? Theme.monoWeightBold : Theme.monoWeightMedium
                color: parent.btnActive ? root.onArtAccent : Theme.textPrimary
              }

              MouseArea {
                id: lyrBtnMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (modelData === "pick") {
                    root.showLyricsPicker = !root.showLyricsPicker;
                    root.isEditingLyrics = false;
                    if (root.showLyricsPicker) root.browseLyricsDir(root.pickerCwd);
                  } else if (modelData === "edit") {
                    root.showLyricsPicker = false;
                    root.isEditingLyrics = !root.isEditingLyrics;
                    if (root.isEditingLyrics) {
                      lyricsEditorInput.text = root.lyricsRaw;
                      Qt.callLater(() => lyricsEditorInput.forceActiveFocus());
                    } else if (popup.pinned) {
                      Qt.callLater(() => mediaContentLayout.forceActiveFocus());
                    }
                  } else if (modelData === "fetch") {
                    root.showLyricsPicker = false; root.isEditingLyrics = false; root.loadLyrics(true);
                  } else if (modelData === "savequick") {
                    root.saveCustomLyrics(root.lyricsRaw);
                  } else if (modelData === "clear") {
                    root.clearCustomLyrics();
                  }
                }
              }
            }
          }
        }

        // built-in .lrc / .txt file picker
        Rectangle {
          visible: root.showLyricsPicker
          Layout.fillWidth: true; Layout.fillHeight: true
          radius: root.cardOuterR
          color: root.surfaceTier(1)
          border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
          border.width: Theme.isOutlined ? 1 : 0

          ColumnLayout {
            anchors.fill: parent; anchors.margins: 10; spacing: 8

            Row {
              Layout.fillWidth: true; spacing: Theme.connectedGap
              Repeater {
                model: [
                  { label: "saved", dir: (Quickshell.env("XDG_DATA_HOME") || ((Quickshell.env("HOME") || "") + "/.local/share")) + "/quickshell/lyrics" },
                  { label: "music", dir: (Quickshell.env("HOME") || "") + "/Music" },
                  { label: "dl", dir: (Quickshell.env("HOME") || "") + "/Downloads" },
                  { label: "home", dir: Quickshell.env("HOME") || "" }
                ]
                delegate: Rectangle {
                  required property var modelData
                  required property int index
                  readonly property real outerR: root.pillR(22)
                  readonly property real seamR: root.isSharp ? 0 : Math.min(outerR, 5)
                  height: 22; implicitWidth: dirQtxt.implicitWidth + 12
                  topLeftRadius: index === 0 ? outerR : seamR
                  bottomLeftRadius: index === 0 ? outerR : seamR
                  topRightRadius: index === 3 ? outerR : seamR
                  bottomRightRadius: index === 3 ? outerR : seamR
                  color: dirQMouse.containsMouse ? Theme.alpha(root.artAccent, 0.22) : root.surfaceTier(2)
                  Text {
                    id: dirQtxt; anchors.centerIn: parent; text: modelData.label
                    font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
                    font.weight: Theme.monoWeightRegular; font.pixelSize: 9; color: Theme.textPrimary
                  }
                  MouseArea {
                    id: dirQMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.browseLyricsDir(modelData.dir)
                  }
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              text: root.pickerCwd || "~"
              font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
              font.weight: Theme.monoWeightRegular; font.pixelSize: 9
              color: Theme.textSecondary; elide: Text.ElideMiddle; Layout.fillWidth: true
            }

            Item {
              Layout.fillWidth: true; Layout.fillHeight: true

              Text {
                anchors.centerIn: parent
                visible: root.pickerLoadedOnce && (!root.pickerEntries || root.pickerEntries.length === 0)
                text: "no .lrc / .txt files here"
                font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
                font.pixelSize: 10; color: Theme.textSecondary
              }

              ListView {
                anchors.fill: parent
                model: root.pickerEntries
                spacing: 3
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                  required property var modelData
                  readonly property bool isDir: modelData.isDir === "true" || modelData.isDir === true
                  width: ListView.view.width; height: 28
                  radius: root.isSharp ? 0 : Theme.innerRadius(root.cardOuterR, 10)
                  color: pickRowMouse.containsMouse ? root.surfaceTier(2) : "transparent"

                  RowLayout {
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 6
                    Text {
                      text: isDir ? Theme.iconFolder : Theme.iconNote
                      font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                      font.pixelSize: 12; color: isDir ? root.artAccent : Theme.textSecondary
                    }
                    Text {
                      textFormat: Text.PlainText; text: modelData.name
                      font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
                      font.weight: Theme.monoWeightRegular; font.pixelSize: 10
                      color: Theme.textPrimary; elide: Text.ElideMiddle; Layout.fillWidth: true
                    }
                  }
                  MouseArea {
                    id: pickRowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { if (isDir) root.browseLyricsDir(modelData.path); else root.loadLyricsFile(modelData.path); }
                  }
                }
              }
            }
          }
        }

        // inline editable lyrics buffer with cursor-follow & live timestamp helper
        Rectangle {
          visible: !root.showLyricsPicker && root.isEditingLyrics
          Layout.fillWidth: true; Layout.fillHeight: true
          radius: root.cardOuterR
          color: root.surfaceTier(1)
          border.color: lyricsEditorInput.activeFocus ? root.artAccent : (Theme.isOutlined ? Theme.cardBorder : "transparent")
          border.width: (lyricsEditorInput.activeFocus || Theme.isOutlined) ? 1 : 0

          ColumnLayout {
            anchors.fill: parent; anchors.margins: 10; spacing: 8

            Flickable {
              id: editFlick
              Layout.fillWidth: true; Layout.fillHeight: true
              contentWidth: width; contentHeight: Math.max(height, lyricsEditorInput.implicitHeight + 16)
              clip: true; boundsBehavior: Flickable.StopAtBounds

              TextEdit {
                id: lyricsEditorInput
                width: editFlick.width; height: Math.max(editFlick.height, implicitHeight)
                wrapMode: TextEdit.Wrap; textFormat: TextEdit.PlainText; selectByMouse: true
                font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
                font.weight: Theme.monoWeightRegular; font.pixelSize: 11
                color: Theme.textPrimary
                selectionColor: Theme.primary_container; selectedTextColor: Theme.on_primary_container

                // keep the caret visible when typing past the fold
                onCursorRectangleChanged: {
                  if (cursorRectangle.y < editFlick.contentY) {
                    editFlick.contentY = cursorRectangle.y;
                  } else if (cursorRectangle.y + cursorRectangle.height > editFlick.contentY + editFlick.height) {
                    editFlick.contentY = cursorRectangle.y + cursorRectangle.height - editFlick.height;
                  }
                }

                Keys.onEscapePressed: (event) => {
                  root.isEditingLyrics = false;
                  if (popup.pinned) Qt.callLater(() => mediaContentLayout.forceActiveFocus());
                  event.accepted = true;
                }
              }
            }

            RowLayout {
              Layout.fillWidth: true; spacing: 6

              // quick-stamp button for timing your own .lrc lines on the fly
              Rectangle {
                visible: root.hasActiveMedia
                Layout.preferredHeight: 28; implicitWidth: stampTxt.implicitWidth + 16; radius: root.pillR(28)
                color: stampMouse.containsMouse ? Theme.alpha(root.artAccent, 0.24) : root.surfaceTier(2)
                Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
                Text {
                  id: stampTxt; anchors.centerIn: parent
                  text: "+ " + root.formatTime(root.trackPosition)
                  font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
                  font.features: ({ "tnum": 1 })
                  font.weight: Theme.monoWeightBold; font.pixelSize: 9; color: root.artAccent
                }
                MouseArea {
                  id: stampMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                  onClicked: root.insertCurrentTimestamp()
                }
              }

              Item { Layout.fillWidth: true }

              Rectangle {
                Layout.preferredHeight: 28; implicitWidth: cnlTxt.implicitWidth + 18; radius: root.pillR(28)
                color: cnlMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2)
                Text {
                  id: cnlTxt; anchors.centerIn: parent; text: "cancel"
                  font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
                  font.weight: Theme.fontWeightRegular; font.pixelSize: 10; color: Theme.textPrimary
                }
                MouseArea {
                  id: cnlMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    root.isEditingLyrics = false;
                    if (popup.pinned) Qt.callLater(() => mediaContentLayout.forceActiveFocus());
                  }
                }
              }

              Rectangle {
                Layout.preferredHeight: 28; implicitWidth: savTxt.implicitWidth + 20; radius: root.pillR(28)
                color: savMouse.containsMouse ? Theme.stateHover(root.artAccent, root.onArtAccent) : root.artAccent
                Text {
                  id: savTxt; anchors.centerIn: parent; text: "save .lrc"
                  font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
                  font.pixelSize: 10; font.weight: Theme.fontWeightBold; color: root.onArtAccent
                }
                MouseArea {
                  id: savMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                  onClicked: root.saveCustomLyrics(lyricsEditorInput.text)
                }
              }
            }
          }
        }

        // synced / plain lyrics reader (virtualized listview so giant files don't freeze quickshell)
        Rectangle {
          id: lyricsReaderBox
          visible: !root.showLyricsPicker && !root.isEditingLyrics
          Layout.fillWidth: true; Layout.fillHeight: true
          radius: root.cardOuterR
          color: root.surfaceTier(1)
          border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
          border.width: Theme.isOutlined ? 1 : 0
          clip: true

          function scrollToActive(animate, force) {
            if (!force && (root.lyricsManualHold || lyricsScroller.moving || lyricsScroller.dragging)) return;
            if (root.activeTab !== "lyrics" || root.isEditingLyrics || root.showLyricsPicker) return;
            let idx = root.activeLrcIndex;
            if (idx < 0 || idx >= lyricsScroller.count) return;

            let item = lyricsScroller.itemAtIndex(idx);
            if (!item) {
              lyricsScroller.positionViewAtIndex(idx, ListView.Center);
              return;
            }
            let minY = -lyricsScroller.topMargin;
            let maxY = Math.max(minY, lyricsScroller.contentHeight - lyricsScroller.height + lyricsScroller.bottomMargin);
            let dest = Math.max(minY, Math.min(maxY, item.y - (lyricsScroller.height * 0.34)));
            lrcScrollAnim.stop();
            if (animate) {
              lrcScrollAnim.to = dest;
              lrcScrollAnim.start();
            } else {
              lyricsScroller.contentY = dest;
            }
          }

          Item {
            anchors.fill: parent
            visible: !root.hasTrack || root.lyricsLoading || root.parsedLrc.lines.length === 0

            Column {
              anchors.centerIn: parent; spacing: 10; width: parent.width - 32
              Text {
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: !root.hasTrack ? "no active track" : (root.lyricsLoading ? "looking up lyrics..." : "no lyrics found for this track")
                font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
                font.weight: Theme.fontWeightRegular; font.pixelSize: Theme.fontSizeSm
                color: Theme.textSecondary; wrapMode: Text.Wrap
              }
              Row {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                visible: root.hasTrack && !root.lyricsLoading

                Rectangle {
                  height: 28; implicitWidth: empPickTxt.implicitWidth + 18; radius: root.pillR(height)
                  color: empPickMouse.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2)
                  Text {
                    id: empPickTxt; anchors.centerIn: parent; text: "browse .lrc"
                    font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
                    font.weight: Theme.monoWeightRegular; font.pixelSize: 10; color: Theme.textPrimary
                  }
                  MouseArea {
                    id: empPickMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: { root.showLyricsPicker = true; root.browseLyricsDir(root.pickerCwd); }
                  }
                }

                Rectangle {
                  height: 28; implicitWidth: empWriteTxt.implicitWidth + 18; radius: root.pillR(height)
                  color: empWriteMouse.containsMouse ? Theme.stateHover(root.artAccent, root.onArtAccent) : root.artAccent
                  Text {
                    id: empWriteTxt; anchors.centerIn: parent; text: "write / paste"
                    font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
                    font.pixelSize: 10; font.weight: Theme.monoWeightBold; color: root.onArtAccent
                  }
                  MouseArea {
                    id: empWriteMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      root.isEditingLyrics = true;
                      lyricsEditorInput.text = root.lyricsRaw;
                      Qt.callLater(() => lyricsEditorInput.forceActiveFocus());
                    }
                  }
                }
              }
            }
          }

          NumberAnimation {
            id: lrcScrollAnim
            target: lyricsScroller
            property: "contentY"
            duration: Theme.spatialFastDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.motionSpatialFast
          }

          Connections {
            target: root
            function onActiveLrcIndexChanged() { lyricsReaderBox.scrollToActive(true, false); }
          }

          ListView {
            id: lyricsScroller
            anchors.fill: parent
            anchors.leftMargin: 10; anchors.rightMargin: 10
            visible: root.hasTrack && !root.lyricsLoading && root.parsedLrc.lines.length > 0
            model: root.parsedLrc.lines
            spacing: root.parsedLrc.timed ? 4 : 6
            topMargin: 14
            bottomMargin: 28
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            onDragStarted: root.markManualLyricsScroll()

            WheelHandler {
              onWheel: (event) => {
                event.accepted = false;
                root.markManualLyricsScroll();
              }
            }

            delegate: Rectangle {
              required property var modelData
              required property int index
              readonly property bool isCurrent: root.parsedLrc.timed && index === root.activeLrcIndex
              readonly property bool isPast: root.parsedLrc.timed && root.activeLrcIndex > index
              readonly property bool isBreak: Boolean(modelData.isBreak)
              width: ListView.view.width
              implicitHeight: lrcLineTxt.implicitHeight + (isBreak ? 4 : 10)
              radius: root.isSharp ? 0 : Theme.innerRadius(root.cardOuterR, 10)
              color: (isCurrent && !isBreak)
                ? Theme.alpha(root.artAccent, 0.16)
                : (lrcLineMouse.containsMouse && modelData.time >= 0 ? root.surfaceTier(2) : "transparent")
              Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

              Text {
                id: lrcLineTxt
                anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 10; anchors.rightMargin: 10
                textFormat: Text.PlainText
                text: modelData.text
                wrapMode: Text.Wrap
                horizontalAlignment: isBreak ? Text.AlignHCenter : Text.AlignLeft
                font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
                font.pixelSize: isBreak ? Theme.fontSizeXs : (isCurrent ? Theme.fontSizeMd : Theme.fontSizeSm)
                font.weight: (isCurrent && !isBreak) ? Theme.fontWeightBold : Theme.fontWeightRegular
                color: isCurrent ? root.artAccent : (isPast ? Theme.on_surface_variant : Theme.textPrimary)
                opacity: isBreak ? (isCurrent ? 0.85 : 0.35) : (isPast ? 0.6 : 1.0)
                Behavior on opacity { NumberAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }
              }

              MouseArea {
                id: lrcLineMouse
                anchors.fill: parent
                hoverEnabled: modelData.time >= 0
                cursorShape: modelData.time >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: {
                  if (modelData.time >= 0 && root.canSeekTrack) {
                    root.lyricsManualHold = false;
                    lyricsManualTimer.stop();
                    root.player.position = modelData.time;
                    root.trackPosition = modelData.time;
                  }
                }
              }
            }
          }

          // soft top/bottom edge fades matched to tonal surface
          Rectangle {
            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
            height: 20
            visible: lyricsScroller.visible && lyricsScroller.contentY > 4
            gradient: Gradient {
              GradientStop { position: 0.0; color: root.surfaceTier(1) }
              GradientStop { position: 1.0; color: "transparent" }
            }
          }

          Rectangle {
            anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
            height: 24
            visible: lyricsScroller.visible && (lyricsScroller.contentY + lyricsScroller.height < lyricsScroller.contentHeight - 4)
            gradient: Gradient {
              GradientStop { position: 0.0; color: "transparent" }
              GradientStop { position: 1.0; color: root.surfaceTier(1) }
            }
          }

          // snap-back pill when you scrolled ahead to read the chorus
          Rectangle {
            anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: 10
            height: 24; implicitWidth: syncTxt.implicitWidth + 16; radius: root.pillR(height)
            color: syncMouse.containsMouse ? Theme.stateHover(root.artAccent, root.onArtAccent) : root.artAccent
            visible: lyricsScroller.visible && root.lyricsManualHold && root.parsedLrc.timed && root.activeLrcIndex >= 0
            Text {
              id: syncTxt; anchors.centerIn: parent; text: "sync"
              font.family: Theme.fontMono; font.variableAxes: Theme.monoAxes
              font.pixelSize: 9; font.weight: Theme.monoWeightBold; color: root.onArtAccent
            }
            MouseArea {
              id: syncMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.lyricsManualHold = false;
                lyricsManualTimer.stop();
                lyricsReaderBox.scrollToActive(true, true);
              }
            }
          }
        }
      }

      // Empty State Card
      Rectangle {
        Layout.fillWidth: true; implicitHeight: emptyCol.implicitHeight + 28
        visible: root.activeTab === "player" && !root.hasActiveMedia
        radius: root.cardOuterR
        color: root.surfaceTier(1)
        border.color: Theme.isOutlined ? Theme.cardBorder : "transparent"
        border.width: Theme.isOutlined ? 1 : 0

        ColumnLayout {
          id: emptyCol
          anchors.left: parent.left; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
          anchors.margins: 14; spacing: 10

          Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 50; Layout.preferredHeight: 50
            radius: root.pillR(50)
            color: Theme.primary_overlay

            Text {
              anchors.centerIn: parent
              text: Theme.getVibe(Theme.kaoSilent, Theme.iconHeadphones, Theme.iconHeadphones)
              font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
              font.pixelSize: Theme.isTextIconSet ? Theme.fontSizeMd : Theme.fontSizeXl
              color: Theme.primary
            }
          }

          Text {
            text: "nothing playing"
            font.family: Theme.fontDisplay; font.variableAxes: Theme.displayAxes
            font.weight: Theme.fontWeightBold; font.pixelSize: Theme.fontSizeMd
            color: Theme.textPrimary; Layout.alignment: Qt.AlignHCenter
          }

          Text {
            text: Theme.getFlavor("media_quiet", "pick an app below to start playback")
            font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
            font.weight: Theme.fontWeightRegular; font.pixelSize: Theme.fontSizeXs
            color: Theme.textSecondary; Layout.alignment: Qt.AlignHCenter
            horizontalAlignment: Text.AlignHCenter; Layout.fillWidth: true; elide: Text.ElideRight
          }

          RowLayout {
            Layout.fillWidth: true; Layout.topMargin: 2; spacing: 8

            Rectangle {
              Layout.fillWidth: true; Layout.preferredHeight: 36
              radius: root.pillR(36)
              color: dropHover.containsMouse ? root.surfaceTier(3) : root.surfaceTier(2)
              border.color: root.dropdownOpen ? Theme.alpha(Theme.primary, 0.55) : (Theme.isOutlined ? Theme.widgetBorder : "transparent")
              border.width: (root.dropdownOpen || Theme.isOutlined) ? 1 : 0
              Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

              RowLayout {
                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                Text {
                  text: root.selectedApp?.icon || Theme.iconMusic
                  font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                  font.pixelSize: Theme.fontSizeSm; color: Theme.primary
                }
                Text {
                  text: (root.selectedApp?.name || "choose app").toLowerCase()
                  font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
                  font.pixelSize: Theme.fontSizeXs; font.weight: Theme.fontWeightDemiBold
                  color: Theme.textPrimary; Layout.fillWidth: true; elide: Text.ElideRight
                }
                Text {
                  text: Theme.iconChevronDown
                  rotation: root.dropdownOpen ? 180 : 0
                  font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                  font.pixelSize: Theme.fontSizeXs; color: Theme.textSecondary
                  Behavior on rotation { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
                }
              }
              MouseArea {
                id: dropHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.dropdownOpen = !root.dropdownOpen
              }
            }

            Rectangle {
              Layout.preferredWidth: 94; Layout.preferredHeight: 36
              radius: root.pillR(36)
              color: launchHover.pressed
                ? Theme.statePress(Theme.primary, Theme.on_primary)
                : (launchHover.containsMouse ? Theme.stateHover(Theme.primary, Theme.on_primary) : Theme.primary)
              scale: launchHover.pressed ? 0.94 : 1.0
              Behavior on scale { NumberAnimation { duration: Theme.spatialFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialFast } }
              Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

              RowLayout {
                anchors.centerIn: parent; spacing: 5
                Text {
                  text: "launch"
                  font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
                  font.pixelSize: Theme.fontSizeXs; font.weight: Theme.fontWeightBold; color: Theme.on_primary
                }
                Text {
                  text: Theme.iconPlay
                  font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                  font.pixelSize: Theme.fontSizeXs; color: Theme.on_primary
                }
              }
              MouseArea {
                id: launchHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: root.runPlayer(root.preferredAppId)
              }
            }
          }

          Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: root.dropdownOpen ? Math.min(drawerCol.implicitHeight + 10, 144) : 0
            visible: Layout.preferredHeight > 0.5; clip: true
            radius: root.isSharp ? 0 : Theme.innerRadius(root.cardOuterR, 6)
            color: root.surfaceTier(2)
            Behavior on Layout.preferredHeight { NumberAnimation { duration: Theme.spatialDefaultDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionSpatialDefault } }

            Flickable {
              anchors.fill: parent; anchors.margins: 5
              contentWidth: width
              contentHeight: drawerCol.implicitHeight
              clip: true; boundsBehavior: Flickable.StopAtBounds

              ColumnLayout {
                id: drawerCol; width: parent.width; spacing: 2
                Repeater {
                  model: root.musicApps
                  delegate: Rectangle {
                    id: appRow
                    required property var modelData
                    readonly property bool isSelected: root.preferredAppId === modelData.id
                    Layout.fillWidth: true; height: 28
                    radius: root.isSharp ? 0 : Theme.innerRadius(root.cardOuterR, 10)
                    color: itemHover.containsMouse ? root.surfaceTier(3) : (isSelected ? Theme.primary_overlay : "transparent")
                    Behavior on color { ColorAnimation { duration: Theme.effectsFastDuration; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.motionEffectsFast } }

                    RowLayout {
                      anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 6
                      Text {
                        text: modelData.icon
                        font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs; color: appRow.isSelected ? Theme.primary : Theme.textSecondary
                      }
                      Text {
                        text: modelData.name.toLowerCase()
                        font.family: Theme.fontFamily; font.variableAxes: Theme.sansAxes
                        font.pixelSize: Theme.fontSizeXs
                        font.weight: appRow.isSelected ? Theme.fontWeightDemiBold : Theme.fontWeightRegular
                        color: appRow.isSelected ? Theme.textPrimary : Theme.textSecondary
                        Layout.fillWidth: true; elide: Text.ElideRight
                      }
                      Text {
                        text: Theme.iconCheck
                        font.family: Theme.fontIcon; font.variableAxes: Theme.iconAxes
                        font.pixelSize: Theme.fontSizeXs; color: Theme.primary; visible: appRow.isSelected
                      }
                    }
                    MouseArea {
                      id: itemHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                      onClicked: { root.preferredAppId = modelData.id; root.dropdownOpen = false; }
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
