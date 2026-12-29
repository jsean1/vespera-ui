--!nonstrict
-- Copyright (c) 2026 Corridon Capital
-- This Source Code Form is subject to the terms of the Mozilla Public
-- License, v. 2.0. If a copy of the MPL was not distributed with this
-- file, You can obtain one at https://mozilla.org/MPL/2.0/.
-- Modified for this Studio-only visual preview: no host/executor/network access.
local services = require(script.Parent.services)
local runtime = {}
runtime.runService = services.getService("RunService")
assert(runtime.runService:IsStudio() and runtime.runService:IsClient(), "Vespera UI requires Roblox Studio client Play")
runtime.secureMode = false
runtime.workspace = services.getService("Workspace")
runtime.userInputService = services.getService("UserInputService")
runtime.guiService = services.getService("GuiService")
runtime.localPlayer = services.getService("Players").LocalPlayer
assert(runtime.localPlayer, "LocalPlayer required")
runtime.tweenService = services.getService("TweenService")
runtime.httpService = services.getService("HttpService")
runtime.textService = services.getService("TextService")
runtime.replicatedStorage = services.getService("ReplicatedStorage")
runtime.localizationService = services.getService("LocalizationService")
runtime.guiContainer = runtime.localPlayer:WaitForChild("PlayerGui")
export type RuntimeState = typeof(runtime)
return runtime
