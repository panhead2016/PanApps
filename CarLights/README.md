# Ignition — automatic Govee car lights

A tiny iOS app that turns Dalton's Govee **H6119** car interior lights on
with his saved colour and brightness every time the car starts — because
the kit itself won't reliably restore its state after the ignition cuts
its power.

## How it works

- The lights only exist when the car powers them. Ignition watches
  Bluetooth for the kit (Govee service UUID + `H6119` in the advertised
  name), connects, and writes three frames: **power on → saved colour →
  saved brightness**. The phone dictates the state every start; the kit's
  own memory is never trusted.
- **Primary trigger:** a Shortcuts automation — *When CarPlay connects →
  Open Ignition*, set to run immediately. The app scans and sends the
  moment it reaches the foreground.
- **Second net:** `bluetooth-central` background mode with central
  state restoration, so the lights appearing can also wake the app in
  the background. (Don't force-quit it — iOS can't wake a force-quit
  app.)
- Protocol: plaintext Govee BLE, frames taken byte-for-byte from the
  govee-ble-local library's H6119 profile — see `NOTES.md`.

## The app

One dark screen, cast iron and amber: a footwell-glow preview that
mirrors the chosen colour live, a swatch grid + custom colour picker, a
brightness slider, an "Every start" summary, a **Send now** bench-test
button, and a setup page with the Shortcuts steps. Status stays calm:
Waiting / Connecting / Sending / Lights on.

Bundle ID `com.panhead2016.ignition`, iOS 17+, display name **Ignition**.

## Build

GitHub Actions (`.github/workflows/build-carlights.yml` in PanApps,
macos-13) builds the unsigned IPA, or on a Mac:

```bash
./build-ipa.sh
```

That builds an unsigned IPA at `build/Ignition-unsigned.ipa` for signing
with FlareStore like the other PanApps builds.
