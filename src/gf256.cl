// GF(256) arithmetic and Reed-Solomon error correction for ISO/IEC 18004 QR Codes.
// Primitive polynomial: x^8 + x^4 + x^3 + x^2 + 1 (0x11d = 285).

model GfTable:
    exp: vector[int]
    log: vector[int]

fn gf_init() -> GfTable:
    mut exp := vector[int]()
    mut log := vector[int]()
    mut i := 0
    while i < 512:
        exp.push(0)
        i += 1
    i = 0
    while i < 256:
        log.push(0)
        i += 1

    mut x := 1
    i = 0
    while i < 255:
        exp[i] = x
        log[x] = i
        x = x << 1
        if (x & 256) != 0:
            x = x ^ 285
        i += 1
    i = 255
    while i < 512:
        exp[i] = exp[i - 255]
        i += 1
    return GfTable(exp: exp, log: log)

fn gf_mul(t: GfTable, a: int, b: int) -> int:
    if a == 0 or b == 0:
        return 0
    return t.exp[t.log[a] + t.log[b]]

// Multiply two polynomials in GF(256) (highest-degree first: coeffs[0] * x^k + ...)
fn gf_poly_mul(t: GfTable, p: vector[int], q: vector[int]) -> vector[int]:
    mut res := vector[int]()
    mut k := 0
    total := len(p) + len(q) - 1
    while k < total:
        res.push(0)
        k += 1
    mut i := 0
    while i < len(p):
        mut j := 0
        while j < len(q):
            res[i + j] = res[i + j] ^ gf_mul(t, p[i], q[j])
            j += 1
        i += 1
    return res

// Build Reed-Solomon generator polynomial of degree nsym:
// g(x) = prod_{i=0..nsym-1} (x - alpha^i)
fn rs_generator_poly(t: GfTable, nsym: int) -> vector[int]:
    mut g := vector[int]()
    g.push(1)
    mut i := 0
    while i < nsym:
        mut factor := vector[int]()
        factor.push(1)
        factor.push(t.exp[i])
        g = gf_poly_mul(t, g, factor)
        i += 1
    return g

// Compute nsym Reed-Solomon error correction codewords for data bytes.
fn rs_encode(t: GfTable, data: vector[int], nsym: int) -> vector[int]:
    gen := rs_generator_poly(t, nsym)
    mut rem := vector[int]()
    mut i := 0
    while i < nsym:
        rem.push(0)
        i += 1
    i = 0
    while i < len(data):
        factor := data[i] ^ rem[0]
        // Shift rem left by 1
        mut j := 0
        while j < nsym - 1:
            rem[j] = rem[j + 1]
            j += 1
        rem[nsym - 1] = 0
        if factor != 0:
            j = 0
            while j < nsym:
                rem[j] = rem[j] ^ gf_mul(t, gen[j + 1], factor)
                j += 1
        i += 1
    return rem
