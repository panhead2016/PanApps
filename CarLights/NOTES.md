# Ignition — H6119 protocol notes

How the app talks to Dalton's Govee H6119 car interior lights, and where
every byte came from. Nothing here was invented or assumed from the TV
strip (H6098) — the H6119 is a different, older, simpler device.

## Source

**govee-ble-local 1.10.0** (PyPI), the open-source Govee BLE library by
Brady-Woods — the same library whose `aes_rc4_psk` work covers the H6098
TV strip. Its generated device database (`_generated/devices.py`, entry
`h6119`, goodsType 44) gives the H6119 profile:

- **Encryption: `none`** — plaintext frames. No handshake, no session key,
  no keep-alive needed for a short send. (The TV strip's encrypted
  session explicitly does NOT apply here.)
- **Colour scheme: `h60a6`** (the `33 05 15 01` RGBIC form, `kelvin_tint`)
- **Segments: 6** (`num_segments: 6`) — the all-segments mask is `0x3F`
- **Power form: `light`** (`f_01: light`)
- Support level in the library: **modelled** — inferred from the Govee
  app's own code, not hardware-traced. The frames follow the app's
  protocol exactly, but the first live proof is Dalton's own kit.

## Transport

- Service UUID: `00010203-0405-0607-0809-0a0b0c0d1910`
- Write characteristic: `00010203-0405-0607-0809-0a0b0c0d2b11` (writes
  without response)
- Notify characteristic: `00010203-0405-0607-0809-0a0b0c0d2b10` (unused
  by this app)
- Frames are 20 bytes; byte 19 is the XOR of bytes 0–18.
- Identification on iOS: no MAC is exposed, so the app scans for the
  Govee service UUID and matches a peripheral whose advertised name
  contains `H6119` (the kit advertises under a Govee name carrying its
  model number).

## Frames used

Produced by running the library's own builders
(`govee_ble_local.wire.build`) for this profile, then reproduced as
layouts in `GoveeController.swift`:

- **Power on** — `build.switch(True)`:
  `33 01 01 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 33`
- **Power off** — `build.switch(False)`:
  `33 01 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 32`
- **Brightness** — `build.brightness(pct)`: `33 04 <pct 0–100>`, zero
  fill, XOR. Example, 80%: `33 04 50 … 67`; 100%: `33 04 64 … 53`.
- **Colour** — `build.color_rgb_frames(r, g, b, "h60a6", segments=6)`:
  `33 05 15 01 <R> <G> <B> 00 00 00 00 00 3F 00 00 00 00 00 00 <xor>`
  (bytes 7–8 kelvin = 0, bytes 9–11 tint = 0, byte 12 = segment mask
  `0x3F`, all 6 segments). Example, red (255, 0, 0):
  `33 05 15 01 ff 00 00 00 00 00 00 00 3f 00 00 00 00 00 00 e2`

## Send sequence

On each connection the app writes, paced 200 ms apart, without response:

1. Power on
2. Saved colour
3. Saved brightness

The kit's own power-restore memory is never relied on — the phone
dictates the full state every start. A per-connection flag prevents
double-sends; it resets when the link drops (car off), so the next
drive sends again.
