// Pure-Cluster Lossless WebP (VP8L) Encoder:
// - 2-color QR/Barcodes: Color-Indexing (8 pixels/byte) + LZ77 (row-repeat & RLE)
// - Full-color RGB (with --logo): 24-bit Lossless VP8L

import src.binbuf
import src.render_png

model Vp8lBitWriter:
    buf: BinBuf
    bitbuf: int
    bitcnt: int

fn vw_new(cap: int) -> Vp8lBitWriter:
    return Vp8lBitWriter(buf: bin_new(cap), bitbuf: 0, bitcnt: 0)

fn vw_put(&w: Vp8lBitWriter, val: int, nbits: int):
    if nbits <= 0:
        return
    w.bitbuf = w.bitbuf | ((val & ((1 << nbits) - 1)) << w.bitcnt)
    w.bitcnt += nbits
    while w.bitcnt >= 8:
        bin_push(&w.buf, w.bitbuf & 255)
        w.bitbuf = w.bitbuf >> 8
        w.bitcnt -= 8

fn vw_flush(&w: Vp8lBitWriter):
    if w.bitcnt > 0:
        bin_push(&w.buf, w.bitbuf & 255)
        w.bitbuf = 0
        w.bitcnt = 0

fn vw_rev_bits(code: int, nbits: int) -> int:
    mut r := 0
    mut c := code
    mut i := 0
    while i < nbits:
        r = (r << 1) | (c & 1)
        c = c >> 1
        i += 1
    return r

fn vw_write_simple_huff(&w: Vp8lBitWriter, s0: int, s1: int):
    vw_put(&w, 1, 1)
    if s0 == s1:
        vw_put(&w, 0, 1)
        vw_put(&w, 1, 1)
        vw_put(&w, s0 & 255, 8)
    else:
        vw_put(&w, 1, 1)
        vw_put(&w, 1, 1)
        vw_put(&w, s0 & 255, 8)
        vw_put(&w, s1 & 255, 8)

// Write a complete 256-active-symbol Huffman code (0..255 have length 8, 256..nsym-1 have length 0).
fn vw_write_flat_huff(&w: Vp8lBitWriter, nsym: int):
    vw_put(&w, 0, 1) // is_simple = 0
    // kCodeLengthCodeOrder = [17, 18, 0, 1, 2, 3, 4, 5, 16, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
    // Index 2 is code_length 0, Index 11 is code_length 8. Send 12 code-length lengths (12 - 4 = 8).
    vw_put(&w, 8, 4)
    mut i := 0
    while i < 12:
        if i == 2 or i == 11:
            vw_put(&w, 1, 3) // sym 0 -> bit 0, sym 8 -> bit 1
        else:
            vw_put(&w, 0, 3)
        i += 1
    vw_put(&w, 0, 1) // use_max_symbol = 0
    i = 0
    while i < nsym:
        if i < 256:
            vw_put(&w, 1, 1) // len 8
        else:
            vw_put(&w, 0, 1) // len 0
        i += 1

// Write a complete 280-symbol Green Huffman code:
// Symbols 0..231 have length 8 (codes 0..231), symbols 232..279 have length 9 (codes 464..511).
// Check Kraft sum: 232 * 2^-8 + 48 * 2^-9 = (464 + 48) / 512 = 1.0 (exact!)
fn vw_write_green280_huff(&w: Vp8lBitWriter):
    vw_put(&w, 0, 1) // is_simple = 0
    // Index 11 is len 8, Index 12 is len 9. Send 13 code-length lengths (13 - 4 = 9).
    vw_put(&w, 9, 4)
    mut i := 0
    while i < 13:
        if i == 11 or i == 12:
            vw_put(&w, 1, 3) // 8 -> 0 (1 bit), 9 -> 1 (1 bit)
        else:
            vw_put(&w, 0, 3)
        i += 1
    vw_put(&w, 0, 1) // use_max_symbol = 0
    i = 0
    while i < 280:
        if i < 232:
            vw_put(&w, 0, 1) // len 8
        else:
            vw_put(&w, 1, 1) // len 9
        i += 1

fn vw_put_green280(&w: Vp8lBitWriter, sym: int):
    if sym < 232:
        vw_put(&w, vw_rev_bits(sym, 8), 8)
    else:
        code := 464 + (sym - 232)
        vw_put(&w, vw_rev_bits(code, 9), 9)

fn vw_emit_length(&w: Vp8lBitWriter, length: int):
    // VP8L length prefix coding (for 1..4096)
    if length <= 4:
        vw_put_green280(&w, 256 + (length - 1))
        return
    mut v := length - 1
    mut nbits := 0
    mut t := v
    while t > 3:
        t = t >> 1
        nbits += 1
    // Top 2 bits of v: t is 2 or 3
    // sym = 2 + (nbits - 1) * 2 + (t - 2) ... wait:
    // length=5 -> v=4 -> binary 100 -> nbits=1, t=2 -> sym=4 (code 260), extra=0 (1 bit)
    // length=6 -> v=5 -> binary 101 -> nbits=1, t=2 -> sym=4 (code 260), extra=1 (1 bit)
    // length=7 -> v=6 -> binary 110 -> nbits=1, t=3 -> sym=5 (code 261), extra=0 (1 bit)
    // length=8 -> v=7 -> binary 111 -> nbits=1, t=3 -> sym=5 (code 261), extra=1 (1 bit)
    sym := 2 + nbits * 2 + (t - 2)
    extra := v & ((1 << nbits) - 1)
    vw_put_green280(&w, 256 + sym)
    vw_put(&w, extra, nbits)

fn wrap_webp_vp8l(w: Vp8lBitWriter) -> BinBuf:
    vp8l_len := w.buf.len
    pad := vp8l_len % 2
    riff_payload := 4 + 8 + vp8l_len + pad
    mut out := bin_new(8 + riff_payload)
    bin_push_str(&out, "RIFF")
    bin_push_u32le(&out, riff_payload)
    bin_push_str(&out, "WEBP")
    bin_push_str(&out, "VP8L")
    bin_push_u32le(&out, vp8l_len)
    if vp8l_len > 0:
        bin_ensure(&out, vp8l_len)
        memcpy(ptr_add(out.data, out.len), w.buf.data, vp8l_len)
        out.len += vp8l_len
    if pad == 1:
        bin_push(&out, 0)
    return out

fn encode_webp_grid(img: GridImg, fg: RgbColor, bg: RgbColor) -> BinBuf:
    packed_w := (img.w + 7) / 8
    total_packed := packed_w * img.h
    mut packed := vector[int]()
    mut y := 0
    while y < img.h:
        row_off := y * img.w
        mut bx := 0
        while bx < packed_w:
            mut byte_v := 0
            mut bit := 0
            while bit < 8:
                x := bx * 8 + bit
                if x < img.w and img.px[row_off + x] == 1:
                    byte_v = byte_v | (1 << bit)
                bit += 1
            packed.push(byte_v)
            bx += 1
        y += 1

    mut w := vw_new((total_packed / 2) + 256)
    vw_put(&w, 47, 8)
    vw_put(&w, img.w - 1, 14)
    vw_put(&w, img.h - 1, 14)
    vw_put(&w, 0, 1)
    vw_put(&w, 0, 3)

    // Color Indexing Transform (type=3, 2 colors -> 8 pixels/byte)
    vw_put(&w, 1, 1)
    vw_put(&w, 3, 2)
    vw_put(&w, 1, 8) // color_table_size - 1 = 1 (2 colors)

    // Sub-image: 2x1 palette [bg, (fg - bg) & 255] (VP8L palette entries are delta-encoded)
    p1_g := (fg.g - bg.g) & 255
    p1_r := (fg.r - bg.r) & 255
    p1_b := (fg.b - bg.b) & 255
    vw_put(&w, 0, 1) // no color cache
    vw_write_simple_huff(&w, bg.g, p1_g)
    vw_write_simple_huff(&w, bg.r, p1_r)
    vw_write_simple_huff(&w, bg.b, p1_b)
    vw_write_simple_huff(&w, 255, 0) // alpha: 255, delta 0 -> 255
    vw_write_simple_huff(&w, 0, 0)

    g_inv := (bg.g > p1_g)
    r_inv := (bg.r > p1_r)
    b_inv := (bg.b > p1_b)
    mut pi := 0
    while pi < 2:
        if bg.g != p1_g:
            vw_put(&w, if g_inv: (1 - pi) else: pi, 1)
        if bg.r != p1_r:
            vw_put(&w, if r_inv: (1 - pi) else: pi, 1)
        if bg.b != p1_b:
            vw_put(&w, if b_inv: (1 - pi) else: pi, 1)
        vw_put(&w, if pi == 0: 1 else: 0, 1) // alpha: 255 (1) then 0 (0)
        pi += 1

    // No more transforms
    vw_put(&w, 0, 1)
    // No color cache, no meta prefix
    vw_put(&w, 0, 1)
    vw_put(&w, 0, 1)

    // Prefix trees: Green(280), Red(0), Blue(0), Alpha(255), Dist(0, 1)
    vw_write_green280_huff(&w)
    vw_write_simple_huff(&w, 0, 0)
    vw_write_simple_huff(&w, 0, 0)
    vw_write_simple_huff(&w, 255, 255)
    vw_write_simple_huff(&w, 0, 1)

    // LZ77 over packed bytes: 2D dist sym 0 = (0,1) row above; dist sym 1 = (1,0) 1 byte left
    mut i := 0
    while i < total_packed:
        mut best_len := 0
        mut best_dsym := 0
        max_l := if (total_packed - i) < 4096: (total_packed - i) else: 4096
        if i >= packed_w:
            mut ml := 0
            while ml < max_l and packed[i + ml] == packed[i - packed_w + ml]:
                ml += 1
            if ml >= 2:
                best_len = ml
                best_dsym = 0
        if i >= 1 and best_len < 4096:
            mut rl := 0
            prev_v := packed[i - 1]
            while rl < max_l and packed[i + rl] == prev_v:
                rl += 1
            if rl >= 2 and rl > best_len:
                best_len = rl
                best_dsym = 1

        if best_len >= 2:
            vw_emit_length(&w, best_len)
            vw_put(&w, best_dsym, 1)
            i += best_len
        else:
            vw_put_green280(&w, packed[i])
            i += 1

    vw_flush(&w)
    out := wrap_webp_vp8l(w)
    bin_free(&w.buf)
    return out

fn encode_webp_rgb(img: RgbImg) -> BinBuf:
    total_px := img.w * img.h
    mut w := vw_new(total_px * 3 + 512)
    vw_put(&w, 47, 8)
    vw_put(&w, img.w - 1, 14)
    vw_put(&w, img.h - 1, 14)
    vw_put(&w, 0, 1)
    vw_put(&w, 0, 3)
    vw_put(&w, 0, 1) // no transforms
    vw_put(&w, 0, 1) // no color cache
    vw_put(&w, 0, 1) // no meta prefix

    vw_write_flat_huff(&w, 280) // G
    vw_write_flat_huff(&w, 256) // R
    vw_write_flat_huff(&w, 256) // B
    vw_write_simple_huff(&w, 255, 255) // A
    vw_write_simple_huff(&w, 0, 0) // Dist

    mut i := 0
    while i < total_px:
        off := i * 3
        vw_put(&w, vw_rev_bits(img.rgb[off + 1], 8), 8)
        vw_put(&w, vw_rev_bits(img.rgb[off], 8), 8)
        vw_put(&w, vw_rev_bits(img.rgb[off + 2], 8), 8)
        i += 1

    vw_flush(&w)
    out := wrap_webp_vp8l(w)
    bin_free(&w.buf)
    return out
