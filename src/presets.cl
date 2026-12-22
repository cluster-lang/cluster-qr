// Structured QR Payload Presets: WiFi, UPI, vCard, Email, SMS.

import std.strings
import src.binbuf

fn split_preset_fields(s: string) -> vector[string]:
    mut out := vector[string]()
    n := str_len(s)
    mut cur := ""
    mut i := 0
    while i < n:
        c := str_byte(s, i)
        if c == 44: // ','
            out.push(cur)
            cur = ""
        elif c == 92 and i + 1 < n: // '\' escape
            cur = cur + substring(s, i + 1, 1)
            i += 1
        else:
            cur = cur + substring(s, i, 1)
        i += 1
    out.push(cur)
    return out

fn escape_wifi(s: string) -> string:
    mut out := ""
    n := str_len(s)
    mut i := 0
    while i < n:
        c := str_byte(s, i)
        if c == 92 or c == 59 or c == 44 or c == 58:
            out = out + "\\" + substring(s, i, 1)
        else:
            out = out + substring(s, i, 1)
        i += 1
    return out

fn url_encode_simple(s: string) -> string:
    hex := "0123456789ABCDEF"
    mut out := ""
    n := str_len(s)
    mut i := 0
    while i < n:
        c := str_byte(s, i)
        is_unreserved := (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or (c >= 48 and c <= 57) or c == 45 or c == 95 or c == 46 or c == 126
        if is_unreserved:
            out = out + substring(s, i, 1)
        else:
            out = out + "%" + substring(hex, (c >> 4) & 15, 1) + substring(hex, c & 15, 1)
        i += 1
    return out

fn preset_wifi(spec: string) -> string:
    parts := split_preset_fields(spec)
    ssid := if len(parts) >= 1: escape_wifi(parts[0]) else: ""
    pass := if len(parts) >= 2: escape_wifi(parts[1]) else: ""
    auth := if len(parts) >= 3 and str_len(parts[2]) > 0: parts[2] else: (if str_len(pass) > 0: "WPA" else: "nopass")
    return "WIFI:T:" + auth + ";S:" + ssid + ";P:" + pass + ";;"

fn preset_upi(spec: string) -> string:
    parts := split_preset_fields(spec)
    pa := if len(parts) >= 1: parts[0] else: ""
    pn := if len(parts) >= 2: url_encode_simple(parts[1]) else: ""
    mut u := "upi://pay?pa=" + pa + "&pn=" + pn
    if len(parts) >= 3 and str_len(parts[2]) > 0:
        u = u + "&am=" + parts[2]
    if len(parts) >= 4 and str_len(parts[3]) > 0:
        u = u + "&tn=" + url_encode_simple(parts[3])
    return u + "&cu=INR"

fn preset_vcard(spec: string) -> string:
    parts := split_preset_fields(spec)
    name := if len(parts) >= 1: parts[0] else: ""
    phone := if len(parts) >= 2: parts[1] else: ""
    email := if len(parts) >= 3: parts[2] else: ""
    org := if len(parts) >= 4: parts[3] else: ""
    mut v := "BEGIN:VCARD\nVERSION:3.0\nFN:" + name + "\n"
    if str_len(phone) > 0:
        v = v + "TEL:" + phone + "\n"
    if str_len(email) > 0:
        v = v + "EMAIL:" + email + "\n"
    if str_len(org) > 0:
        v = v + "ORG:" + org + "\n"
    return v + "END:VCARD"

fn preset_email(spec: string) -> string:
    parts := split_preset_fields(spec)
    to := if len(parts) >= 1: parts[0] else: ""
    subj := if len(parts) >= 2: url_encode_simple(parts[1]) else: ""
    body := if len(parts) >= 3: url_encode_simple(parts[2]) else: ""
    mut u := "mailto:" + to
    if str_len(subj) > 0 or str_len(body) > 0:
        u = u + "?subject=" + subj + "&body=" + body
    return u

fn preset_sms(spec: string) -> string:
    parts := split_preset_fields(spec)
    num := if len(parts) >= 1: parts[0] else: ""
    msg := if len(parts) >= 2: parts[1] else: ""
    return "smsto:" + num + ":" + msg

fn preset_geo(spec: string) -> string:
    parts := split_preset_fields(spec)
    lat := if len(parts) >= 1: parts[0] else: "0"
    lon := if len(parts) >= 2: parts[1] else: "0"
    return "geo:" + lat + "," + lon

fn preset_event(spec: string) -> string:
    parts := split_preset_fields(spec)
    summary := if len(parts) >= 1: parts[0] else: ""
    dtstart := if len(parts) >= 2: parts[1] else: ""
    dtend := if len(parts) >= 3: parts[2] else: ""
    loc := if len(parts) >= 4: parts[3] else: ""
    mut v := "BEGIN:VEVENT\nSUMMARY:" + summary + "\n"
    if str_len(dtstart) > 0:
        v = v + "DTSTART:" + dtstart + "\n"
    if str_len(dtend) > 0:
        v = v + "DTEND:" + dtend + "\n"
    if str_len(loc) > 0:
        v = v + "LOCATION:" + loc + "\n"
    return v + "END:VEVENT"

fn preset_whatsapp(spec: string) -> string:
    parts := split_preset_fields(spec)
    raw_num := if len(parts) >= 1: parts[0] else: ""
    mut clean := ""
    mut i := 0
    while i < str_len(raw_num):
        c := str_byte(raw_num, i)
        if c >= 48 and c <= 57:
            clean = clean + substring(raw_num, i, 1)
        i += 1
    mut u := "https://wa.me/" + clean
    if len(parts) >= 2 and str_len(parts[1]) > 0:
        u = u + "?text=" + url_encode_simple(parts[1])
    return u
