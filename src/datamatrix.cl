// Pure-Cluster ISO/IEC 16022 DataMatrix ECC 200 Encoder (10x10..48x48, up to 174 codewords).

import std.strings
import src.binbuf

model DataMatrix:
    size: int
    modules: vector[int]
    ok: bool
    error: string

fn dm_gf_init(poly: int) -> vector[int]:
    // Returns 512 exp + 256 log packed into 768 ints
    mut tbl := vector[int]()
    mut i := 0
    while i < 768:
        tbl.push(0)
        i += 1
    mut x := 1
    i = 0
    while i < 255:
        tbl[i] = x
        tbl[512 + x] = i
        x = x << 1
        if (x & 256) != 0:
            x = x ^ poly
        i += 1
    i = 255
    while i < 512:
        tbl[i] = tbl[i - 255]
        i += 1
    return tbl

fn dm_gf_mul(tbl: vector[int], a: int, b: int) -> int:
    if a == 0 or b == 0:
        return 0
    return tbl[tbl[512 + a] + tbl[512 + b]]

fn dm_rs_encode(data: vector[int], nsym: int) -> vector[int]:
    tbl := dm_gf_init(301) // 0x12D
    mut gen := vector[int]()
    mut i := 0
    while i <= nsym:
        gen.push(0)
        i += 1
    gen[0] = 1
    i = 1
    while i <= nsym:
        gen[i] = 1
        mut j := i - 1
        while j >= 1:
            gen[j] = gen[j] ^ dm_gf_mul(tbl, gen[j - 1], tbl[i])
            j -= 1
        gen[0] = dm_gf_mul(tbl, gen[0], tbl[i])
        i += 1

    // Note: gen is reversed here vs gf256.cl; standard ECC200 shift register
    mut ecc := vector[int]()
    i = 0
    while i < nsym:
        ecc.push(0)
        i += 1
    i = 0
    while i < len(data):
        k := ecc[nsym - 1] ^ data[i]
        mut j := nsym - 1
        while j >= 1:
            ecc[j] = ecc[j - 1] ^ dm_gf_mul(tbl, gen[j], k)
            j -= 1
        ecc[0] = dm_gf_mul(tbl, gen[0], k)
        i += 1

    // Reverse ecc so ecc[0] is highest degree
    mut out := vector[int]()
    i = nsym - 1
    while i >= 0:
        out.push(ecc[i])
        i -= 1
    return out

fn dm_place_bit(&grid: vector[int], rows: int, cols: int, r: int, c: int, cw: int, bit_idx: int):
    mut rr := r
    mut cc := c
    if rr < 0:
        rr += rows
        cc += 4 - ((rows + 4) % 8)
    if cc < 0:
        cc += cols
        rr += 4 - ((cols + 4) % 8)
    grid[rr * cols + cc] = (cw >> (7 - bit_idx)) & 1

fn dm_utah(&grid: vector[int], rows: int, cols: int, r: int, c: int, cw: int):
    dm_place_bit(&grid, rows, cols, r - 2, c - 2, cw, 0)
    dm_place_bit(&grid, rows, cols, r - 2, c - 1, cw, 1)
    dm_place_bit(&grid, rows, cols, r - 1, c - 2, cw, 2)
    dm_place_bit(&grid, rows, cols, r - 1, c - 1, cw, 3)
    dm_place_bit(&grid, rows, cols, r - 1, c, cw, 4)
    dm_place_bit(&grid, rows, cols, r, c - 2, cw, 5)
    dm_place_bit(&grid, rows, cols, r, c - 1, cw, 6)
    dm_place_bit(&grid, rows, cols, r, c, cw, 7)

fn dm_corner1(&grid: vector[int], rows: int, cols: int, cw: int):
    dm_place_bit(&grid, rows, cols, rows - 1, 0, cw, 0)
    dm_place_bit(&grid, rows, cols, rows - 1, 1, cw, 1)
    dm_place_bit(&grid, rows, cols, rows - 1, 2, cw, 2)
    dm_place_bit(&grid, rows, cols, 0, cols - 2, cw, 3)
    dm_place_bit(&grid, rows, cols, 0, cols - 1, cw, 4)
    dm_place_bit(&grid, rows, cols, 1, cols - 1, cw, 5)
    dm_place_bit(&grid, rows, cols, 2, cols - 1, cw, 6)
    dm_place_bit(&grid, rows, cols, 3, cols - 1, cw, 7)

fn dm_corner2(&grid: vector[int], rows: int, cols: int, cw: int):
    dm_place_bit(&grid, rows, cols, rows - 3, 0, cw, 0)
    dm_place_bit(&grid, rows, cols, rows - 2, 0, cw, 1)
    dm_place_bit(&grid, rows, cols, rows - 1, 0, cw, 2)
    dm_place_bit(&grid, rows, cols, 0, cols - 4, cw, 3)
    dm_place_bit(&grid, rows, cols, 0, cols - 3, cw, 4)
    dm_place_bit(&grid, rows, cols, 0, cols - 2, cw, 5)
    dm_place_bit(&grid, rows, cols, 0, cols - 1, cw, 6)
    dm_place_bit(&grid, rows, cols, 1, cols - 1, cw, 7)

fn dm_corner3(&grid: vector[int], rows: int, cols: int, cw: int):
    dm_place_bit(&grid, rows, cols, rows - 3, 0, cw, 0)
    dm_place_bit(&grid, rows, cols, rows - 2, 0, cw, 1)
    dm_place_bit(&grid, rows, cols, rows - 1, 0, cw, 2)
    dm_place_bit(&grid, rows, cols, 0, cols - 2, cw, 3)
    dm_place_bit(&grid, rows, cols, 0, cols - 1, cw, 4)
    dm_place_bit(&grid, rows, cols, 1, cols - 1, cw, 5)
    dm_place_bit(&grid, rows, cols, 2, cols - 1, cw, 6)
    dm_place_bit(&grid, rows, cols, 3, cols - 1, cw, 7)

fn dm_corner4(&grid: vector[int], rows: int, cols: int, cw: int):
    dm_place_bit(&grid, rows, cols, rows - 1, 0, cw, 0)
    dm_place_bit(&grid, rows, cols, rows - 1, cols - 1, cw, 1)
    dm_place_bit(&grid, rows, cols, 0, cols - 3, cw, 2)
    dm_place_bit(&grid, rows, cols, 0, cols - 2, cw, 3)
    dm_place_bit(&grid, rows, cols, 0, cols - 1, cw, 4)
    dm_place_bit(&grid, rows, cols, 1, cols - 3, cw, 5)
    dm_place_bit(&grid, rows, cols, 1, cols - 2, cw, 6)
    dm_place_bit(&grid, rows, cols, 1, cols - 1, cw, 7)

fn encode_datamatrix(text: string) -> DataMatrix:
    n := str_len(text)
    if n == 0:
        return DataMatrix(size: 0, modules: vector[int](), ok: false, error: "DataMatrix input is empty")

    // Encode ASCII / pairs of digits
    mut data := vector[int]()
    mut i := 0
    while i < n:
        c := str_byte(text, i)
        if c >= 48 and c <= 57 and i + 1 < n:
            c2 := str_byte(text, i + 1)
            if c2 >= 48 and c2 <= 57:
                data.push((c - 48) * 10 + (c2 - 48) + 130)
                i += 2
                continue
        if c <= 127:
            data.push(c + 1)
        else:
            data.push(235)
            data.push(c - 127)
        i += 1

    // Single-block square sizes: (symbol_sz, regions_per_side, data_cap, ecc_cnt)
    sym_sz := [10, 12, 14, 16, 18, 20, 22, 24, 26, 32, 36, 40, 44, 48]
    reg_n  := [ 1,  1,  1,  1,  1,  1,  1,  1,  1,  2,  2,  2,  2,  2]
    d_cap  := [ 3,  5,  8, 12, 18, 22, 30, 36, 44, 62, 86, 114, 144, 174]
    e_cnt  := [ 5,  7, 10, 12, 14, 18, 20, 24, 28, 36, 42, 48, 56, 68]

    mut chosen := -1
    mut s := 0
    while s < len(sym_sz):
        if len(data) <= d_cap[s]:
            chosen = s
            break
        s += 1

    if chosen < 0:
        return DataMatrix(size: 0, modules: vector[int](), ok: false, error: "Payload exceeds 174-codeword DataMatrix limit")

    sz := sym_sz[chosen]
    regs := reg_n[chosen]
    cap := d_cap[chosen]
    ecc_n := e_cnt[chosen]

    // Pad to cap
    if len(data) < cap:
        data.push(129)
    while len(data) < cap:
        pos := len(data) + 1
        r253 := ((149 * pos) % 253) + 1
        mut pad_v := 129 + r253
        if pad_v > 254:
            pad_v -= 254
        data.push(pad_v)

    ecc := dm_rs_encode(data, ecc_n)
    mut stream := vector[int]()
    i = 0
    while i < len(data):
        stream.push(data[i])
        i += 1
    i = 0
    while i < len(ecc):
        stream.push(ecc[i])
        i += 1

    // Placement grid (mapping area excludes finder borders)
    map_rows := sz - 2 * regs
    map_cols := sz - 2 * regs
    mut grid := vector[int]()
    i = 0
    while i < map_rows * map_cols:
        grid.push(-1)
        i += 1

    mut cw_idx := 0
    mut row := 4
    mut col := 0
    while row < map_rows or col < map_cols:
        if row == map_rows and col == 0 and cw_idx < len(stream):
            dm_corner1(&grid, map_rows, map_cols, stream[cw_idx])
            cw_idx += 1
        if row == map_rows - 2 and col == 0 and (map_cols % 4) != 0 and cw_idx < len(stream):
            dm_corner2(&grid, map_rows, map_cols, stream[cw_idx])
            cw_idx += 1
        if row == map_rows - 2 and col == 0 and (map_cols % 8) == 4 and cw_idx < len(stream):
            dm_corner3(&grid, map_rows, map_cols, stream[cw_idx])
            cw_idx += 1
        if row == map_rows + 4 and col == 2 and (map_cols % 8) == 0 and cw_idx < len(stream):
            dm_corner4(&grid, map_rows, map_cols, stream[cw_idx])
            cw_idx += 1

        while true:
            if row < map_rows and col >= 0 and grid[row * map_cols + col] < 0 and cw_idx < len(stream):
                dm_utah(&grid, map_rows, map_cols, row, col, stream[cw_idx])
                cw_idx += 1
            row -= 2
            col += 2
            if row < 0 or col >= map_cols:
                break
        row += 1
        col += 3

        while true:
            if row >= 0 and col < map_cols and grid[row * map_cols + col] < 0 and cw_idx < len(stream):
                dm_utah(&grid, map_rows, map_cols, row, col, stream[cw_idx])
                cw_idx += 1
            row += 2
            col -= 2
            if row >= map_rows or col < 0:
                break
        row += 3
        col += 1

    // Fixed corner pattern if bottom-right untouched
    if grid[(map_rows - 1) * map_cols + (map_cols - 1)] < 0:
        grid[(map_rows - 1) * map_cols + (map_cols - 1)] = 1
        grid[(map_rows - 2) * map_cols + (map_cols - 2)] = 1

    // Assemble full sz x sz matrix with L-finder & alternating clock borders per region
    reg_sz := sz / regs
    mut mods := vector[int]()
    i = 0
    while i < sz * sz:
        mods.push(0)
        i += 1

    mut mr := 0
    mut sr := 0
    while sr < sz:
        lr := sr % reg_sz
        if lr == 0:
            // Top alternating clock track (0,1,0,1...)
            mut sc := 0
            while sc < sz:
                mods[sr * sz + sc] = if (sc % 2) == 0: 1 else: 0
                sc += 1
        elif lr == reg_sz - 1:
            // Bottom solid bar
            mut sc := 0
            while sc < sz:
                mods[sr * sz + sc] = 1
                sc += 1
        else:
            mut mc := 0
            mut sc := 0
            while sc < sz:
                lc := sc % reg_sz
                if lc == 0:
                    mods[sr * sz + sc] = 1
                elif lc == reg_sz - 1:
                    mods[sr * sz + sc] = if (sr % 2) == 0: 1 else: 0
                else:
                    v := grid[mr * map_cols + mc]
                    mods[sr * sz + sc] = if v == 1: 1 else: 0
                    mc += 1
                sc += 1
            mr += 1
        sr += 1

    return DataMatrix(size: sz, modules: mods, ok: true, error: "")
