// enable chrome/userChrome.css and chrome/userContent.css
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);

// keep wayland pip subtitles and video frames ticking while main window is idle
user_pref("widget.wayland.vsync.keep-firing-at-idle", true);

// hardware video decode and gpu compositing
user_pref("media.hardware-video-decoding.enabled", true);
user_pref("gfx.webrender.all", true);

// cut session write churn to reduce corrupt zen-sessions files on unclean exits
user_pref("browser.sessionstore.interval", 60000);

// avoid stray alt taps hijacking focus (zen glance uses alt)
user_pref("ui.key.menuAccessKeyFocuses", false);
user_pref("browser.urlbar.trimURLs", false);
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("extensions.pocket.enabled", false);

// keep resistFingerprinting off so youtube, timezone, and canvas behave
user_pref("privacy.resistFingerprinting", false);

// quiet telemetry
user_pref("toolkit.telemetry.enabled", false);
user_pref("toolkit.telemetry.unified", false);
user_pref("datareporting.healthreport.uploadEnabled", false);
user_pref("browser.newtabpage.activity-stream.feeds.telemetry", false);
user_pref("browser.newtabpage.activity-stream.telemetry", false);
user_pref("browser.ping-centre.telemetry", false);
