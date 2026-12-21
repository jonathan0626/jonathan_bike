local rules = BikeRules
local prefix = 'jonathan_bike:'
local active

local function fromServer(name, callback)
    RegisterNetEvent(prefix .. name, function(...)
        if source == 65535 then callback(...) end
    end)
end

local function effect()
    if not Config.Effects then return end
    local pos = GetEntityCoords(PlayerPedId())
    CreateThread(function()
        local asset, start = 'scr_rcbarry2', GetGameTimer()
        RequestNamedPtfxAsset(asset)
        while not HasNamedPtfxAssetLoaded(asset) and rules.elapsed(GetGameTimer(), start) < 750 do Wait(25) end
        if HasNamedPtfxAssetLoaded(asset) then
            UseParticleFxAssetNextCall(asset)
            StartParticleFxNonLoopedAtCoord('scr_clown_appears', pos.x, pos.y, pos.z, 0.0, 0.0, 0.0,
                0.3, false, false, false)
        end
        RemoveNamedPtfxAsset(asset)
    end)
end

local function openPicker(ride)
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'openColorUI', session = ride.id, label = ride.bike.label })
end

local function closePicker()
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'closeColorUI' })
end

local function health(ride, first)
    if first then SendNUIMessage({ action = 'showHealthUI', label = ride.bike.label }) end
    SendNUIMessage({ action = 'updateHealth', value = ride.value, max = ride.bike.maxDurability })
end

local function releaseModel(ride)
    if not ride.requested then return end
    ride.requested = false
    SetModelAsNoLongerNeeded(ride.hash)
end

-- The server owns the vehicle. This side only releases UI and streaming state.
local function reset(ride)
    if active ~= ride then return end
    active = nil
    releaseModel(ride)
    if ride.phase == 'choosing' then closePicker() end
    SendNUIMessage({ action = 'hideHealthUI' })
end

local function cancel(ride, reason)
    if active ~= ride then return end
    reset(ride)
    TriggerServerEvent(prefix .. 'cancel', ride.id)
    if reason then ESX.ShowNotification(reason, 'error') end
end

local function readyToSpawn(ride)
    local ped = PlayerPedId()
    return ped == ride.ped and not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false)
        and not rules.restricted(GetEntityCoords(ped))
end

local function load(ride, color)
    if ride.phase == 'choosing' then closePicker() end
    ride.phase, ride.color = 'loading', color
    CreateThread(function()
        if active ~= ride then return end
        local hash = ride.hash
        if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
            return cancel(ride, '無法使用此車款，請確認載具模組已安裝。')
        end
        RequestModel(hash)
        ride.requested = true
        local started = GetGameTimer()
        while active == ride and not HasModelLoaded(hash) do
            if rules.elapsed(GetGameTimer(), started) >= Config.LoadTimeoutMs then
                return cancel(ride, '載具模型載入逾時。')
            end
            Wait(50)
        end
        if active ~= ride then return end
        if not readyToSpawn(ride) then return cancel(ride, '目前無法使用隨身載具。') end
        ride.phase = 'waiting'
        TriggerServerEvent(prefix .. 'spawn', ride.id)
        SetTimeout(Config.MountTimeoutMs + 2000, function()
            if active == ride and ride.phase ~= 'riding' then cancel(ride, '載具同步逾時。') end
        end)
    end)
end

fromServer('notice', function(message)
    ESX.ShowNotification(message)
end)

fromServer('prepare', function(id, name)
    if active and active.id == id then return end
    if active then reset(active) end
    local bike = rules.models[name]
    if not bike then return TriggerServerEvent(prefix .. 'cancel', id) end
    local ride = { id = id, bike = bike, hash = GetHashKey(bike.spawnModel), ped = PlayerPedId() }
    active = ride
    if not readyToSpawn(ride) then return cancel(ride, '目前無法使用隨身載具。') end
    if not bike.canChooseColor then
        return load(ride, { r = math.random(0, 255), g = math.random(0, 255), b = math.random(0, 255) })
    end
    ride.phase = 'choosing'
    openPicker(ride)
    SetTimeout(Config.ColorTimeoutMs, function()
        if active == ride and ride.phase == 'choosing' then cancel(ride, '選色逾時，請重新使用道具。') end
    end)
end)

fromServer('mount', function(id, netId)
    local ride = active
    if not ride or ride.id ~= id or ride.phase ~= 'waiting' then return end
    ride.phase = 'mounting'
    CreateThread(function()
        -- Stream-in and ownership can arrive separately. The timeout set when
        -- requesting the spawn cancels both waits and a missing server reply.
        while active == ride and ride.phase == 'mounting' do
            if not readyToSpawn(ride) then return cancel(ride, '目前無法使用隨身載具。') end
            if NetworkDoesEntityExistWithNetworkId(netId) then
                local v = NetToVeh(netId)
                if v ~= 0 and DoesEntityExist(v) then
                    if (GetEntityModel(v) & 0xffffffff) ~= (ride.hash & 0xffffffff)
                        or GetPedInVehicleSeat(v, -1) ~= 0
                        or #(GetEntityCoords(v) - GetEntityCoords(ride.ped)) > 5.0 then
                        return cancel(ride, '載具位置或座位已變更。')
                    end
                    if NetworkHasControlOfEntity(v) then
                        local c = ride.color
                        SetVehicleCustomPrimaryColour(v, c.r, c.g, c.b)
                        SetVehicleCustomSecondaryColour(v, c.r, c.g, c.b)
                        SetVehicleDirtLevel(v, 0.0)
                        SetVehicleFuelLevel(v, 100.0)
                        SetPedIntoVehicle(ride.ped, v, -1)
                        releaseModel(ride)
                        return
                    end
                    NetworkRequestControlOfEntity(v)
                end
            end
            Wait(100)
        end
    end)
end)

fromServer('health', function(id, value)
    local ride = active
    if not ride or id ~= ride.id then return end
    local first = ride.phase == 'mounting'
    if not first and ride.phase ~= 'riding' then return end
    ride.phase, ride.value = 'riding', value
    health(ride, first)
    if first then
        effect()
        ESX.ShowNotification('已叫出' .. ride.bike.label .. '。騎乘與碰撞會消耗耐久度。', 'success')
    end
    if not ride.warned and value * 100 <= ride.bike.maxDurability * 30 then
        ride.warned = true
        ESX.ShowNotification('載具耐久度偏低，歸零時將損壞。', 'warning', 5000)
    end
end)

fromServer('finish', function(id, reason)
    local ride = active
    if not ride or id ~= ride.id then return end
    reset(ride)
    if ride.phase == 'riding' then effect() end
    if reason then ESX.ShowNotification(reason) end
end)

local function selection(data)
    return active and active.phase == 'choosing' and type(data) == 'table' and data.session == active.id
end

local function channel(value)
    return type(value) == 'number' and math.tointeger(value) and value >= 0 and value <= 255
end

RegisterNUICallback('colorSelected', function(data, cb)
    if not selection(data) or not (channel(data.r) and channel(data.g) and channel(data.b)) then
        return cb({ ok = false })
    end
    load(active, { r = data.r, g = data.g, b = data.b })
    cb({ ok = true })
end)

RegisterNUICallback('closeUI', function(data, cb)
    if not selection(data) then return cb({ ok = false }) end
    cancel(active)
    cb({ ok = true })
end)

RegisterNUICallback('ready', function(_, cb)
    if active and active.phase == 'choosing' then openPicker(active) end
    if active and active.phase == 'riding' then health(active, true) end
    cb({ ok = true })
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() and active then cancel(active) end
end)
