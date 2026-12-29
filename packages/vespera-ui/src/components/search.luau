--!nonstrict

-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.

-- Native action icon and in-window command palette; grouped metadata navigation, no live row reparenting.

local utility = script.Parent.Parent.utility
local variables = require(utility.variables)
local constants = require(utility.constants)
local locale = require(utility.locale)
local action = require(script.Parent.action)

local search = {}

-- Native action icon feedback tween.
local swapInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

-- resting/lit brightness for the Search action icon, matching the other topbar actions
local iconRest = 0.6
local iconLit = 0.2

-- For longer words, allow one missed, extra, replaced or transposed letter.
-- The first mismatch determines the only possible edit.
local function oneEdit(word, query)
    local delta = #word - #query
    if math.abs(delta) > 1 then
        return false
    end
    for i = 1, #query do
        if string.byte(word, i) ~= string.byte(query, i) then
            if delta == 1 then
                return string.sub(word, i + 1) == string.sub(query, i)
            elseif delta == -1 then
                return string.sub(word, i) == string.sub(query, i + 1)
            end
            return string.sub(word, i + 1) == string.sub(query, i + 1)
                or (
                    string.byte(word, i) == string.byte(query, i + 1)
                    and string.byte(word, i + 1) == string.byte(query, i)
                    and string.sub(word, i + 2) == string.sub(query, i + 2)
                )
        end
    end
    return true
end

-- Match characters in order, e.g. "wlkspd" in "Walk Speed".
local function matches(fields, query, characters, checkTypos)
    for _, field in fields do
        if string.find(field, query, 1, true) then
            return true
        end
        if checkTypos then
            for word in string.gmatch(field, "%a+") do
                if oneEdit(word, query) then
                    return true
                end
            end
        end
        local start = 1
        for index, character in characters do
            local _, last = string.find(field, character, start, true)
            if not last then
                break
            end
            if index == #characters then
                return true
            end
            start = last + 1
        end
    end
    return false
end

-- Metadata-only grouped search.
-- Native UI controls stay mounted in their original parents.
local maxMatches = 18
local maxRows = maxMatches * 2

local function splitWords(q)
    local words = {}
    for word in string.gmatch(string.lower(q or ""), "%S+") do
        local fuzzy = #word >= 4 and word:match("^%a+$") ~= nil
        local chars
        if fuzzy then
            chars = {}
            for char in string.gmatch(word, utf8.charpattern) do table.insert(chars, char) end
        end
        table.insert(words, {text=word, characters=chars, fuzzy=fuzzy, checkTypos=#word>=5})
    end
    return words
end

local function displayName(value)
    if type(value) ~= "string" or value == "" then return "" end
    return locale.resolve(value)
end

local function searchIconUri(icon)
    if type(icon)=="number" and icon>0 and icon<math.huge and icon%1==0 then return "rbxassetid://"..string.format("%.0f",icon) end
    if type(icon)=="string" and icon:match("^rbxassetid://%d+$") then return icon end
    return nil
end

local function collectRecords(window)
    local records = {}
    for _, tab in window.tabs do
        if tab.neglectSelector or tab.locked or not tab.tabPage then continue end
        local function walk(host, inheritedSection, inheritedFolds,columnPath)
            local section = inheritedSection
            local folds = table.clone(inheritedFolds)
            for _, unit in host.elements or {} do
                if unit._destroyed or not unit.main or not unit.main.Parent then continue end
                if unit.__type == "Section" then
                    section = displayName(unit.name)
                    if section == "" then section = inheritedSection end
                    folds = table.clone(inheritedFolds)
                    if unit.collapsible then table.insert(folds, unit) end
                elseif unit._visible ~= false and unit._conditionVisible ~= false and unit._customShown ~= false then
                    if unit.__type == "Group" then
                        local nextPath=columnPath
                        if unit.columnName then nextPath=if nextPath~="" then nextPath.." / "..unit.columnName else unit.columnName end
                        walk(unit, section, folds,nextPath)
                    else
                        local label = displayName(unit.name)
                        if label ~= "" then
                            local fields = {}
                            local function add(v)
                                if type(v) == "string" and v ~= "" then table.insert(fields, string.lower(v)) end
                            end
                            add(unit.name); add(label); add(unit.description); add(displayName(unit.description))
                            add(tab.name); add(displayName(tab.name)); add(section);add(columnPath)
                            if unit._infoSpec then add(unit._infoSpec.title);add(unit._infoSpec.summary);add(unit._infoSpec.detail) end
                            if type(unit.aliases) == "table" then for _, alias in unit.aliases do add(alias) end end
                            table.insert(records, {
                                unit = unit, tab = tab, section = if columnPath~="" then columnPath..(if section~="" then " / "..section else "") else section or "",
                                label = label, labelLower=string.lower(label), fields = fields, folds = table.clone(folds),
                                icon=searchIconUri(if unit._searchResultIcon~=nil then unit._searchResultIcon else unit.icon),
                            })
                        end
                    end
                end
            end
        end
        walk(tab, "", {},"")
    end
    return records
end

local function recordScore(record, words)
    local score = 0
    local label = record.labelLower or string.lower(record.label)
    for _, word in ipairs(words) do
        local query=word.text
        local best = 0
        if label == query then best = 12
        elseif string.find(label, query, 1, true) then best = 8 end
        for _, field in ipairs(record.fields) do
            if string.find(field, query, 1, true) then best = math.max(best, 4) end
        end
        if best == 0 then
            -- Fuzzy matching is restricted to longer alphabetic tokens; punctuation is literal.
            if word.fuzzy and matches(record.fields,query,word.characters,word.checkTypos) then
                best = 1
            else return nil end
        end
        score += best
    end
    return score
end


-- Command palette centered and bounded within the resizable main window.
local function setPopupSize(window)
    local card = window.searchPalette
    if not card then return end
    local viewport = window.main.AbsoluteSize
    card.Size=UDim2.fromOffset(math.max(1,math.min(420,viewport.X-24)),
        math.max(1,math.min(365,viewport.Y-24)))
end

local function navigate(window, record)
    if window.unloaded or record.tab.locked or not record.tab.tabPage
        or not record.unit.main or not record.unit.main.Parent
        or record.unit._destroyed or record.unit._visible == false
        or record.unit._conditionVisible == false or record.unit._customShown == false then return end
    search.close(window, { showTabs = true, jumpTo = false })
    local tab, target = record.tab, record.unit.main
    for _, fold in ipairs(record.folds) do
        if fold.collapsed and fold.main and fold.main.Parent then
            fold:Expand()
            if fold._fold then fold:_finishFold() end
        end
    end
    tab:Select()
    local epoch = window._searchEpoch
    local delay = if window.settings.reducedMotion then .06
        else math.max(.45, ((window.elementsLayout and window.elementsLayout.TweenTime) or .25) + .2)
    task.delay(delay, function()
        if window.unloaded or window.hidden or window.minimised or window._searching or window._searchEpoch ~= epoch
            or window.selectedTab ~= tab or not tab.tabPage or not target.Parent or not target.Visible
            or record.unit._destroyed or not target:IsDescendantOf(tab.tabPage) then return end
        local page = tab.tabPage
        local y = target.AbsolutePosition.Y - page.AbsolutePosition.Y + page.CanvasPosition.Y - 12
        page.CanvasPosition = Vector2.new(page.CanvasPosition.X,
            math.clamp(y, 0, math.max(0,page.AbsoluteCanvasSize.Y - page.AbsoluteWindowSize.Y)))
        -- Non-activating visual focus. No existing control callbacks are fired.
        if window._searchFocusStroke and window._searchFocusStroke.Parent then window._searchFocusStroke:Destroy() end
        local stroke = Instance.new("UIStroke")
        stroke.Color = window.theme.AccentColor;stroke.Thickness = 1.4;stroke.Transparency = .1;stroke.Parent = target
        window._searchFocusStroke = stroke
        if target.Selectable then pcall(function() variables.guiService.SelectedObject = target end) end
        task.delay(.8,function()
            if stroke.Parent then stroke:Destroy() end
            if window._searchFocusStroke == stroke then window._searchFocusStroke = nil end
        end)
    end)
end

local function selectResult(window,delta,preserve)
    local rows={}
    local current=0
    for _,row in ipairs(window._searchRows or {}) do
        if row.button.Visible and row.record then
            row.button.BackgroundTransparency=.93
            table.insert(rows,row)
            if row.record.unit==window._searchSelectedUnit then current=#rows end
        end
    end
    if #rows==0 then window._searchSelectedUnit=nil;return end
    local index=if preserve and current>0 then current elseif delta==0 or current==0 then 1
        else ((current-1+delta)%#rows)+1
    local row=rows[index]
    window._searchSelectedUnit=row.record.unit
    row.button.BackgroundTransparency=.72
    local epoch=window._searchEpoch
    task.defer(function()
        if not window._searching or window._searchEpoch~=epoch or not row.record
            or row.record.unit~=window._searchSelectedUnit or not row.button.Visible then return end
        local list,button=window.searchResults,row.button
        local y=button.AbsolutePosition.Y-list.AbsolutePosition.Y+list.CanvasPosition.Y
        local currentY=list.CanvasPosition.Y
        local desired=if y<currentY then y elseif y+button.AbsoluteSize.Y>currentY+list.AbsoluteWindowSize.Y
            then y+button.AbsoluteSize.Y-list.AbsoluteWindowSize.Y else currentY
        list.CanvasPosition=Vector2.new(0,math.clamp(desired,0,math.max(0,list.AbsoluteCanvasSize.Y-list.AbsoluteWindowSize.Y)))
    end)
end

local function resultRow(window,index)
    local existing = window._searchRows[index]
    if existing then return existing end
    local button = window:Create("TextButton", {
        Name = "SearchResultRow", Size = UDim2.new(1,-6,0,28), Text = "",
        TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
        AutoButtonColor = true, BackgroundTransparency = .93, BorderSizePixel = 0,
        LayoutOrder = index, ZIndex = 3003, Visible = false, Parent = window.searchResults,
    }, { FontFace = "Font", TextColor3 = "ContentColor", BackgroundColor3 = "ContentColor" })
    window:Create("UICorner", { CornerRadius = UDim.new(0,8), Parent = button })
    window:Create("UIPadding", { PaddingLeft = UDim.new(0,9), PaddingRight = UDim.new(0,9), Parent = button })
    local title=window:Create("TextLabel",{
        Name="ResultName",Text="",Position=UDim2.fromOffset(0,4),Size=UDim2.new(1,-24,0,17),
        BackgroundTransparency=1,TextSize=13,TextXAlignment=Enum.TextXAlignment.Left,
        TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=3004,Visible=false,Parent=button,
    },{TextColor3="ContentColor",FontFace="TitleFont"})
    local path=window:Create("TextLabel",{
        Name="ResultPath",Text="",Position=UDim2.fromOffset(0,21),Size=UDim2.new(1,-24,0,15),
        BackgroundTransparency=1,TextSize=11,TextXAlignment=Enum.TextXAlignment.Left,TextTransparency=.2,
        TextTruncate=Enum.TextTruncate.AtEnd,ZIndex=3004,Visible=false,Parent=button,
    },{TextColor3="ContentColor",FontFace="Font"})
    local arrow=window:Create("TextLabel",{
        Name="NavigateArrow",Text="›",AnchorPoint=Vector2.new(1,.5),Position=UDim2.new(1,0,.5,0),
        Size=UDim2.fromOffset(18,24),TextSize=19,BackgroundTransparency=1,TextTransparency=.15,
        ZIndex=3004,Visible=false,Parent=button,
    },{TextColor3="ContentColor",FontFace="Font"})
    local icon=window:Create("ImageLabel",{
        Name="ResultIcon",Image="",Position=UDim2.fromOffset(0,12),Size=UDim2.fromOffset(18,18),
        BackgroundTransparency=1,Visible=false,ZIndex=3004,Parent=button,
    },{ImageColor3="ContentColor"})
    local row = {button = button,title=title,path=path,arrow=arrow,icon=icon}
    window._searchRows[index] = row
    window:Connect(button.Activated,function()
        if not window._searching or not row.button.Visible then return end
        if row.group then
            window._searchCollapsed[row.group] = not window._searchCollapsed[row.group]
            window._renderSearchResults()
            local epoch=window._searchEpoch
            task.defer(function() if window._searching and window._searchEpoch==epoch then window.searchInput:CaptureFocus() end end)
        elseif row.record then
            navigate(window,row.record)
        end
    end)
    return row
end

local function applyFilter(window, query, keepGroups)
    if not window.searchResults then return end
    local words = splitWords(query)
    local candidates = {}
    if #words > 0 then
        for i, record in ipairs(window._searchRecords or {}) do
            local score = recordScore(record,words)
            if score then table.insert(candidates,{record=record, score=score, order=i}) end
        end
        table.sort(candidates,function(a,b)
            return if a.score == b.score then a.order < b.order else a.score > b.score
        end)
    end
    if not keepGroups then window._searchCollapsed = {} end
    local groups, order = {}, {}
    for i = 1, math.min(maxMatches,#candidates) do
        local item = candidates[i].record
        local groupName = displayName(item.tab.name)
        if item.section ~= "" then groupName ..= "  /  " .. item.section end
        local groupKey = tostring(item.tab) .. "\n" .. item.section
        if not groups[groupKey] then groups[groupKey] = {name=groupName,records={}};table.insert(order,groupKey) end
        table.insert(groups[groupKey].records,item)
    end
    local index = 0
    local function assign(text,group,record)
        if index >= maxRows then return end
        index += 1
        local row = resultRow(window,index)
        row.group,row.record=group,record
        row.button.Text=if record then "" else text
        row.title.Visible=record~=nil;row.path.Visible=record~=nil;row.arrow.Visible=record~=nil
        local uri=record and record.icon
        row.icon.Image=uri or "";row.icon.Visible=uri~=nil
        local inset=if uri then 26 else 0
        row.title.Position=UDim2.fromOffset(inset,4);row.title.Size=UDim2.new(1,-24-inset,0,17)
        row.path.Position=UDim2.fromOffset(inset,21);row.path.Size=UDim2.new(1,-24-inset,0,15)
        row.button.Size=UDim2.new(1,-6,0,if record then 43 else 28)
        if record then
            row.title.Text=record.label
            row.path.Text=displayName(record.tab.name)..(if record.section~="" then "  ›  "..record.section else "")
        end
        row.button.BackgroundTransparency=if record then .93 else 1
        row.button.TextTransparency=if record then .06 else .15
        row.button.Active=record~=nil or group~=nil
        row.button.Selectable=row.button.Active
        row.button.Visible=true
    end
    if #words==0 then
        assign("Type a name, section, or keyword…",nil,nil)
    elseif #order==0 then
        assign("No matching controls",nil,nil)
    else
        for _,key in ipairs(order) do
            local group=groups[key]
            local collapsed=window._searchCollapsed[key]
            assign((if collapsed then "▸  " else "▾  ")..group.name.."  ·  ".. #group.records,key,nil)
            if not collapsed then for _,record in ipairs(group.records) do assign(record.label,nil,record) end end
        end
    end
    for i=index+1,#window._searchRows do
        local row=window._searchRows[i]
        row.button.Visible=false;row.group=nil;row.record=nil;row.icon.Visible=false;row.icon.Image=""
    end
    if not keepGroups then window._searchSelectedUnit=nil end
    selectResult(window,0,keepGroups)
    window._searchHeight=index*47+12
    setPopupSize(window)
end

local function gatherUnits(window)
    window._searchRecords=collectRecords(window)
end

local function restoreUnits(window)
    window._searchRecords={}
    for _,row in ipairs(window._searchRows or {}) do row.button.Visible=false;row.record=nil;row.group=nil;row.icon.Visible=false;row.icon.Image="" end
    window._searchCollapsed={}
    window._searchSelectedUnit=nil
end

function search.regroup(window)
    if window._searching then
        gatherUnits(window)
        applyFilter(window,window.searchInput.Text)
    end
end

function search.refresh(window)
    if window._searching then
        gatherUnits(window)
        applyFilter(window,window.searchInput.Text,true)
    end
end



local function cancelOpen(window,snap)
    window._searchOpening=false
    for _,t in ipairs(window._searchOpenTweens or {}) do t:Cancel();t:Destroy() end
    window._searchOpenTweens=nil
    if snap and window.searchPalette then
        window.searchPalette.Position=UDim2.fromScale(.5,.5);window.searchScale.Scale=1
        window.searchPalette.BackgroundTransparency=.035;window.searchBackdrop.BackgroundTransparency=.48
    end
end

local function restoreClosePaint(window)
    for instance,properties in pairs(window._searchClosePaint or {}) do
        if instance.Parent then for key,value in pairs(properties) do instance[key]=value end end
    end
    window._searchClosePaint=nil
end

local function searchIconPoint(window)
    local icon=window.searchAction.iconLabel
    local size=window.main.AbsoluteSize
    local point=icon.AbsolutePosition+icon.AbsoluteSize/2-window.main.AbsolutePosition
    return UDim2.fromOffset(math.clamp(point.X,0,size.X),math.clamp(point.Y,0,size.Y))
end

local function finishClose(window)
    window._searchClosing=false
    cancelOpen(window,false)
    for _,tween in ipairs(window._searchCloseTweens or {}) do tween:Cancel();tween:Destroy() end
    window._searchCloseTweens=nil
    restoreClosePaint(window)
    if not window.searchPalette then return end
    window.searchPalette.Visible=false
    window.searchBackdrop.Visible=false
    window.searchResults.Visible=false
    window.searchInput.Text=""
    window.searchScale.Scale=1
    window.searchPalette.Position=UDim2.fromScale(.5,.5)
    window.searchPalette.BackgroundTransparency=.035
    window.searchBackdrop.BackgroundTransparency=.48
    restoreUnits(window)
end

function search.open(window)
    if window._searching or window._profileDetailOpen or window.minimised or not window:_interactive() then return end
    if window._searchClosing then finishClose(window) end
    if window._infoManager then window._infoManager:Close(true) end
    if window._closeTopProfile then window._closeTopProfile() end
    window._searching=true
    window._searchEpoch=(window._searchEpoch or 0)+1
    local epoch=window._searchEpoch
    gatherUnits(window)
    window._searchPreviousSelection=variables.guiService.SelectedObject
    setPopupSize(window)
    window.searchBackdrop.Visible=true
    window.searchPalette.Visible=true
    window.searchResults.Visible=true
    applyFilter(window,window.searchInput.Text)
    if not window.settings.reducedMotion then
        window._searchOpening=true
        window.searchPalette.Position=searchIconPoint(window)
        window.searchScale.Scale=.56
        window.searchPalette.BackgroundTransparency=.72
        window.searchBackdrop.BackgroundTransparency=1
        local time=TweenInfo.new(.30,Enum.EasingStyle.Exponential,Enum.EasingDirection.Out)
        window._searchOpenTweens={
            variables.tweenService:Create(window.searchPalette,time,{Position=UDim2.fromScale(.5,.5),BackgroundTransparency=.035}),
            variables.tweenService:Create(window.searchScale,time,{Scale=1}),
            variables.tweenService:Create(window.searchBackdrop,time,{BackgroundTransparency=.48}),
        }
        for _,tween in ipairs(window._searchOpenTweens) do tween:Play() end
        task.delay(.31,function()if not window.unloaded and window._searchEpoch==epoch and window._searchOpening then cancelOpen(window,true) end end)
    else cancelOpen(window,true) end
    task.defer(function()
        if not window.unloaded and window._searching and window._searchEpoch==epoch then
            window.searchInput:CaptureFocus()
        end
    end)
    variables.tweenService:Create(window.searchAction.iconLabel,swapInfo,{ImageTransparency=iconLit}):Play()
end

function search.close(window,config)
    config=config or {}
    if not window._searching then
        if window._searchClosing and config.animate==false then finishClose(window) end
        return
    end
    window._searching=false
    cancelOpen(window,false)
    window._searchEpoch=(window._searchEpoch or 0)+1
    local epoch=window._searchEpoch
    window.searchInput:ReleaseFocus()
    local previous=window._searchPreviousSelection
    window._searchPreviousSelection=nil
    local current=variables.guiService.SelectedObject
    if current and current:IsDescendantOf(window.searchPalette) then
        pcall(function() variables.guiService.SelectedObject=if previous and previous.Parent then previous else nil end)
    end
    if not window.unloaded then
        variables.tweenService:Create(window.searchAction.iconLabel,swapInfo,{ImageTransparency=iconRest}):Play()
    end
    if config.animate==false or window.unloaded or window.hidden or window.minimised or window.animating
        or window.settings.reducedMotion then finishClose(window);return end
    window._searchClosing=true
    local target=searchIconPoint(window)
    local motion=TweenInfo.new(.32,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut)
    local fade=TweenInfo.new(.20,Enum.EasingStyle.Sine,Enum.EasingDirection.Out,0,false,.12)
    local tweens={
        variables.tweenService:Create(window.searchPalette,motion,{Position=target}),
        variables.tweenService:Create(window.searchPalette,fade,{BackgroundTransparency=1}),
        variables.tweenService:Create(window.searchScale,motion,{Scale=.06}),
        variables.tweenService:Create(window.searchBackdrop,motion,{BackgroundTransparency=1}),
    }
    window._searchClosePaint={}
    for _,obj in ipairs(window.searchPalette:GetDescendants()) do
        local visible=true;local ancestor=obj
        while ancestor and ancestor~=window.searchPalette do
            if ancestor:IsA("GuiObject") and not ancestor.Visible then visible=false;break end
            ancestor=ancestor.Parent
        end
        if not visible then continue end
        local original={}
        if obj:IsA("GuiObject") and obj.BackgroundTransparency<1 then original.BackgroundTransparency=obj.BackgroundTransparency end
        if (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox")) and obj.TextTransparency<1 then original.TextTransparency=obj.TextTransparency end
        if (obj:IsA("ImageLabel") or obj:IsA("ImageButton")) and obj.ImageTransparency<1 then original.ImageTransparency=obj.ImageTransparency end
        if obj:IsA("UIStroke") and obj.Transparency<1 then original.Transparency=obj.Transparency end
        if next(original) then
            local goal={};for key in pairs(original) do goal[key]=1 end
            window._searchClosePaint[obj]=original
            table.insert(tweens,variables.tweenService:Create(obj,fade,goal))
        end
    end
    window._searchCloseTweens=tweens
    for _,tween in ipairs(tweens) do tween:Play() end
    task.delay(.34,function()
        if not window.unloaded and window._searchEpoch==epoch and window._searchClosing then finishClose(window) end
    end)
end

function search.snapMotion(window)
    if window._searchClosing then finishClose(window)
    elseif window._searchOpening then cancelOpen(window,true) end
end

function search.toggle(window)
    if window._searching then search.close(window) else search.open(window) end
end

-- The native action icon is the sole header trigger.
function search.reflowHeader(window)
    -- Kept for compatibility with native layout callers; no extra header surface.
end

function search.setShown(window,shown)
    if not shown then search.close(window,{animate=false}) end
end

function search.railWidth(window,width)
    window._searchRailWidth=width
end

function search.destroy(window)
    window._searching=false
    window._searchEpoch=(window._searchEpoch or 0)+1
    cancelOpen(window,false)
    if window._searchClosing then finishClose(window) end
    if window.searchInput then window.searchInput:ReleaseFocus() end
    if window.searchPalette then
        local selected=variables.guiService.SelectedObject
        if selected and selected:IsDescendantOf(window.searchPalette) then pcall(function() variables.guiService.SelectedObject=nil end) end
        window.searchPalette.Visible=false
    end
    if window.searchBackdrop then window.searchBackdrop.Visible=false end
    restoreUnits(window)
    if window._searchRows then table.clear(window._searchRows) end
    window._renderSearchResults=nil
    window._searchPreviousSelection=nil
    if window._searchFocusStroke then window._searchFocusStroke:Destroy();window._searchFocusStroke=nil end
end

function search.build(window)
    window._searching = false

    -- Results page: a page like a tab's, holding whatever the search gathers.
    window.searchPage = window:Create("ScrollingFrame", {
        Name = "Search",
        Size = UDim2.new(1, -20, 1, 0),
        Position = UDim2.new(0.5, 0, 0, 68),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        ScrollBarThickness = 0,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        LayoutOrder = 2000, -- sits after every tab page

        Parent = window.elements,
    })

    window:Create("UIListLayout", {
        Padding = UDim.new(0, 7),
        FillDirection = Enum.FillDirection.Vertical,
        VerticalAlignment = Enum.VerticalAlignment.Top,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        SortOrder = Enum.SortOrder.LayoutOrder,

        Parent = window.searchPage,
    })

    -- under a sidebar the field floats over the top of the card rather than replacing a strip,
    -- so the results start below where it lands instead of under it
    window:Create("UIPadding", {
        PaddingTop = UDim.new(0, if window.layout.mode == "sidebar" then 53 else 10),
        PaddingBottom = UDim.new(0, 33),

        Parent = window.searchPage,
    })

    -- Empty state, floated over the content area rather than in the results list so it centres
    -- cleanly. Only shown when a query matches nothing.
    window.searchEmpty = window:Create("TextLabel", {
        Name = "NoResults",
        Text = locale.t("No results"),
        FontFace = variables.brandFont(Enum.FontWeight.Medium),
        TextSize = 15,
        TextTransparency = 0.6,
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.55, 0),
        Size = UDim2.fromOffset(200, 20),
        Visible = false,
        ZIndex = 3,

        Parent = window.main,
    }, { TextColor3 = "ContentColor", FontFace = "Font" })


    window.searchBackdrop=window:Create("TextButton",{
        Name="QuickSearchBackdrop",Text="",Size=UDim2.fromScale(1,1),BackgroundColor3=Color3.new(0,0,0),
        BackgroundTransparency=.48,BorderSizePixel=0,AutoButtonColor=false,Active=true,Modal=true,
        ZIndex=3000,Visible=false,Parent=window.main,
    })
    window:Create("UICorner",{CornerRadius=UDim.new(0,20),Parent=window.searchBackdrop})
    local card=window:Create("Frame",{
        Name="QuickSearchPalette",AnchorPoint=Vector2.new(.5,.5),Position=UDim2.fromScale(.5,.5),
        Size=UDim2.fromOffset(420,365),BackgroundTransparency=.035,BorderSizePixel=0,
        Active=true,ClipsDescendants=true,Visible=false,ZIndex=3001,Parent=window.main,
    },{BackgroundColor3="StatBackground"})
    window.searchPalette=card
    window.searchScale=window:Create("UIScale",{Scale=1,Parent=card})
    window:Create("UICorner",{CornerRadius=UDim.new(0,12),Parent=card})
    local rim=window:Create("UIStroke",{Thickness=1,Transparency=.25,Parent=card},{Color="SurfaceStroke"})
    window:Create("UIGradient",{
        Rotation=90,Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,.05),NumberSequenceKeypoint.new(1,.65)}),
        Parent=rim,
    })
    window:Create("UIGradient",{
        Rotation=90,Color=ColorSequence.new(Color3.fromRGB(255,255,255),Color3.fromRGB(215,219,225)),
        Parent=card,
    })
    local glassRim=window:Create("Frame",{
        Name="GlassInnerRim",Position=UDim2.fromOffset(2,2),Size=UDim2.new(1,-4,1,-4),
        BackgroundTransparency=1,BorderSizePixel=0,Active=false,ZIndex=3002,Parent=card,
    })
    window:Create("UICorner",{CornerRadius=UDim.new(0,10),Parent=glassRim})
    local innerStroke=window:Create("UIStroke",{Thickness=1,Transparency=.82,Parent=glassRim},{Color="SurfaceStroke"})
    window:Create("UIGradient",{Rotation=90,Transparency=NumberSequence.new({
        NumberSequenceKeypoint.new(0,.25),NumberSequenceKeypoint.new(.45,.95),NumberSequenceKeypoint.new(1,.30),
    }),Parent=innerStroke})
    local sheen=window:Create("Frame",{
        Name="GlassTopSheen",Position=UDim2.fromOffset(18,2),Size=UDim2.new(1,-36,0,1),
        BorderSizePixel=0,BackgroundTransparency=.78,Active=false,ZIndex=3002,Parent=card,
    },{BackgroundColor3="ContentColor"})
    window:Create("UIGradient",{Transparency=NumberSequence.new({
        NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.30,.30),NumberSequenceKeypoint.new(.70,.30),NumberSequenceKeypoint.new(1,1),
    }),Parent=sheen})
    local inputPlate=window:Create("Frame",{
        Name="SearchInputPlate",Position=UDim2.fromOffset(10,10),Size=UDim2.new(1,-20,0,42),
        BorderSizePixel=0,ZIndex=3002,Parent=card,
    },{BackgroundColor3="FieldBackground",BackgroundTransparency="FieldTransparency"})
    window:Create("UICorner",{CornerRadius=UDim.new(0,10),Parent=inputPlate})
    window:Create("UIStroke",{Thickness=1,Transparency=.55,Parent=inputPlate},{Color="SurfaceStroke"})
    window:Create("ImageLabel",{
        Image=constants.icons.search,Position=UDim2.fromOffset(11,12),Size=UDim2.fromOffset(18,18),
        BackgroundTransparency=1,ZIndex=3003,Parent=inputPlate,
    },{ImageColor3="ContentColor"})
    window.searchInput=window:Create("TextBox",{
        Name="QuickSearchInput",Text="",PlaceholderText=locale.t("Search all pages"),
        Position=UDim2.fromOffset(38,0),Size=UDim2.new(1,-48,1,0),BackgroundTransparency=1,
        ClearTextOnFocus=false,TextSize=15,TextXAlignment=Enum.TextXAlignment.Left,
        ClipsDescendants=true,ZIndex=3003,Parent=inputPlate,
    },{TextColor3="ContentColor",FontFace="Font",PlaceholderColor3="PlaceholderColor"})
    window._searchRows={}
    window._searchCollapsed={}
    window.searchResults=window:Create("ScrollingFrame",{
        Name="GroupedSearchResults",Position=UDim2.fromOffset(10,61),Size=UDim2.new(1,-20,1,-87),
        BackgroundTransparency=1,BorderSizePixel=0,Visible=false,ZIndex=3002,
        ScrollBarThickness=3,AutomaticCanvasSize=Enum.AutomaticSize.Y,CanvasSize=UDim2.new(),
        ScrollingDirection=Enum.ScrollingDirection.Y,Parent=card,
    })
    window:Create("UIListLayout",{Padding=UDim.new(0,4),SortOrder=Enum.SortOrder.LayoutOrder,Parent=window.searchResults})
    window:Create("UIPadding",{PaddingLeft=UDim.new(0,4),PaddingTop=UDim.new(0,4),PaddingBottom=UDim.new(0,5),Parent=window.searchResults})
    window:Create("TextLabel",{
        Text="↑ ↓ Navigate  •  Enter Select  •  Esc Close",Position=UDim2.new(0,13,1,-23),Size=UDim2.new(1,-26,0,17),
        TextSize=11,TextTransparency=.15,TextXAlignment=Enum.TextXAlignment.Left,
        BackgroundTransparency=1,ZIndex=3003,Parent=card,
    },{TextColor3="ContentColor",FontFace="Font"})
    window._renderSearchResults=function()applyFilter(window,window.searchInput.Text,true)end
    window:Connect(window.searchBackdrop.Activated,function()search.close(window)end)
    window:Connect(window.searchInput:GetPropertyChangedSignal("Text"),function()
        if window._searching then applyFilter(window,window.searchInput.Text) end
    end)
    window:Connect(variables.userInputService.InputBegan,function(input)
        if not window._searching then return end
        if input.KeyCode==Enum.KeyCode.Escape then search.close(window);return end
        if window.searchInput:IsFocused() then
            if input.KeyCode==Enum.KeyCode.Up then selectResult(window,-1,false);return end
            if input.KeyCode==Enum.KeyCode.Down then selectResult(window,1,false);return end
        end
        local kind=input.UserInputType
        if kind==Enum.UserInputType.MouseButton1 or kind==Enum.UserInputType.Touch then
            local pos,size=window.main.AbsolutePosition,window.main.AbsoluteSize
            local point=input.Position
            if point.X<pos.X or point.Y<pos.Y or point.X>pos.X+size.X or point.Y>pos.Y+size.Y then
                search.close(window)
            end
        end
    end)
    window:Connect(window.searchInput.FocusLost,function(enterPressed)
        if not enterPressed or not window._searching then return end
        for _,row in ipairs(window._searchRows or {}) do
            if row.button.Visible and row.record and row.record.unit==window._searchSelectedUnit then
                navigate(window,row.record)
                if not window._searching then return end
                break
            end
        end
        local epoch=window._searchEpoch
        task.defer(function() if window._searching and window._searchEpoch==epoch then window.searchInput:CaptureFocus() end end)
    end)
    local lastSize=window.main.AbsoluteSize
    window:Connect(window.main:GetPropertyChangedSignal("AbsoluteSize"),function()
        local size=window.main.AbsoluteSize
        if size==lastSize then return end
        lastSize=size
        if window._searchClosing then finishClose(window)
        elseif window._searching then
            if window._searchOpening then cancelOpen(window,true) end
            setPopupSize(window)
        end
    end)

    -- Search action: last in the row (leftmost), toggles the field.
    window.searchAction = action.new(window, {
        name = "Search",
        icon = constants.icons.search,
        order = 4,

        callback = function()
            search.toggle(window)
        end,
    })
    -- keep the icon lit while the field is open, the way the settings cog stays lit on its page
    window.searchAction.isLit = function()
        return window._searching
    end
end

return search
