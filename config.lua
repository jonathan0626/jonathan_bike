Config = {}

Config.ColorTimeoutMs = 60000
Config.LoadTimeoutMs = 8000
Config.MountTimeoutMs = 10000
Config.Effects = true

-- Each ride starts at maxDurability. One second costs one point.
-- Decreases in engine health cost extra points. removeOnUse consumes
-- one item on confirmed mounting, otherwise one item on breakage.
Config.Bikes = {
    {
        name = "tribike3", label = "隨身高級公路車",
        spawnModel = "tribike3", itemName = "tribike3_item",
        canChooseColor = false, removeOnUse = false, maxDurability = 900
    },
    {
        name = "fixter", label = "隨身公路車",
        spawnModel = "fixter", itemName = "fixter_item",
        canChooseColor = true, removeOnUse = false, maxDurability = 600
    },
    {
        name = "bmx", label = "隨身腳踏車",
        spawnModel = "bmx", itemName = "bmx_item",
        canChooseColor = true, removeOnUse = false, maxDurability = 300
    },
    {
        name = "bati", label = "隨身重機",
        spawnModel = "bati", itemName = "bati_item",
        canChooseColor = true, removeOnUse = false, maxDurability = 1200
    },

    -- Optional add-ons from the original server. Install the corresponding
    -- resources and inventory entries before enabling individual models.
    {
        enabled = false, name = "GODzBMWS1000RR", label = "隨身寶馬重機",
        spawnModel = "GODzBMWS1000RR", itemName = "bmw_item",
        canChooseColor = true, removeOnUse = false, maxDurability = 1200
    },
    {
        enabled = false, name = "vespa1", label = "隨身偉士牌機車",
        spawnModel = "vespa1", itemName = "vespa_item",
        canChooseColor = true, removeOnUse = false, maxDurability = 1200
    },
    {
        enabled = false, name = "pikachu", label = "隨身皮卡丘車車",
        spawnModel = "pikachu", itemName = "pikachu_item", vehicleType = "automobile",
        canChooseColor = true, removeOnUse = false, maxDurability = 1200
    }
}

-- Spheres in world coordinates. Distances are in metres.
Config.RestrictedAreas = {
    { x = 2371.8088, y = 3106.2041, z = 48.0138, radius = 125.0 },
    { x = -581.5435, y = -164.2767, z = 37.9603, radius = 50.0 },
    { x = -3594.3645, y = -4005.0237, z = 57.5397, radius = 90.0 }
}
