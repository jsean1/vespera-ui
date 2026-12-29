--!nonstrict
-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.
-- Modified for this Studio-only visual preview: no host/executor/network access.
local cache={rewrites={}}
export type AvatarCallback=(string)->()
export type PreloadCallback=(number)->()
function cache.provider() return nil end
function cache.named() return nil end
function cache.pinned() return nil end
function cache.preload(callback) if callback then callback(0) end;return true,0 end
function cache.avatar(id) return "rbxthumb://type=AvatarHeadShot&id="..tostring(id).."&w=48&h=48" end
return cache
