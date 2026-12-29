-- Copyright (c) 2026 Corridon Capital. MPL-2.0; exact R13 registry methods for local comparison.
local Window={}
function Window:DestroySubtree(root)
    if not root then
        return
    end

    local inSubtree = { [root] = true }
    for _, descendant in root:GetDescendants() do
        inSubtree[descendant] = true
    end
    for i = #self.instances, 1, -1 do
        local instance = self.instances[i]
        if inSubtree[instance] then
            table.remove(self.instances, i)
            self.themeProperties[instance] = nil
            self.localeProperties[instance] = nil
        end
    end

    root:Destroy()
end

-- Drop a batch of connections in one go. Disconnect does a linear scan and a shift per
-- connection, which is fine for one and quadratic for a thousand; this filters each list once.
-- `owner` is the element that also tracked them, if any.
function Window:DisconnectMany(owner, connections)
    if not connections or #connections == 0 then
        return
    end

    local dropping = {}
    for _, connection in connections do
        dropping[connection] = true
        connection:Disconnect()
    end

    local function filter(list)
        if not list then
            return
        end
        local kept = 0
        for index = 1, #list do
            local entry = list[index]
            if not dropping[entry] then
                kept += 1
                list[kept] = entry
            end
        end
        for index = #list, kept + 1, -1 do
            list[index] = nil
        end
    end

    filter(self.connections)
    if owner and owner ~= self then
        filter(owner.connections)
    end
end

-- DestroySubtree for a batch. One walk of the tracked instances for the whole set rather than
-- one per subtree - tearing down a long list was otherwise re-walking every instance in the
-- window for every row it dropped.
function Window:DestroySubtrees(roots)
    if not roots or #roots == 0 then
        return
    end

    local inSubtree = {}
    for _, root in roots do
        inSubtree[root] = true
        for _, descendant in root:GetDescendants() do
            inSubtree[descendant] = true
        end
    end

    local kept = 0
    for index = 1, #self.instances do
        local instance = self.instances[index]
        if inSubtree[instance] then
            self.themeProperties[instance] = nil
            self.localeProperties[instance] = nil
        else
            kept += 1
            self.instances[kept] = instance
        end
    end
    for index = #self.instances, kept + 1, -1 do
        self.instances[index] = nil
    end

    for _, root in roots do
        root:Destroy()
    end
end


return Window
