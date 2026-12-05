#!/usr/bin/env lua
-- Checks Bindings.xml against what the game needs: a section and a translated
-- name for every binding, and the function each key calls, or the secure
-- button it clicks, on every client.

local repo = arg and arg[1] or "."
if repo:sub(-1) == "/" then repo = repo:sub(1, -2) end

local TOCS = { "Carpenter.toc", "Carpenter_Camelot.toc", "Carpenter_TBC.toc", "Carpenter_Vanilla.toc" }

local function read(path)
    local file = assert(io.open(repo .. "/" .. path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end

-- Just enough of the game to load the file that sets the names.
SlashCmdList = {}
floor = math.floor
CarpenterDB = {}
Carpenter = { Client = { isMainline = true } }
function CreateFrame()
    local frame = {}
    function frame:RegisterEvent() end
    function frame:UnregisterEvent() end
    function frame:SetScript() end
    return frame
end

local L = { ADDON_NAME = "Carpenter", OPTION_EXPLORER_MODE = "Entdeckermodus" }
assert(loadfile(repo .. "/Core/Carpenter.lua"))("Carpenter", { Private = {}, L = L })

assert(BINDING_HEADER_CARPENTER == "Carpenter", "the Keybindings section should be called Carpenter")
assert(BINDING_NAME_CARPENTER_EXPLORER_MODE == "Entdeckermodus", "the Explorer Mode key should use the translated option name")

local function ClientLoads(toc, test)
    for line in read(toc):gmatch("[^\r\n]+") do
        local path = line:gsub("\\", "/")
        if path:match("%.lua$") and test(read(path)) then
            return true
        end
    end
    return false
end

local function IsDefinedOnClient(toc, functionName)
    return ClientLoads(toc, function(source) return source:find("function " .. functionName .. "(", 1, true) ~= nil end)
end

-- A CLICK binding presses a secure button by its global name.
local function MakesButtonOnClient(toc, buttonName)
    return ClientLoads(toc, function(source)
        return source:find('"' .. buttonName .. '"', 1, true) ~= nil
            and source:find('"SecureActionButtonTemplate"', 1, true) ~= nil
    end)
end

local source = read("Bindings.xml")
local count = 0
for name, category, body in source:gmatch('<Binding name="([%w_]+)" category="([%w_]+)">(.-)</Binding>') do
    count = count + 1
    assert(category == "BINDING_HEADER_CARPENTER", name .. " should be in the Carpenter section")
    assert(type(_G["BINDING_NAME_" .. name]) == "string", name .. " has no name in the Keybindings list")

    local functionName = body:match("([%a_][%w_]*)%(%)")
    assert(functionName, name .. " should call a global function")
    for _, toc in ipairs(TOCS) do
        assert(IsDefinedOnClient(toc, functionName), toc .. " doesn't load " .. functionName)
    end
end

for name, category in source:gmatch('<Binding name="(CLICK [^"]+)" category="([%w_]+)"/>') do
    count = count + 1
    assert(category == "BINDING_HEADER_CARPENTER", name .. " should be in the Carpenter section")
    assert(type(_G["BINDING_NAME_" .. name]) == "string", name .. " has no name in the Keybindings list")

    local buttonName = name:match("^CLICK ([%a_][%w_]*):%a+Button$")
    assert(buttonName, name .. " should click a named button")
    for _, toc in ipairs(TOCS) do
        assert(MakesButtonOnClient(toc, buttonName), toc .. " doesn't make " .. buttonName)
    end
end

local _, declared = source:gsub("<Binding ", "")
assert(count > 0 and count == declared, "every binding in Bindings.xml should be checked, got " .. count .. " of " .. declared)

print("keybindings fixtures: passed")
