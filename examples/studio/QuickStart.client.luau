--!nonstrict
-- Vespera UI example, MPL-2.0; local Studio preview only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VesperaUI = require(ReplicatedStorage:WaitForChild("VesperaUI"))
local window = VesperaUI:CreateWindow({
    name = "Vespera UI", subtitle = "Quick start",
    sidebarLayout = false,
    configuration = { autoSave = false, autoLoad = false },
})
local tab = window:CreateTab({ name = "Home" })
tab:CreateSection({ name = "Local controls" })
tab:CreateToggle({ name = "Preview mode", value = false, callback = function(enabled)
    print("Local preview mode:", enabled)
end })
tab:CreateSlider({ name = "Intensity", range = {0, 100}, increment = 5, value = 35, numericInput = true })
tab:CreateButton({ name = "Notify", callback = function()
    window:Notify({ title = "Vespera UI", content = "Local sample notification." })
end })
tab:CreateAreaChart({Title="Sample trend",Data={8,12,10,18,23,28},Height=260})
window:Navigate(tab)
