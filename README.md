# iReader frontlight

This external KOReader plugin supports the iReader Ocean 5 Pro (SM07A-CKDA).
The normal frontlight dialog and gestures control the cold and warm LEDs through
the iReader service. No root access, ADB connection, or system settings
permission is needed during use.

## Installation

Download the plugin ZIP from [Releases](../../releases/latest) and extract it. Copy the included
`ireaderlight.koplugin` folder directly into `koreader/plugins/` on the device,
then restart KOReader. The resulting layout should be:

```text
koreader/
└── plugins/
    └── ireaderlight.koplugin/
        ├── _meta.lua
        ├── main.lua
        └── LICENSE
```

## Presets

In **Tools → More tools → iReader light presets**, choose Light off, Daytime,
Night, Quilt, or Custom. The plugin reads the device's saved preset levels and
its calibration data, and applies the corresponding light output. Adjust the
saved Daytime, Night and Custom settings in the iReader controls. The system
panel's selected preset and sliders are not changed by this plugin; using the
system controls can override the light output. KOReader rereads the hardware
when its frontlight dialog opens and on resume.

The plugin checks the device model, service transaction names, and readable
frontlight channels before enabling its hooks. The firmware's internal iReader
API and calibration data may change after a device update; a changed service
interface disables the plugin's controller instead of sending unknown commands.

The brightness, warmth and presets were tested on an Ocean 5 Pro; behavior
after a device reboot has not yet been verified.

## License

GNU Affero General Public License v3.0. See [LICENSE](LICENSE).
