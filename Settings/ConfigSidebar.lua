--[[ Carpenter - Config sidebar helpers ]]
local _, ns = ...
ns.Private = ns.Private or {}

local Sidebar = ns.Private.ConfigSidebar or {}
ns.Private.ConfigSidebar = Sidebar

function Sidebar.GetSmartMacroPreviewOrder()
    local client = Carpenter and Carpenter.Client
    if client and (client.isClassic or client.isForever) then
        return { "Food", "WellFed", "Water", "Pot", "Mana", "Band" }
    end
    return { "Food", "WellFed", "Water", "Pot", "Mana" }
end

function Sidebar.Create(context)
    context = context or {}
    local frame = context.Frame
    local L = context.L or {}
    local LightGrey = context.LightGrey or "|cffaaaaaa"
    local LighterCream = context.LighterCream or "|cffffff99"
    local COVER_FADE_MASK_PATH = context.CoverFadeMaskPath
    local UpdateReloadButton = context.UpdateReloadButton or function() end

    -- =========================
    -- Persistent Sidebar
    -- =========================
    local sidebar = CreateFrame("Frame", nil, frame)
    sidebar:SetSize(240, 0)
    sidebar:SetPoint("TOPRIGHT", -10, -60)
    sidebar:SetPoint("BOTTOMRIGHT", -10, 10)

    -- Sidebar spacing: same gap between image, description, "Requires a UI reload", and extra content
    local SIDE_GAP = 16

    -- Image Container
    local sideImage = sidebar:CreateTexture(nil, "ARTWORK")
    sideImage:SetSize(200, 200)
    sideImage:SetPoint("TOP", sidebar, "TOP", 0, -SIDE_GAP)
    sideImage:Hide()

    if sidebar.CreateMaskTexture and sideImage.AddMaskTexture then
        local sideImageMask = sidebar:CreateMaskTexture()
        sideImageMask:SetTexture(COVER_FADE_MASK_PATH)
        sideImageMask:SetAllPoints(sideImage)
        sideImage:AddMaskTexture(sideImageMask)
    end

    -- Sidebar: only the default (nothing hovered) text is centered; hovered options are top-to-bottom, left-aligned.
    local SIDE_PLACEHOLDER = LightGrey .. (L.SIDEBAR_PLACEHOLDER or "Hover over an option to see what it does and how to tune it.")
    local sideDesc = sidebar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sideDesc:SetSize(200, 0)
    sideDesc:SetPoint("CENTER", sidebar, "CENTER", 0, 0)
    sideDesc:SetJustifyH("CENTER")
    sideDesc:SetJustifyV("MIDDLE")
    sideDesc:SetSpacing(4)
    sideDesc:SetTextColor(0.67, 0.67, 0.67, 1)
    sideDesc:SetWordWrap(true)
    sideDesc:SetText(SIDE_PLACEHOLDER)

    local sideReloadHint = sidebar:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sideReloadHint:SetPoint("BOTTOMRIGHT", sidebar, "BOTTOMRIGHT", -20, SIDE_GAP)
    sideReloadHint:SetJustifyH("RIGHT")
    sideReloadHint:SetText(LightGrey .. (L.REQUIRES_RELOAD or "Requires a UI reload") .. "|r")
    sideReloadHint:SetWordWrap(true)
    sideReloadHint:SetWidth(200)
    sideReloadHint:Hide()

    local sideContent = CreateFrame("Frame", "CP_SidebarContent", sidebar)
    sideContent:SetSize(210, 120)
    sideContent:Hide()

    local HideAllSideContent

    -- A frame of an option's own in the image's place, like the Farm List's
    -- text box. Any other option's sidebar puts it away.
    local sidePanel

    local function HideSidePanel()
        if sidePanel then sidePanel:Hide() end
        sidePanel = nil
    end

    local function ShowSideContent()
        HideAllSideContent()
        sideContent:ClearAllPoints()
        sideContent:SetPoint("TOPLEFT", sideDesc, "BOTTOMLEFT", 0, -SIDE_GAP)
        sideContent:Show()
    end

    local function SetCheckboxLabel(checkbox, label)
        local text = checkbox and _G[checkbox:GetName() .. "Text"]
        if not text then return end
        text:SetText(label)
        text:SetFontObject("GameFontHighlight")
        text:SetTextColor(0.67, 0.67, 0.67, 1)
    end

    local function SetSidebarDefault()
        HideSidePanel()
        sideImage:Hide()
        sideDesc:ClearAllPoints()
        sideDesc:SetSize(200, 0)
        sideDesc:SetPoint("CENTER", sidebar, "CENTER", 0, 0)
        sideDesc:SetJustifyH("CENTER")
        sideDesc:SetJustifyV("MIDDLE")
        sideDesc:SetText(SIDE_PLACEHOLDER)
        sideReloadHint:Hide()
        sideContent:Hide()
    end

    local function ToggleSideImage(path)
        HideSidePanel()
        sideDesc:ClearAllPoints()
        sideDesc:SetJustifyH("LEFT")
        sideDesc:SetJustifyV("TOP")
        sideDesc:SetSize(200, 0)

        if path then
            sideImage:SetTexture(path)
            sideImage:Show()
            sideDesc:SetPoint("TOPLEFT", sideImage, "BOTTOMLEFT", 0, -SIDE_GAP)
        else
            sideImage:Hide()
            sideDesc:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 20, -SIDE_GAP)
        end
    end

    -- Shows panel where the image goes, with the description below it. Call
    -- after the option's description is set.
    local function ShowSidePanel(panel)
        ToggleSideImage(nil)
        sidePanel = panel
        panel:ClearAllPoints()
        panel:SetPoint("TOP", sidebar, "TOP", 0, -SIDE_GAP)
        panel:Show()
        sideDesc:ClearAllPoints()
        sideDesc:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, -SIDE_GAP)
    end

    -- =========================
    -- Side Content Logic (Trinkets/Macros/Filters/Junk)
    -- =========================

    HideAllSideContent = function()
        if _G["CP_CarrotSlotLabel"] then
            _G["CP_CarrotSlotLabel"]:Hide()
            _G["CP_CarrotSlot_13"]:Hide()
            _G["CP_CarrotSlot_14"]:Hide()
        end
        if _G["CP_Preview_Food"] then
            for _, n in ipairs({ "Food", "WellFed", "Water", "Pot", "Mana", "Band" }) do
                if _G["CP_Preview_" .. n] then _G["CP_Preview_" .. n]:Hide() end
            end
        end
        if _G["CP_PoisonPreview_Instant"] then
            for _, n in ipairs({ "Instant", "Crippling", "Tea" }) do
                if _G["CP_PoisonPreview_" .. n] then _G["CP_PoisonPreview_" .. n]:Hide() end
            end
        end
        for _, slot in ipairs({ 13, 14 }) do
            if _G["CP_TrinketPreview_" .. slot] then _G["CP_TrinketPreview_" .. slot]:Hide() end
        end
        local filters = { "CP_Filter_TradeBots", "CP_Filter_Gambling", "CP_Filter_Duplicates" }
        for _, name in ipairs(filters) do
            if _G[name] then _G[name]:Hide() end
        end
        if _G["CP_WorldMap_POIIcons"] then
            _G["CP_WorldMap_POIIcons"]:Hide()
        end
        if _G["CP_ChatCleaner_EditBoxTexture"] then
            _G["CP_ChatCleaner_EditBoxTexture"]:Hide()
        end
        if _G["CP_PoisonWarning_ScrollingText"] then
            _G["CP_PoisonWarning_ScrollingText"]:Hide()
        end
        if _G["CP_ExplorerMode_CombatFade"] then
            _G["CP_ExplorerMode_CombatFade"]:Hide()
        end
        if _G["CP_HideKeybinds_Short"] then
            _G["CP_HideKeybinds_Short"]:Hide()
        end
        if _G["CP_AutoRepair_GuildFunds"] then
            _G["CP_AutoRepair_GuildFunds"]:Hide()
        end
        if _G["CP_HiddenPageStatus"] then
            _G["CP_HiddenPageStatus"]:Hide()
        end
    end

    local function GetSmartMacroPreviewOrder()
        return Sidebar.GetSmartMacroPreviewOrder()
    end

    local function StyleMacroPreviewButton(button, iconTexture)
        local icon = button:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 4, -4)
        icon:SetPoint("BOTTOMRIGHT", -4, 4)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetTexture(iconTexture)
        button.icon = icon

        local shade = button:CreateTexture(nil, "BORDER")
        shade:SetAllPoints(icon)
        shade:SetTexture("Interface\\BUTTONS\\WHITE8X8")
        shade:SetVertexColor(0, 0, 0, 0.18)
        button.shade = shade

        local border = button:CreateTexture(nil, "OVERLAY")
        border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
        border:SetPoint("TOPLEFT", button, "TOPLEFT", -8, 8)
        border:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 8, -8)
        button.border = border

        local hover = button:CreateTexture(nil, "HIGHLIGHT")
        hover:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
        hover:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 0, 0)
        hover:SetTexture("Interface\\BUTTONS\\WHITE8X8")
        hover:SetVertexColor(1, 1, 1, 0.16)
        button:SetHighlightTexture(hover)
    end

    local function ShowCarrotSlots()
        ShowSideContent()
        if not _G["CP_CarrotSlotLabel"] then
            local l = sideContent:CreateFontString("CP_CarrotSlotLabel", "OVERLAY", "GameFontHighlight")
            l:SetPoint("TOPLEFT", 0, 0)
            l:SetText(L.EQUIP_TO_SLOT or "Equip to Slot:")
            l:SetTextColor(0.67, 0.67, 0.67, 1)
            local function CreateSlotBtn(slot, name)
                local btn = CreateFrame("CheckButton", "CP_CarrotSlot_" .. slot, sideContent, "UIRadioButtonTemplate")
                btn:SetPoint("TOPLEFT", 0, -(22 * (slot - 12)))
                SetCheckboxLabel(btn, name)
                btn:SetScript("OnClick", function()
                    CarpenterDB.autoCarrotSlot = slot
                    _G["CP_CarrotSlot_13"]:SetChecked(slot == 13)
                    _G["CP_CarrotSlot_14"]:SetChecked(slot == 14)
                    UpdateReloadButton()
                end)
            end
            CreateSlotBtn(13, L.TRINKET_TOP or "Trinket 13 (Top)")
            CreateSlotBtn(14, L.TRINKET_BOTTOM or "Trinket 14 (Bottom)")
        end
        _G["CP_CarrotSlotLabel"]:Show()
        _G["CP_CarrotSlot_13"]:Show()
        _G["CP_CarrotSlot_14"]:Show()
        _G["CP_CarrotSlot_13"]:SetChecked(CarpenterDB.autoCarrotSlot == 13)
        _G["CP_CarrotSlot_14"]:SetChecked(CarpenterDB.autoCarrotSlot == 14)
    end

    local function ShowMacroPreviews()
        ShowSideContent()
        if not _G["CP_Preview_Food"] then
            local icons = { Food = "Interface\\Icons\\Inv_Misc_Food_15", WellFed = "Interface\\Icons\\Inv_Misc_Food_66", Water = "Interface\\Icons\\Inv_Drink_07", Pot =
            "Interface\\Icons\\Inv_Potion_51", Mana = "Interface\\Icons\\Inv_Potion_76", Band =
            "Interface\\Icons\\Inv_Misc_Bandage_08" }
            local order = GetSmartMacroPreviewOrder()
            local labels = { Food = L.FOOD or "Food", WellFed = L.WELL_FED or "Buff", Water = L.WATER or "Water", Pot = L.HEALTH or "Health", Mana = L.MANA or "Mana", Band = L.BANDAGE or "Bandage" }
            local iconSize, spacing, rowGap = 34, 12, 58
            local function CreatePreview(name, labelText, index)
                local p = CreateFrame("Button", "CP_Preview_" .. name, sideContent)
                p:SetSize(iconSize, iconSize)
                local row = math.floor((index - 1) / 3) + 1
                local col = ((index - 1) % 3) + 1
                local rowStartIndex = ((row - 1) * 3) + 1
                local itemsInRow = math.min(3, #order - rowStartIndex + 1)
                local rowWidth = (itemsInRow * iconSize) + ((itemsInRow - 1) * spacing)
                local startX = -(rowWidth / 2) + (iconSize / 2)
                local xOffset = startX + ((col - 1) * (iconSize + spacing))
                p:SetPoint("CENTER", sideContent, "TOP", xOffset, (-iconSize / 2) - ((row - 1) * rowGap))
                StyleMacroPreviewButton(p, icons[name])
                local l = p:CreateFontString(nil, "OVERLAY")
                l:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
                l:SetPoint("TOP", p, "BOTTOM", 0, -4)
                l:SetWidth(44)
                l:SetTextColor(0.67, 0.67, 0.67, 1)
                l:SetText(labelText)
                p:RegisterForDrag("LeftButton")
                p:SetScript("OnDragStart", function()
                    local mName = (name == "Pot") and "CarpenterHP" or "Carpenter" .. name
                    local idx = GetMacroIndexByName(mName)
                    if idx > 0 then PickupMacro(idx) end
                end)
            end
            for i, name in ipairs(order) do CreatePreview(name, labels[name], i) end
        end
        for _, n in ipairs({ "Food", "WellFed", "Water", "Pot", "Mana", "Band" }) do
            if _G["CP_Preview_" .. n] then _G["CP_Preview_" .. n]:Hide() end
        end
        for _, n in ipairs(GetSmartMacroPreviewOrder()) do _G["CP_Preview_" .. n]:Show() end
    end

    local function ShowPoisonMacroPreviews()
        ShowSideContent()
        if not _G["CP_PoisonPreview_Instant"] then
            local teaIcon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(7676))
                or (GetItemIcon and GetItemIcon(7676))
                or "Interface\\Icons\\INV_Drink_Milk_05"
            local poisons = {
                { key = "Instant", label = L.POISON_DAMAGE or "Damage", macro = "CarpenterDamage", icon = "Interface\\Icons\\Ability_Poisons" },
                { key = "Crippling", label = L.POISON_UTILITY or "Utility", macro = "CarpenterUtility", icon = "Interface\\Icons\\Ability_PoisonSting" },
                { key = "Tea", label = L.POISON_TEA or "Tea", macro = "CarpenterTea", icon = teaIcon },
            }
            local iconSize, spacing = 34, 12
            local totalWidth = (#poisons * iconSize) + ((#poisons - 1) * spacing)
            local startX = -(totalWidth / 2) + (iconSize / 2)
            for index, poison in ipairs(poisons) do
                local p = CreateFrame("Button", "CP_PoisonPreview_" .. poison.key, sideContent)
                p:SetSize(iconSize, iconSize)
                p:SetPoint("CENTER", sideContent, "TOP", startX + ((index - 1) * (iconSize + spacing)), -iconSize / 2)
                StyleMacroPreviewButton(p, poison.icon)
                local l = p:CreateFontString(nil, "OVERLAY")
                l:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
                l:SetPoint("TOP", p, "BOTTOM", 0, -4)
                l:SetTextColor(0.67, 0.67, 0.67, 1)
                l:SetText(poison.label)
                p:RegisterForDrag("LeftButton")
                p:SetScript("OnDragStart", function()
                    local idx = GetMacroIndexByName(poison.macro)
                    if idx > 0 then PickupMacro(idx) end
                end)
            end
        end
        for _, n in ipairs({ "Instant", "Crippling", "Tea" }) do
            if _G["CP_PoisonPreview_" .. n] then _G["CP_PoisonPreview_" .. n]:Show() end
        end
    end

    -- The Trinket Drawer's two macros, showing the trinket each slot holds.
    local TRINKET_MACROS = {
        { slot = 13, macro = "CarpenterTrink13", label = L.TRINKET_DRAWER_TOP or "Top" },
        { slot = 14, macro = "CarpenterTrink14", label = L.TRINKET_DRAWER_BOTTOM or "Bottom" },
    }

    local function TrinketPreviewIcon(slot)
        return (GetInventoryItemTexture and GetInventoryItemTexture("player", slot))
            or "Interface\\Icons\\INV_Misc_QuestionMark"
    end

    local function ShowTrinketDrawerPreviews()
        ShowSideContent()
        if not _G["CP_TrinketPreview_13"] then
            local iconSize, spacing = 34, 12
            local totalWidth = (#TRINKET_MACROS * iconSize) + ((#TRINKET_MACROS - 1) * spacing)
            local startX = -(totalWidth / 2) + (iconSize / 2)
            for index, trinket in ipairs(TRINKET_MACROS) do
                local p = CreateFrame("Button", "CP_TrinketPreview_" .. trinket.slot, sideContent)
                p:SetSize(iconSize, iconSize)
                p:SetPoint("CENTER", sideContent, "TOP", startX + ((index - 1) * (iconSize + spacing)), -iconSize / 2)
                StyleMacroPreviewButton(p, TrinketPreviewIcon(trinket.slot))
                local l = p:CreateFontString(nil, "OVERLAY")
                l:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
                l:SetPoint("TOP", p, "BOTTOM", 0, -4)
                l:SetTextColor(0.67, 0.67, 0.67, 1)
                l:SetText(trinket.label)
                p:RegisterForDrag("LeftButton")
                p:SetScript("OnDragStart", function()
                    local idx = GetMacroIndexByName(trinket.macro)
                    if idx > 0 then PickupMacro(idx) end
                end)
            end
        end
        for _, trinket in ipairs(TRINKET_MACROS) do
            local p = _G["CP_TrinketPreview_" .. trinket.slot]
            p.icon:SetTexture(TrinketPreviewIcon(trinket.slot))
            p:Show()
        end
    end

    local function ShowSellJunkOptions()
        ShowSideContent()
    end

    local function ShowAutoRepairOptions()
        ShowSideContent()

        if not _G["CP_AutoRepair_GuildFunds"] then
            local cb = CreateFrame("CheckButton", "CP_AutoRepair_GuildFunds", sideContent, "InterfaceOptionsCheckButtonTemplate")
            cb:SetPoint("TOPLEFT", 0, 0)
            SetCheckboxLabel(cb, L.OPTION_AUTO_REPAIR_GUILD_FUNDS or "Use Guild Funds If Available")
            cb:SetScript("OnClick", function(self)
                if CarpenterDB then
                    CarpenterDB.autoRepairGuildFundsEnabled = self:GetChecked()
                    UpdateReloadButton()
                end
            end)
        end

        local checkbox = _G["CP_AutoRepair_GuildFunds"]
        if checkbox then
            checkbox:Show()
            checkbox:SetChecked(CarpenterDB and CarpenterDB.autoRepairGuildFundsEnabled)
        end
    end

    local function ShowWorldMapOptions()
        ShowSideContent()

        if not _G["CP_WorldMap_POIIcons"] then
            local cb = CreateFrame("CheckButton", "CP_WorldMap_POIIcons", sideContent, "InterfaceOptionsCheckButtonTemplate")
            cb:SetPoint("TOPLEFT", 0, 0)
            SetCheckboxLabel(cb, L.OPTION_WORLD_MAP_POI_ICONS or "Show Map POI Icons")
            cb:SetScript("OnClick", function(self)
                if CarpenterDB then
                    CarpenterDB.worldMapPOIIconsEnabled = self:GetChecked()
                    UpdateReloadButton()
                    if Carpenter_ApplyWorldMapCleanup then
                        Carpenter_ApplyWorldMapCleanup()
                    end
                end
            end)
        end

        local checkbox = _G["CP_WorldMap_POIIcons"]
        if checkbox then
            checkbox:Show()
            checkbox:SetChecked(CarpenterDB and CarpenterDB.worldMapPOIIconsEnabled)
        end
    end

    local function ShowChatCleanerOptions()
        ShowSideContent()

        if not _G["CP_ChatCleaner_EditBoxTexture"] then
            local cb = CreateFrame("CheckButton", "CP_ChatCleaner_EditBoxTexture", sideContent, "InterfaceOptionsCheckButtonTemplate")
            cb:SetPoint("TOPLEFT", 0, 0)
            SetCheckboxLabel(cb, L.OPTION_CHAT_EDIT_BOX_TEXTURE or "Show Input Box Texture")
            cb:SetScript("OnClick", function(self)
                if CarpenterDB then
                    CarpenterDB.chatEditBoxTextureEnabled = self:GetChecked()
                    UpdateReloadButton()
                    if Carpenter_ApplyChatEditBoxTexture then
                        Carpenter_ApplyChatEditBoxTexture()
                    end
                end
            end)
        end

        local checkbox = _G["CP_ChatCleaner_EditBoxTexture"]
        if checkbox then
            checkbox:Show()
            checkbox:SetChecked(CarpenterDB and CarpenterDB.chatEditBoxTextureEnabled)
        end
    end

    local function ShowPoisonWarningOptions()
        ShowSideContent()

        if not _G["CP_PoisonWarning_ScrollingText"] then
            local cb = CreateFrame("CheckButton", "CP_PoisonWarning_ScrollingText", sideContent, "InterfaceOptionsCheckButtonTemplate")
            cb:SetPoint("TOPLEFT", 0, 0)
            SetCheckboxLabel(cb, L.OPTION_POISON_WARNING_SCROLLING_TEXT or "Show as Scrolling Text")
            cb:SetScript("OnClick", function(self)
                if CarpenterDB then
                    CarpenterDB.enchantWarningScrollingTextEnabled = self:GetChecked()
                    UpdateReloadButton()
                end
            end)
        end

        local checkbox = _G["CP_PoisonWarning_ScrollingText"]
        if checkbox then
            checkbox:Show()
            checkbox:SetChecked(CarpenterDB and CarpenterDB.enchantWarningScrollingTextEnabled)
        end
    end

    local function ShowExplorerModeOptions()
        ShowSideContent()

        if not _G["CP_ExplorerMode_CombatFade"] then
            local cb = CreateFrame("CheckButton", "CP_ExplorerMode_CombatFade", sideContent, "InterfaceOptionsCheckButtonTemplate")
            cb:SetPoint("TOPLEFT", 0, 0)
            SetCheckboxLabel(cb, L.OPTION_EXPLORER_MODE_COMBAT_FADE or "Stay Faded in Combat")
            cb:SetScript("OnClick", function(self)
                if CarpenterDB then
                    CarpenterDB.explorerModeCombatFadeEnabled = self:GetChecked()
                    UpdateReloadButton()
                    local explorerMode = ns.Private.ExplorerMode
                    if explorerMode and explorerMode.Refresh then
                        explorerMode.Refresh()
                    end
                end
            end)
        end

        local checkbox = _G["CP_ExplorerMode_CombatFade"]
        if checkbox then
            checkbox:Show()
            checkbox:SetChecked(CarpenterDB and CarpenterDB.explorerModeCombatFadeEnabled)
        end
    end

    local function ShowHideKeybindsOptions()
        ShowSideContent()

        if not _G["CP_HideKeybinds_Short"] then
            local cb = CreateFrame("CheckButton", "CP_HideKeybinds_Short", sideContent, "InterfaceOptionsCheckButtonTemplate")
            cb:SetPoint("TOPLEFT", 0, 0)
            SetCheckboxLabel(cb, L.OPTION_HIDE_KEYBINDS_SHORT or "Shorten Instead of Hiding")
            cb:SetScript("OnClick", function(self)
                if CarpenterDB then
                    CarpenterDB.shortKeybindsEnabled = self:GetChecked()
                    UpdateReloadButton()
                    local hideUIElements = ns.Private.HideUIElements
                    if hideUIElements and hideUIElements.Refresh then
                        hideUIElements.Refresh()
                    end
                end
            end)
        end

        local checkbox = _G["CP_HideKeybinds_Short"]
        if checkbox then
            checkbox:Show()
            checkbox:SetChecked(CarpenterDB and CarpenterDB.shortKeybindsEnabled)
        end
    end

    local function ShowFilterOptions()
        ShowSideContent()
        if not _G["CP_Filter_TradeBots"] then
            local opts = {
                { key = "filterTradeBotsEnabled", name = "CP_Filter_TradeBots", label = L.FILTER_BOT_SPAM or "Bot spam" },
                { key = "filterGamblingEnabled", name = "CP_Filter_Gambling", label = L.FILTER_GAMBLING or "Gambling" },
                { key = "filterDuplicatesEnabled", name = "CP_Filter_Duplicates", label = L.FILTER_DUPLICATES or "Duplicates" },
            }
            for i, opt in ipairs(opts) do
                local cb = CreateFrame("CheckButton", opt.name, sideContent, "InterfaceOptionsCheckButtonTemplate")
                cb:SetPoint("TOPLEFT", 0, -(i - 1) * 24)
                SetCheckboxLabel(cb, opt.label)
                cb:SetScript("OnClick", function(self)
                    if CarpenterDB then
                        CarpenterDB[opt.key] = self:GetChecked()
                        UpdateReloadButton()
                    end
                end)
            end
        end
        local filters = { "CP_Filter_TradeBots", "CP_Filter_Gambling", "CP_Filter_Duplicates" }
        for _, name in ipairs(filters) do
            local key = name:gsub("CP_Filter_", "filter") .. "Enabled"
            if _G[name] then
                _G[name]:Show()
                _G[name]:SetChecked(CarpenterDB and CarpenterDB[key])
            end
        end
    end


    return {
        Frame = sidebar,
        Description = sideDesc,
        ReloadHint = sideReloadHint,
        Content = sideContent,
        SetDefault = SetSidebarDefault,
        ToggleImage = ToggleSideImage,
        ShowPanel = ShowSidePanel,
        ShowContent = ShowSideContent,
        HideAllContent = HideAllSideContent,
        SideLogic = {
            FilterOptions = ShowFilterOptions,
            ChatCleanerOptions = ShowChatCleanerOptions,
            PoisonWarningOptions = ShowPoisonWarningOptions,
            CarrotSlots = ShowCarrotSlots,
            MacroPreviews = ShowMacroPreviews,
            PoisonMacroPreviews = ShowPoisonMacroPreviews,
            TrinketDrawerPreviews = ShowTrinketDrawerPreviews,
            SellJunkOptions = ShowSellJunkOptions,
            AutoRepairOptions = ShowAutoRepairOptions,
            WorldMapOptions = ShowWorldMapOptions,
            ExplorerModeOptions = ShowExplorerModeOptions,
            HideKeybindsOptions = ShowHideKeybindsOptions,
        },
        ShowCarrotSlots = ShowCarrotSlots,
        ShowMacroPreviews = ShowMacroPreviews,
        ShowPoisonMacroPreviews = ShowPoisonMacroPreviews,
        ShowTrinketDrawerPreviews = ShowTrinketDrawerPreviews,
        ShowSellJunkOptions = ShowSellJunkOptions,
        ShowAutoRepairOptions = ShowAutoRepairOptions,
        ShowWorldMapOptions = ShowWorldMapOptions,
        ShowExplorerModeOptions = ShowExplorerModeOptions,
        ShowHideKeybindsOptions = ShowHideKeybindsOptions,
        ShowFilterOptions = ShowFilterOptions,
        ShowChatCleanerOptions = ShowChatCleanerOptions,
        ShowPoisonWarningOptions = ShowPoisonWarningOptions,
        SideGap = SIDE_GAP,
    }
end
