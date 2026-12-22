// cluster-qr — Standalone, Zero-Dependency Pure-Cluster QR Code & Barcode Generator.

import std.sysutil
import std.strings
import src.binbuf
import src.options
import src.engine
import src.batch
import src.interactive
import src.qr_decode

fn print_help():
    println("cluster-qr v1.0.0 — Pure-Cluster QR Code & Barcode Generator")
    println("")
    println("Usage:")
    println("  cluster-qr <text> -o <out.(svg|png|webp|pdf|txt)> [options]")
    println("  cluster-qr <text> --ascii")
    println("  cluster-qr --batch <items.csv> --sheet A4 --cols 3 --rows 5 -o sheet.pdf")
    println("  cat urls.txt | cluster-qr --stdin --out-dir qrs/ --format webp")
    println("  cluster-qr --decode qr.png")
    println("  cluster-qr                              (interactive wizard)")
    println("")
    println("Options:")
    println("  -t, --type <qr|datamatrix|code128|code39|ean13|upca>  Code type (default: qr)")
    println("  -o, --output <path>             Output file (.svg, .png, .webp, .pdf, .txt)")
    println("  -f, --format <svg|png|webp|pdf|ascii> Force output format")
    println("  -e, --ec <L|M|Q|H>              QR error correction level (default: M; H with --logo)")
    println("  --qr-version <1..40>            Force specific QR version (default: auto)")
    println("  -s, --scale <N>                 Pixel/module scale (default: 10 QR, 3 1D)")
    println("  -m, --margin <N>                Quiet zone in modules (default: 4 QR, 10 1D)")
    println("  --height <px>                   1D barcode bar height in px (default: 80)")
    println("  --fg <color>                    Foreground color (#RRGGBB or name, default: #000000)")
    println("  --bg <color>                    Background color (#RRGGBB, none, default: #ffffff)")
    println("  --style <classic|rounded|dots|diamond> QR module style")
    println("  --eye-style <square|rounded|circle>    Finder eye style (SVG)")
    println("  --gradient <#HEX1,#HEX2>        Diagonal gradient fill (SVG/PNG/WebP)")
    println("  --frame <text>                  Add bottom CTA frame (e.g. \"SCAN ME\", SVG/PDF)")
    println("  --data-uri                      Output data:image/...;base64 URI (SVG/PNG)")
    println("  --verify                        Self-verify encoded QR scannability")
    println("  --decode <file.png>             Decode a QR PNG image to text")
    println("  --stdin                         Stream payloads line-by-line from stdin")
    println("  --sheet <A4|Letter>             Render batch CSV as printable PDF sticker sheet")
    println("  --cols <N> / --rows <N>         Sticker sheet grid size (default: 3x5)")
    println("  --logo <path>                   Center logo/badge (PNG for PNG/WebP; PNG/JPG/SVG for SVG)")
    println("  --wifi <SSID,PASS[,WPA]>        WiFi QR preset")
    println("  --upi <PA,PN[,AM[,TN]]>         UPI payment QR preset")
    println("  --vcard <NAME,PHONE[,MAIL,ORG]> vCard contact QR preset")
    println("  --email <TO[,SUBJ[,BODY]]>      Email QR preset")
    println("  --sms <NUMBER[,MSG]>            SMS QR preset")
    println("  --geo <LAT,LON>                 Geo location QR preset")
    println("  --event <TITLE,START[,END,LOC]> Calendar VEVENT QR preset")
    println("  --whatsapp <NUMBER[,MSG]>       WhatsApp wa.me QR preset")
    println("  --ascii, --terminal             Print UTF-8 half-block preview to terminal")
    println("  --invert                        Invert terminal half-block polarity")
    println("  --no-label                      Omit text label under 1D SVG barcode")
    println("  --batch <csv>                   Batch generate from CSV (text,filename[,type[,ec]])")
    println("  --out-dir <dir>                 Output directory for --batch (default: out)")
    println("  --json                          Print JSON result summary")
    println("  -q, --quiet                     Suppress status output")
    println("  -V, --version-info              Print version")
    println("  -h, --help                      Show this help")

fn json_escape(s: string) -> string:
    mut out := ""
    n := str_len(s)
    mut i := 0
    while i < n:
        c := str_byte(s, i)
        if c == 34:
            out = out + "\\\""
        elif c == 92:
            out = out + "\\\\"
        else:
            out = out + str_slice(s, i, i + 1)
        i += 1
    return out

fn print_result_json(r: GenResult):
    lb := chr(123)
    rb := chr(125)
    ok_s := if r.ok: "true" else: "false"
    mut j := lb + "\"ok\":" + ok_s
    j = j + ",\"type\":\"" + json_escape(r.code_type) + "\""
    j = j + ",\"format\":\"" + json_escape(r.format) + "\""
    j = j + ",\"output\":\"" + json_escape(r.out_path) + "\""
    j = j + ",\"version\":" + str(r.version)
    j = j + ",\"modules\":" + str(r.modules)
    j = j + ",\"mode\":\"" + json_escape(r.mode) + "\""
    j = j + ",\"mask\":" + str(r.mask)
    j = j + ",\"bytes\":" + str(r.bytes)
    j = j + ",\"elapsed_ms\":" + str(r.elapsed_ms)
    if r.verified:
        j = j + ",\"verified\":true"
    if !r.ok:
        j = j + ",\"error\":\"" + json_escape(r.error) + "\""
    j = j + rb
    println(j)

fn main() -> int:
    mut opt := default_options()
    if sys_argc() == 0:
        opt = interactive_options()
    else:
        opt = parse_options()

    if opt.show_help:
        print_help()
        return 0
    if opt.show_version:
        println("cluster-qr 1.0.0 (pure Cluster)")
        return 0
    if !opt.ok:
        if opt.json_out:
            println(chr(123) + "\"ok\":false,\"error\":\"" + json_escape(opt.error) + "\"" + chr(125))
        else:
            println("Error: " + opt.error)
        return 1

    if str_len(opt.decode_path) > 0:
        d := decode_qr_png_file(opt.decode_path)
        if !d.ok:
            if opt.json_out:
                println(chr(123) + "\"ok\":false,\"error\":\"" + json_escape(d.error) + "\"" + chr(125))
            else:
                println("Error: " + d.error)
            return 1
        if opt.json_out:
            println(chr(123) + "\"ok\":true,\"version\":" + str(d.version) + ",\"ec\":" + str(d.ec) + ",\"mask\":" + str(d.mask) + ",\"mode\":\"" + json_escape(d.mode) + "\",\"text\":\"" + json_escape(d.text) + "\"" + chr(125))
        else:
            println(d.text)
        return 0

    if opt.use_stdin:
        return run_stdin(opt)

    if str_len(opt.batch_csv) > 0:
        return run_batch(opt)

    if str_len(opt.text) == 0:
        print_help()
        return 1

    res := generate_one(opt)
    if !res.ok:
        if opt.json_out:
            print_result_json(res)
        else:
            println("Error: " + res.error)
        return 1

    if opt.data_uri or (res.format == "ascii" and str_len(res.out_path) == 0):
        if opt.json_out:
            print_result_json(res)
        else:
            println(res.ascii_text)
        return 0

    if str_len(res.out_path) == 0 and res.format == "svg":
        if opt.json_out:
            print_result_json(res)
        else:
            print(res.ascii_text)
        return 0

    if opt.json_out:
        print_result_json(res)
    elif !opt.quiet:
        if res.code_type == "qr":
            println("Generated QR (v" + str(res.version) + ", " + str(res.modules) + "x" + str(res.modules) + ", " + res.mode + ", mask " + str(res.mask) + ") -> " + res.out_path + " (" + str(res.bytes) + " bytes, " + str(res.elapsed_ms) + " ms)")
        else:
            println("Generated " + res.code_type + " (" + str(res.modules) + " modules) -> " + res.out_path + " (" + str(res.bytes) + " bytes, " + str(res.elapsed_ms) + " ms)")
    return 0
