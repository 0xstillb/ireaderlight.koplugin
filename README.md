# iReader KOReader plugins

A collection of external KOReader plugins for iReader devices. The plugins are
kept in separate folders so each one can be installed independently.

## Plugins

| Plugin | What it does |
| --- | --- |
| [iReader light presets](ireaderlight.koplugin/) | Controls the Ocean 5 Pro cold and warm frontlight and applies the device's saved light presets from KOReader. |
| [iReader Book screensaver](ireaderbookcover.koplugin/) | Sends the cover of the book open in KOReader to iReader's native **Book** screensaver. |

## Install

Download a release ZIP from [Releases](../../releases), extract it, and copy the
plugin folder you want to use into koreader/plugins/ on the device. Restart
KOReader. Each plugin's folder contains its own README with device-specific
setup and behavior details.

You can also copy a plugin folder directly from this repository. Keep the
folder name ending in .koplugin.

## Compatibility

The plugins target iReader firmware and use device-specific interfaces. They
were tested on an iReader Ocean 5 Pro. Firmware updates may change those
interfaces. See each plugin's README for known limitations.

## License

GNU Affero General Public License v3.0. See [LICENSE](LICENSE).
