# `cluster-qr` — Pure-Cluster QR Code & Barcode Generator

> **Status:** This project is under active development — new features will be continuously added over time, and it is **ready for testing and real-world use**.

Standalone, zero-dependency, pure-Cluster CLI tool that generates **QR Codes (ISO/IEC 18004, Versions 1–40)**, **DataMatrix (ECC 200)**, **Code 128**, **Code 39**, **EAN-13**, and **UPC-A** barcodes directly into **`.svg`**, **`.png`** (1-bit Deflate), **`.webp`** (Color-Indexed lossless VP8L), **`.pdf`** (infinite-DPI vector PDFs & printable A4/Letter sticker sheets), and **terminal UTF-8 half-block previews**, with **center logo overlay**, **designer styles/gradients/frames**, **built-in `--verify`/`--decode`**, **`--stdin` streaming**, **payload presets**, and **batch CSV** modes.

> **Platform Support:** Prebuilt binaries are included for **Linux (Debian 12/13, x86_64)** (`bin/cluster-qr`) and **Windows x86_64** (`bin/cluster-qr.exe`). macOS builds can be produced via GitHub Actions. Project is in active development.

## Features
- **Pure-Cluster ISO/IEC 18004 QR Encoder (V1–V40):**
  - Auto-selects **Numeric**, **Alphanumeric**, or **Byte (UTF-8)** mode and smallest fitting version (`1`–`40`).
  - Full **GF(256) Reed-Solomon** error correction (`L`, `M`, `Q`, `H`) with multi-block interleaving and all **8 mask patterns** (`N1`–`N4` penalty rules).
- **1D Barcodes:** **Code 128 (Auto B/C)**, **Code 39**, **EAN-13**, and **UPC-A** (with check-digit calculation/validation).
- **Zero-Dependency Compressed Renderers:**
  - **SVG:** Path-merged crisp vectors (`<path>`) or `--rounded` modules, custom `--fg` / `--bg`, self-contained `--logo` embedding.
  - **PNG:** 1-bit `PLTE` + Fixed-Huffman DEFLATE (`~717 B` for a `330x330` QR; 24-bit RGB with `--logo`).
  - **WebP:** Color-Indexed (8 pixels/byte) + LZ77 lossless VP8L (`~566 B` for a `330x330` QR).
  - **Terminal:** `--ascii` UTF-8 half-block preview directly in your terminal.
- **Branded QR & Presets:** `--logo <path>`, `--wifi`, `--upi`, `--vcard`, `--email`, `--sms`.
- **Automation Ready:** `--batch <file.csv>` high-speed generator and `--json` output.

## Quick Start

```bash
./bin/cluster-qr "https://cluster-lang.org" -o qr.svg
./bin/cluster-qr "https://cluster-lang.org" -o qr.png --ec H --fg "#111827" --bg "#f8fafc"
./bin/cluster-qr "https://cluster-lang.org" -o qr.webp --ec M
./bin/cluster-qr "https://cluster-lang.org" --logo logo.png -o branded.png
./bin/cluster-qr "https://cluster-lang.org" --ascii
```

### Payload Presets & Barcodes
```bash
./bin/cluster-qr --wifi "MyWiFi,SuperSecret,WPA" -o wifi.svg
./bin/cluster-qr --upi "name@upi,Merchant,199,Order123" -o pay.png
./bin/cluster-qr --vcard "Jane Doe,+15551234567,jane@example.com,Acme" -o card.svg
./bin/cluster-qr "INV-2026-001" -t code128 -o invoice.svg
./bin/cluster-qr "590123412345" -t ean13 -o ean13.png
./bin/cluster-qr "03600029145" -t upca -o upca.svg
./bin/cluster-qr "CLUSTER-2026" -t code39 -o code39.svg
```

### Designer QRs, Vector PDF, Sticker Sheets, & Verification
```bash
# Designer QR with circular dots, gradient, and CTA frame
./bin/cluster-qr "https://cluster-lang.org" --style dots --gradient "#2563eb,#9333ea" --frame "SCAN ME" -o styled.svg

# Single vector PDF or printable A4 sticker sheet from CSV
./bin/cluster-qr "https://cluster-lang.org" --frame "SCAN ME" -o qr.pdf
./bin/cluster-qr --batch examples/batch_items.csv --sheet A4 --cols 3 --rows 5 -o sheet.pdf

# Self-verify on encode + decode a QR PNG
./bin/cluster-qr "https://cluster-lang.org" --verify -o qr.png
./bin/cluster-qr --decode qr.png

# Stream payloads from stdin + DataMatrix
printf "SKU-101\nSKU-102\n" | ./bin/cluster-qr --stdin --out-dir qrs/ --format webp
./bin/cluster-qr "DM-2026-01" -t datamatrix -o dm.svg
```

### Batch CSV Mode
```bash
./bin/cluster-qr --batch examples/batch_items.csv --out-dir out/ --format svg --json
```

### New Upgrades (Static-RT, Finder Eye Styles, Presets, Data-URI, Adaptive Decode)
- **Zero-dependency Linux binary:** Built with `--static-rt` (no `libcluster_rt.so` needed)
- **Finder eye styles (SVG):** `--eye-style square|rounded|circle`
- **Data URI output:** `--data-uri` emits `data:image/svg+xml;base64,...` or `data:image/png;base64,...`
- **Extra presets:** `--geo <LAT,LON>`, `--event <TITLE,START[,END,LOC]>`, `--whatsapp <NUM[,MSG]>`
- **Adaptive `--decode`:** Automatically computes luminance threshold so colored/low-contrast PNGs decode reliably

### Interactive Wizard
Run with no arguments:
```bash
./bin/cluster-qr
```

## Measured Performance (1,000 QR Codes, `v2` Byte/M)
- **SVG:** `227.35 ms` (`0.227 ms/code`, `~2.3 KB` each)
- **WebP (Color-Indexed VP8L + LZ77):** `756.75 ms` (`0.757 ms/code`, `~566 B` each)
- **PNG (1-bit PLTE + Deflate):** `879.14 ms` (`0.879 ms/code`, `~717 B` each)

## License
Non-commercial use is free; commercial use requires a license from **Mohammad Zaid / Cluster**. See [LICENSE](LICENSE).
