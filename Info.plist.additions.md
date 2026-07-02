# Info.plist additions

Xcode's SwiftUI App template manages Info.plist settings via the target's
**Info** tab rather than a checked-in file by default. Add this one entry
there (or in Info.plist directly if you're using a standalone file):

| Key | Type | Value |
|---|---|---|
| Privacy - Camera Usage Description (`NSCameraUsageDescription`) | String | "This app uses the camera to scan barcodes, QR codes, and photograph items for identification." |

No photo library permission is needed for this MVP — `capturePhoto()`
returns a `UIImage` in memory; we don't write it to the Photos library.
