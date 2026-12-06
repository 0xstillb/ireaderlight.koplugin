# iReader Book screensaver

This KOReader plugin supplies the current book cover to the iReader Ocean 5
Pro's native **Book** screensaver. It uses the Book image format and directory
used by the device firmware, without selecting a Custom wallpaper or adding a
book to the iReader library.

Copy `ireaderbookcover.koplugin` into `koreader/plugins/` and restart KOReader.
In **Tools → More tools → iReader Book screensaver**, enable the plugin. If the
older KOReader iReader Custom sleep-cover integration was enabled, the plugin
turns it off and enables this integration on first start.

On iReader, choose **Settings → Display → Screensaver → Book**. Open a book in
KOReader; its cover is sent to the Book screensaver and refreshed when another
book is opened. If a book has no cover, the last available cover is retained.
The plugin writes only its own generated Book image and does not delete images
belonging to other apps. If another reader supplies a newer Book image, KOReader
will publish its cover again when it resumes.

This is a device-specific integration with internal firmware behavior. It does
not synchronize book metadata or reading progress with the iReader reader app.
