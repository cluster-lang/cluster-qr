// Terminal UTF-8 Half-Block & ASCII Renderer for QR Codes and 1D Barcodes.

import std.strbuf
import src.qr_encode
import src.barcode

fn render_qr_terminal(qr: QrCode, margin: int, invert: bool) -> string:
    mut sb := strbuf_new(256)
    // Half-block characters: top=1,bot=1 -> █, top=1,bot=0 -> ▀, top=0,bot=1 -> ▄, top=0,bot=0 -> ' '
    // Note: on dark terminals, light background needs inverted blocks (light=█, dark=' ') unless invert=true
    total := qr.size + margin * 2
    mut r := 0
    while r < total:
        mut c := 0
        while c < total:
            mut top := 0
            mut bot := 0
            qr_r0 := r - margin
            qr_r1 := r + 1 - margin
            qr_c := c - margin
            if qr_r0 >= 0 and qr_r0 < qr.size and qr_c >= 0 and qr_c < qr.size:
                top = qr.modules[qr_r0 * qr.size + qr_c]
            if qr_r1 >= 0 and qr_r1 < qr.size and qr_c >= 0 and qr_c < qr.size:
                bot = qr.modules[qr_r1 * qr.size + qr_c]
            if !invert:
                top = 1 - top
                bot = 1 - bot
            if top == 1 and bot == 1:
                strbuf_push(&sb, "█")
            elif top == 1 and bot == 0:
                strbuf_push(&sb, "▀")
            elif top == 0 and bot == 1:
                strbuf_push(&sb, "▄")
            else:
                strbuf_push(&sb, " ")
            c += 1
        strbuf_push(&sb, "\n")
        r += 2
    return strbuf_finish(&sb)

fn render_barcode_terminal(bc: Barcode1D, margin: int) -> string:
    mut sb := strbuf_new(256)
    mut row := 0
    while row < 4:
        mut i := 0
        while i < margin:
            strbuf_push(&sb, "█")
            i += 1
        i = 0
        while i < bc.width:
            if bc.bars[i] == 1:
                strbuf_push(&sb, " ")
            else:
                strbuf_push(&sb, "█")
            i += 1
        i = 0
        while i < margin:
            strbuf_push(&sb, "█")
            i += 1
        strbuf_push(&sb, "\n")
        row += 1
    strbuf_push(&sb, "  " + bc.label + "\n")
    return strbuf_finish(&sb)
