local prefix = 'hex-holidaygifts:'
local option = 'hex_holidaygift_open'
local openedStash
local pendingToken
local box, current, generation = nil, nil, 0
local function remove()
    if box then
        if GetResourceState('ox_target') == 'started' then
            exports.ox_target:removeLocalEntity(box, option)
        end
        if DoesEntityExist(box) then DeleteEntity(box) end
        box = nil
    end
end
local function clear()
    if openedStash then
        -- Removing the temporary stash on the server closes its own viewers.
        -- Never close an unrelated inventory here.
        openedStash = nil
    end
    generation = generation + 1
    current = nil
    pendingToken = nil
    remove()
end
RegisterNetEvent(prefix .. 'clear', function(stash, token)
    if token and token ~= current and token ~= pendingToken then return end
    clear()
end)
RegisterNetEvent(prefix .. 'prepare', function(token, initiallyInVehicle)
    clear()
    pendingToken = token
    local rev = generation
    CreateThread(function()
        local started = GetGameTimer()
        local deadline = started + Config.MaxArrivalDelay * 1000
        local wasInside = initiallyInVehicle == true
        local arrival = started + Config.WarningSeconds * 1000
        if wasInside then arrival = nil end
        local nextReady = 0
        while rev == generation and GetGameTimer() < deadline do
            local now = GetGameTimer()
            local ped = PlayerPedId()
            local inside = IsPedInAnyVehicle(ped, false)
            if inside then
                arrival = nil
            elseif wasInside then
                arrival = now + Config.VehicleExitSeconds * 1000
            end
            wasInside = inside
            if not inside and arrival and now >= arrival and now >= nextReady
                and not IsEntityDead(ped) and not IsPedFatallyInjured(ped)
                and not IsEntityInAir(ped) and not IsPedFalling(ped)
                and not IsPedSwimming(ped) and not IsPedRagdoll(ped)
                and not LocalPlayer.state.invOpen and not IsNuiFocused()
                and GetEntitySpeed(ped) < 2.0 then
                nextReady = now + 500
                TriggerServerEvent(prefix .. 'ready', token)
            end
            Wait(Config.PendingCheckInterval)
        end
    end)
end)
RegisterNetEvent(prefix .. 'place', function(token, x, y, z)
    clear()
    current = token
    local rev = generation
    CreateThread(function()
        local model
        for _, name in ipairs(Config.GiftModels) do
            local hash = joaat(name)
            if IsModelInCdimage(hash) and IsModelValid(hash) then
                RequestModel(hash)
                local deadline = GetGameTimer() + 5000
                while not HasModelLoaded(hash) and GetGameTimer() < deadline and rev == generation do Wait(50) end
                if rev ~= generation then SetModelAsNoLongerNeeded(hash); return end
                if HasModelLoaded(hash) then model = hash; break end
                SetModelAsNoLongerNeeded(hash)
            end
        end
        if not model then
            TriggerEvent('QBCore:Notify', 'Unable to load the holiday gift prop.', 'error')
            return
        end
        if rev ~= generation then SetModelAsNoLongerNeeded(model); return end
        -- Ped coordinates are near the body's center. Start at foot level, then
        -- use local collision to place the box on the current floor.
        local obj = CreateObjectNoOffset(model, x, y, z - 0.85, false, false, false)
        SetModelAsNoLongerNeeded(model)
        if obj == 0 then return end
        box = obj
        SetEntityAsMissionEntity(obj, true, true)
        PlaceObjectOnGroundProperly(obj)
        FreezeEntityPosition(obj, true)
        SetEntityCollision(obj, true, true)
        exports.ox_target:addLocalEntity(obj, {{
            name = option, icon = 'fa-solid fa-gift', label = 'Open Holiday Gift',
            distance = Config.TargetDistance,
            onSelect = function()
                if current == token and box == obj then TriggerServerEvent(prefix .. 'open', token) end
            end
        }})
    end)
end)
RegisterNetEvent(prefix .. 'openStash', function(token, id)
    if current == token then
        if exports.ox_inventory:openInventory('stash', id) then openedStash = id end
    end
end)
AddEventHandler('QBCore:Client:OnPlayerUnload', clear)
AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then clear() end
end)

-- NUI is completely hidden and event-driven when closed.
local adminToken
local function closeAdmin(send)
    if not adminToken then return end
    local token = adminToken
    adminToken = nil
    SetNuiFocus(false, false)
    SendNUIMessage({action = 'hide'})
    if send then TriggerServerEvent(prefix .. 'admin:close', token) end
end
RegisterNetEvent(prefix .. 'admin:data', function(data)
    adminToken = data.token
    SetNuiFocus(true, true)
    SendNUIMessage({action = 'data', data = data})
end)
RegisterNetEvent(prefix .. 'admin:result', function(token, ok, message, extra)
    if token == adminToken then
        SendNUIMessage({action = 'result', ok = ok, message = message, extra = extra})
    end
end)
RegisterNUICallback('close', function(_, cb)
    closeAdmin(true)
    cb({ok = true})
end)
RegisterNUICallback('refresh', function(_, cb)
    if adminToken then TriggerServerEvent(prefix .. 'admin:refresh', adminToken) end
    cb({ok = adminToken ~= nil})
end)
RegisterNUICallback('send', function(data, cb)
    if adminToken then
        data.token = adminToken
        TriggerServerEvent(prefix .. 'admin:send', data)
    end
    cb({ok = adminToken ~= nil})
end)
RegisterNUICallback('save', function(data, cb)
    if adminToken then
        data.token = adminToken
        TriggerServerEvent(prefix .. 'admin:save', data)
    end
    cb({ok = adminToken ~= nil})
end)
AddEventHandler('QBCore:Client:OnPlayerUnload', function() closeAdmin(true) end)
AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then closeAdmin(false) end
end)

RegisterNUICallback("toggle", function(data, cb)
    if adminToken then data.token = adminToken; TriggerServerEvent(prefix .. "admin:toggle", data) end
    cb({ok = adminToken ~= nil})
end)

RegisterNUICallback('testAll', function(_, cb)
    if adminToken then TriggerServerEvent(prefix .. 'admin:testAll', adminToken) end
    cb({ok = adminToken ~= nil})
end)

for _, action in ipairs({'frequency', 'delete'}) do
    RegisterNUICallback(action, function(data, cb)
        if adminToken then data.token = adminToken; TriggerServerEvent(prefix .. 'admin:' .. action, data) end
        cb({ok = adminToken ~= nil})
    end)
end
