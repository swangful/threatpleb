-- ThreatPleb: tank threat on nameplates for OctoWoW (1.12, Lua 5.0)
-- Aggro holder per plate needs SuperWoW. Percentages come from the server
-- (same request TWThreat uses) and need a party or raid.

local WARN = 80          -- challenger % of your threat that turns a plate orange
local INTERVAL = 0.5     -- seconds between server requests
local FRESH = 3          -- seconds before server numbers are considered stale
local BORDER = "Interface\\Tooltips\\Nameplate-Border"

local COLORS = {
  safe = { 0.1, 0.8, 0.2 },   -- yours
  warn = { 1.0, 0.55, 0.0 },  -- yours, someone is catching up
  lost = { 0.9, 0.1, 0.9 },   -- on someone else
}

local plates = {}
local targetList, targetStamp = {}, 0  -- name -> {tank, perc}, for targetGUID
local targetOwner = nil
local mobs, mobStamp = {}, 0           -- guid -> {name, perc}, mobs you tank
local test, debugOn = false, false
local seen = 0
local sent, received = 0, 0

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ThreatPleb:|r " .. msg)
end

local function GUID(unit)
  local exists, guid = UnitExists(unit)
  if exists then return guid end
end

---------------------------------------------------------------- server data
local function Split(str, sep)
  local t = {}
  for part in string.gfind(str, "([^" .. sep .. "]+)") do table.insert(t, part) end
  return t
end

local function Body(msg, tag)
  local s, e = string.find(msg, tag, 1, true)
  if not s then return nil end
  local body = string.sub(msg, e + 1)
  local hash = string.find(body, "#", 1, true)
  if hash then body = string.sub(body, 1, hash - 1) end
  return body
end

local function ParsePacket(msg)
  local body = Body(msg, "TWTv4=")   -- name:tank:threat:perc:melee;...
  if body then
    targetList = {}
    for _, entry in ipairs(Split(body, ";")) do
      local p = Split(entry, ":")
      if p[4] then targetList[p[1]] = { tank = p[2] == "1", perc = tonumber(p[4]) or 0 } end
    end
    targetStamp, targetOwner = GetTime(), GUID("target")
  end
  body = Body(msg, "TMTv1=")         -- creature:guid:name:perc;...
  if body then
    mobs = {}
    for _, entry in ipairs(Split(body, ";")) do
      local p = Split(entry, ":")
      if p[4] then mobs[p[2]] = { name = p[3], perc = tonumber(p[4]) or 0 } end
    end
    mobStamp = GetTime()
  end
end

local function Request()
  local channel
  if GetNumRaidMembers() > 0 then channel = "RAID"
  elseif GetNumPartyMembers() > 0 then channel = "PARTY" end
  if not channel or not UnitAffectingCombat("player") then return end
  if not UnitExists("target") or UnitIsPlayer("target") then return end
  sent = sent + 1
  SendAddonMessage("TWT_UDTSv4_TM", "limit=10", channel)
end

---------------------------------------------------------------- per mob state
-- returns color key and label, or nil to leave the plate alone
local function Evaluate(guid)
  if not guid or not UnitExists(guid) then return nil end
  if UnitIsPlayer(guid) or UnitIsFriend("player", guid) then return nil end
  if not UnitAffectingCombat(guid) or not UnitAffectingCombat("player") then return nil end

  local me = UnitName("player")
  local tot = guid .. "target"
  local holder = UnitExists(tot) and UnitName(tot) or nil

  local list
  if (guid == targetOwner or guid == "target") and GetTime() - targetStamp < FRESH then list = targetList end
  local mob
  if GetTime() - mobStamp < FRESH then mob = mobs[guid] end

  local mine
  if holder then mine = holder == me
  elseif list and list[me] then mine = list[me].tank
  elseif mob then mine = true
  else return nil end

  if not mine then
    local label = holder or "LOST"
    if list and list[me] then label = label .. "  you " .. list[me].perc .. "%" end
    return "lost", label
  end

  -- yours: find the closest challenger
  local perc, name
  if list then
    for n, d in pairs(list) do
      if n ~= me and not d.tank and (not perc or d.perc > perc) then perc, name = d.perc, n end
    end
  end
  if not perc and mob and mob.name ~= me then perc, name = mob.perc, mob.name end

  if not perc then return "safe", "" end
  local key = perc >= WARN and "warn" or "safe"
  return key, perc .. "% " .. name
end

---------------------------------------------------------------- nameplates
local function IsPlate(frame)
  local t = frame:GetObjectType()
  if t ~= "Button" and t ~= "Frame" then return false end
  if frame.nameplate then return true end  -- pfUI blanks the Blizzard border
  local region = frame:GetRegions()
  return region and region.GetTexture and region:GetTexture() == BORDER
end

local function HealthBar(plate)
  -- pfUI draws its own bar over the Blizzard one
  if plate.nameplate and plate.nameplate.health then return plate.nameplate.health end
  local bar = plate:GetChildren()
  return bar
end

local function Restore(data)
  if data.orig then
    data.bar:SetStatusBarColor(unpack(data.orig))
    data.orig, data.set = nil, nil
  end
end

local function Paint(data, color)
  local bar = data.bar
  local r, g, b = bar:GetStatusBarColor()
  local s = data.set
  -- if the color is not the one we set, the client or another addon set it
  if not s or math.abs(r - s[1]) > 0.02 or math.abs(g - s[2]) > 0.02 or math.abs(b - s[3]) > 0.02 then
    data.orig = { r, g, b }
  end
  bar:SetStatusBarColor(color[1], color[2], color[3])
  data.set = color
end

local function Update(plate, data)
  local key, label
  if test then
    local keys = { "safe", "warn", "lost" }
    local labels = { "45% Healer", "92% Mage", "Priest  you 70%" }
    local i = data.id - math.floor((data.id - 1) / 3) * 3
    key, label = keys[i], labels[i]
  elseif SUPERWOW_VERSION then
    key, label = Evaluate(plate:GetName(1))
  elseif UnitExists("target") and plate:GetAlpha() > 0.99 then
    -- without SuperWoW only the current target can be identified
    key, label = Evaluate("target")
  end

  if not key then
    Restore(data)
    data.text:Hide()
    return
  end
  local c = COLORS[key]
  Paint(data, c)
  data.text:SetText(label)
  data.text:SetTextColor(c[1], c[2], c[3])
  data.text:Show()
end

local function Scan()
  local children = { WorldFrame:GetChildren() }
  for _, frame in ipairs(children) do
    if not plates[frame] and IsPlate(frame) then
      seen = seen + 1
      local holder = CreateFrame("Frame", nil, frame)
      holder:SetAllPoints(frame)
      holder:SetFrameLevel(frame:GetFrameLevel() + 10)
      local text = holder:CreateFontString(nil, "OVERLAY")
      text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
      text:SetPoint("BOTTOM", frame, "TOP", 0, 2)
      plates[frame] = { id = seen, bar = HealthBar(frame), text = text }
    end
  end
end

---------------------------------------------------------------- driver
local driver = CreateFrame("Frame")
driver:RegisterEvent("CHAT_MSG_ADDON")
driver:SetScript("OnEvent", function()
  local msg = arg2
  if not msg then return end
  if string.find(msg, "TWTv4=", 1, true) or string.find(msg, "TMTv1=", 1, true) then
    received = received + 1
    if debugOn then Print(msg) end
    ParsePacket(msg)
  end
end)

local sinceRequest, sinceUpdate = 0, 0
driver:SetScript("OnUpdate", function()
  sinceRequest = sinceRequest + arg1
  sinceUpdate = sinceUpdate + arg1
  if sinceRequest >= INTERVAL then
    sinceRequest = 0
    Request()
  end
  if sinceUpdate >= 0.1 then
    sinceUpdate = 0
    Scan()
    for plate, data in pairs(plates) do
      if plate:IsShown() then
        Update(plate, data)
      else
        -- plates get recycled for other mobs
        Restore(data)
        data.text:Hide()
      end
    end
  end
end)

SLASH_OCTOTHREAT1 = "/ot"
SlashCmdList["OCTOTHREAT"] = function(cmd)
  if cmd == "test" then
    test = not test
    Print("test mode " .. (test and "on" or "off"))
  elseif cmd == "debug" then
    debugOn = not debugOn
    Print("debug " .. (debugOn and "on" or "off"))
  else
    Print("SuperWoW: " .. (SUPERWOW_VERSION and tostring(SUPERWOW_VERSION) or "NOT FOUND (target only)"))
    local group = GetNumRaidMembers() > 0 and "raid" or (GetNumPartyMembers() > 0 and "party" or "NONE (no percentages solo)")
    Print("group: " .. group .. ", plates found: " .. seen)
    Print("threat requests sent: " .. sent .. ", server replies: " .. received)
    Print("/ot test - preview colors, /ot debug - show server packets")
  end
end
