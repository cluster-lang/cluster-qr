# `cluster-qr` Benchmark & Ecosystem Comparison

Measured on **x86_64 Linux** using `bin/cluster-qr` (`--llvm -O2`, **341 KB**) and `bin/cluster-qr-clil` (`--clil`, **301 KB**).

---

## 1. Single-Shot Cold-Start Latency & Output Size (10 runs)

| Tool / Workload | Min (ms) | Avg (ms) | Output Size |
|---|---:|---:|---:|
| **`cluster-qr` (LLVM) — 1 QR (`https://cluster-lang.org`) → SVG** | **0.58 ms** | **0.66 ms** | 2,380 B |
| **`cluster-qr` (LLVM) — 1 QR → WebP (Color-Indexed VP8L + LZ77)** | **1.03 ms** | **1.26 ms** | **566 B** |
| **`cluster-qr` (LLVM) — 1 QR → PNG (1-bit PLTE + Deflate)** | **1.12 ms** | **1.42 ms** | **717 B** |
| `node` empty startup baseline (`process.exit(0)`) | 14.52 ms | 38.43 ms | — |
| `python3` + Pillow empty `330x330` PNG (no QR encoding) | 51.97 ms | 53.87 ms | — |

> **Cold-start & size takeaway:** `cluster-qr` encodes + writes a `330x330` lossless WebP in **1.03 ms (566 bytes)** and a 1-bit Deflate PNG in **1.12 ms (717 bytes)** — **46× faster** than Python + Pillow just opens and saves an empty `330x330` PNG.

---

## 2. Batch CSV Throughput (1,000 QR Codes, `v2` Byte/M, 3 runs)

| Format | Min Total (ms) | Avg Total (ms) | Per-Code (ms) | Throughput |
|---|---:|---:|---:|---:|
| **SVG (path-merged)** | **227.35 ms** | 234.65 ms | **0.227 ms** | **~4,398 QR/s** |
| **WebP (Color-Indexed VP8L + LZ77)** | **756.75 ms** | 761.43 ms | **0.757 ms** | **~1,321 QR/s** |
| **PNG (1-bit PLTE + Deflate)** | **879.14 ms** | 886.23 ms | **0.879 ms** | **~1,137 QR/s** |

---

## 3. Comparison vs Existing QR / Barcode Generators

*(Architectural & feature comparison; `qrencode` and `zint` were not installed locally so only `python3`+Pillow and `node` baselines were timed on this host.)*

| Capability | `cluster-qr` | `qrencode` (C) | `zint` (C) | Python `qrcode`/`segno` | Node `qrcode` |
|---|---|---|---|---|---|
| **Binary / Runtime** | **341 KB native**, 0 deps | ~100 KB + `libpng` + `libqrencode` | ~2 MB + `libpng`/`zlib` | Python 3 + Pillow (~60+ MB) | Node.js (~80+ MB) + `node_modules` |
| **QR Versions 1–40 (L/M/Q/H)** | Yes | Yes | Yes | Yes | Yes |
| **1D Barcodes** | **Code 128, Code 39, EAN-13, UPC-A** | No (QR only) | Yes (50+ symbologies) | No (QR only) | No (QR only) |
| **Native WebP Output** | **Yes (566 B VP8L)** | No | No | Only via Pillow | Only via `canvas`/`sharp` |
| **1-bit Compressed PNG** | **Yes (717 B Deflate)** | Yes (`libpng`) | Yes (`libpng`) | Only via Pillow | Only via `canvas`/`sharp` |
| **Center Logo Overlay (`--logo`)** | **Yes (SVG, PNG, WebP)** | No | No | Manual Pillow code | Manual Canvas code |
| **Payload Presets (`--wifi`, `--upi`, `--vcard`, `--email`, `--sms`)** | **Yes (built-in)** | No | No | Manual formatting | Manual formatting |
| **SVG Path-Merging + `--rounded`** | **Yes** | Basic SVG | Yes | `segno` yes | Basic |
| **Terminal UTF-8 Half-Block (`--ascii`)** | **Yes** | Yes | No | Yes | Yes |
| **Built-in `--batch` CSV + `--json`** | **Yes** | No | Partial (`--batch`) | Script required | Script required |
| **Cross-Platform Windows `.exe`** | **Yes (624 KB)** | Requires MSYS2/Cygwin | Yes | Needs Python | Needs Node |
