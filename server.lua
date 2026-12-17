local QB = exports['qb-core']:GetCoreObject()
local ox = exports.ox_inventory
local sessions, stashes, pool, hooks, active = {}, {}, {}, {}, {}
local scheduleCheck
local tests, advanceTest = {}, nil
local checkScheduled = false
local totalWeight, serial = 0, 0
local ready = false
local automatic = Config.AutomaticEnabled
local interval = Config.GiftInterval
local timerGeneration = 0
local scheduleRound
local prefix = 'hex-holidaygifts:'
local menus, menuSerial, presetRevision = {}, 0, 0
local presetsPath = 'admin-presets.json'
local function log(msg) print(('[hex-holidaygifts] %s'):format(msg)) end
local function notify(src, text, kind, duration)
    TriggerClientEvent('QBCore:Notify', src, text, kind or 'primary', duration or 6000)
end
local function copy(value)
    if type(value) ~= 'table' then return value end
    local result = {}
    for k,v in pairs(value) do result[k] = copy(v) end
    return result
end
local function character(src)
    local player = QB.Functions.GetPlayer(src)
    return player and player.PlayerData and player.PlayerData.citizenid
end
local function incapacitated(src)
    local p = QB.Functions.GetPlayer(src)
    local m = p and p.PlayerData.metadata or {}
    local ped = GetPlayerPed(src)
    return m.isdead or m.inlaststand or ped == 0 or GetEntityHealth(ped) <= 0
end
local function position(src)
    local ped = GetPlayerPed(src)
    if ped == 0 or not DoesEntityExist(ped) then return end
    return GetEntityCoords(ped), GetPlayerRoutingBucket(src)
end
local function valid(s)
    return s and sessions[s.src] == s and character(s.src) == s.cid
end
local function near(s)
    if not valid(s) or not s.pos or GetGameTimer() - s.spawnedAt >= Config.ExpireAfter * 1000 then return false end
    local pos, bucket = position(s.src)
    return pos and bucket == s.bucket and #(pos - s.pos) <= Config.OpenDistance
end
local function loadPool()
    pool, totalWeight = {}, 0
    for i, combo in ipairs(GiftCombinations) do
        local good = type(combo.weight) == 'number' and combo.weight > 0
            and combo.weight % 1 == 0 and type(combo.items) == 'table' and #combo.items > 0
        local worstSlots, weight = 0, 0
        if good then
            for _, item in ipairs(combo.items) do
                local def = type(item) == 'table' and type(item[1]) == 'string' and ox:Items(item[1])
                local n = type(item) == 'table' and item[2]
                if not def or type(n) ~= 'number' or n <= 0 or n % 1 ~= 0
                    or (item[3] ~= nil and type(item[3]) ~= 'table') then
                    good = false; break
                end
                worstSlots = worstSlots + (def.stack == false and n or 1)
                weight = weight + (def.weight or 0) * n
            end
        end
        if good and worstSlots <= Config.StashSlots and weight <= Config.StashWeight then
            pool[#pool+1] = combo
            totalWeight = totalWeight + combo.weight
        else
            log(('Skipping invalid combination #%s (%s). Check item names, counts and capacity.'):format(i, tostring(combo.name)))
        end
    end
    log(('%d valid gift combinations.'):format(#pool))
end
local function roll()
    if totalWeight < 1 then return end
    local r = math.random(totalWeight)
    for _, combo in ipairs(pool) do
        r = r - combo.weight
        if r <= 0 then return copy(combo.items) end
    end
end
local function unregisterHooks()
    if GetResourceState('ox_inventory') == 'started' then
        for _, hook in ipairs(hooks) do ox:removeHooks(hook) end
    end
    hooks = {}
end
local function clear(src, continueTest)
    if not continueTest then tests[src] = nil end
    local s = sessions[src]
    if not s then return end
    sessions[src], active[src] = nil, nil
    TriggerClientEvent(prefix .. 'clear', src, s.stash, s.token)
    if s.stash then
        if GetResourceState('ox_inventory') == 'started' then
            local ok, err = pcall(function() ox:RemoveInventory(s.stash) end)
            if not ok then log(tostring(err)) end
        end
        stashes[s.stash] = nil
        if not next(stashes) then unregisterHooks() end
    end
    if continueTest and tests[src] then
        local t = tests[src]
        Citizen.SetTimeout(500, function()
            if ready and tests[src] == t and not sessions[src] then advanceTest(src) end
        end)
    end
end
local function award(src, customItems, testGift)
    if not ready or sessions[src] or (tests[src] and not testGift) then return false end
    local cid = character(src)
    local items = customItems and copy(customItems) or roll()
    if not cid or not items then return false end
    serial = serial + 1
    local now = GetGameTimer()
    local ped = GetPlayerPed(src)
    local inVehicle = ped ~= 0 and GetVehiclePedIsIn(ped, false) ~= 0
    local s = {src = src, cid = cid, token = serial, items = items,
        arrival = now + Config.WarningSeconds * 1000,
        deadline = now + Config.MaxArrivalDelay * 1000,
        inVehicle = inVehicle, vehicleWait = inVehicle}
    sessions[src] = s
    notify(src, Config.WarningMessage, 'primary', Config.WarningSeconds * 1000)
    TriggerClientEvent(prefix .. 'prepare', src, serial, inVehicle)
    -- Only pending sessions have a vehicle monitor. The deadline never moves.
    local function checkPending()
        if not ready or sessions[src] ~= s or s.pos then return end
        local tick = GetGameTimer()
        if not valid(s) then clear(src); return end
        if tick >= s.deadline then
            if tests[src] then notify(src, 'Test gift forfeited: delivery window expired. Continuing to next preset.', 'error') end
            clear(src, true)
            return
        end
        local ped = GetPlayerPed(src)
        if ped ~= 0 and DoesEntityExist(ped) then
            local inside = GetVehiclePedIsIn(ped, false) ~= 0
            if inside then
                s.vehicleWait = true
                s.arrival = nil
            elseif s.inVehicle then
                s.arrival = tick + Config.VehicleExitSeconds * 1000
            end
            s.inVehicle = inside
        end
        Citizen.SetTimeout(Config.PendingCheckInterval, checkPending)
    end
    Citizen.SetTimeout(Config.PendingCheckInterval, checkPending)
    return true
end
RegisterNetEvent(prefix .. 'ready', function(token)
    local src = source
    local s = sessions[src]
    if not ready or not s or s.token ~= token or s.pos or not valid(s) then return end
    local now = GetGameTimer()
    if now >= s.deadline or incapacitated(src) or Player(src).state.invOpen then return end
    local ped = GetPlayerPed(src)
    if ped == 0 or not DoesEntityExist(ped) then return end
    if GetVehiclePedIsIn(ped, false) ~= 0 then
        s.inVehicle, s.vehicleWait, s.arrival = true, true, nil
        return
    end
    if s.inVehicle or not s.arrival or now < s.arrival then return end
    local pos, bucket = position(src)
    if not pos then return end
    local heading = math.rad(GetEntityHeading(ped))
    pos = vector3(pos.x - math.sin(heading) * Config.SpawnForwardDistance,
        pos.y + math.cos(heading) * Config.SpawnForwardDistance, pos.z)
    s.pos, s.bucket, s.spawnedAt = pos, bucket, now
    active[src] = s
    scheduleCheck()
    TriggerClientEvent(prefix .. 'place', src, s.token, pos.x, pos.y, pos.z)
    notify(src, 'A little holiday magic has left you a gift! Third-eye your present.', 'success')
end)
advanceTest = function(src)
    local t = tests[src]
    if not t or sessions[src] then return end
    if not ready or character(src) ~= t.cid or not IsPlayerAceAllowed(src, Config.AdminAce) then tests[src] = nil; return end
    t.index = t.index + 1
    local gift = t.gifts[t.index]
    if not gift then tests[src] = nil; notify(src, ("All %d preset tests finished."):format(#t.gifts), "success"); return end
    if not award(src, gift.items, true) then
        t.index = t.index - 1
        Citizen.SetTimeout(1000, function()
            if ready and tests[src] == t and not sessions[src] then advanceTest(src) end
        end)
        return
    end
    local contents = {}
    for _, item in ipairs(gift.items) do
        local def = ox:Items(item[1])
        contents[#contents + 1] = ('%s x %d'):format(def and def.label or item[1], item[2])
    end
    notify(src, {
        text = ("Testing preset %d/%d: %s"):format(t.index, #t.gifts, gift.name),
        caption = "Expected contents: " .. table.concat(contents, ", ")
    }, "primary", Config.WarningSeconds * 1000)
end
local function invId(value)
    return type(value) == 'table' and value.id or value
end
local function registerHooks()
    if #hooks > 0 then return end
    hooks[1] = ox:registerHook('openInventory', function(p)
        local s = stashes[p.inventoryId]
        if s then return s.src == p.source and s.stash == p.inventoryId and near(s) end
    end)
    hooks[2] = ox:registerHook('swapItems', function(p)
        local from, to = invId(p.fromInventory), invId(p.toInventory)
        local s, destination = stashes[from], stashes[to]
        if not s and not destination then return end
        -- Only moving or stacking gifts OUT into the owner's personal inventory.
        return s ~= nil and destination == nil and s.src == p.source and near(s)
            and to == p.source and p.toType == 'player'
            and (p.action == 'move' or p.action == 'stack')
    end)
end
RegisterNetEvent(prefix .. 'open', function(token)
    local src = source
    local s = sessions[src]
    if not ready or not s or s.token ~= token or not near(s) then return end
    local now = os.time()
    if s.lastRequest and now - s.lastRequest < 1 then return end
    s.lastRequest = now
    if not s.stash then
        local ok, id = pcall(function()
            return ox:CreateTemporaryStash({
                label = Config.Label, slots = Config.StashSlots, maxWeight = Config.StashWeight,
                items = copy(s.items), coords = s.pos
            })
        end)
        if not ok or not id then
            log('Could not create gift stash: ' .. tostring(id))
            notify(src, 'Your gift could not open. Please try again later.', 'error')
            return
        end
        s.stash = id
        stashes[id] = s
        registerHooks()
        s.lastCount = 0
        for _, item in ipairs(s.items) do s.lastCount = s.lastCount + item[2] end
        s.items = nil -- Never create a second copy of the rewards.
    end
    TriggerClientEvent(prefix .. 'openStash', src, token, s.stash)
end)
AddEventHandler('playerDropped', function() menus[source] = nil; clear(source) end)
AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    src = tonumber(src) or tonumber(source)
    if src then menus[src] = nil; clear(src) end
end)
RegisterCommand(Config.TestCommand, function(src, args)
    if src ~= 0 and not IsPlayerAceAllowed(src, Config.TestAce) then return end
    if args[1] == 'all' then
        for _, id in ipairs(GetPlayers()) do award(tonumber(id)) end
    else
        local id = tonumber(args[1]) or src
        if id > 0 then award(id) else log('Usage: holidaygift [server ID|all]') end
    end
end, false)
-- Admin gift design and delivery. The UI is never an authority for rewards.
local function allowed(src)
    return src > 0 and IsPlayerAceAllowed(src, Config.AdminAce) and character(src) ~= nil
end
local function denseArray(value, limit)
    if type(value) ~= 'table' then return false end
    local n = #value
    if n > limit then return false end
    local count = 0
    for k in pairs(value) do
        if type(k) ~= 'number' or k % 1 ~= 0 or k < 1 or k > n then return false end
        count = count + 1
    end
    return count == n
end
local function packageItems(rows, previous)
    if not denseArray(rows, Config.StashSlots) or #rows == 0 then return nil, 'Select at least one item.' end
    local items, seen, slots, weight = {}, {}, 0, 0
    for _, row in ipairs(rows) do
        if type(row) ~= 'table' or type(row.name) ~= 'string' or #row.name > 128
            or type(row.count) ~= 'number' or row.count % 1 ~= 0 or row.count < 1
            or row.count > Config.MaxGiftItemCount or seen[row.name] then
            return nil, 'Invalid item or quantity.'
        end
        local def = ox:Items(row.name)
        if not def then return nil, 'Unknown inventory item: ' .. row.name end
        seen[row.name] = true
        slots = slots + (def.stack == false and row.count or 1)
        weight = weight + (def.weight or 0) * row.count
        local metadata
        if previous then
            for _, old in ipairs(previous) do
                if old[1] == row.name then metadata = copy(old[3]); break end
            end
        end
        items[#items+1] = {row.name, row.count, metadata}
    end
    if slots > Config.StashSlots or weight > Config.StashWeight then return nil, 'Package exceeds gift inventory capacity.' end
    return items
end
local function publicPresets()
    local list = {}
    for i, combo in ipairs(GiftCombinations) do
        local rows = {}
        for _, item in ipairs(combo.items or {}) do
            rows[#rows+1] = {name = item[1], count = item[2]}
        end
        list[i] = {name = tostring(combo.name or i), weight = combo.weight, items = rows}
    end
    return list
end
local function storedPresets()
    local raw = LoadResourceFile(GetCurrentResourceName(), presetsPath)
    if not raw or #raw > 1024 * 1024 then return end
    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' or data.version ~= 1
        or not denseArray(data.combos, Config.MaxPresets) or #data.combos < 1 then
        log('Invalid admin-presets.json; using gifts.lua defaults.'); return
    end
    -- Treat the local JSON as data only. Check shape before normal pool validation.
    for _, c in ipairs(data.combos) do
        if type(c) ~= 'table' or type(c.name) ~= 'string' or type(c.weight) ~= 'number'
            or not denseArray(c.items, Config.StashSlots) then
            log('Invalid saved preset; using gifts.lua defaults.'); return
        end
        for _, it in ipairs(c.items) do
            if type(it) ~= 'table' or type(it[1]) ~= 'string' or type(it[2]) ~= 'number' then
                log('Invalid saved preset item; using gifts.lua defaults.'); return
            end
        end
    end
    GiftCombinations = data.combos
    if type(data.interval) == "number" and data.interval % 60 == 0 and data.interval >= 60 and data.interval <= 86400 then interval = data.interval end
    if type(data.automatic) == "boolean" then automatic = data.automatic end
    log('Loaded saved admin gift presets.')
end
local function adminData(src, m)
    local items, players = {}, {}
    for key, def in pairs(ox:Items() or {}) do
        if type(key) == 'string' and type(def) == 'table' then
            items[#items+1] = {name = key, label = tostring(def.label or key),
                stack = def.stack ~= false, weight = def.weight or 0}
        end
    end
    table.sort(items, function(a,b) return a.label:lower() < b.label:lower() end)
    m.players = {}
    for _, id in ipairs(GetPlayers()) do
        local n = tonumber(id)
        local p = QB.Functions.GetPlayer(n)
        if p and p.PlayerData and p.PlayerData.citizenid then
            local c = p.PlayerData.charinfo or {}
            local name = ((c.firstname or '') .. ' ' .. (c.lastname or '')):match('^%s*(.-)%s*$')
            if name == '' then name = GetPlayerName(n) or ('Player ' .. n) end
            m.players[n] = p.PlayerData.citizenid
            players[#players+1] = {id = n, name = name, busy = sessions[n] ~= nil}
        end
    end
    table.sort(players, function(a,b) return a.id < b.id end)
    TriggerClientEvent(prefix .. 'admin:data', src, {
        token = m.token, items = items, players = players, presets = publicPresets(),
        automatic = automatic, interval = interval / 60, revision = presetRevision, maxCount = Config.MaxGiftItemCount,
        maxSlots = Config.StashSlots, maxWeight = Config.StashWeight, maxPresets = Config.MaxPresets
    })
end
local function reply(src, token, ok, message, extra)
    TriggerClientEvent(prefix .. 'admin:result', src, token, ok, message, extra)
end
local function adminAuth(src, token)
    local m = menus[src]
    if not ready or not allowed(src) or not m or m.token ~= token
        or m.cid ~= character(src) or os.time() >= m.expires then
        if m and (not allowed(src) or os.time() >= m.expires) then menus[src] = nil end
        return nil
    end
    return m
end
RegisterCommand(Config.AdminCommand, function(src)
    if not ready or not allowed(src) then
        if src > 0 then notify(src, 'You do not have permission to manage holiday gifts.', 'error') end
        return
    end
    menuSerial = menuSerial + 1
    local m = {token = menuSerial, cid = character(src), expires = os.time() + Config.AdminSessionSeconds}
    menus[src] = m
    adminData(src, m)
end, false)
RegisterNetEvent(prefix .. 'admin:close', function(token)
    local m = menus[source]
    if m and m.token == token then menus[source] = nil end
end)
RegisterNetEvent(prefix .. 'admin:refresh', function(token)
    local src = source
    local m = adminAuth(src, token)
    if not m then return reply(src, token, false, 'Permission or session expired. Reopen the menu.') end
    local now = os.time()
    if m.lastRefresh and now - m.lastRefresh < 2 then return reply(src, token, false, 'Please wait before refreshing.') end
    m.lastRefresh = now
    adminData(src, m)
end)
RegisterNetEvent(prefix .. 'admin:send', function(data)
    local src = source
    if type(data) ~= 'table' then return end
    local m = adminAuth(src, data.token)
    if not m then return reply(src, data.token, false, 'Permission or session expired. Reopen the menu.') end
    local now = os.time()
    if m.lastSend and now - m.lastSend < 3 then return reply(src, data.token, false, 'Please wait before sending again.') end
    m.lastSend = now
    local items, err = packageItems(data.items)
    if not items then return reply(src, data.token, false, err) end
    local targets = {}
    if data.mode == 'all' then
        for _, id in ipairs(GetPlayers()) do local n = tonumber(id); if character(n) then targets[n] = true end end
    elseif data.mode == 'selected' and denseArray(data.players, 1024) then
        for _, n in ipairs(data.players) do
            if type(n) ~= 'number' or n < 1 or n % 1 ~= 0 or not m.players[n] then
                return reply(src, data.token, false, 'Invalid player selection. Refresh the list.')
            end
            targets[n] = m.players[n]
        end
    else return reply(src, data.token, false, 'Choose recipients.') end
    local sent, skipped, gone, delivered = 0, 0, 0, {}
    for id, expected in pairs(targets) do
        local cid = character(id)
        if not cid or (expected ~= true and cid ~= expected) then gone = gone + 1
        elseif award(id, items) then sent = sent + 1; delivered[#delivered+1] = tostring(id)
        else skipped = skipped + 1 end
    end
    local summary = ('Sent to %d player(s). %d already had gifts; %d unavailable.'):format(sent, skipped, gone)
    local audit = {}
    for _, it in ipairs(items) do audit[#audit+1] = it[1] .. ' x' .. it[2] end
    log(('Admin %d manual gift: %s | recipients: %s | %s'):format(src, table.concat(audit, ', '), table.concat(delivered, ', '), summary))
    reply(src, data.token, sent > 0, summary)
end)
RegisterNetEvent(prefix .. 'admin:testAll', function(token)
    local src = source
    local m = adminAuth(src, token)
    if not m then return reply(src, token, false, 'Permission or session expired.') end
    if sessions[src] or tests[src] then return reply(src, token, false, 'Finish your current gift or test first.') end
    local gifts = {}
    for i = 1, #GiftCombinations do
        local combo = GiftCombinations[i]
        local found = false
        for _, validCombo in ipairs(pool) do if validCombo == combo then found = true; break end end
        if not found then return reply(src, token, false, ('Preset %d is invalid. Save valid rewards first.'):format(i)) end
        gifts[i] = copy(combo)
    end
    tests[src] = {cid = character(src), gifts = gifts, index = 0}
    reply(src, token, true, ('Testing all %d saved presets. Close the menu to collect gifts.'):format(#gifts))
    advanceTest(src)
    log(('Admin %d started all-preset test.'):format(src))
end)
RegisterNetEvent(prefix .. 'admin:save', function(data)
    local src = source
    if type(data) ~= 'table' then return end
    local m = adminAuth(src, data.token)
    if not m then return reply(src, data.token, false, 'Permission or session expired. Reopen the menu.') end
    local now = os.time()
    if m.lastSave and now - m.lastSave < 2 then return reply(src, data.token, false, 'Please wait before saving again.') end
    m.lastSave = now
    if data.revision ~= presetRevision then return reply(src, data.token, false, 'Another admin updated the presets. Refresh before saving.') end
    local i, name, weight = data.index, data.name, data.weight
    if type(i) ~= 'number' or i % 1 ~= 0 or i < 1 or i > #GiftCombinations + 1 or i > Config.MaxPresets
        or type(name) ~= 'string' or #name > 64 or not name:match('%S')
        or type(weight) ~= 'number' or weight % 1 ~= 0 or weight < 1 or weight > 100000 then
        return reply(src, data.token, false, 'Invalid preset name, index or weight.')
    end
    local previous = GiftCombinations[i]
    local items, err = packageItems(data.items, previous and previous.items)
    if not items then return reply(src, data.token, false, err) end
    local updated = copy(GiftCombinations)
    updated[i] = {name = name, weight = weight, items = items}
    local encoded = json.encode({version = 1, combos = updated, automatic = automatic, interval = interval})
    if not SaveResourceFile(GetCurrentResourceName(), presetsPath, encoded, #encoded) then
        return reply(src, data.token, false, 'Could not save the preset file. Check server file permissions.')
    end
    GiftCombinations = updated
    presetRevision = presetRevision + 1
    loadPool()
    log(('Admin %d saved automatic gift #%d (%s).'):format(src, i, name))
    reply(src, data.token, true, 'Automatic gift saved. Future rounds use the updated pool.',
        {presets = publicPresets(), revision = presetRevision, index = i})
end)

-- No recurring 2-second idle loop. Only schedule the next check while
-- at least one prop is out. A pending gift awaiting safe arrival is handled
-- by its one-shot expiry timer, not by this monitor.
scheduleCheck = function()
    if not ready or checkScheduled or not next(active) then return end
    checkScheduled = true
    Citizen.SetTimeout(Config.CheckInterval, function()
        checkScheduled = false
        if not ready then return end
        local now = os.time()
        for src, s in pairs(active) do
            if not valid(s) then
                clear(src)
            else
                local pos, bucket = position(src)
                if not pos or bucket ~= s.bucket or #(pos - s.pos) >= Config.ExpireDistance then
                    clear(src, true)
                elseif s.stash then
                    local inv = ox:GetInventory(s.stash)
                    local count = 0
                    if inv and inv.items then
                        for _, item in pairs(inv.items) do count = count + (item.count or 0) end
                    end
                    if count == 0 then
                        clear(src, true)
                        notify(src, 'Happy holidays!', 'success')
                    else
                        s.lastCount = count
                        if GetGameTimer() - s.spawnedAt >= Config.ExpireAfter * 1000 then clear(src, true) end
                    end
                elseif GetGameTimer() - s.spawnedAt >= Config.ExpireAfter * 1000 then
                    clear(src, true)
                end
            end
        end
        scheduleCheck()
    end)
end
RegisterNetEvent(prefix .. "admin:toggle", function(data)
    local src = source
    if type(data) ~= "table" or not adminAuth(src, data.token) then return end
    if type(data.enabled) ~= "boolean" then return end
    if data.enabled and totalWeight < 1 then return reply(src, data.token, false, "Configure valid rewards first.") end
    local encoded = json.encode({version = 1, combos = GiftCombinations, automatic = data.enabled, interval = interval})
    if not SaveResourceFile(GetCurrentResourceName(), presetsPath, encoded, #encoded) then return reply(src, data.token, false, "Could not save setting.") end
    automatic = data.enabled
    scheduleRound()
    reply(src, data.token, true, automatic and "Automatic gifts enabled." or "Automatic gifts disabled.", {automatic = automatic})
end)
scheduleRound = function()
    timerGeneration = timerGeneration + 1
    local generation = timerGeneration
    if not ready or not automatic then return end
    Citizen.SetTimeout(interval * 1000, function()
        if not ready or not automatic or generation ~= timerGeneration then return end
        for _, id in ipairs(GetPlayers()) do award(tonumber(id)) end
        scheduleRound()
    end)
end
RegisterNetEvent(prefix .. 'admin:frequency', function(data)
    local src = source
    if type(data) ~= 'table' or not adminAuth(src, data.token) then return end
    local n = data.minutes
    if type(n) ~= 'number' or n % 1 ~= 0 or n < 1 or n > 1440 then return reply(src, data.token, false, 'Choose 1–1440 whole minutes.') end
    local encoded = json.encode({version = 1, combos = GiftCombinations, automatic = automatic, interval = n * 60})
    if not SaveResourceFile(GetCurrentResourceName(), presetsPath, encoded, #encoded) then return reply(src, data.token, false, 'Could not save frequency.') end
    interval = n * 60
    scheduleRound()
    reply(src, data.token, true, 'Frequency saved. Automatic timer restarted.', {interval = n})
end)
RegisterNetEvent(prefix .. 'admin:delete', function(data)
    local src = source
    if type(data) ~= 'table' or not adminAuth(src, data.token) then return end
    local i = data.index
    if data.revision ~= presetRevision or type(i) ~= 'number' or i % 1 ~= 0 or i < 1 or i > #GiftCombinations or #GiftCombinations <= 1 then return reply(src, data.token, false, 'Cannot delete preset. Refresh; keep at least one preset.') end
    local updated = copy(GiftCombinations)
    table.remove(updated, i)
    local encoded = json.encode({version = 1, combos = updated, automatic = automatic, interval = interval})
    if not SaveResourceFile(GetCurrentResourceName(), presetsPath, encoded, #encoded) then return reply(src, data.token, false, 'Could not save presets.') end
    GiftCombinations = updated
    presetRevision = presetRevision + 1
    loadPool()
    reply(src, data.token, true, 'Preset deleted.', {presets = publicPresets(), revision = presetRevision, index = math.min(i, #updated)})
end)
CreateThread(function()
    storedPresets()
    loadPool()
    ready = true
    scheduleRound()
end)
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    ready = false
    for src in pairs(sessions) do clear(src) end
    unregisterHooks()
end)
