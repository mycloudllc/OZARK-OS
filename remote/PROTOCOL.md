# Ozark Remote protocol (version 1)

How a phone app controls the radio. The radio side is `ozark-remoted` ([daemon/](daemon/));
the app is [app/](app/).

## Transports

All three carry the same JSON messages.

### Wi-Fi: WebSocket

`ws://<radio>:54546/`. One JSON message per text frame. The phone is normally on the radio's
own hotspot, where the radio is `10.42.0.1`. The radio only accepts connections from local
addresses (private and link-local ranges), never from the LTE side. Traffic is protected by the
hotspot's WPA2 encryption, not by TLS.

### Bluetooth LE: GATT

The radio advertises as **Ozark** with the service UUID below.

| | UUID | |
|---|---|---|
| Service | `7a6f0001-5a3b-4c1e-9f2d-0c8e4b1a6d20` | |
| RX | `7a6f0002-5a3b-4c1e-9f2d-0c8e4b1a6d20` | The phone **writes** requests (with or without response) |
| TX | `7a6f0003-5a3b-4c1e-9f2d-0c8e4b1a6d20` | The radio **notifies** replies and events (subscribe first) |

Framing: every message is compact JSON followed by `\n` (JSON never contains a raw newline).
A message is split into pieces of at most MTU − 3 bytes; the receiver appends pieces until it
sees `\n`. Ask for a large MTU (Android: `requestMtu(512)`; iOS negotiates by itself); 23 is
the minimum. **One phone at a time:** while one phone is connected over BLE, writes from
another are ignored. BLE traffic is not link-encrypted in version 1: only the pairing token
protects access.

### Bluetooth Classic: RFCOMM

An RFCOMM channel registered with BlueZ as a profile under
`7a6f0010-5a3b-4c1e-9f2d-0c8e4b1a6d20`: the phone finds the channel by that UUID (SDP) at the
radio's Bluetooth address, which `info` gives as `bluetooth`. Faster than BLE (EDR), which is
what update files want while wireless Android Auto has the radio's Wi-Fi. Android only (iPhones
don't let apps use Bluetooth Classic serial). The phone must be paired with the radio in its
Bluetooth settings (as for wireless Android Auto): the link is authenticated and encrypted by
Bluetooth, and the app still signs in with its token. A stream: compact JSON followed by `\n`,
no size limit per piece. Any number of phones.

## Messages

Request (phone → radio):

```json
{"id": 7, "method": "dash.volume", "params": {"value": 30}}
```

`id` is any JSON value; the reply carries it back. `params` is an object (may be omitted).

Reply:

```json
{"id": 7, "result": {"ok": true}}
{"id": 7, "error": {"code": "bad_params", "message": "value: 0 to 100"}}
```

Event (radio → phone, unprompted, only after `hello` or pairing):

```json
{"event": "dash.state", "data": { ... }}
```

Error codes: `unauthorized`, `bad_message`, `too_big` (over 64 KiB), `unknown_method`,
`bad_params`, `unavailable` (that part of the radio isn't running or installed), `failed`,
`busy`, `no_pairing`, `wrong_code`. `message` is readable text the app can show.

## Pairing and signing in

Before signing in, only `info`, `ping`, `pair.request`, `pair.confirm` and `hello` work;
everything else answers `unauthorized`.

1. `pair.request {"name": "Pixel 8", "platform": "android"}` → `{"expires_in": 120, "digits": 6}`.
   The radio shows a 6-digit code on its screen for 120 s. (`busy`: another phone is pairing,
   or a pairing started less than 5 s ago.)
2. The user types the code: `pair.confirm {"code": "635173"}` → `{"token": "...", "client_id": "...",
   "name": <radio>, "protocol": 1, "methods": [...]}`. Five wrong codes end the pairing.
3. Keep `token` safe (Android Keystore / iOS Keychain). From then on, each connection starts
   with `hello {"token": "..."}` → `{"client_id", "name", "protocol", "methods"}`.
   `unauthorized` means the phone was removed on the radio (Settings > Bluetooth > Phone app)
   or with `clients.revoke`: pair again.

A paired session gets every event. Removing a phone closes its open connections at once.

## Methods

### General

| Method | Params | Result |
|---|---|---|
| `info` | | `name`, `protocol`, `product`; `bluetooth`: the radio's Bluetooth address (for Bluetooth Classic) |
| `ping` | | `pong` |
| `state.get` | | `{dash, lighting, vehicle}`: everything below, at once |
| `clients.list` | | `clients` [{`id`, `name`, `platform`, `created`, `last_seen`, `connected`}], `you` |
| `clients.revoke` | `id` | `ok` |

### Dash: volume, brightness, theme, pages

| Method | Params |
|---|---|
| `dash.volume` | `value` 0–100 |
| `dash.volume_step` | `delta` (e.g. 2 or −2) |
| `dash.brightness` | `value` 0–255 |
| `dash.theme` | `mode` `light`/`dark`, and/or `color` `#rrggbb` |
| `dash.page` | `name`, one of `dash.pages` |

State (`state.get`'s `dash`, and the `dash.state` event):

```json
{"volume": 30, "brightness": 255, "mode": "dark", "color": "#1a73e8",
 "page": "Media", "pages": ["Android Auto", "Media", "Vehicle", "Camera", "Accessories", "Settings"],
 "media": {"active": "radio", "radio": {...}, "bluetooth": {...}, "local": {...}}}
```

### Media

Sources: `radio`, `bluetooth` (the phone's music over Bluetooth, or Android Auto's), `local`
(music files on the radio). `media.active` is the source that played last; play/pause/next go
there unless `source` is given.

| Method | Params |
|---|---|
| `media.play`, `media.pause`, `media.toggle`, `media.next`, `media.previous` | optional `source` |
| `media.source` | `source`: makes it active and shows its tab on the radio |

A source that can't play answers `bad_params` with the reason ("No radio tuner is loaded",
"Nothing is playing over Bluetooth"). Source state:

| Key | |
|---|---|
| `available` | it can play now |
| `playing` | |
| `title`, `artist`, `album` | |
| `position_ms`, `duration_ms` | position when the state was sent; count on while `playing` |
| `device` | Bluetooth: the phone's name, or `Android Auto` |

The radio also has `band` (`fm`/`am`), `value` (what the dial shows ×10 for FM: 1015 = 101.5 MHz;
AM: 101 = 1010 kHz), `freq_hz`, `label` ("101.5"), `unit` ("MHz"/"kHz"), `min`, `max` (of `value`),
and `presets` [{`index` 0–5, `value` (0 = empty), `label`}].

### Radio

| Method | Params |
|---|---|
| `radio.play`, `radio.stop` | |
| `radio.tune` | `freq_hz`, or `value` as above (clamped to the band) |
| `radio.step` | `delta` steps (FM 0.1 MHz, AM 10 kHz) |
| `radio.band` | `band` `fm`/`am` (each band keeps its station and presets) |
| `radio.preset` | `index` 0–5: tune to it |
| `radio.save_preset` | `index` 0–5: save the current station there |

### Lighting

| Method | Params | Result |
|---|---|---|
| `lighting.get` | | `status` (controller, see lighting/README.md), `zones` {`F`, `R`, `E` → look} |
| `lighting.set` | `zone` `F` (interior front), `R` (interior rear), `E` (exterior); `look` | `ok` |

A look: `color`, `color2`, `background` (`#rrggbb`), `pattern` (0–19, lighting/PROTOCOL.md: 0 off,
1 solid, ...), `speed` 0–255, `brightness` 0–255. Send any subset. Events: `lighting.look`
`{zone, look}`, `lighting.status`.

### Vehicle

| Method | Result |
|---|---|
| `vehicle.get` | `status`, `values`, `tires`, `dtcs` (vehicle/README.md: ozark-vehicled's GetStatus, GetValues, GetTires, GetDtcs) |
| `vehicle.dtcs.get` | the last trouble-code read |
| `vehicle.dtcs.read` | `started`; the codes arrive as the `vehicle.dtcs` event |
| `vehicle.dtcs.clear` | `started`; then `vehicle.dtcs_cleared` {`ok`, `message`} and a fresh `vehicle.dtcs` |

Values are SI (`speed_kmh`, `coolant_c`, ...); convert in the app. Events: `vehicle.status`,
`vehicle.values` (at most twice a second), `vehicle.tires`, `vehicle.dtcs`, `vehicle.dtcs_cleared`.

### Phone: notifications and calls

The app forwards the phone's notifications (from the apps chosen in its Settings) and calls, for Dash to
show: a banner over any page, and the latest notifications on the Overview.

| Method | Params | Result |
|---|---|---|
| `phone.notify` | `id` (the phone's key for it), `app` (package), `app_name`, `title`, `text`, optional `time_ms` | `ok` |
| `phone.notify.remove` | `id`, or `all: true` | `ok` |
| `phone.call` | `state` `ringing`, `dialing`, `active` or `ended`; `name`, `number` (may be empty) | `ok` |
| `phone.heading` | `heading`: which way the truck is going, degrees from north (0 to 360) | `ok` |

The same `id` replaces a notification: with new words (a chat's next message) it shows again, unchanged it doesn't. The radio keeps the 20
latest. Answer, Decline and End tapped on the radio arrive as the `phone.action` event `{action}`: `answer`,
`decline` or `end`; the app with a call acts on it, another ignores it.

`phone.heading` feeds the compass on the Overview, shown while Android Auto isn't giving turn-by-turn
directions (its next turn takes the place then). The app sends the phone's GPS course while moving (over
about 5 km/h), when it turns 3° or more and at least every 20 s; the radio drops a heading 90 s old.

### System

| Method | Params | Result |
|---|---|---|
| `system.info` | | `hostname`, `version`, `build`, `slot`, `uptime_s`, `time`, `timezone` |
| `system.network` | | `ozark-net status` as a map (hotspot name, internet, LTE, ...) |
| `system.hotspot.set` | `name`, `password`, optional `channel` (36), `country` (US) | `ok` |
| `system.update.status` | | `ozark-update status` as a map (`version`, `state`, `available.*`, ...) |
| `system.update.check` | | the status after asking the update feed (may take a minute) |
| `system.reboot` | `confirm: true` | `ok`, then the radio restarts |
| `system.time.set` | `time_ms` (the phone's Unix time), optional `timezone` (IANA, e.g. `America/Chicago`) | `clock` (`set`, `ok`, `network`, `kept`), `offset_ms`, `timezone`, `timezone_changed` |

Changing the hotspot's name or password disconnects every phone on Wi-Fi, this one included.
The app sends `system.time.set` each time it connects: the radio has no clock that runs while it's off, and
starts in UTC. It sets its clock only when it's 2 s or more off and network time isn't in use (`network`);
the time zone is kept across restarts and updates.

Installing updates isn't offered remotely: it's started on the radio, where its warning shows.

### Sending an update file

A phone can send an update file (`.swu`) for the radio to install, over Wi-Fi or Bluetooth (much slower:
a 130 MB update takes tens of minutes; it's the way while wireless Android Auto holds the radio's Wi-Fi).
One file at a time for the whole radio (`busy` while another phone sends one).

| Method | Params | Result |
|---|---|---|
| `system.update.upload.begin` | `name` (ends in `.swu`), `size` (bytes, up to 2 GB) | `chunk`: the most bytes per piece (32768) |
| `system.update.upload.chunk` | `offset` (bytes sent so far), `data` (base64, 1 to `chunk` bytes) | `received` |
| `system.update.upload.finish` | | `version`, `build`, `sha256` of the file |
| `system.update.upload.cancel` | | `ok` |

Pieces go in order (`bad_params` names the `offset` expected otherwise); a phone may send a few before
the answers come back. `begin` again starts over. Nothing sent for a minute, or the phone disconnecting,
drops the file. `finish` hands it to `ozark-update import`, which checks it's an Ozark OS update for this
radio, newer than what it runs, and stages it like a download (`failed` with the reason otherwise; this
can take a minute). It's then installed on the radio: Settings > Update offers it, and
`system.update.status` shows `available.source=phone` and `downloaded=yes`.

## D-Bus (on the radio)

`org.ozark.Remote1` at `/org/ozark/Remote1`: `GetStatus()`, `ListClients()`, `RevokeClient(s id)`,
`CancelPairing()`; signals `PairingStarted(s code, s name, i seconds)`, `PairingEnded(s name, b paired)`,
`ClientsChanged()`, `StatusChanged()`. Dash shows the code and lists the phones from these.

`org.ozark.Dash1` at `/org/ozark/Dash1` (Dash): `GetState() → a{sv}`, `Control(s method, a{sv} params) → a{sv}`
(the `dash.*`, `media.*`, `radio.*` and `phone.*` methods above), signals `StateChanged(a{sv})` and
`PhoneAction(a{sv})` (`{action}`, sent on as the `phone.action` event).
