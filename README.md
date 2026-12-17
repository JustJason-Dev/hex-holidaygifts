# Hex-HolidayGifts

**Version 1.0.0 | First official release | JustJason Designs**

A lightweight, customizable holiday gift event for FiveM servers using QBCore, ox_inventory and ox_target. This release incorporates the developer-tested functionality from the development builds.

## Features

- Automatic randomized gift rounds and manual gifts for all or selected players.
- Icy-blue admin interface with animated snowfall confined to the panel.
- Searchable inventory catalog, editable reward combinations and relative reward chances.
- Twelve default presets, with support for up to 200 presets.
- Persistent presets, automatic delivery toggle and delivery frequency.
- Sequential Test All Presets mode with expected reward notifications.
- Recipient-only gift props and take-only temporary inventory stashes.
- Vehicle-aware delivery, automatic expiration and distance cleanup.
- Server-side permission, item, capacity, ownership and position validation.
- Event-driven UI and gift monitoring that runs only while needed.

## Requirements

- QBCore (`qb-core`)
- `ox_inventory`
- `ox_target`
- OneSync enabled

## Installation

1. Extract the `hex-holidaygifts` folder into your resources directory.
2. Add the following to `server.cfg`, after your dependencies:

```cfg
ensure qb-core
ensure ox_inventory
ensure ox_target
add_ace group.admin hexholidaygifts.admin allow
add_ace group.god hexholidaygifts.admin allow
ensure hex-holidaygifts
```

3. Start the resource and use `/holidaygifts` to configure your rewards. Automatic delivery is disabled by default.
4. Verify the item keys and test the presets before enabling automatic delivery. Default combinations are examples and may not match your inventory.

## Commands and permissions

| Command | Purpose | Permission |
| --- | --- | --- |
| `/holidaygifts` | Open the admin gift builder | `hexholidaygifts.admin` |
| `/holidaygift [server ID or all]` | Send a random test gift; omit arguments to target yourself | `hexholidaygifts.test` |

The optional test command requires its own ACE, for example `add_ace group.admin hexholidaygifts.test allow`. Regular players do not need an ACE to collect their own gifts. Escape or Backspace closes the admin panel; Backspace edits text when a text field is focused.

## Automatic and manual gifts

Use the admin panel to build gifts using the live inventory catalog, select recipients and confirm manual delivery. Manual gifts do not require automatic delivery to be enabled.

Automatic rounds default to every 30 minutes. The frequency can be set to 1–1440 whole minutes. Enabling automatic delivery or saving a new frequency starts a fresh timer; it does not immediately distribute gifts.

Each preset has a relative chance weight. A preset's probability is its weight divided by the sum of valid preset weights. Equal weights produce equal chances.

Saved settings are stored in `admin-presets.json` and override the defaults in `gifts.lua`. Back up this file before updating. To reset to defaults, stop the resource and remove the JSON file.

## Delivery and expiration

- On-foot recipients receive a 10-second warning before delivery.
- Players in vehicles have a fixed 120-second pending window from award. Exiting starts a seven-second countdown; reentering resets the countdown without extending the original deadline.
- Delivery waits for inventory/NUI closure and safe placement. If the pending deadline passes, the gift is forfeited.
- Gifts appear approximately 1.25 meters in front of the recipient, with ground placement handled by the client.
- Each spawned gift has its own 120-second lifetime, independent of the pending window. Gifts are also removed when emptied or when the recipient moves 100 meters away or changes routing bucket.
- Only the recipient can see and collect their gift. There is at most one active or pending gift per character, with no backlog or respawning.
- Unclaimed gifts are cleared on logout or resource restart. Restart this resource after restarting ox_inventory.

## Test All Presets

Save your presets, then select Test All Presets in the automatic preset panel. Each valid preset is delivered in order to the requesting admin, with a notification listing expected contents. Close the panel to collect the gifts. Collection or expiration advances the sequence; pending delivery timeout also advances it. Disconnect, character unload or resource stop cancels testing. Testing grants real items, so use a development server where possible.

## Configuration

| Setting | Default |
| --- | --- |
| Gift interval | 30 minutes |
| Warning | 10 seconds |
| Pending delivery deadline | 120 seconds |
| Vehicle exit countdown | 7 seconds |
| Spawned gift lifetime | 120 seconds |
| Expiration distance | 100 meters |
| Spawn forward distance | 1.25 meters |
| Stash slots | 20 |
| Stash weight | 100,000 grams |
| Maximum quantity per item type | 1,000 |
| Maximum presets | 200 |

Edit `config.lua` for behavior and capacity settings, and `gifts.lua` for server-only default reward definitions. Use exact ox_inventory item keys. Invalid combinations are skipped; capacity validation includes item weight and stackability.

## Performance and release status

The resource uses local gift props, temporary stashes, scheduled automatic rounds and monitoring scoped to pending or active gifts. The admin UI does not animate while closed. No SQL setup is required. Saved settings persist, but unclaimed gifts do not.

Version 1.0.0 is the first official release following developer testing. Compatibility with individual server configurations, inventory catalogs and dependency versions should be verified before live deployment. No numerical performance benchmark is claimed.

## Support

When reporting issues, include the resource version, dependency versions, reproduction steps and relevant server or F8 console errors.

Developed by **JustJason Designs** — https://github.com/JustJason-Dev
