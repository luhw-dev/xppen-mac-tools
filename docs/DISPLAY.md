# Artist Ultra 16 panel notes

How **Controle XP-Pen** reaches the colour settings of the tablet's panel, and why it
does it over DDC instead of copying what the XP-Pen driver did. For anyone extending
this or porting it to another XP-Pen display.

## The official driver does not use DDC

`XPPenTablet.app` — the Qt panel that shipped the colour controls — links `IOKit` and
calls `IOHIDDeviceSetReport` / `IOHIDDeviceGetReport`. It carries no DDC, I2C, VCP or
`IOAVService` symbols at all. The presets were vendor HID feature reports sent to the
tablet over USB, in an undocumented format.

`XPPenDriver.app`, the pen driver, has no colour strings whatsoever: the feature lived
entirely in the UI app.

So reproducing the official path would mean reverse-engineering a private HID protocol.
It is not necessary, because the panel also answers the standard one.

## The panel answers DDC/CI

The panel's scaler speaks DDC/CI, MCCS 2.2, reachable through `IOAVService` on the
`DCPAVServiceProxy` whose `Location` is `External`. Its capability string:

```
(prot(monitor)type(LCD)model(RTK)cmds(01 02 03 07 0C E3 F3)
 vcp(02 04 05 06 08 0B 0C 10 12 14(01 02 04 05 06 08 0B) 16 18 1A 52
     60(01 03 04 0F 10 11 12) 87 AC AE B2 B6 C6 C8 CA CC(01 02 03 04 06 0A 0D)
     D6(01 04 05) DF FD FF)
 mswhql(1)asset_eep(40)mccs_ver(2.2))
```

What the app uses:

| VCP | Meaning | Range on this panel |
|---|---|---|
| `0x14` | Colour preset | `01` sRGB · `02` native · `04` 5000 K · `05` 6500 K · `06` 7500 K · `08` 9300 K · `0B` Custom 1 |
| `0x10` | Brightness | 0–100 |
| `0x12` | Contrast | 0–100 |
| `0x16` `0x18` `0x1A` | Red, green, blue gain | 0–100 |
| `0x0C` | Colour temperature | 0–63 |

`model(RTK)` is the Realtek scaler, not the product name — see the naming section below.

The preset list is read from the capability string rather than assumed, because the MCCS
table has thirteen presets and this panel exposes seven. `0x8A` (saturation) and `0x90`
(hue) answer a read with plausible-looking values but are absent from the capability
string, so the app ignores them; treat any code outside `vcp(...)` as not really there.

Presets carry their own gains: writing `0x14` makes the panel reload `0x16`/`0x18`/`0x1A`,
which is why the app re-reads them after a preset change. Only the Custom presets
(`0x0B`–`0x0D`) keep gains the user sets.

Values are stored in the panel's own memory. They survive a reboot, follow the tablet to
another computer, and are independent of the macOS colour profile.

## Wire format

Chip address `0x37`, data address `0x51`. The checksum seed is the destination XOR the
source address, `0x6E ^ 0x51`.

```
read      82 01 <code> <checksum>
reply     6E 88 02 <result> <code> <type> <maxHi> <maxLo> <curHi> <curLo> <checksum>
write     84 03 <code> <valueHi> <valueLo> <checksum>
caps      83 F3 <offsetHi> <offsetLo> <checksum>
caps rep  6E <80|length> E3 <offsetHi> <offsetLo> <payload…> <checksum>
```

The capability string arrives in offset-addressed chunks; a reply whose length field is
`3` carries no payload and ends the string. A chunk echoing an offset other than the one
requested is stale and must be dropped.

Give each transaction about 50 ms — the app uses 60 ms — and retry reads a couple of
times, because DDC drops transactions occasionally. Every transaction on the machine has
to be serialised: two interleaving on one panel corrupt the exchange.

## Naming the panel

An ordinary external monitor answers DDC as well, and an `IOAVService` only knows its
port, not what is plugged into it. The product name comes from a second lookup:

1. Walk the service's `IOService` ancestry to the `dispextN` node.
2. `N` is the DCP role, `DCPEXTN`.
3. `AppleDisplayConnectionManager` holds `ConnectionMapping`, an array pairing each
   `role` with the `ProductName` of the panel on it.

On this desk that resolves `DCPEXT0` to `MD160UH` (the Artist Ultra 16) and `DCPEXT1` to
`LG ULTRAGEAR`. XP-Pen Artist panels report an `MD`-prefixed name, which is how the app
picks the tablet by default.

## Other XP-Pen displays

The wire format and the naming lookup are not model-specific; the preset list is. Any
Artist display whose scaler answers DDC should work, showing whatever presets its own
capability string declares. A panel that answers nothing simply shows as unavailable.
