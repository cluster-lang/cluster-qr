// Pure-Cluster 1D Barcode Encoders: Code 128 (Auto B/C) and EAN-13.

import std.strings
import src.binbuf

model Barcode1D:
    kind: string
    label: string
    bars: vector[int]
    width: int
    ok: bool
    error: string

fn push_widths(&bars: vector[int], pat: int):
    // pat encodes 6 widths (decimal digits) e.g. 212222 -> bar,space,bar,space,bar,space
    mut w := vector[int]()
    mut p := pat
    mut i := 0
    while i < 6:
        w.push(p % 10)
        p = p / 10
        i += 1
    // Reverse order (w[5] is first)
    mut dark := 1
    mut idx := 5
    while idx >= 0:
        cnt := w[idx]
        mut k := 0
        while k < cnt:
            bars.push(dark)
            k += 1
        dark = 1 - dark
        idx -= 1

fn code128_patterns() -> vector[int]:
    return [
        212222, 222122, 222221, 121223, 121322, 131222, 122213, 122312, 132212, 221213,
        221312, 231212, 112232, 122132, 122231, 113222, 123122, 123221, 223211, 221132,
        221231, 213212, 223112, 312131, 311222, 321122, 321221, 312212, 322112, 322211,
        212123, 212321, 232121, 111323, 131123, 131321, 112313, 132113, 132311, 211313,
        231113, 231311, 112133, 112331, 132131, 113123, 113321, 133121, 313121, 211331,
        231131, 213113, 213311, 213131, 311123, 311321, 331121, 312113, 312311, 332111,
        314111, 221411, 431111, 111224, 111422, 121124, 121421, 141122, 141221, 112214,
        112412, 122114, 122411, 142112, 142211, 241211, 221114, 413111, 241112, 134111,
        111242, 121142, 121241, 114212, 124112, 124211, 411212, 421112, 421211, 212141,
        214121, 412121, 111143, 111341, 131141, 114113, 114311, 411113, 411311, 113141,
        114131, 311141, 411131, 211412, 211214, 211232
    ]

fn count_digits_at(s: string, pos: int) -> int:
    n := str_len(s)
    mut i := pos
    while i < n:
        c := str_byte(s, i)
        if c < 48 or c > 57:
            break
        i += 1
    return i - pos

fn encode_code128(text: string) -> Barcode1D:
    n := str_len(text)
    if n == 0:
        return Barcode1D(kind: "code128", label: "", bars: vector[int](), width: 0, ok: false, error: "Code 128 input is empty")

    mut i := 0
    while i < n:
        c := str_byte(text, i)
        if c < 32 or c > 127:
            return Barcode1D(kind: "code128", label: text, bars: vector[int](), width: 0, ok: false, error: "Code 128 supports printable ASCII (32..127)")
        i += 1

    mut codes := vector[int]()
    // Choose Start C (105) if >= 4 leading digits (or >= 2 if total len == 2)
    lead_d := count_digits_at(text, 0)
    mut mode_c := (lead_d >= 4) or (lead_d == 2 and n == 2)
    if mode_c:
        codes.push(105)
    else:
        codes.push(104)

    i = 0
    while i < n:
        if mode_c:
            rem_d := count_digits_at(text, i)
            if rem_d >= 2:
                d0 := str_byte(text, i) - 48
                d1 := str_byte(text, i + 1) - 48
                codes.push(d0 * 10 + d1)
                i += 2
            else:
                // Switch to Code B (100)
                codes.push(100)
                mode_c = false
        else:
            rem_d := count_digits_at(text, i)
            if rem_d >= 4 and (rem_d % 2) == 0:
                // Switch to Code C (99)
                codes.push(99)
                mode_c = true
            elif rem_d >= 5:
                // Encode 1 char in B, then switch to C for even tail
                codes.push(str_byte(text, i) - 32)
                i += 1
                codes.push(99)
                mode_c = true
            else:
                codes.push(str_byte(text, i) - 32)
                i += 1

    mut checksum := codes[0]
    i = 1
    while i < len(codes):
        checksum += i * codes[i]
        i += 1
    codes.push(checksum % 103)

    pats := code128_patterns()
    mut bars := vector[int]()
    i = 0
    while i < len(codes):
        push_widths(&bars, pats[codes[i]])
        i += 1
    // Stop pattern: 2331112 (13 modules)
    push_widths(&bars, 233111)
    bars.push(1)
    bars.push(1)

    bw := len(bars)
    return Barcode1D(kind: "code128", label: text, bars: bars, width: bw, ok: true, error: "")

fn push_bits_7(&bars: vector[int], pat: int):
    mut i := 6
    while i >= 0:
        bars.push((pat >> i) & 1)
        i -= 1

fn encode_ean13(text: string) -> Barcode1D:
    n := str_len(text)
    if n != 12 and n != 13:
        return Barcode1D(kind: "ean13", label: text, bars: vector[int](), width: 0, ok: false, error: "EAN-13 requires 12 or 13 digits")

    mut digits := vector[int]()
    mut i := 0
    while i < n:
        c := str_byte(text, i)
        if c < 48 or c > 57:
            return Barcode1D(kind: "ean13", label: text, bars: vector[int](), width: 0, ok: false, error: "EAN-13 must contain only digits 0-9")
        digits.push(c - 48)
        i += 1

    // Compute check digit on first 12 digits
    mut sum := 0
    i = 0
    while i < 12:
        if (i % 2) == 0:
            sum += digits[i]
        else:
            sum += digits[i] * 3
        i += 1
    chk := (10 - (sum % 10)) % 10

    mut full_label := text
    if n == 12:
        digits.push(chk)
        full_label = text + str(chk)
    elif digits[12] != chk:
        return Barcode1D(kind: "ean13", label: text, bars: vector[int](), width: 0, ok: false, error: "EAN-13 check digit mismatch (expected " + str(chk) + ")")

    // L-codes, G-codes, R-codes (7-bit patterns)
    l_codes := [13, 25, 19, 61, 35, 49, 47, 59, 55, 11]
    g_codes := [39, 51, 27, 33, 29, 57, 5, 17, 9, 23]
    r_codes := [114, 102, 108, 66, 92, 78, 80, 68, 72, 116]
    // Parity for digits[1..6] indexed by digits[0]: 0=L, 1=G
    parities := [
        0, 0, 0, 0, 0, 0,
        0, 0, 1, 0, 1, 1,
        0, 0, 1, 1, 0, 1,
        0, 0, 1, 1, 1, 0,
        0, 1, 0, 0, 1, 1,
        0, 1, 1, 0, 0, 1,
        0, 1, 1, 1, 0, 0,
        0, 1, 0, 1, 0, 1,
        0, 1, 0, 1, 1, 0,
        0, 1, 1, 0, 1, 0
    ]

    mut bars := vector[int]()
    // Left guard: 101
    bars.push(1)
    bars.push(0)
    bars.push(1)

    p_off := digits[0] * 6
    i = 0
    while i < 6:
        d := digits[i + 1]
        if parities[p_off + i] == 0:
            push_bits_7(&bars, l_codes[d])
        else:
            push_bits_7(&bars, g_codes[d])
        i += 1

    // Center guard: 01010
    bars.push(0)
    bars.push(1)
    bars.push(0)
    bars.push(1)
    bars.push(0)

    i = 7
    while i < 13:
        push_bits_7(&bars, r_codes[digits[i]])
        i += 1

    // Right guard: 101
    bars.push(1)
    bars.push(0)
    bars.push(1)

    bw := len(bars)
    return Barcode1D(kind: "ean13", label: full_label, bars: bars, width: bw, ok: true, error: "")

fn encode_upca(text: string) -> Barcode1D:
    n := str_len(text)
    if n != 11 and n != 12:
        return Barcode1D(kind: "upca", label: text, bars: vector[int](), width: 0, ok: false, error: "UPC-A requires 11 or 12 digits")
    ean := encode_ean13("0" + text)
    if !ean.ok:
        return Barcode1D(kind: "upca", label: text, bars: vector[int](), width: 0, ok: false, error: ean.error)
    lbl := substring(ean.label, 1, 12)
    return Barcode1D(kind: "upca", label: lbl, bars: ean.bars, width: ean.width, ok: true, error: "")

fn code39_idx(ch: int) -> int:
    if ch >= 48 and ch <= 57:
        return ch - 48
    if ch >= 65 and ch <= 90:
        return ch - 65 + 10
    if ch >= 97 and ch <= 122:
        return ch - 97 + 10
    if ch == 45: return 36 // -
    if ch == 46: return 37 // .
    if ch == 32: return 38 // space
    if ch == 36: return 39 // $
    if ch == 47: return 40 // /
    if ch == 43: return 41 // +
    if ch == 37: return 42 // %
    if ch == 42: return 43 // *
    return -1

fn push_c39_char(&bars: vector[int], pat: int):
    // 9 digits of 1 (narrow) or 2 (wide) alternating bar/space starting with bar
    mut w := vector[int]()
    mut p := pat
    mut i := 0
    while i < 9:
        w.push(p % 10)
        p = p / 10
        i += 1
    mut dark := 1
    mut idx := 8
    while idx >= 0:
        cnt := w[idx]
        mut k := 0
        while k < cnt:
            bars.push(dark)
            k += 1
        dark = 1 - dark
        idx -= 1

fn encode_code39(text: string) -> Barcode1D:
    n := str_len(text)
    if n == 0:
        return Barcode1D(kind: "code39", label: "", bars: vector[int](), width: 0, ok: false, error: "Code 39 input is empty")
    // 44 patterns: 0-9, A-Z, -, ., space, $, /, +, %, *
    pats := [
        111221211, 211211112, 112211112, 212211111, 111221112,
        211221111, 112221111, 111211212, 211211211, 112211211,
        211112112, 112112112, 212112111, 111122112, 211122111,
        112122111, 111112212, 211112211, 112112211, 111122211,
        211111122, 112111122, 212111121, 111121122, 211121121,
        112121121, 111111222, 211111221, 112111221, 111121221,
        221111112, 122111112, 222111111, 121121112, 221121111,
        122121111, 121111212, 221111211, 122111211, 121212111,
        121211121, 121112121, 111212121, 121121211
    ]
    mut bars := vector[int]()
    // Start '*' (43) + inter-char narrow space
    push_c39_char(&bars, pats[43])
    bars.push(0)
    mut i := 0
    while i < n:
        c := str_byte(text, i)
        idx := code39_idx(c)
        if idx < 0 or idx == 43:
            return Barcode1D(kind: "code39", label: text, bars: vector[int](), width: 0, ok: false, error: "Code 39 supports 0-9, A-Z, -. $/+%")
        push_c39_char(&bars, pats[idx])
        bars.push(0)
        i += 1
    push_c39_char(&bars, pats[43])
    bw := len(bars)
    return Barcode1D(kind: "code39", label: text, bars: bars, width: bw, ok: true, error: "")
