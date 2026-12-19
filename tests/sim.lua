-- A small stand-in for the game client, enough to log in with the addon, sync between
-- several "players" over the guild addon channel, fire events and draw every window.
-- Each client runs its own copy of the addon (own saved data, own frames, own globals);
-- all of them share one clock, one guild roster and one world of units.
-- Used by tests/client_test.lua. Lua 5.1 (setfenv), like the game.

local Sim = {}

Sim.T0 = 1796043200 -- server time at the start: Mon 30 Nov 2026, 12:53 UTC
Sim.now = 0          -- seconds since the start
Sim.errors = {}      -- every Lua error raised inside the addon (events, timers, scripts)
Sim.clients = {}
Sim.roster = {}      -- { name, rank, rankName, note, online, days, level (60 if unset) }
Sim.units = {}       -- guid -> { name, class, race, level, faction }
Sim.sent = {}        -- every addon message: { from, prefix, text }
Sim.guildChat = {}   -- every guild chat line: { from, text }
Sim.SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })

local timers, seq = {}, 0

local function report(where, err)
	local msg = ("%s: %s"):format(where, tostring(err))
	Sim.errors[#Sim.errors + 1] = msg
	print("ERROR " .. msg)
end
Sim.report = report

local function schedule(client, delay, fn, label)
	seq = seq + 1
	timers[#timers + 1] = { at = Sim.now + math.max(0, delay or 0), seq = seq, fn = fn, client = client, label = label }
end

-- Run every timer due up to now + dt, in time order.
function Sim.advance(dt)
	local target = Sim.now + dt
	local guard = 0
	while true do
		local best, bi
		for i, t in ipairs(timers) do
			if t.at <= target and (not best or t.at < best.at or (t.at == best.at and t.seq < best.seq)) then
				best, bi = t, i
			end
		end
		if not best then
			break
		end
		table.remove(timers, bi)
		Sim.now = math.max(Sim.now, best.at)
		local ok, err = pcall(best.fn)
		if not ok then
			report((best.client and best.client.name or "sim") .. " timer " .. (best.label or ""), err)
		end
		guard = guard + 1
		if guard > 5000000 then
			report("sim", "timer loop did not settle")
			break
		end
	end
	Sim.now = target
end

function Sim.pendingTimers(client)
	local n = 0
	for _, t in ipairs(timers) do
		if not client or t.client == client then
			n = n + 1
		end
	end
	return n
end

function Sim.serverTime()
	return Sim.T0 + math.floor(Sim.now)
end

-- ---------------------------------------------------------------- world and roster

local guidSeq = 0
function Sim.unit(name, class, race, level, faction)
	guidSeq = guidSeq + 1
	local guid = ("Player-1-%08d"):format(guidSeq)
	Sim.units[guid] = { name = name, class = class, race = race, level = level or 60, faction = faction or "Alliance", guid = guid }
	return guid
end

function Sim.creature()
	guidSeq = guidSeq + 1
	return ("Creature-0-1-1-1-%d-0000%d"):format(1000 + guidSeq, guidSeq)
end

function Sim.member(name, rank, opts)
	opts = opts or {}
	local m = { name = name, rank = rank, rankName = opts.rankName or ({ [0] = "CEO", "Officer", "Manager" })[rank] or "Employee",
		note = opts.note or "", online = opts.online ~= false, days = opts.days or 0 }
	Sim.roster[#Sim.roster + 1] = m
	return m
end

-- ---------------------------------------------------------------- widgets

local function newWidget(client, kind, name, parent)
	local w = { _kind = kind, _name = name, _parent = parent, _shown = true, _scripts = {},
		_w = 100, _h = 20, _text = nil, _attr = {}, _client = client }
	client.widgets[#client.widgets + 1] = w
	if name then
		client.env[name] = w
	end
	return setmetatable(w, client.widgetMeta)
end

local function widgetMethods(client)
	local M = {}
	local function noop() end
	function M:SetScript(what, fn) self._scripts[what] = fn end
	function M:GetScript(what) return self._scripts[what] end
	function M:HookScript(what, fn)
		local old = self._scripts[what]
		self._scripts[what] = old and function(...) old(...); fn(...) end or fn
	end
	function M:HasScript() return true end
	function M:Show() self._shown = true end
	function M:Hide()
		local was = self._shown
		self._shown = false
		if was and self._scripts.OnHide then
			self._scripts.OnHide(self)
		end
	end
	function M:SetShown(v) if v then self:Show() else self:Hide() end end
	function M:IsShown() return self._shown end
	function M:IsVisible()
		local w = self
		while w do
			if not w._shown then return false end
			w = w._parent
		end
		return true
	end
	function M:GetParent() return self._parent end
	function M:SetParent(p) self._parent = p end
	function M:GetName() return self._name end
	function M:SetSize(w, h) self._w, self._h = w or self._w, h or self._h end
	function M:SetWidth(w) self._w = w end
	function M:SetHeight(h) self._h = h end
	function M:GetWidth() return self._w end
	function M:GetHeight() return self._h end
	function M:GetSize() return self._w, self._h end
	function M:GetLeft() return 100 end
	function M:GetRight() return 100 + self._w end
	function M:GetTop() return 600 end
	function M:GetBottom() return 600 - self._h end
	function M:GetCenter() return 100 + self._w / 2, 600 - self._h / 2 end
	function M:GetScale() return 1 end
	function M:GetEffectiveScale() return 1 end
	function M:GetAlpha() return 1 end
	function M:GetFrameLevel() return 1 end
	function M:GetFrameStrata() return "MEDIUM" end
	function M:GetNumPoints() return 1 end
	-- The last anchor is kept, so a test can tell what a part hangs on.
	function M:SetPoint(...) self._point = { ... } end
	function M:ClearAllPoints() self._point = nil end
	function M:GetPoint() return "CENTER", UIParent, "CENTER", 0, 0 end
	function M:GetObjectType() return self._kind end
	function M:IsMouseOver() return false end
	function M:SetText(t) self._text = t ~= nil and tostring(t) or nil end
	function M:SetFormattedText(fmt, ...) self._text = fmt:format(...) end
	function M:GetText() return self._text end
	function M:SetFont(path, size, flags) self._font = { path, size or 12, flags }; return true end
	function M:GetFont() local f = self._font or { "font", 12, "" }; return f[1], f[2], f[3] end
	function M:GetStringWidth()
		local t = (self._text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "XX")
		local size = self._font and self._font[2] or 12
		local caps = select(2, t:gsub("%u", "")) -- capitals run wider ("REWARD" at 9 is about 40px in game)
		return (#t + caps * 0.4) * size * 0.5
	end
	M.GetUnboundedStringWidth = M.GetStringWidth
	function M:GetStringHeight() return 12 end
	function M:GetNumLines() return 1 end
	-- One line of text (word wrap off) wider than the width it was given: the game cuts it
	-- with "...". Wrapped text never counts as cut.
	function M:SetWordWrap(v) self._wrap = v end
	function M:IsTruncated()
		return self._wrap == false and (self._w or 0) > 0 and self:GetStringWidth() > self._w + 0.01
	end
	function M:SetAttribute(k, v)
		if self._secure and client.combat then
			error("blocked action: SetAttribute on " .. tostring(self._name) .. " in combat")
		end
		self._attr[k] = v
	end
	function M:GetAttribute(k) return self._attr[k] end
	function M:CreateTexture(name) return newWidget(client, "Texture", name, self) end
	function M:CreateMaskTexture(name) return newWidget(client, "MaskTexture", name, self) end
	function M:CreateFontString(name) return newWidget(client, "FontString", name, self) end
	function M:CreateAnimationGroup() return newWidget(client, "AnimationGroup", nil, self) end
	function M:CreateAnimation() return newWidget(client, "Animation", nil, self) end
	function M:RegisterEvent(e) client.events[e] = client.events[e] or {}; client.events[e][self] = true end
	function M:UnregisterEvent(e) if client.events[e] then client.events[e][self] = nil end end
	function M:UnregisterAllEvents() for _, set in pairs(client.events) do set[self] = nil end end
	function M:RegisterUnitEvent(e) self:RegisterEvent(e) end
	function M:IsEventRegistered(e) return client.events[e] and client.events[e][self] or false end
	function M:HasFocus() return self._focus or false end
	function M:SetFocus() self._focus = true end
	function M:ClearFocus() self._focus = false end
	function M:GetNumber() return tonumber(self._text) or 0 end
	function M:GetCursorPosition() return 0 end
	function M:GetChecked() return self._checked end
	function M:SetChecked(v) self._checked = v end
	function M:GetVerticalScroll() return 0 end
	function M:GetVerticalScrollRange() return 0 end
	function M:GetValue() return self._value or 0 end
	function M:SetValue(v) self._value = v end
	function M:GetMinMaxValues() return 0, 1 end
	function M:IsPlaying() return false end
	-- Colours are kept (white until set, as in the game), so a test can tell a painted part
	-- from one that missed its theme.
	function M:SetTextColor(r, g, b) self._tc = { r, g, b } end
	function M:GetTextColor() local c = self._tc or { 1, 1, 1 }; return c[1], c[2], c[3], 1 end
	function M:SetBackdropColor(r, g, b, a) self._bg = { r, g, b, a } end
	function M:SetBackdropBorderColor(r, g, b, a) self._edge = { r, g, b, a } end
	function M:GetVertexColor() return 1, 1, 1, 1 end
	function M:GetTexture() return self._tex end
	function M:SetTexture(t) self._tex = t; return true end
	function M:GetCopper() return 0 end
	-- Tooltips
	function M:AddLine(t) self._lines = self._lines or {}; self._lines[#self._lines + 1] = tostring(t) end
	function M:AddDoubleLine(a, b) self:AddLine(tostring(a) .. " | " .. tostring(b)) end
	function M:SetOwner() self._lines = {} end
	function M:ClearLines() self._lines = {} end
	function M:NumLines() return self._lines and #self._lines or 0 end
	function M:GetUnit() return nil, self._unit end
	-- Everything else the addon calls only changes looks: no-ops. Unknown keys stay nil,
	-- as in the game, so a misspelt method still fails here.
	for _, m in ipairs({ "SetAllPoints", "SetBackdrop",
		"SetVertexColor", "EnableMouse", "EnableMouseWheel", "SetWordWrap",
		"SetFrameStrata", "SetAlpha", "SetTexCoord", "SetJustifyH", "SetJustifyV", "SetShadowOffset", "SetShadowColor",
		"SetFrameLevel", "RegisterForDrag", "RegisterForClicks", "StopMovingOrSizing", "StartMoving", "StartSizing",
		"SetMovable", "SetResizable", "SetResizeBounds", "SetMinResize", "SetMaxResize", "SetHighlightTexture",
		"SetPushedTexture", "SetNormalTexture", "SetDisabledTexture", "SetCheckedTexture", "SetClampedToScreen",
		"SetClampRectInsets", "SetScale", "SetToAlpha", "SetFromAlpha", "SetOrder", "SetDuration", "SetStartDelay",
		"SetNumeric", "SetMaxLetters", "SetAutoFocus", "SetTextInsets", "AddMaskTexture", "Stop", "Play",
		"SetToplevel", "SetGradient", "SetDesaturated", "SetColorTexture", "SetClipsChildren", "SetAtlas",
		"SetDrawLayer", "SetSpacing", "SetMultiLine", "SetIgnoreParentScale", "SetLooping", "SetBlendMode",
		"SetRotation", "SetHitRectInsets", "SetFixedFrameStrata", "SetPropagateKeyboardInput", "SetNonSpaceWrap",
		"SetMaxLines", "SetFontObject", "SetSnapToPixelGrid", "SetTexelSnappingBias", "Raise", "Lower",
		"SetEnabled", "Enable", "Disable", "SetCursorPosition", "HighlightText", "SetHorizTile", "SetVertTile",
		"SetMouseClickEnabled", "SetMouseMotionEnabled", "SetDontSavePosition", "SetUserPlaced", "SetMinMaxValues",
		"SetValueStep", "SetObeyStepOnDrag", "SetOrientation", "SetStatusBarTexture", "SetStatusBarColor",
		"SetHighlightFontObject", "SetNormalFontObject", "SetDisabledFontObject", "LockHighlight", "UnlockHighlight",
		"SetButtonState", "SetScrollChild", "SetVerticalScroll", "SetHorizontalScroll", "UpdateScrollChildRect",
		"SetTextScale", "SetIndentedWordWrap", "Click", "SetFrameRef", "SetParentKey", "SetHideCountdownNumbers",
		"SetSmoothing", "SetOffset", "SetScaleFrom", "SetScaleTo", "SetOrigin", "SetChildKey", "SetTarget",
		"FadeOut", "SetTextHeight", "SetFixedWidth", "AdjustPointsOffset", "SetBlinkSpeed" }) do
		M[m] = M[m] or noop
	end
	return M
end

-- ---------------------------------------------------------------- one client

local CLASS_NAMES = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
	SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }

function Sim.client(name, opts)
	opts = opts or {}
	local c = { name = name, widgets = {}, events = {}, chat = {}, popups = {}, class = opts.class or "WARRIOR",
		race = opts.race or "Orc", level = opts.level or 60, unitTokens = {} }
	c.guid = Sim.unit(name, c.class, c.race, c.level, "Horde")
	c.unitTokens.player = c.guid
	local env = setmetatable({}, { __index = _G })
	c.env = env
	env._G = env
	-- Values the game hides during combat restrictions: Sim.SECRET stands for one.
	env.issecretvalue = function(v) return v == Sim.SECRET end
	c.widgetMeta = { __index = widgetMethods(c) }

	local function tok(unit)
		return unit and c.unitTokens[unit]
	end
	local function info(unit)
		local g = tok(unit)
		return g and Sim.units[g]
	end

	-- time
	env.GetTime = function() return 1000 + Sim.now end
	env.GetServerTime = Sim.serverTime
	env.time = function(t) if t then return os.time(t) end return Sim.serverTime() end
	env.date = function(fmt, t) return os.date(fmt, t or Sim.serverTime()) end
	env.C_Timer = {
		After = function(d, fn) schedule(c, d, fn, "After") end,
		NewTicker = function(d, fn, n)
			local h = { cancelled = false }
			local left = n
			local function run()
				if h.cancelled then return end
				fn(h)
				if left then left = left - 1; if left <= 0 then return end end
				schedule(c, d, run, "Ticker")
			end
			schedule(c, d, run, "Ticker")
			function h:Cancel() self.cancelled = true end
			return h
		end,
		NewTimer = function(d, fn)
			local h = { cancelled = false }
			schedule(c, d, function() if not h.cancelled then fn(h) end end, "Timer")
			function h:Cancel() self.cancelled = true end
			return h
		end,
	}
	-- text and chat
	env.print = function(...)
		local parts = {}
		for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
		c.chat[#c.chat + 1] = table.concat(parts, " ")
		if Sim.verbose then
			print("[" .. name .. "] " .. c.chat[#c.chat])
		end
	end
	env.strsplit = function(sep, s, limit)
		local out, from = {}, 1
		while true do
			local i = (not limit or #out < limit - 1) and s:find(sep, from, true)
			if not i then out[#out + 1] = s:sub(from); break end
			out[#out + 1] = s:sub(from, i - 1)
			from = i + 1
		end
		return unpack(out)
	end
	env.strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
	env.tinsert, env.tremove = table.insert, table.remove
	env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
	env.SlashCmdList = {}
	env.StaticPopupDialogs = {}
	env.StaticPopup_Show = function(which, a, b, data)
		c.popupText = env.StaticPopupDialogs[which].text:format(a, b) -- as the game does: a stray % breaks it
		c.lastPopup = { which = which, a = a, b = b, data = data, dialog = env.StaticPopupDialogs[which] }
		return {}
	end
	env.UISpecialFrames = {}
	env.YES, env.NO, env.OKAY, env.CANCEL = "Yes", "No", "Okay", "Cancel"
	env.ERR_GUILD_INVITE_S = "You have invited %s to join your guild."
	env.ERR_GUILD_JOIN_S = "%s has joined the guild."
	env.SendChatMessage = function(text, kind)
		Sim.guildChat[#Sim.guildChat + 1] = { from = name, text = text, kind = kind }
	end
	env.C_ChatInfo = {
		RegisterAddonMessagePrefix = function() return true end,
		SendAddonMessage = function(prefix, text, channel)
			if #prefix > 16 then report(name, "addon prefix too long: " .. prefix) end
			if #text > 255 then report(name, ("addon message over 255 bytes (%d): %s"):format(#text, text:sub(1, 60))) end
			Sim.sent[#Sim.sent + 1] = { from = name, prefix = prefix, text = text, channel = channel }
			-- The game hands guild addon messages back to the sender too.
			for _, other in ipairs(Sim.clients) do
				if other.online then
					schedule(other, 0.05, function()
						other:fire("CHAT_MSG_ADDON", prefix, text, channel, name)
					end, "deliver")
				end
			end
			return true
		end,
	}
	-- frames
	env.CreateFrame = function(kind, fname, parent, template)
		local w = newWidget(c, kind or "Frame", fname, parent)
		w._secure = template ~= nil and template:find("Secure", 1, true) ~= nil
		return w
	end
	env.UIParent = newWidget(c, "Frame", "UIParent")
	env.Minimap = newWidget(c, "Frame", "Minimap")
	env.GameTooltip = newWidget(c, "GameTooltip", "GameTooltip")
	env.GameTooltip_Hide = function() env.GameTooltip:Hide() end
	env.InCombatLockdown = function() return c.combat or false end
	env.IsShiftKeyDown = function() return false end
	env.GetCursorPosition = function() return 500, 400 end
	env.GetPhysicalScreenSize = function() return 1920, 1080 end
	env.CreateColor = function(r, g, b, a)
		return { r = r, g = g, b = b, a = a, GetRGB = function(s) return s.r, s.g, s.b end,
			GetRGBA = function(s) return s.r, s.g, s.b, s.a end }
	end
	env.MoneyInputFrame_GetCopper = function() return 0 end
	env.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) c.tooltipHook = fn end }
	env.Enum = { TooltipDataType = { Unit = 2 } }
	env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
	env.SOUNDKIT = setmetatable({}, { __index = function() return 1 end })
	env.PlaySound, env.PlaySoundFile = function() end, function() end
	env.RAID_CLASS_COLORS, env.LOCALIZED_CLASS_NAMES_MALE, env.CLASS_ICON_TCOORDS = {}, {}, {}
	for token, nice in pairs(CLASS_NAMES) do
		env.RAID_CLASS_COLORS[token] = { r = 1, g = 0.5, b = 0.5, colorStr = "ffff8080" }
		env.LOCALIZED_CLASS_NAMES_MALE[token] = nice
		env.CLASS_ICON_TCOORDS[token] = { 0, 0.25, 0, 0.25 }
	end
	env.C_AddOns = { GetAddOnMetadata = function() return opts.version or "@project-version@" end }
	env.C_Map = { GetBestMapForUnit = function() return c.map or 1429 end,
		GetPlayerMapPosition = function() return { x = 0.42, y = 0.37, GetXY = function(s) return s.x, s.y end } end,
		GetMapInfo = function(id) return { name = "Zone " .. tostring(id) } end }
	env.GetZoneText = function() return c.zone or "Ashenvale" end
	env.GetRealZoneText = env.GetZoneText
	env.GetSubZoneText = function() return "" end
	env.IsInInstance = function() return c.instance ~= nil, c.instance or "none" end
	env.GetNormalizedRealmName = function() return nil end
	env.GetRealmName = function() return "" end
	-- guild
	env.IsInGuild = function() return true end
	env.GetGuildInfo = function() return "Smoking Gnomes", "x", 0 end
	env.GetNumGuildMembers = function()
		c.rosterReads = (c.rosterReads or 0) + 1
		return #Sim.roster, #Sim.roster
	end
	env.GetGuildRosterInfo = function(i)
		local m = Sim.roster[i]
		if not m then return nil end
		return m.name, m.rankName, m.rank, m.level or 60, "Warrior", "Orgrimmar", m.note, "", m.online, 0, "WARRIOR"
	end
	env.GetGuildRosterLastOnline = function(i)
		local m = Sim.roster[i]
		if not m or m.online then return nil end
		return 0, 0, m.days, 0
	end
	env.C_GuildInfo = { GuildRoster = function() end }
	c.guildLog = {}
	env.QueryGuildEventLog = function()
		schedule(c, 0.2, function() c:fire("GUILD_EVENT_LOG_UPDATE") end, "log")
	end
	env.GetNumGuildEvents = function() return #c.guildLog end
	env.GetGuildEventInfo = function(i)
		local e = c.guildLog[i]
		if not e then return nil end
		return e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8] -- type, player1, player2, rank, years, months, days, hours
	end
	-- units
	env.UnitGUID = function(u) return tok(u) end
	env.UnitName = function(u)
		local i = info(u)
		if not i then return nil end
		local first, rest = i.name:match("^(%S+)%s*(.*)$")
		return first, rest ~= "" and rest or nil
	end
	env.UnitFullName = env.UnitName
	env.UnitClass = function(u) local i = info(u); if i then return CLASS_NAMES[i.class], i.class end end
	env.UnitRace = function(u) local i = info(u); if i then return i.race, i.race end end
	env.UnitLevel = function(u) local i = info(u); return i and i.level or 0 end
	env.UnitSex = function(u) return info(u) and 2 or nil end
	env.UnitExists = function(u) return info(u) ~= nil end
	env.UnitIsPlayer = function(u) local g = tok(u); return g ~= nil and g:match("^Player%-") ~= nil end
	env.UnitIsEnemy = function(a, b)
		local x, y = info(a), info(b)
		return x ~= nil and y ~= nil and x.faction ~= y.faction
	end
	env.UnitIsUnit = function(a, b) c.unitIsUnitCalls = (c.unitIsUnitCalls or 0) + 1; return tok(a) ~= nil and tok(a) == tok(b) end
	env.UnitIsDeadOrGhost = function(u) local i = info(u); return i and i.dead or false end
	env.UnitTokenFromGUID = function(g)
		for t, v in pairs(c.unitTokens) do
			if v == g and t ~= "player" then return t end
		end
	end
	env.GetPlayerInfoByGUID = function(g)
		local i = Sim.units[g]
		if not i then return nil end
		return CLASS_NAMES[i.class], i.class, i.race, i.race, 2, i.name, ""
	end
	env.IsInGroup = function() return c.group ~= nil end
	env.IsInRaid = function() return c.raid or false end
	env.GetNumGroupMembers = function() return c.group and #c.group + 1 or 0 end
	env.C_NamePlate = { GetNamePlates = function() return {} end }
	env.UnitAffectingCombat = function() return false end

	function c:setUnit(token, guid)
		self.unitTokens[token] = guid
	end

	function c:fire(event, ...)
		local set = self.events[event]
		if not set then return end
		local list = {}
		for f in pairs(set) do list[#list + 1] = f end
		for _, f in ipairs(list) do
			local h = f._scripts.OnEvent
			if h then
				local ok, err = pcall(h, f, event, ...)
				if not ok then report(name .. " " .. event, err) end
			end
		end
	end

	function c:slash(msg)
		local ok, err = pcall(env.SlashCmdList.SMOKINGGNOMES, msg)
		if not ok then report(name .. " /gnomes " .. msg, err) end
	end

	-- Click a widget's OnClick script.
	function c:click(w, button)
		local h = w and w._scripts.OnClick
		if not h then return false end
		local ok, err = pcall(h, w, button or "LeftButton")
		if not ok then report(name .. " click", err) end
		return true
	end

	-- Every visible text on the client's widgets, for "is it on screen" checks.
	function c:texts()
		local out = {}
		for _, w in ipairs(self.widgets) do
			if w._text and w._text ~= "" and w:IsVisible() then
				out[#out + 1] = w._text
			end
		end
		return out
	end
	function c:shows(pattern)
		for _, t in ipairs(self:texts()) do
			if t:find(pattern) then return true end
		end
		return false
	end

	function c:load(root, files)
		self.root = root
		self.ns = {}
		for _, file in ipairs(files) do
			local chunk, err = loadfile(root .. "/" .. file)
			if not chunk then
				report(name .. " load " .. file, err)
			else
				setfenv(chunk, env)
				local ok, e2 = pcall(chunk, "SmokingGnomes", self.ns)
				if not ok then report(name .. " run " .. file, e2) end
			end
		end
	end

	function c:login(saved)
		env.SmokingGnomesDB = saved
		self.online = true
		self:fire("ADDON_LOADED", "SmokingGnomes")
		self:fire("PLAYER_LOGIN")
		self:fire("PLAYER_ENTERING_WORLD", true, false)
		self:fire("GUILD_ROSTER_UPDATE")
	end

	Sim.clients[#Sim.clients + 1] = c
	return c
end

-- The .toc's file list, in load order.
function Sim.tocFiles(root)
	local files = {}
	for line in io.lines(root .. "/SmokingGnomes.toc") do
		line = line:gsub("\r", "")
		if line:match("%.lua$") then
			files[#files + 1] = line
		end
	end
	return files
end

return Sim
