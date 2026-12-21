// Pure-Cluster Vector PDF 1.4 Renderer for single QR/Barcodes and Multi-Page Printable Sticker Sheets.

import std.strbuf
import std.strings
import src.binbuf
import src.qr_encode
import src.barcode

model SheetItem:
    is_qr: bool
    size: int
    modules: vector[int]
    label: string

fn pdf_escape_str(s: string) -> string:
    mut out := ""
    n := str_len(s)
    mut i := 0
    while i < n:
        c := str_byte(s, i)
        if c == 40 or c == 41 or c == 92:
            out = out + "\\" + substring(s, i, 1)
        elif c >= 32 and c <= 126:
            out = out + substring(s, i, 1)
        else:
            out = out + "?"
        i += 1
    return out

fn pdf_rgb_f(c: int) -> string:
    // Format 0..255 as 0.xxx
    v := (c * 1000) / 255
    if v >= 1000:
        return "1.0"
    if v <= 0:
        return "0.0"
    whole := v / 1000
    frac := v % 1000
    mut fs := str(frac)
    while str_len(fs) < 3:
        fs = "0" + fs
    return str(whole) + "." + fs

fn pdf_pt(v100: int) -> string:
    // Format hundredths of a point (e.g. 1234 -> "12.34")
    neg := v100 < 0
    av := if neg: -v100 else: v100
    w := av / 100
    f := av % 100
    fs := if f < 10: ("0" + str(f)) else: str(f)
    return (if neg: "-" else: "") + str(w) + "." + fs

fn pdf_draw_qr_vector(&sb: StrBuf, size: int, mods: vector[int], x0_pt: int, y_top_pt: int, box_pt: int, margin: int, fg: RgbColor, bg: RgbColor):
    // Coordinates in 100ths of a pt; PDF y grows upward, y_top_pt is top edge of box
    total := size + margin * 2
    mod_100 := (box_pt * 100) / total
    actual_100 := mod_100 * total
    ox_100 := x0_pt * 100 + ((box_pt * 100 - actual_100) / 2)
    oy_top_100 := y_top_pt * 100

    // Background rect
    strbuf_push(&sb, pdf_rgb_f(bg.r) + " " + pdf_rgb_f(bg.g) + " " + pdf_rgb_f(bg.b) + " rg\n")
    strbuf_push(&sb, pdf_pt(ox_100) + " " + pdf_pt(oy_top_100 - actual_100) + " " + pdf_pt(actual_100) + " " + pdf_pt(actual_100) + " re f\n")

    // Foreground modules (merge horizontal runs!)
    strbuf_push(&sb, pdf_rgb_f(fg.r) + " " + pdf_rgb_f(fg.g) + " " + pdf_rgb_f(fg.b) + " rg\n")
    mut r := 0
    while r < size:
        mut c := 0
        while c < size:
            if mods[r * size + c] == 1:
                sc := c
                while c < size and mods[r * size + c] == 1:
                    c += 1
                rx := ox_100 + (sc + margin) * mod_100
                rw := (c - sc) * mod_100
                ry := oy_top_100 - (r + margin + 1) * mod_100
                strbuf_push(&sb, pdf_pt(rx) + " " + pdf_pt(ry) + " " + pdf_pt(rw) + " " + pdf_pt(mod_100) + " re f\n")
            else:
                c += 1
        r += 1

fn pdf_draw_barcode_vector(&sb: StrBuf, width: int, bars: vector[int], x0_pt: int, y_top_pt: int, box_w_pt: int, bar_h_pt: int, margin: int, fg: RgbColor, bg: RgbColor):
    total := width + margin * 2
    mod_100 := (box_w_pt * 100) / total
    actual_w_100 := mod_100 * total
    ox_100 := x0_pt * 100 + ((box_w_pt * 100 - actual_w_100) / 2)
    bar_h_100 := bar_h_pt * 100
    oy_bot_100 := y_top_pt * 100 - bar_h_100

    strbuf_push(&sb, pdf_rgb_f(bg.r) + " " + pdf_rgb_f(bg.g) + " " + pdf_rgb_f(bg.b) + " rg\n")
    strbuf_push(&sb, pdf_pt(ox_100) + " " + pdf_pt(oy_bot_100) + " " + pdf_pt(actual_w_100) + " " + pdf_pt(bar_h_100) + " re f\n")

    strbuf_push(&sb, pdf_rgb_f(fg.r) + " " + pdf_rgb_f(fg.g) + " " + pdf_rgb_f(fg.b) + " rg\n")
    mut c := 0
    while c < width:
        if bars[c] == 1:
            sc := c
            while c < width and bars[c] == 1:
                c += 1
            rx := ox_100 + (sc + margin) * mod_100
            rw := (c - sc) * mod_100
            strbuf_push(&sb, pdf_pt(rx) + " " + pdf_pt(oy_bot_100) + " " + pdf_pt(rw) + " " + pdf_pt(bar_h_100) + " re f\n")
        else:
            c += 1

fn pdf_draw_centered_text(&sb: StrBuf, text: string, cx_pt: int, y_pt: int, font_sz: int, fg: RgbColor):
    if str_len(text) == 0:
        return
    // Approximate Helvetica width ~ 0.52 * font_sz per char
    approx_w := (str_len(text) * font_sz * 52) / 100
    tx := cx_pt - (approx_w / 2)
    strbuf_push(&sb, pdf_rgb_f(fg.r) + " " + pdf_rgb_f(fg.g) + " " + pdf_rgb_f(fg.b) + " rg\n")
    strbuf_push(&sb, "BT /F1 " + str(font_sz) + " Tf " + str(tx) + " " + str(y_pt) + " Td (" + pdf_escape_str(text) + ") Tj ET\n")

fn assemble_pdf_pages(streams: vector[string], page_w: int, page_h: int) -> BinBuf:
    npages := len(streams)
    // Objects: 1=Catalog, 2=Pages, 3=Helvetica Font, then per page i: (4 + 2*i)=Page, (5 + 2*i)=Contents
    mut offsets := vector[int]()
    mut out := bin_new(4096)
    bin_push_str(&out, "%PDF-1.4\n%\xE2\xE3\xCF\xD3\n")

    // Obj 1: Catalog
    offsets.push(out.len)
    bin_push_str(&out, "1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n")

    // Obj 2: Pages
    offsets.push(out.len)
    mut kids := ""
    mut pi := 0
    while pi < npages:
        if pi > 0:
            kids = kids + " "
        kids = kids + str(4 + pi * 2) + " 0 R"
        pi += 1
    bin_push_str(&out, "2 0 obj\n<< /Type /Pages /Kids [ " + kids + " ] /Count " + str(npages) + " >>\nendobj\n")

    // Obj 3: Font
    offsets.push(out.len)
    bin_push_str(&out, "3 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>\nendobj\n")

    // Pages + Contents
    pi = 0
    while pi < npages:
        page_obj := 4 + pi * 2
        cont_obj := 5 + pi * 2
        offsets.push(out.len)
        bin_push_str(&out, str(page_obj) + " 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 " + str(page_w) + " " + str(page_h) + "] /Resources << /Font << /F1 3 0 R >> >> /Contents " + str(cont_obj) + " 0 R >>\nendobj\n")

        s := streams[pi]
        offsets.push(out.len)
        bin_push_str(&out, str(cont_obj) + " 0 obj\n<< /Length " + str(str_len(s)) + " >>\nstream\n")
        bin_push_str(&out, s)
        bin_push_str(&out, "endstream\nendobj\n")
        pi += 1

    xref_off := out.len
    total_objs := 1 + len(offsets)
    bin_push_str(&out, "xref\n0 " + str(total_objs) + "\n")
    bin_push_str(&out, "0000000000 65535 f \n")
    mut oi := 0
    while oi < len(offsets):
        mut os := str(offsets[oi])
        while str_len(os) < 10:
            os = "0" + os
        bin_push_str(&out, os + " 00000 n \n")
        oi += 1
    bin_push_str(&out, "trailer\n<< /Size " + str(total_objs) + " /Root 1 0 R >>\nstartxref\n" + str(xref_off) + "\n%%EOF\n")
    return out

fn render_qr_pdf(qr: QrCode, margin: int, fg: RgbColor, bg: RgbColor, frame: string) -> BinBuf:
    has_frame := str_len(frame) > 0
    pw := 288
    ph := if has_frame: 324 else: 288
    mut sb := strbuf_new(2048)
    if has_frame:
        strbuf_push(&sb, pdf_rgb_f(fg.r) + " " + pdf_rgb_f(fg.g) + " " + pdf_rgb_f(fg.b) + " rg\n")
        strbuf_push(&sb, "12 12 264 300 re f\n")
        strbuf_push(&sb, pdf_rgb_f(bg.r) + " " + pdf_rgb_f(bg.g) + " " + pdf_rgb_f(bg.b) + " rg\n")
        strbuf_push(&sb, "18 46 252 260 re f\n")
        pdf_draw_qr_vector(&sb, qr.size, qr.modules, 24, 300, 240, margin, fg, bg)
        pdf_draw_centered_text(&sb, frame, 144, 24, 14, bg)
    else:
        pdf_draw_qr_vector(&sb, qr.size, qr.modules, 14, 274, 260, margin, fg, bg)

    mut streams := vector[string]()
    streams.push(strbuf_finish(&sb))
    strbuf_free(&sb)
    return assemble_pdf_pages(streams, pw, ph)

fn render_barcode_pdf(bc: Barcode1D, margin: int, fg: RgbColor, bg: RgbColor, show_label: bool) -> BinBuf:
    pw := 320
    ph := if show_label: 140 else: 116
    mut sb := strbuf_new(1024)
    pdf_draw_barcode_vector(&sb, bc.width, bc.bars, 16, ph - 16, 288, 84, margin, fg, bg)
    if show_label:
        pdf_draw_centered_text(&sb, bc.label, 160, 14, 11, fg)
    mut streams := vector[string]()
    streams.push(strbuf_finish(&sb))
    strbuf_free(&sb)
    return assemble_pdf_pages(streams, pw, ph)

fn render_sheet_pdf(items: vector[SheetItem], page_size: string, cols: int, rows: int, margin: int, fg: RgbColor, bg: RgbColor) -> BinBuf:
    // A4 = 595 x 842 pt, Letter = 612 x 792 pt
    is_letter := (page_size == "letter")
    pw := if is_letter: 612 else: 595
    ph := if is_letter: 792 else: 842
    pad := 28
    c_cnt := if cols > 0: cols else: 3
    r_cnt := if rows > 0: rows else: 5
    cell_w := (pw - pad * 2) / c_cnt
    cell_h := (ph - pad * 2) / r_cnt
    per_page := c_cnt * r_cnt
    total_items := len(items)

    mut streams := vector[string]()
    mut idx := 0
    while idx < total_items or (idx == 0 and total_items == 0):
        mut sb := strbuf_new(8192)
        mut slot := 0
        while slot < per_page and idx < total_items:
            col := slot % c_cnt
            row := slot / c_cnt
            cx0 := pad + col * cell_w
            cy_top := ph - pad - row * cell_h

            // Subtle cell cut guide
            strbuf_push(&sb, "0.85 0.85 0.85 RG 0.5 w\n")
            strbuf_push(&sb, str(cx0 + 2) + " " + str(cy_top - cell_h + 2) + " " + str(cell_w - 4) + " " + str(cell_h - 4) + " re S\n")

            it := items[idx]
            has_lbl := str_len(it.label) > 0
            lbl_reserve := if has_lbl: 18 else: 6
            avail_w := cell_w - 16
            avail_h := cell_h - 12 - lbl_reserve

            if it.is_qr:
                qbox := if avail_w < avail_h: avail_w else: avail_h
                qx := cx0 + (cell_w - qbox) / 2
                qy_top := cy_top - 6 - ((avail_h - qbox) / 2)
                pdf_draw_qr_vector(&sb, it.size, it.modules, qx, qy_top, qbox, margin, fg, bg)
            else:
                bh := if avail_h > 64: 64 else: avail_h
                by_top := cy_top - 6 - ((avail_h - bh) / 2)
                pdf_draw_barcode_vector(&sb, it.size, it.modules, cx0 + 8, by_top, avail_w, bh, 4, fg, bg)

            if has_lbl:
                mut lbl := it.label
                if str_len(lbl) > 26:
                    lbl = substring(lbl, 0, 23) + "..."
                pdf_draw_centered_text(&sb, lbl, cx0 + cell_w / 2, cy_top - cell_h + 8, 8, fg)

            slot += 1
            idx += 1

        streams.push(strbuf_finish(&sb))
        strbuf_free(&sb)
        if total_items == 0:
            break

    return assemble_pdf_pages(streams, pw, ph)
