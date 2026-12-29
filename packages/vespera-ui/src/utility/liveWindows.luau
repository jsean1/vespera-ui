--!strict

-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.

-- Running a script again loads a second copy of the library, which knows nothing about the
-- windows the first one built. This list lives in the executor's shared environment so the new
-- copy can close the old window before both of them write to one configuration file.

local STORE_KEY = "__RAYFIELD_GEN2_WINDOWS"

type Window = { unloaded: boolean?, Unload: (Window) -> () }
type Entry = { owner: unknown, window: Window }

local liveWindows = {}
local sessionStore: { [string]: { Entry } } = {}

-- owner is unique to one load of the library, so a script that makes the same window twice in
-- one run keeps both.
function liveWindows.claim(owner: unknown, name: string, configPath: string, window: any)
    local store = sessionStore

    local key = name .. "\n" .. configPath
    local kept = { { owner = owner, window = window :: Window } }
    local previous = {}
    local registered: { Entry } = store[key] or {}
    for _, entry in registered do
        if entry.window.unloaded then
            continue
        end
        if entry.owner == owner then
            table.insert(kept, entry)
        else
            table.insert(previous, entry.window)
        end
    end
    store[key] = kept
    -- Release the registration as soon as the native window unloads. Do not keep
    -- every distinct configuration/name alive until another window with that key.
    window._releaseLiveWindow = function()
        local current=store[key]
        if not current then return end
        local nextEntries={}
        for _,entry in current do
            if entry.window~=window and not entry.window.unloaded then table.insert(nextEntries,entry) end
        end
        store[key]=if #nextEntries>0 then nextEntries else nil
    end

    for _, old in previous do
        -- it may come from another release, so a failure there mustn't stop the new window
        pcall(function()
            old:Unload()
        end)
    end
end

return liveWindows
