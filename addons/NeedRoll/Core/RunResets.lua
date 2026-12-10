-- Resets the group leader tells the group about, for the run tracker (Core/Runs.lua, rule 2).
-- WoW: Forever writes the game's reset line ("<place> has been reset.") for the group leader
-- alone, so the other members never learn their dungeon was reset: walking back in continues the
-- old run. Their own NeedRoll tells a reset by a boss dying again (Runs.lua, rule 5), which needs
-- nobody else's addons. This file adds what the leader's addons say, when they say it:
--   * Nova Instance Tracker (NIT), which far more players run than NeedRoll. A leader's NIT
--     tells its group each reset line it sees (only a leader's does), on the addon prefix "NIT".
--   * NeedRoll's own message: a leader's NeedRoll tells its group each reset line, with the
--     place's map ID, which is the same in every client language. It goes only while the
--     leader's Run tracking is on, Share drops on or off (Settings' Share drops tip says so).
-- Heard from the group's leader, either closes the runs at that place but the one the player is
-- in, as the reset line does, Run tracking on or off. Messages from anyone else are ignored.
local _, ns = ...

local Runs = ns.Runs
local AddonMessages = ns.AddonMessages
local Plain = ns.Plain
local LibDeflate = LibStub("LibDeflate")

-- The chat types that reach the whole group; a reset heard anywhere else isn't the group's.
local GROUP_CHATS = { PARTY = true, RAID = true, INSTANCE_CHAT = true }

-- Whether `sender`, an addon message's ("Ann Smith", or "Ann Smith-Realm"), leads the player's
-- group. WoW: Forever's senders carry a character's whole name, which Runs:UnitWholeName gives
-- for each member. The player's own messages are left out by the caller.
local function IsGroupLeader(sender)
    local name = Ambiguate(sender, "none")
    local prefix, count = "party", 4
    if IsInRaid() then prefix, count = "raid", 40 end
    for i = 1, count do
        local unit = prefix .. i
        if Runs:UnitWholeName(unit) == name then return Plain(UnitIsGroupLeader(unit)) == true end
    end
    return false
end

-- Whether a message on `chatType` from `sender` can be the leader's news of a reset: sent to the
-- group by its leader, someone other than the player, with the run records loaded.
local function IsFromLeader(chatType, sender)
    if not (ns.db and GROUP_CHATS[chatType] and sender) then return false end
    return not ns.Drops:IsMe(sender) and IsGroupLeader(sender)
end

-- Nova Instance Tracker's message ------------------------------------------------
-- NIT's leader sends one of these for a reset line of the game's, a successful reset or one that
-- failed because a player was still inside (which on WoW: Forever still resets the place for
-- those outside): "<command> <NIT's version> <the place's name in the leader's language>".
local NIT_PREFIX = "NIT"
local NIT_RESET_COMMANDS = { instanceReset = true, instanceResetNoMsg = true, instanceResetOther = true }

-- AceComm, which NIT sends with, puts a control byte before a message that is one of several
-- parts (\001 to \003) or that starts with such a byte itself (\004, taken off as it arrives).
-- A reset message is short, so it is always one part.
local ACE_COMM_ESCAPE = "\004"

-- Inside a string AceSerializer-3.0 writes a byte up to 32 (a control byte or the space) as "~"
-- and that byte + 64, and these four characters as these escapes.
local SERIALIZER_ESCAPES = { ["~z"] = "\030", ["~{"] = "\127", ["~|"] = "~", ["~}"] = "^" }

local function UnescapeSerialized(escape)
    return SERIALIZER_ESCAPES[escape] or string.char(escape:byte(2) - 64)
end

-- The one string AceSerializer-3.0 wrote as "^1^S<the string, escaped>^^" (NIT serializes a
-- single string), or nil for anything else. AceSerializer leaves out control bytes and spaces
-- as it reads, so this does too.
local function DeserializeString(serialized)
    local escaped = serialized:gsub("[%c ]", ""):match("^%^1%^S([^%^]*)%^%^$")
    return escaped and (escaped:gsub("~.", UnescapeSerialized))
end

-- NIT's message `text` as it arrived: its command and the place's name, or nil when it can't be
-- read. NIT packs it as AceSerializer-3.0 text, compressed with LibDeflate and encoded for the
-- addon channel: this undoes the three in turn. Run under pcall: a message made up to break
-- the decoder only fails to read.
local function ReadNitMessage(text)
    if text:sub(1, 1) == ACE_COMM_ESCAPE then text = text:sub(2) end
    if text:find("^[\001-\009]") then return nil end
    local compressed = LibDeflate:DecodeForWoWAddonChannel(text)
    local serialized = compressed and LibDeflate:DecompressDeflate(compressed)
    local message = serialized and DeserializeString(serialized)
    if not message then return nil end
    local command, instanceName = message:match("^(%S+) %S+ (.+)$")
    return command, instanceName
end

local function HearNitMessage(text)
    local isRead, command, instanceName = pcall(ReadNitMessage, text)
    if not (isRead and NIT_RESET_COMMANDS[command]) then return end
    Runs:CloseReset(instanceName)
end

-- NeedRoll's message ---------------------------------------------------------------
-- A leader's NeedRoll sends one for each reset line, to the group, on NeedRoll's prefix:
--     I1:<map ID, 0 when not known>:<the place's name in the leader's language>
-- I1 is the format's version. Copies that don't know it ignore it, and Core/Drops.lua leaves its
-- letter out of the drop formats it watches for newer versions (Drops' FORMATS). It goes at once
-- rather than through the drop outbox: one message for each reset, sent by the leader alone.
-- A copy that doesn't know the map ID (no run there) sends 0 and readers go by the name.
local RESET_VERSION = "I1"
local NAME_MAX = 200 -- bytes of the place's name sent; an addon message holds 255

-- Sends `text` to the group now. A lockdown (boss fights and the like) or the game's "later"
-- holds it RETRY seconds, once; a message that can't go then is dropped, as is a throttled one.
local function SendToGroup(text, isRetry)
    local function RetryOnce()
        if not isRetry then C_Timer.After(AddonMessages.RETRY, function() SendToGroup(text, true) end) end
    end
    if AddonMessages:WaitsOnLockdown() then return RetryOnce() end
    local groupChat = AddonMessages.GroupChat()
    if not groupChat then return end
    local _, refusal = AddonMessages:Send(text, groupChat)
    if refusal == "later" then RetryOnce() end
end

-- The game's reset line, heard by the group's leader: the group hears of it, while Run tracking
-- is on. A player who turned Run tracking off sends nothing for it.
local function TellGroup(instanceName, mapID)
    if not (Runs:IsOn() and IsInGroup() and Plain(UnitIsGroupLeader("player"))) then return end
    SendToGroup(("%s:%d:%s"):format(RESET_VERSION, mapID or 0, ns.CutToBytes(instanceName, NAME_MAX)))
end

Runs:OnResetLine(TellGroup)

local function HearResetMessage(text)
    local mapID, instanceName = text:match("^" .. RESET_VERSION .. ":(%d+):(.*)$")
    mapID = tonumber(mapID)
    if not mapID or (mapID == 0 and instanceName == "") then return end
    Runs:CloseReset(instanceName, mapID ~= 0 and mapID or nil)
end

-- NIT's messages and NeedRoll's I1, from the group's leader. Everything else on the two prefixes
-- (NIT's other news, NeedRoll's drops and version) is left to the code that reads it, before the
-- group's names are looked through.
ns:On("CHAT_MSG_ADDON", function(prefix, text, chatType, sender)
    prefix, text, chatType, sender = Plain(prefix), Plain(text), Plain(chatType), Plain(sender)
    if type(text) ~= "string" then return end
    local isNit = prefix == NIT_PREFIX
    local isNeedRollReset = prefix == AddonMessages.PREFIX and text:find("^" .. RESET_VERSION .. ":") ~= nil
    if not (isNit or isNeedRollReset) or not IsFromLeader(chatType, sender) then return end
    if isNit then
        HearNitMessage(text)
    else
        HearResetMessage(text)
    end
end)

-- The game passes an addon prefix's messages to addons only once one has registered it; NIT
-- registers its own, and this registers it too for a player without NIT.
ns:On("PLAYER_LOGIN", function()
    C_ChatInfo.RegisterAddonMessagePrefix(NIT_PREFIX)
end)
