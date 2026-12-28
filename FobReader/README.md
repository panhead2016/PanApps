# FobReader — reader-only fob identifier

A tiny iOS app that tells you what your work fob actually is, so you can ask IT/Facilities the right question about a mobile / Apple Wallet credential.

**It is reader-only by design.** It does not store, copy, transmit, or emulate any credential — and no iOS app can emulate a fob (Apple gives apps no card-emulation API; Wallet credentials must be provisioned and signed by the issuer).

## What it reports
- Technology: ISO 14443-A / MIFARE, ISO 7816, ISO 15693, or FeliCa
- Family: DESFire, Plus, Ultralight, MIFARE (iOS-hidden), ISO 7816 / iCLASS SE-Seos class, etc.
- Identifier (UID) as read + reversed, AID / historical bytes (ISO 7816), manufacturer/serial (ISO 15693), NDEF status
- A plain-English verdict + a copy-ready message to IT with a Share button for the full report

**If it reads nothing after 3 tries:** your fob is almost certainly 125 kHz Prox. iPhone NFC is 13.56 MHz only — different radio hardware — so it can't read or emit that at all.

## Build it on your Mac (I'm on Linux, so I can't compile an IPA here)
1. Unzip, open `FobReader/FobReader.xcodeproj` in Xcode on your MacBook Pro.
2. Target: FobReader → Signing & Capabilities → pick your team. Bundle ID is `com.panhead2016.fobreader` — change it if Xcode complains it's taken.
3. Make sure the **Near Field Communication Tag Reading** capability / the included `FobReader.entitlements` (TAG format) is present — it is in the project.
4. Plug in your iPhone, Run. Or Archive → export an unsigned/Ad Hoc IPA and sign/install it with FlareStore/Feather like your other sideloads.

Or run the helper:
```bash
./build-ipa.sh
```
That builds an unsigned IPA at `build/FobReader-unsigned.ipa` for signing with your usual sideload tool.

Requires iOS 17+. NFC scanning is iPhone-only (iPad has no NFC reader for tags).
