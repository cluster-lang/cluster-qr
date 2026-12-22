// CLI Options Parser for cluster-qr.

import std.sysutil
import std.strings
import src.binbuf
import src.presets

model QrOptions:
    text: string
    out_path: string
    code_type: string
    format: string
    ec_str: string
    ec: int
    ec_set: bool
    logo_path: string
    version: int
    scale: int
    margin: int
    margin_set: bool
    bar_height: int
    fg: string
    bg: string
    rounded: bool
    style: string
    eye_style: string
    grad2: string
    frame: string
    data_uri: bool
    verify: bool
    decode_path: string
    use_stdin: bool
    sheet_size: string
    sheet_cols: int
    sheet_rows: int
    invert: bool
    no_label: bool
    batch_csv: string
    out_dir: string
    json_out: bool
    quiet: bool
    show_help: bool
    show_version: bool
    ok: bool
    error: string

fn str_lower_ascii(s: string) -> string:
    mut out := ""
    n := str_len(s)
    mut i := 0
    while i < n:
        c := str_byte(s, i)
        if c >= 65 and c <= 90:
            out = out + chr(c + 32)
        else:
            out = out + str_slice(s, i, i + 1)
        i += 1
    return out

fn str_ends_with_ci(s: string, suf: string) -> bool:
    sl := str_len(s)
    fl := str_len(suf)
    if sl < fl:
        return false
    return str_lower_ascii(str_slice(s, sl - fl, sl)) == str_lower_ascii(suf)

fn parse_ec_level(s: string) -> int:
    u := str_lower_ascii(s)
    if u == "l" or u == "low":
        return 0
    if u == "m" or u == "medium":
        return 1
    if u == "q" or u == "quartile":
        return 2
    if u == "h" or u == "high":
        return 3
    return -1

fn infer_format(out_path: string, explicit_fmt: string) -> string:
    if str_len(explicit_fmt) > 0:
        f := str_lower_ascii(explicit_fmt)
        if f == "term" or f == "terminal" or f == "utf8":
            return "ascii"
        return f
    if str_ends_with_ci(out_path, ".svg"):
        return "svg"
    if str_ends_with_ci(out_path, ".png"):
        return "png"
    if str_ends_with_ci(out_path, ".webp"):
        return "webp"
    if str_ends_with_ci(out_path, ".pdf"):
        return "pdf"
    if str_ends_with_ci(out_path, ".txt"):
        return "ascii"
    if str_len(out_path) == 0:
        return "ascii"
    return "svg"

fn default_options() -> QrOptions:
    return QrOptions(
        text: "",
        out_path: "",
        code_type: "qr",
        format: "",
        ec_str: "M",
        ec: 1,
        ec_set: false,
        logo_path: "",
        version: 0,
        scale: 0,
        margin: 4,
        margin_set: false,
        bar_height: 80,
        fg: "#000000",
        bg: "#ffffff",
        rounded: false,
        style: "classic",
        eye_style: "square",
        grad2: "",
        frame: "",
        data_uri: false,
        verify: false,
        decode_path: "",
        use_stdin: false,
        sheet_size: "",
        sheet_cols: 3,
        sheet_rows: 5,
        invert: false,
        no_label: false,
        batch_csv: "",
        out_dir: "out",
        json_out: false,
        quiet: false,
        show_help: false,
        show_version: false,
        ok: true,
        error: ""
    )

fn parse_options() -> QrOptions:
    mut opt := default_options()
    argc := sys_argc()
    mut i := 0
    while i < argc:
        arg := sys_arg(i)
        if arg == "-h" or arg == "--help":
            opt.show_help = true
            return opt
        elif arg == "-V" or arg == "--version-info":
            opt.show_version = true
            return opt
        elif arg == "-o" or arg == "--output":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for " + arg
                return opt
            i += 1
            opt.out_path = sys_arg(i)
        elif arg == "-t" or arg == "--type":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for " + arg
                return opt
            i += 1
            opt.code_type = str_lower_ascii(sys_arg(i))
        elif arg == "-f" or arg == "--format":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for " + arg
                return opt
            i += 1
            opt.format = str_lower_ascii(sys_arg(i))
        elif arg == "-e" or arg == "--ec":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for " + arg
                return opt
            i += 1
            opt.ec_str = sys_arg(i)
            ec_v := parse_ec_level(opt.ec_str)
            if ec_v < 0:
                opt.ok = false
                opt.error = "Invalid --ec value (use L, M, Q, or H)"
                return opt
            opt.ec = ec_v
            opt.ec_set = true
        elif arg == "--logo":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing path for --logo"
                return opt
            i += 1
            opt.logo_path = sys_arg(i)
        elif arg == "--wifi":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing SSID,PASS[,WPA] for --wifi"
                return opt
            i += 1
            opt.text = preset_wifi(sys_arg(i))
        elif arg == "--upi":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing PA,PN[,AM[,TN]] for --upi"
                return opt
            i += 1
            opt.text = preset_upi(sys_arg(i))
        elif arg == "--vcard":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing NAME,PHONE[,EMAIL[,ORG]] for --vcard"
                return opt
            i += 1
            opt.text = preset_vcard(sys_arg(i))
        elif arg == "--email":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing TO[,SUBJECT[,BODY]] for --email"
                return opt
            i += 1
            opt.text = preset_email(sys_arg(i))
        elif arg == "--sms":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing NUMBER[,MSG] for --sms"
                return opt
            i += 1
            opt.text = preset_sms(sys_arg(i))
        elif arg == "--geo":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing LAT,LON for --geo"
                return opt
            i += 1
            opt.text = preset_geo(sys_arg(i))
        elif arg == "--event":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing SUMMARY,START[,END[,LOC]] for --event"
                return opt
            i += 1
            opt.text = preset_event(sys_arg(i))
        elif arg == "--whatsapp":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing NUMBER[,MSG] for --whatsapp"
                return opt
            i += 1
            opt.text = preset_whatsapp(sys_arg(i))
        elif arg == "--qr-version":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for --qr-version"
                return opt
            i += 1
            opt.version = int(sys_arg(i))
        elif arg == "-s" or arg == "--scale":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for " + arg
                return opt
            i += 1
            opt.scale = int(sys_arg(i))
        elif arg == "-m" or arg == "--margin":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for " + arg
                return opt
            i += 1
            opt.margin = int(sys_arg(i))
            opt.margin_set = true
        elif arg == "--height":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for --height"
                return opt
            i += 1
            opt.bar_height = int(sys_arg(i))
        elif arg == "--fg":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for --fg"
                return opt
            i += 1
            opt.fg = sys_arg(i)
        elif arg == "--bg":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for --bg"
                return opt
            i += 1
            opt.bg = sys_arg(i)
        elif arg == "--rounded":
            opt.rounded = true
            opt.style = "rounded"
        elif arg == "--style":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for --style (classic, rounded, dots, diamond)"
                return opt
            i += 1
            opt.style = str_lower_ascii(sys_arg(i))
        elif arg == "--eye-style":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for --eye-style (square, rounded, circle)"
                return opt
            i += 1
            opt.eye_style = str_lower_ascii(sys_arg(i))
        elif arg == "--data-uri":
            opt.data_uri = true
        elif arg == "--gradient":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing color(s) for --gradient (e.g. #2563eb,#9333ea)"
                return opt
            i += 1
            gs := sys_arg(i)
            gp := split_preset_fields(gs)
            if len(gp) >= 2:
                opt.fg = gp[0]
                opt.grad2 = gp[1]
            else:
                opt.grad2 = gs
        elif arg == "--frame":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing text for --frame"
                return opt
            i += 1
            opt.frame = sys_arg(i)
        elif arg == "--verify":
            opt.verify = true
        elif arg == "--decode":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing PNG path for --decode"
                return opt
            i += 1
            opt.decode_path = sys_arg(i)
        elif arg == "--stdin":
            opt.use_stdin = true
        elif arg == "--sheet":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing page size for --sheet (A4 or Letter)"
                return opt
            i += 1
            opt.sheet_size = str_lower_ascii(sys_arg(i))
        elif arg == "--cols":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for --cols"
                return opt
            i += 1
            opt.sheet_cols = int(sys_arg(i))
        elif arg == "--rows":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing value for --rows"
                return opt
            i += 1
            opt.sheet_rows = int(sys_arg(i))
        elif arg == "--ascii" or arg == "--terminal":
            opt.format = "ascii"
        elif arg == "--invert":
            opt.invert = true
        elif arg == "--no-label":
            opt.no_label = true
        elif arg == "--batch":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing CSV path for --batch"
                return opt
            i += 1
            opt.batch_csv = sys_arg(i)
        elif arg == "--out-dir":
            if i + 1 >= argc:
                opt.ok = false
                opt.error = "Missing directory for --out-dir"
                return opt
            i += 1
            opt.out_dir = sys_arg(i)
        elif arg == "--json":
            opt.json_out = true
        elif arg == "-q" or arg == "--quiet":
            opt.quiet = true
        elif str_len(arg) > 0 and str_byte(arg, 0) == 45:
            opt.ok = false
            opt.error = "Unknown flag: " + arg
            return opt
        else:
            if str_len(opt.text) == 0:
                opt.text = arg
            elif str_len(opt.out_path) == 0:
                opt.out_path = arg
            else:
                opt.ok = false
                opt.error = "Unexpected extra positional argument: " + arg
                return opt
        i += 1

    if opt.scale <= 0:
        if opt.code_type == "qr":
            opt.scale = 10
        else:
            opt.scale = 3
    if str_len(opt.logo_path) > 0 and !opt.ec_set:
        opt.ec = 3
        opt.ec_str = "H"
    if !opt.margin_set and opt.code_type != "qr":
        opt.margin = 10

    return opt
