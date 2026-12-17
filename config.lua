Config = {}

Config.GiftInterval = 30 * 60 -- Seconds; one server-wide round
Config.ExpireAfter = 2 * 60 -- Seconds since placement
Config.ExpireDistance = 100 -- Meters
Config.WarningSeconds = 10
Config.WarningMessage = "You sense a quiet holiday magic in the air..."
Config.MaxArrivalDelay = 120 -- Maximum pending window from award
Config.VehicleExitSeconds = 7
Config.PendingCheckInterval = 250 -- Only while a gift is pending
Config.CheckInterval = 2000 -- Milliseconds
Config.OpenDistance = 3.5 -- Server validation radius
Config.TargetDistance = 2.0
Config.SpawnForwardDistance = 1.25 -- Meters in front of recipient
Config.GiftModels = { 'xm3_prop_xm3_present_01a', 'prop_cs_cardbox_01' }
Config.Label = 'Holiday Gift'
Config.TestCommand = 'holidaygift'
Config.TestAce = 'hexholidaygifts.test'
Config.StashSlots = 20
Config.StashWeight = 100000 -- Grams

Config.AdminCommand = 'holidaygifts'
Config.AdminAce = 'hexholidaygifts.admin'
Config.AdminSessionSeconds = 15 * 60
Config.MaxGiftItemCount = 1000
Config.MaxPresets = 200

Config.AutomaticEnabled = false -- Enable after configuring rewards in the admin UI.
