// Pure-Cluster PNG Encoder: 1-bit PLTE & 24-bit RGB with Fixed-Huffman DEFLATE + CRC32 + Adler32.

import src.binbuf
import src.qr_encode
import src.barcode

model GridImg:
    w: int
    h: int
    px: vector[int]

model RgbImg:
    w: int
    h: int
    rgb: vector[int]

fn rasterize_qr(qr: QrCode, margin: int, scale: int) -> GridImg:
    total := qr.size + margin * 2
    w := total * scale
    h := total * scale
    mut px := vector[int]()
    mut i := 0
    total_px := w * h
    while i < total_px:
        px.push(0)
        i += 1
    mut r := 0
    while r < qr.size:
        mut c := 0
        while c < qr.size:
            if qr.modules[r * qr.size + c] == 1:
                y0 := (r + margin) * scale
                x0 := (c + margin) * scale
                mut dy := 0
                while dy < scale:
                    row_off := (y0 + dy) * w + x0
                    mut dx := 0
                    while dx < scale:
                        px[row_off + dx] = 1
                        dx += 1
                    dy += 1
            c += 1
        r += 1
    return GridImg(w: w, h: h, px: px)

fn rasterize_barcode(bc: Barcode1D, margin: int, scale: int, bar_h: int) -> GridImg:
    w := (bc.width + margin * 2) * scale
    pad_y := margin * scale
    h := bar_h + pad_y * 2
    mut px := vector[int]()
    mut i := 0
    total_px := w * h
    while i < total_px:
        px.push(0)
        i += 1
    mut c := 0
    while c < bc.width:
        if bc.bars[c] == 1:
            x0 := (c + margin) * scale
            mut dy := 0
            while dy < bar_h:
                row_off := (pad_y + dy) * w + x0
                mut dx := 0
                while dx < scale:
                    px[row_off + dx] = 1
                    dx += 1
                dy += 1
        c += 1
    return GridImg(w: w, h: h, px: px)

fn grid_to_rgb(g: GridImg, fg: RgbColor, bg: RgbColor) -> RgbImg:
    n := g.w * g.h
    mut rgb := vector[int]()
    mut i := 0
    while i < n:
        if g.px[i] == 1:
            rgb.push(fg.r)
            rgb.push(fg.g)
            rgb.push(fg.b)
        else:
            rgb.push(bg.r)
            rgb.push(bg.g)
            rgb.push(bg.b)
        i += 1
    return RgbImg(w: g.w, h: g.h, rgb: rgb)

fn rasterize_qr_styled_rgb(qr: QrCode, margin: int, scale: int, fg: RgbColor, fg2: RgbColor, has_grad: bool, bg: RgbColor, style: string) -> RgbImg:
    total := qr.size + margin * 2
    w := total * scale
    h := total * scale
    mut rgb := vector[int]()
    mut i := 0
    total_px := w * h
    while i < total_px:
        rgb.push(bg.r)
        rgb.push(bg.g)
        rgb.push(bg.b)
        i += 1
    is_dots := (style == "dots")
    is_diamond := (style == "diamond")
    denom := if (w + h - 2) > 0: (w + h - 2) else: 1
    r2_limit := (scale * scale * 21) / 100 // radius ~ 0.45 * scale
    mut r := 0
    while r < qr.size:
        mut c := 0
        while c < qr.size:
            if qr.modules[r * qr.size + c] == 1:
                is_finder := (r < 7 and c < 7) or (r < 7 and c >= qr.size - 7) or (r >= qr.size - 7 and c < 7)
                y0 := (r + margin) * scale
                x0 := (c + margin) * scale
                mut dy := 0
                while dy < scale:
                    mut dx := 0
                    while dx < scale:
                        mut draw := true
                        if !is_finder and scale >= 4:
                            cy := dy * 2 + 1 - scale
                            cx := dx * 2 + 1 - scale
                            if is_dots:
                                // cx, cy are in [-scale, scale], so 4*r2_limit
                                if (cx * cx + cy * cy) > (scale * scale * 84) / 100:
                                    draw = false
                            elif is_diamond:
                                acx := if cx < 0: -cx else: cx
                                acy := if cy < 0: -cy else: cy
                                if (acx + acy) > (scale * 92) / 100:
                                    draw = false
                        if draw:
                            px := x0 + dx
                            py := y0 + dy
                            off := (py * w + px) * 3
                            if has_grad:
                                t := ((px + py) * 256) / denom
                                rgb[off] = fg.r + ((fg2.r - fg.r) * t) / 256
                                rgb[off + 1] = fg.g + ((fg2.g - fg.g) * t) / 256
                                rgb[off + 2] = fg.b + ((fg2.b - fg.b) * t) / 256
                            else:
                                rgb[off] = fg.r
                                rgb[off + 1] = fg.g
                                rgb[off + 2] = fg.b
                        dx += 1
                    dy += 1
            c += 1
        r += 1
    return RgbImg(w: w, h: h, rgb: rgb)

fn crc32_bytes(data: ptr, start: int, length: int) -> int:
    mut crc := 4294967295
    mut i := 0
    while i < length:
        b := ptr_read_u8(ptr_add(data, start + i)) & 255
        crc = crc ^ b
        mut k := 0
        while k < 8:
            if (crc & 1) != 0:
                crc = (crc >> 1) ^ 3988292384
            else:
                crc = crc >> 1
            k += 1
        i += 1
    return (crc ^ 4294967295) & 4294967295

fn adler32_bytes(data: ptr, length: int) -> int:
    mut s1 := 1
    mut s2 := 0
    mut i := 0
    while i < length:
        b := ptr_read_u8(ptr_add(data, i)) & 255
        s1 = (s1 + b) % 65521
        s2 = (s2 + s1) % 65521
        i += 1
    return ((s2 << 16) | s1) & 4294967295

fn png_push_chunk(&out: BinBuf, tag: string, payload: BinBuf):
    bin_push_u32be(&out, payload.len)
    tag_start := out.len
    bin_push_str(&out, tag)
    if payload.len > 0:
        bin_ensure(&out, payload.len)
        memcpy(ptr_add(out.data, out.len), payload.data, payload.len)
        out.len += payload.len
    crc := crc32_bytes(out.data, tag_start, 4 + payload.len)
    bin_push_u32be(&out, crc)

// --- Fixed Huffman DEFLATE compressor (LSB bit-stream + MSB Huffman codes) ---

model DeflateBw:
    buf: BinBuf
    bitbuf: int
    bitcnt: int

fn df_put_lsb(&w: DeflateBw, val: int, nbits: int):
    if nbits <= 0:
        return
    w.bitbuf = w.bitbuf | ((val & ((1 << nbits) - 1)) << w.bitcnt)
    w.bitcnt += nbits
    while w.bitcnt >= 8:
        bin_push(&w.buf, w.bitbuf & 255)
        w.bitbuf = w.bitbuf >> 8
        w.bitcnt -= 8

fn df_put_msb(&w: DeflateBw, code: int, nbits: int):
    mut i := nbits - 1
    while i >= 0:
        df_put_lsb(&w, (code >> i) & 1, 1)
        i -= 1

fn df_emit_lit(&w: DeflateBw, sym: int):
    if sym <= 143:
        df_put_msb(&w, 48 + sym, 8)
    elif sym <= 255:
        df_put_msb(&w, 400 + (sym - 144), 9)
    elif sym == 256:
        df_put_msb(&w, 0, 7)

fn df_emit_len(&w: DeflateBw, length: int):
    // Supports lengths 3..258
    if length == 258:
        df_put_msb(&w, 197, 8)
        return
    base_lens := [
        3, 4, 5, 6, 7, 8, 9, 10,
        11, 13, 15, 17, 19, 23, 27, 31,
        35, 43, 51, 59, 67, 83, 99, 115,
        131, 163, 195, 227
    ]
    ebits := [
        0, 0, 0, 0, 0, 0, 0, 0,
        1, 1, 1, 1, 2, 2, 2, 2,
        3, 3, 3, 3, 4, 4, 4, 4,
        5, 5, 5, 5
    ]
    mut idx := 27
    while idx > 0 and base_lens[idx] > length:
        idx -= 1
    sym := 257 + idx
    if sym <= 279:
        df_put_msb(&w, sym - 256, 7)
    else:
        df_put_msb(&w, 192 + (sym - 280), 8)
    eb := ebits[idx]
    if eb > 0:
        df_put_lsb(&w, length - base_lens[idx], eb)

fn df_emit_dist(&w: DeflateBw, dist: int):
    base_dists := [
        1, 2, 3, 4, 5, 7, 9, 13, 17, 25,
        33, 49, 65, 97, 129, 193, 257, 385, 513, 769,
        1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577
    ]
    ebits := [
        0, 0, 0, 0, 1, 1, 2, 2, 3, 3,
        4, 4, 5, 5, 6, 6, 7, 7, 8, 8,
        9, 9, 10, 10, 11, 11, 12, 12, 13, 13
    ]
    mut idx := 29
    while idx > 0 and base_dists[idx] > dist:
        idx -= 1
    df_put_msb(&w, idx, 5)
    eb := ebits[idx]
    if eb > 0:
        df_put_lsb(&w, dist - base_dists[idx], eb)

fn zlib_compress_fixed(raw: BinBuf, row_stride: int) -> BinBuf:
    mut w := DeflateBw(buf: bin_new((raw.len / 4) + 64), bitbuf: 0, bitcnt: 0)
    // Zlib header CMF=0x78, FLG=0x9C
    bin_push(&w.buf, 120)
    bin_push(&w.buf, 156)
    // BFINAL=1, BTYPE=01 (Fixed Huffman)
    df_put_lsb(&w, 1, 1)
    df_put_lsb(&w, 1, 2)

    n := raw.len
    mut i := 0
    while i < n:
        mut best_len := 0
        mut best_dist := 0
        // Check row repeat (most common in scaled QR/barcodes!)
        if row_stride > 0 and row_stride <= 32768 and i >= row_stride:
            mut ml := 0
            max_l := if (n - i) < 258: (n - i) else: 258
            while ml < max_l and ptr_read_u8(ptr_add(raw.data, i + ml)) == ptr_read_u8(ptr_add(raw.data, i - row_stride + ml)):
                ml += 1
            if ml >= 3:
                best_len = ml
                best_dist = row_stride
        // Also check RLE (dist=1) if better
        if i >= 1 and best_len < 258:
            mut rl := 0
            max_l := if (n - i) < 258: (n - i) else: 258
            prev_b := ptr_read_u8(ptr_add(raw.data, i - 1))
            while rl < max_l and ptr_read_u8(ptr_add(raw.data, i + rl)) == prev_b:
                rl += 1
            if rl >= 3 and rl > best_len:
                best_len = rl
                best_dist = 1

        if best_len >= 3:
            df_emit_len(&w, best_len)
            df_emit_dist(&w, best_dist)
            i += best_len
        else:
            b := ptr_read_u8(ptr_add(raw.data, i)) & 255
            df_emit_lit(&w, b)
            i += 1

    // EOB (256)
    df_emit_lit(&w, 256)
    if w.bitcnt > 0:
        bin_push(&w.buf, w.bitbuf & 255)
        w.bitbuf = 0
        w.bitcnt = 0

    adler := adler32_bytes(raw.data, raw.len)
    bin_push_u32be(&w.buf, adler)
    return w.buf

fn encode_png_grid(img: GridImg, fg: RgbColor, bg: RgbColor) -> BinBuf:
    // 1-bit indexed PLTE: 8 pixels per byte + filter byte (0) per row
    bytes_per_row := (img.w + 7) / 8
    row_stride := 1 + bytes_per_row
    raw_len := row_stride * img.h
    mut raw := bin_new(raw_len)
    mut y := 0
    while y < img.h:
        bin_push(&raw, 0)
        row_off := y * img.w
        mut bx := 0
        while bx < bytes_per_row:
            mut packed := 0
            mut bit := 0
            while bit < 8:
                x := bx * 8 + bit
                if x < img.w and img.px[row_off + x] == 1:
                    packed = packed | (1 << (7 - bit))
                bit += 1
            bin_push(&raw, packed)
            bx += 1
        y += 1

    mut zlib := zlib_compress_fixed(raw, row_stride)
    bin_free(&raw)

    mut out := bin_new(zlib.len + 128)
    bin_push(&out, 137)
    bin_push(&out, 80)
    bin_push(&out, 78)
    bin_push(&out, 71)
    bin_push(&out, 13)
    bin_push(&out, 10)
    bin_push(&out, 26)
    bin_push(&out, 10)

    // IHDR (bit_depth=1, color_type=3 indexed)
    mut ihdr := bin_new(13)
    bin_push_u32be(&ihdr, img.w)
    bin_push_u32be(&ihdr, img.h)
    bin_push(&ihdr, 1)
    bin_push(&ihdr, 3)
    bin_push(&ihdr, 0)
    bin_push(&ihdr, 0)
    bin_push(&ihdr, 0)
    png_push_chunk(&out, "IHDR", ihdr)
    bin_free(&ihdr)

    // PLTE (0=bg, 1=fg)
    mut plte := bin_new(6)
    bin_push(&plte, bg.r)
    bin_push(&plte, bg.g)
    bin_push(&plte, bg.b)
    bin_push(&plte, fg.r)
    bin_push(&plte, fg.g)
    bin_push(&plte, fg.b)
    png_push_chunk(&out, "PLTE", plte)
    bin_free(&plte)

    png_push_chunk(&out, "IDAT", zlib)
    bin_free(&zlib)

    mut iend := bin_new(0)
    png_push_chunk(&out, "IEND", iend)
    bin_free(&iend)
    return out

fn encode_png_rgb(img: RgbImg) -> BinBuf:
    row_stride := 1 + img.w * 3
    raw_len := row_stride * img.h
    mut raw := bin_new(raw_len)
    mut y := 0
    while y < img.h:
        bin_push(&raw, 0)
        row_off := y * img.w * 3
        mut x := 0
        while x < img.w * 3:
            bin_push(&raw, img.rgb[row_off + x])
            x += 1
        y += 1

    mut zlib := zlib_compress_fixed(raw, row_stride)
    bin_free(&raw)

    mut out := bin_new(zlib.len + 128)
    bin_push(&out, 137)
    bin_push(&out, 80)
    bin_push(&out, 78)
    bin_push(&out, 71)
    bin_push(&out, 13)
    bin_push(&out, 10)
    bin_push(&out, 26)
    bin_push(&out, 10)

    mut ihdr := bin_new(13)
    bin_push_u32be(&ihdr, img.w)
    bin_push_u32be(&ihdr, img.h)
    bin_push(&ihdr, 8)
    bin_push(&ihdr, 2)
    bin_push(&ihdr, 0)
    bin_push(&ihdr, 0)
    bin_push(&ihdr, 0)
    png_push_chunk(&out, "IHDR", ihdr)
    bin_free(&ihdr)

    png_push_chunk(&out, "IDAT", zlib)
    bin_free(&zlib)

    mut iend := bin_new(0)
    png_push_chunk(&out, "IEND", iend)
    bin_free(&iend)
    return out
