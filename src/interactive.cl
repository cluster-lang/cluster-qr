// Interactive Wizard Mode for cluster-qr (launched when run with no arguments).

import std.sysutil
import std.strings
import src.options
import src.batch

fn qr_read_line() -> string:
    one := mem_alloc(2)
    mut out := ""
    mut done := false
    while !done:
        n := sys_posix_read(0, one, 1)
        if n <= 0:
            done = true
        else:
            b := ptr_read_u8(one)
            if b == 10:
                done = true
            elif b != 13:
                out = out + chr(b)
    mem_free(one)
    return trim_ws(out)

fn qr_prompt(msg: string) -> string:
    print(msg)
    return qr_read_line()

fn interactive_options() -> QrOptions:
    mut opt := default_options()
    println("cluster-qr — Pure-Cluster QR Code & Barcode Generator")
    println("-----------------------------------------------------")
    t_in := qr_prompt("Type [qr / code128 / ean13] (default: qr): ")
    if str_len(t_in) > 0:
        opt.code_type = str_lower_ascii(t_in)

    payload := qr_prompt("Text / URL / digits to encode: ")
    if str_len(payload) == 0:
        opt.ok = false
        opt.error = "No input provided."
        return opt
    opt.text = payload

    if opt.code_type == "qr":
        ec_in := qr_prompt("Error correction [L / M / Q / H] (default: M): ")
        if str_len(ec_in) > 0:
            ec_v := parse_ec_level(ec_in)
            if ec_v >= 0:
                opt.ec = ec_v
                opt.ec_str = ec_in

    fmt_in := qr_prompt("Output format [svg / png / webp / ascii] (default: svg): ")
    mut fmt := "svg"
    if str_len(fmt_in) > 0:
        fmt = str_lower_ascii(fmt_in)
    opt.format = fmt

    if fmt != "ascii":
        def_name := if opt.code_type == "qr": ("qr." + fmt) else: (opt.code_type + "." + fmt)
        out_in := qr_prompt("Output file path (default: " + def_name + "): ")
        opt.out_path = if str_len(out_in) > 0: out_in else: def_name

    if opt.code_type == "qr":
        opt.scale = 10
    else:
        opt.scale = 3
        opt.margin = 10
    return opt
