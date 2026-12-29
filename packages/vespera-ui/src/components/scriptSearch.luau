--!nonstrict
-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.
-- Modified for this Studio-only visual preview: no host/executor/network access.
-- This optional upstream network-dependent overlay is unavailable in Studio.
local search={}
function search.start() return false end
function search.close() end
function search.destroy() end
function search.toggle() return false end
return search
