// Shared generation & file-output engine for QR Codes and 1D Barcodes.

import std.sysutil
import std.strings
import src.options
import src.binbuf
import src.qr_encode
import src.barcode
import src.render_svg
import src.render_png
import src.render_webp
import src.render_ascii
import src.render_pdf
import src.logo
import src.qr_decode
import src.datamatrix

model GenResult:
    ok: bool
    error: string
    code_type: string
    format: string
    out_path: string
    version: int
    modules: int
    mode: string
    mask: int
    bytes: int
    elapsed_ms: int
    verified: bool
    ascii_text: string

fn write_text_file(path: string, content: string) -> bool:
    mut b := bin_new(str_len(content) + 1)
    bin_push_str(&b, content)
    ok := bin_write_file(b, path)
    bin_free(&b)
    return ok

fn generate_one(opt: QrOptions) -> GenResult:
    t0 := sys_mono_ms()
    fmt := infer_format(opt.out_path, opt.format)
    fg_rgb := parse_hex_color(opt.fg, 0, 0, 0, "#000000")
    bg_rgb := parse_hex_color(opt.bg, 255, 255, 255, "#ffffff")

    if fmt != "svg" and fmt != "png" and fmt != "webp" and fmt != "ascii" and fmt != "pdf":
        return GenResult(
            ok: false, error: "Unsupported output format: " + fmt + " (use svg, png, webp, pdf, or ascii)",
            code_type: opt.code_type, format: fmt, out_path: opt.out_path,
            version: 0, modules: 0, mode: "", mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
        )

    if opt.code_type == "qr" or opt.code_type == "datamatrix":
        mut qr := QrCode(version: 0, size: 0, ec: opt.ec, mask: 0, mode: "datamatrix", modules: vector[int](), ok: false, error: "")
        if opt.code_type == "qr":
            qr = encode_qr(opt.text, opt.ec, opt.version)
        else:
            dm := encode_datamatrix(opt.text)
            qr = QrCode(version: 0, size: dm.size, ec: 0, mask: 0, mode: "datamatrix", modules: dm.modules, ok: dm.ok, error: dm.error)

        if !qr.ok:
            return GenResult(
                ok: false, error: qr.error,
                code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                version: 0, modules: 0, mode: qr.mode, mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
            )

        mut verified_ok := false
        if opt.verify and opt.code_type == "qr":
            verified_ok = verify_qr_self(qr, opt.text)
            if !verified_ok:
                return GenResult(
                    ok: false, error: "QR self-verification failed",
                    code_type: "qr", format: fmt, out_path: opt.out_path,
                    version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
                )

        mut bytes_written := 0
        mut ascii_out := ""
        if fmt == "svg":
            mut logo_uri := ""
            if str_len(opt.logo_path) > 0:
                lraw := read_binary_file(opt.logo_path)
                if str_len(lraw) == 0:
                    return GenResult(
                        ok: false, error: "Cannot read logo file: " + opt.logo_path,
                        code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                        version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                    )
                mut mime := "image/png"
                if str_ends_with_ci(opt.logo_path, ".svg"):
                    mime = "image/svg+xml"
                elif str_ends_with_ci(opt.logo_path, ".jpg") or str_ends_with_ci(opt.logo_path, ".jpeg"):
                    mime = "image/jpeg"
                elif str_ends_with_ci(opt.logo_path, ".webp"):
                    mime = "image/webp"
                logo_uri = "data:" + mime + ";base64," + base64_encode(lraw)
            svg := render_qr_svg_styled_ex(qr, opt.margin, opt.scale, opt.fg, opt.bg, opt.style, opt.eye_style, opt.grad2, opt.frame, logo_uri)
            if opt.data_uri:
                uri := "data:image/svg+xml;base64," + base64_encode(svg)
                bytes_written = str_len(uri)
                ascii_out = uri
            else:
                bytes_written = str_len(svg)
                if str_len(opt.out_path) > 0:
                    if !write_text_file(opt.out_path, svg):
                        return GenResult(
                            ok: false, error: "Failed to write file: " + opt.out_path,
                            code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                            version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                        )
                else:
                    ascii_out = svg
        elif fmt == "pdf":
            if str_len(opt.out_path) == 0:
                return GenResult(
                    ok: false, error: "Output path (-o file.pdf) is required for PDF format",
                    code_type: opt.code_type, format: fmt, out_path: "",
                    version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                )
            mut pdf := render_qr_pdf(qr, opt.margin, fg_rgb, bg_rgb, opt.frame)
            bytes_written = pdf.len
            ok := bin_write_file(pdf, opt.out_path)
            bin_free(&pdf)
            if !ok:
                return GenResult(
                    ok: false, error: "Failed to write PDF: " + opt.out_path,
                    code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                    version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                )
        elif fmt == "png":
            if str_len(opt.out_path) == 0 and !opt.data_uri:
                return GenResult(
                    ok: false, error: "Output path (-o file.png) is required for PNG format",
                    code_type: opt.code_type, format: fmt, out_path: "",
                    version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                )
            has_grad := str_len(opt.grad2) > 0
            is_styled := (opt.style == "dots" or opt.style == "diamond")
            mut png := bin_new(0)
            if str_len(opt.logo_path) > 0 or has_grad or is_styled:
                fg2_rgb := parse_hex_color(opt.grad2, fg_rgb.r, fg_rgb.g, fg_rgb.b, opt.fg)
                mut rgb := rasterize_qr_styled_rgb(qr, opt.margin, opt.scale, fg_rgb, fg2_rgb, has_grad, bg_rgb, opt.style)
                if str_len(opt.logo_path) > 0:
                    logo := decode_png_logo(opt.logo_path)
                    if !logo.ok:
                        bin_free(&png)
                        return GenResult(
                            ok: false, error: logo.error,
                            code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                            version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                        )
                    composite_logo_rgb(&rgb, logo, qr.size, opt.margin, opt.scale, bg_rgb)
                bin_free(&png)
                png = encode_png_rgb(rgb)
            else:
                grid := rasterize_qr(qr, opt.margin, opt.scale)
                bin_free(&png)
                png = encode_png_grid(grid, fg_rgb, bg_rgb)
            if opt.data_uri:
                raw_png := str_from_parts(png.data, png.len)
                uri := "data:image/png;base64," + base64_encode(raw_png)
                bytes_written = str_len(uri)
                ascii_out = uri
                bin_free(&png)
            else:
                bytes_written = png.len
                ok := bin_write_file(png, opt.out_path)
                bin_free(&png)
                if !ok:
                    return GenResult(
                        ok: false, error: "Failed to write PNG: " + opt.out_path,
                        code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                        version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                    )
        elif fmt == "webp":
            if str_len(opt.out_path) == 0:
                return GenResult(
                    ok: false, error: "Output path (-o file.webp) is required for WebP format",
                    code_type: opt.code_type, format: fmt, out_path: "",
                    version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                )
            has_grad := str_len(opt.grad2) > 0
            is_styled := (opt.style == "dots" or opt.style == "diamond")
            mut wp := bin_new(0)
            if str_len(opt.logo_path) > 0 or has_grad or is_styled:
                fg2_rgb := parse_hex_color(opt.grad2, fg_rgb.r, fg_rgb.g, fg_rgb.b, opt.fg)
                mut rgb := rasterize_qr_styled_rgb(qr, opt.margin, opt.scale, fg_rgb, fg2_rgb, has_grad, bg_rgb, opt.style)
                if str_len(opt.logo_path) > 0:
                    logo := decode_png_logo(opt.logo_path)
                    if !logo.ok:
                        bin_free(&wp)
                        return GenResult(
                            ok: false, error: logo.error,
                            code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                            version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                        )
                    composite_logo_rgb(&rgb, logo, qr.size, opt.margin, opt.scale, bg_rgb)
                bin_free(&wp)
                wp = encode_webp_rgb(rgb)
            else:
                grid := rasterize_qr(qr, opt.margin, opt.scale)
                bin_free(&wp)
                wp = encode_webp_grid(grid, fg_rgb, bg_rgb)
            bytes_written = wp.len
            ok := bin_write_file(wp, opt.out_path)
            bin_free(&wp)
            if !ok:
                return GenResult(
                    ok: false, error: "Failed to write WebP: " + opt.out_path,
                    code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                    version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                )
        else:
            ascii_out = render_qr_terminal(qr, opt.margin, opt.invert)
            bytes_written = str_len(ascii_out)
            if str_len(opt.out_path) > 0:
                if !write_text_file(opt.out_path, ascii_out):
                    return GenResult(
                        ok: false, error: "Failed to write file: " + opt.out_path,
                        code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                        version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask, bytes: 0, elapsed_ms: 0, verified: verified_ok, ascii_text: ""
                    )

        elapsed := sys_mono_ms() - t0
        return GenResult(
            ok: true, error: "",
            code_type: opt.code_type, format: fmt, out_path: opt.out_path,
            version: qr.version, modules: qr.size, mode: qr.mode, mask: qr.mask,
            bytes: bytes_written, elapsed_ms: elapsed, verified: verified_ok, ascii_text: ascii_out
        )

    elif opt.code_type == "code128" or opt.code_type == "ean13" or opt.code_type == "upca" or opt.code_type == "code39":
        mut bc := Barcode1D(kind: opt.code_type, label: "", bars: vector[int](), width: 0, ok: false, error: "")
        if opt.code_type == "code128":
            bc = encode_code128(opt.text)
        elif opt.code_type == "ean13":
            bc = encode_ean13(opt.text)
        elif opt.code_type == "upca":
            bc = encode_upca(opt.text)
        else:
            bc = encode_code39(opt.text)

        if !bc.ok:
            return GenResult(
                ok: false, error: bc.error,
                code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                version: 0, modules: 0, mode: opt.code_type, mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
            )

        mut bytes_written := 0
        mut ascii_out := ""
        if fmt == "svg":
            svg := render_barcode_svg(bc, opt.margin, opt.scale, opt.bar_height, opt.fg, opt.bg, !opt.no_label)
            bytes_written = str_len(svg)
            if str_len(opt.out_path) > 0:
                if !write_text_file(opt.out_path, svg):
                    return GenResult(
                        ok: false, error: "Failed to write file: " + opt.out_path,
                        code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                        version: 0, modules: bc.width, mode: opt.code_type, mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
                    )
            else:
                ascii_out = svg
        elif fmt == "pdf":
            if str_len(opt.out_path) == 0:
                return GenResult(
                    ok: false, error: "Output path (-o file.pdf) is required for PDF format",
                    code_type: opt.code_type, format: fmt, out_path: "",
                    version: 0, modules: bc.width, mode: opt.code_type, mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
                )
            mut pdf := render_barcode_pdf(bc, opt.margin, fg_rgb, bg_rgb, !opt.no_label)
            bytes_written = pdf.len
            ok := bin_write_file(pdf, opt.out_path)
            bin_free(&pdf)
            if !ok:
                return GenResult(
                    ok: false, error: "Failed to write PDF: " + opt.out_path,
                    code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                    version: 0, modules: bc.width, mode: opt.code_type, mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
                )
        elif fmt == "png":
            if str_len(opt.out_path) == 0:
                return GenResult(
                    ok: false, error: "Output path (-o file.png) is required for PNG format",
                    code_type: opt.code_type, format: fmt, out_path: "",
                    version: 0, modules: bc.width, mode: opt.code_type, mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
                )
            grid := rasterize_barcode(bc, opt.margin, opt.scale, opt.bar_height)
            mut png := encode_png_grid(grid, fg_rgb, bg_rgb)
            bytes_written = png.len
            ok := bin_write_file(png, opt.out_path)
            bin_free(&png)
            if !ok:
                return GenResult(
                    ok: false, error: "Failed to write PNG: " + opt.out_path,
                    code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                    version: 0, modules: bc.width, mode: opt.code_type, mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
                )
        elif fmt == "webp":
            if str_len(opt.out_path) == 0:
                return GenResult(
                    ok: false, error: "Output path (-o file.webp) is required for WebP format",
                    code_type: opt.code_type, format: fmt, out_path: "",
                    version: 0, modules: bc.width, mode: opt.code_type, mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
                )
            grid := rasterize_barcode(bc, opt.margin, opt.scale, opt.bar_height)
            mut wp := encode_webp_grid(grid, fg_rgb, bg_rgb)
            bytes_written = wp.len
            ok := bin_write_file(wp, opt.out_path)
            bin_free(&wp)
            if !ok:
                return GenResult(
                    ok: false, error: "Failed to write WebP: " + opt.out_path,
                    code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                    version: 0, modules: bc.width, mode: opt.code_type, mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
                )
        else:
            ascii_out = render_barcode_terminal(bc, opt.margin)
            bytes_written = str_len(ascii_out)
            if str_len(opt.out_path) > 0:
                if !write_text_file(opt.out_path, ascii_out):
                    return GenResult(
                        ok: false, error: "Failed to write file: " + opt.out_path,
                        code_type: opt.code_type, format: fmt, out_path: opt.out_path,
                        version: 0, modules: bc.width, mode: opt.code_type, mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
                    )

        elapsed := sys_mono_ms() - t0
        return GenResult(
            ok: true, error: "",
            code_type: opt.code_type, format: fmt, out_path: opt.out_path,
            version: 0, modules: bc.width, mode: opt.code_type, mask: 0,
            bytes: bytes_written, elapsed_ms: elapsed, verified: false, ascii_text: ascii_out
        )

    return GenResult(
        ok: false, error: "Unknown --type: " + opt.code_type + " (use qr, datamatrix, code128, code39, ean13, or upca)",
        code_type: opt.code_type, format: fmt, out_path: opt.out_path,
        version: 0, modules: 0, mode: "", mask: 0, bytes: 0, elapsed_ms: 0, verified: false, ascii_text: ""
    )
