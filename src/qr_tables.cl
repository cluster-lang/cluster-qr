// ISO/IEC 18004 QR Code tables: EC block specs (V1-V40), alignment centers, BCH format/version info.
// EC levels: 0=L (~7%), 1=M (~15%), 2=Q (~25%), 3=H (~30%).

model EcSpec:
    ec_per_block: int
    g1_blocks: int
    g1_data: int
    g2_blocks: int
    g2_data: int
    total_data: int

// Returns [ec_per_block, g1_blocks, g1_data, g2_blocks, g2_data] for version 1..40, ec 0..3.
fn qr_ec_spec(version: int, ec: int) -> EcSpec:
    // Flat tables indexed by (version - 1) * 4 + ec
    ec_pb := [
        // V1: L, M, Q, H
        7, 10, 13, 17,
        // V2
        10, 16, 22, 28,
        // V3
        15, 26, 18, 22,
        // V4
        20, 18, 26, 16,
        // V5
        26, 24, 18, 22,
        // V6
        18, 16, 24, 28,
        // V7
        20, 18, 18, 26,
        // V8
        24, 22, 22, 26,
        // V9
        30, 22, 20, 24,
        // V10
        18, 26, 24, 28,
        // V11
        20, 30, 28, 24,
        // V12
        24, 22, 26, 28,
        // V13
        26, 22, 24, 22,
        // V14
        30, 24, 20, 24,
        // V15
        22, 24, 30, 24,
        // V16
        24, 28, 24, 30,
        // V17
        28, 28, 28, 28,
        // V18
        30, 26, 28, 28,
        // V19
        28, 26, 26, 26,
        // V20
        28, 26, 30, 28,
        // V21
        28, 26, 28, 30,
        // V22
        28, 28, 30, 24,
        // V23
        30, 28, 30, 30,
        // V24
        30, 28, 30, 30,
        // V25
        26, 28, 30, 30,
        // V26
        28, 28, 28, 30,
        // V27
        30, 28, 30, 30,
        // V28
        30, 28, 30, 30,
        // V29
        30, 28, 30, 30,
        // V30
        30, 28, 30, 30,
        // V31
        30, 28, 30, 30,
        // V32
        30, 28, 30, 30,
        // V33
        30, 28, 30, 30,
        // V34
        30, 28, 30, 30,
        // V35
        30, 28, 30, 30,
        // V36
        30, 28, 30, 30,
        // V37
        30, 28, 30, 30,
        // V38
        30, 28, 30, 30,
        // V39
        30, 28, 30, 30,
        // V40
        30, 28, 30, 30
    ]

    g1_blk := [
        // V1
        1, 1, 1, 1,
        // V2
        1, 1, 1, 1,
        // V3
        1, 1, 2, 2,
        // V4
        1, 2, 2, 4,
        // V5
        1, 2, 2, 2,
        // V6
        2, 4, 4, 4,
        // V7
        2, 4, 2, 4,
        // V8
        2, 2, 4, 4,
        // V9
        2, 3, 4, 4,
        // V10
        2, 4, 6, 6,
        // V11
        4, 1, 4, 3,
        // V12
        2, 6, 4, 7,
        // V13
        4, 8, 8, 12,
        // V14
        3, 4, 11, 11,
        // V15
        5, 5, 5, 11,
        // V16
        5, 7, 15, 3,
        // V17
        1, 10, 1, 2,
        // V18
        5, 9, 17, 2,
        // V19
        3, 3, 17, 9,
        // V20
        3, 3, 15, 15,
        // V21
        4, 17, 17, 19,
        // V22
        2, 17, 7, 34,
        // V23
        4, 4, 11, 16,
        // V24
        6, 6, 11, 30,
        // V25
        8, 8, 7, 22,
        // V26
        10, 19, 28, 33,
        // V27
        8, 22, 8, 12,
        // V28
        3, 3, 4, 11,
        // V29
        7, 21, 1, 19,
        // V30
        5, 19, 15, 23,
        // V31
        13, 2, 42, 23,
        // V32
        17, 10, 10, 19,
        // V33
        17, 14, 29, 11,
        // V34
        13, 14, 44, 59,
        // V35
        12, 12, 39, 22,
        // V36
        6, 6, 46, 2,
        // V37
        17, 29, 49, 24,
        // V38
        4, 13, 48, 42,
        // V39
        20, 40, 43, 10,
        // V40
        19, 18, 34, 20
    ]

    g1_d := [
        // V1
        19, 16, 13, 9,
        // V2
        34, 28, 22, 16,
        // V3
        55, 44, 17, 13,
        // V4
        80, 32, 24, 9,
        // V5
        108, 43, 15, 11,
        // V6
        68, 27, 19, 15,
        // V7
        78, 31, 14, 13,
        // V8
        97, 38, 18, 14,
        // V9
        116, 36, 16, 12,
        // V10
        68, 43, 19, 15,
        // V11
        81, 50, 22, 12,
        // V12
        92, 36, 20, 14,
        // V13
        107, 37, 20, 11,
        // V14
        115, 40, 16, 12,
        // V15
        87, 41, 24, 12,
        // V16
        98, 45, 19, 15,
        // V17
        107, 46, 22, 14,
        // V18
        120, 43, 22, 14,
        // V19
        113, 44, 21, 13,
        // V20
        107, 41, 24, 15,
        // V21
        116, 42, 22, 16,
        // V22
        111, 46, 24, 13,
        // V23
        121, 47, 24, 15,
        // V24
        117, 45, 24, 16,
        // V25
        106, 47, 24, 15,
        // V26
        114, 46, 22, 16,
        // V27
        122, 45, 23, 15,
        // V28
        117, 45, 24, 15,
        // V29
        116, 45, 23, 15,
        // V30
        115, 47, 24, 15,
        // V31
        115, 46, 24, 15,
        // V32
        115, 46, 24, 15,
        // V33
        115, 46, 24, 15,
        // V34
        115, 46, 24, 16,
        // V35
        121, 47, 24, 15,
        // V36
        121, 47, 24, 15,
        // V37
        122, 46, 24, 15,
        // V38
        122, 46, 24, 15,
        // V39
        117, 47, 24, 15,
        // V40
        118, 47, 24, 15
    ]

    g2_blk := [
        // V1..V4
        0, 0, 0, 0,
        0, 0, 0, 0,
        0, 0, 0, 0,
        0, 0, 0, 0,
        // V5
        0, 0, 2, 2,
        // V6
        0, 0, 0, 0,
        // V7
        0, 0, 4, 1,
        // V8
        0, 2, 2, 2,
        // V9
        0, 2, 4, 4,
        // V10
        2, 1, 2, 2,
        // V11
        0, 4, 4, 8,
        // V12
        2, 2, 6, 4,
        // V13
        0, 1, 4, 4,
        // V14
        1, 5, 5, 5,
        // V15
        1, 5, 7, 7,
        // V16
        1, 3, 2, 13,
        // V17
        5, 1, 15, 17,
        // V18
        1, 4, 1, 19,
        // V19
        4, 11, 4, 16,
        // V20
        5, 13, 5, 10,
        // V21
        4, 0, 6, 6,
        // V22
        7, 0, 16, 0,
        // V23
        5, 14, 14, 14,
        // V24
        4, 14, 16, 2,
        // V25
        4, 13, 22, 13,
        // V26
        2, 4, 6, 4,
        // V27
        4, 3, 26, 28,
        // V28
        10, 23, 31, 31,
        // V29
        7, 7, 37, 26,
        // V30
        10, 10, 25, 25,
        // V31
        3, 29, 1, 28,
        // V32
        0, 23, 35, 35,
        // V33
        1, 21, 19, 46,
        // V34
        6, 23, 7, 1,
        // V35
        7, 26, 14, 41,
        // V36
        14, 34, 10, 64,
        // V37
        4, 14, 10, 46,
        // V38
        18, 32, 14, 32,
        // V39
        6, 7, 22, 67,
        // V40
        6, 31, 34, 61
    ]

    g2_d := [
        // V1..V4
        0, 0, 0, 0,
        0, 0, 0, 0,
        0, 0, 0, 0,
        0, 0, 0, 0,
        // V5
        0, 0, 16, 12,
        // V6
        0, 0, 0, 0,
        // V7
        0, 0, 15, 14,
        // V8
        0, 39, 19, 15,
        // V9
        0, 37, 17, 13,
        // V10
        69, 44, 20, 16,
        // V11
        0, 51, 23, 13,
        // V12
        93, 37, 21, 15,
        // V13
        0, 38, 21, 12,
        // V14
        116, 41, 17, 13,
        // V15
        88, 42, 25, 13,
        // V16
        99, 46, 20, 16,
        // V17
        108, 47, 23, 15,
        // V18
        121, 44, 23, 15,
        // V19
        114, 45, 22, 14,
        // V20
        108, 42, 25, 16,
        // V21
        117, 0, 23, 17,
        // V22
        112, 0, 25, 0,
        // V23
        122, 48, 25, 16,
        // V24
        118, 46, 25, 17,
        // V25
        107, 48, 25, 16,
        // V26
        115, 47, 23, 17,
        // V27
        123, 46, 24, 16,
        // V28
        118, 46, 25, 16,
        // V29
        117, 46, 24, 16,
        // V30
        116, 48, 25, 16,
        // V31
        116, 47, 25, 16,
        // V32
        0, 47, 25, 16,
        // V33
        116, 47, 25, 16,
        // V34
        116, 47, 25, 17,
        // V35
        122, 48, 25, 16,
        // V36
        122, 48, 25, 16,
        // V37
        123, 47, 25, 16,
        // V38
        123, 47, 25, 16,
        // V39
        118, 48, 25, 16,
        // V40
        119, 48, 25, 16
    ]

    idx := (version - 1) * 4 + ec
    epb := ec_pb[idx]
    b1 := g1_blk[idx]
    d1 := g1_d[idx]
    b2 := g2_blk[idx]
    d2 := g2_d[idx]
    return EcSpec(
        ec_per_block: epb,
        g1_blocks: b1,
        g1_data: d1,
        g2_blocks: b2,
        g2_data: d2,
        total_data: b1 * d1 + b2 * d2
    )

// Alignment pattern center coordinates for version 1..40.
fn qr_alignment_centers(version: int) -> vector[int]:
    mut out := vector[int]()
    if version <= 1:
        return out
    num_pos := (version / 7) + 2
    first := 6
    last := version * 4 + 10
    if num_pos == 2:
        out.push(first)
        out.push(last)
        return out
    // Step is rounded up to even integer
    // Exact ISO 18004 formula: step = ((last - first) * 2 + (num_pos - 1) * 2 - 1) / ((num_pos - 1) * 2) * 2
    //Wait: V32 has 138-6=132 / 5 = 26.4 -> 26? Let's use exact ISO 18004 rule:
    // step = (last - first) / (num_pos - 1), rounded to nearest even? No, rounded up to even EXCEPT V32?
    // Actually: step = ((version * 4 + 4 + (num_pos - 1)) / (num_pos - 1)) -- let's use exact lookup for step or table!
    steps := [
        0, 0, 16, 18, 20, 22, 24,
        16, 18, 20, 22, 24, 26, 28,
        20, 22, 24, 24, 26, 28, 28,
        22, 24, 24, 26, 26, 28, 28,
        24, 24, 26, 26, 26, 28, 28,
        24, 26, 26, 26, 28, 28
    ]
    step := steps[version]
    out.push(first)
    mut pos := last
    mut rev := vector[int]()
    mut k := 0
    while k < num_pos - 1:
        rev.push(pos)
        pos -= step
        k += 1
    mut j := len(rev) - 1
    while j >= 0:
        out.push(rev[j])
        j -= 1
    return out

// Number of remainder bits after all codewords for version 1..40.
fn qr_remainder_bits(version: int) -> int:
    if version == 1:
        return 0
    if version >= 2 and version <= 6:
        return 7
    if version >= 7 and version <= 13:
        return 0
    if version >= 14 and version <= 20:
        return 3
    if version >= 21 and version <= 27:
        return 4
    if version >= 28 and version <= 34:
        return 3
    return 0

// 15-bit BCH format info for ec (0=L,1=M,2=Q,3=H) and mask (0..7).
fn qr_format_info(ec: int, mask: int) -> int:
    // ISO 18004 EC indicator bits: L=01, M=00, Q=11, H=10
    mut ec_bits := 1
    if ec == 1:
        ec_bits = 0
    elif ec == 2:
        ec_bits = 3
    elif ec == 3:
        ec_bits = 2
    data := (ec_bits << 3) | mask
    mut rem := data << 10
    // Generator: 10100110111 (0x537 = 1335)
    mut i := 14
    while i >= 10:
        if (rem & (1 << i)) != 0:
            rem = rem ^ (1335 << (i - 10))
        i -= 1
    raw := (data << 10) | rem
    // XOR mask: 101010000010010 (0x5412 = 21522)
    return raw ^ 21522

// 18-bit BCH version info for version 7..40.
fn qr_version_info(version: int) -> int:
    mut rem := version << 12
    // Generator: 1111100100101 (0x1f25 = 7973)
    mut i := 17
    while i >= 12:
        if (rem & (1 << i)) != 0:
            rem = rem ^ (7973 << (i - 12))
        i -= 1
    return (version << 12) | rem
