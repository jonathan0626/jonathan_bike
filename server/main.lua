local rules = BikeRules
local prefix = 'jonathan_bike:'
local sessions, byVehicle, lastStart = {}, {}, {}
local serial, running = 0, false
local missing = '找不到隨身載具道具。'
local restricted = '此區域禁止使用隨身載具。'
local timeout = '載具準備逾時，請重新使用道具。'

local function count(player, bike)
    local item = player and player.getInventoryItem(bike.itemName)
    return item and item.count or 0
end

local function consume(ride, player)
    if ride.charged then return true end
    local before = count(player, ride.bike)
    if before < 1 then return false end
    -- Only the ESX usable-item callback sets ride.bike. No network event
    -- accepts an item name, vehicle handle, damage or inventory quantity.
    ride.charged = true
    player.removeInventoryItem(ride.bike.itemName, 1)
    return count(player, ride.bike) == before - 1
end

local function matches(ride)
    local v = ride.vehicle
    return v and byVehicle[v] == ride and DoesEntityExist(v)
        and (GetEntityModel(v) & 0xffffffff) == (ride.hash & 0xffffffff)
        and (not ride.netId or NetworkGetNetworkIdFromEntity(v) == ride.netId)
end

local function finish(ride, reason, silent)
    if sessions[ride.src] ~= ride then return end
    sessions[ride.src] = nil
    local v = ride.vehicle
    if v and byVehicle[v] == ride then
        local owned = matches(ride)
        byVehicle[v] = nil
        if owned then DeleteEntity(v) end
    end
    if not silent then TriggerClientEvent(prefix .. 'finish', ride.src, ride.id, reason) end
end

-- Forget a removed entity before its handle can be recycled.
AddEventHandler('entityRemoved', function(entity)
    local ride = byVehicle[entity]
    if ride then
        byVehicle[entity] = nil
        finish(ride)
    end
end)

local function eligible(ride)
    local src, ped = ride.src, ride.ped
    if GetPlayerPed(src) ~= ped or not DoesEntityExist(ped) or GetEntityHealth(ped) <= 0
        or GetPlayerRoutingBucket(src) ~= ride.bucket then
        finish(ride)
        return
    end
    if rules.restricted(GetEntityCoords(ped)) then return finish(ride, restricted) end
    local player = ESX.GetPlayerFromId(src)
    if not player or (not ride.charged and count(player, ride.bike) < 1) then
        return finish(ride, missing)
    end
    return player
end

local function update(ride, now)
    local player = eligible(ride)
    if not player then return end
    local ped, v = ride.ped, ride.vehicle
    if not v then
        if rules.elapsed(now, ride.created) >= ride.limit then return finish(ride, timeout) end
        if GetVehiclePedIsIn(ped, false) ~= 0 then finish(ride) end
        return
    end
    if not matches(ride) or GetEntityRoutingBucket(v) ~= ride.bucket then return finish(ride) end
    if not ride.started then
        if rules.elapsed(now, ride.spawned) >= Config.MountTimeoutMs then return finish(ride, timeout) end
        if not ride.netId then
            -- A new server-created entity may need a tick to register.
            local netId = NetworkGetNetworkIdFromEntity(v)
            if not netId or netId <= 0 then return end
            ride.netId = netId
            TriggerClientEvent(prefix .. 'mount', ride.src, ride.id, netId)
        end
        local driver = GetPedInVehicleSeat(v, -1)
        if driver ~= 0 and driver ~= ped then return finish(ride) end
        if driver ~= ped or GetVehiclePedIsIn(ped, false) ~= v then return end
        ride.started, ride.health, ride.damage = now, GetVehicleEngineHealth(v), 0
        if ride.bike.removeOnUse and not consume(ride, player) then return finish(ride, missing) end
    elseif GetPedInVehicleSeat(v, -1) ~= ped or GetVehiclePedIsIn(ped, false) ~= v then
        return finish(ride)
    end

    local remaining = rules.wear(ride, now, GetVehicleEngineHealth(v))
    if remaining == 0 then
        if not consume(ride, player) then return finish(ride, missing) end
        return finish(ride, '隨身載具已損壞。')
    end
    local percent = math.ceil(remaining * 100 / ride.bike.maxDurability)
    if percent ~= ride.percent then
        ride.percent = percent
        TriggerClientEvent(prefix .. 'health', ride.src, ride.id, remaining)
    end
end

-- One monitor for all pending and active rides. No idle player scans.
local function poll(ride, now)
    -- An unavailable inventory bridge must not strand every other rider.
    local ok, err = pcall(update, ride, now)
    if not ok then
        print(('[jonathan_bike] Ride update failed: %s'):format(err))
        finish(ride, '載具狀態無法更新，請稍後再試。')
    end
end

local function monitor()
    if running then return end
    running = true
    CreateThread(function()
        while next(sessions) do
            Wait(500)
            local now = GetGameTimer()
            for _, ride in pairs(sessions) do poll(ride, now) end
        end
        running = false
    end)
end

local function use(src, bike)
    local current = sessions[src]
    if current then return finish(current, current.started and '已收回隨身載具。' or nil) end
    local now, ped = GetGameTimer(), GetPlayerPed(src)
    if lastStart[src] and rules.elapsed(now, lastStart[src]) < 1000 then return end
    if ped == 0 or not DoesEntityExist(ped) or GetEntityHealth(ped) <= 0 then return end
    if count(ESX.GetPlayerFromId(src), bike) < 1 then return end
    if GetVehiclePedIsIn(ped, false) ~= 0 then
        return TriggerClientEvent(prefix .. 'notice', src, '請先離開目前的載具。')
    end
    if rules.restricted(GetEntityCoords(ped)) then
        return TriggerClientEvent(prefix .. 'notice', src, restricted)
    end
    lastStart[src] = now
    serial = serial + 1
    sessions[src] = {
        src = src, ped = ped, bucket = GetPlayerRoutingBucket(src), bike = bike,
        id = serial, created = now, hash = GetHashKey(bike.spawnModel),
        limit = (bike.canChooseColor and Config.ColorTimeoutMs or 0) + Config.LoadTimeoutMs + 2000,
    }
    TriggerClientEvent(prefix .. 'prepare', src, serial, bike.name)
    monitor()
end

for _, bike in pairs(rules.models) do
    ESX.RegisterUsableItem(bike.itemName, function(src) use(src, bike) end)
end

RegisterNetEvent(prefix .. 'spawn', function(id)
    local ride = sessions[source]
    if not ride or ride.id ~= id or ride.vehicle then return end
    local now = GetGameTimer()
    if rules.elapsed(now, ride.created) >= ride.limit then return finish(ride, timeout) end
    if not eligible(ride) then return end
    local ped = ride.ped
    if GetVehiclePedIsIn(ped, false) ~= 0 then return finish(ride) end
    local p = GetEntityCoords(ped)
    local v = CreateVehicleServerSetter(ride.hash, ride.bike.vehicleType or 'bike',
        p.x, p.y, p.z, GetEntityHeading(ped))
    if not v or v == 0 or not DoesEntityExist(v) then return finish(ride, '無法建立載具。') end
    ride.spawned, ride.vehicle, byVehicle[v] = now, v, ride
    SetEntityRoutingBucket(v, ride.bucket)
    poll(ride, now)
end)

RegisterNetEvent(prefix .. 'cancel', function(id)
    local ride = sessions[source]
    if ride and ride.id == id then finish(ride) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    if sessions[src] then finish(sessions[src], nil, true) end
    lastStart[src] = nil
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, ride in pairs(sessions) do finish(ride, nil, true) end
end)
