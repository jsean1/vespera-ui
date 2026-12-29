--!nonstrict
-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.
-- Modified for this Studio-only visual preview: no host/executor/network access.
local FontManager={}
FontManager.__index=FontManager
export type FontManager = any
function FontManager.new(_,_,_,_,options)
    return setmetatable({defaultOptions=options or {}},FontManager)
end
function FontManager:loadFont(id,weight)
    local asset = if type(id)=="number" then "rbxassetid://"..id else id
    if type(asset)=="string" and asset:match("^rbxassetid://%d+$") then return Font.new(asset,weight) end
    return self.defaultOptions.fallbackFont
end
function FontManager:resolve(id) return self:loadFont(id) end
function FontManager:getFontFromId(id) return self:loadFont(id) end
return FontManager
