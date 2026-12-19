-- Smoking Gnomes Inc.: Production Report window, popups, player tooltips,
-- AddOn compartment button.

local _, ns = ...
local SG = ns.SG

local UI = {}
ns.UI = UI

local WHITE = "Interface\\Buttons\\WHITE8x8"
local FONT = STANDARD_TEXT_FONT

local LOGO = "Interface\\AddOns\\SmokingGnomes\\Media\\logo"
local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12:0:0|t"
local ICON_OPEN = "|TInterface\\GossipFrame\\AvailableQuestIcon:12:12:0:0|t"
local ICON_DONE = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t"
local ICON_CLOSED = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:12:12:0:0|t"

-- Guild green, taken from the logo (#25783E), plus a lighter tint that stays readable as text.
local BORDER = { 0.145, 0.471, 0.243 }
local ACCENT = { 0.30, 0.71, 0.42 }
local GOLD = { 1.0, 0.82, 0.30 }
local RED = { 0.90, 0.36, 0.30 }
local MUTED = { 0.55, 0.55, 0.58 }
local TEXT = { 0.92, 0.92, 0.93 }
local COLORS = { red = RED, gold = GOLD, green = ACCENT, white = TEXT }
local STALE_DAYS = 14

local LAB_NOTES = {
	"Sample sent to the lab.",
	"Quality control approved.",
	"Another batch for R&D.",
}


local function text(parent, size, color, justify)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs:SetFont(FONT, size, "OUTLINE") -- thin outline keeps text readable over any background
	fs:SetTextColor(unpack(color or TEXT))
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	fs:SetShadowColor(0, 0, 0, 0.8)
	fs:SetShadowOffset(1, -1)
	return fs
end

local function rect(parent, r, g, b, a, layer)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND")
	t:SetTexture(WHITE)
	t:SetVertexColor(r, g, b, a)
	return t
end

local function hex(c)
	return ("%02x%02x%02x"):format(math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255))
end

local function classColor(class)
	local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c then
		return c.r, c.g, c.b
	end
	return unpack(TEXT)
end

---------------------------------------------------------------------------
-- Guild crest: drawn live from the game's own tabard textures and colours, so it is
-- the real guild emblem at the game's own quality. Falls back to Media\logo.
---------------------------------------------------------------------------

local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask" -- a white filled circle
local crests = {}

-- The live crest is opt-in (/gnomes crest on): Forever's emblem file doesn't map onto
-- a single icon, so the logo file is the default. `force` is for the crest sheet,
-- which always shows what the game gives so it can be captured.
local function tabardInfo(force)
	if not force and not (SG.db and SG.db.settings.crest == true) then
		return nil
	end
	if not (C_GuildInfo and C_GuildInfo.GetGuildTabardInfo) then
		return nil
	end
	local ok, info = pcall(C_GuildInfo.GetGuildTabardInfo, "player")
	if ok and type(info) == "table" and SG.num(info.emblemFileID) then
		return info
	end
	return nil
end

local function rgb(color)
	if type(color) == "table" and color.GetRGB then
		local ok, r, g, b = pcall(color.GetRGB, color)
		if ok and SG.num(r) and SG.num(g) and SG.num(b) then
			return r, g, b
		end
	end
	return 1, 1, 1
end

local function applyCrest(c)
	local info = tabardInfo(c.force)
	local live = info ~= nil
	c.fallback:SetShown(not live)
	c.ring:SetShown(live)
	c.bg:SetShown(live)
	c.emblem:SetShown(live)
	if live then
		c.ring:SetVertexColor(rgb(info.borderColor))
		c.bg:SetVertexColor(rgb(info.backgroundColor))
		c.emblem:SetTexture(info.emblemFileID)
		c.emblem:SetVertexColor(rgb(info.emblemColor))
	end
end

local function makeCrest(parent, size)
	local c = CreateFrame("Frame", nil, parent)
	c:SetSize(size, size)
	c.fallback = c:CreateTexture(nil, "ARTWORK")
	c.fallback:SetTexture(LOGO)
	c.fallback:SetAllPoints()
	c.ring = c:CreateTexture(nil, "ARTWORK", nil, 1)
	c.ring:SetTexture(CIRCLE)
	c.ring:SetAllPoints()
	c.bg = c:CreateTexture(nil, "ARTWORK", nil, 2)
	c.bg:SetTexture(CIRCLE)
	c.bg:SetPoint("CENTER")
	c.bg:SetSize(size * 0.86, size * 0.86)
	c.emblem = c:CreateTexture(nil, "ARTWORK", nil, 3)
	c.emblem:SetPoint("CENTER")
	c.emblem:SetSize(size * 0.74, size * 0.74)
	crests[#crests + 1] = c
	applyCrest(c)
	return c
end

function UI.RefreshCrests()
	for _, c in ipairs(crests) do
		applyCrest(c)
	end
end

-- A large crest on a plain background plus the exact tabard data, for screenshots
-- and for rebuilding the logo outside the game.
local sheet
function UI.ShowCrestSheet()
	if not sheet then
		sheet = CreateFrame("Frame", "SmokingGnomesCrestSheet", UIParent, "BackdropTemplate")
		sheet:SetSize(560, 640)
		sheet:SetPoint("CENTER")
		sheet:SetFrameStrata("DIALOG")
		sheet:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		sheet:SetBackdropColor(0.06, 0.06, 0.07, 1)
		sheet:SetBackdropBorderColor(BORDER[1], BORDER[2], BORDER[3], 1)
		sheet:EnableMouse(true)
		sheet:SetScript("OnMouseUp", sheet.Hide)
		tinsert(UISpecialFrames, "SmokingGnomesCrestSheet")
		sheet.crest = makeCrest(sheet, 512)
		sheet.crest.force = true
		sheet.crest:SetPoint("TOP", 0, -24)
		sheet.info = text(sheet, 12, TEXT, "CENTER")
		sheet.info:SetPoint("BOTTOM", 0, 44)
		sheet.hint = text(sheet, 11, MUTED, "CENTER")
		sheet.hint:SetPoint("BOTTOM", 0, 20)
		sheet.hint:SetText("Take a screenshot (Print Screen), then click or press Escape to close.")
	end
	applyCrest(sheet.crest)
	local info = tabardInfo(true)
	if info then
		local function hexOf(c)
			local r, g, b = rgb(c)
			return ("#%02X%02X%02X"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
		end
		local line = ("Emblem file %d   ·   Emblem %s   ·   Background %s   ·   Border %s"):format(
			info.emblemFileID, hexOf(info.emblemColor), hexOf(info.backgroundColor), hexOf(info.borderColor))
		sheet.info:SetText(line)
		SG.print("Guild crest: " .. line)
	else
		sheet.info:SetText("The game didn't provide the guild tabard here, so this is the logo file.")
	end
	sheet:Show()
end

---------------------------------------------------------------------------
-- Window: a game-style frame (dark wood, gold trim, the crest over the top-left
-- corner) around a dark page. Tabs hang below
-- the frame. Payroll, Settings and Commands open from the header and have their own
-- Done / Back button. Layout, colours and every page: docs/UI-REDESIGN.md.
---------------------------------------------------------------------------

local W, H = 308, 460 -- H is the starting height; the window then fits the page
local MIN_H = 360          -- never shorter: a board of 3 still has some room under it
local TITLE_H = 36
local HEAD_GAP = 9                 -- trim (4 px in) + 5 px: header buttons sit this far from the top and right
local HEAD_Y = HEAD_GAP + 11       -- the middle of the header buttons
local INSET = 6                    -- the page sits this far inside the frame
local PAD = 18                     -- page margin: everything on the page lines up on it
local CW = W - INSET * 2 - PAD * 2 -- content width

-- Window width (Settings): the standard 308 times settings.width, 100% to 150%. W and CW
-- change in place, so code reading them at refresh time follows on its own; parts sized
-- once when built register with UI.OnWidth and are sized again when the width changes.
UI.MAX_W = 462
UI.widthFns = {}
function UI.Widths()
	W = math.floor(308 * math.max(1, math.min(1.5, SG.db.settings.width or 1)) + 0.5)
	CW = W - INSET * 2 - PAD * 2
end
function UI.OnWidth(fn)
	fn()
	UI.widthFns[#UI.widthFns + 1] = fn
end
local ROW_H, ROW2_H, CASE_H = 24, 34, 38
local PAGE_ROWS = 8                -- rows shown before a list scrolls
local CASE_ROWS = 5                -- Spies: other cases shown before scrolling
local MAX_ROWS = PAGE_ROWS + 1     -- + your own row, pinned when it's off the page
-- Built-in fonts only: WoW Forever won't load font files from addons (tested 28 Nov 2026:
-- SetFont returns false for ours and for Details' and Plater's alike).
local NARROW = "Fonts\\ARIALN.TTF"  -- numbers and small print
local NUM, NUM_BOLD = NARROW, NARROW
local PORTRAIT = "Interface\\CHARACTERFRAME\\TempPortrait"
local CLASS_ICONS = "Interface\\TargetingFrame\\UI-Classes-Circles"
local STAR_TEX = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"

-- The frame is the same in both themes.
local WOOD = { 0.102, 0.075, 0.043 }
local WOOD_EDGE = { 0.290, 0.208, 0.125 }
local TRIM = { 0.722, 0.569, 0.247 }
local TITLE_GOLD = { 1.0, 0.82, 0.0 }

local THEMES = {
	dark = {
		paper = { 0.122, 0.102, 0.078 },
		ink = { 0.918, 0.875, 0.784 },
		muted = { 0.659, 0.596, 0.471 },
		accent = { 0.435, 0.749, 0.525 },
		red = { 0.878, 0.439, 0.373 },
		gold = { 1.0, 0.82, 0.0 },
		rule = { 0.918, 0.875, 0.784 },
		soft = 0.10, hard = 0.45, track = 0.12, wash = 0.05,
		me = { 1.0, 0.82, 0.0, 0.10 },
		hover = { 0.918, 0.875, 0.784, 0.07 },
		bandBg = { 1.0, 0.82, 0.0, 0.07 }, bandEdge = { 1.0, 0.82, 0.0, 0.28 },
		medals = { { 0.878, 0.702, 0.255 }, { 0.722, 0.737, 0.761 }, { 0.773, 0.541, 0.333 } },
		tabOn = { 0.180, 0.141, 0.086 }, tabOnText = { 1.0, 0.82, 0.0 },
		classNames = true, -- names in class colours
		shadow = 0.6,
	},
}
local T = THEMES.dark

local frame, paper, tabs, rows, coin, gear
local heading, headPill, headRight, actionBtn, subtitle
local band, heads, dash, card, strip, careerBox, stats, statsNote, footL, footR, empty, form
local settingsPanel, helpPanel, commandsBtn, welcome
local mode = "week"
local boardPeriod = "week" -- the Production Report's switch: "week", "all" or "hiring"
local labView = "mine"     -- the Lab Log's switch: "mine" (harvests) or "awards" (commendations)
local pvpView = "pvp"      -- the PvP tab's switch: "pvp" (players), "zones" (hunting grounds) or "contest"
local periodSwitch, labSwitch, pvpSwitch, awardsPanel
local lastMode
local champion -- last week's winner, refreshed with the window
local offsets = {} -- first row shown, per page (mouse-wheel scrolling)
local pageTotal, pageVisible = 0, PAGE_ROWS
local cursor = 0   -- layout: next free y on the page

-- Parts that follow the theme repaint themselves through these.
local themers = {}
local withdrawButton -- defined with the Spies helpers below
local function themed(fn)
	themers[#themers + 1] = fn
end

-- Page text: plain (no outline), colour by theme role ("ink", "muted", ...).
local function ptext(parent, size, role, justify, font)
	local fs = parent:CreateFontString(nil, "OVERLAY")
	fs.font, fs.size, fs.role = font or FONT, size, role
	fs:SetFont(fs.font, size, "")
	fs:SetJustifyH(justify or "LEFT")
	fs:SetWordWrap(false)
	themed(function()
		if T.shadow > 0 then
			fs:SetShadowColor(0, 0, 0, T.shadow)
			fs:SetShadowOffset(1, -1)
		else
			fs:SetShadowOffset(0, 0)
		end
		if fs.role then
			local c = T[fs.role]
			fs:SetTextColor(c[1], c[2], c[3])
		end
	end)
	return fs
end

local function ink(fs, role, alpha)
	local c = T[role]
	fs:SetTextColor(c[1], c[2], c[3], alpha or 1)
end

local function solid(parent, layer, sub)
	local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
	t:SetTexture(WHITE)
	return t
end

local function tint(t, c, a)
	t:SetVertexColor(c[1], c[2], c[3], a or c[4] or 1)
end

-- A soft fade from alpha a1 to a2 ("HORIZONTAL": left to right, "VERTICAL": bottom to
-- top). Hidden if this client lacks gradients, so nothing ever looks broken.
local function fade(t, orientation, c, a1, a2)
	local ok = pcall(function()
		t:SetVertexColor(1, 1, 1, 1)
		t:SetGradient(orientation, CreateColor(c[1], c[2], c[3], a1), CreateColor(c[1], c[2], c[3], a2))
	end)
	t:SetShown(ok)
	return ok
end

local function disc(parent, size, layer, sub)
	local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
	t:SetTexture(CIRCLE)
	t:SetSize(size, size)
	return t
end

-- A hairline in the theme's rule colour: "soft" between rows, "hard" under headers.
local function rule(parent, weight)
	local t = solid(parent, "BORDER")
	t:SetHeight(1)
	themed(function()
		tint(t, T.rule, T[weight or "soft"])
	end)
	return t
end

-- Text that should stay whole: shrink up to three sizes before the game would truncate.
-- oneSize: never shrink (names: the caller shortens them instead, so all stay one size).
local function fitText(fs, s, maxW, oneSize)
	fs:SetFont(fs.font, fs.size, "")
	fs:SetWidth(0)
	fs:SetText(s or "")
	local size = fs.size
	while not oneSize and size > fs.size - 3 and fs:GetStringWidth() > maxW do
		size = size - 1
		fs:SetFont(fs.font, size, "")
	end
	fs:SetWidth(math.min(math.ceil(fs:GetStringWidth()) + 1, maxW))
end

-- A thin progress bar. SetValue takes the share done and the bar's width.
local function makeBar(parent, h)
	local bar = CreateFrame("Frame", nil, parent)
	bar:SetHeight(h)
	bar.bg = solid(bar, "BORDER")
	bar.bg:SetAllPoints()
	bar.fill = solid(bar, "ARTWORK")
	bar.fill:SetPoint("TOPLEFT")
	bar.fill:SetPoint("BOTTOMLEFT")
	themed(function()
		tint(bar.bg, T.ink, T.track)
		tint(bar.fill, T.accent)
	end)
	function bar:SetValue(share, width)
		share = math.max(0, math.min(1, share or 0))
		self.fill:SetWidth(math.max(1, width * share))
		self.fill:SetShown(share > 0)
	end
	return bar
end

-- A small bordered button on the page (DONE, REPORT, SLASH COMMANDS).
local function pageButton(parent, label, role)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetHeight(20)
	b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	b.role = role or "ink"
	b.label = ptext(b, 10, b.role, "CENTER", NUM)
	b.label:SetPoint("CENTER", 0, 0)
	function b:SetLabel(s)
		self.label:SetText(s)
		self:SetWidth(math.ceil(self.label:GetStringWidth()) + 20)
	end
	function b:Paint()
		local c = T[self.role]
		self:SetBackdropColor(c[1], c[2], c[3], self.hover and 0.18 or 0.06)
		self:SetBackdropBorderColor(c[1], c[2], c[3], 0.75)
		ink(self.label, self.role)
	end
	b:SetScript("OnEnter", function(self)
		self.hover = true
		self:Paint()
	end)
	b:SetScript("OnLeave", function(self)
		self.hover = false
		self:Paint()
	end)
	b:SetLabel(label)
	themed(function()
		b:Paint()
	end)
	return b
end

-- A fixed-width status box (PAID, AT LARGE, ELIMINATED ...).
local function makePill(parent, w)
	local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	p:SetSize(w, 16)
	p:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
	p.text = ptext(p, 9, nil, "CENTER", NUM)
	p.text:SetPoint("CENTER", 0, 0)
	function p:Set(s, role)
		local c = T[role]
		self.text:SetText(s)
		self.text:SetTextColor(c[1], c[2], c[3])
		self:SetBackdropBorderColor(c[1], c[2], c[3], 0.9)
	end
	return p
end

-- Anchored by its top-left corner, so the window grows and shrinks downwards and
-- the header never jumps when the page changes height.
local function savePosition()
	local l, t = frame:GetLeft(), frame:GetTop()
	if not l or not t then
		return
	end
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
	SG.db.settings.pos = { "TOPLEFT", "BOTTOMLEFT", l, t }
end

-- Space kept at the bottom of each page for its fixed parts (strip, boxes, form, footer).
local function bottomSpace()
	if mode == "pvp" then
		return 96
	elseif mode == "mine" then
		return 78
	elseif mode == "awards" or mode == "zones" or mode == "hiring" or mode == "contest" or mode == "huntform" then
		return 28
	elseif mode == "recall" then
		return form:IsShown() and 98 or 28
	elseif mode == "settings" then
		return 30
	elseif mode == "help" or mode == "welcome" then
		return 28
	end
	-- Production Report and Payroll: progress strip and footer (and the company quota)
	return (strip and strip.q and strip.q:IsShown()) and 86 or 56
end

-- Fit the window to what's on the page.
local function fitHeight()
	if empty:IsShown() then
		empty:ClearAllPoints()
		empty:SetPoint("TOP", paper, "TOP", 0, -(cursor + 22))
		cursor = cursor + 22 + math.ceil(empty:GetStringHeight()) + 8
	end
	local pageH = cursor + 14 + bottomSpace()
	frame:SetHeight(math.max(MIN_H, TITLE_H + 4 + pageH + INSET))
end

-- Where I stand on the salary ladder.
local function career()
	local honor = SG.honorCount(SG.me())
	local title, nextTitle, need, pay, nextPay = SG.jobTitle(SG.myName, honor)
	local from, to = 0, nil
	for i, t in ipairs(SG.TITLES) do
		if honor >= t[1] then
			from = t[1]
			to = SG.TITLES[i + 1] and SG.TITLES[i + 1][1]
		end
	end
	return {
		honor = honor, title = title, nextTitle = nextTitle, need = need, pay = pay or 0, nextPay = nextPay,
		to = to, share = (nextTitle and to) and (honor - from) / math.max(1, to - from) or 1,
	}
end

local function raiseText(c)
	if c.nextPay and c.nextPay > c.pay then
		return "+" .. SG.money(c.nextPay - c.pay) .. " a week"
	end
	return nil
end

local function ladderTooltip(owner)
	local lines, honor = SG.ladderLines()
	GameTooltip:SetOwner(owner, "ANCHOR_TOP")
	GameTooltip:AddLine("Job titles and salaries", 1, 1, 1)
	GameTooltip:AddLine(("By lifetime honorable gnomes. You have %d."):format(honor), MUTED[1], MUTED[2], MUTED[3])
	for _, l in ipairs(lines) do
		local c = l[3] and GOLD or TEXT
		GameTooltip:AddDoubleLine(l[1], l[2], c[1], c[2], c[3], c[1], c[2], c[3])
	end
	GameTooltip:Show()
end

-- The race icon ("raceicon-gnome-female"), from the game's atlases or the older
-- character-creation sheet. Returns false if this client has neither.
local RACE_SHEET = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Races"
local function setRaceIcon(tex, race, sex)
	local r, g = race:lower(), sex == 3 and "female" or "male"
	if C_Texture and C_Texture.GetAtlasInfo then
		for _, atlas in ipairs({ ("raceicon128-%s-%s"):format(r, g), ("raceicon-%s-%s"):format(r, g) }) do
			if C_Texture.GetAtlasInfo(atlas) then
				tex:SetTexCoord(0, 1, 0, 1)
				tex:SetAtlas(atlas)
				return true
			end
		end
	end
	local coords = RACE_ICON_TCOORDS and RACE_ICON_TCOORDS[race:upper() .. "_" .. g:upper()]
	if coords then
		tex:SetTexture(RACE_SHEET)
		tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
		return true
	end
	return false
end

-- "Gnome Rogue", from what we know of a spy's look, or nil.
local function lookText(name)
	local class, race = ns.Bounty.Face(name)
	race = race or (ns.Ledger.Victim(name) and "Gnome") -- the company has harvested them
	class = class or (ns.Gank and ns.Gank.Seen and ns.Gank.Seen(name))
	local raceName = race and (race == "Scourge" and "Undead" or race:gsub("(%l)(%u)", "%1 %2"))
	local className = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
	if raceName or className then
		local text = ((raceName or "") .. " " .. (className or "")):gsub("^ ", ""):gsub(" $", "")
		return text
	end
end

-- "Seen in Felwood, 20m ago" for a spy someone in the guild has spotted, plus a fuller
-- tooltip line; nil if nobody has.
local function seenText(name)
	local zone, t, by = ns.Bounty.LastSeen(name)
	if not t then
		return nil
	end
	local short = zone and ("Seen in %s, %s"):format(zone, SG.ago(t)) or ("Seen %s"):format(SG.ago(t))
	local who = by and (by == SG.myName and " by you" or (" by " .. SG.shortName(by))) or ""
	return short, ("Last seen%s%s, %s."):format(zone and (" in " .. zone) or "", who, SG.ago(t))
end

-- Spies: their race icon if anyone in the guild has seen them up close; the gnome icon if
-- the company has already harvested them (every harvest is a gnome, but the kill record
-- doesn't say male or female, so it shows the male one until someone sees them); else
-- their class icon; else the plain portrait.
local function setPortrait(tex, name)
	local class, race, sex = ns.Bounty.Face(name)
	if not race and ns.Ledger.Victim(name) then
		race = "Gnome"
	end
	if race and setRaceIcon(tex, race, sex) then
		return
	end
	class = class or (ns.Gank and ns.Gank.Seen and ns.Gank.Seen(name))
	local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
	if coords then
		tex:SetTexture(CLASS_ICONS)
		tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
	else
		tex:SetTexture(PORTRAIT)
		tex:SetTexCoord(0, 1, 0, 1)
	end
end

-- Crop a portrait to a circle, so square icons sit cleanly inside their ring.
local function roundMask(tex, parent)
	pcall(function()
		local m = parent:CreateMaskTexture()
		m:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		m:SetAllPoints(tex)
		tex:AddMaskTexture(m)
	end)
end

-- A small × that withdraws the spy report in its parent's cancelTarget (your own reports).
function withdrawButton(parent)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(16, 16)
	b.label = b:CreateFontString(nil, "OVERLAY")
	b.label:SetFont(FONT, 14, "")
	b.label:SetPoint("CENTER", 0, 1)
	b.label:SetText("×")
	local function paint(hover)
		local c = hover and T.red or T.muted
		b.label:SetTextColor(c[1], c[2], c[3])
	end
	b:SetScript("OnShow", function() paint(false) end)
	b:SetScript("OnEnter", function(self)
		paint(true)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Withdraw this report", 1, 1, 1)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function()
		paint(false)
		GameTooltip:Hide()
	end)
	b:SetScript("OnClick", function(self)
		local target = self:GetParent().cancelTarget
		if target then
			GameTooltip:Hide()
			local ok, err = ns.Bounty.Cancel(target)
			SG.print(ok and ("Spy report on " .. target .. " withdrawn.") or tostring(err))
		end
	end)
	b:Hide()
	return b
end

local function rewardValue(s)
	return SG.parseMoney(s) or 0 -- copper; anything that isn't an amount counts as nothing
end

---------------------------------------------------------------------------
-- Rows: one widget for every list, laid out per page.
---------------------------------------------------------------------------

-- Your row and the hovered row: a band that fades out at both ends instead of stopping dead.
local function paintRowBg(r)
	local c = (r.me and T.me) or (r.hovering and T.hover) or nil
	if c then
		tint(r.bg, c)
		r.bg:Show()
		if r.bgL then
			fade(r.bgL, "HORIZONTAL", c, 0, c[4] or 1)
			fade(r.bgR, "HORIZONTAL", c, c[4] or 1, 0)
		end
	else
		r.bg:Hide()
		if r.bgL then
			r.bgL:Hide()
			r.bgR:Hide()
		end
	end
end

local function makeRow()
	local r = CreateFrame("Frame", nil, paper)
	r:SetHeight(ROW_H)
	r.bg = solid(r, "BACKGROUND")
	r.bg:SetAllPoints()
	r.bgL = solid(r, "BACKGROUND")
	r.bgL:SetWidth(12)
	r.bgL:SetPoint("TOPRIGHT", r, "TOPLEFT")
	r.bgL:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
	r.bgL:Hide()
	r.bgR = solid(r, "BACKGROUND")
	r.bgR:SetWidth(12)
	r.bgR:SetPoint("TOPLEFT", r, "TOPRIGHT")
	r.bgR:SetPoint("BOTTOMLEFT", r, "BOTTOMRIGHT")
	r.bgR:Hide()
	r.line = rule(r, "soft")
	r.line:SetPoint("BOTTOMLEFT")
	r.line:SetPoint("BOTTOMRIGHT")
	-- A dashed line in place of the plain one (under #3 on the Production Report).
	r.dashes = CreateFrame("Frame", nil, r)
	r.dashes:SetHeight(1)
	r.dashes:SetPoint("BOTTOMLEFT")
	r.dashes:SetPoint("BOTTOMRIGHT")
	r.dashes:SetClipsChildren(true) -- drawn for the widest window, cut to this one
	for i = 0, math.floor(UI.MAX_W / 7) do
		local t = solid(r.dashes, "BORDER")
		t:SetSize(4, 1)
		t:SetPoint("LEFT", i * 7, 0)
		themed(function()
			tint(t, T.rule, T.hard * 0.7)
		end)
	end
	r.dashes:Hide()
	r.rank = ptext(r, 11, "muted", "CENTER", NUM)
	-- Rank box: one square at the start of the row holding the medal ring and the
	-- number, ringed or not, so every rank shares one centre. snapRanks() puts it on
	-- whole screen pixels after each layout, at any window size.
	-- The box is only an anchor: the rings stay textures of the row itself, because a
	-- child frame would draw over the row's text and hide the number.
	r.rankBox = CreateFrame("Frame", nil, r)
	r.rankBox:SetSize(18, 18)
	r.rankBox:SetPoint("CENTER", r, "LEFT", 9, 0)
	r.ringO = disc(r, 18, "ARTWORK", 0)
	r.ringI = disc(r, 14, "ARTWORK", 1)
	r.ringO:SetPoint("CENTER", r.rankBox, "CENTER")
	r.ringI:SetPoint("CENTER", r.rankBox, "CENTER")
	r.pRing = disc(r, 28, "ARTWORK", 0)
	r.portrait = r:CreateTexture(nil, "ARTWORK", nil, 2)
	r.portrait:SetSize(24, 24)
	r.portrait:SetPoint("CENTER", r.pRing, "CENTER", 0, 0)
	roundMask(r.portrait, r)
	r.dot = disc(r, 6, "ARTWORK", 3)
	r.name = ptext(r, 12, "ink")
	r.sub = ptext(r, 10, "muted", "LEFT", NARROW)
	r.star = r:CreateTexture(nil, "ARTWORK")
	r.star:SetTexture(STAR_TEX)
	r.star:SetSize(11, 11)
	r.star:SetPoint("LEFT", r.name, "RIGHT", 3, 0)
	r.medal = r:CreateTexture(nil, "ARTWORK") -- Employee of the Month
	r.medal:SetTexture(ns.Hall.MEDAL)
	r.medal:SetSize(12, 12)
	r.tag = ptext(r, 9, "red", "LEFT", NUM)
	r.c1 = ptext(r, 12, "ink", "RIGHT", NUM_BOLD)
	r.c2 = ptext(r, 12, "muted", "RIGHT", NUM)
	r.pill = makePill(r, 64)
	r.x = withdrawButton(r)
	r.bar = makeBar(r, 2) -- Hiring: progress to the next goal, under the name
	r.bar:Hide()
	r:EnableMouse(true)
	r:SetScript("OnEnter", function(self)
		self.hovering = true
		paintRowBg(self)
		if not self.tip then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		for idx, line in ipairs(self.tip) do
			if idx == 1 then
				GameTooltip:AddLine(line, 1, 1, 1)
			elseif idx == 2 and self.tipColor then
				GameTooltip:AddLine(line, self.tipColor[1], self.tipColor[2], self.tipColor[3])
			else
				GameTooltip:AddLine(line, MUTED[1], MUTED[2], MUTED[3])
			end
		end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", function(self)
		self.hovering = false
		paintRowBg(self)
		GameTooltip:Hide()
	end)
	r:SetScript("OnMouseUp", function(self, button)
		if button == "RightButton" and IsShiftKeyDown() and self.cancelTarget then
			-- Cancel refreshes the list, which clears self.cancelTarget, so keep a copy.
			local target = self.cancelTarget
			local ok, err = ns.Bounty.Cancel(target)
			SG.print(ok and ("Spy report on " .. target .. " withdrawn.") or tostring(err))
		elseif button == "LeftButton" and self.payId then
			UI.ConfirmSpyPaid(self.payId)
		elseif self.hireName and (button == "LeftButton" or (button == "RightButton" and IsShiftKeyDown())) then
			UI.ConfirmHire(self.hireName, button == "RightButton") -- the CEO: approve, or strike
		elseif button == "LeftButton" and self.contestPay then
			UI.ConfirmContestPaid(self.contestPay) -- the CEO: the contest prize is mailed
		end
	end)
	return r
end

-- Clear a row and lay it out. s: { rank, when, portrait, two, dot, c1W, c2W, pill, x }
local function setupRow(r, s, h)
	r:SetHeight(h)
	r:SetAlpha(1)
	r.me, r.tip, r.tipColor, r.cancelTarget, r.payId, r.hireName, r.contestPay = false, nil, nil, nil, nil, nil, nil
	r.line:Show()
	r.dashes:Hide()
	for _, part in ipairs({ r.ringO, r.ringI, r.pRing, r.portrait, r.dot, r.star, r.medal, r.pill, r.x, r.bar }) do
		part:Hide()
	end
	for _, fs in ipairs({ r.rank, r.name, r.sub, r.tag, r.c1, r.c2 }) do
		fs:ClearAllPoints()
		fs:SetText("")
		fs:SetFont(fs.font, fs.size, "")
	end
	ink(r.name, "ink")
	ink(r.c1, "ink")
	ink(r.c2, "muted")
	ink(r.rank, "muted")
	local x = 0
	r.ranked = s.rank and true or false
	if s.rank then
		r.rank:SetWidth(18)
		r.rank:SetJustifyH("CENTER")
		r.rank:SetPoint("CENTER", r.rankBox, "CENTER", 0, 0)
		x = 24
	elseif s.when then
		r.rank:SetWidth(34)
		r.rank:SetJustifyH("LEFT")
		r.rank:SetPoint("LEFT", 0, 0)
		x = 40
	elseif s.portrait then
		r.pRing:ClearAllPoints()
		r.pRing:SetPoint("LEFT", 0, 0)
		r.pRing:Show()
		r.portrait:Show()
		x = 36
	end
	local y = s.two and 6 or 0
	if s.dot and not T.classNames then
		r.dot:ClearAllPoints()
		r.dot:SetPoint("LEFT", x, y)
		r.dot:Show()
		x = x + 10
	end
	r.name:SetPoint("LEFT", x, y)
	r.sub:SetPoint("LEFT", x, -8)
	r.nameX = x
	local right = 0
	if s.x then
		r.x:ClearAllPoints()
		r.x:SetPoint("RIGHT", 0, 0)
		r.x:Show()
		right = 20
	end
	if s.pill then
		r.pill:ClearAllPoints()
		r.pill:SetPoint("RIGHT", -right, 0)
		r.pill:Show()
		right = right + s.pill + 8
	elseif s.c2W then
		r.c2:SetPoint("RIGHT", 0, 0)
		r.c2:SetWidth(s.c2W)
		right = s.c2W + 6
	end
	if s.c1W then
		r.c1:SetPoint("RIGHT", -right, 0)
		r.c1:SetWidth(s.c1W)
		right = right + s.c1W + 6
	end
	r.nameMax = CW - x - right
	r.sub:SetWidth(r.nameMax) -- the detail line never runs under the number columns
	paintRowBg(r)
end

-- Medal ring for ranks 1-3, plain number after.
-- Size of one screen pixel in this region's units (nil if the client can't say).
local function pixelSize(region)
	local ok, _, h = pcall(GetPhysicalScreenSize)
	local scale = region:GetEffectiveScale()
	if not ok or type(h) ~= "number" or h <= 0 or not scale or scale <= 0 then
		return nil
	end
	return 768 / (h * scale)
end

-- Optical centring for the narrow font, in units (positive = right / up). Measured in
-- game on 30 Nov 2026 with snapRanks: -0.8 left every digit 2.5 px low, and the 1
-- sat 1.5 px left of the ring's centre.
local DIGIT_NUDGE = { 0.35, 0.5, 0.25 }
local DIGIT_DROP = 0.3

local function setRank(r, rank)
	r.rank:SetText(rank)
	r.rank.nudge = DIGIT_NUDGE[rank] or 0
	local m = rank <= 3 and T.medals[rank]
	if m then
		tint(r.ringO, m)
		tint(r.ringI, T.paper)
		r.ringO:Show()
		r.ringI:Show()
		r.rank:SetTextColor(m[1], m[2], m[3])
	else
		ink(r.rank, "muted")
	end
end

-- Put every rank box on whole screen pixels, with an even pixel size, so its centre
-- falls on a pixel edge; the ring and the number then line up at any window size.
-- Runs after each layout and after the window is moved.
local function snapRanks()
	for _, r in ipairs(rows or {}) do
		local left, top, bottom = r:IsShown() and r.ranked and r:GetLeft(), r:GetTop(), r:GetBottom()
		local px = left and top and bottom and pixelSize(r)
		if px then
			local function whole(v)
				return math.floor(v / px + 0.5) * px
			end
			local size = 2 * math.max(1, math.floor(9 / px + 0.5)) * px -- about 18 units, even pixels
			local inner = size - 2 * math.max(1, math.floor(2 / px + 0.5)) * px
			local x0 = whole(left + 9 - size / 2)
			local y0 = whole((top + bottom) / 2 + size / 2)
			r.rankBox:ClearAllPoints()
			r.rankBox:SetPoint("TOPLEFT", r, "TOPLEFT", x0 - left, y0 - top)
			r.rankBox:SetSize(size, size)
			r.ringO:SetSize(size, size)
			r.ringI:SetSize(inner, inner)
			r.rank:ClearAllPoints()
			r.rank:SetWidth(size)
			r.rank:SetPoint("CENTER", r.rankBox, "CENTER", whole(r.rank.nudge or 0), whole(DIGIT_DROP))
		end
	end
end

-- Name, class colour or dot, optional star, medal and tag after it. Every name is the
-- same size: one too long for its row shows the first name and the surname's initial
-- ("Zul'mara S."), then the first name alone; hovering the row shows it in full. A place
-- (the Zones list) shrinks to fit instead, as "Eastern P." would say nothing.
local function setName(r, name, class, star, tag, medal, place)
	local extra = (star and 14 or 0) + (medal and 14 or 0)
	if tag then
		r.tag:SetText(tag)
		extra = extra + math.ceil(r.tag:GetStringWidth()) + 8
	end
	local maxW = math.max(40, r.nameMax - extra)
	if place then
		fitText(r.name, name, maxW)
	else
		local fs = r.name
		fs:SetFont(fs.font, fs.size, "")
		fs:SetWidth(0)
		fs:SetText(name or "")
		local first, rest = (name or ""):match("^(%S+)%s+(.+)$")
		if first and fs:GetStringWidth() > maxW then
			-- The initial is one whole letter, even an accented one (several bytes).
			fs:SetText(first .. " " .. (rest:match("^[%z\1-\127\194-\244][\128-\191]*") or "") .. ".")
			if fs:GetStringWidth() > maxW then
				fs:SetText(first)
			end
		end
		fs:SetWidth(math.min(math.ceil(fs:GetStringWidth()) + 1, maxW))
	end
	local cr, cg, cb = classColor(class)
	if T.classNames and class then
		r.name:SetTextColor(cr, cg, cb)
	else
		ink(r.name, "ink")
	end
	if r.dot:IsShown() then
		r.dot:SetVertexColor(cr, cg, cb)
	end
	r.star:SetShown(star == true)
	r.medal:SetShown(medal == true)
	local last = star and r.star or r.name
	if medal then
		r.medal:ClearAllPoints()
		r.medal:SetPoint("LEFT", last, "RIGHT", star and 2 or 3, 0)
		last = r.medal
	end
	if tag then
		r.tag:SetPoint("LEFT", last, "RIGHT", last == r.name and 8 or 4, 0)
	end
end

---------------------------------------------------------------------------
-- Layout helpers
---------------------------------------------------------------------------

-- Put a part on the page at the next free y.
local function place(w, h, gap)
	cursor = cursor + (gap or 0)
	w:ClearAllPoints()
	w:SetPoint("TOPLEFT", paper, "TOPLEFT", PAD, -cursor)
	w:SetWidth(CW)
	if h then
		w:SetHeight(h)
	end
	w:Show()
	cursor = cursor + w:GetHeight()
end

local function setHead(title, role, sub, right)
	heading:SetText(title)
	ink(heading, role or "accent")
	subtitle:SetText(sub or "")
	subtitle:SetShown(sub ~= nil)
	headRight:SetText(right or "")
	headRight:SetShown(right ~= nil)
	cursor = 16 + 22 + (sub and (math.ceil(subtitle:GetStringHeight()) + 6) or 0) + 16
end

-- Column header. s: { c0, name, nameX, c1, c1W, c2, c2W, right }
local function setHeads(s)
	heads.c0:SetText(s.c0 or "")
	heads.name:ClearAllPoints()
	heads.name:SetPoint("BOTTOMLEFT", s.nameX or 0, 4)
	heads.name:SetText(s.name or "")
	heads.c2:ClearAllPoints()
	heads.c1:ClearAllPoints()
	local right = s.right or 0
	-- A heading never gets cut ("REWA..."): it's right-aligned, so it can run left past a narrow
	-- column. A fixed room, not a measurement: the game can report the cut width right after a
	-- change, which is how the first try at this still showed "REWA...".
	local function fit(fs, text, w)
		fs:SetWidth(math.max(w, 90))
		fs:SetText(text or "")
	end
	heads.c2:SetPoint("BOTTOMRIGHT", -right, 4)
	fit(heads.c2, s.c2, s.c2W or 60)
	right = right + (s.c2W or 0) + 6
	heads.c1:SetPoint("BOTTOMRIGHT", -right, 4)
	fit(heads.c1, s.c1, s.c1W or 60)
	place(heads, 18)
	cursor = cursor + 4
end

-- Mouse-wheel scrolling: the first row shown on this page, kept in range.
local function firstRow(total, visible)
	pageTotal, pageVisible = total, visible
	local maxOff = math.max(0, total - visible)
	local off = math.max(0, math.min(offsets[mode] or 0, maxOff))
	offsets[mode] = off
	if total > visible then
		heads.more:SetText(("%d-%d of %d"):format(off + 1, math.min(off + visible, total), total))
		heads.more:Show()
	else
		heads.more:Hide()
	end
	return off
end

function UI.Scroll(delta)
	if pageTotal <= pageVisible then
		return
	end
	offsets[mode] = math.max(0, math.min((offsets[mode] or 0) + delta * 3, pageTotal - pageVisible))
	UI.Refresh()
end

-- The progress strip at the bottom of the Production Report and Payroll.
local function showStrip(left)
	local c = career()
	strip.left:SetText(left or ("You  ·  |cff%s%s|r"):format(hex(T.accent), c.title))
	local room = CW - math.ceil(strip.left:GetStringWidth()) - 12
	local options
	if not c.nextTitle then
		options = { "Top of the ladder" }
	else
		local base, acc = ("%d to %s"):format(c.need, c.nextTitle), hex(T.accent)
		options = {}
		if raiseText(c) then
			options[#options + 1] = base .. ("  ·  |cff%s%s|r"):format(acc, raiseText(c))
			options[#options + 1] = base .. ("  ·  |cff%s+%s|r"):format(acc, SG.money(c.nextPay - c.pay))
		end
		options[#options + 1] = base
		options[#options + 1] = ("%d to next title"):format(c.need)
	end
	for _, text in ipairs(options) do
		strip.right:SetText(text)
		if strip.right:GetStringWidth() <= room then
			break
		end
	end
	strip.bar:SetValue(c.share, CW)
	strip:Show()
	return c
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------

-- Tooltip lines for a coworker's row.
local function coworkerTip(r, name, e, isMe)
	local title, _, _, pay = SG.jobTitle(name, SG.honorCount(e))
	if pay > 0 then
		title = title .. "  ·  " .. SG.money(pay) .. " a week"
	end
	if name == champion then
		title = title .. "  ·  Employee of the Week"
	end
	if name == band.medalist then
		title = title .. "  ·  Employee of " .. band.medalMonth
	end
	local last = "No harvests yet"
	if e and e.lastVictim then
		last = ("Last harvest: %s, %s"):format(e.lastVictim, SG.ago(e.lastKill))
	elseif e and e.lastKill then
		last = "Last harvest " .. SG.ago(e.lastKill)
	end
	r.tipColor = ACCENT
	r.tip = { SG.shortName(name), title, last }
	local recalls = ns.Bounty.CompletedBy(name)
	if recalls > 0 then
		r.tip[#r.tip + 1] = ("Spies eliminated: %d"):format(recalls)
	end
	if isMe then
		r.tip[#r.tip + 1] = "That's you"
	elseif e and e.seen then
		r.tip[#r.tip + 1] = "Online " .. SG.ago(e.seen)
	else
		r.tip[#r.tip + 1] = "Heard through coworkers"
	end
	if e and (e.bad or 0) > 0 then
		r.tip[#r.tip + 1] = ("|cffd08050%d report(s) rejected as invalid|r"):format(e.bad)
	end
end

local BOARDS = {
	week = { title = "PRODUCTION REPORT",
		sub = "Kill gnomes in world PvP to climb and get promoted.",
		heads = { c0 = "NO.", name = "EMPLOYEE", nameX = 24, c1 = "POINTS", c1W = 52, c2 = "GNOMES", c2W = 46 },
		row = { rank = true, dot = true, c1W = 52, c2W = 46 }, h = ROW_H },
	all = { title = "PRODUCTION REPORT",
		sub = "Kill gnomes in world PvP to climb and get promoted.",
		heads = { c0 = "NO.", name = "EMPLOYEE", nameX = 24, c1 = "HONORABLE", c1W = 60, c2 = "GNOMES", c2W = 46 },
		row = { rank = true, dot = true, c1W = 60, c2W = 46 }, h = ROW_H },
	pvp = { title = "FIELD REPORT", sub = "Every Alliance player killed in the open world.",
		heads = { c0 = "NO.", name = "EMPLOYEE", nameX = 24, c1 = "WEEK", c1W = 44, c2 = "LIFETIME", c2W = 56 },
		row = { rank = true, dot = true, c1W = 44, c2W = 56 }, h = ROW_H },
}

local function fillBoardRow(r, rank, row, isMe, above)
	local cfg = BOARDS[mode]
	setupRow(r, cfg.row, cfg.h)
	setRank(r, rank)
	local e = row.e
	local tag
	if mode == "week" and isMe and above and above.points > row.points then
		tag = SG.points(above.points - row.points) .. " to #" .. (rank - 1) -- the next place up
	end
	setName(r, SG.shortName(row.name), e and e.class, mode == "week" and row.name == champion, tag,
		row.name == band.medalist)
	local active = e and math.max(e.seen or 0, e.u or 0) or 0
	if e and not isMe and (SG.now() - active) > STALE_DAYS * 86400 then
		r.name:SetAlpha(0.5)
	else
		r.name:SetAlpha(1)
	end
	coworkerTip(r, row.name, e, isMe)
	if mode == "week" then
		r.c1:SetText(SG.points(row.points))
		r.c2:SetText(row.kills)
		r.tip[#r.tip + 1] = ("This week: %d gnome%s, %s points%s"):format(row.kills, row.kills == 1 and "" or "s",
			SG.points(row.points), row.assists > 0 and (", " .. row.assists .. " assists") or "")
	elseif mode == "pvp" then
		r.c1:SetText(row.kills)
		r.c2:SetText(row.assists)
		r.tip[#r.tip + 1] = ("Alliance killed: %d this week, %d lifetime"):format(row.kills, row.assists)
		r.tip[#r.tip + 1] = ("Of those, gnomes: %d this week, %d lifetime"):format((SG.weekCounts(e or {}, SG.weekId())), e and e.total or 0)
	else
		-- All time: honorable gnomes (what titles count) and every gnome harvested.
		local honor = SG.honorCount(e)
		r.c1:SetText(honor)
		r.c2:SetText(row.kills)
		r.tip[#r.tip + 1] = ("All time: %d gnome%s, %d honorable%s"):format(row.kills, row.kills == 1 and "" or "s",
			honor, row.assists > 0 and (", " .. row.assists .. " assists") or "")
	end
	r.me = isMe
	paintRowBg(r)
end

-- This week's band while a hunt is on: where, who leads, the gnomes so far and the time
-- left, with JOIN (END for the leader). False if no hunt is on. (Contests are on the PvP tab.)
function UI.EventBand()
	local now = SG.now()
	local hunt = ns.Hunt.Current()
	if not hunt then
		return false
	end
	band.pts:SetText("")
	band.name:SetText("")
	band.full = nil
	local n, staff = ns.Hunt.Tally(hunt)
	local leader = SG.shortName(hunt.by)
	local first = leader:match("^(%S+)") or leader
	local running = ns.Hunt.IsLive(hunt)
	band.star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
	local label, details
	if running then
		local left = SG.duration(hunt.stop - now)
		label = "Hunt in " .. hunt.zone
		details = { ("%s  ·  %d gnome%s so far  ·  %s left"):format(leader, n, n == 1 and "" or "s", left),
			("%s  ·  %d gnome%s  ·  %s"):format(first, n, n == 1 and "" or "s", left), ("%s  ·  %s"):format(first, left), left }
	else -- planned: when it starts
		local wait = "starts in " .. SG.duration(hunt.start - now)
		label = ("Hunt in %s at %s"):format(hunt.zone, ns.Contest.Clock(hunt.start))
		details = { ("%s  ·  %s"):format(leader, wait), ("%s  ·  %s"):format(first, wait), wait }
	end
	local mine = hunt.by == SG.myName
	band.btn:SetLabel(mine and "END" or "JOIN")
	band.btn.role = mine and "red" or "accent"
	band.btn:SetScript("OnClick", function()
		if mine then
			local _, text = ns.Hunt.End()
			SG.print(text)
		else
			ns.Hunt.Join(hunt)
		end
		UI.Refresh()
	end)
	band.tipLines = { "Hunting party", ("Led by %s  ·  %s to %s"):format(leader, ns.Contest.Clock(hunt.start), ns.Contest.Clock(hunt.stop)),
		running and (" %d gnome%s so far in %s, by %d staff."):format(n, n == 1 and "" or "s", hunt.zone, staff)
			or (" Planned: gnomes harvested in %s count once it starts."):format(hunt.zone),
		mine and (running and " END stops it early." or " END calls it off.") or " JOIN whispers the leader for an invite." }
	band.btn:Paint()
	band.btn:Show()
	ink(band.label, "gold")
	-- Two lines: the name (shrinking a little if it must), then as much detail as fits.
	band.label:ClearAllPoints()
	band.label:SetPoint("TOPLEFT", band.star, "TOPRIGHT", 6, 6)
	local room = CW - 8 - 14 - 6 - math.ceil(band.btn:GetWidth()) - 4 - 8
	fitText(band.label, label, room)
	band.detail:SetText("")
	for _, d in ipairs(details) do
		band.detail:SetText(d)
		if band.detail:GetStringWidth() <= room then
			break
		end
		band.detail:SetText("")
	end
	band.event = "hunt"
	return true
end

local function refreshBoard()
	local cfg = BOARDS[mode]
	setHead(cfg.title, nil, cfg.sub)
	local report = mode == "week" or mode == "all"
	if report then
		-- This week's action, on a row under the description: officers (and the CEO) call a
		-- hunt while none is on.
		if mode == "week" and not SG.demo and SG.guildMaster and not ns.Hunt.Current()
			and (SG.isCEO(SG.myName) or SG.IsOfficer(SG.myName) == true) then
			local y = cursor - 10
			periodSwitch.hunt:ClearAllPoints()
			periodSwitch.hunt:SetPoint("TOPLEFT", paper, "TOPLEFT", PAD, -y)
			periodSwitch.hunt:Show()
			cursor = y + 20 + 12
		end
		periodSwitch.paint()
		place(periodSwitch, 16)
		cursor = cursor + 12
	elseif mode == "pvp" then
		pvpSwitch.paint()
		place(pvpSwitch, 16)
		cursor = cursor + 12
	end

	local list = {}
	for _, row in ipairs(SG.ranked(mode)) do
		if row.kills > 0 or row.assists > 0 then
			list[#list + 1] = row
		end
	end
	local myRank
	for i, row in ipairs(list) do
		if row.name == SG.myName then
			myRank = i
		end
	end

	-- Employee of the Week on This week. All time: last month's Employee of the Month,
	-- with the medal (the week's until a month has one).
	local monthly = report and mode == "all" and band.medalist
	if mode == "week" and UI.EventBand() then
		place(band, 34) -- a hunt that's on, in the band's place (two lines)
		cursor = cursor + 12
	elseif report and (champion or monthly) then
		local full
		band.tipLines = nil
		if monthly then
			local t = band.medalTally
			band.star:SetTexture(ns.Hall.MEDAL)
			band.label:SetText("Employee of " .. band.medalMonth)
			band.pts:SetText(t.wins == 1 and "1 week" or (t.wins .. " weeks"))
			full = SG.shortName(band.medalist)
			band.tipLines = { "Employee of the Month", full,
				(" %s  ·  %d of %d weeks won  ·  %s points"):format(band.medalMonth, t.wins, t.weeks or t.wins, SG.points(t.pts)),
				" The most Employee of the Week titles that month." }
		else
			band.star:SetTexture(STAR_TEX)
			band.label:SetText("Employee of the Week") -- the Hiring page borrows the band for its goal
			local _, pts = SG.lastWeekWinner()
			band.pts:SetText(pts .. " pts")
			band.ptsText = pts .. " points"
			full = SG.shortName(champion)
		end
		local room = CW - 36 - math.ceil(band.label:GetStringWidth()) - 16
		-- The full name comes first: the points step aside (to the tooltip) when both don't
		-- fit, and only a name too long for the whole band falls back to the first name.
		-- Always the band's one size, like the names on the board.
		fitText(band.name, full, room - math.ceil(band.pts:GetStringWidth()) - 6, true)
		if band.name:IsTruncated() then
			band.pts:SetText("")
			fitText(band.name, full, room, true)
			if band.name:IsTruncated() then
				fitText(band.name, full:match("^(%S+)") or full, room, true)
			end
		end
		band.full = full
		place(band, 26)
		cursor = cursor + 12
	end

	if #list == 0 then
		empty:SetText(mode == "pvp" and "No Alliance killed yet.\n\nEvery Alliance player you kill in the\nopen world counts here, gnome or not."
			or ((mode == "week" and "No gnomes harvested this week." or "No gnomes harvested yet.")
				.. "\n\nLand the killing blow on a gnome\nin the open world to start production."))
		empty:Show()
	else
		setHeads(cfg.heads)
		local off = firstRow(#list, PAGE_ROWS)
		for i = 1, PAGE_ROWS do
			local idx = off + i
			local row = list[idx]
			if row then
				fillBoardRow(rows[i], idx, row, row.name == SG.myName, list[idx - 1])
				place(rows[i])
				if report and idx == 3 and #list > 3 then
					-- Top 3 end here: a dashed line instead of the plain one, same spacing.
					rows[i].line:Hide()
					rows[i].dashes:Show()
				end
			end
		end
		-- My own row, pinned under the page when it's scrolled off.
		if myRank and (myRank <= off or myRank > off + PAGE_ROWS) then
			fillBoardRow(rows[MAX_ROWS], myRank, list[myRank], true, list[myRank - 1])
			place(rows[MAX_ROWS], nil, 6)
		end
	end

	local cur = SG.weekId()
	if mode == "pvp" then
		local e = SG.me()
		local wk, life = SG.pvpCounts(e, cur)
		local gn = SG.weekCounts(e, cur)
		stats[1].value:SetText(wk)
		stats[1].sub:SetText(myRank and ("rank #" .. myRank) or "not ranked yet")
		stats[2].value:SetText(gn)
		stats[3].value:SetText(life)
		for _, s in ipairs(stats) do
			s:Show()
		end
		local company = 0
		for _, p in pairs(SG.db.players) do
			company = company + (SG.pvpCounts(p, cur))
		end
		footL:SetText("Resets in " .. SG.duration(SG.secondsUntilReset()))
		footR:SetText(("Company this week: |cff%s%d|r Alliance"):format(hex(T.ink), company))
	else
		showStrip()
		if mode == "week" then
			local company = 0
			for _, p in pairs(SG.db.players) do
				company = company + (SG.weekCounts(p, cur))
			end
			footL:SetText("Resets in " .. SG.duration(SG.secondsUntilReset()))
			footR:SetText(("Company this week: |cff%s%d|r gnome%s"):format(hex(T.ink), company, company == 1 and "" or "s"))
			local q = ns.Quota.Current()
			if q then
				local count, who = ns.Quota.Progress()
				local Q = strip.q
				strip:ClearAllPoints()
				strip:SetPoint("BOTTOMLEFT", PAD, 62)
				Q.left:SetText(("Company quota  ·  |cff%s%d / %d gnomes|r"):format(hex(T.gold), count, q.target))
				Q.right:SetText(count >= q.target and ("|cff%sMet|r"):format(hex(T.accent)) or ((q.target - count) .. " to go"))
				Q.bar:SetValue(count / q.target, CW)
				Q:Show()
				footR:SetText(q.bonus > 0 and ("Bonus |cff%s%dg|r  ·  %d chipped in"):format(hex(T.gold), q.bonus, #who)
					or (#who .. " chipped in"))
			end
		else
			local company = 0
			for _, p in pairs(SG.db.players) do
				company = company + (p.total or 0)
			end
			local e = SG.me()
			footL:SetText(myRank and ("Your rank #%d of %d"):format(myRank, #list) or "Not ranked yet")
			footR:SetText(("Company all time: |cff%s%d|r gnome%s"):format(hex(T.ink), company, company == 1 and "" or "s"))
		end
	end
end

-- PvP tab, Zones: the hunting grounds. Zones ranked by company gnome kills this month
-- (the 30 days of kill records every client keeps), then all time (kept for good from
-- 0.22 on). Every harvest made with 0.22 or later also carries its spot on the map.
local function refreshZones()
	setHead("FIELD REPORT", nil, "Where the company harvests its gnomes.")
	pvpSwitch.paint()
	place(pvpSwitch, 16)
	cursor = cursor + 12

	local list = {}
	for _, z in ipairs(ns.Ledger.Zones()) do
		if z.n > 0 or z.month > 0 then
			list[#list + 1] = z
		end
	end
	local month = 0
	for _, z in ipairs(list) do
		month = month + z.month
	end
	if #list == 0 then
		empty:SetText("No hunting grounds on record yet.\n\nEvery gnome the company harvests\nputs its zone on this list.")
		empty:Show()
	else
		setHeads({ c0 = "NO.", name = "ZONE", nameX = 24, c1 = "MONTH", c1W = 44, c2 = "ALL TIME", c2W = 56 })
		local off = firstRow(#list, PAGE_ROWS)
		for i = 1, PAGE_ROWS do
			local idx = off + i
			local z = list[idx]
			if z then
				local r = rows[i]
				setupRow(r, { rank = true, c1W = 44, c2W = 56 }, ROW_H)
				setRank(r, idx)
				setName(r, z.zone, nil, nil, nil, nil, true)
				r.c1:SetText(z.month)
				r.c2:SetText(z.n)
				r.tipColor = ACCENT
				r.tip = { z.zone, ("%d gnome%s this month, %d all time"):format(z.month, z.month == 1 and "" or "s", z.n) }
				if z.hx then
					r.tip[#r.tip + 1] = ("Hot spot this month: around %d, %d (from %d kill%s)"):format(
						math.floor(z.hx * 100 + 0.5), math.floor(z.hy * 100 + 0.5), z.hn, z.hn == 1 and "" or "s")
				end
				if z.last and z.lastBy then
					r.tip[#r.tip + 1] = ("Last harvest: %s, %s"):format(SG.shortName(z.lastBy), SG.ago(z.last))
				end
				place(r)
				if idx == 3 and #list > 3 then
					r.line:Hide()
					r.dashes:Show()
				end
			end
		end
	end
	local since = SG.db.zonesSince
	footL:SetText(since and ("Counting since " .. date("%d %b %Y", since)) or "")
	footR:SetText(("Company this month: |cff%s%d|r gnome%s"):format(hex(T.ink), month, month == 1 and "" or "s"))
end

-- "Grimtusk" from "Grimtusk Bloodfang": the short form for crowded detail lines.
local function firstName(name)
	return (SG.shortName(name) or ""):match("^(%S+)") or SG.shortName(name)
end

local function refreshRecalls()
	local list = ns.Bounty.List()
	local now = SG.now()
	local open = ns.Bounty.OpenCount()
	setHead("CORPORATE SPIES", "red", "First kill collects the reward.",
		open == 1 and "1 at large" or (open .. " at large"))

	-- Most wanted: the open report with the biggest reward.
	local best
	for i, row in ipairs(list) do
		if row.state == "open" and (not best or rewardValue(row.b.reward) > rewardValue(list[best].b.reward)) then
			best = i
		end
	end
	card.cancelTarget, card.tip, card.tipColor = nil, nil, GOLD
	if best then
		local b = list[best].b
		setPortrait(card.portrait, b.target)
		fitText(card.name, b.target, CW - 66 - 12)
		local seen, seenTip = seenText(b.target)
		card.detail:SetText(("%s  ·  %s left"):format(seen or ("By " .. firstName(b.poster)), SG.duration(b.expires - now)))
		fitText(card.reward, SG.rewardText(b.reward, 14), 90)
		card.tip = { b.target, "Reward: " .. SG.rewardText(b.reward), ("Posted by %s, %s"):format(SG.shortName(b.poster), SG.ago(b.created)),
			"Kill them in the open world to claim it." }
		if seenTip then
			table.insert(card.tip, 2, seenTip)
		end
		if lookText(b.target) then
			table.insert(card.tip, 2, lookText(b.target))
		end
		if b.poster == SG.myName then
			card.cancelTarget = b.target
			card.tip[#card.tip + 1] = "Your report: click × to withdraw it."
		end
		card.x:SetShown(card.cancelTarget ~= nil)
		place(card, 64)
		cursor = cursor + 14
	end

	local cases = {}
	for i, row in ipairs(list) do
		if i ~= best then
			cases[#cases + 1] = row
		end
	end
	if #cases > 0 then
		setHeads({ name = "OTHER CASES", c1 = "REWARD", c1W = 34, c2 = "STATUS", c2W = 64 })
		local off = firstRow(#cases, CASE_ROWS)
		for i = 1, CASE_ROWS do
			local row = cases[off + i]
			if row then
				local r, b, state = rows[i], row.b, row.state
				local mine = state == "open" and b.poster == SG.myName
				setupRow(r, { portrait = true, two = true, pill = 64, c1W = 34, x = mine }, CASE_H)
				setPortrait(r.portrait, b.target)
				setName(r, b.target, ns.Gank and ns.Gank.Seen and ns.Gank.Seen(b.target))
				fitText(r.c1, SG.rewardText(b.reward, 11), 40)
				r.tipColor = GOLD
				r.tip = { b.target, "Reward: " .. SG.rewardText(b.reward), ("Posted by %s, %s"):format(SG.shortName(b.poster), SG.ago(b.created)) }
				if lookText(b.target) then
					table.insert(r.tip, 2, lookText(b.target))
				end
				if state == "open" then
					tint(r.pRing, T.red)
					r.pill:Set("AT LARGE", "red")
					ink(r.c1, "gold")
					local seen, seenTip = seenText(b.target)
					r.sub:SetText(seen or ("By %s  ·  %s left"):format(firstName(b.poster), SG.duration(b.expires - now)))
					if seenTip then
						r.tip[#r.tip + 1] = seenTip
						r.tip[#r.tip + 1] = SG.duration(b.expires - now) .. " left."
					end
					r.tip[#r.tip + 1] = "Kill them in the open world to claim it."
					if b.poster == SG.myName then
						r.cancelTarget = b.target
						r.tip[#r.tip + 1] = "Your report: click × to withdraw it."
					end
				elseif state == "claimed" then
					local c = row.claim
					local where = (c.zone and c.zone ~= "") and ("  ·  " .. c.zone) or ""
					local killer = c.claimer == SG.myName and "you" or firstName(c.claimer)
					tint(r.pRing, T.accent)
					ink(r.c1, "accent")
					r.tip[#r.tip + 1] = ("Eliminated by %s%s, %s"):format(SG.shortName(c.claimer), where, SG.ago(c.t))
					-- The reward: everyone sees PAID once the CEO has paid it. Only the CEO (and
					-- demo mode, to preview it) sees TO PAY, and clicks the case to mark it paid.
					r.pill:Set("ELIMINATED", "accent")
					r.sub:SetText(("by %s  ·  %s"):format(killer, SG.ago(c.t)))
					if ns.Bounty.Owes(b, c) then
						if row.paid then
							r.pill:Set("PAID", "accent")
							r.tip[#r.tip + 1] = ("Reward paid by %s, %s."):format(SG.shortName(row.paid.by), SG.ago(row.paid.t))
						elseif SG.isCEO(SG.myName) or SG.demo then
							r.pill:Set("TO PAY", "gold")
							r.sub:SetText(("Pay %s %s"):format(firstName(c.claimer), SG.rewardText(b.reward, 10)))
							r.tip[#r.tip + 1] = ("Mail %s the reward, then click here to mark it paid."):format(SG.shortName(c.claimer))
							if SG.isCEO(SG.myName) then
								r.payId = b.id
							end
						end
					end
				else
					tint(r.pRing, T.muted)
					r.pill:Set("EXPIRED", "muted")
					ink(r.c1, "muted")
					r.sub:SetText("Expired, clears after a day")
					r:SetAlpha(0.6)
				end
				place(r)
			end
		end
	end
	if #list == 0 then
		empty:SetText("No corporate spies reported.\n\nWe have a zero tolerance policy for\ncorporate espionage. If you are\nsuspected, it's on sight.")
		empty:Show()
	end

	form:SetShown(SG.IsOfficer(SG.myName) == true)
	local mine = ns.Bounty.CompletedBy(SG.myName)
	footL:SetText(mine > 0 and ("You've eliminated |cff%s%d|r"):format(hex(T.accent), mine) or "Eliminate a spy to collect")
end

local function refreshMine()
	local list = SG.db.recent[SG.myName] or {}
	setHead("LAB LOG", nil, #list > 0 and ("Your last %d harvests."):format(#list) or "Your harvests show up here.")
	labSwitch.paint()
	place(labSwitch, 16)
	cursor = cursor + 12
	if #list > 0 then
		setHeads({ c0 = "WHEN", name = "GNOME", nameX = 40, c2 = "POINTS", c2W = 44 })
		local off = firstRow(#list, PAGE_ROWS)
		for i = 1, PAGE_ROWS do
			local k = list[off + i]
			if k then
				local r = rows[i]
				setupRow(r, { when = true, two = true, c2W = 44 }, ROW2_H)
				r.rank:SetText((SG.ago(k.t):gsub(" ago", "")))
				setName(r, (k.name or "Unknown gnome") .. (k.test and " (test)" or ""))
				local detail = { k.zone or "Unknown zone" }
				local v = not k.test and ns.Ledger.Victim(k.name, k.realm)
				if v and v.n > 1 then
					detail[#detail + 1] = ("smoked %d×"):format(v.n)
					local label = ns.Ledger.Label(v.n)
					if label then
						detail[#detail + 1] = label:lower()
					end
				end
				if k.assist then
					detail[#detail + 1] = "assist"
				elseif k.lvl and k.myLvl and not SG.honorable(k.myLvl, k.lvl) then
					detail[#detail + 1] = "grey"
				end
				r.sub:SetText(table.concat(detail, "  ·  "))
				if k.assist then
					r.c2:SetText("-")
					r:SetAlpha(0.7)
				elseif k.pts then
					ink(r.c2, "accent")
					r.c2:SetText("+" .. SG.points(k.pts))
				end
				r.tip = { k.name or "Unknown gnome", k.zone or "Unknown zone", SG.ago(k.t) }
				if k.pts then
					r.tip[#r.tip + 1] = ("+%s points (level %s vs your %s)"):format(SG.points(k.pts),
						k.lvl and (k.lvl < 0 and "??" or k.lvl) or "unknown", k.myLvl or "?")
				end
				if v and v.n > 1 then
					r.tip[#r.tip + 1] = ("Smoked by the company %d×"):format(v.n)
				end
				place(r)
			end
		end
	end

	-- Your career: only here.
	local c = career()
	careerBox.count:SetText(c.nextTitle and ("%d / %d honorable gnomes"):format(c.honor, c.to) or (c.honor .. " honorable gnomes"))
	careerBox.cur:SetText(c.title)
	careerBox.nxt:SetText(c.nextTitle or "")
	local barW = CW - 20 - math.ceil(careerBox.cur:GetStringWidth()) - math.ceil(careerBox.nxt:GetStringWidth()) - 20
	careerBox.bar:SetValue(c.share, barW)
	local pays = SG.paysSalaries() -- without a payroll, titles carry no salary line
	careerBox.payNow:SetText(not pays and "" or (c.pay > 0 and (SG.money(c.pay) .. " a week") or "unpaid"))
	careerBox.togo:SetText(c.nextTitle and (c.need .. " more to go") or "top of the ladder")
	local nextPay = ""
	if c.nextTitle and pays then
		nextPay = ("|cff%s%s|r"):format(hex(T.gold), (c.nextPay or 0) > 0 and (SG.money(c.nextPay) .. " a week") or "unpaid")
		if raiseText(c) then
			nextPay = nextPay .. ("  |cff%s+%s|r"):format(hex(T.accent), SG.money(c.nextPay - c.pay))
		end
	end
	careerBox.payNext:SetText(nextPay)
	careerBox:Show()
end

-- Lab Log, Commendations view: a summary, three rows of five badges, latest and next.
local AWARD_RING = { 0.788, 0.651, 0.290 }  -- gold, like the crest ring
local AWARD_LOCK = { 0.353, 0.275, 0.125 }  -- dull bronze

local function dayLabel(t)
	return (date("%d %b", t):gsub("^0", ""))
end

local function awardTooltip(b)
	local r = b.row
	if not r then
		return
	end
	local a = r.a
	GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
	local secret = a.hidden and not r.earned
	GameTooltip:AddLine(secret and "Hidden commendation" or a.name, 1, 1, 1)
	GameTooltip:AddLine(secret and "Keep harvesting to find out." or a.desc, GOLD[1], GOLD[2], GOLD[3], true)
	if r.earned then
		if (r.at or 0) > 0 then
			GameTooltip:AddLine("Earned " .. dayLabel(r.at) .. (r.where and (", " .. r.where) or ""), MUTED[1], MUTED[2], MUTED[3])
		else
			GameTooltip:AddLine("Earned before records began", MUTED[1], MUTED[2], MUTED[3])
		end
	elseif r.goal and not secret then
		GameTooltip:AddLine(("Progress: %d / %d"):format(r.cur or 0, r.goal), MUTED[1], MUTED[2], MUTED[3])
	end
	local others, first = ns.Awards.Holders(a.id)
	if r.first then
		GameTooltip:AddLine(STAR .. " First in the company", GOLD[1], GOLD[2], GOLD[3])
	elseif first then
		GameTooltip:AddLine("First in the company: " .. first, MUTED[1], MUTED[2], MUTED[3])
	end
	if #others > 0 then
		local shown = {}
		for i = 1, math.min(5, #others) do
			shown[i] = others[i]
		end
		local more = #others > 5 and (" +" .. (#others - 5)) or ""
		GameTooltip:AddLine((r.earned and "Also earned by " or "Earned by ") .. table.concat(shown, ", ") .. more,
			MUTED[1], MUTED[2], MUTED[3], true)
	end
	GameTooltip:Show()
end

local function paintBadge(b)
	local r = b.row
	local earned = r and r.earned
	local c = earned and AWARD_RING or AWARD_LOCK
	local lift = b.hover and 0.25 or 0
	b.ring:SetVertexColor(math.min(1, c[1] + lift), math.min(1, c[2] + lift), math.min(1, c[3] + lift), 1)
	local secret = r and r.a.hidden and not earned
	b.icon:SetTexture(secret and ns.Awards.HIDDEN_ICON or (r and r.a.icon))
	b.icon:SetDesaturated(not earned)
	b.icon:SetAlpha(earned and 1 or 0.35)
	b.star:SetShown(r and r.first or false)
	b.prog:SetText((r and not earned and r.goal and not secret and not r.a.title) and ("%d / %d"):format(r.cur or 0, r.goal) or "")
end

local function refreshAwards()
	setHead("LAB LOG", nil, "Your record with the company.")
	labSwitch.paint()
	place(labSwitch, 16)
	cursor = cursor + 12

	local view, earned, firsts = ns.Awards.View()
	local p = awardsPanel
	p.count:SetText(("|cff%s%d|r of %d earned"):format(hex(T.ink), earned, #view))
	p.firsts:SetText(firsts > 0 and (STAR .. (" %d first%s in the company"):format(firsts, firsts == 1 and "" or "s")) or "")
	p.bar:SetValue(earned / math.max(1, #view), CW)
	local slot = { 0, 0, 0 }
	for _, r in ipairs(view) do
		local row = r.a.row
		slot[row] = slot[row] + 1
		local b = p.badges[row][slot[row]]
		if b then
			b.row = r
			paintBadge(b)
		end
	end
	place(p)

	local latest, nextUp = ns.Awards.Latest(view)
	footL:SetText(latest and ("Latest: %s  ·  %s"):format(latest.a.name, SG.ago(latest.at)) or
		(earned > 0 and (earned .. " earned") or "None yet: harvest a gnome"))
	footR:SetText(nextUp and ("Next: %s %d/%d"):format(nextUp.a.name, nextUp.cur or 0, nextUp.goal) or "")
end

local function refreshPayroll()
	local week, preview = ns.Payroll.ViewWeek()
	local record = not preview and ns.Payroll.Record(week)
	local list, total, percent = ns.Payroll.Compute(week, preview, record and record.percent or nil)
	local ceo = SG.isCEO(SG.myName)
	local sub
	if preview then
		sub = "This week so far. No work, no pay."
	elseif record then
		sub = ("Week ending %s. Paid by the CEO."):format(ns.Hall.WeekLabel(week))
	elseif ceo then
		sub = ("Week ending %s. Mail these salaries, then type /gnomes payroll paid."):format(ns.Hall.WeekLabel(week))
	else
		sub = ("Week ending %s. The CEO pays by mail. No work, no pay."):format(ns.Hall.WeekLabel(week))
	end
	if percent < 100 then
		sub = sub .. (" Budget cap: %d%% of full pay."):format(percent)
	end
	setHead("PAYROLL", nil, sub)
	-- The pill is about the week's payroll as a whole; a single row never says "unpaid".
	if preview then
		headPill:Set("PREVIEW", "muted")
	elseif record then
		headPill:Set("PAID", "accent")
	else
		headPill:Set(ceo and "TO PAY" or "NOT PAID", "red")
	end
	headPill:Show()
	actionBtn:SetLabel("DONE")
	actionBtn:Show()

	local myRow
	for i, row in ipairs(list) do
		if row.name == SG.myName then
			myRow = i
		end
	end
	local function fill(r, row)
		setupRow(r, { dot = true, two = true, c1W = 44, c2W = 56 }, ROW2_H)
		setName(r, SG.shortName(row.name), row.e and row.e.class)
		r.sub:SetText(row.title)
		r.c1:SetText(row.honor)
		ink(r.c1, "muted")
		if row.pay > 0 then
			r.c2:SetText(SG.money(row.pay))
			ink(r.c2, "gold")
		else
			r.c2:SetText("-") -- this title has no salary yet (the tooltip says how far off it is)
			ink(r.c2, "muted")
		end
		r.tipColor = ACCENT
		r.tip = { SG.shortName(row.name), row.title,
			("%d honorable gnome%s %s"):format(row.honor, row.honor == 1 and "" or "s", preview and "this week so far" or "that week") }
		if row.pay > 0 then
			r.tip[#r.tip + 1] = ("%s: %s%s"):format(record and "Paid" or "Salary", SG.money(row.pay),
				percent < 100 and (" (%d%% of full pay, budget cap)"):format(percent) or "")
		else
			local first = SG.TITLES[3]
			r.tip[#r.tip + 1] = ("No salary yet: %d more honorable gnome%s to %s (%s a week)"):format(
				first[1] - row.lifetime, first[1] - row.lifetime == 1 and "" or "s", first[2], SG.money(first[3]))
		end
		r.me = row.name == SG.myName
		paintRowBg(r)
	end
	if #list == 0 then
		empty:SetText(preview and "No harvests yet this week.\n\nOne honorable gnome puts you\non the payroll."
			or "Nobody worked last week.\n\nNo work, no pay: one honorable\ngnome a week earns your salary.")
		empty:Show()
	else
		-- A paid week says what was paid, so nobody reads the amounts as still owed.
		setHeads({ name = "EMPLOYEE", c1 = "GNOMES", c1W = 44, c2 = record and "PAID" or "SALARY", c2W = 56 })
		local off = firstRow(#list, PAGE_ROWS)
		for i = 1, PAGE_ROWS do
			local row = list[off + i]
			if row then
				fill(rows[i], row)
				place(rows[i])
			end
		end
		if myRow and (myRow <= off or myRow > off + PAGE_ROWS) then
			fill(rows[MAX_ROWS], list[myRow])
			place(rows[MAX_ROWS], nil, 6)
		end
	end

	local mine = myRow and list[myRow]
	showStrip(("Your pay  ·  |cff%s%s|r"):format(hex(T.gold), mine and mine.pay > 0 and SG.money(mine.pay) or "none yet"))
	local paid = 0
	for _, row in ipairs(list) do
		if row.pay > 0 then
			paid = paid + 1
		end
	end
	footL:SetText((record and "%d paid" or "%d with a salary"):format(paid))
	footR:SetText(("Total |cff%s%s|r"):format(hex(T.gold), #list > 0 and SG.money(total) or "-"))
end

---------------------------------------------------------------------------
-- Settings and Commands
---------------------------------------------------------------------------

-- A small control on the page: On/Off switch, value button or stepper button.
local function control(parent, w, label)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w, 20)
	b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	b.label = ptext(b, 10, nil, "CENTER", NUM)
	b.label:SetPoint("CENTER", 0, 0)
	b.label:SetText(label or "")
	function b:Paint()
		if self.on then
			local a = T.accent
			self:SetBackdropColor(a[1], a[2], a[3], 1)
			self:SetBackdropBorderColor(a[1], a[2], a[3], 1)
			ink(self.label, "paper")
		else
			local c = T.ink
			self:SetBackdropColor(c[1], c[2], c[3], self.hover and 0.16 or 0.06)
			self:SetBackdropBorderColor(c[1], c[2], c[3], 0.3)
			ink(self.label, self.dim and "muted" or "ink")
		end
	end
	b:SetScript("OnEnter", function(self)
		self.hover = true
		self:Paint()
	end)
	b:SetScript("OnLeave", function(self)
		self.hover = false
		self:Paint()
	end)
	themed(function()
		b:Paint()
	end)
	return b
end

local SETTING_H = 32

local function buildSettings()
	settingsPanel = CreateFrame("Frame", nil, paper)
	settingsPanel:SetSize(CW, SETTING_H * 10 + 1)
	local top = rule(settingsPanel, "hard")
	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	local y = 0
	local updaters = {}

	local function label(title, note, controlW)
		local l = ptext(settingsPanel, 12, "ink")
		l:SetPoint("TOPLEFT", 0, -(y + 5))
		l:SetText(title)
		if note then
			local n = ptext(settingsPanel, 9, "muted", "LEFT", NUM)
			n:SetPoint("TOPLEFT", 0, -(y + 20))
			UI.OnWidth(function() n:SetWidth(CW - controlW - 8) end)
			n:SetText(note)
		end
		local line = rule(settingsPanel, "soft")
		line:SetPoint("TOPLEFT", 0, -(y + SETTING_H))
		line:SetPoint("TOPRIGHT", 0, -(y + SETTING_H))
	end

	local function stepper(title, note, get, set, step, min, max, fmt)
		label(title, note, 96)
		local plus = control(settingsPanel, 20, "+")
		plus:SetPoint("TOPRIGHT", 0, -(y + 7))
		local value = ptext(settingsPanel, 11, "ink", "CENTER", NUM)
		value:SetPoint("RIGHT", plus, "LEFT", -2, 0)
		value:SetWidth(44)
		local minus = control(settingsPanel, 20, "-")
		minus:SetPoint("RIGHT", value, "LEFT", -2, 0)
		local function change(delta)
			local v = math.floor((get() + delta) * 100 + 0.5) / 100
			set(math.max(min, math.min(max, v)))
			UI.ApplyLook()
			UI.Refresh()
		end
		minus:SetScript("OnClick", function() change(-step) end)
		plus:SetScript("OnClick", function() change(step) end)
		updaters[#updaters + 1] = function()
			value:SetText(fmt(get()))
		end
		y = y + SETTING_H
	end

	local function toggle(title, note, get, set)
		label(title, note, 52)
		local b = control(settingsPanel, 52)
		b:SetPoint("TOPRIGHT", 0, -(y + 7))
		b:SetScript("OnClick", function()
			set(not get())
			UI.Refresh()
		end)
		updaters[#updaters + 1] = function()
			b.on = get() and true or false
			b.dim = not b.on
			b.label:SetText(b.on and "ON" or "OFF")
			b:Paint()
		end
		y = y + SETTING_H
	end

	local function cycler(title, note, current, step)
		label(title, note, 64)
		local b = control(settingsPanel, 64)
		b:SetPoint("TOPRIGHT", 0, -(y + 7))
		b:SetScript("OnClick", function()
			step()
			UI.Refresh()
		end)
		updaters[#updaters + 1] = function()
			local v = current()
			b.dim = v == "Off"
			b.label:SetText(v:upper())
			b:Paint()
		end
		y = y + SETTING_H
	end

	local s = function() return SG.db.settings end
	local pct = function(v) return math.floor(v * 100 + 0.5) .. "%" end

	stepper("Window size", "This window only (or drag its corner)",
		function() return s().scale or 1 end, function(v) s().scale = v end, 0.1, 0.7, 1.5, pct)
	stepper("Window width", "Wider: room for long names",
		function() return s().width or 1 end, function(v) s().width = v end, 0.05, 1, 1.5, pct)
	stepper("Background opacity", "Text stays fully visible",
		function() return s().opacity or 0.98 end, function(v) s().opacity = v end, 0.1, 0, 1, pct)
	toggle("Gank mode", "Call out gnomes, click to target",
		function() return s().gank == true end, function(v) ns.Gank.Toggle(v) end)
	toggle("Guild spots", "Gnomes guildmates here spot",
		function() return s().gankGuild ~= false end, function(v) ns.Gank.SetGuildSpots(v) end)
	cycler("Callout sound", "Click to hear the next one",
		function() return (ns.Gank.SoundChoice()).label end, function() ns.Gank.CycleSound() end)
	toggle("Popups", "Kills, promotions and callouts",
		function() return s().toast ~= false end, function(v) s().toast = v end)
	toggle("Guildmates' kills", "Popup when a guildmate harvests one",
		function() return s().guildHarvests == true end, function(v) s().guildHarvests = v end)
	toggle("Login standings", "Top 3 in chat when you log in",
		function() return s().loginStandings ~= false end, function(v) s().loginStandings = v end)
	toggle("Minimap button", "Left-click opens, drag to move",
		function() return not (s().minimap and s().minimap.hide) end, function(v) UI.SetMinimap(v) end)

	settingsPanel.update = function()
		for _, fn in ipairs(updaters) do
			fn()
		end
	end
	settingsPanel:Hide()

	commandsBtn = pageButton(paper, "SLASH COMMANDS  >", "ink")
	commandsBtn:SetPoint("BOTTOMLEFT", PAD, 10)
	commandsBtn:SetScript("OnClick", function()
		UI.ShowView("help", true)
	end)
	commandsBtn:Hide()
end

-- Commands view: the slash commands people actually use, one line each.
local HELP = {
	{ "/gnomes", "Open or close this window" },
	{ "/gnomes stats", "Your numbers in chat" },
	{ "/gnomes status", "Check it's working" },
	{ "/gnomes points", "How points work" },
	{ "/gnomes ranks", "Titles and salaries" },
	{ "/gnomes gank", "Gank mode on or off" },
	{ "/gnomes payroll", "Last week's salaries" },
	{ "/gnomes spies", "List spies in chat" },
	{ "/gnomes spy Name 50g", "Report a spy (officers)" },
	{ "/gnomes spy cancel Name", "Withdraw your report" },
	{ "/gnomes sync", "Refresh from the guild" },
	{ "/gnomes test", "Preview a kill popup" },
}

local function buildHelp()
	helpPanel = CreateFrame("Frame", nil, paper)
	helpPanel:SetSize(CW, #HELP * 26 + 1)
	local top = rule(helpPanel, "hard")
	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	for i, row in ipairs(HELP) do
		local y = -(i - 1) * 26
		local cmd = ptext(helpPanel, 11, "accent", "LEFT", NARROW)
		cmd:SetPoint("TOPLEFT", 0, y - 8)
		cmd:SetText(row[1])
		local desc = ptext(helpPanel, 11, "muted")
		desc:SetPoint("TOPLEFT", 126, y - 7)
		UI.OnWidth(function() desc:SetWidth(CW - 126) end)
		desc:SetText(row[2])
		local line = rule(helpPanel, "soft")
		line:SetPoint("TOPLEFT", 0, y - 26)
		line:SetPoint("TOPRIGHT", 0, y - 26)
	end
	helpPanel:Hide()
end

---------------------------------------------------------------------------
-- Spies: the officer form
---------------------------------------------------------------------------

local function makeInput(parent, width, placeholder, maxLetters)
	local eb = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
	eb:SetSize(width, 20)
	eb:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	eb:SetFont(NUM, 11, "")
	eb:SetTextInsets(6, 6, 0, 0)
	eb:SetAutoFocus(false)
	eb:SetMaxLetters(maxLetters)
	eb.hint = ptext(eb, 10, "muted", "LEFT", NUM)
	eb.hint:SetPoint("LEFT", 6, 0)
	eb.hint:SetText(placeholder)
	local function paint(self)
		local c, e = T.ink, self:HasFocus() and T.accent or T.ink
		self:SetBackdropColor(c[1], c[2], c[3], 0.06)
		self:SetBackdropBorderColor(e[1], e[2], e[3], self:HasFocus() and 1 or 0.3)
		self:SetTextColor(c[1], c[2], c[3])
	end
	eb:SetScript("OnTextChanged", function(self)
		self.hint:SetShown(self:GetText() == "")
	end)
	eb:SetScript("OnEscapePressed", eb.ClearFocus)
	eb:SetScript("OnEditFocusGained", paint)
	eb:SetScript("OnEditFocusLost", paint)
	themed(function()
		paint(eb)
	end)
	return eb
end

-- The reward: WoW's own money boxes (gold and silver; nobody posts a bounty in copper), so
-- it's plainly gold and silver, the way the mail window shows it. If the client lacks
-- Blizzard's template, a plain gold box with the gold coin instead.
local function makeMoneyInput(parent)
	local ok, m = pcall(CreateFrame, "Frame", "SmokingGnomesSpyReward", parent, "MoneyInputFrameTemplate")
	if ok and m and m.gold and m.silver and MoneyInputFrame_GetCopper then
		if m.copper then
			m.copper:Hide()
		end
		m.boxes = { m.gold, m.silver }
		function m:GetCopper()
			return MoneyInputFrame_GetCopper(self) or 0
		end
		function m:Reset()
			for _, box in ipairs(self.boxes) do
				box:SetText("")
			end
			if self.copper then
				self.copper:SetText("")
			end
		end
		return m
	end
	if ok and m then
		m:Hide() -- the template loaded but isn't the one expected
	end
	m = CreateFrame("Frame", nil, parent)
	m:SetSize(86, 20)
	local g = makeInput(m, 66, "", 7)
	g:SetNumeric(true)
	g:SetPoint("LEFT")
	local coin = m:CreateTexture(nil, "ARTWORK")
	coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
	coin:SetSize(13, 13)
	coin:SetPoint("LEFT", g, "RIGHT", 4, 0)
	m.gold, m.boxes = g, { g }
	function m:GetCopper()
		return (tonumber(self.gold:GetText()) or 0) * 10000
	end
	function m:Reset()
		self.gold:SetText("")
	end
	return m
end

-- The game runs a popup's text through string.format, so a % in a name has to be doubled.
function UI.PopupText(fmt, ...)
	return (fmt:format(...):gsub("%%", "%%%%"))
end

-- Marking a spy's reward paid, from a click on its row: asks first, as it can't be undone.
function UI.ConfirmSpyPaid(id)
	local b, c = SG.db.bounties[id], SG.db.claims[id]
	if not b or not c then
		return
	end
	local dialog = StaticPopupDialogs.SMOKINGGNOMES_SPY_PAID or {
		button1 = YES or "Yes", button2 = NO or "No", timeout = 0, whileDead = true, hideOnEscape = true,
		OnAccept = function(_, data)
			local _, text = ns.Bounty.MarkPaid(data)
			SG.print(text)
		end,
	}
	StaticPopupDialogs.SMOKINGGNOMES_SPY_PAID = dialog
	dialog.text = UI.PopupText("Mark the %s reward for %s as paid to %s?\n\nOnly once you've mailed it.",
		SG.rewardText(b.reward), b.target, SG.shortName(c.claimer))
	StaticPopup_Show("SMOKINGGNOMES_SPY_PAID", nil, nil, id)
end

-- The CEO's verdict on a recruit, from a click on their row on the Hiring page: approve
-- (click) or strike (Shift+right-click). Asks first.
function UI.ConfirmHire(name, strike)
	local h = SG.db.hires and SG.db.hires[name]
	if not h then
		return
	elseif SG.demo then
		SG.print("Demo mode: nothing is approved or struck.")
		return
	end
	local dialog = StaticPopupDialogs.SMOKINGGNOMES_HIRE or {
		button1 = YES or "Yes", button2 = NO or "No", timeout = 0, whileDead = true, hideOnEscape = true,
		OnAccept = function(_, data)
			local fn = data.strike and ns.Hiring.Strike or ns.Hiring.Approve
			local _, text = fn(data.name)
			SG.print(text)
		end,
	}
	StaticPopupDialogs.SMOKINGGNOMES_HIRE = dialog
	local who, by = SG.shortName(h.recruit), SG.shortName(h.recruiter)
	if strike then
		dialog.text = UI.PopupText("Strike %s from %s's hires?\n\nFor an alt, or someone who wasn't really recruited. It won't count.", who, by)
	else
		dialog.text = UI.PopupText("Approve %s as %s's hire?\n\nA real recruit, not an alt, still in the guild after 7 days. It counts toward the recruiting goals.", who, by)
	end
	StaticPopup_Show("SMOKINGGNOMES_HIRE", nil, nil, { name = h.recruit, strike = strike })
end

local function postFromForm()
	local target, fromTarget = form.target:GetText(), false
	if target == "" then
		local okP, isPlayer = pcall(UnitIsPlayer, "target")
		if okP and not SG.secret(isPlayer) and isPlayer == true then
			target, fromTarget = SG.unitFullName("target") or "", true
		end
	end
	local ok, err = ns.Bounty.Post(target, form.money:GetCopper(), fromTarget)
	if ok then
		form.target:SetText("")
		form.money:Reset()
		form.target:ClearFocus()
		for _, box in ipairs(form.money.boxes) do
			box:ClearFocus()
		end
	else
		SG.print(err)
	end
end

-- Two lines: the name, then the reward and the button.
local function buildForm()
	form = CreateFrame("Frame", nil, paper)
	form:SetSize(CW, 66)
	form:SetPoint("BOTTOMLEFT", PAD, 32)
	local line = rule(form, "soft")
	line:SetPoint("TOPLEFT")
	line:SetPoint("TOPRIGHT")
	local l = ptext(form, 9, "muted", "LEFT", NUM)
	l:SetPoint("TOPLEFT", 0, -6)
	l:SetText("REPORT A SPY  ·  OFFICERS ONLY")
	form.target = makeInput(form, CW, "Full name (first and last), or blank for target", 40)
	UI.OnWidth(function()
		form:SetWidth(CW)
		form.target:SetWidth(CW)
	end)
	form.target:SetPoint("TOPLEFT", 0, -20)
	local post = pageButton(form, "REPORT", "red")
	post:SetPoint("BOTTOMRIGHT", 0, 0)
	local rl = ptext(form, 10, "muted", "LEFT", NUM)
	rl:SetPoint("BOTTOMLEFT", 0, 5)
	rl:SetText("Reward")
	form.money = makeMoneyInput(form)
	form.money:SetPoint("LEFT", rl, "RIGHT", 10, 0)
	post:SetScript("OnEnter", function(self)
		self.hover = true
		self:Paint()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Report a corporate spy", 1, 1, 1)
		GameTooltip:AddLine("Leave the name empty to use your current target.", MUTED[1], MUTED[2], MUTED[3])
		GameTooltip:AddLine("The reward is in gold and silver; the CEO pays it to whoever", MUTED[1], MUTED[2], MUTED[3])
		GameTooltip:AddLine("takes them out first. Leave it empty for bragging rights.", MUTED[1], MUTED[2], MUTED[3])
		GameTooltip:Show()
	end)
	post:SetScript("OnLeave", function(self)
		self.hover = false
		self:Paint()
		GameTooltip:Hide()
	end)
	post:SetScript("OnClick", postFromForm)
	local boxes = form.money.boxes
	local function toReward()
		boxes[1]:SetFocus()
	end
	form.target:SetScript("OnEnterPressed", toReward)
	form.target:SetScript("OnTabPressed", toReward)
	for i, box in ipairs(boxes) do
		box:SetScript("OnEnterPressed", postFromForm)
		box:SetScript("OnTabPressed", function()
			(boxes[i + 1] or form.target):SetFocus()
		end)
	end
	form:Hide()
end

---------------------------------------------------------------------------
-- Building the window
---------------------------------------------------------------------------

-- Square header button on the wood: Payroll, Settings, Close.
local function headerButton(tipTitle, tipText)
	local b = CreateFrame("Button", nil, frame, "BackdropTemplate")
	b:SetSize(22, 22)
	b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	function b:Paint()
		if self.red then
			self:SetBackdropColor(0.431, 0.078, 0.063, 1)
			if self.hover then
				self:SetBackdropBorderColor(1, 0.85, 0.5, 1)
			else
				self:SetBackdropBorderColor(0.60, 0.25, 0.18, 1)
			end
			return
		end
		if self.active then
			self:SetBackdropColor(0.227, 0.173, 0.071, 1)
		else
			self:SetBackdropColor(0.165, 0.125, 0.075, 1)
		end
		if self.active or self.hover then
			self:SetBackdropBorderColor(1, 0.82, 0, 1)
		else
			self:SetBackdropBorderColor(0.33, 0.26, 0.13, 1)
		end
	end
	b:SetScript("OnEnter", function(self)
		self.hover = true
		self:Paint()
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(tipTitle, 1, 1, 1)
		if tipText then
			GameTooltip:AddLine(tipText, MUTED[1], MUTED[2], MUTED[3])
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function(self)
		self.hover = false
		self:Paint()
		GameTooltip:Hide()
	end)
	b:Paint()
	return b
end

local TAB_LIST = { { "Report", "week" }, { "PvP", "pvp" }, { "Spies", "recall" }, { "Lab Log", "mine" } }

local function paintTab(b)
	local on = b.active or b.key == mode or (b.key == "week" and (mode == "all" or mode == "hiring" or mode == "huntform"))
		or (b.key == "mine" and mode == "awards")
		or (b.key == "pvp" and (mode == "zones" or mode == "contest"))
	b.label:SetFont(FONT, on and 12 or 11, "")
	b:SetSize(math.ceil(b.label:GetStringWidth()) + (on and 26 or 20), on and 26 or 22)
	local face, edge, txt
	if on then
		face, edge, txt = T.tabOn, { 0.851, 0.690, 0.290 }, T.tabOnText
	elseif b.hover then
		face, edge, txt = { 0.165, 0.125, 0.075 }, TRIM, { 1.0, 0.94, 0.75 }
	else
		face, edge, txt = { 0.114, 0.086, 0.063 }, { 0.353, 0.275, 0.125 }, { 0.788, 0.706, 0.541 }
	end
	b.shape:SetBackdropColor(face[1], face[2], face[3], 1)
	b.shape:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1)
	b.label:SetTextColor(txt[1], txt[2], txt[3])
	b.label:SetShadowOffset(1, -1)
end

local TAB_GAP = 2 -- small even gaps: one group

-- The tab row sits centred under the window: the same space on the left and right.
local function layoutTabs()
	local total = TAB_GAP * (#tabs - 1)
	for _, t in ipairs(tabs) do
		total = total + t:GetWidth()
	end
	if tabs.survey and tabs.survey:IsShown() then
		total = total + TAB_GAP + tabs.survey:GetWidth()
	end
	tabs[1]:ClearAllPoints()
	tabs[1]:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", math.floor((W - total) / 2), 1)
end

local function makeTab(label, key)
	local b = CreateFrame("Button", nil, frame)
	b.key = key
	b:SetClipsChildren(true) -- hides the top of the rounded border: the tab meets the frame
	b.shape = CreateFrame("Frame", nil, b, "BackdropTemplate")
	b.shape:SetPoint("TOPLEFT", 0, 10)
	b.shape:SetPoint("BOTTOMRIGHT", 0, 0)
	b.shape:SetBackdrop({
		bgFile = WHITE,
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", -- the tooltip's rounded edge
		edgeSize = 10,
		insets = { left = 2, right = 2, top = 2, bottom = 2 },
	})
	b.label = b.shape:CreateFontString(nil, "OVERLAY")
	b.label:SetFont(FONT, 12, "")
	b.label:SetShadowColor(0, 0, 0, 0.8)
	b.label:SetPoint("CENTER", b, "CENTER", 0, 1) -- centred on the visible tab, not the taller shape
	b.label:SetText(label)
	b:SetScript("OnClick", function()
		mode = (key == "week" and boardPeriod) or (key == "mine" and labView) or (key == "pvp" and pvpView) or key
		UI.Refresh()
	end)
	b:SetScript("OnEnter", function(self)
		self.hover = true
		paintTab(self)
	end)
	b:SetScript("OnLeave", function(self)
		self.hover = false
		paintTab(self)
	end)
	return b
end

-- The frame: wood, trim, crest, title, header buttons, the page and the tabs.
local function buildFrame()
	frame = CreateFrame("Frame", "SmokingGnomesFrame", UIParent, "BackdropTemplate")
	frame:SetSize(W, H)
	frame:SetFrameStrata("HIGH")
	frame:SetToplevel(true) -- comes to the front when clicked
	frame:SetClampedToScreen(true)
	frame:SetClampRectInsets(-14, 0, 14, -32) -- keep the crest and the tabs on screen too
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		savePosition()
		snapRanks() -- the window moved by part of a pixel
	end)
	frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
	frame:SetBackdropBorderColor(WOOD_EDGE[1], WOOD_EDGE[2], WOOD_EDGE[3], 1)
	frame:Hide()
	tinsert(UISpecialFrames, "SmokingGnomesFrame") -- Escape closes it

	local pos = SG.db.settings.pos
	if pos then
		frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
	else
		frame:SetPoint("CENTER", 0, 40)
	end

	local trim = CreateFrame("Frame", nil, frame, "BackdropTemplate")
	trim:SetPoint("TOPLEFT", 3, -3)
	trim:SetPoint("BOTTOMRIGHT", -3, 3)
	trim:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
	trim:SetBackdropBorderColor(TRIM[1], TRIM[2], TRIM[3], 0.55)

	-- The crest in a gold ring over the top-left corner.
	local ring = CreateFrame("Frame", nil, frame)
	ring:SetSize(48, 48)
	ring:SetPoint("TOPLEFT", -10, 10)
	ring:SetFrameLevel(frame:GetFrameLevel() + 20)
	local outer = disc(ring, 48, "BACKGROUND")
	outer:SetPoint("CENTER")
	outer:SetVertexColor(0.788, 0.651, 0.290)
	local inner = disc(ring, 44, "BORDER")
	inner:SetPoint("CENTER")
	inner:SetVertexColor(0.047, 0.039, 0.031)
	local logo = makeCrest(ring, 44) -- fills the dark disc: the gold ring is its only frame
	logo:SetPoint("CENTER")

	local title = text(frame, 16, TITLE_GOLD)
	title:SetPoint("LEFT", frame, "TOPLEFT", 46, -HEAD_Y)
	title:SetText("Smoking Gnomes Inc.")

	local close = headerButton("Close")
	close.red = true
	close:Paint()
	close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -HEAD_GAP, -HEAD_GAP)
	close.x = text(close, 15, { 1, 0.85, 0.63 }, "CENTER")
	close.x:SetPoint("CENTER", 0, 1)
	close.x:SetText("×")
	close:SetScript("OnClick", function()
		frame:Hide()
	end)

	gear = headerButton("Settings", "Theme, window size and switches.")
	gear:SetPoint("RIGHT", close, "LEFT", -5, 0)
	gear.icon = gear:CreateTexture(nil, "ARTWORK")
	gear.icon:SetTexture("Interface\\AddOns\\SmokingGnomes\\Media\\gear")
	gear.icon:SetSize(13, 13)
	gear.icon:SetPoint("CENTER")
	gear.icon:SetVertexColor(0.85, 0.77, 0.54)
	gear:SetScript("OnClick", function()
		UI.ShowView("settings", mode ~= "settings")
	end)

	coin = headerButton("Payroll", "Salaries: who earned what last week.")
	coin:SetPoint("RIGHT", gear, "LEFT", -5, 0)
	coin.icon = coin:CreateTexture(nil, "ARTWORK")
	coin.icon:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
	coin.icon:SetSize(12, 12)
	coin.icon:SetPoint("CENTER")
	coin:SetScript("OnClick", function()
		UI.ShowView("payroll", mode ~= "payroll")
	end)

	local headBg = solid(frame, "BORDER")
	headBg:SetPoint("TOPLEFT", 4, -4)
	headBg:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -4, -TITLE_H)
	headBg:SetVertexColor(0, 0, 0, 0.22)

	local div = solid(frame, "ARTWORK")
	div:SetHeight(1)
	div:SetVertexColor(0.227, 0.173, 0.071, 1)
	div:SetPoint("TOPLEFT", INSET, -TITLE_H)
	div:SetPoint("TOPRIGHT", -INSET, -TITLE_H)

	-- The page.
	paper = CreateFrame("Frame", nil, frame)
	paper:SetPoint("TOPLEFT", INSET, -(TITLE_H + 4))
	paper:SetPoint("BOTTOMRIGHT", -INSET, INSET)
	paper.bg = solid(paper, "BACKGROUND")
	paper.bg:SetAllPoints()
	-- Shaded edges: a smooth fade inwards on all four sides.
	local SHADE_W, SHADE_A, BLACK = 22, 0.32, { 0, 0, 0 }
	local top = solid(paper, "BACKGROUND", 1)
	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	top:SetHeight(SHADE_W)
	fade(top, "VERTICAL", BLACK, 0, SHADE_A)
	local bottom = solid(paper, "BACKGROUND", 1)
	bottom:SetPoint("BOTTOMLEFT")
	bottom:SetPoint("BOTTOMRIGHT")
	bottom:SetHeight(SHADE_W)
	fade(bottom, "VERTICAL", BLACK, SHADE_A, 0)
	local left = solid(paper, "BACKGROUND", 1)
	left:SetPoint("TOPLEFT")
	left:SetPoint("BOTTOMLEFT")
	left:SetWidth(SHADE_W)
	fade(left, "HORIZONTAL", BLACK, SHADE_A, 0)
	local right = solid(paper, "BACKGROUND", 1)
	right:SetPoint("TOPRIGHT")
	right:SetPoint("BOTTOMRIGHT")
	right:SetWidth(SHADE_W)
	fade(right, "HORIZONTAL", BLACK, 0, SHADE_A)
	paper:EnableMouseWheel(true)
	paper:SetScript("OnMouseWheel", function(_, delta)
		UI.Scroll(-delta)
	end)

	-- Corner grip: drag to change the window size (the same setting as in Settings).
	local grip = CreateFrame("Button", nil, frame)
	grip:SetSize(14, 14)
	grip:SetPoint("BOTTOMRIGHT", -4, 4)
	grip:SetFrameLevel(paper:GetFrameLevel() + 5)
	grip:SetNormalTexture(386864) -- the chat window's size grabber
	grip:SetPushedTexture(386862)
	grip:SetHighlightTexture(386863)
	local function cursorX()
		return (GetCursorPosition())
	end
	grip:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then
			return
		end
		self.start = { x = cursorX(), scale = SG.db.settings.scale or 1, w = frame:GetWidth() * frame:GetEffectiveScale() }
		self:SetScript("OnUpdate", function()
			local st = self.start
			local v = st.scale * (st.w + cursorX() - st.x) / st.w
			v = math.floor(math.max(0.7, math.min(1.5, v)) * 100 + 0.5) / 100
			if v ~= (SG.db.settings.scale or 1) then
				SG.db.settings.scale = v
				UI.ApplyLook()
			end
		end)
	end)
	grip:SetScript("OnMouseUp", function(self)
		self:SetScript("OnUpdate", nil)
		self.start = nil
		UI.Refresh()
	end)
	grip:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Drag to resize", 1, 1, 1)
		GameTooltip:Show()
	end)
	grip:SetScript("OnLeave", GameTooltip_Hide)

	-- Tabs hang below the frame.
	tabs = {}
	for i, t in ipairs(TAB_LIST) do
		local b = makeTab(t[1], t[2])
		if i == 1 then
			b:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 1) -- centred by layoutTabs
		else
			b:SetPoint("TOPLEFT", tabs[i - 1], "TOPRIGHT", TAB_GAP, 0)
		end
		tabs[i] = b
	end
	-- The staff survey's tab, after the others while there's a survey (UI.PaintSurveyTab).
	local sv = makeTab("", "survey")
	sv:SetPoint("TOPLEFT", tabs[#tabs], "TOPRIGHT", TAB_GAP, 0)
	sv.icon = sv.shape:CreateTexture(nil, "OVERLAY")
	sv.icon:SetTexture("Interface\\GossipFrame\\PetitionGossipIcon")
	sv.icon:SetSize(14, 14)
	sv.icon:SetPoint("CENTER", sv, "CENTER", 0, 1)
	sv.dot = disc(sv.shape, 6, "OVERLAY", 2)
	sv.dot:SetPoint("CENTER", sv, "TOPRIGHT", -6, -6)
	sv.dot:SetVertexColor(1, 0.82, 0)
	sv:SetScript("OnClick", function()
		UI.ShowSurvey()
	end)
	sv:HookScript("OnEnter", function(self)
		local S = ns.Survey
		local mine = S.MyPicks() -- every tick: a ballot of several isn't one option's number
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Staff survey", 1, 1, 1)
		if S.State() ~= "open" then
			GameTooltip:AddLine("Closed. Click for the results.", MUTED[1], MUTED[2], MUTED[3], true)
		elseif mine then
			GameTooltip:AddLine("You voted: " .. S.NamesOf(mine), GOLD[1], GOLD[2], GOLD[3], true)
			GameTooltip:AddLine("You can change it until " .. S.LastDay() .. ".", MUTED[1], MUTED[2], MUTED[3], true)
		else
			GameTooltip:AddLine("R&D asks what to build next. Vote until " .. S.LastDay() .. ".", MUTED[1], MUTED[2], MUTED[3], true)
		end
		GameTooltip:Show()
	end)
	sv:HookScript("OnLeave", GameTooltip_Hide)
	sv:Hide()
	tabs.survey = sv
end

-- Page head (title, status box, note or action, subtitle), the Employee of the Week
-- band, the column header and the rows.
local function buildHead()
	heading = ptext(paper, 18, "accent")
	heading:SetPoint("TOPLEFT", PAD, -16)
	headPill = makePill(paper, 56)
	headPill:SetPoint("LEFT", heading, "RIGHT", 10, 0)
	headRight = ptext(paper, 10, "muted", "RIGHT", NUM)
	headRight:SetPoint("TOPRIGHT", -PAD, -21)
	actionBtn = pageButton(paper, "DONE", "accent")
	actionBtn:SetPoint("TOPRIGHT", -PAD, -16)
	actionBtn:SetScript("OnClick", function()
		if mode == "contest" then
			UI.ContestAction() -- new contest, cancel the form, end now
		elseif mode == "help" then
			UI.ShowView("settings", true)
		else
			UI.ShowView(mode, false)
		end
	end)
	subtitle = ptext(paper, 11, "muted", "LEFT", NUM)
	subtitle:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -5)
	UI.OnWidth(function() subtitle:SetWidth(CW) end)
	subtitle:SetWordWrap(true)

	-- Page switches ("This week · All time", "Harvests · Commendations"): plain text.
	-- The active one is gold and underlined, the other muted (lighter on hover).
	local function makeSwitch(items, onPick)
		local sw = CreateFrame("Frame", nil, paper)
		sw.buttons = {}
		local prev
		for i, p in ipairs(items) do
			local b = CreateFrame("Button", nil, sw)
			b.key = p[1]
			b.label = ptext(b, 12, nil)
			b.label:SetPoint("LEFT", 0, 1)
			b.label:SetText(p[2])
			b:SetSize(math.ceil(b.label:GetStringWidth()) + 2, 16)
			b.line = solid(b, "ARTWORK")
			b.line:SetHeight(1)
			b.line:SetPoint("BOTTOMLEFT", 0, 0)
			b.line:SetPoint("BOTTOMRIGHT", -2, 0)
			if prev then
				local dot = ptext(sw, 12, "muted")
				dot:SetPoint("LEFT", prev, "RIGHT", 6, 1)
				dot:SetText("·")
				b:SetPoint("LEFT", dot, "RIGHT", 6, -1)
				b.dot = dot
			else
				b:SetPoint("LEFT", 0, 0)
			end
			b:SetScript("OnClick", function()
				onPick(p[1])
				mode = p[1]
				UI.Refresh()
			end)
			b:SetScript("OnEnter", function(self)
				self.hover = true
				sw.paint()
			end)
			b:SetScript("OnLeave", function(self)
				self.hover = false
				sw.paint()
			end)
			sw.buttons[i] = b
			prev = b
		end
		function sw.paint()
			for _, b in ipairs(sw.buttons) do
				if sw.visible then -- optional: which items show (only the last ones may hide)
					local shown = sw.visible(b.key)
					b:SetShown(shown)
					if b.dot then
						b.dot:SetShown(shown)
					end
				end
				local on = b.key == mode
				ink(b.label, on and "gold" or (b.hover and "ink" or "muted"))
				tint(b.line, T.gold)
				b.line:SetShown(on)
			end
		end
		return sw
	end
	periodSwitch = makeSwitch({ { "week", "This week" }, { "all", "All time" }, { "hiring", "Hiring" } }, function(k)
		boardPeriod = k
	end)
	labSwitch = makeSwitch({ { "mine", "Harvests" }, { "awards", "Commendations" } }, function(k)
		labView = k
	end)
	-- Players, Zones and the Contest (the one that's on; the CEO starts them there).
	pvpSwitch = makeSwitch({ { "pvp", "Players" }, { "zones", "Zones" }, { "contest", "Contest" } }, function(k)
		pvpView = k
	end)
	-- This week's action, on its own row under the page's description: officers (and the
	-- CEO) call a hunt (refreshBoard places and shows it).
	periodSwitch.hunt = pageButton(paper, "CALL A HUNT", "gold")
	periodSwitch.hunt:SetScript("OnClick", function()
		UI.ShowView("huntform", true) -- where, when, how long
	end)
	periodSwitch.hunt:Hide()

	-- Employee of the Week band.
	band = CreateFrame("Frame", nil, paper, "BackdropTemplate")
	band:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	themed(function()
		band:SetBackdropColor(T.bandBg[1], T.bandBg[2], T.bandBg[3], T.bandBg[4])
		band:SetBackdropBorderColor(T.bandEdge[1], T.bandEdge[2], T.bandEdge[3], T.bandEdge[4])
	end)
	band.star = band:CreateTexture(nil, "ARTWORK")
	band.star:SetTexture(STAR_TEX)
	band.star:SetSize(14, 14)
	band.star:SetPoint("LEFT", 8, 0)
	band.label = ptext(band, 11, "muted")
	band.label:SetPoint("LEFT", band.star, "RIGHT", 6, 0)
	band.label:SetText("Employee of the Week")
	band.name = ptext(band, 12, "gold")
	band.name:SetPoint("LEFT", band.label, "RIGHT", 6, 0)
	band.pts = ptext(band, 10, "muted", "RIGHT", NUM)
	band.pts:SetPoint("RIGHT", -10, 0)
	-- A hunt or a contest that's on takes the band on This week: a detail and a button.
	band.detail = ptext(band, 10, "muted", "LEFT", NUM) -- the second line, under the name
	band.detail:SetPoint("TOPLEFT", band.label, "BOTTOMLEFT", 0, -2)
	band.btn = pageButton(band, "JOIN", "accent")
	band.btn:SetHeight(18)
	band.btn:SetPoint("RIGHT", -4, 0)
	band.btn:Hide()
	function band.reset()
		band.btn:Hide()
		band.detail:SetText("")
		band.label:SetFont(band.label.font, band.label.size, "")
		band.label:SetWidth(0)
		band.label:ClearAllPoints()
		band.label:SetPoint("LEFT", band.star, "RIGHT", 6, 0)
		ink(band.label, "muted")
		band.event = nil
	end
	band:EnableMouse(true)
	band:SetScript("OnEnter", function(self)
		if self.tipLines then -- the Hiring page's goals
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			for i, line in ipairs(self.tipLines) do -- a leading space marks a muted line
				local c = i == 1 and TEXT or (line:find("^ ") and MUTED or GOLD)
				GameTooltip:AddLine((line:gsub("^ ", "")), c[1], c[2], c[3], true)
			end
			GameTooltip:Show()
			return
		end
		if not self.full then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Employee of the Week", 1, 1, 1)
		GameTooltip:AddLine(self.full, GOLD[1], GOLD[2], GOLD[3])
		GameTooltip:AddLine(("Week ending %s  ·  %s"):format(ns.Hall.WeekLabel(SG.weekId() - 7), self.ptsText or ""),
			MUTED[1], MUTED[2], MUTED[3])
		GameTooltip:Show()
	end)
	band:SetScript("OnLeave", GameTooltip_Hide)

	-- Column header.
	heads = CreateFrame("Frame", nil, paper)
	heads.c0 = ptext(heads, 9, "muted", "LEFT", NUM)
	heads.c0:SetPoint("BOTTOMLEFT", 0, 4)
	heads.name = ptext(heads, 9, "muted", "LEFT", NUM)
	heads.c1 = ptext(heads, 9, "muted", "RIGHT", NUM)
	heads.c2 = ptext(heads, 9, "muted", "RIGHT", NUM)
	heads.more = ptext(heads, 9, "muted", "LEFT", NUM)
	heads.more:SetPoint("LEFT", heads.name, "RIGHT", 8, 0)
	heads.line = rule(heads, "hard")
	heads.line:SetPoint("BOTTOMLEFT")
	heads.line:SetPoint("BOTTOMRIGHT")

	rows = {}
	for i = 1, MAX_ROWS do
		rows[i] = makeRow()
	end

	-- The faint dashed line under the top 3.
	dash = CreateFrame("Frame", nil, paper)
	dash:SetHeight(5)
	dash:SetClipsChildren(true)
	for i = 0, math.floor(UI.MAX_W / 7) do
		local t = solid(dash, "ARTWORK")
		t:SetSize(4, 1)
		t:SetPoint("LEFT", i * 7, 0)
		themed(function()
			tint(t, T.rule, T.hard * 0.7)
		end)
	end
end

-- The Spies card, the progress strip, the career box, the Field Report boxes, footer.
-- The one-time welcome: what the addon is for, in three steps.
local WELCOME = {
	"Kill Alliance gnomes in the open world. Battlegrounds and arenas don't count.",
	"Every kill scores points on this week's board. The top scorer is Employee of the Week.",
	"Honorable kills (not grey to you) get you promoted. From Test Subject Handler up, your title pays a weekly salary.",
}

local function buildParts()
	-- Welcome page.
	welcome = CreateFrame("Frame", nil, paper)
	welcome.steps = {}
	for i, s in ipairs(WELCOME) do
		local n = ptext(welcome, 13, "gold", "LEFT", NUM)
		n:SetText(i)
		local t = ptext(welcome, 12, "ink")
		t:SetWordWrap(true)
		UI.OnWidth(function() t:SetWidth(CW - 24) end)
		t:SetText(s)
		welcome.steps[i] = { n = n, t = t }
	end
	welcome.go = pageButton(welcome, "START HARVESTING", "accent")
	welcome.go:SetScript("OnClick", function()
		mode = "week"
		UI.Refresh()
	end)
	welcome:Hide()

	-- Spies: the most wanted card.
	card = CreateFrame("Frame", nil, paper, "BackdropTemplate")
	card:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	themed(function()
		card:SetBackdropColor(T.red[1], T.red[2], T.red[3], 0.07)
		card:SetBackdropBorderColor(T.red[1], T.red[2], T.red[3], 0.55)
		tint(card.ring, T.red)
	end)
	card.ring = disc(card, 48, "ARTWORK", 0)
	card.ring:SetPoint("LEFT", 9, 0)
	card.portrait = card:CreateTexture(nil, "ARTWORK", nil, 2)
	card.portrait:SetSize(42, 42)
	card.portrait:SetPoint("CENTER", card.ring, "CENTER", 0, 0)
	roundMask(card.portrait, card)
	card.label = ptext(card, 9, "red", "LEFT", NUM)
	card.label:SetPoint("TOPLEFT", 66, -10)
	card.label:SetText("MOST WANTED")
	card.name = ptext(card, 14, "ink")
	card.name:SetPoint("TOPLEFT", 66, -23)
	card.detail = ptext(card, 10, "muted", "LEFT", NUM)
	card.detail:SetPoint("TOPLEFT", 66, -42)
	UI.OnWidth(function() card.detail:SetWidth(CW - 66 - 12) end)
	-- Reward on the label row (right), so the name below has the card's full width.
	card.reward = ptext(card, 14, "gold", "RIGHT", NUM)
	card.reward:SetPoint("TOPRIGHT", -10, -7)
	card.rlabel = ptext(card, 8, "muted", "RIGHT", NUM)
	card.rlabel:SetPoint("RIGHT", card.reward, "LEFT", -5, -1)
	card.x = withdrawButton(card)
	card.x:SetPoint("BOTTOMRIGHT", -3, 3)
	card.rlabel:SetText("REWARD")
	card:EnableMouse(true)
	card:SetScript("OnEnter", rows[1]:GetScript("OnEnter"))
	card:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	card:SetScript("OnMouseUp", rows[1]:GetScript("OnMouseUp"))
	card.bg = solid(card, "BACKGROUND", -1) -- unused by the card, needed by the shared row scripts
	card.bg:Hide()

	-- The progress strip.
	strip = CreateFrame("Frame", nil, paper)
	strip:SetHeight(24)
	UI.OnWidth(function() strip:SetWidth(CW) end)
	strip:SetPoint("BOTTOMLEFT", PAD, 32)
	local stripTop = rule(strip, "soft")
	stripTop:SetPoint("TOPLEFT")
	stripTop:SetPoint("TOPRIGHT")
	strip.left = ptext(strip, 11, "muted")
	strip.left:SetPoint("TOPLEFT", 0, -7)
	strip.right = ptext(strip, 10, "muted", "RIGHT", NARROW)
	strip.right:SetPoint("TOPRIGHT", 0, -8)
	strip.bar = makeBar(strip, 3)
	strip.bar:SetPoint("BOTTOMLEFT")
	strip.bar:SetPoint("BOTTOMRIGHT")
	-- No tooltip here: the full ladder only shows on the Lab Log's "Your career" box.

	-- The company quota (ns.Quota): a gold strip under yours on This week, while the CEO
	-- has one set. The progress strip moves up to make room.
	do
		local q = CreateFrame("Frame", nil, paper)
		q:SetHeight(24)
		UI.OnWidth(function() q:SetWidth(CW) end)
		q:SetPoint("BOTTOMLEFT", PAD, 32)
		local top = rule(q, "soft")
		top:SetPoint("TOPLEFT")
		top:SetPoint("TOPRIGHT")
		q.left = ptext(q, 11, "muted")
		q.left:SetPoint("TOPLEFT", 0, -7)
		q.right = ptext(q, 10, "muted", "RIGHT", NARROW)
		q.right:SetPoint("TOPRIGHT", 0, -8)
		q.bar = makeBar(q, 3)
		q.bar:SetPoint("BOTTOMLEFT")
		q.bar:SetPoint("BOTTOMRIGHT")
		themed(function()
			tint(q.bar.fill, T.gold) -- after makeBar's own colouring, so the company's bar is gold
		end)
		q:EnableMouse(true)
		q:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine("Company quota", 1, 1, 1)
			for _, line in ipairs(ns.Quota.StatusLines()) do
				GameTooltip:AddLine(line, MUTED[1], MUTED[2], MUTED[3], true)
			end
			GameTooltip:AddLine("Every gnome anyone harvests counts. Set by the CEO.", GOLD[1], GOLD[2], GOLD[3], true)
			GameTooltip:Show()
		end)
		q:SetScript("OnLeave", GameTooltip_Hide)
		q:Hide()
		strip.q = q
	end

	-- Lab Log: your career.
	careerBox = CreateFrame("Frame", nil, paper, "BackdropTemplate")
	careerBox:SetHeight(66)
	UI.OnWidth(function() careerBox:SetWidth(CW) end)
	careerBox:SetPoint("BOTTOMLEFT", PAD, 12)
	careerBox:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	themed(function()
		careerBox:SetBackdropColor(T.ink[1], T.ink[2], T.ink[3], T.wash)
		careerBox:SetBackdropBorderColor(T.rule[1], T.rule[2], T.rule[3], T.soft * 1.8)
	end)
	careerBox.label = ptext(careerBox, 10, "muted")
	careerBox.label:SetPoint("TOPLEFT", 10, -8)
	careerBox.label:SetText("YOUR CAREER")
	careerBox.count = ptext(careerBox, 10, "muted", "RIGHT", NUM)
	careerBox.count:SetPoint("TOPRIGHT", -10, -9)
	careerBox.cur = ptext(careerBox, 12, "accent")
	careerBox.cur:SetPoint("TOPLEFT", 10, -26)
	careerBox.nxt = ptext(careerBox, 12, "ink", "RIGHT")
	careerBox.nxt:SetPoint("TOPRIGHT", -10, -26)
	careerBox.bar = makeBar(careerBox, 6)
	careerBox.bar:SetPoint("LEFT", careerBox.cur, "RIGHT", 10, 0)
	careerBox.bar:SetPoint("RIGHT", careerBox.nxt, "LEFT", -10, 0)
	careerBox.payNow = ptext(careerBox, 10, "muted", "LEFT", NARROW)
	careerBox.payNow:SetPoint("BOTTOMLEFT", 10, 9)
	careerBox.togo = ptext(careerBox, 10, "muted", "CENTER", NARROW)
	careerBox.togo:SetPoint("BOTTOM", 0, 9)
	careerBox.payNext = ptext(careerBox, 10, "muted", "RIGHT", NARROW)
	careerBox.payNext:SetPoint("BOTTOMRIGHT", -10, 9)
	careerBox:EnableMouse(true)
	careerBox:SetScript("OnEnter", ladderTooltip)
	careerBox:SetScript("OnLeave", GameTooltip_Hide)

	-- Field Report: three stat boxes.
	stats = {}
	local STAT_LABELS = { { "YOU THIS WEEK", "" }, { "OF THEM GNOMES", "count for points" }, { "YOU LIFETIME", "Alliance" } }
	for i, s in ipairs(STAT_LABELS) do
		local b = CreateFrame("Frame", nil, paper, "BackdropTemplate")
		UI.OnWidth(function()
			local boxW = (CW - 16) / 3
			b:SetSize(boxW, 62)
			b:ClearAllPoints()
			b:SetPoint("BOTTOMLEFT", PAD + (i - 1) * (boxW + 8), 34)
		end)
		b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		themed(function()
			b:SetBackdropColor(T.ink[1], T.ink[2], T.ink[3], T.wash)
			b:SetBackdropBorderColor(T.rule[1], T.rule[2], T.rule[3], T.soft * 1.8)
		end)
		b.label = ptext(b, 8, "muted", "LEFT", NUM)
		b.label:SetPoint("TOPLEFT", 8, -8)
		b.label:SetText(s[1])
		b.value = ptext(b, 18, i == 2 and "accent" or "ink", "LEFT", NUM)
		b.value:SetPoint("TOPLEFT", 8, -21)
		b.sub = ptext(b, 9, "muted", "LEFT", NUM)
		b.sub:SetPoint("BOTTOMLEFT", 8, 8)
		b.sub:SetText(s[2])
		b:Hide()
		stats[i] = b
	end
	statsNote = ptext(paper, 10, "muted", "LEFT", NUM)
	statsNote:SetPoint("BOTTOMLEFT", PAD, 32)
	statsNote:SetText("Points, titles and salaries still count gnomes only.")

	-- Lab Log, Commendations view: summary line and bar, then three labelled rows of
	-- five round badges (game icons in a ring; locked ones grey with their progress).
	local BADGE, ROW_GAP = 40, 58
	awardsPanel = CreateFrame("Frame", nil, paper)
	awardsPanel:SetSize(CW, 26 + #ns.Awards.ROWS * (14 + ROW_GAP))
	awardsPanel.count = ptext(awardsPanel, 12, "muted", "LEFT", NUM)
	awardsPanel.count:SetPoint("TOPLEFT", 0, 0)
	awardsPanel.firsts = ptext(awardsPanel, 11, "gold", "RIGHT", NUM)
	awardsPanel.firsts:SetPoint("TOPRIGHT", 0, -1)
	awardsPanel.bar = makeBar(awardsPanel, 4)
	awardsPanel.bar:SetPoint("TOPLEFT", 0, -17)
	awardsPanel.bar:SetPoint("TOPRIGHT", 0, -17)
	themed(function()
		tint(awardsPanel.bar.fill, T.gold)
	end)
	awardsPanel.badges = {}
	for row, label in ipairs(ns.Awards.ROWS) do
		local y = 26 + (row - 1) * (14 + ROW_GAP)
		local l = ptext(awardsPanel, 9, "muted", "LEFT", NUM)
		l:SetPoint("TOPLEFT", 0, -y)
		l:SetText(label)
		awardsPanel.badges[row] = {}
		for i = 1, 5 do
			local b = CreateFrame("Button", nil, awardsPanel)
			b:SetSize(BADGE, BADGE)
			UI.OnWidth(function()
				local colW = CW / 5
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", (i - 1) * colW + (colW - BADGE) / 2, -(y + 14))
			end)
			b.ring = disc(b, BADGE, "ARTWORK", 0)
			b.ring:SetPoint("CENTER")
			b.icon = b:CreateTexture(nil, "ARTWORK", nil, 2)
			b.icon:SetSize(BADGE - 6, BADGE - 6)
			b.icon:SetPoint("CENTER")
			b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
			-- Round icons where the client supports masks; square inside the ring otherwise.
			pcall(function()
				local m = b:CreateMaskTexture()
				m:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
				m:SetAllPoints(b.icon)
				b.icon:AddMaskTexture(m)
			end)
			b.star = b:CreateTexture(nil, "OVERLAY")
			b.star:SetTexture(STAR_TEX)
			b.star:SetSize(14, 14)
			b.star:SetPoint("TOPRIGHT", 4, 4)
			b.star:Hide()
			b.prog = ptext(awardsPanel, 9, "muted", "CENTER", NUM)
			b.prog:SetPoint("TOP", b, "BOTTOM", 0, -2)
			b:SetScript("OnEnter", function(self)
				self.hover = true
				paintBadge(self)
				awardTooltip(self)
			end)
			b:SetScript("OnLeave", function(self)
				self.hover = false
				paintBadge(self)
				GameTooltip:Hide()
			end)
			awardsPanel.badges[row][i] = b
		end
	end
	awardsPanel:Hide()

	footL = ptext(paper, 10, "muted", "LEFT", NUM)
	footL:SetPoint("BOTTOMLEFT", PAD, 12)
	footR = ptext(paper, 10, "muted", "RIGHT", NUM)
	footR:SetPoint("BOTTOMRIGHT", -PAD, 12)

	empty = ptext(paper, 12, "muted", "CENTER")
	empty:SetPoint("TOP", 0, -80)
	UI.OnWidth(function() empty:SetWidth(CW - 20) end)
	empty:SetWordWrap(true)
end

local function refreshWelcome()
	SG.db.settings.welcomed = true -- shown once; /gnomes welcome brings it back
	local pays = SG.paysSalaries()
	setHead("WELCOME ABOARD", nil, pays and "Smoking Gnomes Inc. pays you to harvest gnomes." or "Smoking Gnomes Inc. is hiring gnome harvesters.")
	welcome.steps[3].t:SetText(pays and WELCOME[3]
		or "Honorable kills (not grey to you) get you promoted, from Unpaid Intern up to Chief Medical Officer.")
	local y = 0
	for _, step in ipairs(welcome.steps) do
		step.n:ClearAllPoints()
		step.n:SetPoint("TOPLEFT", 0, -y)
		step.t:ClearAllPoints()
		step.t:SetPoint("TOPLEFT", 24, -y - 1)
		y = y + math.ceil(step.t:GetStringHeight()) + 16
	end
	welcome.go:ClearAllPoints()
	welcome.go:SetPoint("TOPLEFT", 24, -(y + 2))
	place(welcome, y + 22)
	footL:SetText("/gnomes welcome shows this again")
end

local function build()
	UI.Widths()
	buildFrame()
	buildHead()
	buildParts()
	buildForm()
	buildSettings()
	buildHelp()
	frame:SetScript("OnShow", function()
		savePosition() -- older saved positions were centred; anchor by the top-left from now on
		UI.Refresh()
	end)
end

---------------------------------------------------------------------------
-- Theme, look and refresh
---------------------------------------------------------------------------

-- Window size and background opacity, for this window and the gank panel.
function UI.ApplyLook()
	if not frame then
		return
	end
	local s = SG.db.settings
	local a = s.opacity or 0.98
	local old, new = frame:GetScale(), s.scale or 1
	if old ~= new then
		local l, t = frame:GetLeft(), frame:GetTop()
		frame:SetScale(new)
		if l and t then
			l, t = l * old / new, t * old / new
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
			s.pos = { "TOPLEFT", "BOTTOMLEFT", l, t }
		end
	end
	local oldW = W
	UI.Widths()
	if W ~= oldW then -- Window width changed: everything sized once follows
		frame:SetWidth(W)
		for _, fn in ipairs(UI.widthFns) do
			fn()
		end
		layoutTabs()
	end
	frame:SetBackdropColor(WOOD[1], WOOD[2], WOOD[3], a)
	paper.bg:SetVertexColor(T.paper[1], T.paper[2], T.paper[3], a)
	snapRanks() -- a new window size moves everything by parts of a pixel
	if ns.Gank and ns.Gank.ApplyLook then
		ns.Gank.ApplyLook()
	end
end

-- Paints every themed part (one theme now: the dark page).
function UI.ApplyTheme()
	T = THEMES.dark
	if not frame then
		return
	end
	for _, fn in ipairs(themers) do
		fn()
	end
	UI.ApplyLook()
	UI.Refresh()
end

local function hidePage()
	for _, part in ipairs({ periodSwitch, labSwitch, pvpSwitch, awardsPanel, band, heads, dash, card, strip, careerBox, statsNote, form, settingsPanel, helpPanel, welcome,
		commandsBtn, empty, headPill, headRight, actionBtn }) do
		part:Hide()
	end
	for _, s in ipairs(stats) do
		s:Hide()
	end
	for _, r in ipairs(rows) do
		r:Hide()
	end
	heads.more:Hide()
	band.reset()
	periodSwitch.hunt:Hide()
	strip.q:Hide() -- the company quota, and the progress strip back in its usual place
	strip:ClearAllPoints()
	strip:SetPoint("BOTTOMLEFT", PAD, 32)
	footL:SetText("")
	footR:SetText("")
	pageTotal, pageVisible = 0, PAGE_ROWS
	UI.HideContestForm()
	if actionBtn.role ~= "accent" then
		actionBtn.role = "accent"
		actionBtn:Paint()
	end
end

-- For data that changes on its own (sync, kills, timers): a redraw on the next frame,
-- and at most two a second, since records from guildmates can arrive in bursts.
do
	local booked, last = false, 0
	function UI.RefreshSoon()
		if booked or not frame or not frame:IsShown() then
			return
		end
		booked = true
		C_Timer.After(math.max(0, last + 0.5 - GetTime()), function()
			booked = false
			last = GetTime()
			UI.Refresh()
		end)
	end
end

function UI.Refresh()
	if not frame or not frame:IsShown() then
		return
	end
	champion = SG.lastWeekWinner()
	band.medalist, band.medalMonth, band.medalTally = ns.Hall.Medal()
	UI.RefreshCrests() -- tabard data can arrive after login
	hidePage()

	-- A company without a payroll has no Payroll button; its page falls back to the Report.
	local pays = SG.paysSalaries()
	coin:SetShown(pays)
	if mode == "payroll" and not pays then
		mode = "week"
	end
	coin.active = mode == "payroll"
	coin:Paint()
	gear.active = mode == "settings" or mode == "help"
	gear:Paint()
	for _, t in ipairs(tabs) do
		paintTab(t)
	end
	UI.PaintSurveyTab(tabs.survey)
	layoutTabs()

	if mode == "settings" then
		setHead("SETTINGS", nil, "Saved for all your characters.")
		actionBtn:SetLabel("DONE")
		actionBtn:Show()
		settingsPanel.update()
		place(settingsPanel)
		commandsBtn:Show()
		footR:SetText(SG.RELEASE == "dev" and "" or ("v" .. SG.RELEASE))
	elseif mode == "help" then
		setHead("SLASH COMMANDS", nil, "Type these in chat.")
		actionBtn:SetLabel("< SETTINGS")
		actionBtn:Show()
		place(helpPanel)
		footL:SetText("/gnomes help lists everything in chat")
	elseif mode == "recall" then
		refreshRecalls()
	elseif mode == "mine" then
		refreshMine()
	elseif mode == "awards" then
		refreshAwards()
	elseif mode == "zones" then
		refreshZones()
	elseif mode == "payroll" then
		refreshPayroll()
	elseif mode == "hiring" then
		UI.RefreshHiring()
	elseif mode == "contest" then
		UI.RefreshContest()
	elseif mode == "huntform" then
		UI.RefreshHuntForm()
	elseif mode == "welcome" then
		refreshWelcome()
	else
		refreshBoard()
	end
	fitHeight()
	snapRanks()
end

-- Report tab, Hiring: the officers' recruiting race (ns.Hiring in Hall.lua). Officers ranked
-- by hires the CEO approved, the next goal in the band and, on the CEO's copy, the recruits
-- waiting for a verdict (click: approve, shift+right-click: strike).
do

local function ordinal(n)
	local m = n % 100
	return n .. ((m >= 11 and m <= 13) and "th" or ({ "st", "nd", "rd" })[n % 10] or "th")
end

local function capital(s)
	return (s:gsub("^%l", string.upper))
end

local function officerRow(r, rank, o, goal)
	setupRow(r, { rank = true, dot = true, c1W = 44, c2W = 56 }, ROW_H)
	setRank(r, rank)
	local e = SG.db.players[o.name]
	local isMe = o.name == SG.myName
	-- Recruits still below the level bar: a muted note after the name.
	setName(r, SG.shortName(o.name), e and e.class, nil, o.training > 0 and (o.training .. " in training") or nil)
	r.c1:SetText(o.hired)
	r.c2:SetText(o.trial > 0 and ("+" .. o.trial) or "-")
	if goal then -- a thin line under the name: the way to the next goal
		local w = math.min(110, r.nameMax)
		r.bar:ClearAllPoints()
		r.bar:SetPoint("BOTTOMLEFT", r.nameX, 3)
		r.bar:SetWidth(w)
		r.bar:SetValue(o.hired / goal.n, w)
		r.bar:Show()
	end
	r.tipColor = ACCENT
	r.tip = { SG.shortName(o.name), ("%d hired, %d on trial%s"):format(o.hired, o.trial,
		o.training > 0 and (", %d in training"):format(o.training) or "") }
	if goal and goal.n > o.hired then
		r.tip[#r.tip + 1] = ("%d to go for the %s goal"):format(goal.n - o.hired, goal.gold > 0 and (goal.gold .. "g") or "next")
	end
	for i, h in ipairs(o.list) do
		if i > 12 then
			r.tip[#r.tip + 1] = ("and %d more"):format(#o.list - 12)
			break
		end
		r.tip[#r.tip + 1] = ("%s: %s"):format(SG.shortName(h.recruit), ns.Hiring.StatusText(h))
	end
	if #o.list == 0 then
		r.tip[#r.tip + 1] = "No recruits yet"
	end
	r.me = isMe
	paintRowBg(r)
end

local function reviewRow(r, h)
	setupRow(r, { two = true, pill = 64 }, ROW2_H)
	local e = SG.db.players[h.recruit]
	setName(r, SG.shortName(h.recruit), e and e.class)
	local lv = ns.Hiring.LevelOf(h)
	r.sub:SetText(("Invited by %s  ·  joined %s%s"):format(firstName(h.recruiter), dayLabel(h.joined),
		lv and ("  ·  level " .. lv) or ""))
	r.pill:Set("APPROVE?", "gold")
	r.hireName = h.recruit
	r.tipColor = GOLD
	r.tip = { SG.shortName(h.recruit), ("%s's recruit, in the guild since %s"):format(firstName(h.recruiter), dayLabel(h.joined)),
		"A real recruit, not someone's alt?", "Click: approve. It counts for the race.", "Shift+right-click: strike it." }
end

-- The band: the next goal, or the last one won. Its tooltip lists them all.
local function goalBand(p)
	local goal, i, n = ns.Hiring.NextGoal()
	band.star:SetTexture(STAR_TEX)
	band.full = nil
	band.pts:SetText("")
	local name = "None set yet"
	band.label:SetText("Next goal")
	if goal then
		name = capital(ns.Hiring.GoalText(goal))
		if n > 1 then
			band.pts:SetText(("%d of %d"):format(i, n))
		end
	elseif n > 0 then
		band.label:SetText("Recruiting goals")
		name = "All won"
	end
	-- Sized for this goal (the band's name keeps the last page's width otherwise): the
	-- goal first, "1 of 3" steps aside to the tooltip when both don't fit.
	local room = CW - 36 - math.ceil(band.label:GetStringWidth()) - 16
	fitText(band.name, name, room - math.ceil(band.pts:GetStringWidth()) - 6)
	if band.name:IsTruncated() then
		band.pts:SetText("")
		fitText(band.name, name, room)
	end
	local tip = { "Recruiting goals" }
	for _, g in ipairs(p.goals) do
		local text = capital(ns.Hiring.GoalText(g))
		if g.winner ~= "" then
			tip[#tip + 1] = (" %s: won by %s%s"):format(text, SG.shortName(g.winner), g.gold > 0 and (g.paid == 1 and ", paid" or ", to be paid") or "")
		elseif g == goal then
			tip[#tip + 1] = text .. "  (next)"
		else
			tip[#tip + 1] = " " .. text
		end
	end
	if #p.goals == 0 then
		tip[#tip + 1] = " The CEO sets one: /gnomes hiring goal 10 100"
	end
	tip[#tip + 1] = (" Counting officers' invites since %s."):format(dayLabel(p.start))
	tip[#tip + 1] = " " .. ns.Hiring.RuleText()
	band.tipLines = tip
	place(band, 26)
	cursor = cursor + 12
	return goal
end

function UI.RefreshHiring()
	local H = ns.Hiring
	setHead("HUMAN RESOURCES", nil, "The officers' recruiting race. " .. H.RuleText())
	periodSwitch.paint()
	place(periodSwitch, 16)
	cursor = cursor + 12
	local p = H.Plan()
	if not p then
		empty:SetText("No recruiting race yet.\n\nThe CEO starts one with a goal:\n/gnomes hiring goal 10 100\n(first to 10 recruits wins 100g)")
		empty:Show()
		footL:SetText("Officers' invites count once it starts")
		return
	end
	local goal = goalBand(p)

	local board = H.Board()
	local ceo = SG.isCEO(SG.myName) or SG.demo -- demo mode shows the CEO's view
	local reviews = ceo and H.ToApprove() or {}
	local list = {}
	local myRank
	for i, o in ipairs(board) do
		list[#list + 1] = { officer = o, rank = i }
		if o.name == SG.myName then
			myRank = i
		end
	end
	for _, h in ipairs(reviews) do
		list[#list + 1] = { review = h }
	end

	if #list == 0 then
		empty:SetText("No officers in the race yet.\n\nOfficers' invites count here once\nthe guild roster has loaded.")
		empty:Show()
	else
		setHeads({ c0 = "NO.", name = "OFFICER", nameX = 24, c1 = "HIRED", c1W = 44, c2 = "ON TRIAL", c2W = 56 })
		local off = firstRow(#list, PAGE_ROWS)
		local gap = 0
		for i = 1, PAGE_ROWS do
			local item = list[off + i]
			if item and item.officer then
				officerRow(rows[i], item.rank, item.officer, goal)
				place(rows[i])
			elseif item then
				reviewRow(rows[i], item.review)
				place(rows[i], nil, gap == 0 and i > 1 and 10 or 0) -- a little space before the first one
				gap = 1
			end
		end
		-- My own row, pinned under the page when it's scrolled off.
		if myRank and (myRank <= off or myRank > off + PAGE_ROWS) then
			officerRow(rows[MAX_ROWS], myRank, board[myRank], goal)
			place(rows[MAX_ROWS], nil, 6)
		end
	end

	local mine = myRank and board[myRank]
	if mine and goal and goal.n > mine.hired then
		footL:SetText(("You: %s, %d to go"):format(ordinal(myRank), goal.n - mine.hired))
	elseif mine then
		footL:SetText(("You: %s, %d hired"):format(ordinal(myRank), mine.hired))
	elseif #reviews > 0 then
		footL:SetText(("|cff%s%d|r to approve"):format(hex(T.gold), #reviews))
	else
		footL:SetText("Counting since " .. dayLabel(p.start))
	end
	local company = H.CompanyCount()
	footR:SetText(("Company: |cff%s%d|r new since %s"):format(hex(T.ink), company, dayLabel(p.start)))
end

end

-- PvP tab, Contest: the guild master's hunts (ns.Contest in Contest.lua). The board of
-- the running (or latest) contest and, for the CEO, a short form to start one: target race
-- and class, when and for how long, the prize and fair fights only.
do

local FORM_H = 112
local contestForm, menu
local formOpen = false
local choice = { race = "", class = "", start = 1, length = 3, fair = true } -- kept between visits

local function hideMenu()
	if menu then
		menu:Hide()
	end
end

-- hidePage() calls this on every refresh; the menu is the form's child, so it comes back
-- with the form if it was open.
function UI.HideContestForm()
	if contestForm then
		contestForm:Hide()
	end
	if UI.HideHuntForm then
		UI.HideHuntForm()
	end
end

-- A dropdown: a settings-style box with the value on the left and a small down arrow,
-- drawn from four lines so no font has to have the glyph.
local function dropdown(parent, w)
	local b = control(parent, w)
	b.label:ClearAllPoints()
	b.label:SetPoint("LEFT", 7, 0)
	b.label:SetPoint("RIGHT", -16, 0)
	b.label:SetJustifyH("LEFT")
	b.arrow = {}
	for i = 0, 3 do
		local t = solid(b, "OVERLAY")
		t:SetSize(7 - i * 2, 1)
		t:SetPoint("CENTER", b, "RIGHT", -9, 2 - i)
		b.arrow[#b.arrow + 1] = t
	end
	themed(function()
		for _, t in ipairs(b.arrow) do
			tint(t, T.muted)
		end
	end)
	return b
end

-- The list under a dropdown. items: { value, label }; pick(value) on a click.
local function openMenu(owner, items, current, pick)
	if not menu then
		menu = CreateFrame("Frame", nil, contestForm, "BackdropTemplate")
		menu:SetFrameStrata("DIALOG")
		menu:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		menu:EnableMouse(true)
		menu.rows = {}
	end
	if menu:IsShown() and menu.owner == owner then
		menu:Hide()
		return
	end
	menu.owner = owner
	menu:SetParent(owner:GetParent()) -- the contest form's or the hunt form's
	menu:SetFrameStrata("DIALOG")
	local pc, ic = T.paper, T.ink
	menu:SetBackdropColor(pc[1], pc[2], pc[3], 0.98)
	menu:SetBackdropBorderColor(ic[1], ic[2], ic[3], 0.35)
	for i, item in ipairs(items) do
		local r = menu.rows[i]
		if not r then
			r = CreateFrame("Button", nil, menu)
			r:SetHeight(16)
			r.hl = solid(r, "BACKGROUND")
			r.hl:SetAllPoints()
			r.hl:Hide()
			r.label = ptext(r, 10, "ink", "LEFT", NUM)
			r.label:SetPoint("LEFT", 7, 0)
			r:SetScript("OnEnter", function(self) self.hl:Show() end)
			r:SetScript("OnLeave", function(self) self.hl:Hide() end)
			menu.rows[i] = r
		end
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", 1, -1 - (i - 1) * 16)
		r:SetPoint("TOPRIGHT", -1, -1 - (i - 1) * 16)
		tint(r.hl, T.ink, 0.10)
		r.label:SetText(item[2])
		ink(r.label, item[1] == current and "gold" or "ink")
		r:SetScript("OnClick", function()
			menu:Hide()
			pick(item[1])
			UI.Refresh()
		end)
		r:Show()
	end
	for i = #items + 1, #menu.rows do
		menu.rows[i]:Hide()
	end
	menu:SetSize(math.max(owner:GetWidth(), 90), #items * 16 + 2)
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -1)
	menu:Show()
end

local function listOf(source, anyLabel)
	local out = {}
	if anyLabel then
		out[1] = { "", anyLabel }
	end
	for i, item in ipairs(source) do
		out[#out + 1] = anyLabel and { item[1], item[2] } or { i, item[2] }
	end
	return out
end

local function labelOf(items, value)
	for _, item in ipairs(items) do
		if item[1] == value then
			return item[2]
		end
	end
	return items[1][2]
end

local function startContest()
	local C = ns.Contest
	if SG.demo then
		SG.print("Demo mode: nothing is started.")
		return
	end
	contestForm.prize:ClearFocus()
	local ok, text = C.Begin({ race = choice.race, class = choice.class, fair = choice.fair,
		startIn = C.STARTS[choice.start][1], length = C.LENGTHS[choice.length][1],
		prize = tonumber(contestForm.prize:GetText()) or 0 })
	SG.print(text)
	if ok then
		formOpen = false
		hideMenu()
		contestForm.prize:SetText("")
		UI.Refresh()
	end
end

-- Three rows (target, when, prize and fair fights) and the start button.
local function buildForm()
	local C = ns.Contest
	local first = #themers + 1 -- built on first use, after the theme was applied: paint these below
	local f = CreateFrame("Frame", nil, paper)
	contestForm = f
	f:SetHeight(FORM_H)
	UI.OnWidth(function() f:SetWidth(CW) end)
	local top = rule(f, "hard")
	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	local function row(text, y)
		local l = ptext(f, 12, "muted")
		l:SetPoint("LEFT", f, "TOPLEFT", 0, -(y + 14))
		l:SetText(text)
		local line = rule(f, "soft")
		line:SetPoint("TOPLEFT", 0, -(y + 28))
		line:SetPoint("TOPRIGHT", 0, -(y + 28))
	end
	local races, classes = listOf(C.RACES, "Any race"), listOf(C.CLASSES, "Any class")
	local starts, lengths = listOf(C.STARTS), listOf(C.LENGTHS)
	f.lists = { race = races, class = classes, start = starts, length = lengths }

	row("Target", 0)
	f.race = dropdown(f, 98)
	f.race:SetPoint("TOPLEFT", 52, -4)
	f.race:SetScript("OnClick", function(self)
		openMenu(self, races, choice.race, function(v) choice.race = v end)
	end)
	f.class = dropdown(f, CW - 52 - 98 - 6)
	UI.OnWidth(function() f.class:SetWidth(CW - 52 - 98 - 6) end)
	f.class:SetPoint("LEFT", f.race, "RIGHT", 6, 0)
	f.class:SetScript("OnClick", function(self)
		openMenu(self, classes, choice.class, function(v) choice.class = v end)
	end)

	row("When", 28)
	f.start = dropdown(f, 98)
	f.start:SetPoint("TOPLEFT", 52, -32)
	f.start:SetScript("OnClick", function(self)
		openMenu(self, starts, choice.start, function(v) choice.start = v end)
	end)
	f.length = dropdown(f, 84)
	f.length:SetPoint("TOPRIGHT", 0, -32)
	f.length:SetScript("OnClick", function(self)
		openMenu(self, lengths, choice.length, function(v) choice.length = v end)
	end)
	local forText = ptext(f, 11, "muted", "CENTER", NUM)
	forText:SetPoint("LEFT", f.start, "RIGHT", 0, 0)
	forText:SetPoint("RIGHT", f.length, "LEFT", 0, 0)
	forText:SetText("for")

	row("Prize", 56)
	f.prize = makeInput(f, 54, "0", 6)
	f.prize:SetPoint("TOPLEFT", 52, -60)
	f.prize:SetNumeric(true)
	f.prize:SetScript("OnEnterPressed", f.prize.ClearFocus)
	local g = ptext(f, 11, "gold", "LEFT", NUM)
	g:SetPoint("LEFT", f.prize, "RIGHT", 4, 0)
	g:SetText("g")
	f.fair = control(f, 36)
	f.fair:SetPoint("TOPRIGHT", 0, -60)
	f.fair:SetScript("OnClick", function()
		choice.fair = not choice.fair
		UI.Refresh()
	end)
	f.fair:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Fair fights only", 1, 1, 1)
		GameTooltip:AddLine("On: grey kills (far below your level) don't count.", MUTED[1], MUTED[2], MUTED[3])
		GameTooltip:AddLine("Either way, fair fights score more points.", MUTED[1], MUTED[2], MUTED[3])
		GameTooltip:Show()
	end)
	f.fair:HookScript("OnLeave", GameTooltip_Hide)
	local fl = ptext(f, 11, "ink", "RIGHT", NUM)
	fl:SetPoint("RIGHT", f.fair, "LEFT", -8, 0)
	fl:SetText("Fair fights only")

	local go = pageButton(f, "START CONTEST", "gold")
	go:SetPoint("BOTTOMRIGHT", 0, 0)
	go:SetScript("OnClick", startContest)
	go:HookScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Start the contest", 1, 1, 1)
		GameTooltip:AddLine("Everyone running the addon gets a popup.", MUTED[1], MUTED[2], MUTED[3])
		GameTooltip:AddLine("Killing blows on the targets score, with the", MUTED[1], MUTED[2], MUTED[3])
		GameTooltip:AddLine("weekly board's points. You're the referee.", MUTED[1], MUTED[2], MUTED[3])
		GameTooltip:Show()
	end)
	go:HookScript("OnLeave", GameTooltip_Hide)
	f:Hide()
	for i = first, #themers do
		themers[i]()
	end
end

local function refreshForm()
	local C = ns.Contest
	if not contestForm then
		buildForm()
	end
	local f = contestForm
	local t0 = SG.now() + C.STARTS[choice.start][1]
	local probe = { race = choice.race, class = choice.class }
	setHead("NEW CONTEST", nil, ("%s  ·  %s to %s"):format(C.Name(probe), C.Clock(t0), C.Clock(t0 + C.LENGTHS[choice.length][1])))
	actionBtn:SetLabel("CANCEL")
	actionBtn.role = "gold"
	actionBtn:Paint()
	actionBtn:Show()
	f.race.label:SetText(labelOf(f.lists.race, choice.race))
	f.class.label:SetText(labelOf(f.lists.class, choice.class))
	f.start.label:SetText(labelOf(f.lists.start, choice.start))
	f.length.label:SetText(labelOf(f.lists.length, choice.length))
	for _, b in ipairs({ f.race, f.class, f.start, f.length }) do
		b:Paint()
	end
	f.fair.on = choice.fair
	f.fair.label:SetText(choice.fair and "ON" or "OFF")
	f.fair:Paint()
	place(f, FORM_H)
	footL:SetText("One contest at a time")
end

-- The CEO's header button: NEW CONTEST, CANCEL (the form), END NOW or CALL OFF.
function UI.ContestAction()
	local C = ns.Contest
	if formOpen then
		formOpen = false
		hideMenu()
		UI.Refresh()
		return
	end
	local c = C.Current()
	local s = c and C.State(c)
	if s ~= "live" and s ~= "soon" then
		formOpen = true
		UI.Refresh()
		return
	elseif SG.demo then
		SG.print("Demo mode: nothing is ended. /gnomes contest new shows the form.")
		return
	end
	local dialog = StaticPopupDialogs.SMOKINGGNOMES_CONTEST_END or {
		button1 = YES or "Yes", button2 = NO or "No", timeout = 0, whileDead = true, hideOnEscape = true,
		OnAccept = function()
			local _, text = ns.Contest.End()
			SG.print(text)
		end,
	}
	StaticPopupDialogs.SMOKINGGNOMES_CONTEST_END = dialog
	if s == "live" then
		dialog.text = UI.PopupText("End the %s now?\n\nKills from now on don't count. The winner is named in 2 minutes.", C.Name(c))
	else
		dialog.text = UI.PopupText("Call off the %s?\n\nIt hasn't started yet. Everyone gets a popup.", C.Name(c))
	end
	StaticPopup_Show("SMOKINGGNOMES_CONTEST_END")
end

-- /gnomes contest new: the form (the CEO; or a look at it in demo mode).
-- The officers' hunt form (Report tab, CALL A HUNT): where (here, or one of the company's
-- top hunting grounds), when (now or up to two hours ahead) and for how long.
local hf = { choice = { zone = nil, start = 1, length = 1 } } -- the form, and its choices (zone nil: the list's first, here)

function UI.HideHuntForm()
	if hf.form then
		hf.form:Hide()
	end
end

function hf.zone(zones)
	if hf.choice.zone then
		return hf.choice.zone
	end
	return zones[1] and zones[1][1] or nil
end

function hf.build()
	local H = ns.Hunt
	local first = #themers + 1 -- built on first use, after the theme was applied: paint these below
	local f = CreateFrame("Frame", nil, paper)
	f:SetHeight(FORM_H)
	UI.OnWidth(function() f:SetWidth(CW) end)
	local top = rule(f, "hard")
	top:SetPoint("TOPLEFT")
	top:SetPoint("TOPRIGHT")
	local function row(text, y)
		local l = ptext(f, 12, "muted")
		l:SetPoint("LEFT", f, "TOPLEFT", 0, -(y + 14))
		l:SetText(text)
		local line = rule(f, "soft")
		line:SetPoint("TOPLEFT", 0, -(y + 28))
		line:SetPoint("TOPRIGHT", 0, -(y + 28))
	end
	row("Where", 0)
	f.zone = dropdown(f, CW - 52)
	UI.OnWidth(function() f.zone:SetWidth(CW - 52) end)
	f.zone:SetPoint("TOPLEFT", 52, -4)
	f.zone:SetScript("OnClick", function(self)
		local zones = H.Zones()
		openMenu(self, zones, hf.zone(zones), function(v) hf.choice.zone = v end)
	end)
	row("When", 28)
	f.start = dropdown(f, 98)
	f.start:SetPoint("TOPLEFT", 52, -32)
	f.start:SetScript("OnClick", function(self)
		openMenu(self, listOf(H.STARTS), hf.choice.start, function(v) hf.choice.start = v end)
	end)
	f.length = dropdown(f, 84)
	f.length:SetPoint("TOPRIGHT", 0, -32)
	f.length:SetScript("OnClick", function(self)
		openMenu(self, listOf(H.LENGTHS), hf.choice.length, function(v) hf.choice.length = v end)
	end)
	local forText = ptext(f, 11, "muted", "CENTER", NUM)
	forText:SetPoint("LEFT", f.start, "RIGHT", 0, 0)
	forText:SetPoint("RIGHT", f.length, "LEFT", 0, 0)
	forText:SetText("for")
	local note = ptext(f, 10, "muted", "LEFT", NUM)
	note:SetPoint("TOPLEFT", 0, -64)
	UI.OnWidth(function() note:SetWidth(CW) end)
	note:SetWordWrap(true)
	note:SetText("Everyone with the addon gets the call: now, and again when it starts. It counts the company's gnomes in that zone while it runs.")
	local go = pageButton(f, "CALL THE HUNT", "gold")
	go:SetPoint("BOTTOMRIGHT", 0, 0)
	go:SetScript("OnClick", function()
		if SG.demo then
			SG.print("Demo mode: nothing is called.")
			return
		end
		local ok, text = H.Start({ zone = hf.zone(H.Zones()), startIn = H.STARTS[hf.choice.start][1], length = H.LENGTHS[hf.choice.length][1] })
		if not ok then
			SG.print(text)
			return
		end
		hf.choice.zone = nil
		hideMenu()
		UI.ShowView("week", true)
	end)
	f:Hide()
	hf.form = f
	for i = first, #themers do
		themers[i]()
	end
end

function UI.RefreshHuntForm()
	local H, C = ns.Hunt, ns.Contest
	if not hf.form then
		hf.build()
	end
	local f = hf.form
	local zones = H.Zones()
	local zone = hf.zone(zones)
	f.zone.label:SetText(zone and labelOf(zones, zone) or "Go to the open world")
	f.start.label:SetText(H.STARTS[hf.choice.start][2])
	f.length.label:SetText(H.LENGTHS[hf.choice.length][2])
	for _, b in ipairs({ f.zone, f.start, f.length }) do
		b:Paint()
	end
	local startIn, length = H.STARTS[hf.choice.start][1], H.LENGTHS[hf.choice.length][1]
	local t0 = SG.now() + startIn
	setHead("CALL A HUNT", nil, ("Hunt in %s  ·  %s to %s"):format(zone or "?", startIn == 0 and "now" or C.Clock(t0), C.Clock(t0 + length)))
	actionBtn:SetLabel("CANCEL")
	actionBtn.role = "gold"
	actionBtn:Paint()
	actionBtn:Show()
	place(f, FORM_H)
	footL:SetText("One hunt at a time")
	footR:SetText("Top hunting grounds from Zones")
end

function UI.ContestForm()
	if not (SG.isCEO(SG.myName) or SG.demo) then
		SG.print(SG.guildMaster and "Only the guild master (CEO) starts contests."
			or "The guild roster hasn't loaded yet. Try again in a moment.")
		return
	end
	formOpen = true
	UI.ShowView("contest", true)
end

function UI.ConfirmContestPaid(id)
	local c = SG.db.contests and SG.db.contests[id]
	if not c then
		return
	elseif SG.demo then
		SG.print("Demo mode: nothing is marked paid.")
		return
	end
	local dialog = StaticPopupDialogs.SMOKINGGNOMES_CONTEST_PAID or {
		button1 = YES or "Yes", button2 = NO or "No", timeout = 0, whileDead = true, hideOnEscape = true,
		OnAccept = function(_, data)
			local _, text = ns.Contest.MarkPaid(data)
			SG.print(text)
		end,
	}
	StaticPopupDialogs.SMOKINGGNOMES_CONTEST_PAID = dialog
	dialog.text = UI.PopupText("Mark the %dg prize for the %s as paid to %s?\n\nThey get a popup to check their mailbox.",
		c.prize, ns.Contest.Name(c), SG.shortName(c.winner))
	StaticPopup_Show("SMOKINGGNOMES_CONTEST_PAID", nil, nil, id)
end

local function contestRow(r, rank, row, c, isMe, ceo)
	setupRow(r, { rank = true, dot = true, c1W = 52, c2W = 40 }, ROW_H)
	setRank(r, rank)
	local e = SG.db.players[row.name]
	local won = c.final == 1 and c.winner == row.name
	local toPay = won and ceo and c.prize > 0 and c.paid ~= 1
	setName(r, SG.shortName(row.name), e and e.class, won, toPay and "TO PAY" or nil)
	r.c1:SetText(SG.points(row.q))
	r.c2:SetText(row.n)
	r.tipColor = ACCENT
	r.tip = { SG.shortName(row.name), ("%s points from %d kill%s"):format(SG.points(row.q), row.n, row.n == 1 and "" or "s") }
	local k = row.lastKill
	if k then
		r.tip[#r.tip + 1] = ("Last: %s (%s), %s"):format(k.victim, ns.Contest.VictimText(k.race, k.class), SG.ago(k.t))
	end
	if won then
		r.tip[#r.tip + 1] = c.prize > 0 and ("Won the %dg prize%s"):format(c.prize, c.paid == 1 and ", paid" or "") or "Won"
	end
	if toPay then
		r.contestPay = c.id
		r.tip[#r.tip + 1] = "Click: the prize is mailed, mark it paid"
	end
	r.me = isMe
	paintRowBg(r)
end

function UI.RefreshContest()
	local C = ns.Contest
	local ceo = SG.isCEO(SG.myName) or SG.demo -- demo mode shows the CEO's view
	if formOpen and ceo then
		refreshForm()
		return
	end
	formOpen = false
	hideMenu()
	local c = C.Current()
	if c and not C.IsOpen(c) then
		c = nil -- over: gone from the page (the winner's popup and the CEO's prize to-do stay)
	end
	local s = c and C.State(c)
	if not c then
		setHead("CONTEST", nil, "The CEO's contests: he picks the targets, the time and the prize.")
	else
		local sub = C.Name(c) .. "  ·  " .. (c.fair == 1 and "fair fights" or "every kill")
		if c.prize > 0 then
			sub = sub .. ("  ·  prize |cff%s%dg|r"):format(hex(T.gold), c.prize)
		end
		setHead("CONTEST", nil, sub)
	end
	if ceo then
		local label, role = "NEW CONTEST", "gold"
		if s == "live" then
			label, role = "END NOW", "red"
		elseif s == "soon" then
			label, role = "CALL OFF", "red"
		end
		actionBtn:SetLabel(label)
		actionBtn.role = role
		actionBtn:Paint()
		actionBtn:Show()
	end
	pvpSwitch.paint()
	place(pvpSwitch, 16)
	cursor = cursor + 12
	if not c then
		empty:SetText(ceo and "No contest on.\n\nNEW CONTEST starts one: pick a race\nand a class, the time and a prize."
			or "No contest on.\n\nThe CEO starts them.")
		empty:Show()
		return
	end

	local list, total = C.Board(c)
	local now = SG.now()
	local myRank
	for i, row in ipairs(list) do
		if row.name == SG.myName then
			myRank = i
		end
	end
	if #list == 0 then
		local how = ("Kill %s in the open\nworld to score."):format(C.Targets(c))
		if s == "soon" then
			empty:SetText(("Starts at %s.\n\n%s"):format(C.Clock(c.start), how))
		elseif s == "live" then
			empty:SetText("No kills yet.\n\n" .. how)
		else
			empty:SetText("Nobody scored.")
		end
		empty:Show()
	else
		setHeads({ c0 = "NO.", name = "EMPLOYEE", nameX = 24, c1 = "POINTS", c1W = 52, c2 = "KILLS", c2W = 40 })
		local off = firstRow(#list, PAGE_ROWS)
		for i = 1, PAGE_ROWS do
			local row = list[off + i]
			if row then
				contestRow(rows[i], off + i, row, c, row.name == SG.myName, ceo)
				place(rows[i])
			end
		end
		if myRank and (myRank <= off or myRank > off + PAGE_ROWS) then
			contestRow(rows[MAX_ROWS], myRank, list[myRank], c, true, ceo)
			place(rows[MAX_ROWS], nil, 6)
		end
	end

	if s == "soon" then
		footL:SetText("Starts in " .. SG.duration(c.start - now))
	elseif s == "live" then
		footL:SetText("Ends in " .. SG.duration(c.stop - now))
	elseif c.final ~= 1 then
		footL:SetText("Ended " .. C.Clock(c.stop) .. ", winner soon")
	elseif c.prize > 0 and c.winner ~= "" then
		footL:SetText(("Ended %s  ·  prize %s"):format(C.Clock(c.stop), c.paid == 1 and "paid" or "to pay"))
	else
		footL:SetText("Ended " .. C.Clock(c.stop))
	end
	footR:SetText(("Company: |cff%s%d|r kill%s"):format(hex(T.ink), total, total == 1 and "" or "s"))
end

end

-- Self-contained sections (font preview, demo mode, weekly memo) each sit in a do-block so their
-- local variables don't count toward the file's top level: Lua allows 200 there.
do

-- /gnomes fonts: every built-in font the game accepts, each showing a sample line.
local FONT_CANDIDATES = {
	{ "Friz Quadrata (now: names, titles)", "Fonts\\FRIZQT__.TTF" },
	{ "Arial Narrow (now: numbers)", "Fonts\\ARIALN.TTF" },
	{ "Morpheus", "Fonts\\MORPHEUS.TTF" },
	{ "Skurri", "Fonts\\skurri.ttf" },
	{ "Nimrod", "Fonts\\NIM_____.ttf" },
	{ "2002", "Fonts\\2002.ttf" },
	{ "2002 Bold", "Fonts\\2002B.ttf" },
	{ "AR Hei", "Fonts\\ARHei.ttf" },
	{ "AR Kai", "Fonts\\ARKai_T.ttf" },
	{ "AR Kai C", "Fonts\\ARKai_C.ttf" },
	{ "Korean page text", "Fonts\\K_Pagetext.TTF" },
	{ "Korean damage", "Fonts\\K_Damage.TTF" },
	{ "blei00d", "Fonts\\blei00d.TTF" },
}
local fontSheet
function UI.FontPreview()
	if fontSheet then
		fontSheet:SetShown(not fontSheet:IsShown())
		return
	end
	fontSheet = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
	fontSheet:SetFrameStrata("DIALOG")
	fontSheet:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	fontSheet:SetBackdropColor(0.122, 0.102, 0.078, 0.98)
	fontSheet:SetBackdropBorderColor(TRIM[1], TRIM[2], TRIM[3], 0.8)
	fontSheet:SetPoint("CENTER")
	fontSheet:EnableMouse(true)
	fontSheet:SetScript("OnMouseUp", function(self)
		self:Hide()
	end)
	local y, missing = 14, {}
	for _, f in ipairs(FONT_CANDIDATES) do
		local sample = fontSheet:CreateFontString(nil, "OVERLAY")
		if sample:SetFont(f[2], 15, "") then
			local label = fontSheet:CreateFontString(nil, "OVERLAY")
			label:SetFont(NARROW, 10, "")
			label:SetTextColor(0.659, 0.596, 0.471)
			label:SetPoint("TOPLEFT", 16, -y)
			label:SetText(f[1])
			sample:SetTextColor(0.918, 0.875, 0.784)
			sample:SetPoint("TOPLEFT", 16, -(y + 13))
			sample:SetText("PRODUCTION REPORT   Zazzin Zoldyck   3.25   16 gnomes")
			y = y + 13 + math.ceil(sample:GetStringHeight()) + 12
		else
			sample:Hide()
			missing[#missing + 1] = f[1]
		end
	end
	local foot = fontSheet:CreateFontString(nil, "OVERLAY")
	foot:SetFont(NARROW, 10, "")
	foot:SetTextColor(0.659, 0.596, 0.471)
	foot:SetPoint("TOPLEFT", 16, -y)
	foot:SetText((#missing > 0 and ("Not in this client: " .. table.concat(missing, ", ") .. ".  ") or "") .. "Click to close.")
	fontSheet:SetSize(460, y + 30)
end

end

do
---------------------------------------------------------------------------
-- Demo mode (/gnomes demo): a made-up company for store-page screenshots.
--
-- The window shows a full, invented company while it's on. Nothing about it is real,
-- saved or sent: SG.db points at a throwaway copy, the send queue pauses, and the
-- weekly guild chat line can't fire. It ends on /gnomes demo, closing the window,
-- entering combat or logging out, and everything is back exactly as it was.
-- No real names either: you're a made-up employee while it's on (SG.myName is swapped
-- for DEMO_YOU and back), and the CEO is made up too.
---------------------------------------------------------------------------

local realDB, realName
local DEMO_YOU, DEMO_CEO = "Grak Tuskborn", "Morgash Goldtusk"

local DEMO_STAFF = {
	-- name, class, week gnomes, week points, total, honorable, last week points, last week gnomes, Alliance week, Alliance lifetime
	{ "Grimtusk Bloodfang", "WARRIOR", 19, 23.75, 188, 172, 17.5, 14, 31, 412 },
	{ "Zul'mara Shadowvein", "ROGUE", 16, 18.5, 142, 131, 31.5, 22, 27, 356 },
	{ "Velthis Ashenmoor", "WARLOCK", 13, 14.25, 97, 90, 9.0, 8, 22, 240 },
	{ "Moonhoof Thunderhide", "DRUID", 8, 9.25, 61, 58, 6.5, 6, 12, 150 },
	{ "Drekka Skullsplitter", "HUNTER", 6, 6.5, 74, 66, 4.0, 4, 33, 301 },
	{ "Sohkra Stormcaller", "SHAMAN", 5, 5.25, 38, 35, 7.25, 6, 9, 88 },
	{ "Vexmire Duskwhisper", "MAGE", 4, 4.0, 29, 27, 2.5, 2, 5, 60 },
	{ "Bonegrin Rotgut", "PRIEST", 2, 2.0, 12, 11, 0, 0, 6, 41 },
	{ "Ruzgol Ironjaw", "WARRIOR", 1, 1.25, 6, 6, 1.0, 1, 2, 12 },
}
-- Me: fourth place, a little behind third, so the "to #3" tag shows.
local DEMO_ME = { nil, nil, 10, 11.0, 63, 58, 8.0, 7, 14, 97 }
local DEMO_ZONES = {
	{ "Stranglethorn Vale", 14, 61 }, { "Hillsbrad Foothills", 11, 47 }, { "Ashenvale", 9, 38 },
	{ "Tanaris", 7, 25 }, { "Felwood", 5, 19 }, { "Arathi Highlands", 4, 17 },
	{ "The Barrens", 3, 22 }, { "Duskwood", 2, 9 }, { "Stonetalon Mountains", 1, 6 },
}
local DEMO_GNOMES = { "Fizzwick Cogsprocket", "Tinkerbolt Fuzzlebrass", "Nibsy Tinkertop", "Bixby Thistlecog",
	"Wizzle Sparkgear", "Pockets Gearloose", "Dabble Copperspring", "Twitch Boltbuckle" }
local DEMO_RECRUITS = { "Brakkas Ironhide", "Ugrash Bonecleaver", "Tazjin Hexwalker", "Morga Ashfang", "Kelthos Duskbane",
	"Zarja Tidecaller", "Grubnak Stonefist", "Shaela Bloodmoon", "Vorn Grimhowl", "Ishka Venomtongue", "Raztik Sparkfuse",
	"Mordhal Gravesong", "Druzka Wolfsbane", "Thalgrim Coldsnap", "Nezra Swiftclaw", "Orrak Thundermaw", "Halana Dawnhoof",
	"Krogg Ironbelly", "Ziva Nightshade", "Baltur Rageborn", "Yazmira Spiritsong", "Gorvash Skullrend", "Teshka Embermane",
	"Muzgal Bonegnaw", "Sylvra Ashwhisper", "Drogath Blackmaw", "Korvash Emberfist", "Nuri Stormhoof",
	"Grenda Ironjaw", "Ruk Ashenmane", "Vashka Moonscar" }

local function demoEntry(row, cur, now, cm, cf)
	local q = function(points) return math.floor(points * 4 + 0.5) end
	return {
		total = row[5], week = row[3], weekId = cur, assists = math.floor(row[5] / 4), wa = math.floor(row[3] / 3),
		prevWeek = row[8], prevWeekId = cur - 7, lastKill = now - 900, u = now, seen = now - 300,
		class = row[2], lastVictim = DEMO_GNOMES[(row[3] % #DEMO_GNOMES) + 1], wp = q(row[4]), pp = q(row[7]),
		ak = row[10], aw = row[9], hk = row[6], hw = math.max(0, row[3] - 1), ph = row[8], cm = cm or 0, cf = cf or 0,
	}
end

local function bits(ids)
	local mask = 0
	for _, id in ipairs(ids) do
		mask = mask + 2 ^ (id - 1)
	end
	return mask
end

local function buildDemoDB()
	local now, cur = SG.now(), SG.weekId()
	local db = {}
	for k, v in pairs(realDB) do
		db[k] = type(v) == "table" and {} or v
	end
	db.settings = realDB.settings -- the same table: window size and position stay as they are
	db.counted, db.victims = {}, {}

	-- Staff. Commendations: a believable spread, a few firsts.
	local awards = { { 1, 2, 3, 4, 6, 9, 11 }, { 1, 2, 3, 4, 6, 8, 11, 12 }, { 1, 2, 3, 6, 10 }, { 1, 2, 3 },
		{ 1, 2, 3, 13 }, { 1, 2 }, { 1, 2 }, { 1, 2 }, { 1 } }
	local firsts = { { 1, 3, 4 }, { 2, 8, 12 }, { 6, 10 }, {}, { 13 }, {}, {}, {}, {} }
	for i, row in ipairs(DEMO_STAFF) do
		db.players[row[1]] = demoEntry(row, cur, now, bits(awards[i]), bits(firsts[i]))
	end
	local meRow = { SG.myName, (realDB.players[realName] or {}).class or "PRIEST" } -- your real class
	for i = 3, #DEMO_ME do
		meRow[i] = DEMO_ME[i]
	end
	local myAwards = { 1, 2, 3, 6, 9, 14 }
	db.players[SG.myName] = demoEntry(meRow, cur, now, bits(myAwards), 0)

	-- My commendations, with dates and places.
	local at, where = {}, {}
	for i, id in ipairs(myAwards) do
		at[id] = now - (#myAwards - i + 1) * 86400 * 2
		where[id] = DEMO_ZONES[(i % #DEMO_ZONES) + 1][1]
	end
	db.awards[SG.myName] = { at = at, where = where, zones = {} }

	-- My Lab Log.
	local recent = {}
	local pts = { 5, 4, 5, 4, 2, 5, 4, 1 }
	for i = 1, 8 do
		local zone = DEMO_ZONES[((i - 1) % 5) + 1][1]
		recent[i] = { t = now - i * 5400, name = DEMO_GNOMES[i], realm = "", zone = zone, pts = pts[i],
			lvl = 60 - (i % 4) * 2, myLvl = 60, assist = (i == 5) or nil }
	end
	db.recent[SG.myName] = recent
	for i, name in ipairs(DEMO_GNOMES) do
		db.victims[name:lower()] = { name = name, n = (i % 4) + 1, by = { [SG.myName] = 1 } }
	end

	-- Hunting grounds: this month's kill records and all-time tallies.
	local n = 0
	for zi, z in ipairs(DEMO_ZONES) do
		db.zones[z[1]] = { n = z[3], last = now - zi * 3600, lastBy = DEMO_STAFF[(zi % #DEMO_STAFF) + 1][1] }
		for j = 1, z[2] do
			n = n + 1
			local id = "demo" .. n
			db.kills[id] = { id = id, killer = DEMO_STAFF[(j % #DEMO_STAFF) + 1][1], t = now - (j * 7 + zi) * 3600,
				victim = DEMO_GNOMES[(j % #DEMO_GNOMES) + 1], vrealm = "", zone = z[1] }
		end
	end
	db.zonesSince = now - 21 * 86400

	-- Corporate spies: two at large, one eliminated this week, one expired.
	local function spy(id, poster, target, reward, ago, left, status)
		db.bounties[id] = { id = id, poster = poster, target = target, reward = reward,
			created = now - ago, expires = now + left, status = status or "open", u = now - ago }
	end
	spy("demo-b1", DEMO_STAFF[2][1], "Sprocketta Gearsworth", "50g", 3600, 6 * 86400)
	spy("demo-b2", DEMO_STAFF[1][1], "Gearwhistle Spannerby", "25g", 5 * 86400, 2 * 86400)
	spy("demo-b3", DEMO_STAFF[3][1], "Fizzlebang Copperpot", "30g", 2 * 86400, 5 * 86400)
	db.claims["demo-b3"] = { id = "demo-b3", claimer = DEMO_STAFF[1][1], t = now - 7200, guid = "",
		victim = "Fizzlebang Copperpot", zone = "Hillsbrad Foothills" }
	spy("demo-b4", DEMO_STAFF[4][1], "Nuttlebee Fizzlenob", "15g", 7 * 86400 + 3 * 3600, -3 * 3600)
	db.faces = {
		["Sprocketta Gearsworth"] = { class = "ROGUE", race = "Gnome", sex = 3, t = now,
			sz = "Felwood", st = now - 20 * 60, sb = DEMO_STAFF[2][1] },
		["Gearwhistle Spannerby"] = { class = "MAGE", race = "Gnome", sex = 2, t = now,
			sz = "Hillsbrad Foothills", st = now - 3 * 3600, sb = DEMO_STAFF[1][1] },
		["Fizzlebang Copperpot"] = { class = "WARRIOR", race = "Dwarf", sex = 2, t = now },
		["Nuttlebee Fizzlenob"] = { class = "PRIEST", race = "Human", sex = 3, t = now },
	}

	-- Recruiting race (Report, Hiring): three goals, four officers with recruits, two of
	-- them waiting for the CEO, five still below level 20, one struck and one who left.
	local ceo = DEMO_CEO
	db.hiring = { start = now - 12 * 86400, by = ceo, u = now - 12 * 86400, goals = {
		{ n = 10, gold = 100, winner = "", paid = 0 }, { n = 25, gold = 250, winner = "", paid = 0 },
		{ n = 50, gold = 500, winner = "", paid = 0 } } }
	db.hires = {}
	local nr = 0
	local function recruit(by, kind, ago)
		nr = nr + 1
		local name, joined = DEMO_RECRUITS[nr], now - math.floor(ago)
		local h = { recruit = name, recruiter = by, joined = joined, left = 0, alt = 0, again = 0,
			verdict = 0, vt = 0, vby = "", u = joined,
			lvl = kind == "training" and (3 + (nr * 5) % 15) or (20 + (nr * 7) % 38) }
		if kind == "hired" or kind == "struck" then
			h.verdict, h.vby = kind == "hired" and 1 or 2, ceo
			h.vt = math.min(now - 600, joined + ns.Hiring.TRIAL + 3 * 3600)
		elseif kind == "left" then
			h.left = joined + 2 * 86400
		end
		h.u = math.max(h.u, h.vt, h.left)
		db.hires[name] = h
	end
	-- officer, approved, on trial, waiting for the CEO, below the level bar
	local race = { { DEMO_STAFF[1][1], 8, 1, 1, 1 }, { SG.myName, 6, 1, 0, 2 }, { DEMO_STAFF[6][1], 3, 0, 0, 0 },
		{ DEMO_STAFF[2][1], 1, 2, 1, 2 } }
	for i, o in ipairs(race) do
		for j = 1, o[2] do
			recruit(o[1], "hired", (11.8 - j * 0.45 - i * 0.1) * 86400)
		end
		for j = 1, o[3] do
			recruit(o[1], "trial", (1 + j * 1.5 + i * 0.3) * 86400)
		end
		for j = 1, o[4] do
			recruit(o[1], "review", (8 + j + i * 0.2) * 86400)
		end
		for j = 1, o[5] do
			recruit(o[1], "training", (2 + j * 1.7 + i * 0.4) * 86400)
		end
	end
	recruit(DEMO_STAFF[3][1], "struck", 10 * 86400)
	recruit(DEMO_STAFF[4][1], "left", 6 * 86400)

	-- Last month's Employees of the Week, for its Employee of the Month (All time band, medal).
	db.hall = {}
	local H = ns.Hall
	local w = SG.weekId() - 7
	while H.MonthOf(w) == H.MonthOf(SG.weekId()) do
		w = w - 7
	end
	local month, nw = H.MonthOf(w), 0
	while H.MonthOf(w) == month do
		nw = nw + 1
		local who = DEMO_STAFF[nw == 2 and 1 or 2]
		db.hall[w] = { week = w, winner = who[1], pts = (who[7] + 6 - nw) * 4, n = who[8] + 3 - nw, prize = 50,
			paid = 1, by = ceo, paidBy = ceo, u = now - 86400 }
		w = w - 7
	end

	-- A contest running (PvP, Contest): Night Elf Druids, fair fights only, 100g, three
	-- hours from 1h 37m ago. The CEO's own kill counts for the company only.
	local cstart = now - 97 * 60
	db.contests = { demo = { id = "demo", race = "NightElf", class = "DRUID", fair = 1, start = cstart,
		stop = cstart + 3 * 3600, prize = 100, by = "Head Office", winner = "", final = 0, paid = 0, u = cstart } }
	db.ckills = {}
	local druids = { "Thalindra Moonwhisper", "Elarion Starbough", "Sylvaen Dawnleaf", "Maelis Thornwood", "Ilyara Swiftbrook" }
	local nk = 0
	local function ck(killer, pts, ago)
		nk = nk + 1
		local id = "demo-k" .. nk
		db.ckills[id] = { id = id, contest = "demo", killer = killer, t = now - ago, victim = druids[(nk % #druids) + 1],
			race = "NightElf", class = "DRUID", pts = pts }
	end
	for i, pts in ipairs({ 5, 5, 5, 5, 5, 4 }) do
		ck(DEMO_STAFF[1][1], pts, (90 - i * 13) * 60) -- 7.25 points
	end
	for i, pts in ipairs({ 5, 4, 5, 4, 5, 4 }) do
		ck(SG.myName, pts, (85 - i * 12) * 60) -- 6.75
	end
	for i, pts in ipairs({ 5, 5, 4 }) do
		ck(DEMO_STAFF[2][1], pts, (70 - i * 15) * 60) -- 3.5
	end
	ck(DEMO_STAFF[6][1], 5, 20 * 60)
	ck("Head Office", 5, 40 * 60)
	return db
end

local demoWatch, demoDim
-- Demo mode dims the game world behind the interface, so screenshots of the window and
-- the popups read cleanly whatever the scenery (the world draws under every UI frame).
local function setDim(shown)
	if shown and not demoDim then
		demoDim = CreateFrame("Frame", nil, UIParent)
		demoDim:SetAllPoints(UIParent)
		demoDim:SetFrameStrata("BACKGROUND")
		demoDim:SetFrameLevel(0)
		local t = demoDim:CreateTexture(nil, "BACKGROUND")
		t:SetAllPoints()
		t:SetColorTexture(0.02, 0.02, 0.03, 0.9)
	end
	if demoDim then
		demoDim:SetShown(shown)
	end
end

function UI.Demo(on)
	if on == nil then
		on = realDB == nil
	end
	if on and not realDB then
		if InCombatLockdown() then
			SG.print("Demo mode can't start in combat.")
			return
		end
		if _G.SmokingGnomesMemo then
			_G.SmokingGnomesMemo:Hide() -- your real memo has your name on it
		end
		realDB, realName = SG.db, SG.myName
		SG.myName = DEMO_YOU
		SG.db = buildDemoDB()
		SG.demo = true
		if not demoWatch then
			demoWatch = CreateFrame("Frame")
			demoWatch:RegisterEvent("PLAYER_REGEN_DISABLED")
			demoWatch:RegisterEvent("PLAYER_LOGOUT")
			demoWatch:SetScript("OnEvent", function()
				UI.Demo(false)
			end)
			frame:HookScript("OnHide", function()
				UI.Demo(false)
			end)
		end
		mode = "week"
		setDim(true)
		frame:Show()
		UI.Refresh()
		SG.print("Demo mode: a made-up company for screenshots. Nothing is saved or sent. "
			.. "It ends with /gnomes demo, closing the window or entering combat.")
	elseif not on and realDB then
		SG.db, SG.myName = realDB, realName
		realDB, realName = nil, nil
		SG.demo = nil
		ns.Sync.ReplayHeld() -- what the guild sent meanwhile goes into the real data
		setDim(false)
		UI.Refresh()
		SG.print("Demo mode off: your real numbers are back.")
	end
end

end

do
---------------------------------------------------------------------------
-- Weekly memo: after each weekly reset, once, a short report on your last week.
-- /gnomes memo shows it again. Never posted anywhere; it's yours.
---------------------------------------------------------------------------

local memo
local MEMO_W = 320
local MEMO_AWARDS = 3 -- commendations listed by name; any beyond that are counted
local MEMO_PAY_ROWS = 8 -- salaries listed on the CEO's memo; the rest are on the Payroll page
local MEMO_SPY_ROWS = 3 -- spy rewards listed there; the rest are on the Spies tab

-- A small capitals caption over one of the memo's sections.
local function memoCaption(text)
	local c = ptext(memo, 9, "muted", "LEFT", NUM)
	c:SetText(text)
	return c
end

local function buildMemo()
	memo = CreateFrame("Frame", "SmokingGnomesMemo", UIParent, "BackdropTemplate")
	memo:SetSize(MEMO_W, 300)
	memo:SetFrameStrata("DIALOG")
	memo:SetPoint("CENTER", 0, 140)
	memo:SetClampedToScreen(true)
	memo:SetMovable(true)
	memo:EnableMouse(true)
	memo:RegisterForDrag("LeftButton")
	memo:SetScript("OnDragStart", memo.StartMoving)
	memo:SetScript("OnDragStop", memo.StopMovingOrSizing)
	memo:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
	memo:SetBackdropBorderColor(WOOD_EDGE[1], WOOD_EDGE[2], WOOD_EDGE[3], 1)
	themed(function()
		memo:SetBackdropColor(T.paper[1], T.paper[2], T.paper[3], 0.98)
	end)
	local trim = CreateFrame("Frame", nil, memo, "BackdropTemplate")
	trim:SetPoint("TOPLEFT", 3, -3)
	trim:SetPoint("BOTTOMRIGHT", -3, 3)
	trim:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
	trim:SetBackdropBorderColor(TRIM[1], TRIM[2], TRIM[3], 0.55)
	tinsert(UISpecialFrames, "SmokingGnomesMemo") -- Escape closes it

	local crest = makeCrest(memo, 34)
	crest:SetPoint("TOPLEFT", 14, -12)
	memo.title = ptext(memo, 16, "accent")
	memo.title:SetPoint("TOPLEFT", 58, -14)
	memo.title:SetText("WEEKLY MEMO")
	memo.sub = ptext(memo, 10, "muted", "LEFT", NUM)
	memo.sub:SetPoint("TOPLEFT", 58, -34)
	local line = rule(memo, "hard")
	line:SetPoint("TOPLEFT", 16, -56)
	line:SetPoint("TOPRIGHT", -16, -56)

	-- Last week in three numbers: gnomes, points, place.
	local inner = MEMO_W - 32
	local colW = inner / 3
	memo.stats = {}
	for i = 1, 3 do
		local v = ptext(memo, 20, "ink", "CENTER", NUM)
		v:SetPoint("TOP", memo, "TOPLEFT", 16 + (i - 0.5) * colW, -68)
		local c = ptext(memo, 10, "muted", "CENTER", NUM)
		c:SetPoint("TOP", v, "BOTTOM", 0, -3)
		memo.stats[i] = { value = v, cap = c }
		if i > 1 then
			local sep = solid(memo, "BORDER")
			sep:SetSize(1, 34)
			sep:SetPoint("TOPLEFT", 16 + (i - 1) * colW, -68)
			themed(function()
				tint(sep, T.rule, T.soft)
			end)
		end
	end
	memo.detail = ptext(memo, 10, "muted", "CENTER", NUM)
	memo.detail:SetPoint("TOP", memo, "TOP", 0, -110)

	-- The sections below are placed in UI.ShowMemo; empty ones are left out.
	memo.payCap = memoCaption("PAYDAY")
	memo.pay = ptext(memo, 11, "ink", "LEFT")
	memo.pay:SetWordWrap(true)
	memo.pay:SetWidth(inner)

	memo.eowCap = memoCaption("EMPLOYEE OF THE WEEK")
	local eow = CreateFrame("Frame", nil, memo, "BackdropTemplate")
	eow:SetSize(inner, 24)
	eow:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	themed(function()
		eow:SetBackdropColor(T.bandBg[1], T.bandBg[2], T.bandBg[3], T.bandBg[4])
		eow:SetBackdropBorderColor(T.bandEdge[1], T.bandEdge[2], T.bandEdge[3], T.bandEdge[4])
	end)
	eow.star = eow:CreateTexture(nil, "ARTWORK")
	eow.star:SetTexture(STAR_TEX)
	eow.star:SetSize(14, 14)
	eow.star:SetPoint("LEFT", 7, 0)
	eow.name = ptext(eow, 12, "gold")
	eow.name:SetPoint("LEFT", eow.star, "RIGHT", 6, 0)
	eow.pts = ptext(eow, 10, "muted", "RIGHT", NUM)
	eow.pts:SetPoint("RIGHT", -8, 0)
	memo.eow = eow

	-- New commendations: each with its icon in the gold ring, as on the Lab Log.
	memo.awCap = memoCaption("NEW COMMENDATIONS")
	memo.aw = {}
	for i = 1, MEMO_AWARDS do
		local r = CreateFrame("Frame", nil, memo)
		r:SetSize(inner, 18)
		r.ring = disc(r, 18, "ARTWORK", 0)
		r.ring:SetPoint("LEFT")
		r.ring:SetVertexColor(AWARD_RING[1], AWARD_RING[2], AWARD_RING[3], 1)
		r.icon = r:CreateTexture(nil, "ARTWORK", nil, 2)
		r.icon:SetSize(14, 14)
		r.icon:SetPoint("CENTER", r.ring)
		r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
		roundMask(r.icon, r)
		r.name = ptext(r, 11, "accent")
		r.name:SetPoint("LEFT", r.ring, "RIGHT", 7, 0)
		memo.aw[i] = r
	end
	memo.awMore = ptext(memo, 10, "muted", "LEFT", NUM)

	-- The CEO's pay list (name and amount per line, then a total); officers get a note.
	memo.offCap = memoCaption("CEO TO-DO")
	memo.payRows = {}
	for i = 1, MEMO_PAY_ROWS + MEMO_SPY_ROWS + 4 do -- salaries, spy rewards, the bonus, recruiting and contest prizes, the total
		local nm = ptext(memo, 11, "ink", "LEFT")
		local amt = ptext(memo, 11, "gold", "RIGHT", NUM)
		memo.payRows[i] = { name = nm, amt = amt }
	end
	memo.payRule = rule(memo, "soft")
	memo.off = ptext(memo, 11, "ink", "LEFT")
	memo.off:SetWordWrap(true)
	memo.off:SetWidth(inner)

	-- The CEO's staff report: who runs the addon, who's new, who's missing.
	memo.staffCap = memoCaption("STAFF")
	memo.staff = ptext(memo, 11, "ink", "LEFT")
	memo.staff:SetWordWrap(true)
	memo.staff:SetWidth(inner)

	memo.note = ptext(memo, 10, "muted", "LEFT", NUM)
	memo.note:SetPoint("BOTTOMLEFT", 16, 16)
	memo.note:SetText("Sample sent to the lab.")
	memo.ok = pageButton(memo, "FILED", "accent")
	memo.ok:SetPoint("BOTTOMRIGHT", -14, 12)
	memo.ok:SetScript("OnClick", function()
		memo:Hide()
	end)
	for _, fn in ipairs(themers) do -- paint the new parts in the current theme
		fn()
	end
end

-- Last week, for me: gnomes, points and place, payday, the week's winner, new commendations.
local function memoData()
	local cur = SG.weekId()
	local last = cur - 7
	local e = SG.me()
	local d = { last = last, e = e, n = SG.lastWeekCount(e, cur), q = SG.lastWeekPoints(e, cur), hon = SG.lastWeekHonor(e, cur) }
	local ranks = {}
	for name, p in pairs(SG.db.players) do
		local q, n = SG.lastWeekPoints(p, cur), SG.lastWeekCount(p, cur)
		if q > 0 or n > 0 then
			ranks[#ranks + 1] = { name = name, q = q, n = n }
		end
	end
	table.sort(ranks, function(a, b)
		if a.q ~= b.q then
			return a.q > b.q
		elseif a.n ~= b.n then
			return a.n > b.n
		end
		return a.name < b.name
	end)
	d.of = #ranks
	for i, r in ipairs(ranks) do
		if r.name == SG.myName then
			d.rank = i
		end
	end
	local _, preview = ns.Payroll.ViewWeek()
	d.payrollLater = preview and not SG.demo -- demo mode shows a real payday
	local rows, total, percent = ns.Payroll.Compute(last, false)
	d.percent = percent
	for _, r in ipairs(rows) do
		if r.name == SG.myName then
			d.listed, d.pay, d.title = true, r.pay, r.title
		end
	end
	d.paid = ns.Payroll.Record(last) ~= nil
	d.payList = {} -- everyone owed a salary, biggest first
	for _, r in ipairs(rows) do
		if r.pay > 0 then
			d.payList[#d.payList + 1] = r
		end
	end
	d.winner, d.winnerPts = SG.lastWeekWinner()
	-- The CEO pays everyone (demo mode previews that); officers are pointed to the guild bank.
	if SG.demo or SG.isCEO(SG.myName) then
		d.role = "ceo"
	elseif SG.IsOfficer(SG.myName) == true then
		d.role = "officer"
	end
	-- The Employee of the Week bonus for last week: amount (gold), winner, paid or not.
	if d.winner and (SG.demo or last >= ns.Hall.FIRST_WEEK) then
		local h = ns.Hall.Week(last)
		d.bonus = h and h.prize or ns.Hall.Prize()
		d.bonusTo = (h and not SG.isCEO(h.winner)) and h.winner or d.winner
		d.bonusPaid = h and (h.paid or 0) == 1
	end
	-- Spy rewards the CEO still has to pay (any week).
	if d.role == "ceo" then
		d.spies = ns.Bounty.Unpaid()
		d.hirePrize = ns.Hiring.Unpaid()  -- a recruiting goal won and not paid yet
		d.hires = ns.Hiring.ToApprove()   -- officers' recruits waiting for a verdict
		d.contestPrize = ns.Contest.Unpaid() -- a contest won and its prize not paid yet
	end
	local weekEnd = SG.now() + SG.secondsUntilReset() - 7 * 86400
	if d.role == "ceo" then
		d.quota, d.quotaCount, d.quotaWho = ns.Quota.LastWeek() -- last week's quota and its bonus
		d.hunts = ns.Hunt.Led(weekEnd - 7 * 86400, weekEnd)        -- the hunts officers led
	end
	-- The CEO: how the addon is spreading through the guild (not in demo mode).
	if d.role == "ceo" and not SG.demo then
		d.staff = ns.Sync.Staff(weekEnd - 7 * 86400, weekEnd)
	end
	d.got = {}
	local at = (ns.Awards.Store().at) or {}
	for id, t in pairs(at) do
		if t >= weekEnd - 7 * 86400 and t < weekEnd then
			local a = ns.Awards.Get(id)
			if a then
				d.got[#d.got + 1] = a
			end
		end
	end
	table.sort(d.got, function(a, b)
		return a.id < b.id
	end)
	return d
end

-- The payday line: what last week paid, or plainly why it paid nothing.
local function paydayText(d)
	local gold, red = hex(T.gold), hex(T.red)
	local none = ("|cff%sNo payday.|r "):format(red)
	if not SG.paysSalaries() then
		return nil -- this company doesn't pay salaries: no payday section
	elseif d.payrollLater then
		return ("The first payday is for the week ending %s."):format(ns.Hall.WeekLabel(ns.Payroll.FirstWeek()))
	elseif SG.guildMaster and SG.sameName(SG.myName, SG.guildMaster) then
		return "The CEO isn't on the payroll."
	elseif d.listed and d.pay > 0 then
		local s = ("|cff%s%s|r as %s."):format(gold, SG.money(d.pay), d.title)
		if d.percent and d.percent < 100 then
			s = s .. (" Cut to %d%% by the budget cap."):format(d.percent)
		end
		return s .. (d.paid and " Paid." or " An officer pays it by mail.")
	elseif d.listed then
		local now, nextTitle, need, nowPay, nextPay = SG.jobTitle(SG.myName, SG.honorCount(d.e))
		if nowPay > 0 then
			return none .. ("%s is an unpaid title. You've since made %s: %s a week from now on."):format(d.title, now, SG.money(nowPay))
		elseif nextTitle then
			return none .. ("%s is an unpaid title. %d more honorable gnome%s to %s (%s a week)."):format(
				d.title, need, need == 1 and "" or "s", nextTitle, SG.money(nextPay or 0))
		end
		return none .. d.title .. " is an unpaid title."
	elseif d.n > 0 then
		return none .. "None of your gnomes were honorable (grey to you). No work, no pay."
	end
	return none .. "No gnomes harvested. No work, no pay."
end

-- The CEO's pay list: last week's salaries and bonus, plus spy rewards still owed, as
-- { name, copper, isExtra } lines; notes (paid, nothing owed, more elsewhere) and how to
-- mark each one paid.
local function payList(d)
	local acc = hex(T.accent)
	local items, notes, cmds = {}, {}, {}
	if not d.payrollLater and SG.paysSalaries() then
		if d.paid then
			notes[#notes + 1] = ("Salaries: |cff%sPaid|r."):format(acc)
		elseif #d.payList == 0 then
			notes[#notes + 1] = "Salaries: nobody is owed one."
		else
			for i, r in ipairs(d.payList) do
				if i <= MEMO_PAY_ROWS then
					items[#items + 1] = { SG.shortName(r.name), r.pay }
				end
			end
			if #d.payList > MEMO_PAY_ROWS then
				notes[#notes + 1] = ("+%d more on the Payroll page (the gold coin)."):format(#d.payList - MEMO_PAY_ROWS)
			end
			cmds[#cmds + 1] = "/gnomes payroll paid"
		end
	end
	if d.bonusPaid then
		notes[#notes + 1] = ("Employee of the Week bonus: |cff%sPaid|r."):format(acc)
	elseif d.bonus and d.bonus > 0 then
		items[#items + 1] = { SG.shortName(d.bonusTo) .. "  (bonus)", d.bonus * 10000, true }
		cmds[#cmds + 1] = "/gnomes paid"
	elseif d.bonus then
		notes[#notes + 1] = ("No Employee of the Week bonus set. |cff%s/gnomes prize 50|r sets one."):format(acc)
	end
	local g = d.hirePrize
	if g then
		items[#items + 1] = { SG.shortName(g.winner) .. "  (recruiting)", g.gold * 10000, true }
		cmds[#cmds + 1] = "/gnomes hiring paid"
	end
	local cp = d.contestPrize
	if cp then
		items[#items + 1] = { SG.shortName(cp.winner) .. "  (contest)", cp.prize * 10000, true }
		cmds[#cmds + 1] = "/gnomes contest paid"
	end
	-- Last week's company quota: met and its bonus to share, or missed.
	local q = d.quota
	if q and q.target > 0 then
		local who = d.quotaWho or {}
		if d.quotaCount < q.target then
			notes[#notes + 1] = ("Company quota missed: %d of %d gnomes."):format(d.quotaCount, q.target)
		elseif q.bonus > 0 and #who > 0 then
			if q.paid == 1 then
				notes[#notes + 1] = ("Quota bonus: |cff%sPaid|r."):format(acc)
			else
				local each = ns.Quota.Share(q, #who)
				items[#items + 1] = { ("Quota: %d staff, %s each"):format(#who, SG.money(each)), each * #who, true }
				cmds[#cmds + 1] = "/gnomes quota paid"
				notes[#notes + 1] = ("Quota met (%d of %d). Who chipped in: |cff%s/gnomes quota last|r."):format(d.quotaCount, q.target, acc)
			end
		else
			notes[#notes + 1] = ("Company quota met: %d of %d gnomes."):format(d.quotaCount, q.target)
		end
	end
	-- The hunts officers led last week.
	if d.hunts then
		if #d.hunts == 0 then
			notes[#notes + 1] = "No hunts led last week. Officers call one with /gnomes hunt."
		else
			local parts = {}
			for i, r in ipairs(d.hunts) do
				if i <= 3 then
					parts[#parts + 1] = ("%s %d (%d gnome%s)"):format(firstName(r.name), r.hunts, r.gnomes, r.gnomes == 1 and "" or "s")
				end
			end
			notes[#notes + 1] = "Hunts led: " .. table.concat(parts, ", ") .. (#d.hunts > 3 and (" and %d more."):format(#d.hunts - 3) or ".")
		end
	end
	local spies, extra = d.spies or {}, 0
	for _, u in ipairs(spies) do
		if u.copper > 0 and #items < MEMO_PAY_ROWS + MEMO_SPY_ROWS + 3 and extra < MEMO_SPY_ROWS then
			items[#items + 1] = { SG.shortName(u.c.claimer) .. "  (spy: " .. u.b.target:match("^(%S+)") .. ")", u.copper, true }
			extra = extra + 1
		end
	end
	if #spies > extra then
		notes[#notes + 1] = ("+%d more spy reward%s on the Spies tab."):format(#spies - extra, #spies - extra == 1 and "" or "s")
	end
	local total = 0 -- every salary owed (listed or not), the bonus and the spy rewards listed
	if not d.payrollLater and not d.paid then
		for _, r in ipairs(d.payList) do
			total = total + r.pay
		end
	end
	for _, it in ipairs(items) do
		if it[3] then
			total = total + it[2]
		end
	end
	if #cmds > 0 then
		notes[#notes + 1] = ("Pay by mail, then type |cff%s%s|r."):format(acc, table.concat(cmds, "|r and |cff" .. acc))
	end
	if #spies > 0 then
		notes[#notes + 1] = "Spy rewards: once mailed, click each TO PAY case on the Spies tab."
	end
	local hires = d.hires or {}
	if #hires > 0 then
		local names = {}
		for i = 1, math.min(#hires, 3) do
			names[i] = ("%s (%s)"):format(firstName(hires[i].recruit), firstName(hires[i].recruiter))
		end
		notes[#notes + 1] = ("Hires to approve: %s%s. Report tab, Hiring."):format(table.concat(names, ", "),
			#hires > 3 and (" and %d more"):format(#hires - 3) or "")
	end
	return items, notes, total
end

function UI.ShowMemo()
	if not memo then
		buildMemo()
	end
	local d = memoData()
	memo.sub:SetText(("To: %s  ·  Week ending %s"):format(SG.shortName(SG.myName), ns.Hall.WeekLabel(d.last)))
	local inner = MEMO_W - 32

	local st = memo.stats
	st[1].value:SetText(d.n)
	st[1].cap:SetText(d.n == 1 and "gnome" or "gnomes")
	st[2].value:SetText(SG.points(d.q))
	st[2].cap:SetText(d.q == 4 and "point" or "points")
	st[3].value:SetText(d.n > 0 and d.rank and ("#" .. d.rank) or "-")
	st[3].cap:SetText(d.n > 0 and d.rank and ("of " .. d.of) or "not ranked")
	if d.n == 0 then
		memo.detail:SetText("No gnomes harvested last week.")
	elseif d.hon == d.n then
		memo.detail:SetText(d.n == 1 and "Honorable." or ("All %d honorable."):format(d.n))
	else
		memo.detail:SetText(("%d of %d honorable."):format(d.hon, d.n))
	end

	local y = -134
	local function caption(c)
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", 16, y)
		c:Show()
		y = y - 14
	end

	local payday = paydayText(d)
	memo.payCap:Hide()
	memo.pay:Hide()
	if payday then
		caption(memo.payCap)
		memo.pay:SetText(payday)
		memo.pay:ClearAllPoints()
		memo.pay:SetPoint("TOPLEFT", 16, y)
		memo.pay:Show()
		y = y - math.ceil(memo.pay:GetStringHeight()) - 14
	end

	local eow = memo.eow
	memo.eowCap:Hide()
	eow:Hide()
	if d.winner then
		local mine = d.winner == SG.myName
		memo.eowCap:SetText(mine and "EMPLOYEE OF THE WEEK  ·  THAT'S YOU" or "EMPLOYEE OF THE WEEK")
		caption(memo.eowCap)
		eow:ClearAllPoints()
		eow:SetPoint("TOPLEFT", 16, y)
		eow.pts:SetText(d.winnerPts .. " pts")
		local room = inner - 27 - math.ceil(eow.pts:GetStringWidth()) - 16
		local full = SG.shortName(d.winner)
		fitText(eow.name, full, room)
		if eow.name:IsTruncated() then
			fitText(eow.name, full:match("^(%S+)") or full, room)
		end
		eow:Show()
		y = y - 24 - 14
	end

	memo.awCap:Hide()
	memo.awMore:Hide()
	for i, r in ipairs(memo.aw) do
		local a = d.got[i]
		r:Hide()
		if a then
			if i == 1 then
				caption(memo.awCap)
			end
			r.icon:SetTexture(a.icon)
			r.name:SetText(a.name)
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", 16, y)
			r:Show()
			y = y - 22
		end
	end
	if #d.got > MEMO_AWARDS then
		memo.awMore:SetText(("+%d more on the Lab Log"):format(#d.got - MEMO_AWARDS))
		memo.awMore:ClearAllPoints()
		memo.awMore:SetPoint("TOPLEFT", 16, y - 1)
		memo.awMore:Show()
		y = y - 16
	end
	if #d.got > 0 then
		y = y - 6
	end

	-- The CEO: who to pay. Officers: the CEO pays, so they're pointed to the guild bank.
	memo.offCap:Hide()
	memo.off:Hide()
	memo.payRule:Hide()
	for _, pr in ipairs(memo.payRows) do
		pr.name:Hide()
		pr.amt:Hide()
	end
	local notes
	if d.role == "ceo" then
		local items, total
		items, notes, total = payList(d)
		if #items > 0 or #notes > 0 then
			memo.offCap:SetText("CEO TO-DO  ·  WHO TO PAY")
			caption(memo.offCap)
			local function payRow(i, label, copper, role)
				local pr = memo.payRows[i]
				ink(pr.name, role)
				fitText(pr.name, label, inner - 70)
				pr.amt:SetText(SG.money(copper))
				pr.name:ClearAllPoints()
				pr.name:SetPoint("TOPLEFT", 16, y)
				pr.amt:ClearAllPoints()
				pr.amt:SetPoint("TOPRIGHT", -16, y)
				pr.name:Show()
				pr.amt:Show()
				y = y - 16
			end
			for i, it in ipairs(items) do
				payRow(i, it[1], it[2], it[3] and "gold" or "ink")
			end
			if #items > 0 then
				memo.payRule:ClearAllPoints()
				memo.payRule:SetPoint("TOPLEFT", 16, y - 1)
				memo.payRule:SetPoint("TOPRIGHT", -16, y - 1)
				memo.payRule:Show()
				y = y - 6
				payRow(#items + 1, "Total", total, "muted")
				y = y - 4
			end
		end
	elseif d.role == "officer" and ((not d.payrollLater and not d.paid and #d.payList > 0)
		or (d.bonus and d.bonus > 0 and not d.bonusPaid)) then
		memo.offCap:SetText("FOR OFFICERS")
		caption(memo.offCap)
		notes = { ns.Payroll.OFFICER_NOTE }
	end
	if notes and #notes > 0 then
		memo.off:SetText(table.concat(notes, "\n"))
		memo.off:ClearAllPoints()
		memo.off:SetPoint("TOPLEFT", 16, y)
		memo.off:Show()
		y = y - math.ceil(memo.off:GetStringHeight()) - 14
	elseif memo.offCap:IsShown() then
		y = y - 10
	end

	-- The CEO: how the addon is spreading through the guild.
	memo.staffCap:Hide()
	memo.staff:Hide()
	local s = d.staff
	if s and s.total > 0 then
		local function names(list)
			local out = {}
			for i = 1, math.min(#list, 5) do
				out[i] = SG.shortName(list[i])
			end
			return table.concat(out, ", ") .. (#list > 5 and (" and %d more"):format(#list - 5) or "")
		end
		local gold, acc, muted = hex(T.gold), hex(T.accent), hex(T.muted)
		local lines = { ("|cff%s%d of %d|r run the addon."):format(gold, s.have, s.total) }
		if #s.new > 0 then
			lines[#lines + 1] = ("|cff%sNew last week (%d):|r %s."):format(acc, #s.new, names(s.new))
		elseif s.since then
			lines[#lines + 1] = ("|cff%sNew staff are counted from %s on.|r"):format(muted, (date("%d %b", s.since):gsub("^0", "")))
		else
			lines[#lines + 1] = ("|cff%sNew last week:|r none."):format(muted)
		end
		if #s.missing > 0 then
			lines[#lines + 1] = ("|cff%s%s (%d):|r %s."):format(muted,
				s.recent and "Played this week, not on it yet" or "Not on it yet", #s.missing, names(s.missing))
		end
		lines[#lines + 1] = ("|cff%s/gnomes who lists everyone.|r"):format(muted)
		caption(memo.staffCap)
		memo.staff:SetText(table.concat(lines, "\n"))
		memo.staff:ClearAllPoints()
		memo.staff:SetPoint("TOPLEFT", 16, y)
		memo.staff:Show()
		y = y - math.ceil(memo.staff:GetStringHeight()) - 14
	end

	memo:SetHeight(40 - y)
	memo:Show()
end

-- Once per fresh week, shortly after logging in: the memo, if the company did anything
-- last week. Never in demo mode; in combat it waits until you're out.
function UI.CheckMemo()
	if SG.demo or not SG.db then
		return
	end
	local s = SG.db.settings
	local cur = SG.weekId()
	-- Once a week per character: alts share the saved data, and the guild master's alt
	-- logging in first used to use up the CEO's memo (the one with the pay list).
	s.memoWeeks = s.memoWeeks or {}
	if s.memoWeeks[SG.myName] == cur then
		return
	end
	if InCombatLockdown() then
		C_Timer.After(15, UI.CheckMemo)
		return
	end
	for _, p in pairs(SG.db.players) do
		if SG.lastWeekCount(p, cur) > 0 then
			s.memoWeeks[SG.myName] = cur
			UI.ShowMemo()
			return
		end
	end
end

end -- (the self-contained sections above keep their locals out of the file's top level)

do
---------------------------------------------------------------------------
-- Staff survey (ns.Survey in Contest.lua): a popup once per account after login while
-- it's open and you haven't voted, then the survey tab at the end of the tab row. The
-- ballot first; after voting (and once it closes), the results.
---------------------------------------------------------------------------

local survey

local function buildSurvey()
	local W2, inner = 300, 268
	survey = CreateFrame("Frame", "SmokingGnomesSurvey", UIParent, "BackdropTemplate")
	survey:SetSize(W2, 300)
	survey:SetFrameStrata("DIALOG")
	survey:SetPoint("CENTER", 0, 140)
	survey:SetClampedToScreen(true)
	survey:SetMovable(true)
	survey:EnableMouse(true)
	survey:RegisterForDrag("LeftButton")
	survey:SetScript("OnDragStart", survey.StartMoving)
	survey:SetScript("OnDragStop", survey.StopMovingOrSizing)
	survey:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
	survey:SetBackdropBorderColor(WOOD_EDGE[1], WOOD_EDGE[2], WOOD_EDGE[3], 1)
	themed(function()
		survey:SetBackdropColor(T.paper[1], T.paper[2], T.paper[3], 0.98)
	end)
	local trim = CreateFrame("Frame", nil, survey, "BackdropTemplate")
	trim:SetPoint("TOPLEFT", 3, -3)
	trim:SetPoint("BOTTOMRIGHT", -3, 3)
	trim:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
	trim:SetBackdropBorderColor(TRIM[1], TRIM[2], TRIM[3], 0.55)
	tinsert(UISpecialFrames, "SmokingGnomesSurvey") -- Escape closes it

	local crest = makeCrest(survey, 34)
	crest:SetPoint("TOPLEFT", 14, -12)
	survey.title = ptext(survey, 16, "accent")
	survey.title:SetPoint("TOPLEFT", 58, -14)
	survey.title:SetText("STAFF SURVEY")
	survey.sub = ptext(survey, 10, "muted", "LEFT", NUM)
	survey.sub:SetPoint("TOPLEFT", 58, -34)
	local line = rule(survey, "hard")
	line:SetPoint("TOPLEFT", 16, -56)
	line:SetPoint("TOPRIGHT", -16, -56)
	survey.question = ptext(survey, 13, "ink")
	survey.question:SetPoint("TOPLEFT", 16, -68)
	survey.hint = ptext(survey, 10, "muted", "LEFT", NUM)
	survey.hint:SetPoint("TOPLEFT", 16, -86)

	-- The ballot: one box per option still on it, each ticked one in gold (as many as you
	-- like). Retired options (built since) are left out here and in the results.
	survey.opts = {}
	survey.picks = {}
	for slot, entry in ipairs(ns.Survey.Options()) do
		local i, o = entry[1], entry[2]
		local b = CreateFrame("Button", nil, survey, "BackdropTemplate")
		b:SetSize(inner, 38)
		b:SetPoint("TOPLEFT", 16, -104 - (slot - 1) * 42)
		b:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		b.name = ptext(b, 12, "ink")
		b.name:SetPoint("TOPLEFT", 10, -6)
		b.name:SetText(o[1])
		b.desc = ptext(b, 10, "muted", "LEFT", NUM)
		b.desc:SetPoint("TOPLEFT", 10, -22)
		b.desc:SetText(o[2])
		-- The tick box on the right: an outline, filled gold when ticked.
		b.box = CreateFrame("Frame", nil, b, "BackdropTemplate")
		b.box:SetSize(12, 12)
		b.box:SetPoint("RIGHT", -10, 0)
		b.box:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
		b.tick = solid(b.box, "ARTWORK")
		b.tick:SetPoint("TOPLEFT", 3, -3)
		b.tick:SetPoint("BOTTOMRIGHT", -3, 3)
		function b:Paint()
			local on = survey.picks[i] == true
			if on then
				self.box:SetBackdropBorderColor(T.gold[1], T.gold[2], T.gold[3], 0.9)
			else
				self.box:SetBackdropBorderColor(T.ink[1], T.ink[2], T.ink[3], self.hover and 0.6 or 0.35)
			end
			tint(self.tick, T.gold)
			self.tick:SetShown(on)
			local face = on and T.gold or (self.hover and T.hover or nil)
			if face then
				self:SetBackdropColor(face[1], face[2], face[3], on and 0.10 or face[4])
			else
				self:SetBackdropColor(0, 0, 0, 0)
			end
			if on then
				self:SetBackdropBorderColor(T.gold[1], T.gold[2], T.gold[3], 0.85)
			else
				self:SetBackdropBorderColor(T.rule[1], T.rule[2], T.rule[3], self.hover and T.hard or T.soft * 2)
			end
			ink(self.name, on and "gold" or "ink")
		end
		b:SetScript("OnClick", function()
			survey.picks[i] = not survey.picks[i] or nil
			survey.err = nil
			UI.RefreshSurvey()
		end)
		b:SetScript("OnEnter", function(self)
			self.hover = true
			self:Paint()
		end)
		b:SetScript("OnLeave", function(self)
			self.hover = false
			self:Paint()
		end)
		survey.opts[slot] = b
	end

	-- The results: name, votes and a bar per option still on the ballot.
	survey.res = {}
	for slot, entry in ipairs(ns.Survey.Options()) do
		local r = { index = entry[1] }
		r.name = ptext(survey, 11, "ink")
		r.name:SetPoint("TOPLEFT", 16, -104 - (slot - 1) * 30)
		r.n = ptext(survey, 11, "ink", "RIGHT", NUM)
		r.n:SetPoint("TOPRIGHT", -16, -104 - (slot - 1) * 30)
		r.bar = makeBar(survey, 4)
		r.bar:SetWidth(inner)
		r.bar:SetPoint("TOPLEFT", 16, -120 - (slot - 1) * 30)
		survey.res[slot] = r
	end

	survey.note = ptext(survey, 10, "muted", "LEFT", NUM)
	survey.note:SetPoint("BOTTOMLEFT", 16, 38)
	survey.ok = pageButton(survey, "CAST VOTE", "accent")
	survey.ok:SetPoint("BOTTOMRIGHT", -14, 12)
	survey.ok:SetScript("OnClick", function()
		if survey.view == "ballot" then
			local ok, text = ns.Survey.Vote(survey.picks)
			if ok then
				survey.view = "results"
			else
				survey.err = text
			end
			UI.RefreshSurvey()
		else
			survey:Hide()
		end
	end)
	survey.change = pageButton(survey, "CHANGE VOTE", "muted")
	survey.change:SetPoint("RIGHT", survey.ok, "LEFT", -6, 0)
	survey.change:SetScript("OnClick", function()
		survey.view = "ballot"
		survey.picks = ns.Survey.MyPicks() or {}
		UI.RefreshSurvey()
	end)
	survey:SetScript("OnHide", function()
		ns.UI.RefreshSoon() -- the survey tab's dot
	end)
	for _, fn in ipairs(themers) do -- paint the new parts in the current theme
		fn()
	end
end

local function paintSurvey()
	local S = ns.Survey
	local state = S.State()
	local mine = S.MyPicks()
	if state ~= "open" then
		survey.view = "results"
	end
	survey.question:SetText(S.CURRENT.question)
	if state == "open" then
		survey.sub:SetText("From R&D  ·  closes " .. S.LastDay())
	else
		survey.sub:SetText("From R&D  ·  closed " .. S.LastDay())
	end
	local ballot = survey.view == "ballot"
	for _, b in ipairs(survey.opts) do
		b:SetShown(ballot)
		b:Paint()
	end
	local counts, total, lead = S.Results()
	local top = 1
	for i = 1, #counts do
		top = math.max(top, counts[i])
	end
	for _, r in ipairs(survey.res) do
		local i = r.index
		local name = S.CURRENT.options[i][1]
		local ticked = mine ~= nil and mine[i] == true
		r.name:SetText(ticked and (name .. "  (your vote)") or name)
		ink(r.name, ticked and "gold" or "ink")
		r.n:SetText(counts[i])
		r.bar:SetValue(counts[i] / top, 268)
		r.name:SetShown(not ballot)
		r.n:SetShown(not ballot)
		r.bar:SetShown(not ballot)
	end
	local n = #survey.opts
	local bottom
	if ballot then
		survey.hint:SetText("Tick as many as you like. You can change it until " .. S.LastDay() .. ".")
		survey.ok:SetLabel("CAST VOTE")
		survey.change:Hide()
		bottom = 104 + n * 42
		if survey.err then
			survey.note:SetText("|cff" .. hex(T.red) .. survey.err .. "|r")
		else
			survey.note:SetText(mine and "Change your ticks, then cast it." or "Tick one or more, then cast your vote.")
		end
	else
		survey.ok:SetLabel("FILED")
		survey.change:SetShown(state == "open")
		bottom = 104 + n * 30
		local ballots = ("%d ballot%s"):format(total, total == 1 and "" or "s")
		if state == "open" then
			survey.hint:SetText(mine and "Thanks. The board counts every vote." or "You haven't voted yet.")
			survey.note:SetText(ballots .. " filed so far.")
		else
			survey.hint:SetText("The survey has closed. R&D thanks the staff.")
			if total == 0 then
				survey.note:SetText("No votes were cast.")
			elseif lead then
				survey.note:SetText(("Most votes: %s (on %d of %s)."):format(S.CURRENT.options[lead][1], counts[lead], ballots))
			else
				survey.note:SetText(("A tie at the top, %s in all."):format(ballots))
			end
		end
	end
	survey:SetHeight(bottom + 64)
end

-- /gnomes survey, the survey tab and the login popup.
function UI.ShowSurvey()
	local S = ns.Survey
	if not S.State() then
		SG.print("No staff survey right now.")
		return
	end
	if not survey then
		buildSurvey()
	end
	survey.err = nil
	survey.picks = S.MyPicks() or {}
	survey.view = (S.State() == "open" and not S.MyChoice()) and "ballot" or "results"
	paintSurvey()
	survey:Show()
	ns.UI.RefreshSoon()
end

-- A vote came in or changed: redraw the popup if it's up, and the tab.
function UI.RefreshSurvey()
	if survey and survey:IsShown() then
		paintSurvey()
	end
	ns.UI.RefreshSoon()
end

-- Once per account, shortly after logging in, while the survey is open and this account
-- hasn't voted. Never in demo mode or in combat, and not on top of the weekly memo.
function UI.CheckSurvey()
	local S = ns.Survey
	if SG.demo or not SG.db or S.State() ~= "open" or S.MyChoice() then
		return
	end
	local s = SG.db.settings
	s.surveySeen = s.surveySeen or {}
	local key = S.CURRENT.seen or S.CURRENT.id -- a new mark asks again (an option was retired)
	if s.surveySeen[key] then
		return
	end
	local memo, news, toast = _G.SmokingGnomesMemo, _G.SmokingGnomesNews, _G.SmokingGnomesNewsToast
	if InCombatLockdown() or (memo and memo:IsShown()) or (news and news:IsShown()) or (toast and toast:IsShown())
		or ns.News.waiting then
		C_Timer.After(15, UI.CheckSurvey) -- the bulletin first: it explains the survey
		return
	end
	s.surveySeen[key] = true
	UI.ShowSurvey()
end

-- The survey tab at the end of the tab row (while there's a survey to show): the petition
-- icon, and a gold dot until this account has voted.
function UI.PaintSurveyTab(b)
	local S = ns.Survey
	local state = S.State()
	b:SetShown(state ~= nil)
	if not state then
		return
	end
	b.active = survey and survey:IsShown()
	paintTab(b)
	b:SetSize(30, b.active and 26 or 22)
	b.dot:SetShown(state == "open" and not S.MyChoice())
end

end

do
---------------------------------------------------------------------------
-- Company bulletin (ns.News in Core.lua): once after an update, a small toast at the top
-- of the screen ("NEW FROM R&D") that fades by itself; clicking it opens the card with
-- what changed and what to do, the CEO's (or the officers') own to-dos first.
-- /gnomes news opens the card again.
---------------------------------------------------------------------------

local news, toast
local NEWS_W = 320
local NEWS_LINES, NEWS_TODOS = 8, 6 -- the most shown; the newest version's come first
local TODO_CAPS = { ceo = "CEO TO-DO", officer = "OFFICERS' TO-DO" }
local TOAST_SECS = 15 -- on screen this long (longer while the mouse is over it), then fades

local function buildNews()
	local inner = NEWS_W - 32
	news = CreateFrame("Frame", "SmokingGnomesNews", UIParent, "BackdropTemplate")
	news:SetSize(NEWS_W, 300)
	news:SetFrameStrata("DIALOG")
	news:SetPoint("CENTER", 0, 140)
	news:SetClampedToScreen(true)
	news:SetMovable(true)
	news:EnableMouse(true)
	news:RegisterForDrag("LeftButton")
	news:SetScript("OnDragStart", news.StartMoving)
	news:SetScript("OnDragStop", news.StopMovingOrSizing)
	news:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
	news:SetBackdropBorderColor(WOOD_EDGE[1], WOOD_EDGE[2], WOOD_EDGE[3], 1)
	themed(function()
		news:SetBackdropColor(T.paper[1], T.paper[2], T.paper[3], 0.98)
	end)
	local trim = CreateFrame("Frame", nil, news, "BackdropTemplate")
	trim:SetPoint("TOPLEFT", 3, -3)
	trim:SetPoint("BOTTOMRIGHT", -3, 3)
	trim:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
	trim:SetBackdropBorderColor(TRIM[1], TRIM[2], TRIM[3], 0.55)
	tinsert(UISpecialFrames, "SmokingGnomesNews") -- Escape closes it

	local crest = makeCrest(news, 34)
	crest:SetPoint("TOPLEFT", 14, -12)
	local title = ptext(news, 16, "accent")
	title:SetPoint("TOPLEFT", 58, -14)
	title:SetText("COMPANY BULLETIN")
	news.sub = ptext(news, 10, "muted", "LEFT", NUM)
	news.sub:SetPoint("TOPLEFT", 58, -34)
	local line = rule(news, "hard")
	line:SetPoint("TOPLEFT", 16, -56)
	line:SetPoint("TOPRIGHT", -16, -56)

	news.newCap = ptext(news, 9, "muted", "LEFT", NUM)
	news.newCap:SetText("WHAT'S NEW")
	news.todoCap = ptext(news, 9, "muted", "LEFT", NUM)
	-- The changes: a small green square, then the text, wrapped.
	news.lines = {}
	for i = 1, NEWS_LINES do
		local mark = solid(news, "ARTWORK")
		mark:SetSize(5, 5)
		themed(function()
			tint(mark, T.accent, 1)
		end)
		local t = ptext(news, 11, "ink")
		t:SetWordWrap(true)
		t:SetWidth(inner - 12)
		news.lines[i] = { mark = mark, text = t }
	end
	-- The to-dos, numbered in gold.
	news.todos = {}
	for i = 1, NEWS_TODOS do
		local n = ptext(news, 11, "gold", "LEFT", NUM)
		n:SetText(i)
		local t = ptext(news, 11, "ink")
		t:SetWordWrap(true)
		t:SetWidth(inner - 14)
		news.todos[i] = { n = n, text = t }
	end

	news.note = ptext(news, 10, "muted", "LEFT", NUM)
	news.note:SetPoint("BOTTOMLEFT", 16, 16)
	news.note:SetText("/gnomes news shows this again.")
	news.ok = pageButton(news, "NOTED", "accent")
	news.ok:SetPoint("BOTTOMRIGHT", -14, 12)
	news.ok:SetScript("OnClick", function()
		news:Hide()
	end)
	for _, fn in ipairs(themers) do -- paint the new parts in the current theme
		fn()
	end
end

-- Shows a bulletin from ns.News.Build; the role names the to-do list.
function UI.ShowNews(b, role)
	if not b then
		SG.print("Nothing new from R&D in this version.")
		return
	end
	if not news then
		buildNews()
	end
	if toast then
		toast:Hide() -- the card is what it pointed to
	end
	local v = b.from ~= b.version and ("Versions %s to %s"):format(b.from, b.version) or ("Version " .. b.version)
	news.sub:SetText(v .. "  ·  from R&D")
	local y = -68
	local function place(fs, x)
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", x, y)
		fs:Show()
	end
	news.newCap:Hide()
	if #b.new > 0 then
		place(news.newCap, 16)
		y = y - 14
	end
	for i, row in ipairs(news.lines) do
		local s = b.new[i]
		row.mark:SetShown(s ~= nil)
		row.text:SetShown(s ~= nil)
		if s then
			row.text:SetText(s)
			place(row.text, 28)
			row.mark:ClearAllPoints()
			row.mark:SetPoint("TOPLEFT", 17, y - 4)
			y = y - math.ceil(row.text:GetStringHeight()) - 5
		end
	end
	news.todoCap:Hide()
	if #b.todo > 0 then
		y = y - 8
		news.todoCap:SetText(b.mine > 0 and TODO_CAPS[role] or "YOUR PART")
		place(news.todoCap, 16)
		y = y - 14
	end
	for i, row in ipairs(news.todos) do
		local s = b.todo[i]
		row.n:SetShown(s ~= nil)
		row.text:SetShown(s ~= nil)
		if s then
			row.text:SetText(s)
			place(row.n, 16)
			place(row.text, 30)
			y = y - math.ceil(row.text:GetStringHeight()) - 5
		end
	end
	news:SetHeight(44 - y)
	news:Show()
end

local function plural(n, word)
	return ("%d %s%s"):format(n, word, n == 1 and "" or "s")
end

-- "3 changes, 2 jobs for the CEO." / "3 changes, 1 thing to do." / "3 changes."
local function toastLine(b, role)
	local s = plural(#b.new, "change")
	if b.mine > 0 then
		s = s .. ", " .. plural(b.mine, "job") .. (role == "ceo" and " for the CEO" or " for officers")
	elseif #b.todo > 0 then
		s = s .. ", " .. plural(#b.todo, "thing") .. " to do"
	end
	return s .. "."
end

local function buildToast()
	toast = CreateFrame("Button", "SmokingGnomesNewsToast", UIParent, "BackdropTemplate")
	toast:SetSize(260, 46)
	toast:SetFrameStrata("DIALOG")
	toast:SetPoint("TOP", 0, -70)
	toast:SetClampedToScreen(true)
	toast:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
	toast:SetBackdropBorderColor(WOOD_EDGE[1], WOOD_EDGE[2], WOOD_EDGE[3], 1)
	themed(function()
		toast:SetBackdropColor(T.paper[1], T.paper[2], T.paper[3], 0.98)
	end)
	local trim = CreateFrame("Frame", nil, toast, "BackdropTemplate")
	trim:SetPoint("TOPLEFT", 3, -3)
	trim:SetPoint("BOTTOMRIGHT", -3, 3)
	trim:SetBackdrop({ edgeFile = WHITE, edgeSize = 1 })
	trim:SetBackdropBorderColor(TRIM[1], TRIM[2], TRIM[3], 0.55)
	local crest = makeCrest(toast, 28)
	crest:SetPoint("TOPLEFT", 10, -9)
	toast.title = ptext(toast, 12, "accent")
	toast.title:SetPoint("TOPLEFT", 46, -9)
	toast.line = ptext(toast, 10, "ink")
	toast.line:SetPoint("TOPLEFT", 46, -26)
	-- The button on the right (READ, JOIN, OPEN, START): does what clicking the toast does.
	toast.btn = pageButton(toast, "READ", "accent")
	toast.btn:SetPoint("RIGHT", -12, 0)
	toast.btn:SetScript("OnClick", function()
		toast:GetScript("OnClick")(toast, "LeftButton")
	end)
	toast.btn:Hide()
	toast:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	toast:SetScript("OnClick", function(self, button)
		local onClick = self.onClick
		self:Hide()
		if button ~= "RightButton" and onClick then -- right-click just puts it away
			onClick()
		end
	end)
	-- Fades in, and out at the end; the mouse over it keeps it up.
	toast:SetScript("OnUpdate", function(self, elapsed)
		if self.fadeIn then
			self.fadeIn = self.fadeIn + elapsed
			self:SetAlpha(math.min(1, self.fadeIn / 0.25))
			if self.fadeIn >= 0.25 then
				self.fadeIn = nil
			end
		elseif self.fadeOut then
			self.fadeOut = self.fadeOut + elapsed
			self:SetAlpha(math.max(0, 1 - self.fadeOut))
		end
	end)
	toast:SetScript("OnEnter", function(self)
		self.fadeOut = nil
		self:SetAlpha(1)
	end)
	toast:SetScript("OnHide", function(self)
		self.fadeIn, self.fadeOut, self.onClick = nil, nil, nil
		self:SetAlpha(1)
		local nextOne = self.queue and table.remove(self.queue, 1)
		if nextOne then -- the next one waits its turn
			C_Timer.After(1, function()
				UI.ShowBanner(unpack(nextOne))
			end)
		end
	end)
	for _, fn in ipairs(themers) do -- paint the new parts in the current theme
		fn()
	end
	toast:Hide() -- new frames start shown: hidden until there's something to say
end

-- A toast: the slim strip at the top of the screen (update notes, hunts, the quota, the
-- CEO's reminder). One at a time; another waits until this one is gone. role: the title's
-- colour ("accent" or "gold"). onClick runs on a left-click, or on the button (label).
function UI.ShowBanner(title, line, onClick, role, label)
	if not toast then
		buildToast()
	end
	if toast:IsShown() then
		toast.queue = toast.queue or {}
		toast.queue[#toast.queue + 1] = { title, line, onClick, role, label }
		return
	end
	toast.onClick = onClick
	toast.title:SetText(title)
	ink(toast.title, role or "accent")
	toast.line:SetText(line)
	local w = math.max(toast.title:GetStringWidth(), toast.line:GetStringWidth())
	local btnW = 0
	if onClick and label then
		toast.btn:SetLabel(label)
		toast.btn.role = role == "gold" and "gold" or "accent"
		toast.btn:Paint()
		toast.btn:Show()
		btnW = math.ceil(toast.btn:GetWidth()) + 12
	else
		toast.btn:Hide()
	end
	toast:SetWidth(math.max(220, math.ceil(w) + 46 + 16 + btnW))
	toast.gen = (toast.gen or 0) + 1
	local gen = toast.gen
	toast.fadeIn, toast.fadeOut = 0, nil
	toast:SetAlpha(0)
	toast:Show()
	local function done()
		if toast.gen ~= gen or not toast:IsShown() then
			return
		end
		if toast:IsMouseOver() then
			C_Timer.After(3, done)
			return
		end
		toast.fadeOut = 0
		C_Timer.After(1, function()
			if toast.gen == gen and toast.fadeOut then
				toast:Hide()
			elseif toast.gen == gen and toast:IsShown() then
				C_Timer.After(3, done) -- the mouse came back while it faded
			end
		end)
	end
	C_Timer.After(TOAST_SECS, done)
end

-- The toast for a bulletin from ns.News.Build; clicking it opens the card.
function UI.ShowNewsToast(b, role)
	UI.ShowBanner("NEW FROM R&D  ·  " .. b.version, toastLine(b, role), function()
		UI.ShowNews(b, role)
	end, nil, "READ")
end


-- Once after an update, shortly after logging in, the toast: after the weekly memo, before
-- the staff survey. Never in demo mode or in combat. A fresh install starts from the
-- welcome page instead, and a copy run from the source folder ("dev") only shows the card
-- on /gnomes news.
function UI.CheckNews(tries)
	local N = ns.News
	if SG.demo or not SG.db or SG.RELEASE == "dev" then
		return
	end
	if SG.fresh then
		N.MarkAll()
		return
	end
	tries = tries or 0
	local role = N.Role()
	if not role and tries < 8 then -- the guild roster isn't in yet: CEO, officer or staff?
		N.waiting = true
		C_Timer.After(15, function()
			UI.CheckNews(tries + 1)
		end)
		return
	end
	role = role or "staff"
	local b = N.Pending(role)
	if not b then
		N.waiting = nil
		return
	end
	local memo, survey = _G.SmokingGnomesMemo, _G.SmokingGnomesSurvey
	if InCombatLockdown() or (memo and memo:IsShown()) or (survey and survey:IsShown()) then
		N.waiting = true
		C_Timer.After(15, function()
			UI.CheckNews(tries)
		end)
		return
	end
	N.waiting = nil
	N.MarkSeen(role, b.version)
	UI.ShowNewsToast(b, role)
end

-- The CEO's reminder: once a day, shortly after logging in, while there's no contest this
-- week or no company quota has ever been set. A toast like the others; clicking it opens
-- the contest form. Waits for combat and the other popups.
function UI.CheckCEO(tries)
	if SG.demo or not SG.db or not SG.guildMaster or not SG.isCEO(SG.myName) then
		return
	end
	local s = SG.db.settings
	local today = math.floor(SG.now() / 86400)
	if s.ceoNudge == today then
		return
	end
	local weekStart = SG.now() + SG.secondsUntilReset() - 7 * 86400
	local contest = false
	for _, c in pairs(SG.db.contests or {}) do
		if SG.isCEO(c.by) and c.stop > c.start and c.stop > weekStart then
			contest = true -- one ran (or runs, or is coming up) this week
		end
	end
	local quotaEver = false
	for _, q in pairs(SG.db.quotas or {}) do
		if SG.isCEO(q.by) then
			quotaEver = true -- set once, it repeats (or he turned it off): nothing to remind
		end
	end
	if contest and quotaEver then
		return
	end
	tries = tries or 0
	local memo, survey, card = _G.SmokingGnomesMemo, _G.SmokingGnomesSurvey, news
	if InCombatLockdown() or (memo and memo:IsShown()) or (survey and survey:IsShown()) or (card and card:IsShown())
		or ns.News.waiting then
		if tries < 20 then
			C_Timer.After(15, function()
				UI.CheckCEO(tries + 1)
			end)
		end
		return
	end
	s.ceoNudge = today
	local line
	if not contest and not quotaEver then
		line = "No contest this week, no quota set."
	elseif not contest then
		line = "No contest this week yet."
	else
		line = "No company quota set."
	end
	UI.ShowBanner("CEO TO-DO", line, function()
		if not contest then
			UI.ShowView("contest", true)
			UI.ContestForm()
		else
			SG.print("/gnomes quota 50 50 sets a weekly company quota: 50 gnomes, a 50g bonus shared by everyone who chips in.")
		end
	end, "gold", contest and "HOW" or "START")
end

end

function UI.Toggle()
	if not frame then
		return
	end
	frame:SetShown(not frame:IsShown())
end

-- Open the window on the Commands, Settings or Payroll view (show = true), or go back
-- to the last tab.
function UI.ShowView(view, show)
	if not frame then
		return
	end
	if show then
		if mode ~= "help" and mode ~= "settings" and mode ~= "payroll" and mode ~= "welcome" then
			lastMode = mode
		end
		mode = view
	else
		mode = lastMode or "week"
	end
	if mode == "mine" or mode == "awards" then
		labView = mode
	elseif mode == "week" or mode == "all" or mode == "hiring" then
		boardPeriod = mode -- the Report tab comes back to it
	elseif mode == "pvp" or mode == "zones" or mode == "contest" then
		pvpView = mode -- and the PvP tab to this
	end
	frame:Show()
	UI.Refresh()
end

function UI.ShowHelp(show)
	UI.ShowView("help", show)
end

---------------------------------------------------------------------------
-- Popups: small, centred, fade out.
---------------------------------------------------------------------------

local toast

local function buildToast()
	toast = CreateFrame("Frame", nil, UIParent)
	toast:SetSize(400, 60)
	toast:SetPoint("TOP", 0, -90)
	toast:SetFrameStrata("DIALOG")
	toast:Hide()
	toast.main = text(toast, 20, TEXT, "CENTER")
	toast.main:SetPoint("TOP", 18, 0)
	toast.logo = makeCrest(toast, 36)
	toast.logo:SetPoint("RIGHT", toast.main, "LEFT", -10, -8)
	toast.sub = text(toast, 12, MUTED, "CENTER")
	toast.sub:SetPoint("TOP", toast.main, "BOTTOM", 0, -4)
	toast.note = text(toast, 11, MUTED, "CENTER")
	toast.note:SetPoint("TOP", toast.sub, "BOTTOM", 0, -3)
	toast.note:SetAlpha(0.75)

	local ag = toast:CreateAnimationGroup()
	local fadeIn = ag:CreateAnimation("Alpha")
	fadeIn:SetFromAlpha(0)
	fadeIn:SetToAlpha(1)
	fadeIn:SetDuration(0.2)
	fadeIn:SetOrder(1)
	local fadeOut = ag:CreateAnimation("Alpha")
	fadeOut:SetFromAlpha(1)
	fadeOut:SetToAlpha(0)
	fadeOut:SetStartDelay(3.5)
	fadeOut:SetDuration(0.6)
	fadeOut:SetOrder(2)
	ag:SetScript("OnFinished", function()
		toast:Hide()
	end)
	toast.anim = ag
end

-- A popup with a title, one detail line and an optional note. color: red, gold, green, white.
function UI.Notice(main, color, subText, note)
	if not SG.db.settings.toast then
		return
	end
	if not toast then
		buildToast()
	end
	toast.main:SetText(main)
	toast.main:SetTextColor(unpack(COLORS[color] or TEXT))
	toast.sub:SetText(subText or "")
	toast.note:SetText(note or "")
	-- Logo and text side by side, centred as one group. The logo sits left of the widest
	-- line, so a long detail line can't run underneath it.
	local LOGO_W, GAP = 36, 10
	local w = math.max(toast.main:GetStringWidth(), toast.sub:GetStringWidth(), toast.note:GetStringWidth())
	local shift = (LOGO_W + GAP) / 2
	toast.main:ClearAllPoints()
	toast.main:SetPoint("TOP", toast, "TOP", shift, 0)
	toast.logo:ClearAllPoints()
	toast.logo:SetPoint("RIGHT", toast, "TOP", shift - w / 2 - GAP, -26)
	toast.anim:Stop()
	toast:Show()
	toast.anim:Play()
end

function UI.Toast(e, info)
	local parts = { info.victim or "Unknown gnome" }
	if info.zone then
		parts[#parts + 1] = info.zone
	end
	local main, color, note
	if info.promoted then
		main, color = "Promoted: " .. info.promoted, "gold"
		local _, _, _, pay = SG.jobTitle(SG.myName, SG.honorCount(e))
		note = pay > 0 and ("Salary now %s a week. HR has been notified."):format(SG.money(pay))
			or ("%d honorable gnomes. HR has been notified."):format(SG.honorCount(e))
	elseif info.assist then
		main, color, note = "Gnome assist", "white", "Sample sent to the lab."
	else
		main, color = "Gnome smoked!", "green"
		if info.points then
			parts[#parts + 1] = "+" .. SG.points(info.points) .. " pts"
		end
		parts[#parts + 1] = e.week .. " this week"
		if info.honorable == false then
			note = "Grey gnome: no credit toward promotion."
		else
			-- Close to the next title: count down to it instead of the lab line.
			local _, nextTitle, need = SG.jobTitle(SG.myName, SG.honorCount(e))
			if nextTitle and need and need > 0 and need <= 5 then
				note = ("%d more to %s."):format(need, nextTitle)
			else
				note = LAB_NOTES[math.random(#LAB_NOTES)]
			end
		end
		note = info.contest or note -- a contest running: where this kill leaves me
	end
	UI.Notice(main, color, table.concat(parts, "  ·  ") .. (info.test and "  (test)" or ""), note)
end

---------------------------------------------------------------------------
-- Player tooltips: coworkers show their job title to everyone running the addon.
---------------------------------------------------------------------------

-- /gnomes tipdebug prints what the hook sees for the next few unit tooltips.
local tipDebug = 0
function UI.TipDebug()
	tipDebug = 5
	SG.print("Hover over 5 players (yourself included). I'll print what the tooltip hook sees.")
end
local function dbg(fmt, ...)
	if tipDebug > 0 then
		SG.print("tooltip: " .. fmt:format(...))
	end
end

-- Forever can hand addons a locked ("secret") tooltip data table, especially for
-- players. Reading a field of one errors, so check first (as Questie does).
local function publicTable(v)
	if type(v) ~= "table" or SG.secret(v) then
		return false
	end
	if type(issecrettable) == "function" then
		local ok, locked = pcall(issecrettable, v)
		if not ok or locked == true then
			return false
		end
	end
	return true
end

local function guidOfUnit(unit)
	local ok, g = pcall(UnitGUID, unit)
	return ok and SG.str(g) or nil
end

-- Find out which player a tooltip is about, trying in turn: the tooltip's data, the
-- unit under the mouse (also set when hovering a unit frame), and the tooltip's unit.
local function tooltipPlayer(tt, data)
	local guid, source
	if publicTable(data) then
		local ok, g = pcall(function() return data.guid end)
		guid = ok and SG.str(g) or nil
		source = guid and "data"
	end
	if not guid then
		guid = guidOfUnit("mouseover")
		source = guid and "mouseover"
	end
	local unit
	local okU, _, u = pcall(tt.GetUnit, tt)
	unit = okU and SG.str(u) or nil
	if not guid and unit then
		guid = guidOfUnit(unit)
		source = guid and "unit"
	end
	dbg("guid from %s", tostring(source))
	-- GetPlayerInfoByGUID gives the full name ("Legs Dogman"); UnitName gives the
	-- first name and, on Forever, the surname as its second value.
	local name
	if guid and guid:match("^Player%-") then
		local ok, _, _, _, _, _, n = pcall(GetPlayerInfoByGUID, guid)
		name = ok and SG.fullName(n) or nil
	end
	if not name and unit then
		local okP, isPlayer = pcall(UnitIsPlayer, unit)
		if okP and not SG.secret(isPlayer) and isPlayer == true then
			name = SG.unitFullName(unit)
		end
	end
	dbg("unit=%s guid=%s name=%s", tostring(unit), tostring(guid and guid:sub(1, 14)), tostring(name))
	if not name then
		return nil
	end
	return name, name, nil
end

local function onUnitTooltip(tt, data)
	if not SG.db or not SG.myName or not tt or not tt.AddLine then
		return
	end
	local full, vName, vRealm = tooltipPlayer(tt, data)
	if tipDebug > 0 then
		dbg("player=%s known=%s (hook: %s)", tostring(full), tostring(full and SG.db.players[full] ~= nil), tostring(SG.tooltipHook))
		tipDebug = tipDebug - 1
	end
	if not full then
		return
	end
	-- Victims: how often the company has smoked this player.
	local v = ns.Ledger.Victim(vName, vRealm)
	if v and v.n > 0 then
		tt:AddLine(("Smoked by the company: %d×"):format(v.n), ACCENT[1], ACCENT[2], ACCENT[3])
		local label = ns.Ledger.Label(v.n)
		local top, topN = ns.Ledger.TopKiller(v)
		local detail = {}
		if label then
			detail[#detail + 1] = label
		end
		if top and topN > 1 then
			detail[#detail + 1] = ("mostly %s (%d)"):format(SG.shortName(top), topN)
		elseif v.lastBy then
			detail[#detail + 1] = ("last by %s, %s"):format(SG.shortName(v.lastBy), SG.ago(v.last))
		end
		if #detail > 0 then
			tt:AddLine(table.concat(detail, "  ·  "), MUTED[1], MUTED[2], MUTED[3])
		end
	end
	-- Every guild member gets the line, addon or not: their title from their numbers if
	-- we have them, else Unpaid Intern (or CEO for the guild master).
	local e = SG.db.players[full]
	local member = e ~= nil or SG.rosterRank(full) ~= nil
	if member then
		tt:AddLine(SG.jobTitle(full, SG.honorCount(e)) .. " at Smoking Gnomes Inc.", ACCENT[1], ACCENT[2], ACCENT[3])
		local awards = ns.Awards.TooltipLine(e)
		if awards then
			tt:AddLine(awards, GOLD[1], GOLD[2], GOLD[3])
		end
		if full == SG.recentWinner() then
			tt:AddLine(STAR .. " Employee of the Week", GOLD[1], GOLD[2], GOLD[3])
		end
		local medalist, month = ns.Hall.Medal()
		if full == medalist then
			tt:AddLine(("|T%s:12|t Employee of %s"):format(ns.Hall.MEDAL, month), GOLD[1], GOLD[2], GOLD[3])
		end
	end
	-- Players reported as corporate spies.
	for _, row in ipairs(ns.Bounty.List()) do
		if row.state == "open" then
			if SG.sameName(row.b.target, full) then
				tt:AddLine(ICON_OPEN .. " Corporate spy  ·  " .. SG.rewardText(row.b.reward), RED[1], RED[2], RED[3])
				break
			end
		end
	end
	pcall(tt.Show, tt) -- resize to fit the added lines
end

local function hookTooltips()
	local hooked = false
	if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
		hooked = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, function(tt, data)
			local ok, err = pcall(onUnitTooltip, tt, data)
			if not ok then
				dbg("error: %s", tostring(err))
			end
		end)
	end
	if not hooked and GameTooltip:HasScript("OnTooltipSetUnit") then
		GameTooltip:HookScript("OnTooltipSetUnit", function(tt)
			pcall(onUnitTooltip, tt)
		end)
	end
	SG.tooltipHook = hooked and "TooltipDataProcessor" or "OnTooltipSetUnit"
end

---------------------------------------------------------------------------
-- Init and AddOn compartment
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Minimap button: left-click opens the window, right-click the command list,
-- drag to move it around the minimap edge.
---------------------------------------------------------------------------

local minimapButton

local function placeMinimapButton()
	local s = SG.db.settings.minimap
	local angle = math.rad(s.angle or 200)
	local radius = (Minimap:GetWidth() / 2) + 5
	minimapButton:ClearAllPoints()
	minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function buildMinimapButton()
	local s = SG.db.settings
	s.minimap = s.minimap or { angle = 200 }
	local b = CreateFrame("Button", "SmokingGnomesMinimapButton", Minimap)
	b:SetSize(31, 31)
	b:SetFrameStrata("MEDIUM")
	b:SetFrameLevel(8)
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	b:RegisterForDrag("LeftButton")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

	-- The standard gold minimap ring, exactly as LibDBIcon draws it, so the button matches
	-- every other addon's. Media\minimap is the logo's white disc and gnome without the
	-- logo's own bronze rim (that showed as a second ring inside this one).
	-- Forever draws the modern ring art: measured against the other addons' buttons in
	-- the same bar, the older "Classic" sizes (53 px ring, icon at 7,-6) came out bigger
	-- and 1-2 px off. These are the sizes the other buttons use, on every client.
	local bg = b:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetSize(24, 24)
	bg:SetPoint("CENTER", 0, 1)
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture("Interface\\AddOns\\SmokingGnomes\\Media\\minimap")
	icon:SetSize(18, 18)
	icon:SetPoint("CENTER", 0, 1)
	local border = b:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(50, 50)
	border:SetPoint("TOPLEFT")

	b:SetScript("OnClick", function(_, button)
		if button == "LeftButton" and IsShiftKeyDown() then
			ns.Gank.Toggle()
		elseif button == "RightButton" then
			UI.ShowHelp(true)
		else
			UI.Toggle()
		end
	end)
	b:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local cx, cy = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			cx, cy = cx / scale, cy / scale
			SG.db.settings.minimap.angle = math.deg(math.atan2(cy - my, cx - mx))
			placeMinimapButton()
		end)
	end)
	b:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	b:SetScript("OnEnter", function(self)
		SmokingGnomes_OnAddonCompartmentEnter(nil, self)
		GameTooltip:AddLine(("Gank mode: %s"):format(SG.db.settings.gank and "on" or "off"), ACCENT[1], ACCENT[2], ACCENT[3])
		GameTooltip:AddLine("Shift-click: gank mode. Right-click: commands. Drag to move.", MUTED[1], MUTED[2], MUTED[3])
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", GameTooltip_Hide)

	minimapButton = b
	placeMinimapButton()
	b:SetShown(not s.minimap.hide)
end

function UI.SetMinimap(show)
	local s = SG.db.settings.minimap
	s.hide = not show
	minimapButton:SetShown(show)
end

function UI.ToggleMinimap()
	local s = SG.db.settings.minimap
	UI.SetMinimap(s.hide == true)
	SG.print(s.hide and "Minimap button hidden. /gnomes minimap brings it back." or "Minimap button shown.")
end

function UI.Init()
	C_Timer.After(25, UI.CheckMemo) -- after the first sync
	C_Timer.After(40, function() -- after an update: what changed, what to do
		UI.CheckNews()
	end)
	C_Timer.After(50, UI.CheckSurvey) -- the staff survey, once the guild's votes are in (not on top of the memo)
	C_Timer.After(70, function() -- the CEO's daily reminder: a contest this week, a quota
		UI.CheckCEO()
	end)
	C_Timer.After(120, UI.CheckMemo) -- once more, for last week's numbers that came in late
	local s = SG.db.settings
	-- A bit bigger by default: 105% (once; a bigger size someone chose stays). 115% from
	-- an earlier test build was too big, so that one steps down.
	if not s.sizeV3 then
		if s.sizeV2 and s.scale == 1.15 then
			s.scale = 1.05
		else
			s.scale = math.max(s.scale or 1, 1.05)
		end
		s.sizeV3 = true
	end
	if not s.welcomed then
		mode = "welcome" -- the first time the window opens
	end
	if not frame then
		build()
		hookTooltips()
		buildMinimapButton()
		UI.ApplyTheme()
	end
end

function SmokingGnomes_OnAddonCompartmentClick()
	UI.Toggle()
end

function SmokingGnomes_OnAddonCompartmentEnter(_, button)
	local e = SG.me()
	GameTooltip:SetOwner(button or UIParent, "ANCHOR_LEFT")
	GameTooltip:AddLine("Smoking Gnomes Inc.", 1, 1, 1)
	GameTooltip:AddLine(("%s  ·  %d this week (%s pts)"):format(SG.jobTitle(SG.myName, SG.honorCount(e)), e.week, SG.points(e.wp)), ACCENT[1], ACCENT[2], ACCENT[3])
	local open = ns.Bounty.OpenCount()
	if open > 0 then
		GameTooltip:AddLine(open == 1 and "1 corporate spy at large" or (open .. " corporate spies at large"), RED[1], RED[2], RED[3])
	end
	if SG.latestRelease and SG.newer(SG.latestRelease, SG.RELEASE) then
		GameTooltip:AddLine(("Update available: %s"):format(SG.latestRelease), GOLD[1], GOLD[2], GOLD[3])
	end
	GameTooltip:AddLine("Click to open the Production Report", MUTED[1], MUTED[2], MUTED[3])
	GameTooltip:Show()
end

function SmokingGnomes_OnAddonCompartmentLeave()
	GameTooltip:Hide()
end
