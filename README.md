# DualVisionInventoryDemo

MVP demonstrating dual-mode scanning in one live camera session:

- **Fast path** — `DataScannerViewController` live-detects UPC/EAN barcodes and QR codes, hardware-accelerated, near-instant.
- **Slow path** — a manual "no barcode — photograph it" button calls `capturePhoto()` on that *same* running session (no separate camera pipeline) and sends the still to a Claude vision call for identification.

## Requirements

- Xcode 16+ with iOS 17+ SDK
- A real iOS device (DataScannerViewController needs Neural Engine — won't work in Simulator)
- An Anthropic API key for the vision identification path

## Setup

1. **Generate the Xcode project** (requires [XcodeGen](https://github.com/yonaskolb/XcodeGen)):
   ```bash
   xcodegen generate
   ```

2. **Set your Anthropic API key** in the scheme:
   Product > Scheme > Edit Scheme > Run > Arguments > Environment Variables:
   `ANTHROPIC_API_KEY = sk-ant-...`

3. **Run on a real device** — connect your iPhone and select it as the run destination.

## Project structure

```
project.yml                          # XcodeGen spec
DualVisionInventoryDemo/
  DualVisionInventoryApp.swift       # @main App entry point
  ContentView.swift                  # Main UI: scanner + inventory list
  ScannerView.swift                  # DataScannerViewController wrapper
  InventoryItem.swift                # Model + InventoryStore
  VisionAgentClient.swift            # Claude API vision call
  Info.plist                         # Camera permission
```

## Tuning

- **Symbology list** in `ScannerView.swift` — currently `.qr, .ean13, .ean8, .upce, .code128`.
- **Dedupe window** in `InventoryStore` (5s) — tune based on how long items sit in frame.
- **`qualityLevel: .balanced`** — bump to `.accurate` for small/damaged codes; costs latency.
- **Vision agent prompt** in `VisionAgentClient.swift` — currently returns a one-sentence description; swap for structured JSON once past feel-testing.
