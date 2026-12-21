return function(sandbox, check)
    local e, events, load = sandbox()
    local callbacks, requests, ui, threads, timers, notes = {}, {}, {}, {}, {}, {}
    local now, released, mounted = 0, 0, 0
    local focus, loaded, visible, control, valid = false, true, true, true, true
    local function send(name, ...)
        events['jonathan_bike:' .. name](...)
    end
    local function callback(name, data)
        local result
        callbacks[name](data, function(reply) assert(result == nil) result = reply.ok end)
        return result
    end
    local function advance(ms)
        now = now + ms
        for _, co in ipairs(threads) do
            if coroutine.status(co) ~= 'dead' then assert(coroutine.resume(co)) end
        end
        for _, timer in ipairs(timers) do
            if timer.at <= now and timer.fn then timer.fn() timer.fn = nil end
        end
    end

    e.CreateThread = function(fn)
        threads[#threads + 1] = coroutine.create(fn)
        assert(coroutine.resume(threads[#threads]))
    end
    e.SetTimeout = function(ms, fn) timers[#timers + 1] = { at = now + ms, fn = fn } end
    e.Wait = coroutine.yield
    e.GetGameTimer = function() return now end
    e.RegisterNUICallback = function(name, fn) callbacks[name] = fn end
    e.SendNUIMessage = function(msg) ui[#ui + 1] = msg end
    e.TriggerServerEvent = function(...) requests[#requests + 1] = { ... } end
    e.SetNuiFocus = function(keyboard, mouse) assert(keyboard == mouse) focus = mouse end
    e.ESX = { ShowNotification = function(...) notes[#notes + 1] = { ... } end }
    e.PlayerPedId = function() return 7 end
    e.IsEntityDead = function() return false end
    e.IsPedInAnyVehicle = function() return false end
    local point = setmetatable({ x = 0, y = 0, z = 0 }, { __sub = function() return {} end })
    e.GetEntityCoords = function() return point end
    e.GetHashKey = function() return 222 end
    e.IsModelInCdimage = function() return valid end
    e.IsModelAVehicle = function() return valid end
    e.RequestModel = function(hash) assert(hash == 222) end
    e.HasModelLoaded = function() return loaded end
    e.SetModelAsNoLongerNeeded = function() released = released + 1 end
    e.NetworkDoesEntityExistWithNetworkId = function() return visible end
    e.NetToVeh = function() return 80 end
    e.DoesEntityExist = function(v) return v == 80 end
    e.GetEntityModel = function() return 222 end
    e.GetPedInVehicleSeat = function() return 0 end
    e.NetworkHasControlOfEntity = function() return control end
    e.NetworkRequestControlOfEntity = function(v) assert(v == 80) end
    e.SetVehicleCustomPrimaryColour = function(v, r, g, b)
        assert(v == 80 and r == 0 and g == 128 and b == 255)
    end
    e.SetVehicleCustomSecondaryColour = e.SetVehicleCustomPrimaryColour
    e.SetVehicleDirtLevel = function() end
    e.SetVehicleFuelLevel = function() end
    e.SetPedIntoVehicle = function(ped, v, seat)
        assert(ped == 7 and v == 80 and seat == -1)
        mounted = mounted + 1
    end
    load('client/main.lua')
    e.source = 1
    send('prepare', 1, 'bmx')
    check(not focus and #ui == 0, 'local events cannot start a session')
    e.source = 65535
    send('prepare', 2, 'bmx')
    check(focus and ui[#ui].action == 'openColorUI' and ui[#ui].session == 2, 'open color UI')
    check(callback('ready', {}) and ui[#ui].label == e.BikeRules.models.bmx.label, 'late NUI startup')
    check(callback('closeUI', {session = 1}) == false and focus, 'ignore stale picker callbacks')
    check(callback('colorSelected', {session = 2, r = 0, g = 256, b = 0}) == false, 'reject invalid color')
    local rgb = { session = 2, r = 0, g = 128, b = 255 }
    check(callback('colorSelected', rgb) and not focus and ui[#ui].action == 'closeColorUI', 'close picker on selection')
    check(callback('colorSelected', rgb) == false and #requests == 1, 'duplicate confirmation ignored')
    check(requests[1][1] == 'jonathan_bike:spawn' and requests[1][2] == 2 and #requests[1] == 2,
        'request contains only a session ID')
    visible, control = false, false
    send('mount', 2, 100)
    visible = true
    advance(100)
    check(mounted == 0, 'defer seating until network control')
    control = true
    advance(100)
    send('mount', 2, 100)
    check(mounted == 1 and released == 1, 'mount and release model once')
    send('health', 2, 300)
    check(ui[#ui-1].action == 'showHealthUI' and ui[#ui].value == 300, 'show HUD after server confirmation')
    send('health', 2, 90)
    send('health', 2, 89)
    check(#notes == 2 and notes[2][2] == 'warning', 'single low-health warning')
    check(callback('ready', {}) and ui[#ui].value == 89, 'restore HUD from last reported value')
    advance(70000)
    check(#requests == 1, 'old picker and mount timers leave active rider alone')
    send('finish', 2)
    check(ui[#ui].action == 'hideHealthUI', 'hide HUD at recall')
    send('prepare', 3, 'bmx')
    check(callback('closeUI', {session = 3}) and not focus and requests[#requests][2] == 3, 'Escape cancels selection')
    send('prepare', 4, 'bmx')
    advance(e.Config.ColorTimeoutMs)
    check(not focus and requests[#requests][2] == 4, 'selection timeout clears focus')
    loaded = false
    send('prepare', 5, 'tribike3')
    advance(e.Config.LoadTimeoutMs)
    check(released == 2 and requests[#requests][1] == 'jonathan_bike:cancel', 'bounded model load and release')
    send('prepare', 6, 'tribike3')
    send('finish', 6)
    local pending = #requests
    loaded = true
    advance(100)
    check(released == 3 and #requests == pending, 'late load cannot spawn after cancellation')
    valid = false
    send('prepare', 7, 'tribike3')
    check(requests[#requests][1] == 'jonathan_bike:cancel' and requests[#requests][2] == 7, 'invalid model rejected')
    valid, visible = true, false
    send('prepare', 8, 'tribike3')
    send('mount', 8, 100)
    advance(e.Config.MountTimeoutMs + 2000)
    check(released == 4 and mounted == 1, 'mount timeout releases the waiting model')
    send('prepare', 9, 'fixter')
    events.onResourceStop('jonathan_bike')
    check(not focus and requests[#requests][2] == 9, 'shutdown releases focus')
end
