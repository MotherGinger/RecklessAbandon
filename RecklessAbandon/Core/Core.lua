local RecklessAbandon = select(2, ...)
RecklessAbandon[2] = RecklessAbandon[1].Libs.ACL:GetLocale("RecklessAbandon", RecklessAbandon[1]:GetLocale()) -- Locale doesn't exist yet, make it exist.
local E, L, V, P, G = unpack(RecklessAbandon)                                                                 --Import: Engine, Locales, PrivateDB, ProfileDB, GlobalDB

-- Globals
LOG_LEVEL_SYSTEM = 0
LOG_LEVEL_ERROR = 1
LOG_LEVEL_WARN = 2
LOG_LEVEL_INFO = 3
LOG_LEVEL_VERBOSE = 4
LOG_LEVEL_DEBUG = 5

-- * Where a quest exclusion came from
MANUAL = 0
AUTOMATIC = 1
QUESTIE_PROTECTION = 2 -- * Item Quest Protection (Integrations/Questie.lua)

--Lua functions
local tonumber, pairs, ipairs = tonumber, pairs, ipairs
local strjoin, twipe = strjoin, wipe
local format = format
local type, print = type, print

--WoW API / Variables
local CreateFrame = CreateFrame
local UnitGUID = UnitGUID

--Constants
---@return nil
E.noop = function()
end

E.title = format("|cFF80528C%s|r", "Reckless Abandon")
E.version = E.Shim:GetAddOnMetadata("RecklessAbandon", "Version")
E.author = E.Shim:GetAddOnMetadata("RecklessAbandon", "Author")
E.github = "https://github.com/MotherGinger/RecklessAbandon/issues"
E.myfaction, E.myLocalizedFaction = UnitFactionGroup("player")
E.mylevel = UnitLevel("player")
E.myLocalizedClass, E.myclass, E.myClassID = UnitClass("player")
E.myLocalizedRace, E.myrace = UnitRace("player")
E.myname = UnitName("player")
E.myrealm = GetRealmName()
E.mynameRealm = format("%s - %s", E.myname, E.myrealm) -- contains spaces/dashes in realm (for profile keys)
E.screenwidth, E.screenheight = GetPhysicalScreenSize()
E.resolution = format("%dx%d", E.screenwidth, E.screenheight)
-- * Selectable messaging rates. System messages (abandon notices, command replies) and errors always show.
E.logLevels = {
	[LOG_LEVEL_WARN] = L["Only show problems"],
	[LOG_LEVEL_INFO] = L["Only show important messages (default)"],
	[LOG_LEVEL_VERBOSE] = L["Show all messages"]
}

local MyScanningTooltip = CreateFrame("GameTooltip", "MyScanningTooltip", UIParent, "GameTooltipTemplate")
local QuestTitleFromID =
	setmetatable(
		{},
		{
			__index = function(t, id)
				MyScanningTooltip:SetOwner(UIParent, "ANCHOR_NONE")
				MyScanningTooltip:SetHyperlink("quest:" .. id)
				local title = MyScanningTooltipTextLeft1:GetText()
				MyScanningTooltip:Hide()
				if title and title ~= RETRIEVING_DATA then
					t[id] = title
					return title
				end
			end
		}
	)

StaticPopupDialogs["RECKLESS_ABANDON_GROUP_CONFIRMATION"] = {
	text = table.concat(
		{
			L["Are you sure you want to abandon all quests in |cFFF2E699%s|r?"],
			L["|cFFFF6B6BThis cannot be undone.|r"]
		},
		"\n\n"
	),
	button1 = L["Yes"],
	button2 = L["No"],
	OnAccept = function(_, quests)
		E:AbandonZoneQuests(quests)
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3
}

StaticPopupDialogs["RECKLESS_ABANDON_CONFIRMATION"] = {
	text = table.concat(
		{
			L["Are you sure you want to abandon |cFFF2E699%s|r?"],
			L["|cFFFF6B6BThis cannot be undone.|r"]
		},
		"\n\n"
	),
	button1 = L["Yes"],
	button2 = L["No"],
	OnAccept = function(_, data)
		E:AbandonQuest(data.questId, true)
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3
}

StaticPopupDialogs["RECKLESS_ABANDON_ALL_CONFIRMATION"] = {
	text = table.concat(
		{ L["Are you sure you want to abandon all of the quests in your quest log?"], L["|cFFFF6B6BThis cannot be undone.|r"] },
		"\n\n"
	),
	button1 = L["Yes"],
	button2 = L["No"],
	OnAccept = function()
		E:AbandonAllQuests()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3
}

StaticPopupDialogs["RECKLESS_QUALIFIER_ABANDON_CONFIRMATION"] = {
	text = table.concat(
		{
			L["Are you sure you want to abandon the following %s quests?"],
			"|cFFF2E699%s|r",
			L["|cFFFF6B6BThis cannot be undone.|r"]
		},
		"\n\n"
	),
	button1 = L["Yes"],
	button2 = L["No"],
	OnAccept = function(_, data)
		E:AbandonQuests(data.questIds)
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3
}

function onButtonEnter(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	GameTooltip:SetText(self.tooltip)
	GameTooltip.NineSlice:SetBorderColor(255, 255, 255)
	GameTooltip:Show()
end

function onButtonLeave()
	GameTooltip:Hide()
end

function onAbandonButtonClick(self, button)
	if button == "LeftButton" then
		if E.db.general.confirmIndividual then
			local dialog = StaticPopup_Show("RECKLESS_ABANDON_CONFIRMATION", self.title)
			if dialog then
				dialog.data = {
					questId = self.questId
				}
			end
		else
			E:AbandonQuest(self.questId, true)
		end
	elseif button == "RightButton" then
		local texture = self:GetNormalTexture()
		local excluded = E:IsExcluded(self.questId)

		if excluded then
			E:IncludeQuest(self.questId)
			texture:SetVertexColor(1, 1, 1, 1)
			self.tooltip = format(
				E.abandonTooltipFormat,
				self.title,
				L["Left Click: Abandon quest"],
				L["Right Click: Exclude quest from group abandons"]
			)
		else
			E:ExcludeQuest(self.questId, MANUAL)
			texture:SetVertexColor(0.5, 0.5, 1, 0.7)
			self.tooltip = format(
				E.abandonTooltipFormat,
				self.title,
				L["Left Click: Abandon quest"],
				L["Right Click: Include quest in group abandons"]
			)
		end

		self:SetNormalTexture(texture)
	end
end

function onGroupAbandonButtonClick(self, button)
	if button == "LeftButton" then
		if E.db.general.confirmGroup then
			local dialog = StaticPopup_Show("RECKLESS_ABANDON_GROUP_CONFIRMATION", self.title)
			if dialog then
				dialog.data = self.key
			end
		else
			E:AbandonZoneQuests(self.key)
		end
	end
end

function onButtonUpdate(self)
	local buffer = 10
	local bottom = self:GetBottom()
	local top = self:GetTop()
	local ScrollFrame = E.hasQuestMapFrame and QuestScrollFrame or QuestLogListScrollFrame

	if bottom ~= nil and top ~= nil then
		if bottom > ScrollFrame:GetBottom() - buffer and top < ScrollFrame:GetTop() + buffer then
			self:Show()
		else
			self:Hide()
		end
	end
end

function E:Print(logLevel, ...)
	if (logLevel <= E.db.general.logLevel) then
		print(strjoin("", E.title, ": ", ...))
	end
end

function E:Verbose(...)
	E:Print(LOG_LEVEL_VERBOSE, ...)
end

function E:Info(...)
	E:Print(LOG_LEVEL_INFO, ...)
end

function E:Warn(...)
	E:Print(LOG_LEVEL_WARN, ...)
end

function E:System(...)
	E:Print(LOG_LEVEL_SYSTEM, ...)
end

function E:Debug(...)
	if E.db.debugging ~= nil and E.db.debugging.debugLogging then
		print(strjoin("", format(L["|cffffcc00%s Debug:|r"], E.title), " ", ...))
	end
end

function E:UpdatePlayerLevel(level)
	E:Debug(format(L["%s leveled up (%d -> %d)!"], E.myname, E.mylevel, level))
	E.mylevel = level

	-- * Quest colors depend on the player's level, so color rules may now match
	E:OnQuestLogChanged()
end

function E:GetQuestColor(level)
	local levelDiff = level - E.mylevel
	local QuestRange = E.Shim:UnitQuestTrivialLevelRange("player")

	if levelDiff >= 5 then
		return L["red"]
	elseif levelDiff >= 3 then
		return L["orange"]
	elseif levelDiff >= -2 then
		return L["yellow"]
	elseif -levelDiff <= QuestRange then
		return L["green"]
	else
		return L["gray"]
	end
end

function E:GetAvailableQualifiers()
	local qualifiers = {
		[L["green"]] = L["Matches all green quests."],
		[L["yellow"]] = L["Matches all yellow quests."],
		[L["orange"]] = L["Matches all orange quests."],
		[L["red"]] = L["Matches all red quests."],
		[L["gray"]] = L["Matches all gray quests."]
	}

	local selections = {
		["green"] = L["Green"],
		["yellow"] = L["Yellow"],
		["orange"] = L["Orange"],
		["red"] = L["Red"],
		["gray"] = L["Gray"]
	}

	if not E.isClassic then
		qualifiers[strlower(DAILY)] = L["Matches all daily quests."]
		selections["daily"] = DAILY
	end

	if E.isRetail then
		qualifiers[strlower(WEEKLY)] = L["Matches all weekly quests."]
		selections["weekly"] = WEEKLY
	else
		qualifiers[strlower(FAILED)] = L["Matches all failed quests."]
		qualifiers[strlower(LFG_TYPE_DUNGEON)] = L["Matches all dungeon quests."]
		qualifiers[strlower(RAID)] = L["Matches all raid quests."]
		qualifiers[strlower(GROUP)] = L["Matches all group quests."]
		qualifiers[strlower(ELITE)] = L["Matches all elite quests."]
		qualifiers[strlower(PLAYER_DIFFICULTY2)] = L["Matches all heroic quests."]
		qualifiers[strlower(PVP)] = L["Matches all pvp quests."]

		selections["failed"] = FAILED
		selections["dungeon"] = LFG_TYPE_DUNGEON
		selections["raid"] = RAID
		selections["group"] = GROUP
		selections["elite"] = ELITE
		selections["heroic"] = PLAYER_DIFFICULTY2
		selections["pvp"] = PVP
	end

	if E.Questie:IsEnabled() then
		qualifiers[L["obsolete"]] = L["Matches quests you can no longer turn in, such as breadcrumbs to quests you've already done."]
		selections["obsolete"] = L["Obsolete"]
	end

	return qualifiers, selections
end

function E:AbandonAllQuests()
	-- * Collect the ids first: abandoning changes the quest log, so walking it by index while abandoning can skip entries
	local questIds = {}
	for i = 1, E.Shim:GetNumQuestLogEntries() do
		local info = E.Shim:GetInfo(i)

		if info and not info.isHeader and not info.isHidden then
			tinsert(questIds, info.questID)
		end
	end

	E:AbandonQuests(questIds)
end

function E:AbandonZoneQuests(key)
	-- * Rebuild first so we act on the quest log as it is now, not as it was at the last update
	E:GenerateQuestTable()

	-- * Classic only knows a zone once its header has been expanded
	local group = E.questGroupsByName[key] or { quests = {} }
	local questIds = {}
	for questId, _ in pairs(group.quests) do
		tinsert(questIds, questId)
	end

	E:AbandonQuests(questIds)

	if E:IsEmpty(group.quests) then
		E.questGroupsByName[key] = nil
	end
end

-- * Bulk abandons are spaced out and then checked. When many abandons are sent in a single frame,
-- * the server can drop the tail of the list, so instead of assuming every call worked we wait,
-- * look at the quest log, and retry whatever is still there with a wider gap.
local ABANDON_GAP = 0.05    -- seconds between abandons in the first round (multiplied by the round number)
local ABANDON_ROUNDS = 4    -- rounds before reporting a quest as failed
local ABANDON_SETTLE = 0.75 -- seconds to wait after the last abandon before checking the quest log

-- * Quests queued or being abandoned. Stops automation from queueing the same quest again while a sweep is running.
E.pendingAbandons = {}

-- * Quests that could not be abandoned after every retry. Automation leaves these alone for the rest of the session.
E.failedAbandons = {}

function E:IsOnQuest(questId)
	if C_QuestLog and C_QuestLog.IsOnQuest then
		return C_QuestLog.IsOnQuest(questId) == true
	end

	return E.Shim:GetLogIndexForQuestID(questId) ~= nil
end

function E:RunAbandonSweep(batch, round)
	local gap = ABANDON_GAP * round

	for i, entry in ipairs(batch) do
		E:ScheduleTimer(function()
			-- * Checked when the abandon fires, not when it was scheduled: the quest may have been turned in meanwhile
			if E:IsOnQuest(entry.questId) then
				E.Shim:SetSelectedQuest(entry.questId)
				E.Shim:SetAbandonQuest()
				E.Shim:AbandonQuest()
			end
		end, (i - 1) * gap)
	end

	E:ScheduleTimer(function()
		local remaining = {}

		for _, entry in ipairs(batch) do
			if E:IsOnQuest(entry.questId) then
				tinsert(remaining, entry)
			else
				E.pendingAbandons[entry.questId] = nil
				E:System(format(L["|cFFFFFF00Abandoned quest %s|r"], entry.link))

				if E.private.exclusions.autoPrune and E:IsExcluded(entry.questId) then
					E:PruneQuestExclusion(entry.questId)
				end
			end
		end

		if #remaining > 0 and round < ABANDON_ROUNDS then
			E:Debug(format("Retrying %d abandon(s), round %d", #remaining, round + 1))
			E:RunAbandonSweep(remaining, round + 1)
			return
		end

		for _, entry in ipairs(remaining) do
			E.pendingAbandons[entry.questId] = nil
			E.failedAbandons[entry.questId] = true
			E:Warn(format(L["|cFFFFFF00Failed to abandon %s|r"], entry.link))
		end
	end, (#batch - 1) * gap + ABANDON_SETTLE)
end

-- * Queues quests for abandoning. Returns how many were queued.
function E:AbandonQuests(questIds, exclusionBypass)
	local batch = {}

	for _, questId in ipairs(questIds) do
		if E.pendingAbandons[questId] then
			-- * Already queued
		elseif not E:IsOnQuest(questId) then
			-- * Already gone: turned in, or abandoned, since it was offered (a popup, or a zone's last known quests)
		elseif not exclusionBypass and E.private.exclusions.excludedQuests[questId] then
			E:Verbose(format(L["Skipping %s since it is excluded from group abandons"], E.Shim:GetQuestLink(questId)))
		elseif not E.Shim:CanAbandonQuest(questId) then
			E:Warn(format(L["|cFFFFFF00You can't abandon %s|r"], E.Shim:GetQuestLink(questId)))
		else
			E.pendingAbandons[questId] = true
			-- * Build the link now: once the quest leaves the log it can no longer be looked up
			tinsert(batch, { questId = questId, link = E.Shim:GetQuestLink(questId) or tostring(questId) })
		end
	end

	if #batch > 0 then
		E:RunAbandonSweep(batch, 1)
	end

	return #batch
end

-- * Returns true if the quest was queued for abandoning
function E:AbandonQuest(questId, exclusionBypass)
	return E:AbandonQuests({ questId }, exclusionBypass) > 0
end

function E:ExcludeQuest(questId, source)
	E:Verbose(format(L["Excluding quest %s from group abandons"], E.Shim:GetQuestLink(questId)))
	E.private.exclusions.excludedQuests[tonumber(questId)] = {
		["title"] = QuestTitleFromID[questId],
		["source"] = source or MANUAL
	}

	E:RefreshGUI()
end

function E:IncludeQuest(questId)
	E:Verbose(format(L["Including quest %s in group abandons"], E.Shim:GetQuestLink(questId)))
	E.private.exclusions.excludedQuests[tonumber(questId)] = nil

	E:RefreshGUI()
end

function E:IsExcluded(questId)
	return E.private.exclusions.excludedQuests[tonumber(questId)] ~= nil
end

function E:CanQuestGroupAbandon(quests)
	for questId, _ in pairs(quests) do
		if E.Shim:CanAbandonQuest(questId) then
			return true
		end
	end

	return false
end

function E:PruneQuestExclusionsFromAutomation()
	if E.private.exclusions.autoPrune then
		local count = 0
		for questId, meta in pairs(E.private.exclusions.excludedQuests) do
			local orphaned = E.Shim:GetLogIndexForQuestID(questId) == nil
			local source = meta.source
			if orphaned and (source == AUTOMATIC or source == QUESTIE_PROTECTION) then
				count = count + 1
				E:PruneQuestExclusion(questId)
			end
		end

		E:Debug(format(L["Pruned %s automation |4orphan:orphans;!"], count))
	end
end

function E:PruneQuestExclusion(questId)
	local title = E.private.exclusions.excludedQuests[tonumber(questId)]["title"]
	E:Verbose(format(L["Pruning '%s' from the exclusion list"], title))
	E.private.exclusions.excludedQuests[tonumber(questId)] = nil

	E:RefreshGUI()
end

function E:ClearQuestExclusions()
	for questId, _ in pairs(E.private.exclusions.excludedQuests) do
		local orphaned = E.Shim:GetLogIndexForQuestID(questId) == nil
		if orphaned then
			E:PruneQuestExclusion(questId)
		else
			E:IncludeQuest(questId)
		end
	end
end

function E:PruneQuestExclusions()
	local count = 0
	for questId, _ in pairs(E.private.exclusions.excludedQuests) do
		local orphaned = E.Shim:GetLogIndexForQuestID(questId) == nil
		if orphaned then
			count = count + 1
			E:PruneQuestExclusion(questId)
		end
	end

	E:Info(format(L["Pruned %s |4orphan:orphans;!"], count))
end

-- Pre-parse the exclusion CSV into a lookup table for O(1) access
function E:UpdateParsedExclusions()
	local ids = self.private.automationOptions.autoAbandonQuests.ids
	self.parsedExclusions = {}

	if ids and ids ~= "" then
		for questId in string.gmatch(ids, "([^,]+)") do
			local numId = tonumber(questId)
			if numId then
				self.parsedExclusions[numId] = true
			end
		end
	end
end

-- Cache color map to avoid repeated localization lookups
function E:InitializeColorMap()
	self.COLOR_MAP = {
		gray = strlower(L["gray"]),
		green = strlower(L["green"]),
		yellow = strlower(L["yellow"]),
		orange = strlower(L["orange"]),
		red = strlower(L["red"])
	}
end

-- Cache tag constants to avoid repeated strlower() calls
function E:InitializeTagCache()
	if not E.isRetail then
		self.TAG_CACHE = {
			dungeon = strlower(LFG_TYPE_DUNGEON or "Dungeon"),
			heroic = strlower(PLAYER_DIFFICULTY2 or "Heroic"),
			raid = strlower(RAID or "Raid"),
			elite = strlower(ELITE or "Elite"),
			group = strlower(GROUP or "Group"),
			pvp = strlower(PVP or "PvP")
		}
	end
end

function E:AutoAbandonQuests()
	-- * This will abandon all quests of types that have been elected for automatic abandons
	-- * Now optimized with pre-parsed exclusions and cached lookups

	local eligibleIds = {}

	for i = 1, E.Shim:GetNumQuestLogEntries() do
		local info = E.Shim:GetInfo(i)
		if not info then
			E:Debug(format("Failed to get quest info for index %d in AutoAbandonQuests", i))
		elseif not info.isHeader and info.questID
			and not E.pendingAbandons[info.questID]
			and not E.failedAbandons[info.questID]
			-- * Skip quests AbandonQuests would reject, so frequent automation runs don't repeat its messages
			and not E:IsExcluded(info.questID)
			and E.Shim:CanAbandonQuest(info.questID) then
			local questId = info.questID
			local level = info.level
			local isDaily = info.frequency == 1
			local isWeekly = info.frequency == 2

			local color = strlower(E:GetQuestColor(level))
			local lowerTag = info.questTag and strlower(info.questTag) or nil

			local autoAbandonQuests = E.private.automationOptions.autoAbandonQuests
			local eligible = false

			-- Check quest ID match using pre-parsed lookup table (O(1) instead of O(n))
			if self.parsedExclusions and self.parsedExclusions[questId] then
				eligible = true
			end

			-- Check color using cached color map
			if not eligible and self.COLOR_MAP then
				if (autoAbandonQuests.questType.gray and self.COLOR_MAP.gray == color) or
				   (autoAbandonQuests.questType.green and self.COLOR_MAP.green == color) or
				   (autoAbandonQuests.questType.yellow and self.COLOR_MAP.yellow == color) or
				   (autoAbandonQuests.questType.orange and self.COLOR_MAP.orange == color) or
				   (autoAbandonQuests.questType.red and self.COLOR_MAP.red == color) then
					eligible = true
				end
			end

			-- Check frequency-based types
			if not eligible and not E.isClassic and autoAbandonQuests.questType.daily and isDaily then
				eligible = true
			end

			if not eligible and E.isRetail and autoAbandonQuests.questType.weekly and isWeekly then
				eligible = true
			end

			-- Check tag-based types using cached tag constants
			if not eligible and not E.isRetail and lowerTag and self.TAG_CACHE then
				if (autoAbandonQuests.questType.dungeon and self.TAG_CACHE.dungeon == lowerTag) or
				   (autoAbandonQuests.questType.heroic and self.TAG_CACHE.heroic == lowerTag) or
				   (autoAbandonQuests.questType.raid and self.TAG_CACHE.raid == lowerTag) or
				   (autoAbandonQuests.questType.elite and self.TAG_CACHE.elite == lowerTag) or
				   (autoAbandonQuests.questType.group and self.TAG_CACHE.group == lowerTag) or
				   (autoAbandonQuests.questType.pvp and self.TAG_CACHE.pvp == lowerTag) then
					eligible = true
				end
			end

			-- Check failed quests (non-Retail only)
			if not eligible and not E.isRetail and autoAbandonQuests.questType.failed and info.isComplete == -1 then
				eligible = true
			end

			-- Check quests that can no longer be turned in (Questie integration)
			if not eligible and autoAbandonQuests.questType.obsolete and E.Questie:IsEnabled() and E.Questie:IsObsolete(questId) then
				eligible = true
			end

			if eligible then
				tinsert(eligibleIds, questId)
			end
		end
	end

	-- * Collected first, then abandoned together so the abandons are spaced out and checked
	local count = E:AbandonQuests(eligibleIds)

	if count > 0 then
		-- * Each quest already gets its own "Abandoned quest" notice, so the summary is detail only
		E:Verbose(format(L["Automatically abandoned %s |4quest:quests;!"], count))
	end
end

function E:AutoExcludeQuests()
	for i = 1, E.Shim:GetNumQuestLogEntries() do
		local info = E.Shim:GetInfo(i)
		if not info then
			E:Debug(format("Failed to get quest info for index %d in AutoExcludeQuests", i))
		else
			local questId = info.questID
			local isComplete = E.Shim:IsComplete(questId)

			if not info.isHeader then
				local exclusion = E.private.exclusions.excludedQuests[questId]

				if E.db.general.individualQuests.completeProtection and isComplete and not exclusion then
					E:ExcludeQuest(questId, AUTOMATIC)
				elseif E.Questie:ShouldProtect(questId) then
					if not exclusion then
						E:ExcludeQuest(questId, QUESTIE_PROTECTION)
					end
				elseif exclusion and exclusion.source == QUESTIE_PROTECTION then
					-- * Item Quest Protection or the Questie integration was turned off
					E:IncludeQuest(questId)
				end
			end
		end
	end
end

-- Consolidated event handler for UNIT_QUEST_LOG_CHANGED
function E:OnQuestLogChanged()
	E:EnsurePrivateDefaults()

	-- Auto-abandon if enabled
	if self.private.automationOptions.autoAbandonQuests then
		local hasAnyEnabled = false
		for _, enabled in pairs(self.private.automationOptions.autoAbandonQuests.questType) do
			if enabled then
				hasAnyEnabled = true
				break
			end
		end
		if hasAnyEnabled or (self.private.automationOptions.autoAbandonQuests.ids and self.private.automationOptions.autoAbandonQuests.ids ~= "") then
			self:AutoAbandonQuests()
		end
	end

	-- Auto-exclude (has its own internal check for completeProtection)
	self:AutoExcludeQuests()

	-- Prune exclusions every 5 seconds instead of every event
	local currentTime = GetTime()
	if (currentTime - self.lastPruneTime) > 5 then
		self:PruneQuestExclusionsFromAutomation()
		self.lastPruneTime = currentTime
	end

	-- Always refresh GUI
	self:RefreshGUI()
end

function E:PrintWelcomeMessage()
	if E.db.general.loginMessage then
		E:System(format(L["You are running |cFFB5FFEBv%s|r. Type |cff888888/rab|r to configure settings."], E.version))
	end

	if strfind(E.version, "alpha") or strfind(E.version, "beta") then
		E:System(
			format(
				L[
				"You are currently running a pre-release version of %s. Please report any issues on github (|cFFB5FFEB%s|r) so they can be addressed quickly. Thank you for your interest in testing new features!"
				],
				E.title,
				E.github
			)
		)
	end
end

-- * Moves the true/false switches in `source` to `target`, keeping any `target` already has.
local function MoveSwitches(source, target)
	local moved = {}
	for key, value in pairs(source) do
		if type(value) == "boolean" then moved[key] = value end
	end
	for key, value in pairs(moved) do
		source[key] = nil
		if rawget(target, key) == nil then target[key] = value end
	end
end

-- * A table of switches should hold only name = true/false. An earlier version of NormalizeSettings
-- * nested the whole settings table inside it on every new character (AceDB's "*" defaults made it
-- * look empty). Lifts the nested switches back up and returns the other values it found by name.
local function FlattenSwitches(switches)
	local nested, strings = {}, {}
	for key, value in pairs(switches) do
		if type(value) ~= "boolean" then nested[key] = value end
	end
	for key, value in pairs(nested) do
		switches[key] = nil
		if type(value) == "table" then
			for innerKey, innerValue in pairs(FlattenSwitches(value)) do strings[innerKey] = innerValue end
			MoveSwitches(value, switches)
		else
			strings[key] = value
		end
	end
	return strings
end

local function ClearPlainClickBinding(group, key)
	if group and type(group[key]) == "string" and group[key]:match("^BUTTON%d$") then
		group[key] = ""
	end
end

function E:NormalizeSettings()
	-- * Verify default settings and guard against corrupted tables

	-- Set log level if not set
	if E.db.general.logLevel == nil then
		E.db.general.logLevel = P.general.logLevel
	end

	-- * The "errors only" level was removed. Move it (and any out of range value) to the nearest remaining level.
	-- * Profiles still on the old default ("show all") have nothing saved, so they pick up the new default on their own.
	if E.db.general.logLevel < LOG_LEVEL_WARN then
		E.db.general.logLevel = LOG_LEVEL_WARN
	elseif E.db.general.logLevel > LOG_LEVEL_VERBOSE then
		E.db.general.logLevel = LOG_LEVEL_VERBOSE
	end

	-- Set debugging if not set
	if E.db.debugging == nil then
		E.db.debugging = { debugLogging = false }
	end

	-- * Keybinds now need a modifier (see E.rowCatchers), so a plain click saved by an older version is unbound
	ClearPlainClickBinding(E.db.general.individualQuests, "abandonBinding")
	ClearPlainClickBinding(E.db.general.individualQuests, "excludeBinding")
	ClearPlainClickBinding(E.db.general.zoneQuests, "abandonBinding")

	-- Rebuild exclusion list
	if E.private.exclusions.excludedQuests ~= nil then
		for k, v in pairs(E.private.exclusions.excludedQuests) do
			if (type(v) == "string") then
				E.private.exclusions.excludedQuests[k] = { ["title"] = v, ["source"] = MANUAL }
			end
		end
	end

	-- * Automation: before v1.6.0 the quest types were switches straight under autoAbandonQuests
	-- * (and under private.general in the v1.6.0 betas). They now live in autoAbandonQuests.questType.
	local automation = E.private.automationOptions.autoAbandonQuests
	local betaGeneral = E.private.general
	if type(betaGeneral) == "table" and type(betaGeneral.autoAbandonQuests) == "table" then
		MoveSwitches(betaGeneral.autoAbandonQuests, automation.questType)
		betaGeneral.autoAbandonQuests = nil
	end
	MoveSwitches(automation, automation.questType)
	local strings = FlattenSwitches(automation.questType)
	-- * The quest ID list an earlier version of this function moved into questType
	if type(strings.ids) == "string" and (automation.ids == nil or automation.ids == "") then
		automation.ids = strings.ids
	end

	-- * Commands: before v1.6.0 the command switches were straight under commands. They now live in commands.generic.
	MoveSwitches(E.db.commands, E.db.commands.generic)
	FlattenSwitches(E.db.commands.generic)
end

-- AceDB strips values that match defaults when it saves (including whole
-- tables like an untouched exclusions list). On some clients that can happen
-- while the game is still running, which leaves E.private.exclusions nil.
-- Put back any missing top-level tables from the defaults.
function E:EnsurePrivateDefaults()
	local private = E.private
	if not private then return end

	for key, value in pairs(E.privateVars.profile) do
		if private[key] == nil then
			private[key] = type(value) == "table" and E:CopyTable({}, value) or value
		end
	end
end

function E:RegisterHotkeys()
	if E.hasQuestMapFrame then
		E:RegisterRetailHotkeys()
	else
		E:RegisterClassicHotkeys()
	end
end

function E:Initialize()
	twipe(E.db)
	twipe(E.global)
	twipe(E.private)

	E.myguid = UnitGUID("player")
	E.data = E.Libs.AceDB:New("RecklessAbandonDB", E.DF, true)
	E.data.RegisterCallback(E, "OnProfileChanged", "RefreshOptions")
	E.data.RegisterCallback(E, "OnProfileCopied", "RefreshOptions")
	E.data.RegisterCallback(E, "OnProfileReset", "RefreshOptions")
	E.charSettings = E.Libs.AceDB:New("RecklessAbandonPrivateDB", E.privateVars)
	E.charSettings.RegisterCallback(E, "OnProfileReset", "RefreshOptions")

	E:RegisterBucketEvent("QUEST_LOG_UPDATE", 1, "GenerateQuestTable")
	-- * UNIT_QUEST_LOG_CHANGED can fire before a newly accepted quest's details (tag, level) are available,
	-- * so also listen for QUEST_LOG_UPDATE, which follows once the quest log data is ready
	E:RegisterBucketEvent({ "UNIT_QUEST_LOG_CHANGED", "QUEST_LOG_UPDATE" }, 0.5, "OnQuestLogChanged")

	-- Initialize prune throttle timer
	E.lastPruneTime = 0

	E.private = E.charSettings.profile
	E.db = E.data.profile
	E.global = E.data.global

	E.Options.args.profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(E.data)
	E.Options.args.profiles.order = 1

	E:NormalizeSettings()
	E:RegisterEvent("MODIFIER_STATE_CHANGED", "UpdateRowCatchers")
	E:RegisterEvent("PLAYER_REGEN_ENABLED", "IgnoreCatchersInGamepadNavigation")

	local QuestFrame = E.hasQuestMapFrame and QuestMapFrame or QuestLogFrame
	-- * Added in Retail 11.1.0: Render buttons are hidden while the quest details pane is open
	local DetailsFrame = E.hasQuestMapFrame and QuestFrame.QuestsFrame and QuestFrame.QuestsFrame.DetailsFrame

	QuestFrame:HookScript(
		"OnShow",
		function()
			E:GenerateQuestTable()

			-- * Added in Retail 11.1.0: Avoid showing render buttons in quest detail pane
			if DetailsFrame and DetailsFrame:IsVisible() then return end

			E:ShowAbandonButtons()
			E:RegisterHotkeys()
		end
	)
	QuestFrame:HookScript(
		"OnEvent",
		function()
			E:GenerateQuestTable()

			-- * Added in Retail 11.1.0: Avoid showing render buttons in quest detail pane
			if DetailsFrame and DetailsFrame:IsVisible() then return end

			E:ShowAbandonButtons()
			E:RegisterHotkeys()
		end
	)
	QuestFrame:HookScript(
		"OnHide",
		function()
			E:HideAbandonButtons()
		end
	)

	if E.hasQuestMapFrame then
		-- * Make room on each quest row as the client hands it out, before it measures the title
		if QuestScrollFrame.titleFramePool then
			hooksecurefunc(QuestScrollFrame.titleFramePool, "Acquire", function()
				E:UpdateQuestRowSpace()
			end)
		end

		-- Initialize debounce timer
		E.searchDebounceTimer = nil

		if QuestScrollFrame.SearchBox then
			QuestScrollFrame.SearchBox:HookScript(
				"OnTextChanged",
				function()
					-- Cancel existing timer if present
					if E.searchDebounceTimer then
						E.searchDebounceTimer:Cancel()
					end

					-- Create new timer with 0.3s delay to reduce unnecessary renders
					E.searchDebounceTimer = C_Timer.NewTimer(0.3, function()
						E:ShowAbandonButtons()
						E.searchDebounceTimer = nil
					end)
				end
			)
		end

		QuestScrollFrame:HookScript(
			"OnVerticalScroll",
			function()
				E:RegisterHotkeys()

				-- * Added in Retail 11.1.0: Avoid showing render buttons in quest detail pane
				if DetailsFrame and DetailsFrame:IsVisible() then return end

				for button in E.questButtonPool:EnumerateActive() do
					onButtonUpdate(button)
				end

				for button in E.groupButtonPool:EnumerateActive() do
					onButtonUpdate(button)
				end
			end
		)

		-- * Added in Retail 11.1.0: Avoid showing render buttons in quest detail pane
		if DetailsFrame then
			DetailsFrame:HookScript("OnShow", function()
				E:HideAbandonButtons()
			end)

			DetailsFrame:HookScript("OnHide", function()
				-- Delay rendering to allow WoW's quest frames to finish reordering after details pane closes
				C_Timer.After(0.1, function()
					E:GenerateQuestTable()
					E:ShowAbandonButtons()
					E:RegisterHotkeys()
				end)
			end)
		end
	elseif E.isClassic or E.isBC then
		QuestLogListScrollFrame:HookScript(
			"OnVerticalScroll",
			function()
				-- Render the next set of buttons. This is needed because the classic quest log only shows QUESTS_DISPLAYED titles at a time
				E:ShowAbandonButtons()
				E:RegisterHotkeys()

				for button in E.questButtonPool:EnumerateActive() do
					onButtonUpdate(button)
				end

				for button in E.groupButtonPool:EnumerateActive() do
					onButtonUpdate(button)
				end
			end
		)
	else
		QuestLogListScrollFrame.scrollBar:HookScript(
			"OnValueChanged",
			function()
				-- Render the next set of buttons. This is needed because the classic quest log only shows QUESTS_DISPLAYED titles at a time
				E:ShowAbandonButtons()
				E:RegisterHotkeys()

				for button in E.questButtonPool:EnumerateActive() do
					onButtonUpdate(button)
				end

				for button in E.groupButtonPool:EnumerateActive() do
					onButtonUpdate(button)
				end
			end
		)
	end

	-- * The client redraws the Classic quest log's rows on its own (selecting or tracking a quest), sizing the
	-- * titles for the full row again; lay them out around our buttons each time
	if not E.hasQuestMapFrame and QuestLog_Update then
		hooksecurefunc("QuestLog_Update", function()
			if QuestLogFrame:IsShown() then
				E:LayoutClassicRows()
				E:RegisterHotkeys()
			end
		end)
	end

	E.initialized = true
end
