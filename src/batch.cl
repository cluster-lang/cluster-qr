// Batch CSV Generator for cluster-qr.
// CSV format: text,filename[,type[,ec]] (header row "text,..." is auto-skipped)

import std.sysutil
import std.strings
import src.binbuf
import src.options
import src.engine
import src.qr_encode
import src.barcode
import src.datamatrix
import src.render_pdf

fn read_text_file(path: string) -> string:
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

fn split_csv_row(line: string) -> vector[string]:
    mut cols := vector[string]()
    n := str_len(line)
    mut cur := ""
    mut in_quotes := false
    mut i := 0
    while i < n:
        c := str_byte(line, i)
        if in_quotes:
            if c == 34:
                if i + 1 < n and str_byte(line, i + 1) == 34:
                    cur = cur + "\""
                    i += 1
                else:
                    in_quotes = false
            else:
                cur = cur + str_slice(line, i, i + 1)
        else:
            if c == 34:
                in_quotes = true
            elif c == 44:
                cols.push(cur)
                cur = ""
            elif c != 13:
                cur = cur + str_slice(line, i, i + 1)
        i += 1
    cols.push(cur)
    return cols

fn trim_ws(s: string) -> string:
    n := str_len(s)
    mut a := 0
    while a < n:
        c := str_byte(s, a)
        if c != 32 and c != 9 and c != 13 and c != 10:
            break
        a += 1
    mut b := n
    while b > a:
        c := str_byte(s, b - 1)
        if c != 32 and c != 9 and c != 13 and c != 10:
            break
        b -= 1
    return str_slice(s, a, b)

fn ensure_dir(dir_path: string):
    if str_len(dir_path) == 0:
        return
    // Create nested directories segment by segment
    n := str_len(dir_path)
    mut i := 1
    while i <= n:
        if i == n or str_byte(dir_path, i) == 47:
            sub := str_slice(dir_path, 0, i)
            if str_len(sub) > 0:
                mkdir(str_cstr(sub), 493)
        i += 1

fn run_batch(base_opt: QrOptions) -> int:
    t0 := sys_mono_ms()
    content := read_text_file(base_opt.batch_csv)
    if str_len(content) == 0:
        if base_opt.json_out:
            println("{\"ok\":false,\"error\":\"Cannot read CSV or file is empty: " + base_opt.batch_csv + "\"}")
        else:
            println("Error: cannot read CSV or file is empty: " + base_opt.batch_csv)
        return 1

    is_sheet := str_len(base_opt.sheet_size) > 0
    saved_out_path := base_opt.out_path
    saved_out_dir := base_opt.out_dir
    if !is_sheet:
        ensure_dir(saved_out_dir)
    fmt := if str_len(base_opt.format) > 0: base_opt.format else: "svg"

    mut total := 0
    mut succeeded := 0
    mut failed := 0
    mut total_bytes := 0
    mut sheet_items := vector[SheetItem]()

    n := str_len(content)
    mut line_start := 0
    mut row_num := 0
    while line_start < n:
        mut line_end := line_start
        while line_end < n and str_byte(content, line_end) != 10:
            line_end += 1
        raw_line := trim_ws(str_slice(content, line_start, line_end))
        line_start = line_end + 1
        if str_len(raw_line) == 0:
            continue
        row_num += 1
        cols := split_csv_row(raw_line)
        text := trim_ws(cols[0])
        if row_num == 1 and (str_lower_ascii(text) == "text" or str_lower_ascii(text) == "data" or str_lower_ascii(text) == "payload"):
            continue
        if str_len(text) == 0:
            continue

        total += 1
        mut fname := "item_" + str(total) + "." + fmt
        mut label_txt := text
        if len(cols) >= 2 and str_len(trim_ws(cols[1])) > 0:
            label_txt = trim_ws(cols[1])
            fname = label_txt
            if !str_ends_with_ci(fname, "." + fmt):
                fname = fname + "." + fmt

        mut row_opt := base_opt
        row_opt.text = text
        row_opt.out_path = base_opt.out_dir + "/" + fname
        row_opt.format = fmt

        if len(cols) >= 3 and str_len(trim_ws(cols[2])) > 0:
            row_opt.code_type = str_lower_ascii(trim_ws(cols[2]))
        if len(cols) >= 4 and str_len(trim_ws(cols[3])) > 0:
            ec_v := parse_ec_level(trim_ws(cols[3]))
            if ec_v >= 0:
                row_opt.ec = ec_v

        if is_sheet:
            if row_opt.code_type == "qr":
                qr := encode_qr(row_opt.text, row_opt.ec, row_opt.version)
                if qr.ok:
                    sheet_items.push(SheetItem(is_qr: true, size: qr.size, modules: qr.modules, label: label_txt))
                    succeeded += 1
                else:
                    failed += 1
            elif row_opt.code_type == "datamatrix":
                dm := encode_datamatrix(row_opt.text)
                if dm.ok:
                    sheet_items.push(SheetItem(is_qr: true, size: dm.size, modules: dm.modules, label: label_txt))
                    succeeded += 1
                else:
                    failed += 1
            else:
                mut bc := Barcode1D(kind: row_opt.code_type, label: "", bars: vector[int](), width: 0, ok: false, error: "")
                if row_opt.code_type == "code128": bc = encode_code128(row_opt.text)
                elif row_opt.code_type == "ean13": bc = encode_ean13(row_opt.text)
                elif row_opt.code_type == "upca": bc = encode_upca(row_opt.text)
                else: bc = encode_code39(row_opt.text)
                if bc.ok:
                    sheet_items.push(SheetItem(is_qr: false, size: bc.width, modules: bc.bars, label: label_txt))
                    succeeded += 1
                else:
                    failed += 1
        else:
            res := generate_one(row_opt)
            if res.ok:
                succeeded += 1
                total_bytes += res.bytes
            else:
                failed += 1
                if !base_opt.json_out:
                    println("Row " + str(row_num) + " failed: " + res.error)

    if is_sheet:
        out_pdf := if str_len(saved_out_path) > 0: saved_out_path else: (saved_out_dir + "/sheet.pdf")
        if str_len(saved_out_path) == 0:
            ensure_dir(saved_out_dir)
        fg_rgb := parse_hex_color(base_opt.fg, 0, 0, 0, "#000000")
        bg_rgb := parse_hex_color(base_opt.bg, 255, 255, 255, "#ffffff")
        mut pdf := render_sheet_pdf(sheet_items, base_opt.sheet_size, base_opt.sheet_cols, base_opt.sheet_rows, base_opt.margin, fg_rgb, bg_rgb)
        total_bytes = pdf.len
        ok := bin_write_file(pdf, out_pdf)
        bin_free(&pdf)
        elapsed := sys_mono_ms() - t0
        if !ok:
            if base_opt.json_out:
                println(chr(123) + "\"ok\":false,\"error\":\"Failed to write sheet PDF: " + out_pdf + "\"" + chr(125))
            else:
                println("Error: failed to write sheet PDF: " + out_pdf)
            return 1
        if base_opt.json_out:
            ok_str := if failed == 0: "true" else: "false"
            println(chr(123) + "\"ok\":" + ok_str + ",\"sheet\":\"" + base_opt.sheet_size + "\",\"total\":" + str(total) + ",\"succeeded\":" + str(succeeded) + ",\"failed\":" + str(failed) + ",\"bytes\":" + str(total_bytes) + ",\"elapsed_ms\":" + str(elapsed) + ",\"output\":\"" + out_pdf + "\"" + chr(125))
        elif !base_opt.quiet:
            println("Sticker sheet (" + base_opt.sheet_size + ", " + str(succeeded) + " items) -> " + out_pdf + " (" + str(total_bytes) + " bytes, " + str(elapsed) + " ms)")
        return if failed == 0: 0 else: 1

    elapsed := sys_mono_ms() - t0
    if base_opt.json_out:
        ok_str := if failed == 0: "true" else: "false"
        println("{\"ok\":" + ok_str + ",\"total\":" + str(total) + ",\"succeeded\":" + str(succeeded) + ",\"failed\":" + str(failed) + ",\"bytes\":" + str(total_bytes) + ",\"elapsed_ms\":" + str(elapsed) + ",\"out_dir\":\"" + base_opt.out_dir + "\"}")
    elif !base_opt.quiet:
        println("Batch complete: " + str(succeeded) + "/" + str(total) + " generated into " + base_opt.out_dir + "/ (" + str(total_bytes) + " bytes in " + str(elapsed) + " ms)")

    return if failed == 0: 0 else: 1

fn run_stdin(base_opt: QrOptions) -> int:
    t0 := sys_mono_ms()
    ensure_dir(base_opt.out_dir)
    fmt := if str_len(base_opt.format) > 0: base_opt.format else: "svg"
    one := mem_alloc(2)
    mut cur_line := ""
    mut total := 0
    mut succeeded := 0
    mut failed := 0
    mut total_bytes := 0
    mut done := false

    while !done:
        n := sys_posix_read(0, one, 1)
        mut process_line := false
        if n <= 0:
            done = true
            if str_len(cur_line) > 0:
                process_line = true
        else:
            b := ptr_read_u8(one)
            if b == 10:
                process_line = true
            elif b != 13:
                cur_line = cur_line + chr(b)

        if process_line:
            payload := trim_ws(cur_line)
            cur_line = ""
            if str_len(payload) > 0:
                total += 1
                mut row_opt := base_opt
                row_opt.text = payload
                row_opt.format = fmt
                row_opt.out_path = base_opt.out_dir + "/item_" + str(total) + "." + fmt
                res := generate_one(row_opt)
                if res.ok:
                    succeeded += 1
                    total_bytes += res.bytes
                else:
                    failed += 1

    mem_free(one)
    elapsed := sys_mono_ms() - t0
    if base_opt.json_out:
        ok_str := if failed == 0: "true" else: "false"
        println(chr(123) + "\"ok\":" + ok_str + ",\"stdin\":true,\"total\":" + str(total) + ",\"succeeded\":" + str(succeeded) + ",\"failed\":" + str(failed) + ",\"bytes\":" + str(total_bytes) + ",\"elapsed_ms\":" + str(elapsed) + ",\"out_dir\":\"" + base_opt.out_dir + "\"" + chr(125))
    elif !base_opt.quiet:
        println("Stdin stream complete: " + str(succeeded) + "/" + str(total) + " generated into " + base_opt.out_dir + "/ (" + str(total_bytes) + " bytes in " + str(elapsed) + " ms)")
    return if failed == 0: 0 else: 1
