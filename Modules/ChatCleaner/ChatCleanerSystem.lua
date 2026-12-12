--[[ Carpenter - ChatCleaner system/level helpers ]]
local _, ns = ...
ns.Private = ns.Private or {}

local System = ns.Private.ChatCleanerSystem or {}
ns.Private.ChatCleanerSystem = System

local Utils = ns.Private.ChatCleanerUtils
local Palette = Utils.Palette
local PREFIX_PLUS, PREFIX_MINUS = Utils.PREFIX_PLUS, Utils.PREFIX_MINUS
local T = Utils.T
local CleanPunctuation, StripBrackets, SpaceBeforeX = Utils.CleanPunctuation, Utils.StripBrackets, Utils.SpaceBeforeX
local GetItemLinkFromMessage = Utils.GetItemLinkFromMessage
local ReadableNumber = Carpenter.Secret.ReadableNumber
local ReadableString = Carpenter.Secret.ReadableString

-- A second "Learned" line for the same thing within this long is a repeat.
local LEARNED_SKILL_DEDUP_SECONDS = 3

function System.Create()

    local api = {}
    local lastLearnedSkillName, lastLearnedSkillTime = nil, 0
    -- The last "Learned" line each chat frame showed. The filter runs once per
    -- frame for the same message, so the lines are tracked per frame.
    local lastLearnedLines = setmetatable({}, { __mode = "k" })
    local sharedLearnedLineKey = {}

    -- The learned name as shown, without colors, link data, or brackets (two
    -- spells with one name have different links), split into the name and a
    -- trailing "(Journeyman)" or "(Rank 2)".
    local function PlainLearnedName(display)
        local name = Utils.StripColorsAndLinks(display)
        name = name:gsub("[%[%]]", ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
        local base, rank = name:match("^(.-)%s*(%b())$")
        if base and base ~= "" then
            return base, rank
        end
        return name, ""
    end

    -- A profession rank teaches two spells that share a name, and the game
    -- announces both ("Cooking (Journeyman)" then "Cooking", or "Fishing"
    -- twice), so the same name again within a moment is dropped. Two different
    -- ranks, like "(Rank 2)" then "(Rank 3)", are separate lessons and both show.
    local function IsRepeatedLearnedLine(frame, display)
        local key = frame or sharedLearnedLineKey
        local name, rank = PlainLearnedName(display)
        local now = GetTime()
        local last = lastLearnedLines[key]
        if last and last.name == name and (now - last.time) <= LEARNED_SKILL_DEDUP_SECONDS
            and (last.rank == rank or last.rank == "" or rank == "") then
            last.time = now
            return true
        end
        lastLearnedLines[key] = { name = name, rank = rank, time = now }
        return false
    end

    -- "+ Learned: [Sprint]" and "− Unlearned: [Sprint]", with the spell's link.
    local function LearnedLine(display)
        return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. T("CHAT_LEARNED_LABEL") .. " |r" .. Palette.purple .. display .. "|r")
    end

    local function UnlearnedLine(display)
        return SpaceBeforeX(PREFIX_MINUS .. Palette.white .. T("CHAT_UNLEARNED_LABEL") .. " |r" .. Palette.purple .. display .. "|r")
    end

    local function ShouldSuppressStoryModeQuestAccepted(message)
        local storyMode = _G.StoryMode
        local suppress = storyMode and storyMode.ShouldSuppressQuestAcceptedSystemMessage
        if type(suppress) ~= "function" then return false end

        local ok, result = pcall(suppress, message)
        return ok and result == true
    end

    function api.IsLevelUpRewardEvent(event)
        return event == "CHAT_MSG_SYSTEM" or
            event == "CHAT_MSG_COMBAT_XP_GAIN" or
            event == "CHAT_MSG_COMBAT_MISC_INFO"
    end

    -- The level the game counts as the top for this client's players.
    local function MaxPlayerLevel()
        local level = type(GetMaxPlayerLevel) == "function" and ReadableNumber(GetMaxPlayerLevel())
        return level or 60
    end

    local function GainedPoints(amount, one, many)
        local word = tonumber(amount) == 1 and one or many
        return PREFIX_PLUS .. Palette.white .. amount .. " " .. word .. "|r"
    end

    -- Level-up lines, yours and other players': the game's LEVEL_UP,
    -- LEVEL_UP_HEALTH(_MANA), LEVEL_UP_CHAR_POINTS and LEVEL_UP_STAT, and
    -- "<name> has reached level N" lines.
    function api.FormatLevelUpRewardMessage(plainText)
        if not plainText or type(plainText) ~= "string" then return nil end

        -- Forever links the level: "you have reached [Level 12]!".
        plainText = plainText:gsub("[%[%]]", "")
        local levelColor = Palette.white

        local selfLevel = plainText:match("^%s*[Cc]ongratulations,?%s+you%s+have%s+reached%s+[Ll]evel%s+(%d+)") or
            plainText:match("^%s*[Rr]eached%s+[Ll]evel%s+(%d+)%s*[%!%.,]?%s*$") or
            plainText:match("^%s*[Yy]ou%s+[Hh]ave%s+[Rr]eached%s+[Ll]evel%s+(%d+)%s*[%!%.,]?%s*$") or
            plainText:match("^%s*[Yy]ou%s+[Rr]eached%s+[Ll]evel%s+(%d+)%s*[%!%.,]?%s*$")
        if selfLevel then
            return levelColor .. T("CHAT_REACHED_LEVEL_NO_NAME", selfLevel) .. "|r"
        end

        local function TrimName(name)
            if not name or name == "" then return nil end
            name = name:gsub("^%s+", ""):gsub("%s+$", "")
            name = name:gsub("^%*%s*", ""):gsub("%s*%*$", "")
            name = name:gsub("^%[", ""):gsub("%]$", "")
            name = name:gsub("%-.*$", "")
            if name == "" then return nil end
            return name
        end

        local function FormatOtherPlayerLevel(name, levelNum)
            name = TrimName(name)
            if not name or not levelNum then return nil end
            local lowerName = name:lower()
            if lowerName == "you" or lowerName == "has" or lowerName == "have" or lowerName == "reached" or lowerName == "reach" or lowerName == "congratulations" then
                return nil
            end

            if tonumber(levelNum) == MaxPlayerLevel() then
                return Palette.yellow .. T("CHAT_REACHED_LEVEL", name, levelNum) .. "|r"
            end

            return levelColor .. T("CHAT_REACHED_LEVEL", name, levelNum) .. "|r"
        end

        local otherName, otherLevel = plainText:match("^%s*(.-)%s+[Hh]as%s+[Rr]eached%s+[Ll]evel%s+(%d+)%s*[%!%.,]?%s*$")
        local styledOther = FormatOtherPlayerLevel(otherName, otherLevel)
        if styledOther then return styledOther end

        otherName, otherLevel = plainText:match("^%s*(.-)%s+[Rr]eached%s+[Ll]evel%s+(%d+)%s*[%!%.,]?%s*$")
        styledOther = FormatOtherPlayerLevel(otherName, otherLevel)
        if styledOther then return styledOther end

        -- Two patterns, one at a time: `a, b = x:match() or y:match()` would
        -- keep only the name.
        otherName, otherLevel = plainText:match("^%s*[Cc]ongratulations%s+to%s+(.+)%s+on%s+[Rr]eaching%s+[Ll]evel%s+(%d+)%s*[%!%.,]?%s*$")
        if not otherName then
            otherName, otherLevel = plainText:match("^%s*[Cc]ongratulations%s+to%s+(.+)%s+for%s+[Rr]eaching%s+[Ll]evel%s+(%d+)%s*[%!%.,]?%s*$")
        end
        styledOther = FormatOtherPlayerLevel(otherName, otherLevel)
        if styledOther then return styledOther end

        local hitPoint, hitPoints = T("CHAT_HIT_POINT"), T("CHAT_HIT_POINTS")
        local healthAmount, manaAmount = plainText:match("[Gg]ained%s+(%d+)%s+[Hh]it [Pp]oints?%s+and%s+(%d+)%s+[Mm]ana")
        if healthAmount then
            local mana = _G.MANA or "Mana"
            return GainedPoints(healthAmount, hitPoint, hitPoints) .. ", " .. GainedPoints(manaAmount, mana, mana)
        end

        local hitAmount = plainText:match("[Gg]ained%s*:?.-%s*(%d+)%s+[Hh]it [Pp]oint")
        if hitAmount then
            return GainedPoints(hitAmount, hitPoint, hitPoints)
        end

        local talentAmount = plainText:match("[Gg]ained%s*:?.-%s*(%d+)%s+[Tt]alent [Pp]oint")
        if talentAmount then
            return GainedPoints(talentAmount, T("CHAT_TALENT_POINT"), T("CHAT_TALENT_POINTS"))
        end

        if plainText:match("[Yy]our%s+%w+%s+increases%s+by%s+%d+") or plainText:match("[Ii]ncreases:%s*%w+%s+by%s+%d+") then
            local stats = {}
            for statName, statBy in plainText:gmatch("[Yy]our%s+(%w+)%s+increases%s+by%s+(%d+)") do
                statName = statName:sub(1, 1):upper() .. statName:sub(2):lower()
                stats[#stats + 1] = statBy .. " " .. statName
            end
            for statName, statBy in plainText:gmatch("[Ii]ncreases:%s*(%w+)%s+by%s+(%d+)") do
                statName = statName:sub(1, 1):upper() .. statName:sub(2):lower()
                stats[#stats + 1] = statBy .. " " .. statName
            end
            if #stats > 0 then
                return PREFIX_PLUS .. levelColor .. table.concat(stats, ", ") .. "|r"
            end
        end

        return nil
    end

    function api.FormatExperienceMessage(message, plainText)
        if not message or type(message) ~= "string" then return nil end
        plainText = (type(plainText) == "string" and plainText) or message

        local discoveredZone, discoveredXP = message:match("Discovered (.+): (%d+) experience gained")
        if discoveredZone and discoveredXP then
            return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. discoveredXP .. " EXP: " .. "|r" .. Palette.teal .. discoveredZone .. "|r")
        end

        local exploredZone = plainText:match("^%s*[Ee]xploring a new zone:%s*(.+)$") or
            plainText:match("^%s*[Ee]xplored:%s*(.+)$") or
            plainText:match("^%s*[Dd]iscovered:%s*(.+)$")
        if exploredZone and exploredZone ~= "" then
            exploredZone = exploredZone:gsub("^%s+", ""):gsub("%s+$", "")
            return SpaceBeforeX(Palette.white .. T("CHAT_EXPLORING_ZONE", exploredZone) .. "|r")
        end

        local xp = message:match("You gain (%d+) experience") or message:match("Experience gained: (%d+)")
        if xp then
            return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. xp .. " |r" .. Palette.white .. "EXP|r")
        end

        return nil
    end

    -- "You've completed the set %s." (ERR_COMPLETED_TRANSMOG_SET_S) as a
    -- pattern that captures the set's name, built from the client's own
    -- string so every locale matches.
    local completedSetPattern
    local function GetCompletedSetPattern()
        if completedSetPattern then return completedSetPattern end
        local template = _G.ERR_COMPLETED_TRANSMOG_SET_S
        if type(template) ~= "string" or not template:find("%s", 1, true) then
            template = "You've completed the set %s."
        end
        local pattern = template:gsub("%%s", "\1")
        pattern = pattern:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        pattern = pattern:gsub("%%%.%s*$", "%%.?")
        pattern = pattern:gsub("\1", "(.-)")
        completedSetPattern = "^%s*" .. pattern .. "%s*$"
        return completedSetPattern
    end

    -- The set's name alone, in the appearance color: its link keeps working
    -- but loses its brackets and the color the game gave it.
    local function FormatCompletedSet(setName)
        local display = CleanPunctuation(setName)
        display = display:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        display = display:gsub("|h%[(.-)%]|h", "|h%1|h")
        display = StripBrackets(display):gsub("^%s+", ""):gsub("%s+$", "")
        if display == "" then return nil end
        return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. T("CHAT_COMPLETED_LABEL") .. " |r" .. Palette.transmog .. display .. "|r")
    end

    function api.FormatQuestProgressMessage(event, message, plainText)
        if event ~= "CHAT_MSG_SYSTEM" or not message or type(message) ~= "string" then return nil end
        plainText = (type(plainText) == "string" and plainText) or message

        local function IsGenericCompletionTitle(title)
            if not title or type(title) ~= "string" then return false end
            local normalized = CleanPunctuation(StripBrackets(title)):lower():gsub("^%s+", ""):gsub("%s+$", "")
            return normalized == "that quest" or normalized == "the quest" or normalized == "quest"
        end

        local function CleanQuestTitle(title)
            title = CleanPunctuation(StripBrackets(title))
            if type(title) ~= "string" then return nil end
            title = title:gsub("^%s+", ""):gsub("%s+$", "")
            if title == "" or IsGenericCompletionTitle(title) then return nil end
            return title
        end

        local function CompletedLabel()
            return (T("CHAT_COMPLETED_LABEL"):gsub("%s*:%s*$", ""))
        end

        local lowerPlainText = plainText:lower()
        local questAccepted = nil
        if lowerPlainText:find("quest accepted:") then
            questAccepted = message:match("[Qq]uest [Aa]ccepted: (.+)") or message:match("[Qq]uest [Aa]ccepted (.+)")
        end

        -- A completed transmog set reads like a completed quest; show it as
        -- "Completed: <set>" without "the set".
        local completedSet = message:match(GetCompletedSetPattern())
        if completedSet then
            local formatted = FormatCompletedSet(completedSet)
            if formatted then return formatted end
        end

        -- "<quest> completed." (ERR_QUEST_COMPLETE_S).
        local questCompleted = message:match("^(.+) [Cc]ompleted%.?%s*$") or
            message:match("[Qq]uest [Cc]ompleted: (.+)") or
            message:match("[Qq]uest [Cc]ompleted (.+)")

        if questAccepted then
            if ShouldSuppressStoryModeQuestAccepted(message) then
                return true
            end
            local cleanQuest = CleanQuestTitle(questAccepted)
            return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. T("CHAT_ACCEPTED_LABEL") .. " |r" .. Palette.yellow .. (cleanQuest or CleanPunctuation(StripBrackets(questAccepted))) .. "|r")
        elseif questCompleted then
            if IsGenericCompletionTitle(questCompleted) then
                return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. CompletedLabel() .. "|r")
            end

            local cleanQuest = CleanQuestTitle(questCompleted)
            if not cleanQuest then
                return nil
            end
            return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. T("CHAT_COMPLETED_LABEL") .. " |r" .. Palette.yellow .. cleanQuest .. "|r")
        end

        return nil
    end

    function api.FormatReputationMessage(message)
        if not message or type(message) ~= "string" then return nil end

        local standing, standingFaction = message:match("You are now (.-) with (.+)")
        if standing and standingFaction then
            local cleanFaction = CleanPunctuation(StripBrackets(standingFaction))
            local change = api.ClaimVisibleStandingChange(cleanFaction)
            return api.FormatStandingChange({ name = cleanFaction, standing = standing, rose = change and change.rose })
        end

        local repMsg = Utils.StripColorsAndLinks(message):gsub("[%[%]]", "")
        local faction, amount = repMsg:match("Your reputation with (.-) has increased by (%d+)")
        if not faction then faction, amount = repMsg:match("Your (.-) reputation has increased by (%d+)") end
        if not faction then faction, amount = repMsg:match("Your Warband's reputation with (.-) increased by (%d+)") end
        if not faction then faction, amount = repMsg:match("Reputation with (.-) increased by (%d+)%.?") end
        if not faction then amount, faction = repMsg:match("(%d+) reputation with (.-) gained") end
        if not faction then
            faction, amount = repMsg:match("^(.-)%s+judges your Warband more worthy%.?%s*(%d+)%s+reputation gained")
        end
        if faction and amount then
            faction = CleanPunctuation(StripBrackets(faction))
            return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. amount .. " " .. T("CHAT_REPUTATION_LABEL") .. " |r" .. Palette.bluePurple .. faction .. "|r")
        end

        faction, amount = repMsg:match("Your reputation with (.-) has decreased by (%d+)")
        if not faction then faction, amount = repMsg:match("Your (.-) reputation has decreased by (%d+)") end
        if not faction then faction, amount = repMsg:match("Reputation with (.-) decreased by (%d+)") end
        if not faction then amount, faction = repMsg:match("(%d+) reputation with (.-) lost") end
        if not faction then faction, amount = repMsg:match("(.-) reputation decreased by (%d+)") end
        if faction and amount then
            faction = CleanPunctuation(StripBrackets(faction))
            return SpaceBeforeX(PREFIX_MINUS .. Palette.white .. amount .. " " .. T("CHAT_REPUTATION_LABEL") .. " |r" .. Palette.bluePurple .. faction .. "|r")
        end

        return nil
    end

    local function IsQueueNoticeEvent(event)
        return not event or event == "CHAT_MSG_SYSTEM" or
            event == "CHAT_MSG_BG_SYSTEM_ALLIANCE" or
            event == "CHAT_MSG_BG_SYSTEM_HORDE" or
            event == "CHAT_MSG_BG_SYSTEM_NEUTRAL"
    end

    local function JoinedQueueText(name)
        return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. T("CHAT_JOINED_QUEUE_LABEL") .. " |r" .. Palette.queue .. name .. "|r")
    end

    local function LeftQueueText(name)
        if not name then
            return SpaceBeforeX(PREFIX_MINUS .. Palette.white .. T("CHAT_LEFT_QUEUE") .. "|r")
        end
        return SpaceBeforeX(PREFIX_MINUS .. Palette.white .. T("CHAT_LEFT_QUEUE_LABEL") .. " |r" .. Palette.queue .. name .. "|r")
    end

    -- How far before a queue change its line can come (a probe's log): a
    -- join's line comes in the same moment as the queue; leaving, the game
    -- answers with the line and the queue goes about a quarter second later
    -- (0.25 to 0.3 s, three times). Each change carries its window and is
    -- kept a few seconds, for a line that comes after it.
    local QUEUE_CHANGE_WINDOW_SECONDS = 3
    local SAME_MOMENT_SECONDS = 0.2
    local LEAVE_LINE_SECONDS = 1
    local queueChanges = {}

    -- "You are no longer queued." doesn't say which queue. It comes before
    -- its queue goes, so ChatCleaner names the shown line once the queue has;
    -- should the queue go first, the line is named here.
    local function LeftQueueName()
        local now = GetTime()
        for index = #queueChanges, 1, -1 do
            local change = queueChanges[index]
            if now - change.time > SAME_MOMENT_SECONDS then return nil end
            if change.kind == "left" and not change.named then return change.name end
        end
    end

    -- The unnamed leave line, as shown before its queue is known.
    function api.LeftQueueText()
        return LeftQueueText()
    end

    -- "You have joined the queue for %s." and its kin, as patterns that take
    -- the battleground's name, so one the list below doesn't know (Darkspear
    -- Islands) is still named. The English wording backs up the game's.
    local QUEUE_JOIN_STRINGS = {
        "ERR_SOLO_JOIN_BATTLEGROUND_SPEC_S", "ERR_SOLO_JOIN_BATTLEGROUND_S", "ERR_GROUP_JOIN_BATTLEGROUND_S",
        "ERR_JOIN_SINGLE_SCENARIO_S", "ERR_SOLO_JOIN_TRAINING_GROUND",
    }
    local QUEUE_JOIN_FALLBACKS = {
        "You have joined the queue for %s as %s.", "You have joined the queue for %s.",
        "Your group has joined the queue for %s.",
    }
    local queueJoinPatterns

    local function QueueJoinPatterns()
        if queueJoinPatterns then return queueJoinPatterns end
        queueJoinPatterns = {}
        local function Add(format)
            if type(format) ~= "string" or not format:find("%s", 1, true) then return end
            local pattern = format:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"):gsub("%%%%s", "(.-)")
            queueJoinPatterns[#queueJoinPatterns + 1] = "^" .. pattern .. "$"
        end
        for _, key in ipairs(QUEUE_JOIN_STRINGS) do Add(_G[key]) end
        for _, format in ipairs(QUEUE_JOIN_FALLBACKS) do Add(format) end
        return queueJoinPatterns
    end

    local function QueuedName(message)
        for _, pattern in ipairs(QueueJoinPatterns()) do
            local name = message:match(pattern)
            if name and name ~= "" then return name end
        end
    end

    function api.FormatQueueNotice(message, event)
        if not message or type(message) ~= "string" then return nil end
        if not IsQueueNoticeEvent(event) then return nil end

        local queuedName = QueuedName(message)
        if queuedName then return JoinedQueueText(queuedName) end

        if message:match("^You are no longer queued%.?$") then
            return LeftQueueText(LeftQueueName())
        end

        if message:match("^You are now saved to this instance%.?$") then
            return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. T("CHAT_SAVED_TO_INSTANCE") .. "|r")
        end

        -- A battle's result ("Your team lost the battle."): the scoreboard
        -- already shows it. Whole words only, so "Wintergrasp" or "close"
        -- don't count.
        local lower = message:lower()
        local function HasWord(word) return lower:find("%f[%a]" .. word .. "%f[%A]") ~= nil end
        local isResult = HasWord("victory") or HasWord("win") or HasWord("won") or HasWord("defeat") or
            HasWord("lose") or HasWord("lost")
        local isBattle = HasWord("honor") or HasWord("arena") or HasWord("battleground") or HasWord("battle")
        if isResult and isBattle then
            return true
        end

        return nil
    end

    function api.FormatSkillMessage(message, plainText, frame)
        if not message or type(message) ~= "string" then return nil end
        plainText = (type(plainText) == "string" and plainText) or message

        local learned = message:match("You have learned a new spell: (.+)") or message:match("You have learned: (.+)") or
            message:match("You have learned a new passive effect: (.+)") or
            message:match("You have learned how to create:? (.+)") or message:match("You have learned the recipe:? (.+)") or
            message:match("Recipe learned: (.+)") or message:match("You have learned a new ability: (.+)") or
            message:match("You have learned the ability: (.+)") or message:match("Ability learned: (.+)")
        if learned then
            local display = CleanPunctuation(StripBrackets(learned))
            display = display:gsub("^a new item: ", ""):gsub("^a new spell: ", ""):gsub("^a new ability: ", "")
            -- A profession rank ("Cooking (Apprentice)") is followed by "You have
            -- gained the Cooking skill.", which says the same.
            local name, rank = PlainLearnedName(display)
            if rank ~= "" then
                lastLearnedSkillName = name
                lastLearnedSkillTime = GetTime()
            end
            if IsRepeatedLearnedLine(frame, display) then
                return true
            end
            return LearnedLine(display)
        end

        local unlearned = message:match("You have unlearned: (.+)") or message:match("You have unlearned (.+)") or
            message:match("Talent unlearned: (.+)") or message:match("You have forgotten: (.+)") or
            message:match("You have forgotten (.+)") or message:match("Spell unlearned: (.+)") or
            message:match("Ability unlearned: (.+)")
        if unlearned then
            local display = CleanPunctuation(StripBrackets(unlearned))
            display = display:gsub("^a new item: ", ""):gsub("^a new spell: ", ""):gsub("^a new ability: ", "")
            return UnlearnedLine(display)
        end

        local gainedSkill = plainText:match("[Yy]ou have gained the (.-) skill[%.,!]?%s*$")
        if gainedSkill then
            local display = CleanPunctuation(StripBrackets(gainedSkill))
            local now = GetTime()
            if lastLearnedSkillName and PlainLearnedName(display) == lastLearnedSkillName and (now - lastLearnedSkillTime) <= LEARNED_SKILL_DEDUP_SECONDS then
                return true
            end
            return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. T("CHAT_SKILL_LABEL") .. " |r" .. Palette.purple .. display .. "|r")
        end

        local skill, skillRank = message:match("Your skill in (.-) has increased to (%d+)")
        if skill and skillRank then
            return api.FormatSkillRise({ name = skill, rank = skillRank })
        end

        return nil
    end

    function api.FormatSkillRise(rise)
        return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. rise.rank .. " " .. T("CHAT_SKILL_LABEL") .. " |r" ..
            Palette.purple .. rise.name .. "|r")
    end

    -- WoW Forever hides skill-up text from addons during chat messaging
    -- lockdown (combat in instances), but skill ranks stay readable. Each rank
    -- that goes up is kept a few seconds, so ChatCleanerHiddenLines can
    -- rewrite the hidden line with it; the game reports the new rank just
    -- before or just after it adds the line. One that no line claims soon is
    -- dropped, so it can't land on a later line.
    local SKILL_RISE_WINDOW_SECONDS = 3
    local skillRanks = {}
    local skillRises = {}

    local function ForEachSkillLine(callback)
        local skillInfo = C_SkillInfo
        if skillInfo and skillInfo.GetNumSkillLines and skillInfo.GetSkillLineInfo then
            for index = 1, skillInfo.GetNumSkillLines() do
                local info = skillInfo.GetSkillLineInfo(index)
                local name, rank = info and ReadableString(info.name), info and ReadableNumber(info.rank)
                if name and rank and not info.isHeader then
                    callback(info.skillID or name, name, rank)
                end
            end
        elseif GetNumSkillLines and GetSkillLineInfo then
            for index = 1, GetNumSkillLines() do
                local name, isHeader, _, rank = GetSkillLineInfo(index)
                name, rank = ReadableString(name), ReadableNumber(rank)
                if name and rank and not isHeader then
                    callback(name, name, rank)
                end
            end
        end
    end

    function api.RefreshSkillRanks()
        local now = GetTime()
        while skillRises[1] and now - skillRises[1].time > SKILL_RISE_WINDOW_SECONDS do
            table.remove(skillRises, 1)
        end

        pcall(ForEachSkillLine, function(key, name, rank)
            local previous = skillRanks[key]
            if previous and rank > previous then
                skillRises[#skillRises + 1] = { name = name, rank = rank, time = now }
            end
            skillRanks[key] = rank
        end)
    end

    -- A readable skill-up line speaks for itself, so its rise isn't left
    -- waiting for a hidden line.
    function api.ClaimVisibleSkillRise(message)
        api.RefreshSkillRanks()
        for index, rise in ipairs(skillRises) do
            if message:find(rise.name, 1, true) then
                table.remove(skillRises, index)
                return
            end
        end
    end

    -- Recent rises, oldest first: { name, rank, time }.
    function api.GetSkillRises()
        api.RefreshSkillRanks()
        return skillRises
    end

    -- "+ Friendly: Frostwolf Clan", or "−" when the standing fell.
    function api.FormatStandingChange(change)
        return SpaceBeforeX((change.rose == false and PREFIX_MINUS or PREFIX_PLUS) .. Palette.white ..
            change.standing .. ": |r" .. Palette.bluePurple .. change.name .. "|r")
    end

    -- One of the game's strings, in its female form for a female character.
    local function PlayerText(key)
        local female = UnitSex and ReadableNumber(UnitSex("player")) == 3 and _G[key .. "_FEMALE"]
        local text = type(female) == "string" and female or _G[key]
        if type(text) == "string" and text ~= "" then return text end
    end

    -- WoW Forever hides "You are now Friendly with Frostwolf Clan." from
    -- addons inside battlegrounds, but standings stay readable. Like a skill
    -- rank, each standing that changes is kept a few seconds so
    -- ChatCleanerHiddenLines can rewrite the hidden line with it. A faction
    -- under a collapsed header isn't listed, so one seen before is read by
    -- its id.
    local STANDING_CHANGE_WINDOW_SECONDS = 3
    local standingByFaction = {}
    local standingChanges = {}
    local shownStandings = {}

    local function NumFactions()
        local reputation = C_Reputation
        if reputation and reputation.GetNumFactions and reputation.GetFactionDataByIndex then
            return reputation.GetNumFactions()
        end
        return GetNumFactions and GetNumFactions() or 0
    end

    -- factionID, name and standing (1 Hated to 8 Exalted) of a reputation
    -- row; nothing for a header without its own reputation.
    local function FactionAt(index)
        local reputation = C_Reputation
        if reputation and reputation.GetNumFactions and reputation.GetFactionDataByIndex then
            local data = reputation.GetFactionDataByIndex(index)
            if type(data) == "table" and not (data.isHeader and not data.isHeaderWithRep) then
                return data.factionID, data.name, data.reaction
            end
        elseif GetFactionInfo then
            local name, _, reaction, _, _, _, _, _, isHeader, _, hasRep, _, _, factionID = GetFactionInfo(index)
            if not (isHeader and not hasRep) then return factionID, name, reaction end
        end
    end

    local function FactionByID(factionID)
        local reputation = C_Reputation
        if reputation and reputation.GetFactionDataByID then
            local data = reputation.GetFactionDataByID(factionID)
            if type(data) == "table" then return data.name, data.reaction end
        elseif GetFactionInfoByID then
            local name, _, reaction = GetFactionInfoByID(factionID)
            return name, reaction
        end
    end

    -- The standing's name as the game writes it in that line. Retail's
    -- friendships and renown have their own ranks and lines, so they get none.
    local function StandingLabel(factionID, standing)
        local gossip = C_GossipInfo
        if gossip and gossip.GetFriendshipReputation then
            local info = gossip.GetFriendshipReputation(factionID)
            local friendship = type(info) == "table" and ReadableNumber(info.friendshipFactionID)
            if friendship and friendship > 0 then return nil end
        end
        local reputation = C_Reputation
        if reputation and reputation.IsMajorFaction and reputation.IsMajorFaction(factionID) then return nil end
        return PlayerText("FACTION_STANDING_LABEL" .. standing)
    end

    local function NoteStanding(factionID, name, standing, now)
        local previous = standingByFaction[factionID]
        standingByFaction[factionID] = standing
        if not previous or standing == previous then return end
        -- Its line was readable and has already been styled.
        local shown = shownStandings[name]
        shownStandings[name] = nil
        if shown and now - shown <= STANDING_CHANGE_WINDOW_SECONDS then return end
        local label = StandingLabel(factionID, standing)
        if label then
            standingChanges[#standingChanges + 1] = { name = name, standing = label, rose = standing > previous, time = now }
        end
    end

    local function ReadStandings(now)
        local listed = {}
        for index = 1, NumFactions() do
            local factionID, name, standing = FactionAt(index)
            factionID, name, standing = ReadableNumber(factionID), ReadableString(name), ReadableNumber(standing)
            if factionID and name and standing then
                listed[factionID] = true
                NoteStanding(factionID, name, standing, now)
            end
        end
        for factionID in pairs(standingByFaction) do
            if not listed[factionID] then
                local name, standing = FactionByID(factionID)
                name, standing = ReadableString(name), ReadableNumber(standing)
                if name and standing then NoteStanding(factionID, name, standing, now) end
            end
        end
    end

    function api.RefreshStandings()
        local now = GetTime()
        while standingChanges[1] and now - standingChanges[1].time > STANDING_CHANGE_WINDOW_SECONDS do
            table.remove(standingChanges, 1)
        end
        pcall(ReadStandings, now)
    end

    -- A readable standing line speaks for itself, so its change isn't left
    -- waiting for a hidden line, also when the game reports the new standing
    -- after the line. Returns the change, which says whether it rose.
    function api.ClaimVisibleStandingChange(name)
        api.RefreshStandings()
        for index, change in ipairs(standingChanges) do
            if change.name == name then
                table.remove(standingChanges, index)
                return change
            end
        end
        shownStandings[name] = GetTime()
    end

    -- Recent standing changes, oldest first: { name, standing, rose, time }.
    function api.GetStandingChanges()
        api.RefreshStandings()
        return standingChanges
    end

    -- WoW Forever's PvP rank, the renown level of its Rank Points. "You have
    -- reached Rank 5." comes from the server, so no game string holds its
    -- wording. Inside battlegrounds the line is hidden from addons but the
    -- rank stays readable, so a rank that rises is kept a few seconds for
    -- ChatCleanerHiddenLines, like a standing.
    local RANK_POINTS_FACTION_ID = 2800
    local RANK_RISE_WINDOW_SECONDS = 3
    -- Enum.PvPRanks.Rank_1: the title strings also count the old dishonorable ranks.
    local FIRST_RANK_TITLE = 5
    local RANK_EVENTS = {
        CHAT_MSG_SYSTEM = true, CHAT_MSG_COMBAT_FACTION_CHANGE = true, CHAT_MSG_COMBAT_HONOR_GAIN = true,
    }
    local pvpRank, pvpRankRoseAt
    local rankRises = {}

    local function ReadRank()
        local factions = C_MajorFactions
        if not (factions and factions.GetMajorFactionProgressionInfo) then return nil end
        local ok, info = pcall(factions.GetMajorFactionProgressionInfo, RANK_POINTS_FACTION_ID)
        return ok and type(info) == "table" and ReadableNumber(info.renownLevel) or nil
    end

    -- A loading screen starts over: a new season lowers the rank.
    function api.SettleRank()
        pvpRank = ReadRank()
    end

    -- Only a single step up is a rise; a jump is the game's data arriving late.
    function api.RefreshRank()
        local now = GetTime()
        while rankRises[1] and now - rankRises[1].time > RANK_RISE_WINDOW_SECONDS do
            table.remove(rankRises, 1)
        end
        local rank = ReadRank()
        if not rank or (pvpRank and rank <= pvpRank) then return end
        if pvpRank and rank == pvpRank + 1 then
            rankRises[#rankRises + 1] = { rank = rank, time = now }
            pvpRankRoseAt = now
        end
        pvpRank = rank
    end

    -- Recent rank rises, oldest first: { rank, time }.
    function api.GetRankRises()
        api.RefreshRank()
        return rankRises
    end

    -- "+ Rank 5: First Sergeant", in the words of the game's own rank page.
    function api.FormatRankRise(rise)
        local label = Utils.GameText("PVP_RANK_NUMBER", "Rank %d"):format(rise.rank)
        local side = UnitFactionGroup and ReadableString((UnitFactionGroup("player"))) == "Alliance" and 1 or 0
        local title = PlayerText("PVP_RANK_" .. (FIRST_RANK_TITLE + rise.rank - 1) .. "_" .. side)
        if not title then return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. label .. "|r") end
        return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. label .. ": |r" .. Palette.yellow .. title .. "|r")
    end

    -- Whether the text names this rank as the game does ("Rang 5"), not as
    -- part of a longer number.
    local function NamesRank(text, rank)
        local label = Utils.GameText("PVP_RANK_NUMBER", nil)
        if not label then return false end
        local first, last = text:find(label:format(rank), 1, true)
        return first ~= nil and not text:sub(first - 1, first - 1):find("%d") and not text:sub(last + 1, last + 1):find("%d")
    end

    -- In other languages the line is told by the rank it names: the one just
    -- reached, or the next when the game reports it after the line. Spells
    -- and players with a rank or level in their line are links.
    local function RankInLine(message)
        local rank = tonumber(message:match("^You have reached Rank (%d+)[%.!]?%s*$"))
        if rank or not pvpRank or message:find("|H", 1, true) then return rank end
        if NamesRank(message, pvpRank + 1) then return pvpRank + 1 end
        if pvpRankRoseAt and GetTime() - pvpRankRoseAt <= RANK_RISE_WINDOW_SECONDS and NamesRank(message, pvpRank) then
            return pvpRank
        end
    end

    function api.FormatRankMessage(event, message)
        if not RANK_EVENTS[event] or type(message) ~= "string" then return nil end
        api.RefreshRank()
        local rank = RankInLine(message)
        if not rank then return nil end
        -- A readable line speaks for itself, so no hidden line repeats it.
        -- Each chat window asks in turn, so the rank stays recent for them.
        if not pvpRank or rank >= pvpRank then pvpRank, pvpRankRoseAt = rank, GetTime() end
        for index = #rankRises, 1, -1 do
            if rankRises[index].rank <= rank then table.remove(rankRises, index) end
        end
        return api.FormatRankRise({ rank = rank })
    end

    -- WoW Forever hides "You have learned a new ability: ..." and "You have
    -- unlearned ..." from addons inside battlegrounds, where changing talents
    -- brings a line for each spell, but the spellbook stays readable. The book
    -- is kept as a snapshot; while chat is locked down, each spell that joins
    -- or leaves it is kept a few seconds so ChatCleanerHiddenLines can
    -- rewrite a hidden line with it. Outside lockdown the lines are readable
    -- and style themselves, so the snapshot only follows along.
    local SPELL_CHANGE_WINDOW_SECONDS = 3
    -- A loading screen can rebuild the book (and a battleground can add its
    -- own spells) with no line, so changes this soon after one aren't kept.
    local SPELL_SETTLE_SECONDS = 5
    local knownSpells, knownSpellOrder
    local spellChanges = {}
    local spellsSettleUntil = 0

    -- The spells in the book by id, and their order: the class's, the active
    -- specialization's, the general ones and professions, every rank. Nothing
    -- when the book can't be read.
    local function ReadSpellBook()
        local book, enum = C_SpellBook, Enum
        local bank = enum and enum.SpellBookSpellBank and enum.SpellBookSpellBank.Player
        local spellType = enum and enum.SpellBookItemType and enum.SpellBookItemType.Spell
        if not (book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo
            and book.GetSpellBookItemInfo and bank and spellType) then
            return nil
        end
        local ids, order = {}, {}
        for lineIndex = 1, ReadableNumber(book.GetNumSpellBookSkillLines()) or 0 do
            local line = book.GetSpellBookSkillLineInfo(lineIndex)
            local first = type(line) == "table" and ReadableNumber(line.itemIndexOffset)
            local count = first and ReadableNumber(line.numSpellBookItems)
            if count and not line.shouldHide and line.offSpecID == nil then
                for slot = first + 1, first + count do
                    local info = book.GetSpellBookItemInfo(slot, bank)
                    local id = type(info) == "table" and info.itemType == spellType and not info.isOffSpec
                        and ReadableNumber(info.actionID)
                    if id and not ids[id] then
                        ids[id] = true
                        order[#order + 1] = id
                    end
                end
            end
        end
        if order[1] then return ids, order end
    end

    -- A spell as the game links it in that line: "[Death Mark (Rank 3)]",
    -- "[Parry (Passive)]" or "[Sprint]".
    local function SpellChange(kind, spellID, now)
        local spell = C_Spell
        local name = spell and spell.GetSpellName and ReadableString(spell.GetSpellName(spellID))
        if not name or name == "" then return nil end
        local subtext = spell.GetSpellSubtext and ReadableString(spell.GetSpellSubtext(spellID))
        local text = (subtext and subtext ~= "") and (name .. " (" .. subtext .. ")") or name
        return {
            kind = kind, name = name, time = now,
            display = "|cff71d5ff|Hspell:" .. spellID .. "|h[" .. text .. "]|h|r",
        }
    end

    local function ReadSpells(now)
        local ids, order = ReadSpellBook()
        if not ids then return end
        local before, beforeOrder = knownSpells, knownSpellOrder
        knownSpells, knownSpellOrder = ids, order
        if not before or now < spellsSettleUntil or not Utils.InChatLockdown() then return end

        local learned, learnedNames = {}, {}
        for _, id in ipairs(order) do
            if not before[id] then
                local change = SpellChange("learned", id, now)
                if change then
                    learned[#learned + 1] = change
                    learnedNames[change.name] = true
                end
            end
        end
        -- Unlearned spells first, then learned ones, each in the book's order.
        -- A spell that gives way to a higher rank of itself isn't announced.
        for _, id in ipairs(beforeOrder) do
            if not ids[id] then
                local change = SpellChange("unlearned", id, now)
                if change and not learnedNames[change.name] then spellChanges[#spellChanges + 1] = change end
            end
        end
        for _, change in ipairs(learned) do spellChanges[#spellChanges + 1] = change end
    end

    function api.RefreshSpells()
        local now = GetTime()
        while spellChanges[1] and now - spellChanges[1].time > SPELL_CHANGE_WINDOW_SECONDS do
            table.remove(spellChanges, 1)
        end
        pcall(ReadSpells, now)
    end

    -- Called after a loading screen: the book is read afresh, without lines.
    function api.SettleSpells()
        spellsSettleUntil = GetTime() + SPELL_SETTLE_SECONDS
    end

    -- Recent spells learned or unlearned in lockdown, oldest first:
    -- { kind = "learned" or "unlearned", name, display, time }.
    function api.GetSpellChanges()
        api.RefreshSpells()
        return spellChanges
    end

    function api.FormatSpellChange(change)
        if change.kind == "unlearned" then return UnlearnedLine(change.display) end
        return LearnedLine(change.display)
    end

    -- WoW Forever hides system lines from addons inside battlegrounds, so
    -- "You have joined the queue for Warsong Gulch." asked for from there
    -- can't be read, and "You are no longer queued." never names its queue.
    -- The queues stay readable: each one that starts or ends is noted with
    -- its battleground, so its line can be named.
    local queueStates

    -- Each queue slot's status ("none", "queued", "confirm", "active") and
    -- battleground name; either is nil while the game hides it.
    local function ReadQueues()
        local states = {}
        if type(GetBattlefieldStatus) ~= "function" then return states end
        local count = type(GetMaxBattlefieldID) == "function" and GetMaxBattlefieldID() or MAX_BATTLEFIELD_QUEUES or 3
        count = ReadableNumber(count) or 0
        for index = 1, count do
            local ok, status, name = pcall(GetBattlefieldStatus, index)
            status = ok and ReadableString(status)
            if status then
                states[index] = { status = status, name = ReadableString(name) }
            else
                -- While the game hides it, the slot keeps its last known state.
                states[index] = queueStates and queueStates[index]
            end
        end
        return states
    end

    function api.RefreshQueues()
        local now = GetTime()
        while queueChanges[1] and now - queueChanges[1].time > QUEUE_CHANGE_WINDOW_SECONDS do
            table.remove(queueChanges, 1)
        end

        local states = ReadQueues()
        if queueStates then
            for index, state in pairs(states) do
                local was = queueStates[index] and queueStates[index].status
                if state.status == "queued" and was == "none" and state.name then
                    queueChanges[#queueChanges + 1] = {
                        kind = "joined", name = state.name, time = now, window = SAME_MOMENT_SECONDS,
                    }
                elseif state.status == "none" and (was == "queued" or was == "confirm") then
                    queueChanges[#queueChanges + 1] = {
                        kind = "left", name = queueStates[index].name, time = now, window = LEAVE_LINE_SECONDS,
                    }
                end
            end
        end
        queueStates = states
    end

    -- Recent queue changes, oldest first: { kind = "joined" or "left", name,
    -- time, window }, where window is how long before the change its line
    -- can come.
    function api.GetQueueChanges()
        api.RefreshQueues()
        return queueChanges
    end

    function api.FormatQueueChange(change)
        if change.kind == "joined" then return JoinedQueueText(change.name) end
        return LeftQueueText(change.name)
    end

    function api.FormatAppearanceCollectionMessage(event, message, plainText)
        if event ~= "CHAT_MSG_SYSTEM" or not Carpenter.Client.isMainline then return nil end
        if not message or type(message) ~= "string" then return nil end
        plainText = (type(plainText) == "string" and plainText) or message

        local appearance = plainText:match("^%s*(.-)%s+has been added to your appearance collection%.?%s*$")
        if not appearance or appearance == "" then return nil end

        local itemLink = GetItemLinkFromMessage(message)
        local display
        if itemLink then
            itemLink = itemLink:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            display = Palette.transmog .. itemLink .. "|r"
        else
            display = Palette.transmog .. CleanPunctuation(StripBrackets(appearance)) .. "|r"
        end

        return SpaceBeforeX(PREFIX_PLUS .. Palette.white .. T("CHAT_APPEARANCE_LABEL") .. " |r" .. display)
    end

    -- "[You died.]" is the game's Death Recap link. It reads "You died" in red,
    -- as other deaths do, and still opens the recap when clicked.
    function api.FormatOwnDeath(recapID)
        local text = Utils.GameText("DEATH_RECAP_TEXT", "You died."):gsub("%.%s*$", "")
        if recapID then
            return Palette.red .. "|Hdeath:" .. recapID .. "|h" .. text .. "|h|r"
        end
        return Palette.red .. text .. "|r"
    end

    -- The hidden "[You died.]" line rewritten: the latest recap's link when the
    -- game gives it, else the words alone.
    function api.OwnDeathLine()
        local recapID
        if C_DeathRecap and C_DeathRecap.GetRecapLink then
            local ok, link = pcall(C_DeathRecap.GetRecapLink)
            if ok and ReadableString(link) then
                recapID = link:match("|Hdeath:(%d+)|h")
            end
        end
        return api.FormatOwnDeath(recapID)
    end

    return api
end
