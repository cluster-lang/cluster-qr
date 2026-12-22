#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$ROOT/bin/cluster-qr"
CLIL="$ROOT/bin/cluster-qr-clil"
TMP="/tmp/cluster_qr_tests"
rm -rf "$TMP"
mkdir -p "$TMP"

echo "[1/7] QR Numeric / Alphanumeric / Byte + EC L/M/Q/H..."
"$BIN" "12345678901234567890" -e L -o "$TMP/num.svg" --json | grep -q '"mode":"numeric"'
"$BIN" "HELLO WORLD 2026" -e Q -o "$TMP/alnum.svg" --json | grep -q '"mode":"alphanumeric"'
"$BIN" "https://cluster-lang.org/qr?v=1&ok=true" -e H -o "$TMP/byte.svg" --json | grep -q '"mode":"byte"'

echo "[2/7] Multi-block QR Version 7+ (version info + RS interleaving)..."
LONG_PAYLOAD="https://cluster-lang.org/docs/spec/iso-18004/multi-block-reed-solomon-interleaving-verification-payload-0123456789-abcdefghijklmnopqrstuvwxyz-ABCDEFGHIJKLMNOPQRSTUVWXYZ"
"$BIN" "$LONG_PAYLOAD" -e H -o "$TMP/v_long.png" --json | grep -q '"ok":true'
"$BIN" "$LONG_PAYLOAD" -e H -o "$TMP/v_long.webp" --json | grep -q '"ok":true'

echo "[3/7] PNG & WebP Pillow verification + pixel-exact parity..."
"$BIN" "https://github.com/cluster-lang" -e M --fg "#111827" --bg "#f8fafc" -o "$TMP/cmp.png" -q
"$BIN" "https://github.com/cluster-lang" -e M --fg "#111827" --bg "#f8fafc" -o "$TMP/cmp.webp" -q
python3 - << 'PY'
from PIL import Image
p1 = Image.open("/tmp/cluster_qr_tests/cmp.png").convert("RGB")
p2 = Image.open("/tmp/cluster_qr_tests/cmp.webp").convert("RGB")
assert p1.size == p2.size and p1.size[0] > 200, (p1.size, p2.size)
assert list(p1.getdata()) == list(p2.getdata()), "PNG and WebP pixels differ!"
v_png = Image.open("/tmp/cluster_qr_tests/v_long.png")
v_webp = Image.open("/tmp/cluster_qr_tests/v_long.webp")
v_png.load()
v_webp.load()
assert v_png.size == v_webp.size
print("  Pillow verified:", p1.size, "and multi-block:", v_png.size)
PY

echo "[4/7] 1D Barcodes: Code 128 & EAN-13..."
"$BIN" "INV-2026-0099" -t code128 -o "$TMP/c128.svg" --json | grep -q '"ok":true'
"$BIN" "590123412345" -t ean13 -o "$TMP/ean_auto.svg" --json | grep -q '"ok":true'
"$BIN" "5901234123457" -t ean13 -o "$TMP/ean_valid.svg" --json | grep -q '"ok":true'
if "$BIN" "5901234123450" -t ean13 -o "$TMP/ean_bad.svg" >/dev/null 2>&1; then
  echo "ERROR: bad EAN-13 check digit should have failed"
  exit 1
fi

echo "[5/7] Batch CSV mode..."
"$BIN" --batch "$ROOT/examples/batch_items.csv" --out-dir "$TMP/batch_out" --format svg --json | grep -q '"succeeded":6'
test -f "$TMP/batch_out/cluster_pdf_repo.svg"
test -f "$TMP/batch_out/retail_ean13.svg"

echo "[6/7] Interactive wizard mode..."
printf "qr\nhttps://cluster-lang.org\nM\nsvg\n%s/wiz.svg\n" "$TMP" | "$BIN" >/dev/null
test -s "$TMP/wiz.svg"

echo "[7/7] CL-IL vs LLVM byte-for-byte parity..."
"$BIN" "PARITY-TEST-2026" -e Q -o "$TMP/llvm.svg" -q
"$CLIL" "PARITY-TEST-2026" -e Q -o "$TMP/clil.svg" -q
cmp "$TMP/llvm.svg" "$TMP/clil.svg"

"$BIN" "PARITY-TEST-2026" -e Q -o "$TMP/llvm.png" -q
"$CLIL" "PARITY-TEST-2026" -e Q -o "$TMP/clil.png" -q
cmp "$TMP/llvm.png" "$TMP/clil.png"

"$BIN" "PARITY-TEST-2026" -e Q -o "$TMP/llvm.webp" -q
"$CLIL" "PARITY-TEST-2026" -e Q -o "$TMP/clil.webp" -q
cmp "$TMP/llvm.webp" "$TMP/clil.webp"

echo "[8/8] Center --logo (SVG/PNG/WebP), presets (--wifi/--upi/--vcard/--email/--sms), & UPC-A/Code39..."
python3 - << 'PY'
from PIL import Image, ImageDraw
im = Image.new("RGBA", (32, 32), (37, 99, 235, 255))
d = ImageDraw.Draw(im)
d.ellipse([6, 6, 26, 26], fill=(255, 255, 255, 255))
im.save("/tmp/cluster_qr_tests/logo.png")
PY

"$BIN" "https://cluster-lang.org" --logo "$TMP/logo.png" -o "$TMP/logo_qr.svg" --json | grep -q '"ok":true'
grep -q "data:image/png;base64," "$TMP/logo_qr.svg"
"$BIN" "https://cluster-lang.org" --logo "$TMP/logo.png" -o "$TMP/logo_qr.png" --json | grep -q '"ok":true'
"$BIN" "https://cluster-lang.org" --logo "$TMP/logo.png" -o "$TMP/logo_qr.webp" --json | grep -q '"ok":true'
python3 - << 'PY'
from PIL import Image
for p in ["/tmp/cluster_qr_tests/logo_qr.png", "/tmp/cluster_qr_tests/logo_qr.webp"]:
    im = Image.open(p).convert("RGB")
    im.load()
    # Center pixel must be white (inside ellipse) or blue, not pure black
    cx, cy = im.size[0] // 2, im.size[1] // 2
    px = im.getpixel((cx, cy))
    assert px[2] > 200, f"Unexpected center pixel {px} in {p}"
print("  Logo PNG & WebP verified!")
PY

"$BIN" --wifi "ClusterNet,secret123,WPA" -o "$TMP/wifi.svg" --json | grep -q '"ok":true'
"$BIN" --upi "zaid@upi,Mohammad Zaid,199,Invoice" -o "$TMP/upi.svg" --json | grep -q '"ok":true'
"$BIN" --vcard "Mohammad Zaid,+919873243896,zaid@example.com,Cluster" -o "$TMP/vcard.svg" --json | grep -q '"ok":true'
"$BIN" --email "hi@example.com,Hello,Body" -o "$TMP/email.svg" --json | grep -q '"ok":true'
"$BIN" --sms "+919873243896,Hi" -o "$TMP/sms.svg" --json | grep -q '"ok":true'
"$BIN" "03600029145" -t upca -o "$TMP/upca.svg" --json | grep -q '"ok":true'
"$BIN" "CLUSTER-2026" -t code39 -o "$TMP/code39.svg" --json | grep -q '"ok":true'

echo "[9/9] Vector PDF, Sticker Sheet, Designer Styles, --verify/--decode, --stdin, DataMatrix..."
"$BIN" "https://cluster-lang.org/pdf" --frame "SCAN ME" -o "$TMP/single.pdf" --json | grep -q '"ok":true'
"$BIN" "INV-PDF-001" -t code128 -o "$TMP/c128.pdf" --json | grep -q '"ok":true'
"$BIN" --batch "$ROOT/examples/batch_items.csv" --sheet A4 --cols 2 --rows 3 -o "$TMP/sheet.pdf" --json | grep -q '"succeeded":6'
if command -v pdfinfo >/dev/null 2>&1; then
  pdfinfo "$TMP/single.pdf" | grep -q "Pages:.*1"
  pdfinfo "$TMP/sheet.pdf" | grep -q "Pages:.*1"
fi

"$BIN" "https://cluster-lang.org/style" --style dots --gradient "#2563eb,#9333ea" --frame "SCAN ME" -o "$TMP/styled.svg" --json | grep -q '"ok":true'
grep -q "linearGradient" "$TMP/styled.svg"
"$BIN" "https://cluster-lang.org/style" --style diamond --gradient "#2563eb,#9333ea" -o "$TMP/styled.png" --json | grep -q '"ok":true'
"$BIN" "https://cluster-lang.org/style" --style dots --gradient "#2563eb,#9333ea" -o "$TMP/styled.webp" --json | grep -q '"ok":true'

"$BIN" "https://cluster-lang.org/decode-roundtrip" --verify -o "$TMP/dec_test.png" --json | grep -q '"verified":true'
DECODED=$("$BIN" --decode "$TMP/dec_test.png")
test "$DECODED" = "https://cluster-lang.org/decode-roundtrip"

printf "alpha\nbeta\ngamma\n" | "$BIN" --stdin --out-dir "$TMP/stdin_out" --format webp --json | grep -q '"succeeded":3'
test -f "$TMP/stdin_out/item_1.webp"
test -f "$TMP/stdin_out/item_3.webp"

"$BIN" "DM-2026-TEST" -t datamatrix -o "$TMP/dm.svg" --json | grep -q '"ok":true'
"$BIN" "DM-2026-TEST" -t datamatrix -o "$TMP/dm.png" --json | grep -q '"ok":true'
"$BIN" "DM-2026-TEST" -t datamatrix -o "$TMP/dm.webp" --json | grep -q '"ok":true'
"$BIN" "DM-2026-TEST" -t datamatrix -o "$TMP/dm.pdf" --json | grep -q '"ok":true'

echo "[10/10] --eye-style, --geo/--event/--whatsapp, --data-uri, adaptive --decode & --static-rt..."
if ldd "$BIN" | grep -q "libcluster_rt"; then
  echo "FAIL: expected --static-rt binary without libcluster_rt.so"
  exit 1
fi
"$BIN" "https://cluster-lang.org/eye" --style dots --eye-style circle -o "$TMP/eye_circle.svg" --json | grep -q '"ok":true'
grep -q "<circle " "$TMP/eye_circle.svg"
"$BIN" "https://cluster-lang.org/eye" --style rounded --eye-style rounded -o "$TMP/eye_round.svg" --json | grep -q '"ok":true'
"$BIN" --geo "28.6139,77.2090" -o "$TMP/geo.png" -q
test "$("$BIN" --decode "$TMP/geo.png")" = "geo:28.6139,77.2090"
"$BIN" --event "Launch,20261225T100000Z,20261225T120000Z,HQ" -o "$TMP/ev.png" -q
"$BIN" --decode "$TMP/ev.png" | grep -q "BEGIN:VEVENT"
"$BIN" --whatsapp "+91 98765-43210,Hello" -o "$TMP/wa.png" -q
"$BIN" --decode "$TMP/wa.png" | grep -q "https://wa.me/919876543210?text=Hello"
"$BIN" "https://cluster-lang.org/uri" --format svg --data-uri | grep -q "^data:image/svg+xml;base64,"
"$BIN" "https://cluster-lang.org/uri" --format png --data-uri | grep -q "^data:image/png;base64,"
"$BIN" "COLORED-DECODE-OK" --fg "#f59e0b" --bg "#ffffff" -o "$TMP/colored.png" -q
test "$("$BIN" --decode "$TMP/colored.png")" = "COLORED-DECODE-OK"

echo "ALL CLUSTER-QR TESTS PASSED!"
