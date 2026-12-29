--!nonstrict
-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.
-- Modified for this Studio-only visual preview: no host/executor/network access.
local resolver={Enum={AssetDownloadUrl={RoProxyDownloadUrl=""}}}
export type AssetResolver = any
function resolver.new() return setmetatable({}, {__index=resolver}) end
function resolver.resolve(_,v) return v end
function resolver.getAssetContentFromUrl() return nil end
function resolver.getAssetContentFromId() return nil end
return resolver
