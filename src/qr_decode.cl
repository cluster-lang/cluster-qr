// Pure-Cluster QR Matrix & PNG Decoder + Scannability Verifier (--verify / --decode).

import std.strings
import src.qr_tables
import src.qr_encode
import src.logo

model QrDecodeResult:
    ok: bool
    version: int
    ec: int
    mask: int
    mode: string
    text: string
    error: string

fn hamming_dist_15(a: int, b: int) -> int:
    mut x := a ^ b
    mut d := 0
    mut i := 0
    while i < 15:
        d += (x & 1)
        x = x >> 1
        i += 1
    return d

fn read_format_bits(mods: vector[int], sz: int) -> int:
    mut fmt := 0
    mut i := 0
    while i <= 5:
        fmt = fmt | (mods[8 * sz + i] << i)
        i += 1
    fmt = fmt | (mods[8 * sz + 7] << 6)
    fmt = fmt | (mods[8 * sz + 8] << 7)
    fmt = fmt | (mods[7 * sz + 8] << 8)
    i = 9
    while i <= 14:
        fmt = fmt | (mods[(14 - i) * sz + 8] << i)
        i += 1
    return fmt

fn alnum_char_from_val(v: int) -> string:
    table := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:"
    if v >= 0 and v < 45:
        return substring(table, v, 1)
    return "?"

fn build_func_mask(version: int, sz: int) -> vector[int]:
    mut is_func := vector[int]()
    mut mods := vector[int]()
    total := sz * sz
    mut i := 0
    while i < total:
        is_func.push(0)
        mods.push(0)
        i += 1
    place_finder(&mods, &is_func, sz, 0, 0)
    place_finder(&mods, &is_func, sz, 0, sz - 7)
    place_finder(&mods, &is_func, sz, sz - 7, 0)
    centers := qr_alignment_centers(version)
    nc := len(centers)
    mut ci := 0
    while ci < nc:
        mut cj := 0
        while cj < nc:
            cr := centers[ci]
            cc := centers[cj]
            in_tl := (cr <= 8 and cc <= 8)
            in_tr := (cr <= 8 and cc >= sz - 9)
            in_bl := (cr >= sz - 9 and cc <= 8)
            if !in_tl and !in_tr and !in_bl:
                place_alignment(&mods, &is_func, sz, cr, cc)
            cj += 1
        ci += 1
    mut t := 8
    while t < sz - 8:
        set_func(&mods, &is_func, sz, 6, t, 0)
        set_func(&mods, &is_func, sz, t, 6, 0)
        t += 1
    write_format_bits(&mods, &is_func, sz, 0, 0)
    write_version_bits(&mods, &is_func, sz, version)
    return is_func

fn decode_qr_matrix(mods: vector[int], sz: int) -> QrDecodeResult:
    if sz < 21 or ((sz - 17) % 4) != 0:
        return QrDecodeResult(ok: false, version: 0, ec: 0, mask: 0, mode: "", text: "", error: "Invalid QR matrix size: " + str(sz))
    version := (sz - 17) / 4
    if version < 1 or version > 40:
        return QrDecodeResult(ok: false, version: 0, ec: 0, mask: 0, mode: "", text: "", error: "Unsupported QR version: " + str(version))

    raw_fmt := read_format_bits(mods, sz)
    mut best_ec := -1
    mut best_mask := -1
    mut best_dist := 99
    mut e := 0
    while e < 4:
        mut m := 0
        while m < 8:
            d := hamming_dist_15(raw_fmt, qr_format_info(e, m))
            if d < best_dist:
                best_dist = d
                best_ec = e
                best_mask = m
            m += 1
        e += 1

    if best_dist > 3 or best_ec < 0:
        return QrDecodeResult(ok: false, version: version, ec: 0, mask: 0, mode: "", text: "", error: "Invalid QR format info")

    is_func := build_func_mask(version, sz)
    // Extract raw bits in zigzag order, unmasking non-function cells
    mut bits := vector[int]()
    mut right := sz - 1
    mut upward := true
    while right >= 1:
        if right == 6:
            right -= 1
        mut step := 0
        while step < sz:
            r := if upward: (sz - 1 - step) else: step
            mut col_off := 0
            while col_off < 2:
                c := right - col_off
                idx := r * sz + c
                if is_func[idx] == 0:
                    bits.push(mods[idx] ^ mask_bit(best_mask, r, c))
                col_off += 1
            step += 1
        upward = !upward
        right -= 2

    ncw := len(bits) / 8
    mut stream := vector[int]()
    mut ci := 0
    while ci < ncw:
        mut bval := 0
        mut k := 0
        while k < 8:
            bval = (bval << 1) | bits[ci * 8 + k]
            k += 1
        stream.push(bval)
        ci += 1

    // De-interleave data codewords
    spec := qr_ec_spec(version, best_ec)
    total_blocks := spec.g1_blocks + spec.g2_blocks
    mut blocks := vector[vector[int]]()
    mut b := 0
    while b < total_blocks:
        blocks.push(vector[int]())
        b += 1

    mut max_d := spec.g1_data
    if spec.g2_data > max_d:
        max_d = spec.g2_data

    mut s_idx := 0
    mut col := 0
    while col < max_d:
        b = 0
        while b < total_blocks:
            dlen := if b < spec.g1_blocks: spec.g1_data else: spec.g2_data
            if col < dlen and s_idx < len(stream):
                mut blk := blocks[b]
                blk.push(stream[s_idx])
                blocks[b] = blk
                s_idx += 1
            b += 1
        col += 1

    mut data_bits := vector[int]()
    b = 0
    while b < total_blocks:
        blk := blocks[b]
        mut j := 0
        while j < len(blk):
            cw := blk[j]
            mut k := 7
            while k >= 0:
                data_bits.push((cw >> k) & 1)
                k -= 1
            j += 1
        b += 1

    // Decode bit segments
    mut bp := 0
    total_dbits := len(data_bits)
    mut out_text := ""
    mut first_mode := ""
    while bp + 4 <= total_dbits:
        mut mode_id := 0
        mut k := 0
        while k < 4:
            mode_id = (mode_id << 1) | data_bits[bp + k]
            k += 1
        bp += 4
        if mode_id == 0:
            break
        cc_bits := char_count_bits(mode_id, version)
        if bp + cc_bits > total_dbits:
            break
        mut count := 0
        k = 0
        while k < cc_bits:
            count = (count << 1) | data_bits[bp + k]
            k += 1
        bp += cc_bits

        if mode_id == 1:
            if first_mode == "": first_mode = "numeric"
            mut rem := count
            while rem >= 3 and bp + 10 <= total_dbits:
                mut v := 0
                k = 0
                while k < 10:
                    v = (v << 1) | data_bits[bp + k]
                    k += 1
                bp += 10
                out_text = out_text + str(v / 100) + str((v / 10) % 10) + str(v % 10)
                rem -= 3
            if rem == 2 and bp + 7 <= total_dbits:
                mut v := 0
                k = 0
                while k < 7:
                    v = (v << 1) | data_bits[bp + k]
                    k += 1
                bp += 7
                out_text = out_text + str(v / 10) + str(v % 10)
            elif rem == 1 and bp + 4 <= total_dbits:
                mut v := 0
                k = 0
                while k < 4:
                    v = (v << 1) | data_bits[bp + k]
                    k += 1
                bp += 4
                out_text = out_text + str(v)
        elif mode_id == 2:
            if first_mode == "": first_mode = "alphanumeric"
            mut rem := count
            while rem >= 2 and bp + 11 <= total_dbits:
                mut v := 0
                k = 0
                while k < 11:
                    v = (v << 1) | data_bits[bp + k]
                    k += 1
                bp += 11
                out_text = out_text + alnum_char_from_val(v / 45) + alnum_char_from_val(v % 45)
                rem -= 2
            if rem == 1 and bp + 6 <= total_dbits:
                mut v := 0
                k = 0
                while k < 6:
                    v = (v << 1) | data_bits[bp + k]
                    k += 1
                bp += 6
                out_text = out_text + alnum_char_from_val(v)
        elif mode_id == 4:
            if first_mode == "": first_mode = "byte"
            mut i := 0
            while i < count and bp + 8 <= total_dbits:
                mut bv := 0
                k = 0
                while k < 8:
                    bv = (bv << 1) | data_bits[bp + k]
                    k += 1
                bp += 8
                out_text = out_text + chr(bv)
                i += 1
        else:
            return QrDecodeResult(ok: false, version: version, ec: best_ec, mask: best_mask, mode: "unsupported", text: out_text, error: "Unsupported QR mode id: " + str(mode_id))

    return QrDecodeResult(ok: true, version: version, ec: best_ec, mask: best_mask, mode: first_mode, text: out_text, error: "")

fn verify_qr_self(qr: QrCode, expected: string) -> bool:
    res := decode_qr_matrix(qr.modules, qr.size)
    return res.ok and res.text == expected

fn decode_qr_png_file(path: string) -> QrDecodeResult:
    img := decode_png_logo(path)
    if !img.ok:
        return QrDecodeResult(ok: false, version: 0, ec: 0, mask: 0, mode: "", text: "", error: img.error)

    // Compute adaptive luminance threshold across the image (supports colored/gradient QRs)
    mut min_lum := 255
    mut max_lum := 0
    mut ly := 0
    while ly < img.h:
        mut lx := 0
        while lx < img.w:
            off := (ly * img.w + lx) * 4
            lum := (img.rgba[off] * 299 + img.rgba[off + 1] * 587 + img.rgba[off + 2] * 114) / 1000
            if lum < min_lum: min_lum = lum
            if lum > max_lum: max_lum = lum
            lx += 1
        ly += 1
    thresh := if max_lum > min_lum: (min_lum + max_lum) / 2 else: 128

    // Find bounding box of dark pixels (luminance < thresh)
    mut min_x := img.w
    mut min_y := img.h
    mut max_x := -1
    mut max_y := -1
    mut y := 0
    while y < img.h:
        mut x := 0
        while x < img.w:
            off := (y * img.w + x) * 4
            lum := (img.rgba[off] * 299 + img.rgba[off + 1] * 587 + img.rgba[off + 2] * 114) / 1000
            if lum < thresh:
                if x < min_x: min_x = x
                if y < min_y: min_y = y
                if x > max_x: max_x = x
                if y > max_y: max_y = y
            x += 1
        y += 1

    if max_x <= min_x or max_y <= min_y:
        return QrDecodeResult(ok: false, version: 0, ec: 0, mask: 0, mode: "", text: "", error: "No QR pattern found in image")

    qr_px_w := max_x - min_x + 1
    // Measure top-left finder pattern width (7 modules) along top border row min_y
    mut finder_w := 0
    mut fx := min_x
    while fx <= max_x:
        off := (min_y * img.w + fx) * 4
        lum := (img.rgba[off] * 299 + img.rgba[off + 1] * 587 + img.rgba[off + 2] * 114) / 1000
        if lum < thresh:
            finder_w += 1
        else:
            break
        fx += 1

    if finder_w < 7:
        return QrDecodeResult(ok: false, version: 0, ec: 0, mask: 0, mode: "", text: "", error: "Could not detect top-left QR finder pattern")

    // mod_px = finder_w / 7.0; sz = round(qr_px_w / mod_px)
    raw_sz := (qr_px_w * 7 + (finder_w / 2)) / finder_w
    // Snap to nearest valid 4*v + 17
    mut best_v := (raw_sz - 17 + 2) / 4
    if best_v < 1: best_v = 1
    if best_v > 40: best_v = 40
    sz := best_v * 4 + 17

    mut mods := vector[int]()
    mut r := 0
    while r < sz:
        py := min_y + ((r * qr_px_w * 2 + qr_px_w) / (sz * 2))
        mut c := 0
        while c < sz:
            px := min_x + ((c * qr_px_w * 2 + qr_px_w) / (sz * 2))
            off := (py * img.w + px) * 4
            lum := (img.rgba[off] * 299 + img.rgba[off + 1] * 587 + img.rgba[off + 2] * 114) / 1000
            mods.push(if lum < thresh: 1 else: 0)
            c += 1
        r += 1

    return decode_qr_matrix(mods, sz)
