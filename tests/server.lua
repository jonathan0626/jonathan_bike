return function(sandbox, check)
    local e, events, load = sandbox()
    local now, used, sent, world, workers = 0, {}, {}, {}, {}
    local player = { bmx_item = 2, bati_item = 2 }
    local seat, vehicle, net, driver, bucket, damage, deaths, removed = 0, 50, 100, 0, 3, 0, 0, 0
    local pos = { x = 0, y = 0, z = 0 }
    local function latest(name)
        local msg = sent[#sent]
        assert(msg[1] == 'jonathan_bike:' .. name, 'missing ' .. name .. ' event')
        return msg[3], msg[4]
    end

    e.ESX = {
        RegisterUsableItem = function(item, fn) used[item] = fn end,
        GetPlayerFromId = function(src)
            if src ~= 1 then return nil end
            return {
                getInventoryItem = function(name) return { count = player[name] or 0 } end,
                removeInventoryItem = function(name, count)
                    assert(player[name] and player[name] > 0 and count == 1)
                    player[name] = player[name] - 1
                    removed = removed + 1
                end,
            }
        end,
    }
    e.GetGameTimer = function() return now end
    e.GetPlayerPed = function() return 7 end
    e.GetEntityHealth = function() return deaths == 0 and 200 or 0 end
    e.GetPlayerRoutingBucket = function() return bucket end
    e.SetEntityRoutingBucket = function(id, value) world[id].bucket = value end
    e.GetEntityRoutingBucket = function(id) return world[id].bucket end
    e.GetEntityCoords = function() return pos end
    e.GetEntityHeading = function() return 10.0 end
    e.GetHashKey = function(name) return name == 'bmx' and 22 or 33 end
    e.GetVehiclePedIsIn = function() return seat end
    e.GetPedInVehicleSeat = function(id, index) assert(id == vehicle and index == -1) return driver end
    e.GetVehicleEngineHealth = function() return 1000 - damage end
    e.CreateVehicleServerSetter = function(hash, kind)
        assert(kind == 'bike')
        vehicle = vehicle + 1
        world[vehicle] = { hash = hash, net = net }
        return vehicle
    end
    e.DoesEntityExist = function(id) return id == 7 or world[id] ~= nil end
    e.GetEntityModel = function(id) return world[id].hash end
    e.NetworkGetNetworkIdFromEntity = function(id) return world[id].net end
    e.DeleteEntity = function(id)
        assert(world[id], 'double delete')
        world[id], seat, driver = nil, 0, 0
        events.entityRemoved(id)
    end
    e.TriggerClientEvent = function(...) sent[#sent + 1] = { ... } end
    e.Wait = coroutine.yield
    e.CreateThread = function(fn)
        workers[#workers + 1] = coroutine.create(fn)
        assert(coroutine.resume(workers[#workers]))
    end
    local function advance(ms)
        now = now + ms
        for _, co in ipairs(workers) do
            if coroutine.status(co) ~= 'dead' then assert(coroutine.resume(co)) end
        end
    end
    local function use(item)
        advance(1100)
        used[item or 'bmx_item'](1)
        return latest('prepare')
    end
    local function mount(item)
        local id = use(item)
        events['jonathan_bike:spawn'](id)
        assert(latest('mount') == id)
        seat, driver = vehicle, 7
        advance(500)
        assert(latest('health') == id)
        return id
    end
    load('server/main.lua')
    e.source = 1
    local spawn, cancel = events['jonathan_bike:spawn'], events['jonathan_bike:cancel']
    check(#workers == 0 and not used.vespa_item, 'no idle polls or disabled items')
    check(not events['bikeScript:removeBikeItem'], 'arbitrary inventory event retired')
    spawn('bmx_item')
    check(not next(world) and removed == 0, 'client cannot initiate a ride')
    used.bmx_item(1)
    local id, model = latest('prepare')
    check(model == 'bmx', 'server uses the ESX item mapping')
    e.source = 2
    spawn(id)
    e.source = 1
    spawn(id + 1)
    check(not next(world), 'wrong rider or stale session cannot spawn a vehicle')
    net = 0
    spawn(id)
    spawn(id)
    check(vehicle == 51 and world[vehicle].bucket == bucket, 'one creation in the rider bucket')
    check(latest('prepare') == id, 'defer mount until network registration')
    net, world[vehicle].net = 100, 100
    advance(500)
    check(latest('mount') == id, 'late network registration')
    driver = 9
    advance(500)
    check(not next(world) and removed == 0, 'wrong driver cancels without inventory changes')
    advance(500)
    check(coroutine.status(workers[1]) == 'dead', 'monitor exits after last session')
    id = use()
    player.bmx_item = 0
    spawn(id)
    check(not next(world), 'item must still be held when spawning')
    player.bmx_item = 2
    id = use()
    pos = e.Config.RestrictedAreas[1]
    spawn(id)
    check(not next(world), 'check position again after color selection')
    advance(1500)
    used.bmx_item(1)
    check(latest('notice') ~= nil, 'deny initial use in restricted area')
    pos = { x = 0, y = 0, z = 0 }
    id = use()
    advance(80000)
    spawn(id)
    check(not next(world), 'expired preparation cannot spawn')
    id = use()
    spawn(id)
    advance(e.Config.MountTimeoutMs)
    check(not next(world) and removed == 0, 'no charge on mount timeout')

    id = mount()
    local count = #sent
    advance(500)
    check(#sent == count, 'unchanged display skips a network update')
    damage = 2.8
    advance(3100)
    local _, durability = latest('health')
    check(durability == 295, 'server bills real elapsed seconds and engine drops')
    damage = 500
    advance(500)
    cancel(id)
    spawn(id)
    check(player.bmx_item == 1 and removed == 1 and not next(world), 'breakage consumes one item once')
    damage = 0
    e.BikeRules.models.bati.removeOnUse = true
    id = mount('bati_item')
    check(player.bati_item == 1 and removed == 2, 'single-use charge on confirmed driver seat')
    advance(1200000)
    check(player.bati_item == 1 and removed == 2 and not next(world), 'no second charge on breakage')
    id = mount()
    driver = 0
    advance(500)
    check(not next(world) and player.bmx_item == 1, 'passenger is no longer the driver')
    mount()
    cancel(id)
    check(world[vehicle] ~= nil, 'old cancellation cannot end a new ride')
    bucket = 4
    advance(500)
    check(not next(world), 'bucket change ends the ride')
    mount()
    pos = e.Config.RestrictedAreas[1]
    advance(500)
    check(not next(world) and removed == 2, 'entering a restricted area recalls the bike')
    pos = { x = 0, y = 0, z = 0 }
    mount()
    deaths = 1
    advance(500)
    check(not next(world), 'death cleanup')
    deaths = 0
    id = mount()
    world[vehicle].net = net + 1
    cancel(id)
    check(world[vehicle] ~= nil, 'recycled handle cannot delete an unrelated vehicle')
    world[vehicle], seat, driver = nil, 0, 0
    mount()
    events.playerDropped()
    check(not next(world), 'disconnect cleanup')
    mount()
    used.bmx_item(1)
    check(not next(world), 'second item use recalls the ride')
    mount()
    local engine = e.GetVehicleEngineHealth
    e.GetVehicleEngineHealth = function() error('simulated bridge failure') end
    advance(500)
    e.GetVehicleEngineHealth = engine
    check(not next(world), 'runtime errors fail closed without interrupting the monitor')
    mount()
    events.onResourceStop('jonathan_bike')
    check(not next(world) and removed == 2, 'shutdown cleanup preserves reusable items')
end
