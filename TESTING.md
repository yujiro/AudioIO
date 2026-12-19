# Verification · 0.6.0

macOS 27.3 (Apple silicon). The universal app was built locally. The DMG and its enclosed app passed Gatekeeper assessment with a notarized Developer ID. The bundled license matched LICENSE. Both executables were checked for arm64 and x86_64 slices.

Run `tests/run.sh` for simulated routes. In a logged-in macOS GUI session, `MENU_TEST=1 tests/run.sh` also constructs menus. Fixtures use separate preferences and stub audio devices. Tests cover independent pins, loss and return of devices, rejected changes, a competing change, truncation, duplicate names, empty lists and English/Japanese menu labels. The website uses AppKit views rendered with simulated devices.

未検証 / Still to test on hardware
- [ ] Intel Mac and macOS 11, fresh browser download and installation on a second Mac
- [ ] Physical input and output changes, Bluetooth reconnect, sleep and wake, USB and HDMI hotplug
- [ ] VoiceOver, notch and crowded menu bars, meeting apps with system vs explicit routes
- [ ] Upgrade and removal with persisted pins, duplicate launches

Before testing, stop calls and recording. Note both default routes and pins. Use non-sensitive audio. Restore both routes and all preferences afterwards. Record actual results, not device identifiers.
