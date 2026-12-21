// Pure-Cluster Logo Overlay: Base64 data-URI for SVG + PNG RGBA decoder & alpha-blended compositor.

import std.strings
import std.strbuf
import src.binbuf
import src.inflate
import src.render_png

model LogoImg:
    w: int
    h: int
    rgba: vector[int]
    ok: bool
    error: string

fn read_binary_file(path: string) -> string:
    fd := sys_posix_open_ro(path)
    if fd < 0:
        return ""
    mut cap := 65536
    mut buf := mem_alloc(cap)
    mut total := 0
    mut done := false
    while !done:
        if total >= cap:
            nb := mem_alloc(cap * 2)
            memcpy(nb, buf, total)
            mem_free(buf)
            buf = nb
            cap = cap * 2
        n := sys_posix_read(fd, ptr_add(buf, total), cap - total)
        if n <= 0:
            done = true
        else:
            total += n
    sys_posix_close(fd)
    if total == 0:
        mem_free(buf)
        return ""
    s := str_from_parts(buf, total)
    mem_free(buf)
    return s

fn base64_encode(data: string) -> string:
    alpha := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    n := str_len(data)
    mut sb := strbuf_new((n * 4) / 3 + 16)
    mut i := 0
    while i < n:
        b0 := str_byte(data, i)
        b1 := if i + 1 < n: str_byte(data, i + 1) else: 0
        b2 := if i + 2 < n: str_byte(data, i + 2) else: 0
        rem := n - i
        c0 := (b0 >> 2) & 63
        c1 := (((b0 & 3) << 4) | ((b1 >> 4) & 15)) & 63
        c2 := (((b1 & 15) << 2) | ((b2 >> 6) & 3)) & 63
        c3 := b2 & 63
        strbuf_push(&sb, substring(alpha, c0, 1))
        strbuf_push(&sb, substring(alpha, c1, 1))
        if rem >= 2:
            strbuf_push(&sb, substring(alpha, c2, 1))
        else:
            strbuf_push(&sb, "=")
        if rem >= 3:
            strbuf_push(&sb, substring(alpha, c3, 1))
        else:
            strbuf_push(&sb, "=")
        i += 3
    res := strbuf_finish(&sb)
    strbuf_free(&sb)
    return res

fn u32be_str(s: string, off: int) -> int:
    return (str_byte(s, off) << 24) | (str_byte(s, off + 1) << 16) | (str_byte(s, off + 2) << 8) | str_byte(s, off + 3)

fn paeth_pred(a: int, b: int, c: int) -> int:
    p := a + b - c
    pa := if p >= a: (p - a) else: (a - p)
    pb := if p >= b: (p - b) else: (b - p)
    pc := if p >= c: (p - c) else: (c - p)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c

fn decode_png_logo(path: string) -> LogoImg:
    raw := read_binary_file(path)
    n := str_len(raw)
    if n < 33:
        return LogoImg(w: 0, h: 0, rgba: vector[int](), ok: false, error: "Cannot read PNG logo: " + path)
    if str_byte(raw, 0) != 137 or str_byte(raw, 1) != 80 or str_byte(raw, 2) != 78 or str_byte(raw, 3) != 71:
        return LogoImg(w: 0, h: 0, rgba: vector[int](), ok: false, error: "Logo must be a PNG file for raster output (SVG supports PNG/JPEG/SVG)")

    mut pos := 8
    mut w := 0
    mut h := 0
    mut depth := 0
    mut ctype := 0
    mut plte := vector[int]()
    mut idat := ""

    while pos + 12 <= n:
        clen := u32be_str(raw, pos)
        tag := substring(raw, pos + 4, 4)
        data_off := pos + 8
        if data_off + clen + 4 > n:
            break
        if tag == "IHDR" and clen >= 13:
            w = u32be_str(raw, data_off)
            h = u32be_str(raw, data_off + 4)
            depth = str_byte(raw, data_off + 8)
            ctype = str_byte(raw, data_off + 9)
        elif tag == "PLTE":
            mut k := 0
            while k < clen:
                plte.push(str_byte(raw, data_off + k))
                k += 1
        elif tag == "IDAT":
            idat = idat + substring(raw, data_off, clen)
        elif tag == "IEND":
            break
        pos = data_off + clen + 4

    if w <= 0 or h <= 0 or (depth != 8 and depth != 1):
        return LogoImg(w: 0, h: 0, rgba: vector[int](), ok: false, error: "PNG must be 1-bit or 8-bit")

    if depth == 1:
        bpr := (w + 7) / 8
        exp1 := (bpr + 1) * h
        db1 := mem_alloc(exp1 + 64)
        ol1 := inflate_zlib(idat, 0, str_len(idat), db1, exp1 + 64)
        if ol1 < exp1:
            mem_free(db1)
            return LogoImg(w: 0, h: 0, rgba: vector[int](), ok: false, error: "Failed to decompress 1-bit PNG")
        mut rgba1 := vector[int]()
        mut py := 0
        while py < h:
            src_r := py * (bpr + 1) + 1
            mut px := 0
            while px < w:
                bval := ptr_read_u8(ptr_add(db1, src_r + (px / 8))) & 255
                bit := (bval >> (7 - (px % 8))) & 1
                if ctype == 3 and (bit * 3 + 2) < len(plte):
                    rgba1.push(plte[bit * 3])
                    rgba1.push(plte[bit * 3 + 1])
                    rgba1.push(plte[bit * 3 + 2])
                else:
                    g := if bit == 1: 255 else: 0
                    rgba1.push(g)
                    rgba1.push(g)
                    rgba1.push(g)
                rgba1.push(255)
                px += 1
            py += 1
        mem_free(db1)
        return LogoImg(w: w, h: h, rgba: rgba1, ok: true, error: "")

    mut bpp := 4
    if ctype == 0: bpp = 1
    elif ctype == 2: bpp = 3
    elif ctype == 3: bpp = 1
    elif ctype == 4: bpp = 2
    elif ctype == 6: bpp = 4
    else:
        return LogoImg(w: 0, h: 0, rgba: vector[int](), ok: false, error: "Unsupported PNG logo color type")

    stride := w * bpp
    expected := (stride + 1) * h
    dec_buf := mem_alloc(expected + 64)
    out_len := inflate_zlib(idat, 0, str_len(idat), dec_buf, expected + 64)
    if out_len < expected:
        mem_free(dec_buf)
        return LogoImg(w: 0, h: 0, rgba: vector[int](), ok: false, error: "Failed to decompress PNG logo")

    // Unfilter scanlines into flat byte array
    mut recon := vector[int]()
    mut i := 0
    total_bytes := stride * h
    while i < total_bytes:
        recon.push(0)
        i += 1

    mut y := 0
    while y < h:
        f := ptr_read_u8(ptr_add(dec_buf, y * (stride + 1))) & 255
        src_row := y * (stride + 1) + 1
        dst_row := y * stride
        mut x := 0
        while x < stride:
            raw_b := ptr_read_u8(ptr_add(dec_buf, src_row + x)) & 255
            a := if x >= bpp: recon[dst_row + x - bpp] else: 0
            b := if y > 0: recon[(y - 1) * stride + x] else: 0
            c := if (x >= bpp and y > 0): recon[(y - 1) * stride + x - bpp] else: 0
            mut val := raw_b
            if f == 1: val = (raw_b + a) & 255
            elif f == 2: val = (raw_b + b) & 255
            elif f == 3: val = (raw_b + ((a + b) / 2)) & 255
            elif f == 4: val = (raw_b + paeth_pred(a, b, c)) & 255
            recon[dst_row + x] = val
            x += 1
        y += 1
    mem_free(dec_buf)

    mut rgba := vector[int]()
    mut py := 0
    while py < h:
        mut px := 0
        while px < w:
            idx := (py * w + px) * bpp
            if ctype == 6:
                rgba.push(recon[idx])
                rgba.push(recon[idx + 1])
                rgba.push(recon[idx + 2])
                rgba.push(recon[idx + 3])
            elif ctype == 2:
                rgba.push(recon[idx])
                rgba.push(recon[idx + 1])
                rgba.push(recon[idx + 2])
                rgba.push(255)
            elif ctype == 0:
                g := recon[idx]
                rgba.push(g)
                rgba.push(g)
                rgba.push(g)
                rgba.push(255)
            elif ctype == 4:
                g := recon[idx]
                rgba.push(g)
                rgba.push(g)
                rgba.push(g)
                rgba.push(recon[idx + 1])
            else:
                pi := recon[idx] * 3
                if pi + 2 < len(plte):
                    rgba.push(plte[pi])
                    rgba.push(plte[pi + 1])
                    rgba.push(plte[pi + 2])
                else:
                    rgba.push(0)
                    rgba.push(0)
                    rgba.push(0)
                rgba.push(255)
            px += 1
        py += 1

    return LogoImg(w: w, h: h, rgba: rgba, ok: true, error: "")

fn composite_logo_rgb(&dst: RgbImg, logo: LogoImg, qr_mods: int, margin: int, scale: int, bg: RgbColor):
    qr_px := qr_mods * scale
    margin_px := margin * scale
    // Badge covers ~22% of QR width, logo inside ~18%
    badge_sz := (qr_px * 22) / 100
    logo_sz := (qr_px * 18) / 100
    if badge_sz < 8 or logo_sz < 4:
        return
    bx0 := margin_px + (qr_px - badge_sz) / 2
    by0 := margin_px + (qr_px - badge_sz) / 2
    // Fill quiet padding box with bg color
    mut y := 0
    while y < badge_sz:
        dy := by0 + y
        if dy >= 0 and dy < dst.h:
            mut x := 0
            while x < badge_sz:
                dx := bx0 + x
                if dx >= 0 and dx < dst.w:
                    off := (dy * dst.w + dx) * 3
                    dst.rgb[off] = bg.r
                    dst.rgb[off + 1] = bg.g
                    dst.rgb[off + 2] = bg.b
                x += 1
        y += 1

    lx0 := margin_px + (qr_px - logo_sz) / 2
    ly0 := margin_px + (qr_px - logo_sz) / 2
    y = 0
    while y < logo_sz:
        dy := ly0 + y
        sy := (y * logo.h) / logo_sz
        if dy >= 0 and dy < dst.h:
            mut x := 0
            while x < logo_sz:
                dx := lx0 + x
                sx := (x * logo.w) / logo_sz
                if dx >= 0 and dx < dst.w:
                    soff := (sy * logo.w + sx) * 4
                    a := logo.rgba[soff + 3]
                    if a > 0:
                        doff := (dy * dst.w + dx) * 3
                        if a == 255:
                            dst.rgb[doff] = logo.rgba[soff]
                            dst.rgb[doff + 1] = logo.rgba[soff + 1]
                            dst.rgb[doff + 2] = logo.rgba[soff + 2]
                        else:
                            inv := 255 - a
                            dst.rgb[doff] = (logo.rgba[soff] * a + dst.rgb[doff] * inv) / 255
                            dst.rgb[doff + 1] = (logo.rgba[soff + 1] * a + dst.rgb[doff + 1] * inv) / 255
                            dst.rgb[doff + 2] = (logo.rgba[soff + 2] * a + dst.rgb[doff + 2] * inv) / 255
                x += 1
        y += 1
