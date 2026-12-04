-- QuestMatch: when someone links a quest in chat, put a green (1) right
-- after the link if that quest is also in your quest log.

local MARK = " |cff33ff33(1)|r"

local function IsSecret(v) return issecretvalue and issecretvalue(v) end

---------------------------------------------------------------------------
-- Is the quest in my log? (C_QuestLog first, old API as fallback)
---------------------------------------------------------------------------
local inLog = {}          -- questID -> true, rebuilt when the log changes

local function RebuildLog()
    wipe(inLog)
    local n
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries then
        n = C_QuestLog.GetNumQuestLogEntries()
        for i = 1, n or 0 do
            local info = C_QuestLog.GetInfo and C_QuestLog.GetInfo(i)
            if info and not info.isHeader and info.questID then inLog[info.questID] = true end
        end
    end
    if GetNumQuestLogEntries and GetQuestLogTitle then
        n = GetNumQuestLogEntries()
        for i = 1, n or 0 do
            local _, _, _, isHeader, _, _, _, questID = GetQuestLogTitle(i)
            if not isHeader and questID then inLog[questID] = true end
        end
    end
end

local function HaveQuest(id)
    if inLog[id] then return true end
    if C_QuestLog then
        if C_QuestLog.IsOnQuest then
            local ok, v = pcall(C_QuestLog.IsOnQuest, id)
            if ok and v and not IsSecret(v) then return true end
        end
        if C_QuestLog.GetLogIndexForQuestID then
            local ok, v = pcall(C_QuestLog.GetLogIndexForQuestID, id)
            if ok and v and not IsSecret(v) and v > 0 then return true end
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Rewrite the message: "...|Hquest:123:20|h[Name]|h|r" -> "... (1)"
---------------------------------------------------------------------------
local function Decorate(msg)
    local out, pos = {}, 1
    while true do
        local s, e, id = msg:find("|Hquest:(%d+)[^|]*|h.-|h", pos)
        if not s then break end
        if msg:sub(e + 1, e + 2) == "|r" then e = e + 2 end   -- keep colour closing inside
        out[#out + 1] = msg:sub(pos, e)
        if HaveQuest(tonumber(id)) and msg:sub(e + 1, e + #MARK) ~= MARK then
            out[#out + 1] = MARK
        end
        pos = e + 1
    end
    if pos == 1 then return nil end
    out[#out + 1] = msg:sub(pos)
    return table.concat(out)
end

-- Each chat frame runs the filter; cache by line ID so we work once per line.
local lastLine, lastResult

local function Filter(_, _, msg, ...)
    if type(msg) ~= "string" or IsSecret(msg) or not msg:find("|Hquest:", 1, true) then
        return false
    end
    local lineID = select(10, ...)
    local newMsg
    if lineID and lineID == lastLine then
        newMsg = lastResult
    else
        newMsg = Decorate(msg)
        lastLine, lastResult = lineID, newMsg
    end
    if newMsg then return false, newMsg, ... end
    return false
end

local AddFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
for _, ev in ipairs({
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
    "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
    "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
    "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
    "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
    "CHAT_MSG_CHANNEL",
}) do
    pcall(AddFilter, ev, Filter)
end

local f = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_LOGIN", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED" }) do
    pcall(f.RegisterEvent, f, ev)
end
f:SetScript("OnEvent", function() RebuildLog(); lastLine = nil end)
