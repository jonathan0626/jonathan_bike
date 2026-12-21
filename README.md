<picture>
  <source media="(max-width: 640px)" srcset="./docs/images/cover-mobile.webp">
  <img src="./docs/images/cover.webp" width="100%" alt="Portable Bikes · FiveM">
</picture>

Use an ESX inventory item to call a bicycle or motorcycle, choose its paint and see how riding time and impacts affect durability.

<p align="center">
  <a href="#install">Install</a> &nbsp;·&nbsp;
  <a href="#configure">Configure</a> &nbsp;·&nbsp;
  <a href="#verify">Verify</a>
</p>

<p align="center">
  <img src="./docs/images/paint.webp" width="49%" alt="Paint picker with six swatches, a custom hex field and keyboard actions">
  <img src="./docs/images/durability.webp" width="39%" alt="Compact durability meter showing the vehicle name and 99% remaining">
</p>

Choose a swatch or enter a six-digit hex code. Press **Enter** to confirm from the color field or **Esc** to cancel. While riding, use a registered bike item again or dismount to recall the vehicle.

<details>
<summary>Original in-game screenshots</summary>

<p align="center">
  <img src="./docs/images/ride.png" width="60%" alt="Custom motorcycle on a mountain ridge at sunset">
  <img src="./docs/images/original-hud.png" width="30%" alt="Original in-game durability display on the road">
</p>

The cover and these images show the original server's add-on motorcycle. The previews above use the updated HTML interface. Vehicle models are supplied by the game or your own resources.

</details>

## Install

Use a current FXServer with [OneSync](https://docs.fivem.net/docs/scripting-reference/onesync/), server-side vehicle creation and ESX Legacy with the standard inventory API.

1. From your server's `resources` directory, run

   ```sh
   git clone https://github.com/jonathan0626/jonathan_bike.git
   ```

2. Register the inventory items below in ESX. Disable unwanted entries in [config.lua](config.lua) with `enabled = false`.
3. Start ESX and any custom vehicle resources first. Add the following lines to `server.cfg`.

   ```cfg
   ensure es_extended
   ensure jonathan_bike
   ```

| Item | Stock model | Paint | Durability |
| --- | --- | --- | ---: |
| `tribike3_item` | `tribike3` | Random | 900 |
| `fixter_item` | `fixter` | Selectable | 600 |
| `bmx_item` | `bmx` | Selectable | 300 |
| `bati_item` | `bati` | Selectable | 1,200 |

## Configure

- **Wear** starts at `maxDurability` for each ride. Every elapsed second costs one point. Engine health drops accumulate as extra wear. At 30% the rider gets a warning. Remaining durability resets on recall.
- **Inventory** defaults to `removeOnUse = false`. A broken bike consumes one item. With `true`, one item is consumed when the server confirms the driver has mounted. Breaking that bike costs no additional item.
- **Zones** in `Config.RestrictedAreas` are spheres defined in metres. Replace the example coordinates for your map. Entering a zone ends the ride.
- **Custom vehicles** are opt-in. Start the matching model resource, register its item and enable the entry. Set `vehicleType` to match the model metadata.

### Runtime

The [server](server/main.lua) tracks one session per rider and owns the vehicle. It checks the driver seat, inventory, routing bucket and location every 500 ms while sessions exist. It sends a durability update when the displayed percentage changes. The [client](client/main.lua) loads models with a timeout, applies paint and releases UI focus on exit. [Shared rules](shared/rules.lua) validate settings and compute wear.

## Verify

Run these checks from the resource directory with Lua 5.4 and Node.js 20 or later.

```sh
lua tests/run.lua
node --test tests/nui.test.cjs
```

The tests use simulated FiveM events and a local UI harness. On a test server, check cancellation, a normal recall, loss of the driver seat and a restricted zone. Set a test bike's durability to 5, complete a ride and verify a single item deduction under each inventory mode.

<p align="center">
  <a href="https://github.com/jonathan0626#fivem-scripts"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/all-mobile.svg"><img width="100%" src="./docs/images/j-tech/all.svg" alt="J-Tech Scripts — All 12 FiveM scripts"></picture></a><br>
  <a href="https://github.com/jonathan0626/jonathan_blips"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/blips-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/blips.svg" alt="Map Blips — GPS waypoints"></picture></a><a href="https://github.com/jonathan0626/jonathan_tp"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/tp-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/tp.svg" alt="Transit Gates — Routes and access"></picture></a><a href="https://github.com/jonathan0626/jonathan_animal"><picture><source media="(max-width: 720px)" srcset="./docs/images/j-tech/animal-mobile.svg"><img width="33.33%" src="./docs/images/j-tech/animal.svg" alt="Wildlife — Capture animals"></picture></a>
</p>
