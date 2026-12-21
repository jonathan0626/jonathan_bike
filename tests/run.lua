-- Run from this resource's root with Lua 5.4.
local total = 0
local function check(ok, message)
    assert(ok, message)
    total = total + 1
end

local function sandbox()
    local events = {}
    local function register(name, fn) events[name] = fn end
    local env = setmetatable({
        RegisterNetEvent = register, AddEventHandler = register, print = function() end,
        GetCurrentResourceName = function() return 'jonathan_bike' end,
    }, { __index = _G })
    local function load(path) return assert(loadfile(path, 't', env))() end
    load('config.lua')
    load('shared/rules.lua')
    env.Config.Effects = false
    return env, events, load
end

local env, _, load = sandbox()
local rules, models = env.BikeRules, env.BikeRules.models
check(models.bmx and models.bati and not models.vespa1, 'stock models require no add-ons')
local p = env.Config.RestrictedAreas[1]
check(rules.restricted(p), 'zone center')
check(not rules.restricted({x = p.x, y = p.y, z = p.z + p.radius + 1}), 'zones are spherical')
local ride = {bike = models.bmx, health = 1000, damage = 0, started = 0xffffff00}
check(rules.wear(ride, 0x700, 998.5) == 297, 'elapsed seconds across timer wrap plus collision wear')
check(rules.wear(ride, 0x780, 1000) == 297, 'repairs do not undo past wear')
check(rules.wear(ride, 0x800, 999.5) == 296, 'fractional damage accumulates')
check(rules.wear(ride, 0x900, -10) == 0, 'damage cannot produce negative durability')
env.Config.Bikes[1].itemName = 'bmx_item'
check(not pcall(load, 'shared/rules.lua'), 'duplicate usable item rejected')
env.Config.Bikes[1].maxDurability = 0
check(not pcall(load, 'shared/rules.lua'), 'zero durability rejected')

dofile('tests/server.lua')(sandbox, check)
dofile('tests/client.lua')(sandbox, check)
print(('%d checks passed'):format(total))
