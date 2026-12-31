local mod = "WIN"
local term = "uwsm app -- kitty"
local cli = '"$HOME/.local/bin/cli"'

local function bind(keys, dsp, opts)
	return hl.bind(keys, dsp, opts)
end

local function mbind(key, dsp, opts)
	return hl.bind(mod .. " + " .. key, dsp, opts)
end

local function cli_cmd(act)
	return cli .. " " .. act
end

local function action(act)
	return hl.dsp.exec_cmd(cli_cmd(act))
end

-- core window management
mbind("T", hl.dsp.exec_cmd(term), { description = "open terminal" })
mbind("Q", hl.dsp.window.close(), { description = "close active window" })
mbind("F", hl.dsp.window.fullscreen(), { description = "toggle fullscreen" })

mbind("SPACE", function()
	local active = hl.get_active_window()
	if not active then return end

	if active.floating and active.pinned then
		hl.dispatch(hl.dsp.window.pin({ action = "disable", window = active }))
	end
	hl.dispatch(hl.dsp.window.float({ action = "toggle", window = active }))
end, { description = "toggle floating" })

-- synchronized float + pin toggle (pip / sticky mode)
mbind("SHIFT + SPACE", function()
	local active = hl.get_active_window()
	if not active then return end

	if active.floating and active.pinned then
		hl.dispatch(hl.dsp.window.pin({ action = "disable", window = active }))
		hl.dispatch(hl.dsp.window.float({ action = "disable", window = active }))
	else
		if active.fullscreen ~= 0 then
			hl.dispatch(hl.dsp.window.fullscreen({ action = "unset", window = active }))
		end
		hl.dispatch(hl.dsp.window.float({ action = "enable", window = active }))
		hl.dispatch(hl.dsp.window.pin({ action = "enable", window = active }))
	end
end, { description = "toggle pip sticky float" })

-- unified desktop & shell controls (quickshell / brain_shell)
local cli_binds = {
	{ mod .. " + D", "launcher", "app launcher" },
	{ mod .. " + E", "files", "file manager" },
	{ mod .. " + S", "dashboard", "dashboard" },
	{ mod .. " + Z", "notes", "notes" },
	{ mod .. " + N", "notifs", "notifications" },
	{ mod .. " + V", "clipboard", "clipboard history" },
	{ mod .. " + W", "wallpaper", "wallpaper picker" },
	{ mod .. " + A", "audio", "audio output" },
	{ mod .. " + M", "mixer", "audio mixer" },
	{ mod .. " + B", "focus", "focus mode" },
	{ mod .. " + C", "config", "config panel" },
	{ mod .. " + ESCAPE", "powermenu", "power menu" },
	{ mod .. " + END", "lock", "lock screen" },
	{ mod .. " + X", "lock", "lock screen" },
	{ "Print", "screenshot", "screenshot" },
	{ "ALT + F9", "record", "screen record" },
	{ "CTRL + SHIFT + ESCAPE", "stats", "system stats" },
	{ mod .. " + ALT + W", "wifi", "wifi menu" },
	{ mod .. " + ALT + B", "bluetooth", "bluetooth menu" },
	{ mod .. " + ALT + G", "vpn", "vpn menu" },
	{ mod .. " + ALT + H", "hotspot", "hotspot menu" },
	{ mod .. " + ALT + I", "audioin", "audio input" },
}

for _, entry in ipairs(cli_binds) do
	bind(entry[1], action(entry[2]), { description = entry[3] })
end

mbind("SHIFT + END", hl.dsp.exec_cmd("uwsm stop"), { description = "exit uwsm session" })

-- direction map (u / d / l / r)
-- swap hl.dsp.window.swap for hl.dsp.window.move to move across monitors/groups
local directions = {
	{ "I", "u" },
	{ "J", "l" },
	{ "K", "d" },
	{ "L", "r" },
}

for _, pair in ipairs(directions) do
	local key, dir = pair[1], pair[2]
	mbind(key, hl.dsp.focus({ direction = dir }), { description = "focus " .. dir })
	mbind("SHIFT + " .. key, hl.dsp.window.swap({ direction = dir }), { description = "swap " .. dir })
end

-- mouse bindings
mbind("mouse:272", hl.dsp.window.drag(), { mouse = true, description = "drag window" })
mbind("mouse:273", hl.dsp.window.resize(), { mouse = true, description = "resize window" })

-- repeating audio / backlight keys
local repeating_keys = {
	{ "XF86AudioRaiseVolume", "wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+", "volume up" },
	{ "XF86AudioLowerVolume", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", "volume down" },
	{ "XF86MonBrightnessUp", "brightnessctl set +5%", "brightness up" },
	{ "XF86MonBrightnessDown", "brightnessctl set 5%-", "brightness down" },
}

for _, entry in ipairs(repeating_keys) do
	bind(entry[1], hl.dsp.exec_cmd(entry[2]), { locked = true, repeating = true, description = entry[3] })
end

-- delay dpms toggle slightly so key release doesn't wake or race display power
local dpms_timer = nil
local dpms_gen = 0
bind("XF86Display", function()
	dpms_gen = dpms_gen + 1
	local gen = dpms_gen
	if dpms_timer then
		if type(dpms_timer.cancel) == "function" then
			pcall(dpms_timer.cancel, dpms_timer)
		elseif type(dpms_timer.stop) == "function" then
			pcall(dpms_timer.stop, dpms_timer)
		end
		dpms_timer = nil
	end
	dpms_timer = hl.timer(function()
		if gen ~= dpms_gen then return end
		dpms_timer = nil
		hl.dispatch(hl.dsp.dpms({ action = "toggle" }))
	end, { timeout = 500, type = "oneshot" })
end, { locked = true, description = "toggle dpms" })

-- command-based hardware toggles (4th field = allow while screen is locked)
local single_toggles = {
	{ "XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", "mute output", true },
	{ "XF86AudioMicMute", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", "mute mic", false },
	{ "XF86WLAN", "nmcli radio wifi toggle", "toggle wifi", false },
	{ "XF86Favorites", cli_cmd("lock"), "lock screen", true },
	{ "XF86NotificationCenter", cli_cmd("notifs"), "notifications", false },
	{ "XF86PickupPhone", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", "mute mic", false },
	{ "XF86HangupPhone", "playerctl play-pause", "play/pause media", true },
}

for _, entry in ipairs(single_toggles) do
	bind(entry[1], hl.dsp.exec_cmd(entry[2]), { locked = entry[4], description = entry[3] })
end

-- workspaces 1 to 10 (1-9, 0)
for i = 1, 10 do
	local key = tostring(i % 10)
	mbind(key, hl.dsp.focus({ workspace = i }), { description = "focus workspace " .. i })
	-- set follow = false for silent move
	mbind("SHIFT + " .. key, hl.dsp.window.move({ workspace = i, follow = true }), { description = "move window to workspace " .. i })
end
