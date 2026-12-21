BikeRules = { models = {} }
local rules = BikeRules

local function positiveInteger(n)
    return type(n) == 'number' and math.tointeger(n) and n > 0
end

for _, setting in ipairs({ 'ColorTimeoutMs', 'LoadTimeoutMs', 'MountTimeoutMs' }) do
    assert(positiveInteger(Config[setting]), 'Invalid timeout: ' .. setting)
end

local items = {}
for i, bike in ipairs(Config.Bikes) do
    if bike.enabled ~= false then
        local where = ('Config.Bikes[%d]'):format(i)
        for _, key in ipairs({ 'name', 'label', 'spawnModel', 'itemName' }) do
            assert(type(bike[key]) == 'string' and bike[key]:find('%S'), where .. ' needs ' .. key)
        end
        assert(not items[bike.itemName], 'Duplicate item: ' .. bike.itemName)
        assert(not rules.models[bike.name], 'Duplicate bike: ' .. bike.name)
        assert(positiveInteger(bike.maxDurability), where .. ' needs positive integer maxDurability')
        assert(bike.vehicleType == nil or bike.vehicleType == 'bike' or bike.vehicleType == 'automobile',
            where .. ' has an unsupported vehicleType')
        for _, key in ipairs({ 'removeOnUse', 'canChooseColor' }) do
            assert(type(bike[key]) == 'boolean', where .. ' needs a boolean ' .. key)
        end
        items[bike.itemName] = true
        rules.models[bike.name] = bike
    end
end

for i, area in ipairs(Config.RestrictedAreas) do
    assert(type(area.x) == 'number' and type(area.y) == 'number' and type(area.z) == 'number'
        and type(area.radius) == 'number' and area.radius > 0, 'Invalid restricted area ' .. i)
end

function rules.restricted(pos)
    for _, area in ipairs(Config.RestrictedAreas) do
        local x, y, z = pos.x - area.x, pos.y - area.y, pos.z - area.z
        if x*x + y*y + z*z < area.radius * area.radius then return true end
    end
    return false
end

-- GetGameTimer can wrap on long-running clients and servers.
function rules.elapsed(now, start)
    return (now - start) & 0xffffffff
end

function rules.wear(ride, now, health)
    local lost = math.max(0, ride.health - health)
    ride.damage = ride.damage + lost
    ride.health = health
    local seconds = rules.elapsed(now, ride.started) // 1000
    return math.max(0, ride.bike.maxDurability - seconds - math.floor(ride.damage))
end
