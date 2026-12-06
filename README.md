# iReader KOReader plugins

A collection of external KOReader plugins for iReader devices. The plugins are
kept in separate folders so each one can be installed independently.

## Plugins

| Plugin | What it does |
| --- | --- |
| [iReader light presets](ireaderlight.koplugin/) | Controls the Ocean 5 Pro cold and warm frontlight and applies the device's saved light presets from KOReader. |
| [iReader Book screensaver](ireaderbookcover.koplugin/) | Sends the cover of the book open in KOReader to iReader's native **Book** screensaver. |

## Install

For iReader light presets, download the ZIP from [Releases](../../releases) and
copy its included plugin folder to koreader/plugins/ on the device. The current
v1.0.0 release contains the light plugin.

The Book screensaver plugin is available in the [main branch source
archive](../../archive/refs/heads/main.zip). Extract it and copy the
ireaderbookcover.koplugin folder to koreader/plugins/. Restart KOReader. Each
plugin folder contains a README with device-specific setup and behavior details.

## Compatibility

The plugins target iReader firmware and use device-specific interfaces. They
were tested on an iReader Ocean 5 Pro. Firmware updates may change those
interfaces. See each plugin's README for known limitations.

## License

GNU Affero General Public License v3.0. See [LICENSE](LICENSE).
