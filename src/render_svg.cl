// Pure-Cluster SVG Renderer for QR Codes and 1D Barcodes.

import std.strbuf
import std.strings
import src.binbuf
import src.qr_encode
import src.barcode

fn xml_escape(s: string) -> string:
    mut sb := strbuf_new(256)
    n := str_len(s)
    mut i := 0
    while i < n:
        c := str_byte(s, i)
        if c == 38:
            strbuf_push(&sb, "&amp;")
        elif c == 60:
            strbuf_push(&sb, "&lt;")
        elif c == 62:
            strbuf_push(&sb, "&gt;")
        elif c == 34:
            strbuf_push(&sb, "&quot;")
        else:
            strbuf_push(&sb, str_slice(s, i, i + 1))
        i += 1
    return strbuf_finish(&sb)

fn render_qr_svg(qr: QrCode, margin: int, scale: int, fg: string, bg: string, rounded: bool) -> string:
    st := if rounded: "rounded" else: "classic"
    return render_qr_svg_styled(qr, margin, scale, fg, bg, st, "", "", "")

fn render_qr_svg_logo(qr: QrCode, margin: int, scale: int, fg: string, bg: string, rounded: bool, logo_uri: string) -> string:
    st := if rounded: "rounded" else: "classic"
    return render_qr_svg_styled(qr, margin, scale, fg, bg, st, "", "", logo_uri)

fn is_finder_cell(sz: int, r: int, c: int) -> bool:
    if r < 7 and c < 7: return true
    if r < 7 and c >= sz - 7: return true
    if r >= sz - 7 and c < 7: return true
    return false

fn svg_emit_finder_eye(&sb: StrBuf, fx: int, fy: int, eye_style: string, fill_ref: string):
    if eye_style == "circle":
        cx := float(fx) + 3.5
        cy := float(fy) + 3.5
        strbuf_push(&sb, "    <circle cx=\"" + str(cx) + "\" cy=\"" + str(cy) + "\" r=\"3.0\" fill=\"none\" stroke=\"" + fill_ref + "\" stroke-width=\"1.0\"/>\n")
        strbuf_push(&sb, "    <circle cx=\"" + str(cx) + "\" cy=\"" + str(cy) + "\" r=\"1.5\" fill=\"" + fill_ref + "\"/>\n")
    elif eye_style == "rounded":
        strbuf_push(&sb, "    <rect x=\"" + str(float(fx) + 0.5) + "\" y=\"" + str(float(fy) + 0.5) + "\" width=\"6\" height=\"6\" rx=\"1.5\" fill=\"none\" stroke=\"" + fill_ref + "\" stroke-width=\"1.0\"/>\n")
        strbuf_push(&sb, "    <rect x=\"" + str(fx + 2) + "\" y=\"" + str(fy + 2) + "\" width=\"3\" height=\"3\" rx=\"0.8\" fill=\"" + fill_ref + "\"/>\n")

fn render_qr_svg_styled(qr: QrCode, margin: int, scale: int, fg: string, bg: string, style: string, grad2: string, frame: string, logo_uri: string) -> string:
    return render_qr_svg_styled_ex(qr, margin, scale, fg, bg, style, "square", grad2, frame, logo_uri)

fn render_qr_svg_styled_ex(qr: QrCode, margin: int, scale: int, fg: string, bg: string, style: string, eye_style: string, grad2: string, frame: string, logo_uri: string) -> string:
    total_mods := qr.size + margin * 2
    has_frame := str_len(frame) > 0
    vb_w := total_mods
    vb_h := if has_frame: (total_mods + 5) else: total_mods
    px_w := vb_w * scale
    px_h := vb_h * scale
    use_grad := str_len(grad2) > 0
    fill_ref := if use_grad: "url(#qrgrad)" else: fg
    custom_eye := (eye_style == "rounded" or eye_style == "circle")
    is_classic := ((style == "classic" or style == "") and !custom_eye)

    mut sb := strbuf_new(512)
    strbuf_push(&sb, "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 ")
    strbuf_push(&sb, str(vb_w))
    strbuf_push(&sb, " ")
    strbuf_push(&sb, str(vb_h))
    strbuf_push(&sb, "\" width=\"")
    strbuf_push(&sb, str(px_w))
    strbuf_push(&sb, "\" height=\"")
    strbuf_push(&sb, str(px_h))
    strbuf_push(&sb, "\" shape-rendering=\"")
    if is_classic:
        strbuf_push(&sb, "crispEdges")
    else:
        strbuf_push(&sb, "geometricPrecision")
    strbuf_push(&sb, "\">\n")

    if use_grad:
        strbuf_push(&sb, "  <defs><linearGradient id=\"qrgrad\" x1=\"0%\" y1=\"0%\" x2=\"100%\" y2=\"100%\"><stop offset=\"0%\" stop-color=\"")
        strbuf_push(&sb, fg)
        strbuf_push(&sb, "\"/><stop offset=\"100%\" stop-color=\"")
        strbuf_push(&sb, grad2)
        strbuf_push(&sb, "\"/></linearGradient></defs>\n")

    if has_frame:
        frame_bg := if bg == "none" or bg == "transparent": "#ffffff" else: bg
        strbuf_push(&sb, "  <rect width=\"")
        strbuf_push(&sb, str(vb_w))
        strbuf_push(&sb, "\" height=\"")
        strbuf_push(&sb, str(vb_h))
        strbuf_push(&sb, "\" rx=\"1.5\" fill=\"")
        strbuf_push(&sb, fill_ref)
        strbuf_push(&sb, "\"/>\n")
        strbuf_push(&sb, "  <rect x=\"0.7\" y=\"0.7\" width=\"")
        strbuf_push(&sb, str(float(total_mods) - 1.4))
        strbuf_push(&sb, "\" height=\"")
        strbuf_push(&sb, str(float(total_mods) - 1.4))
        strbuf_push(&sb, "\" rx=\"1.0\" fill=\"")
        strbuf_push(&sb, frame_bg)
        strbuf_push(&sb, "\"/>\n")
    elif bg != "none" and bg != "transparent":
        strbuf_push(&sb, "  <rect width=\"")
        strbuf_push(&sb, str(vb_w))
        strbuf_push(&sb, "\" height=\"")
        strbuf_push(&sb, str(vb_h))
        strbuf_push(&sb, "\" fill=\"")
        strbuf_push(&sb, bg)
        strbuf_push(&sb, "\"/>\n")

    if !is_classic:
        strbuf_push(&sb, "  <g fill=\"")
        strbuf_push(&sb, fill_ref)
        strbuf_push(&sb, "\">\n")
        if custom_eye:
            svg_emit_finder_eye(&sb, margin, margin, eye_style, fill_ref)
            svg_emit_finder_eye(&sb, margin + qr.size - 7, margin, eye_style, fill_ref)
            svg_emit_finder_eye(&sb, margin, margin + qr.size - 7, eye_style, fill_ref)
        mut r := 0
        while r < qr.size:
            mut c := 0
            while c < qr.size:
                if qr.modules[r * qr.size + c] == 1:
                    if custom_eye and is_finder_cell(qr.size, r, c):
                        c += 1
                        continue
                    mx := c + margin
                    my := r + margin
                    if style == "dots" and !is_finder_cell(qr.size, r, c):
                        strbuf_push(&sb, "    <circle cx=\"")
                        strbuf_push(&sb, str(float(mx) + 0.5))
                        strbuf_push(&sb, "\" cy=\"")
                        strbuf_push(&sb, str(float(my) + 0.5))
                        strbuf_push(&sb, "\" r=\"0.43\"/>\n")
                    elif style == "diamond" and !is_finder_cell(qr.size, r, c):
                        cx := float(mx) + 0.5
                        cy := float(my) + 0.5
                        strbuf_push(&sb, "    <polygon points=\"")
                        strbuf_push(&sb, str(cx) + "," + str(float(my) + 0.05) + " ")
                        strbuf_push(&sb, str(float(mx) + 0.95) + "," + str(cy) + " ")
                        strbuf_push(&sb, str(cx) + "," + str(float(my) + 0.95) + " ")
                        strbuf_push(&sb, str(float(mx) + 0.05) + "," + str(cy) + "\"/>\n")
                    elif style == "rounded":
                        strbuf_push(&sb, "    <rect x=\"")
                        strbuf_push(&sb, str(mx))
                        strbuf_push(&sb, "\" y=\"")
                        strbuf_push(&sb, str(my))
                        strbuf_push(&sb, "\" width=\"0.92\" height=\"0.92\" rx=\"0.28\"/>\n")
                    else:
                        strbuf_push(&sb, "    <rect x=\"")
                        strbuf_push(&sb, str(mx))
                        strbuf_push(&sb, "\" y=\"")
                        strbuf_push(&sb, str(my))
                        strbuf_push(&sb, "\" width=\"1\" height=\"1\"/>\n")
                c += 1
            r += 1
        strbuf_push(&sb, "  </g>\n")
    else:
        // Merge horizontal runs into a single compact SVG <path>
        strbuf_push(&sb, "  <path fill=\"")
        strbuf_push(&sb, fill_ref)
        strbuf_push(&sb, "\" d=\"")
        mut r := 0
        while r < qr.size:
            mut c := 0
            while c < qr.size:
                if qr.modules[r * qr.size + c] == 1:
                    start_c := c
                    while c < qr.size and qr.modules[r * qr.size + c] == 1:
                        c += 1
                    run_w := c - start_c
                    strbuf_push(&sb, "M")
                    strbuf_push(&sb, str(start_c + margin))
                    strbuf_push(&sb, " ")
                    strbuf_push(&sb, str(r + margin))
                    strbuf_push(&sb, "h")
                    strbuf_push(&sb, str(run_w))
                    strbuf_push(&sb, "v1h-")
                    strbuf_push(&sb, str(run_w))
                    strbuf_push(&sb, "z")
                else:
                    c += 1
            r += 1
        strbuf_push(&sb, "\"/>\n")

    if has_frame:
        frame_txt_col := if bg == "none" or bg == "transparent": "#ffffff" else: bg
        strbuf_push(&sb, "  <text x=\"")
        strbuf_push(&sb, str(float(vb_w) / 2.0))
        strbuf_push(&sb, "\" y=\"")
        strbuf_push(&sb, str(float(total_mods) + 2.8))
        strbuf_push(&sb, "\" text-anchor=\"middle\" font-family=\"sans-serif\" font-weight=\"bold\" font-size=\"2.4\" fill=\"")
        strbuf_push(&sb, frame_txt_col)
        strbuf_push(&sb, "\">")
        strbuf_push(&sb, xml_escape(frame))
        strbuf_push(&sb, "</text>\n")

    if str_len(logo_uri) > 0:
        badge_w := float(qr.size) * 0.22
        logo_w := float(qr.size) * 0.18
        total_f := float(total_mods)
        bx := (total_f - badge_w) / 2.0
        lx := (total_f - logo_w) / 2.0
        badge_bg := if bg == "none" or bg == "transparent": "#ffffff" else: bg
        strbuf_push(&sb, "  <rect x=\"")
        strbuf_push(&sb, str(bx))
        strbuf_push(&sb, "\" y=\"")
        strbuf_push(&sb, str(bx))
        strbuf_push(&sb, "\" width=\"")
        strbuf_push(&sb, str(badge_w))
        strbuf_push(&sb, "\" height=\"")
        strbuf_push(&sb, str(badge_w))
        strbuf_push(&sb, "\" rx=\"0.6\" fill=\"")
        strbuf_push(&sb, badge_bg)
        strbuf_push(&sb, "\"/>\n")
        strbuf_push(&sb, "  <image href=\"")
        strbuf_push(&sb, logo_uri)
        strbuf_push(&sb, "\" x=\"")
        strbuf_push(&sb, str(lx))
        strbuf_push(&sb, "\" y=\"")
        strbuf_push(&sb, str(lx))
        strbuf_push(&sb, "\" width=\"")
        strbuf_push(&sb, str(logo_w))
        strbuf_push(&sb, "\" height=\"")
        strbuf_push(&sb, str(logo_w))
        strbuf_push(&sb, "\" preserveAspectRatio=\"xMidYMid meet\"/>\n")

    strbuf_push(&sb, "</svg>\n")
    return strbuf_finish(&sb)

fn render_barcode_svg(bc: Barcode1D, margin: int, scale: int, bar_h: int, fg: string, bg: string, show_label: bool) -> string:
    total_w := (bc.width + margin * 2) * scale
    label_h := if show_label: 24 else: 0
    total_h := bar_h + margin * scale * 2 + label_h
    mut sb := strbuf_new(256)
    strbuf_push(&sb, "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 ")
    strbuf_push(&sb, str(total_w))
    strbuf_push(&sb, " ")
    strbuf_push(&sb, str(total_h))
    strbuf_push(&sb, "\" width=\"")
    strbuf_push(&sb, str(total_w))
    strbuf_push(&sb, "\" height=\"")
    strbuf_push(&sb, str(total_h))
    strbuf_push(&sb, "\" shape-rendering=\"crispEdges\">\n")

    if bg != "none" and bg != "transparent":
        strbuf_push(&sb, "  <rect width=\"")
        strbuf_push(&sb, str(total_w))
        strbuf_push(&sb, "\" height=\"")
        strbuf_push(&sb, str(total_h))
        strbuf_push(&sb, "\" fill=\"")
        strbuf_push(&sb, bg)
        strbuf_push(&sb, "\"/>\n")

    strbuf_push(&sb, "  <path fill=\"")
    strbuf_push(&sb, fg)
    strbuf_push(&sb, "\" d=\"")
    top_y := margin * scale
    mut c := 0
    while c < bc.width:
        if bc.bars[c] == 1:
            start_c := c
            while c < bc.width and bc.bars[c] == 1:
                c += 1
            x_px := (start_c + margin) * scale
            w_px := (c - start_c) * scale
            strbuf_push(&sb, "M")
            strbuf_push(&sb, str(x_px))
            strbuf_push(&sb, " ")
            strbuf_push(&sb, str(top_y))
            strbuf_push(&sb, "h")
            strbuf_push(&sb, str(w_px))
            strbuf_push(&sb, "v")
            strbuf_push(&sb, str(bar_h))
            strbuf_push(&sb, "h-")
            strbuf_push(&sb, str(w_px))
            strbuf_push(&sb, "z")
        else:
            c += 1
    strbuf_push(&sb, "\"/>\n")

    if show_label:
        cx := total_w / 2
        ty := top_y + bar_h + 18
        strbuf_push(&sb, "  <text x=\"")
        strbuf_push(&sb, str(cx))
        strbuf_push(&sb, "\" y=\"")
        strbuf_push(&sb, str(ty))
        strbuf_push(&sb, "\" text-anchor=\"middle\" font-family=\"monospace\" font-size=\"15\" fill=\"")
        strbuf_push(&sb, fg)
        strbuf_push(&sb, "\">")
        strbuf_push(&sb, xml_escape(bc.label))
        strbuf_push(&sb, "</text>\n")

    strbuf_push(&sb, "</svg>\n")
    return strbuf_finish(&sb)
