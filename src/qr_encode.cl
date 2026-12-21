// Pure-Cluster ISO/IEC 18004 QR Code Encoder (Versions 1-40, EC L/M/Q/H, Numeric/Alphanumeric/Byte).

import std.strings
import src.binbuf
import src.gf256
import src.qr_tables

model QrCode:
    version: int
    size: int
    ec: int
    mask: int
    mode: string
    modules: vector[int]
    ok: bool
    error: string

model BitBuf:
    bits: vector[int]

fn bb_push_bits(&b: BitBuf, val: int, nbits: int):
    mut i := nbits - 1
    while i >= 0:
        b.bits.push((val >> i) & 1)
        i -= 1

fn alnum_val(ch: int) -> int:
    if ch >= 48 and ch <= 57:
        return ch - 48
    if ch >= 65 and ch <= 90:
        return ch - 65 + 10
    if ch == 32:
        return 36
    if ch == 36:
        return 37
    if ch == 37:
        return 38
    if ch == 42:
        return 39
    if ch == 43:
        return 40
    if ch == 45:
        return 41
    if ch == 46:
        return 42
    if ch == 47:
        return 43
    if ch == 58:
        return 44
    return -1

fn is_numeric_str(s: string) -> bool:
    n := str_len(s)
    if n == 0:
        return false
    mut i := 0
    while i < n:
        c := str_byte(s, i)
        if c < 48 or c > 57:
            return false
        i += 1
    return true

fn is_alnum_str(s: string) -> bool:
    n := str_len(s)
    if n == 0:
        return false
    mut i := 0
    while i < n:
        if alnum_val(str_byte(s, i)) < 0:
            return false
        i += 1
    return true

fn char_count_bits(mode_id: int, version: int) -> int:
    if mode_id == 1:
        if version <= 9:
            return 10
        if version <= 26:
            return 12
        return 14
    if mode_id == 2:
        if version <= 9:
            return 9
        if version <= 26:
            return 11
        return 13
    // Byte mode (4)
    if version <= 9:
        return 8
    return 16

fn payload_bits(mode_id: int, slen: int, version: int) -> int:
    cc := char_count_bits(mode_id, version)
    mut data_bits := slen * 8
    if mode_id == 1:
        // 3 digits = 10 bits, 2 digits = 7 bits, 1 digit = 4 bits
        rem := slen % 3
        mut rem_bits := 0
        if rem == 2:
            rem_bits = 7
        elif rem == 1:
            rem_bits = 4
        data_bits = (slen / 3) * 10 + rem_bits
    elif mode_id == 2:
        // 2 chars = 11 bits, 1 char = 6 bits
        data_bits = (slen / 2) * 11 + (slen % 2) * 6
    return 4 + cc + data_bits

fn encode_data_codewords(text: string, mode_id: int, version: int, total_data: int) -> vector[int]:
    mut bb := BitBuf(bits: vector[int]())
    n := str_len(text)
    bb_push_bits(&bb, mode_id, 4)
    bb_push_bits(&bb, n, char_count_bits(mode_id, version))

    if mode_id == 1:
        mut i := 0
        while i + 3 <= n:
            d0 := str_byte(text, i) - 48
            d1 := str_byte(text, i + 1) - 48
            d2 := str_byte(text, i + 2) - 48
            bb_push_bits(&bb, d0 * 100 + d1 * 10 + d2, 10)
            i += 3
        if n - i == 2:
            d0 := str_byte(text, i) - 48
            d1 := str_byte(text, i + 1) - 48
            bb_push_bits(&bb, d0 * 10 + d1, 7)
        elif n - i == 1:
            d0 := str_byte(text, i) - 48
            bb_push_bits(&bb, d0, 4)
    elif mode_id == 2:
        mut i := 0
        while i + 2 <= n:
            c0 := alnum_val(str_byte(text, i))
            c1 := alnum_val(str_byte(text, i + 1))
            bb_push_bits(&bb, c0 * 45 + c1, 11)
            i += 2
        if n - i == 1:
            c0 := alnum_val(str_byte(text, i))
            bb_push_bits(&bb, c0, 6)
    else:
        mut i := 0
        while i < n:
            bb_push_bits(&bb, str_byte(text, i) & 255, 8)
            i += 1

    cap_bits := total_data * 8
    // Terminator (up to 4 zero bits)
    mut term := cap_bits - len(bb.bits)
    if term > 4:
        term = 4
    if term > 0:
        bb_push_bits(&bb, 0, term)
    // Pad to byte boundary
    while (len(bb.bits) % 8) != 0:
        bb.bits.push(0)

    mut cw := vector[int]()
    mut bi := 0
    while bi < len(bb.bits):
        mut byte_val := 0
        mut k := 0
        while k < 8:
            byte_val = (byte_val << 1) | bb.bits[bi + k]
            k += 1
        cw.push(byte_val)
        bi += 8

    // Pad bytes 0xEC (236) and 0x11 (17)
    mut pad_idx := 0
    while len(cw) < total_data:
        if (pad_idx % 2) == 0:
            cw.push(236)
        else:
            cw.push(17)
        pad_idx += 1
    return cw

fn build_codeword_stream(gf: GfTable, data: vector[int], spec: EcSpec) -> vector[int]:
    total_blocks := spec.g1_blocks + spec.g2_blocks
    mut blocks_data := vector[vector[int]]()
    mut blocks_ec := vector[vector[int]]()
    mut offset := 0
    mut b := 0
    while b < total_blocks:
        mut dlen := spec.g1_data
        if b >= spec.g1_blocks:
            dlen = spec.g2_data
        mut blk := vector[int]()
        mut k := 0
        while k < dlen:
            blk.push(data[offset + k])
            k += 1
        offset += dlen
        ec_blk := rs_encode(gf, blk, spec.ec_per_block)
        blocks_data.push(blk)
        blocks_ec.push(ec_blk)
        b += 1

    mut stream := vector[int]()
    mut max_d := spec.g1_data
    if spec.g2_data > max_d:
        max_d = spec.g2_data

    // Interleave data codewords
    mut col := 0
    while col < max_d:
        b = 0
        while b < total_blocks:
            if col < len(blocks_data[b]):
                stream.push(blocks_data[b][col])
            b += 1
        col += 1

    // Interleave EC codewords
    col = 0
    while col < spec.ec_per_block:
        b = 0
        while b < total_blocks:
            stream.push(blocks_ec[b][col])
            b += 1
        col += 1

    return stream

fn set_func(&mods: vector[int], &is_func: vector[int], sz: int, r: int, c: int, dark: int):
    if r < 0 or r >= sz or c < 0 or c >= sz:
        return
    idx := r * sz + c
    mods[idx] = dark
    is_func[idx] = 1

fn place_finder(&mods: vector[int], &is_func: vector[int], sz: int, r0: int, c0: int):
    mut dr := -1
    while dr <= 7:
        mut dc := -1
        while dc <= 7:
            r := r0 + dr
            c := c0 + dc
            if r >= 0 and r < sz and c >= 0 and c < sz:
                mut dark := 0
                if dr >= 0 and dr <= 6 and dc >= 0 and dc <= 6:
                    if dr == 0 or dr == 6 or dc == 0 or dc == 6:
                        dark = 1
                    elif dr >= 2 and dr <= 4 and dc >= 2 and dc <= 4:
                        dark = 1
                set_func(&mods, &is_func, sz, r, c, dark)
            dc += 1
        dr += 1

fn place_alignment(&mods: vector[int], &is_func: vector[int], sz: int, cr: int, cc: int):
    mut dr := -2
    while dr <= 2:
        mut dc := -2
        while dc <= 2:
            mut dark := 0
            if dr == -2 or dr == 2 or dc == -2 or dc == 2 or (dr == 0 and dc == 0):
                dark = 1
            set_func(&mods, &is_func, sz, cr + dr, cc + dc, dark)
            dc += 1
        dr += 1

fn write_format_bits(&mods: vector[int], &is_func: vector[int], sz: int, ec: int, mask: int):
    fmt := qr_format_info(ec, mask)
    // Top-left around finder
    mut i := 0
    while i <= 5:
        bit := (fmt >> i) & 1
        set_func(&mods, &is_func, sz, 8, i, bit)
        i += 1
    set_func(&mods, &is_func, sz, 8, 7, (fmt >> 6) & 1)
    set_func(&mods, &is_func, sz, 8, 8, (fmt >> 7) & 1)
    set_func(&mods, &is_func, sz, 7, 8, (fmt >> 8) & 1)
    i = 9
    while i <= 14:
        set_func(&mods, &is_func, sz, 14 - i, 8, (fmt >> i) & 1)
        i += 1

    // Bottom-left & top-right
    i = 0
    while i <= 6:
        set_func(&mods, &is_func, sz, sz - 1 - i, 8, (fmt >> i) & 1)
        i += 1
    i = 7
    while i <= 14:
        set_func(&mods, &is_func, sz, 8, sz - 15 + i, (fmt >> i) & 1)
        i += 1
    // Dark module
    set_func(&mods, &is_func, sz, sz - 8, 8, 1)

fn write_version_bits(&mods: vector[int], &is_func: vector[int], sz: int, version: int):
    if version < 7:
        return
    vinfo := qr_version_info(version)
    mut i := 0
    while i < 18:
        bit := (vinfo >> i) & 1
        a := i / 3
        b := i % 3
        set_func(&mods, &is_func, sz, a, sz - 11 + b, bit)
        set_func(&mods, &is_func, sz, sz - 11 + b, a, bit)
        i += 1

fn mask_bit(mask: int, r: int, c: int) -> int:
    if mask == 0:
        return if (r + c) % 2 == 0: 1 else: 0
    if mask == 1:
        return if r % 2 == 0: 1 else: 0
    if mask == 2:
        return if c % 3 == 0: 1 else: 0
    if mask == 3:
        return if (r + c) % 3 == 0: 1 else: 0
    if mask == 4:
        return if ((r / 2) + (c / 3)) % 2 == 0: 1 else: 0
    if mask == 5:
        return if ((r * c) % 2) + ((r * c) % 3) == 0: 1 else: 0
    if mask == 6:
        return if (((r * c) % 2) + ((r * c) % 3)) % 2 == 0: 1 else: 0
    return if (((r + c) % 2) + ((r * c) % 3)) % 2 == 0: 1 else: 0

fn penalty_score(mods: vector[int], sz: int) -> int:
    mut score := 0
    // N1: 5+ consecutive same-color modules in rows and cols
    mut r := 0
    while r < sz:
        mut run_color := mods[r * sz]
        mut run_len := 1
        mut c := 1
        while c < sz:
            v := mods[r * sz + c]
            if v == run_color:
                run_len += 1
            else:
                if run_len >= 5:
                    score += 3 + (run_len - 5)
                run_color = v
                run_len = 1
            c += 1
        if run_len >= 5:
            score += 3 + (run_len - 5)
        r += 1

    mut c := 0
    while c < sz:
        mut run_color := mods[c]
        mut run_len := 1
        r = 1
        while r < sz:
            v := mods[r * sz + c]
            if v == run_color:
                run_len += 1
            else:
                if run_len >= 5:
                    score += 3 + (run_len - 5)
                run_color = v
                run_len = 1
            r += 1
        if run_len >= 5:
            score += 3 + (run_len - 5)
        c += 1

    // N2: 2x2 blocks of same color (+3 each)
    r = 0
    while r < sz - 1:
        c = 0
        while c < sz - 1:
            v := mods[r * sz + c]
            if v == mods[r * sz + c + 1] and v == mods[(r + 1) * sz + c] and v == mods[(r + 1) * sz + c + 1]:
                score += 3
            c += 1
        r += 1

    // N3: 1:1:3:1:1 finder-like pattern with 4 light modules on either side (+40)
    // Pattern: 1,0,1,1,1,0,1 preceded or followed by 0,0,0,0
    r = 0
    while r < sz:
        c = 0
        while c <= sz - 11:
            // Check 0,0,0,0,1,0,1,1,1,0,1
            row_off := r * sz + c
            if mods[row_off] == 0 and mods[row_off + 1] == 0 and mods[row_off + 2] == 0 and mods[row_off + 3] == 0 and mods[row_off + 4] == 1 and mods[row_off + 5] == 0 and mods[row_off + 6] == 1 and mods[row_off + 7] == 1 and mods[row_off + 8] == 1 and mods[row_off + 9] == 0 and mods[row_off + 10] == 1:
                score += 40
            // Check 1,0,1,1,1,0,1,0,0,0,0
            if mods[row_off] == 1 and mods[row_off + 1] == 0 and mods[row_off + 2] == 1 and mods[row_off + 3] == 1 and mods[row_off + 4] == 1 and mods[row_off + 5] == 0 and mods[row_off + 6] == 1 and mods[row_off + 7] == 0 and mods[row_off + 8] == 0 and mods[row_off + 9] == 0 and mods[row_off + 10] == 0:
                score += 40
            c += 1
        r += 1

    c = 0
    while c < sz:
        r = 0
        while r <= sz - 11:
            if mods[r * sz + c] == 0 and mods[(r + 1) * sz + c] == 0 and mods[(r + 2) * sz + c] == 0 and mods[(r + 3) * sz + c] == 0 and mods[(r + 4) * sz + c] == 1 and mods[(r + 5) * sz + c] == 0 and mods[(r + 6) * sz + c] == 1 and mods[(r + 7) * sz + c] == 1 and mods[(r + 8) * sz + c] == 1 and mods[(r + 9) * sz + c] == 0 and mods[(r + 10) * sz + c] == 1:
                score += 40
            if mods[r * sz + c] == 1 and mods[(r + 1) * sz + c] == 0 and mods[(r + 2) * sz + c] == 1 and mods[(r + 3) * sz + c] == 1 and mods[(r + 4) * sz + c] == 1 and mods[(r + 5) * sz + c] == 0 and mods[(r + 6) * sz + c] == 1 and mods[(r + 7) * sz + c] == 0 and mods[(r + 8) * sz + c] == 0 and mods[(r + 9) * sz + c] == 0 and mods[(r + 10) * sz + c] == 0:
                score += 40
            r += 1
        c += 1

    // N4: Dark module percentage deviation from 50%
    mut dark_cnt := 0
    total := sz * sz
    mut i := 0
    while i < total:
        dark_cnt += mods[i]
        i += 1
    pct := (dark_cnt * 100) / total
    prev5 := (pct / 5) * 5
    next5 := prev5 + 5
    mut d1 := prev5 - 50
    if d1 < 0:
        d1 = -d1
    mut d2 := next5 - 50
    if d2 < 0:
        d2 = -d2
    d1 = d1 / 5
    d2 = d2 / 5
    mut min_d := d1
    if d2 < min_d:
        min_d = d2
    score += min_d * 10
    return score

fn encode_qr(text: string, ec: int, req_version: int) -> QrCode:
    slen := str_len(text)
    if slen == 0:
        return QrCode(version: 0, size: 0, ec: ec, mask: 0, mode: "none", modules: vector[int](), ok: false, error: "Input text is empty")

    mut mode_id := 4
    mut mode_name := "byte"
    if is_numeric_str(text):
        mode_id = 1
        mode_name = "numeric"
    elif is_alnum_str(text):
        mode_id = 2
        mode_name = "alphanumeric"

    mut version := 0
    if req_version > 0:
        if req_version > 40:
            return QrCode(version: 0, size: 0, ec: ec, mask: 0, mode: mode_name, modules: vector[int](), ok: false, error: "QR version must be 1..40")
        spec := qr_ec_spec(req_version, ec)
        if payload_bits(mode_id, slen, req_version) > spec.total_data * 8:
            return QrCode(version: 0, size: 0, ec: ec, mask: 0, mode: mode_name, modules: vector[int](), ok: false, error: "Payload too large for requested QR version and EC level")
        version = req_version
    else:
        mut v := 1
        while v <= 40:
            spec := qr_ec_spec(v, ec)
            if payload_bits(mode_id, slen, v) <= spec.total_data * 8:
                version = v
                break
            v += 1
        if version == 0:
            return QrCode(version: 0, size: 0, ec: ec, mask: 0, mode: mode_name, modules: vector[int](), ok: false, error: "Payload exceeds maximum QR Version 40 capacity")

    spec := qr_ec_spec(version, ec)
    gf := gf_init()
    data_cw := encode_data_codewords(text, mode_id, version, spec.total_data)
    stream := build_codeword_stream(gf, data_cw, spec)

    sz := version * 4 + 17
    total_mods := sz * sz
    mut base_mods := vector[int]()
    mut is_func := vector[int]()
    mut i := 0
    while i < total_mods:
        base_mods.push(0)
        is_func.push(0)
        i += 1

    // 1. Finder patterns
    place_finder(&base_mods, &is_func, sz, 0, 0)
    place_finder(&base_mods, &is_func, sz, 0, sz - 7)
    place_finder(&base_mods, &is_func, sz, sz - 7, 0)

    // 2. Alignment patterns
    centers := qr_alignment_centers(version)
    nc := len(centers)
    mut ci := 0
    while ci < nc:
        mut cj := 0
        while cj < nc:
            cr := centers[ci]
            cc := centers[cj]
            // Skip finder corners
            in_tl := (cr <= 8 and cc <= 8)
            in_tr := (cr <= 8 and cc >= sz - 9)
            in_bl := (cr >= sz - 9 and cc <= 8)
            if !in_tl and !in_tr and !in_bl:
                place_alignment(&base_mods, &is_func, sz, cr, cc)
            cj += 1
        ci += 1

    // 3. Timing patterns
    mut t := 8
    while t < sz - 8:
        bit := if (t % 2) == 0: 1 else: 0
        set_func(&base_mods, &is_func, sz, 6, t, bit)
        set_func(&base_mods, &is_func, sz, t, 6, bit)
        t += 1

    // 4. Reserve format & version info cells
    write_format_bits(&base_mods, &is_func, sz, ec, 0)
    write_version_bits(&base_mods, &is_func, sz, version)

    // 5. Place data + EC + remainder bits in zigzag
    total_bits := len(stream) * 8 + qr_remainder_bits(version)
    mut bit_idx := 0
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
                    mut bval := 0
                    if bit_idx < len(stream) * 8:
                        cw_i := bit_idx / 8
                        cw_b := 7 - (bit_idx % 8)
                        bval = (stream[cw_i] >> cw_b) & 1
                    base_mods[idx] = bval
                    bit_idx += 1
                col_off += 1
            step += 1
        upward = !upward
        right -= 2

    // 6. Evaluate all 8 masks and pick lowest penalty
    mut best_mask := 0
    mut best_score := 999999999
    mut best_mods := vector[int]()
    mut m := 0
    while m < 8:
        mut cand := vector[int]()
        mut cand_func := vector[int]()
        mut p := 0
        while p < total_mods:
            cand.push(base_mods[p])
            cand_func.push(is_func[p])
            p += 1
        mut r := 0
        while r < sz:
            mut c := 0
            while c < sz:
                idx := r * sz + c
                if cand_func[idx] == 0:
                    cand[idx] = cand[idx] ^ mask_bit(m, r, c)
                c += 1
            r += 1
        write_format_bits(&cand, &cand_func, sz, ec, m)
        sc := penalty_score(cand, sz)
        if sc < best_score:
            best_score = sc
            best_mask = m
            best_mods = cand
        m += 1

    return QrCode(
        version: version,
        size: sz,
        ec: ec,
        mask: best_mask,
        mode: mode_name,
        modules: best_mods,
        ok: true,
        error: ""
    )
