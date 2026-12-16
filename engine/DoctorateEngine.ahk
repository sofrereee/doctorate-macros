#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon
Persistent
; Doctorate Macros engine (headless). The Electron client starts this file and talks to it through files in the data folder:
;   MacroClient.ini (settings in), cmd.*.txt (commands in), status.json / detect.json / engine.log (out).
; Roblox must be windowed. Macros only act while Roblox is the front window.
CoordMode "Pixel", "Screen"   ; Roblox is read by screen position, so it works while the client has focus
CoordMode "Mouse", "Client"

APPNAME := "Doctorate Macros"
VERSION := "v0.18.11 beta"
WIN := "ahk_exe RobloxPlayerBeta.exe"
CLIENTWIN := "Doctorate Macros ahk_class Chrome_WidgetWin_1"
DATA := A_Args.Length >= 1 ? RTrim(A_Args[1], "\\/") : A_ScriptDir
PARENT := A_Args.Length >= 2 ? Integer(A_Args[2]) : 0
CFG := DATA "\MacroClient.ini"
LOGFILE := DATA "\engine.log"

IntOf(v, d, lo := 0) => IsInteger(v) ? Max(lo, Integer(v)) : d
if IntOf("x", 7) != 7 || IntOf("3", 7, 5) != 5 || IntOf("700", 1) != 700
    throw Error("IntOf() self-check failed")

SETTINGS := Map()   ; client-wide, saved under [client]
; ---------- screen helpers ----------
SC(k) => k = "f" ? "sc021" : k = "q" ? "sc010" : k = "r" ? "sc013" : k = "g" ? "sc022" : k = "v" ? "sc02F" : k = "e" ? "sc012" : k   ; games read scancodes more reliably than key names

Tap(k) {
    Send "{" SC(k) " down}"
    Sleep 90
    Send "{" SC(k) " up}"
}

IsGreen(c) {   ; any bright green, so the PLAY button matches whatever its gradient shade is
    r := (c >> 16) & 255, g := (c >> 8) & 255, b := c & 255
    return g >= 130 && r <= 150 && b <= 110 && g - r >= 50 && g - b >= 70
}

Grab(fx, fy) {   ; colour at a fraction of the Roblox client area, so any window size works
    WinGetClientPos(&x, &y, &w, &h, WIN)
    return PixelGetColor(x + Round(fx * (w - 1)), y + Round(fy * (h - 1)))
}

class Snap {   ; one fast screen grab; Px(i, j) then reads any pixel of it from memory (far faster than PixelGetColor)
    __New(x, y, w, h) {
        this.w := w
        this.h := h
        this.sdc := DllCall("GetDC", "ptr", 0, "ptr")
        this.hdc := DllCall("CreateCompatibleDC", "ptr", this.sdc, "ptr")
        bi := Buffer(40, 0)
        NumPut("uint", 40, bi, 0)
        NumPut("int", w, bi, 4)
        NumPut("int", -h, bi, 8)
        NumPut("ushort", 1, bi, 12)
        NumPut("ushort", 32, bi, 14)
        bits := 0
        this.hbm := DllCall("CreateDIBSection", "ptr", this.hdc, "ptr", bi, "uint", 0, "ptr*", &bits, "ptr", 0, "uint", 0, "ptr")
        this.bits := bits
        this.old := DllCall("SelectObject", "ptr", this.hdc, "ptr", this.hbm, "ptr")
        DllCall("BitBlt", "ptr", this.hdc, "int", 0, "int", 0, "int", w, "int", h, "ptr", this.sdc, "int", x, "int", y, "uint", 0x40CC0020)
    }
    Px(i, j) => (i < 0 || j < 0 || i >= this.w || j >= this.h) ? 0 : NumGet(this.bits, (j * this.w + i) * 4, "uint") & 0xFFFFFF
    Again(x, y) => DllCall("BitBlt", "ptr", this.hdc, "int", 0, "int", 0, "int", this.w, "int", this.h, "ptr", this.sdc, "int", x, "int", y, "uint", 0x40CC0020)   ; same box, fresh picture, no new memory
    __Delete() {
        DllCall("SelectObject", "ptr", this.hdc, "ptr", this.old)
        DllCall("DeleteObject", "ptr", this.hbm)
        DllCall("DeleteDC", "ptr", this.hdc)
        DllCall("ReleaseDC", "ptr", 0, "ptr", this.sdc)
    }
}

DockRoblox() {   ; put Roblox right of this window, 16:9, as big as the screen allows
    if !WinExist(WIN) {
        Log("Dock: Roblox isn't running")
        return false
    }
    if WinGetMinMax(WIN) != 0
        WinRestore WIN
    if !(WinGetStyle(WIN) & 0xC00000) {   ; no title bar = fullscreen
        WinActivate WIN
        Send "{F11}"
        Sleep 1500
        if !(WinGetStyle(WIN) & 0xC00000) {
            Log("Dock: Roblox is fullscreen. Press F11 in Roblox to make it windowed, then dock again.")
            return false
        }
    }
    MonitorGetWorkArea(, &wl, &wt, &wr, &wb)
    uw := 0
    if WinExist(CLIENTWIN) {
        if WinGetMinMax(CLIENTWIN) != 0
            WinRestore CLIENTWIN
        if SETTINGS["dockresize"] {   ; shrink this window to a slim strip so Roblox gets the rest (width is in app pixels, so scale it for Windows display scaling)
            WinGetPos(, , , &uh, CLIENTWIN)
            WinMove wl, wt, Round(SETTINGS["dockw"] * A_ScreenDPI / 96), Min(uh, wb - wt), CLIENTWIN
        } else
            WinMove wl, wt, , , CLIENTWIN
        WinGetPos(, , &uw, , CLIENTWIN)
    }
    x := wl + uw
    WinGetPos(, , &ow0, &oh0, WIN)
    WinGetClientPos(, , &cw0, &ch0, WIN)
    ex := ow0 - cw0
    ey := oh0 - ch0
    cw := wr - x - ex
    ch := cw * 9 // 16
    if ch + ey > wb - wt {
        ch := wb - wt - ey
        cw := ch * 16 // 9
    }
    WinMove x, wt, cw + ex, ch + ey, WIN
    Log("Docked Roblox beside the client (" cw "x" ch ")")
    return true
}

FocusRoblox() {   ; gets Roblox to the front and VERIFIES it; tries 3 different ways. Returns true if Roblox is active.
    if !WinExist(WIN)
        return false
    if WinActive(WIN)
        return true
    if WinGetMinMax(WIN) = -1
        WinRestore WIN
    ; way 1: plain activate
    WinActivate WIN
    if WinWaitActive(WIN, , 0.6) {
        Log("Focus: Roblox activated")
        return true
    }
    ; way 2: real click on Roblox's title bar (never touches the game)
    WinGetPos(&rx, &ry, &rw, , WIN)
    WinGetClientPos(, &cy, , , WIN)
    barY := ry + Max(8, (cy - ry) // 2)
    CoordMode "Mouse", "Screen"
    MouseMove rx + rw // 3, barY, 0
    Sleep 80
    Click
    CoordMode "Mouse", "Client"
    if WinWaitActive(WIN, , 0.8) {
        Log("Focus: Roblox activated by title bar click")
        return true
    }
    ; way 3: Alt tap + attach to the foreground thread, which gets around Windows' focus lock
    Send "{Alt down}{Alt up}"
    fg := DllCall("GetForegroundWindow", "ptr")
    hw := WinExist(WIN)
    t1 := DllCall("GetWindowThreadProcessId", "ptr", fg, "ptr", 0, "uint")
    t2 := DllCall("GetCurrentThreadId", "uint")
    DllCall("AttachThreadInput", "uint", t2, "uint", t1, "int", 1)
    DllCall("SetForegroundWindow", "ptr", hw)
    DllCall("BringWindowToTop", "ptr", hw)
    DllCall("AttachThreadInput", "uint", t2, "uint", t1, "int", 0)
    if WinWaitActive(WIN, , 0.8) {
        Log("Focus: Roblox activated by force")
        return true
    }
    who := ""
    try who := WinGetProcessName("A")
    Log("Focus FAILED. Front window is: " who)
    return false
}

FocusClick() => FocusRoblox()

clickN := 0
ClickAt(fx, fy) {   ; a human-like click: arrive, let the button light up, hold the button down, release
    global clickN
    WinGetClientPos(, , &w, &h, WIN)
    x := Round(fx * (w - 1)), y := Round(fy * (h - 1))
    clickN++
    if Mod(clickN, 2) = 1 {   ; style A: jump next to the button, step onto it, short pause, press and hold
        MouseMove x - 7, y - 5, 0
        Sleep 60
        MouseMove x, y, 0
        Sleep 140
        MouseMove x + 1, y + 1, 0
        Sleep 40
        Click "down"
        Sleep 100
        Click "up"
    } else {   ; style B: the same with real mouse motion (Event mode), in case the game ignores instant jumps. The engine retries, so one of the two lands.
        try {
            SendMode "Event"
            SetMouseDelay 20
            MouseMove x - 12, y - 8, 0
            Sleep 60
            MouseMove 12, 8, 3, "R"
            Sleep 160
            Click "down"
            Sleep 110
            Click "up"
        } finally {
            SendMode "Input"
        }
    }
    Sleep 60
    Log("Click " (Mod(clickN, 2) = 1 ? "A" : "B") " at " Round(fx, 3) ", " Round(fy, 3))
}

Near(c, r, g, b, tol) => Abs(((c >> 16) & 255) - r) <= tol && Abs(((c >> 8) & 255) - g) <= tol && Abs((c & 255) - b) <= tol
if !Near(0x2CB523, 44, 181, 35, 0) || Near(0x000000, 44, 181, 35, 35)
    throw Error("Near() self-check failed")

Hex(fx, fy) => Format("{:06X}", Grab(fx, fy))

IsNavy(c) => Near(c, 0, 45, 85, 40)   ; the dark blue player panel (measured: 0,33,68 / 0,54,98)
IsRedPanel(c) {   ; the dark red opponent panel (measured: 98,4,2 in old clips, 139,39,52 in challenge fights)
    r := (c >> 16) & 255, g := (c >> 8) & 255, b := c & 255
    return r >= 85 && g <= 95 && b <= 105 && r - g >= 55 && r - b >= 35
}

; The row of tabs along the top of the Challenges screen: Hourly, Daily, Weekly, Special, Materials, Evolve, and on weekends a seventh, Event.
; Evolve is always the 6th tab from the left, but its position moves when Event is there, so the row is located by looking at it, not by fixed positions.
TABX := []   ; centres of the tabs found the last time the row was read (fractions of the window width)

TabStrip(yf) {   ; reads the tabs along one screen row: [[centre, width, brightness], ...] from left to right
    WinGetClientPos(&cx, &cy, &cw, &ch, WIN)
    x0 := Round(.3 * cw), w := Round(.68 * cw)
    s := Snap(cx + x0, cy + Round(yf * (ch - 1)), w, 1)
    gap := Max(2, Round(.006 * cw))   ; lettering on a tab may interrupt the blue, so small gaps are bridged
    runs := [], cur := 0
    Loop w {
        x := A_Index - 1
        c := s.Px(x, 0)
        r := (c >> 16) & 255, g := (c >> 8) & 255, b := c & 255
        if b >= 80 && b - r >= 40 && r + g + b >= 190 {
            if cur && x - cur[2] <= gap {
                cur[2] := x
                cur[3] += r + g + b
                cur[4] += 1
            } else {
                cur := [x, x, r + g + b, 1]
                runs.Push(cur)
            }
        }
    }
    tabs := []
    for rn in runs
        if rn[2] - rn[1] >= .04 * cw
            tabs.Push([(x0 + (rn[1] + rn[2]) / 2) / cw, (rn[2] - rn[1]) / cw, rn[3] / rn[4]])
    return tabs
}

TabLight() {   ; which tab is lit (1 = first from the left, 6 = Evolve), -1 when none stands out, 0 when this isn't the tab row at all. Also refreshes TABX.
    global TABX
    empty := 0
    for yf in [.09, .088, .092, .086, .094, .084] {   ; the lettering hides the blue on some rows, so try a few heights
        t := TabStrip(yf)
        n := t.Length
        if n = 0 {
            empty++
            if empty >= 2
                return 0
            continue
        }
        if n < 6 || n > 8
            continue
        wmin := 9, wmax := 0, best := 0, bestLum := -1
        for i, tb in t {
            wmin := Min(wmin, tb[2])
            wmax := Max(wmax, tb[2])
            if tb[3] > bestLum {
                bestLum := tb[3]
                best := i
            }
        }
        if wmax - wmin > .02   ; real tabs are all the same width
            continue
        rest := 0, lo := 9999, hi := 0
        for i, tb in t {
            if i != best {
                rest += tb[3]
                lo := Min(lo, tb[3])
                hi := Max(hi, tb[3])
            }
        }
        rest := rest / (n - 1)
        if rest > 330 || hi - lo > 100   ; scenery is bright or uneven; real tabs are dark and identical
            continue
        TABX := []
        for tb in t
            TABX.Push(tb[1])
        return bestLum - rest >= 110 ? best : -1
    }
    return 0
}

IsBlack(c) => Max((c >> 16) & 255, (c >> 8) & 255, c & 255) <= 12
IsBrown(c) {   ; the dark gold-brown fill of the "PRESS ANY KEY TO PLAY" button (measured 28,21,0)
    r := (c >> 16) & 255, g := (c >> 8) & 255, b := c & 255
    return r >= 15 && r <= 90 && g >= 10 && g <= 70 && b <= 12 && r > g
}
if !IsBlack(0) || !IsBrown(0x1C1500) || IsBrown(0x2CB523) || IsBlack(0x1C1500)
    throw Error("splash colour self-check failed")

SPLASHKEY := "space"   ; any key passes the splash; not X (Ride), J, M, H, 1, 2 or the move keys
splashLast := 0
SplashPass() {   ; the Bey Park "PRESS ANY KEY TO PLAY" screen (the game sends you back to it now and then): press a key, retry every 1.5 s
    global splashLast, firstTick
    firstTick := true   ; the first hub frame afterwards gets F again, like a fresh start
    if A_TickCount - splashLast < 1500
        return
    splashLast := A_TickCount
    Tap(SPLASHKEY)
    Log("Splash screen: pressed a key to continue")
}

; The update-2043 fight HUD, read from things that never change between fights, rounds, players, bosses or beys (measured on a clip and a mid-fight screenshot):
; the score bar at the top centre (blue on the left of the bar, red on the right; the player names and score pips are NOT read) and the "CAMERA" box at the top left
; (its dark teal fill and the lettering of the word CAMERA; the camera mode written under it changes and is NOT read). The stamina bar is not used: it turns red when low.
IsTopBlue(c) => ((c >> 16) & 255) <= 25 && (c & 255) >= 45 && (c & 255) - ((c >> 16) & 255) >= 40 && ((c >> 8) & 255) <= 70
IsTopRed(c) => ((c >> 16) & 255) >= 45 && ((c >> 8) & 255) <= 30 && (c & 255) <= 60 && ((c >> 16) & 255) - ((c >> 8) & 255) >= 40
IsCamFill(c) => ((c >> 16) & 255) <= 20 && ((c >> 8) & 255) >= 18 && ((c >> 8) & 255) <= 80 && (c & 255) >= 35 && (c & 255) - ((c >> 8) & 255) >= 12
if !IsTopBlue(0x002B5E) || !IsTopRed(0x5A031E) || IsTopBlue(0x000015) || !IsCamFill(0x001929) || !IsCamFill(0x002F53) || IsCamFill(0x2CB523)
    throw Error("fight HUD colour self-check failed")

CameraBox() {
    if !IsCamFill(Grab(.105, .095)) || !IsCamFill(Grab(.105, .115))   ; fill of the box, right of the lettering
        return false
    WinGetClientPos(&cx, &cy, &cw, &ch, WIN)
    w := Max(2, Round(.037 * (cw - 1))), h := Max(2, Round(.017 * (ch - 1)))
    sn := Snap(cx + Round(.015 * (cw - 1)), cy + Round(.085 * (ch - 1)), w, h)   ; where the word CAMERA is written
    n := 0
    Loop w {
        i := A_Index - 1
        Loop h {
            c := sn.Px(i, A_Index - 1)
            if Min((c >> 16) & 255, (c >> 8) & 255, c & 255) >= 150
                n++
        }
    }
    return n >= 3   ; white lettering
}

HudBattle() => IsTopBlue(Grab(.40, .06)) && IsTopRed(Grab(.60, .06)) && CameraBox()

; The versus card at the start of a match. Names, avatars and beys change with every player and boss, but the big dark VS badge in the middle
; and the blue | red split behind it never do, so only those are read (measured on a clip: true for the 0.5 s the badge is on screen, never otherwise).
IsDark(c) => Max((c >> 16) & 255, (c >> 8) & 255, c & 255) <= 55
IsLeftBlue(c) => (c & 255) >= 35 && (c & 255) - ((c >> 16) & 255) >= 30
IsRightRed(c) => ((c >> 16) & 255) >= 30 && ((c >> 16) & 255) - (c & 255) >= 15 && ((c >> 16) & 255) - ((c >> 8) & 255) >= 20
if !IsDark(0x05090D) || IsDark(0xEEF2FF) || !IsLeftBlue(0x050E35) || !IsRightRed(0x2D0614) || IsRightRed(0x050E35)
    throw Error("VS card colour self-check failed")

VsCard() {
    if !IsLeftBlue(Grab(.03, .55)) || !IsRightRed(Grab(.97, .55))
        return false
    for p in [[.5, .275], [.5, .375], [.466, .325], [.534, .325]]   ; above, below, left and right of the VS letters, inside the badge
        if !IsDark(Grab(p[1], p[2]))
            return false
    return true
}

; The WINNER / LOSER screen at the end of a match. Avatar, names, beys and the quote change every time, so only the one thing that never changes is read:
; the thin white line "PRESS ANY BUTTON TO SKIP" in the top right corner, on a dark background. It is found by SHAPE, not by a fixed pixel, so any window size,
; screen scale, brightness or small layout shift works: the search covers the top-right strip (x .70-1.00, y 0-.11 of the client area), "white" is relative to the
; brightest pixel there (so a dim or blurry picture still counts), and the white pixels must form ONE thin, wide, text-like line:
; 9-19% of the window wide, 0.4-3% tall, touching the right side, near the top, 8-45 times wider than tall, not solid, with letters spread along its whole length.
; Big white blocks (banners, names), dots, bars and bright scenery are all rejected. Measured on the clip, replayed at 480x270 up to 2560x1440 and other shapes.
SkipShape(cw, ch, x0, stp, nb, n, dark, mini, maxi, minj, maxj, occ) {   ; the decision, from what SkipText() measured (sample indices, stp = pixels per sample)
    if nb < 6 || n < 1
        return false
    if nb / n < .001 || nb / n > .04 || dark / n < .85   ; a little white on a dark strip
        return false
    wS := maxi - mini + 1, hS := maxj - minj + 1
    left := x0 + mini * stp, right := x0 + maxi * stp + stp
    top := minj * stp, bottom := maxj * stp + stp
    bw := (right - left) / cw, bh := (bottom - top) / ch
    if bw < .09 || bw > .19 || bh < .004 || bh > .03 || right / cw < .85
        return false
    cyf := (top + bottom) / 2 / ch
    if cyf < .02 || cyf > .07
        return false
    asp := (right - left) / (bottom - top)
    if asp < 8 || asp > 45
        return false
    return occ / wS >= .35 && nb / (wS * hS) >= .12 && nb / (wS * hS) <= .8
}
; measured on the 664x360 clip (text at x 544-639, y 13-16): a text line passes; a too-wide shape, a mostly bright strip, a solid block and too little white do not
if !SkipShape(664, 360, 464, 1, 200, 8000, 7856, 80, 175, 13, 16, 77) || SkipShape(664, 360, 464, 1, 200, 8000, 7856, 0, 175, 13, 16, 77)
    || SkipShape(664, 360, 464, 1, 200, 8000, 3000, 80, 175, 13, 16, 77) || SkipShape(664, 360, 464, 1, 1500, 8000, 7856, 80, 175, 13, 16, 77)
    || SkipShape(664, 360, 464, 1, 200, 8000, 7856, 80, 175, 13, 16, 77 - 70) || SkipShape(664, 360, 464, 1, 5, 8000, 7856, 80, 175, 13, 16, 5)
    throw Error("skip-text self-check failed")

SkipText() {
    WinGetClientPos(&cx, &cy, &cw, &ch, WIN)
    if cw < 240 || ch < 135
        return false
    x0 := Round(.70 * (cw - 1)), y1 := Round(.11 * (ch - 1))
    stp := Max(1, ch // 540)   ; look at every stp-th pixel on big windows (strokes there are wider than that)
    sw := cw - x0
    sn := Snap(cx + x0, cy, sw, y1 + 1)
    cs := stp * 3, coarse := 0, cdark := 0   ; quick look first: a bright strip (sky, hub, menus) can't be the end screen
    cRows := y1 // cs + 1, cCols := (sw - 1) // cs + 1
    Loop cRows {
        j := (A_Index - 1) * cs
        Loop cCols {
            c := sn.Px((A_Index - 1) * cs, j)
            coarse++
            if Max((c >> 16) & 255, (c >> 8) & 255, c & 255) <= 150
                cdark++
        }
    }
    if cdark / coarse < .75
        return false
    nx := (sw - 1) // stp + 1, ny := y1 // stp + 1
    peak := 0, dark := 0
    Loop ny {
        j := (A_Index - 1) * stp
        Loop nx {
            c := sn.Px((A_Index - 1) * stp, j)
            r := (c >> 16) & 255, g := (c >> 8) & 255, bl := c & 255
            peak := Max(peak, Min(r, g, bl))
            if Max(r, g, bl) <= 150
                dark++
        }
    }
    if peak < 70   ; nothing white enough in the strip
        return false
    thr := Max(55, peak * .5)   ; white = at least half as bright as the brightest pixel, so dim or blurry text still counts
    nb := 0, mini := nx, maxi := -1, minj := ny, maxj := -1
    colHit := []
    Loop nx
        colHit.Push(0)
    Loop ny {
        jj := A_Index - 1
        Loop nx {
            ii := A_Index - 1
            c := sn.Px(ii * stp, jj * stp)
            if Min((c >> 16) & 255, (c >> 8) & 255, c & 255) >= thr {
                nb++
                mini := Min(mini, ii), maxi := Max(maxi, ii)
                minj := Min(minj, jj), maxj := Max(maxj, jj)
                colHit[ii + 1] := 1
            }
        }
    }
    if nb < 6
        return false
    occ := 0, span := maxi - mini + 1
    Loop span
        occ += colHit[mini + A_Index]
    return SkipShape(cw, ch, x0, stp, nb, nx * ny, dark, mini, maxi, minj, maxj, occ)
}

VICTBTN := [.649, .942]   ; where the Continue button is on the results screen that Seen() last recognised
if !Near(0xF28503, 240, 148, 10, 45) || !Near(0xF47010, 240, 148, 10, 45)   ; measured top and bottom of the new Continue gradient (242,133,3 / 242,112,0)
    throw Error("victory colour self-check failed")

Seen() {   ; hub = green PLAY button, battle = blue player panel + red opponent panel, victory = orange Continue, plus the two menus the Challenge macro walks through
    if !WinExist(WIN) || WinGetMinMax(WIN) = -1
        return "none"
    if IsGreen(Grab(.452, .941)) && IsGreen(Grab(.558, .941))
        return "hub"
    if VsCard()
        return "vs"
    if (IsNavy(Grab(.226, .925)) && IsRedPanel(Grab(.753, .2))) || HudBattle()   ; the older fight HUD, or the update-2043 one
        return "battle"
    if Near(Grab(.58, .93), 240, 148, 10, 45) && Near(Grab(.72, .93), 240, 148, 10, 45) {   ; the update-2043 results screen: orange CONTINUE at the bottom right of centre
        VICTBTN := [.649, .942]
        return "victory"
    }
    if Near(Grab(.437, .905), 240, 148, 10, 45) && Near(Grab(.558, .905), 243, 155, 25, 45) {   ; the older results screen
        VICTBTN := [.5, .905]
        return "victory"
    }
    if SkipText()   ; the WINNER / LOSER screen: "PRESS ANY BUTTON TO SKIP" in the top right; this is what ends a fight
        return "winner"
    if IsBlack(Grab(.2, .03)) && IsBlack(Grab(.8, .03)) && IsBlack(Grab(.3, .95)) && IsBlack(Grab(.9, .99)) && IsBrown(Grab(.4, .93)) && IsBrown(Grab(.6, .93))
        return "splash"   ; black bars top and bottom with the brown play button
    if TabLight()
        return "challenges"
    bk := Grab(.06, .91)   ; the blue BACK button of the Play menu, on a dark navy background
    if ((bk >> 16) & 255) <= 70 && ((bk >> 8) & 255) >= 90 && ((bk >> 8) & 255) <= 190 && (bk & 255) >= 200 && Near(Grab(.5, .2), 0, 18, 62, 45)
        return "playmenu"
    return "other"
}

Log(msg) {   ; the client reads this file
    try FileAppend FormatTime(, "HH:mm:ss") "  " msg "`n", LOGFILE, "UTF-8"
}

; ---------- macro: Bey Rivals NPC farm ----------
lastFocus := 0, lastSt := ""
battling := false, battleSeen := 0, hubSince := 0, lastQ := 0, lastClick := 0, firstTick := true, sawBattle := false, matches := 0

; ---- Beyblades: each one decides which move names exist in the R / G / V / E slots.
; Cooldowns belong to the SLOT (same for every bey) and are set on the Moves page.
; To add a bey, push one more line below. An empty name "" means that slot has no move for that bey.
BEYS := []
BEYS.Push({name: "Whirl Wyvern", auto: false, moves: Map("r", "Shield Shoot", "g", "Shield Crash", "v", "Wyrm Guard", "e", "Iron Spirit", "space", "Xtreme Dash")})
BEYS.Push({name: "Auto (any bey, any move names)", auto: true, moves: Map("r", "Move on R", "g", "Move on G", "v", "Move on V", "e", "Move on E", "space", "Xtreme Dash")})
beyNames := []
for b in BEYS
    beyNames.Push(b.name)

lastUse := Map("r", 0, "g", 0, "v", 0, "e", 0, "space", 0)

; Move icons in the bottom right (centre of each icon, as a fraction of the Roblox client area).
; Ready = a blue symbol on the icon. On cooldown = the symbol is replaced by a white number.
; V and E aren't mapped yet, so they use the timer cooldown set on the Moves page.
SLOTPT := Map("r", [.771, .818], "g", [.763, .880])

IconBlue(sl) {   ; how many of 9 points inside the icon are blue (ready needs 3 or more)
    sp := SLOTPT[sl]
    n := 0
    for dx in [-.0066, 0, .0066]
        for dy in [-.0117, 0, .0117] {
            c := Grab(sp[1] + dx, sp[2] + dy)
            cr := (c >> 16) & 255, cb := c & 255
            if cb >= 90 && cb - cr >= 40
                n++
        }
    return n
}

IsBeyFamily() => curMacro && (curMacro.id = "bey" || curMacro.id = "challenge")   ; both macros share the fight engine
BS(key) => Setting(curMacro.id, key)   ; a setting of the macro that is running

PressMove(sl) {   ; press a move key once or a few times (set on the macro page), because a single press is sometimes swallowed
    n := sl = "space" ? 1 : Max(1, BS("movepress"))
    Loop n {
        Tap(sl)
        if A_Index < n
            Sleep BS("movegap")
    }
}

UseMoves() {   ; called every 100 ms by MoveWatch while a fight is on; presses at most one move per call, each key once its own interval (seconds, Moves page) has passed
    id := curMacro.id
    b := BEYS[Min(Setting(id, "beyname"), BEYS.Length)]
    hud := Setting(id, "hudmoves") && !b.auto   ; Auto mode never reads the HUD: it presses each key on its own timer, whatever the move is called
    for sl in ["r", "g", "v", "e", "space"] {
        if b.moves.Get(sl, "") = "" || !Setting(id, sl "_on")
            continue
        if hud && SLOTPT.Has(sl) {
            if A_TickCount - lastUse[sl] < 900 || IconBlue(sl) < 3   ; give the HUD a moment to switch to its cooldown number
                continue
        } else {
            cd := Setting(id, sl "_cd")
            if cd < 1 || A_TickCount - lastUse[sl] < cd * 1000
                continue
        }
        lastUse[sl] := A_TickCount
        PressMove(sl)
        Log("Used " StrUpper(sl) ": " b.moves[sl])
        return
    }
}

; ---- Fight state, shared by both macros. A fight is LATCHED for the WHOLE match: it starts on the first VS card or battle frame and ends only when a screen proves
; the match is over: the WINNER / LOSER screen ("PRESS ANY BUTTON TO SKIP", seen on two ticks in a row), the Continue screen, the hub, a menu, the start screen, or
; Roblox gone. Rounds, get-set prompts, the launch ring, cutscenes, flashes and unrecognised frames can't end it, so F stays held and moves keep firing.
; The only other way out is a failsafe: 90 s without a single VS / battle frame (a real gap between rounds is under 20 s), so F can never stay held forever.
battleGrace := 90000   ; ms without a VS / battle frame before the failsafe ends the fight
winnerRun := 0         ; how many ticks in a row showed the WINNER / LOSER screen
BattleOver(st, quiet) => st = "winner" || st = "hub" || st = "victory" || st = "playmenu" || st = "challenges" || st = "splash" || st = "none" || quiet > battleGrace
if BattleOver("other", 30000) || BattleOver("vs", 1000) || BattleOver("battle", 0) || !BattleOver("winner", 0) || !BattleOver("hub", 0) || !BattleOver("victory", 0) || !BattleOver("other", 90001)
    throw Error("BattleOver() self-check failed")

FightStep(st) {   ; call once per tick with Seen(); returns true while a battle frame was seen in the last 1.5 s (the tick then has nothing else to do)
    global battling, battleSeen, sawBattle, winnerRun
    winnerRun := st = "winner" ? winnerRun + 1 : 0
    if st = "battle" || st = "vs" {
        battleSeen := A_TickCount
        if !battling {
            battling := true
            sawBattle := true
            for k in lastUse
                lastUse[k] := 0   ; new round: every move is due at once
            Log("Battle started (" st "): holding F")
        }
    } else if battling && BattleOver(st, A_TickCount - battleSeen) && (st != "winner" || winnerRun >= 2) {
        BeyStop()
        Log("Battle over (" st ")")
    }
    if battling
        Send "{sc021 down}"   ; re-sent every tick like a held key's auto-repeat, so one swallowed key-down can't leave F released
    return battling && A_TickCount - battleSeen < 1500
}

MoveWatch() {   ; its own 100 ms timer, so moves don't wait for the slower screen-reading tick
    if running && battling && WinActive(WIN)
        UseMoves()
}

; ---- Launch ring: after "get set" a countdown circle (3, 2, 1, RIP!) appears and a thin white ring shrinks onto it.
; When the ring reaches the circle it turns yellow: that is the moment to press Q. Four rings per launch.
; Read from the picture only. Measured on a recorded launch: circle centre (.4977, .393), inside radius ~36 and ring radius
; ~42-48, both in units of a 664-pixel-wide client area (scaled to the real window below).
LAUNCHC := [.4977, .393]
launchSeen := 0, launchCircle := 0, launchArmed := true, launchCount := 0
LDIR := []   ; 24 directions around the circle as [cos, sin]
Loop 24
    LDIR.Push([Cos((A_Index - 1) * 0.2617994), Sin((A_Index - 1) * 0.2617994)])

RingYellow(c) {
    r := (c >> 16) & 255, g := (c >> 8) & 255, b := c & 255
    return r >= 200 && g >= 170 && b <= 150 && r - b >= 70
}

LaunchWatch() {   ; every 20 ms while the Bey macro runs; one fast screen grab around the circle, the rest is read from memory
    global launchSeen, launchCircle, launchArmed, launchCount
    if !running || !IsBeyFamily() || !BS("launch") || !WinActive(WIN)
        return
    WinGetClientPos(&cx, &cy, &cw, &ch, WIN)
    scl := cw / 664
    half := Ceil(52 * scl)
    mx := cx + Round(LAUNCHC[1] * (cw - 1))
    my := cy + Round(LAUNCHC[2] * (ch - 1))
    s := Snap(mx - half, my - half, 2 * half + 1, 2 * half + 1)
    inner := 0, rim := 0, yel := 0
    Loop 24 {
        d := LDIR[A_Index]
        if Mod(A_Index, 2) {   ; dark navy inside the circle (12 points)
            c := s.Px(half + Round(28 * scl * d[1]), half - Round(28 * scl * d[2]))
            if ((c >> 16) & 255) < 70 && ((c >> 8) & 255) < 70 && (c & 255) < 90
                inner++
        }
        hitRim := false
        for rr in [39, 40] {   ; light blue rim of the circle
            c := s.Px(half + Round(rr * scl * d[1]), half - Round(rr * scl * d[2]))
            if (c & 255) >= 190 && (c & 255) - ((c >> 16) & 255) >= 30
                hitRim := true
        }
        if hitRim
            rim++
        hitY := false
        rr := 41
        while rr <= 49 {   ; the ring turning yellow right outside the rim
            c := s.Px(half + Round(rr * scl * d[1]), half - Round(rr * scl * d[2]))
            if RingYellow(c) {
                hitY := true
                break
            }
            rr++
        }
        if hitY
            yel++
    }
    if inner >= 8 && rim >= 10 {   ; the countdown circle is on screen
        launchCircle := A_TickCount
        launchSeen := A_TickCount
    }
    if yel >= 10
        launchSeen := A_TickCount
    if yel < 7 {   ; ring is gone, ready for the next one
        launchArmed := true
        return
    }
    if yel >= 10 && launchArmed && A_TickCount - launchCircle < 1500 {   ; ring just turned yellow: press now
        launchArmed := false
        Send "{sc010 down}"
        Sleep 30
        Send "{sc010 up}"
        launchCount++
        Log("Launch: pressed Q as the ring closed (" launchCount " so far)")
    }
}

; ---- Clash minigame: a round dial with a coloured arc (orange, yellow, GREEN, yellow, orange) and a white needle that spins.
; The green arc sits somewhere new every round and the needle turns about 430 degrees a second, so a fixed spot never works. The macro:
;   1. sees the dial (white hub and blue inner circle at a fixed spot on the screen),
;   2. finds the green arc on the ring (three matching looks in a row, so a flash can't fool it),
;   3. follows the needle, works out how fast it turns, and presses Q slightly BEFORE it reaches the middle of the green.
;      The "lead" (ms) covers the screen delay plus the key delay. It is adjustable in the macro options (Clash timing).
; Measured on a recorded clash at 640x360: hub centre (.5017, .6952) of the window, arc ring radius 22 to 26 px = about 0.068 of the window height.
CLASHC := [.5017, .6952]
DIR12 := []   ; 12 directions around a circle as [sin, cos]
Loop 12
    DIR12.Push([Sin((A_Index - 1) * 0.5235988), Cos((A_Index - 1) * 0.5235988)])
clashSeen := 0, clashCount := 0, clashLast := 0, clashBusy := false

NowMs() {   ; high resolution clock in milliseconds
    static f := 0
    if !f
        DllCall("QueryPerformanceFrequency", "int64*", &f)
    c := 0
    DllCall("QueryPerformanceCounter", "int64*", &c)
    return c * 1000 / f
}

ClashWait(ms) {   ; busy wait, accurate to a fraction of a millisecond (Sleep is only good to about 15 ms)
    endAt := NowMs() + ms
    while NowMs() < endAt {
    }
}

CircDiff(a, b, n) {
    d := Abs(a - b)
    return Min(d, n - d)
}

DialUp(s, ox, oy, k) {   ; is the dial on screen? white hub + blue inner circle (12 spots each; the needle may hide a few)
    wh := 0, bl := 0
    for d in DIR12 {
        c := s.Px(ox + Round(5.5 * k * d[1]), oy - Round(5.5 * k * d[2]))
        if Min((c >> 16) & 255, (c >> 8) & 255, c & 255) >= 210
            wh++
        c := s.Px(ox + Round(15 * k * d[1]), oy - Round(15 * k * d[2]))
        if (c & 255) >= 170 && ((c >> 16) & 255) <= 120 && ((c >> 8) & 255) >= 100
            bl++
    }
    return wh >= 5 && bl >= 6
}

ClashWatch() {   ; every 25 ms while a Bey macro runs; a tiny grab decides whether the dial is up, then ClashRound takes over
    global clashSeen, clashBusy, clashLast
    if clashBusy || !running || !IsBeyFamily() || !BS("clash") || !WinActive(WIN)
        return
    if A_TickCount - clashLast < 500 || A_TickCount - launchSeen < 1500
        return
    WinGetClientPos(&cx, &cy, &cw, &ch, WIN)
    k := ch / 360
    hx := cx + Round(CLASHC[1] * cw)
    hy := cy + Round(CLASHC[2] * ch)
    m := Ceil(20 * k)
    s := Snap(hx - m, hy - m, 2 * m + 1, 2 * m + 1)
    if !DialUp(s, m, m, k)
        return
    s := ""
    clashSeen := A_TickCount
    clashBusy := true
    try {
        if !ClashRound(hx, hy, k)
            clashLast := A_TickCount
    } catch as err {
        Log("Clash error: " err.Message)
        clashLast := A_TickCount
    }
    clashBusy := false
}

IsClashGreen(c) => ((c >> 8) & 255) >= 140 && ((c >> 8) & 255) > ((c >> 16) & 255) + 35 && ((c >> 8) & 255) > (c & 255) + 45 && ((c >> 16) & 255) < 170

ClashScan(s, m, n, ox, oy, gr, wh) {   ; marks every ring position that is green (gr) or white (wh); returns how many are white
    nw := 0
    Loop n {
        i := A_Index
        isg := 0, isw := 0
        Loop 3 {
            q := (i - 1) * 3 + A_Index
            c := s.Px(m + ox[q], m + oy[q])
            r := (c >> 16) & 255, g := (c >> 8) & 255, b := c & 255
            if IsClashGreen(c)
                isg := 1
            else if Min(r, g, b) >= 218
                isw := 1
        }
        gr[i] := isg
        wh[i] := isw
        nw += isw
    }
    return nw
}

ClashArc(gr, n, &cen, &half) {   ; true when exactly one green arc of a believable size is on the ring (cen / half in ring steps)
    d := [], e2 := []
    Loop n {   ; close gaps of up to two steps, so the needle crossing the green doesn't split it
        i := A_Index
        p := i = 1 ? n : i - 1
        q := i = n ? 1 : i + 1
        d.Push((gr[p] || gr[i] || gr[q]) ? 1 : 0)
    }
    Loop n {
        i := A_Index
        p := i = 1 ? n : i - 1
        q := i = n ? 1 : i + 1
        e2.Push((d[p] && d[i] && d[q]) ? 1 : 0)
    }
    total := 0
    for v in e2
        total += v
    best := 0, bestLen := 0
    Loop n {
        i := A_Index
        p := i = 1 ? n : i - 1
        if e2[i] && !e2[p] {
            rl := 0, j := i
            while e2[j] && rl < n {
                rl++
                j := j = n ? 1 : j + 1
            }
            if rl > bestLen {
                bestLen := rl
                best := i
            }
        }
    }
    if bestLen < 6 || bestLen > 28 || total - bestLen > 3
        return false
    cen := best + (bestLen - 1) / 2
    if cen > n
        cen -= n
    half := bestLen / 2
    return true
}

ClashNeedle(wh, n) {   ; where the white needle is on the ring (1..n, may be fractional), or 0 when it can't be seen
    best := 0, bestLen := 0
    Loop n {
        i := A_Index
        p := i = 1 ? n : i - 1
        if wh[i] && !wh[p] {
            rl := 0, j := i
            while wh[j] && rl < n {
                rl++
                j := j = n ? 1 : j + 1
            }
            if rl > bestLen {
                bestLen := rl
                best := i
            }
        }
    }
    if !bestLen || bestLen > 14
        return 0
    c := best + (bestLen - 1) / 2
    if c > n
        c -= n
    return c
}

ClashBandR(s, m, k) {   ; the coloured ring sits at a different radius every round (about 22-31, 27-37 ... px at 360 px height), so find it by where the green is. 0 = no green arc
    hits := [], mx := 0
    r := 18
    while r <= 40 {
        h := 0
        Loop 60 {
            a := (A_Index - 1) * 0.1047198
            c := s.Px(m + Round(r * k * Sin(a)), m - Round(r * k * Cos(a)))
            if IsClashGreen(c)
                h++
        }
        hits.Push([r, h])
        mx := Max(mx, h)
        r += 1.5
    }
    if mx < 4
        return 0
    sw := 0, sr := 0
    for p in hits
        if p[2] >= mx * 0.6 {
            sw += p[2]
            sr += p[2] * p[1]
        }
    return sr / sw
}

ClashRing(ox, oy, rc, n, k) {   ; ring sample positions around the hub: three radii (rc-3, rc, rc+3) per angle, so thin gaps don't matter
    ox.Length := 0
    oy.Length := 0
    Loop n {
        ang := (A_Index - 1) * 6.2831853 / n
        for rr in [rc - 3, rc, rc + 3] {
            ox.Push(Round(rr * k * Sin(ang)))
            oy.Push(-Round(rr * k * Cos(ang)))
        }
    }
}

ClashRound(hx, hy, k) {   ; a whole clash (up to 5 rounds, only ~0.4-0.6 s apart): find the green, time the press, repeat. Returns true when Q was pressed at least once.
    global clashSeen, clashCount, clashLast
    n := 120
    m := Ceil(42 * k)
    size := 2 * m + 1
    ; centre on the middle of the white hub (the needle covers a few hub pixels, which only moves it about 1 px)
    s0 := Snap(hx - m, hy - m, size, size)
    sx := 0, sy := 0, cnt := 0, r9 := Ceil(9 * k)
    j := -r9
    while j <= r9 {
        i := -r9
        while i <= r9 {
            if i * i + j * j <= r9 * r9 {
                c := s0.Px(m + i, m + j)
                if Min((c >> 16) & 255, (c >> 8) & 255, c & 255) >= 228 {
                    sx += i
                    sy += j
                    cnt++
                }
            }
            i++
        }
        j++
    }
    s0 := ""
    if cnt < 40 * k * k
        return false
    hx += Round(sx / cnt)
    hy += Round(sy / cnt)
    cam := Snap(hx - m, hy - m, size, size)
    gr := [], wh := [], ox := [], oy := []
    Loop n {
        gr.Push(0)
        wh.Push(0)
    }
    degStep := 360 / n
    presses := 0, prior := 0, tDeg := 0, hDeg := 0
    Critical "On"   ; nothing may interrupt the timing loop
    try {
        Loop 8 {
            ; step 1: the ring radius, then the green arc, seen three times in a row at the same place
            good := 0, cen := 0, half := 0, rc := 0
            t0 := NowMs()
            while NowMs() - t0 < 600 && good < 3 {
                cam.Again(hx - m, hy - m)
                if good = 0 {
                    rc := ClashBandR(cam, m, k)
                    if rc
                        ClashRing(ox, oy, rc, n, k)
                }
                if rc {
                    ClashScan(cam, m, n, ox, oy, gr, wh)
                    if ClashArc(gr, n, &c1, &h1) && (good = 0 || CircDiff(c1, cen, n) <= 2) {
                        cen := c1
                        half := h1
                        good++
                    } else
                        good := 0
                }
                ClashWait(6)
            }
            if good < 3
                break
            tDeg := (cen - 1) * degStep   ; target: the middle of the green, in degrees clockwise from 12 o'clock
            hDeg := half * degStep
            lead := BS("clashlead")
            hist := []
            haveU := false, prevU := 0, pressed := false, wSpeed := prior
            t1 := NowMs(), lastSeenT := t1
            ; step 2: follow the needle and press when its predicted position reaches the middle of the green
            while NowMs() - t1 < 3200 {
                cam.Again(hx - m, hy - m)
                tNow := NowMs()
                ClashScan(cam, m, n, ox, oy, gr, wh)
                nc := ClashNeedle(wh, n)
                if !nc {
                    if tNow - lastSeenT > 400
                        break
                    continue
                }
                lastSeenT := tNow
                raw := (nc - 1) * degStep
                unw := raw
                if hist.Length {
                    dd := raw - hist[hist.Length][3]
                    if dd > 180
                        dd -= 360
                    else if dd < -180
                        dd += 360
                    unw := hist[hist.Length][2] + dd
                }
                hist.Push([tNow, unw, raw])
                if hist.Length > 6
                    hist.RemoveAt(1)
                last := hist[hist.Length]
                dt := last[1] - hist[1][1]
                ; a few samples over a short time give a noisy speed (the needle is read to about 3 degrees): the speed of the last round is steadier
                if hist.Length >= 3 && dt >= 25 && (!prior || dt >= 70) {
                    w := (last[2] - hist[1][2]) / dt * 1000   ; degrees per second, the sign is the direction
                    if Abs(w) < 120 || Abs(w) > 1500
                        continue
                    wSpeed := w
                } else if !prior
                    continue
                dir := wSpeed > 0 ? 1 : -1
                u := Mod((last[2] + wSpeed * lead / 1000 - tDeg) * dir, 360)   ; where the needle will be when the key lands, relative to the middle of the green
                if u < 0
                    u += 360
                if u >= 180
                    u -= 360
                if (haveU && prevU < 0 && u >= 0 && u < 90) || (!haveU && u >= 0 && u <= hDeg * 0.45) {
                    Send "{sc010 down}"
                    ClashWait(25)
                    Send "{sc010 up}"
                    pressed := true
                    break
                }
                prevU := u
                haveU := true
            }
            if !pressed
                break
            presses++
            clashCount++
            prior := wSpeed
            Log("Clash: pressed Q (green at " Round(tDeg) " deg, " Round(hDeg * 2) " wide, ring r " Round(rc, 1) ", needle " Round(Abs(wSpeed)) " deg/s) " clashCount " so far")
            ; the old arc stays up for a frame or two, then a flash, then the next round: wait for it to change instead of pausing 500 ms
            moved := false
            t2 := NowMs()
            while NowMs() - t2 < 400 {
                cam.Again(hx - m, hy - m)
                ClashScan(cam, m, n, ox, oy, gr, wh)
                if !ClashArc(gr, n, &c2, &h2) || CircDiff(c2, cen, n) > 3 {
                    moved := true
                    break
                }
                ClashWait(6)
            }
            if !moved
                break
        }
    } finally {
        Critical "Off"
    }
    clashLast := A_TickCount
    return presses > 0
}

BeyStart(*) {
    global firstTick, matches, sawBattle, hubSince, clashLast
    clashLast := 0
    for k in lastUse
        lastUse[k] := 0
    firstTick := true
    matches := 0
    sawBattle := false
    hubSince := 0
}

BeyStop(*) {
    global battling
    if battling
        Send "{sc021 up}"
    battling := false
}

BeyStat(*) => matches

BeyTick(*) {
    global hubSince, lastQ, lastClick, firstTick, sawBattle, matches, lastFocus, lastSt
    if !WinActive(WIN) {
        BeyStop()
        if Setting("bey", "autofocus") && WinExist(WIN) && A_TickCount - lastFocus > 2500 {   ; take focus back by itself
            lastFocus := A_TickCount
            FocusRoblox()
        }
        return
    }
    st := Seen()
    if st != lastSt {   ; log every screen change so a screenshot shows what the macro saw
        lastSt := st
        Log("Screen: " st)
    }
    if firstTick {   ; step 1: press F to enter the arena, even if the hub colours aren't recognised
        firstTick := false
        if st = "hub" || st = "other" {
            Tap("f")
            hubSince := A_TickCount
            Log("First tick (" st "): pressed F to enter the arena")
            return
        }
    }
    if FightStep(st) {   ; holds F for the whole fight (defense); moves come from MoveWatch
        hubSince := 0
        return
    }
    if st = "splash" {
        SplashPass()
        return
    }
    if st = "victory" && sawBattle {   ; the results screen also means one match is done (auto queue can skip the hub)
        matches++
        sawBattle := false
        Log("Match finished (" matches " so far)")
    }
    if st = "victory" && Setting("bey", "skipvictory") {
        hubSince := 0
        if A_TickCount - lastClick > 1500 {
            ClickAt(VICTBTN[1], VICTBTN[2])   ; the Continue button
            lastClick := A_TickCount
            Log("Victory screen: clicked Continue")
        }
        return
    }
    if st = "hub" {
        if sawBattle {   ; first hub frame after a fight = one match done
            matches++
            sawBattle := false
            Log("Match finished (" matches " so far)")
        }
        if !hubSince
            hubSince := A_TickCount
        if A_TickCount - hubSince > Setting("bey", "hubstuck") * 1000 {
            Tap("f")
            hubSince := A_TickCount
            Log("Stuck on the hub: pressed F again")
        }
    } else {
        hubSince := 0
        if A_TickCount - lastQ >= Setting("bey", "qtap") && A_TickCount - clashSeen > 1500 && A_TickCount - launchSeen > 1500 && st != "playmenu" && st != "challenges" {   ; get-set prompt + launch ring; no blind Q taps while the Clash dial is up
            Tap("q")
            lastQ := A_TickCount
        }
    }
}

; ---------- macro: Bey Rivals challenge farm ----------
; Hub -> PLAY -> Challenges -> PLAY CHALLENGES -> Evolve tab -> one of the five bosses -> FIGHT, then the normal fight, then Continue, forever.
; Every screen is recognised from the picture, so it works from wherever it is started and recovers by itself.
BOSSNAMES := ["God Valkyra", "Blaze Ragnarok", "Kreis Sathan", "Tempest Wyvern", "Drail Fafnir"]
BOSSTAB := [.3476, .4841, .6207, .7572, .8938]    ; centre of each boss tab (fraction of the window width), clicked at height .19
BOSSLIT := [.2918, .4273, .5638, .7004, .8368]    ; a spot on each tab clear of its text, used to read which tab is lit (orange)
FIGHTBTN := [.912, .539]                          ; where the red FIGHT button of every boss page overlaps (measured on all five pages)
chalLast := 0, chalHold := 0, inMatch := false, fightClicks := 0, lostSince := 0, lostLog := 0, menuTries := 0, bossTries := 0

IsOrange(c) {   ; the lit boss tab (measured 245,164,10)
    r := (c >> 16) & 255, g := (c >> 8) & 255, b := c & 255
    return r >= 200 && g >= 90 && g <= 210 && b <= 90 && r - b >= 140
}

SelBoss() {   ; which boss tab is lit (orange), 0 if none
    for i, x in BOSSLIT
        if IsOrange(Grab(x, .1855))
            return i
    return 0
}

FindPlayBtn() {   ; height (fraction) of the purple PLAY CHALLENGES button, found by its colour so a taller or shorter panel doesn't matter; 0 when it isn't on screen
    first := 0, last := 0, y := .5
    while y <= .96 {
        c := Grab(.6, y)
        r := (c >> 16) & 255, g := (c >> 8) & 255, b := c & 255
        if r >= 130 && b >= 170 && g <= 100 && b - g >= 100 && r - g >= 90 {
            if !first
                first := y
            last := y
        }
        y += .015
    }
    return first ? (first + last) / 2 : 0
}

FindFight() {   ; the red FIGHT button, found by its colour: returns [x, y] as fractions of the window, or 0
    WinGetClientPos(&cx, &cy, &cw, &ch, WIN)
    x0 := cx + Round(.8 * cw), y0 := cy + Round(.42 * ch), w := Round(.19 * cw), h := Round(.3 * ch)
    s := Snap(x0, y0, w, h)
    sx := 0, sy := 0, n := 0, yy := 0
    while yy < h {
        xx := 0
        while xx < w {
            c := s.Px(xx, yy)
            if ((c >> 16) & 255) >= 200 && ((c >> 8) & 255) <= 100 && (c & 255) <= 100 {
                sx += xx
                sy += yy
                n++
            }
            xx += 3
        }
        yy += 3
    }
    if n < 40
        return 0
    return [(x0 + sx / n - cx) / cw, (y0 + sy / n - cy) / ch]
}

ChalStart(*) {
    global firstTick, matches, sawBattle, chalLast, chalHold, inMatch, fightClicks, lostSince, lostLog, clashLast, lastSt, menuTries, bossTries
    for k in lastUse
        lastUse[k] := 0
    menuTries := 0
    bossTries := 0
    if WinExist(WIN) {
        WinGetClientPos(, , &cw, &ch, WIN)
        Log("Roblox window " cw "x" ch " (shape " Round(cw / ch, 2) "; the macro is tuned for 1.78 = 16:9), screen scale " Round(A_ScreenDPI / 96 * 100) "%")
    }
    clashLast := 0
    matches := 0
    sawBattle := false
    chalLast := 0
    chalHold := 0
    inMatch := false
    fightClicks := 0
    lostSince := 0
    lostLog := 0
    lastSt := ""
}

ChalStop(*) => BeyStop()

ChalTick(*) {
    global lastQ, lastClick, sawBattle, matches, lastFocus, lastSt, chalLast, chalHold, inMatch, fightClicks, lostSince, lostLog, menuTries, bossTries
    if !WinActive(WIN) {
        BeyStop()
        if BS("autofocus") && WinExist(WIN) && A_TickCount - lastFocus > 2500 {
            lastFocus := A_TickCount
            FocusRoblox()
        }
        return
    }
    st := Seen()
    if st != lastSt {   ; log every screen change so a screenshot shows what the macro saw
        lastSt := st
        Log("Screen: " st)
    }
    if st = "battle" || st = "vs" || st = "winner" {
        inMatch := true
        fightClicks := 0
        bossTries := 0
        lostSince := 0
    }
    if FightStep(st)   ; holds F for the whole fight (defense); moves come from MoveWatch
        return
    if st = "splash" {
        SplashPass()
        return
    }
    if st = "victory" {
        lostSince := 0
        if sawBattle {   ; the results screen = one fight done
            matches++
            sawBattle := false
            Log("Fight finished (" matches " so far)")
        }
        inMatch := false
        if A_TickCount - lastClick > 1500 {
            ClickAt(VICTBTN[1], VICTBTN[2])   ; the Continue button
            lastClick := A_TickCount
            Log("Victory screen: clicked Continue")
        }
        return
    }
    if st = "other" || st = "none" || st = "winner" {   ; prompts, launch ring, cutscenes, and the WINNER screen (a Q tap skips it)
        if inMatch {
            lostSince := 0
            if A_TickCount - lastQ >= BS("qtap") && A_TickCount - clashSeen > 1500 && A_TickCount - launchSeen > 1500 {
                Tap("q")
                lastQ := A_TickCount
            }
        } else {
            if !lostSince
                lostSince := A_TickCount
            if A_TickCount - lostSince > 45000 && A_TickCount - lostLog > 30000 {
                lostLog := A_TickCount
                lostSecs := (A_TickCount - lostSince) // 1000
                Log("Still on a screen the macro doesn't know after " lostSecs " s. Is a pop-up open?")
            }
        }
        return
    }
    ; from here on it is one of the menus: hub, playmenu or challenges
    lostSince := 0
    if sawBattle {   ; back in a menu after a fight without seeing Continue: still one fight done
        matches++
        sawBattle := false
        Log("Fight finished (" matches " so far)")
    }
    if st != "challenges"
        inMatch := false
    if A_TickCount < chalHold || A_TickCount - chalLast < BS("menudelay")
        return
    chalLast := A_TickCount
    if st = "hub" {
        ClickAt(.44, .94)
        Log("Hub: pressed PLAY")
    } else if st = "playmenu" {
        py := FindPlayBtn()
        if py {   ; the purple button is up: press it wherever it is on this panel
            ClickAt(.74, py)
            Log("Play menu: pressed PLAY CHALLENGES")
        } else {
            menuTries++
            if Mod(menuTries, 3) = 0 {   ; the purple button was not recognised by colour: press where it normally is, every third try
                ClickAt(.74, .785)
                Log("Play menu: purple button not found by colour, pressed where it normally is")
            } else {
                ClickAt(.36, .447)
                Log("Play menu: picked Challenges")
            }
        }
    } else if st = "challenges" {
        menuTries := 0
        lit := TabLight()
        if lit != 6 {
            ex := TABX.Length >= 6 ? TABX[6] : .886   ; Evolve is the 6th tab, wherever the row puts it (weekends add an Event tab after it)
            ClickAt(ex, .072)
            Log("Challenges: opened the Evolve tab (" TABX.Length " tabs on screen, lit tab was " lit ")")
        } else {
            want := Min(5, Max(1, BS("target")))
            sel := SelBoss()
            if sel != want && !(sel = 0 && bossTries >= 2) {   ; if the lit tab can't be read at all, trust two clicks and move on
                bossTries++
                ClickAt(BOSSTAB[want], .19)
                Log("Evolve: picked " BOSSNAMES[want] " (lit tab was " sel ")")
            } else {
                f := FindFight()
                fx := f ? f[1] : FIGHTBTN[1]
                fy := f ? f[2] : FIGHTBTN[2]
                ClickAt(fx, fy)
                inMatch := true
                fightClicks++
                bossTries := 0
                Log("Evolve: pressed FIGHT against " BOSSNAMES[want] " (" (f ? "button found by colour" : "default spot") ", try " fightClicks ")")
                if fightClicks >= 6 {
                    fightClicks := 0
                    chalHold := A_TickCount + 20000
                    Log("FIGHT was pressed 6 times and no fight started. Is this challenge available? Waiting 20 s before trying again.")
                }
            }
        }
    }
}

; shortcut: one macro runs at a time (they share one keyboard and one game window), stop before switching
MACROS := []
BEY := {id: "bey", name: "Bey Rivals: NPC farm", statLabel: "MATCHES", start: BeyStart, tick: BeyTick, stop: BeyStop, stat: BeyStat}
BEY.fields := []
BEY.fields.Push({key: "qtap", label: "Q tap interval (ms)", type: "int", def: 700, lo: 100})
BEY.fields.Push({key: "hubstuck", label: "Press F again if stuck on hub (s)", type: "int", def: 45, lo: 5})
BEY.fields.Push({key: "skipvictory", label: "Click Continue on the victory screen", type: "bool", def: 1, lo: 0})
BEY.fields.Push({key: "autofocus", label: "Take focus back automatically", type: "bool", def: 1, lo: 0})
BEY.fields.Push({key: "launch", label: "Time the launch ring from the picture", type: "bool", def: 1, lo: 0})
BEY.fields.Push({key: "clash", label: "Play Clash minigames (Q on the green)", type: "bool", def: 1, lo: 0})
BEY.fields.Push({key: "beyname", label: "Beyblade", type: "list", def: 2, lo: 1, page: "Moves", items: beyNames})
BEY.fields.Push({key: "r", label: "R", type: "slot", def: 1, cd: 8, lo: 0, page: "Moves"})
BEY.fields.Push({key: "g", label: "G", type: "slot", def: 1, cd: 10, lo: 0, page: "Moves"})
BEY.fields.Push({key: "v", label: "V", type: "slot", def: 1, cd: 6, lo: 0, page: "Moves"})
BEY.fields.Push({key: "e", label: "E", type: "slot", def: 1, cd: 6, lo: 0, page: "Moves"})
BEY.fields.Push({key: "space", label: "Space", type: "slot", def: 0, cd: 12, lo: 0, page: "Moves"})
BEY.fields.Push({key: "hudmoves", label: "Read R and G readiness from the HUD", type: "bool", def: 1, lo: 0, page: "Moves"})
BEY.fields.Push({key: "clashlead", label: "Clash timing: press this many ms early", type: "int", def: 45, lo: 0})
BEY.fields.Push({key: "movepress", label: "Presses per move use", type: "int", def: 2, lo: 1})
BEY.fields.Push({key: "movegap", label: "Gap between those presses (ms)", type: "int", def: 200, lo: 50})
MACROS.Push(BEY)

CHAL := {id: "challenge", name: "Bey Rivals: Challenge farm", statLabel: "FIGHTS", start: ChalStart, tick: ChalTick, stop: ChalStop, stat: BeyStat}
CHAL.fields := []
CHAL.fields.Push({key: "target", label: "Boss to fight (1-5)", type: "int", def: 1, lo: 1})
CHAL.fields.Push({key: "qtap", label: "Q tap interval (ms)", type: "int", def: 700, lo: 100})
CHAL.fields.Push({key: "menudelay", label: "Wait between menu clicks (ms)", type: "int", def: 900, lo: 300})
CHAL.fields.Push({key: "autofocus", label: "Take focus back automatically", type: "bool", def: 1, lo: 0})
CHAL.fields.Push({key: "launch", label: "Time the launch ring from the picture", type: "bool", def: 1, lo: 0})
CHAL.fields.Push({key: "clash", label: "Play Clash minigames (Q on the green)", type: "bool", def: 1, lo: 0})
CHAL.fields.Push({key: "clashlead", label: "Clash timing: press this many ms early", type: "int", def: 45, lo: 0})
CHAL.fields.Push({key: "movepress", label: "Presses per move use", type: "int", def: 2, lo: 1})
CHAL.fields.Push({key: "movegap", label: "Gap between those presses (ms)", type: "int", def: 200, lo: 50})
CHAL.fields.Push({key: "beyname", label: "Beyblade", type: "list", def: 2, lo: 1, page: "Moves", items: beyNames})
CHAL.fields.Push({key: "r", label: "R", type: "slot", def: 1, cd: 5, lo: 0, page: "Moves"})
CHAL.fields.Push({key: "g", label: "G", type: "slot", def: 1, cd: 6, lo: 0, page: "Moves"})
CHAL.fields.Push({key: "v", label: "V", type: "slot", def: 1, cd: 5, lo: 0, page: "Moves"})
CHAL.fields.Push({key: "e", label: "E", type: "slot", def: 1, cd: 5, lo: 0, page: "Moves"})
CHAL.fields.Push({key: "space", label: "Space", type: "slot", def: 0, cd: 12, lo: 0, page: "Moves"})
CHAL.fields.Push({key: "hudmoves", label: "Read R and G readiness from the HUD", type: "bool", def: 1, lo: 0, page: "Moves"})
MACROS.Push(CHAL)

MS := Map()   ; macro settings, key "id.field"
LoadSettings() {
    SETTINGS["hotkey"] := IniRead(CFG, "client", "hotkey", "F6")
    SETTINGS["poll"] := IntOf(IniRead(CFG, "client", "poll", 400), 400, 100)
    SETTINGS["ontop"] := IntOf(IniRead(CFG, "client", "ontop", 0), 0)
    SETTINGS["dockresize"] := IntOf(IniRead(CFG, "client", "dockresize", 1), 1, 0)
    SETTINGS["dockw"] := IntOf(IniRead(CFG, "client", "dockw", 440), 440, 300)
    SETTINGS["runmacro"] := IniRead(CFG, "run", "macro", "bey")   ; which macro Start runs: the client writes this before it starts
    for m in MACROS
        for f in m.fields {
            if f.type = "slot" {
                MS[m.id "." f.key "_on"] := IntOf(IniRead(CFG, m.id, f.key "_on", f.def), f.def, 0)
                MS[m.id "." f.key "_cd"] := IntOf(IniRead(CFG, m.id, f.key "_cd", f.cd), f.cd, 0)
            } else
                MS[m.id "." f.key] := IntOf(IniRead(CFG, m.id, f.key, f.def), f.def, f.lo)
        }
}
LoadSettings()
Setting(id, key) => MS[id "." key]

; ---------- run control ----------
running := false, curMacro := "", startedAt := 0, bound := ""

Start(id := "") {
    global running, curMacro, startedAt
    if running
        return
    if id = ""
        id := SETTINGS["runmacro"]
    curMacro := BEY
    for m in MACROS
        if m.id = id
            curMacro := m
    DockRoblox()   ; every start: dock Roblox beside the client, then bring it to the front
    Sleep 300
    FocusRoblox()
    curMacro.start()
    startedAt := A_TickCount
    SetTimer Pulse, SETTINGS["poll"]
    running := true
    Log("Started: " curMacro.name)
}

Stop() {
    global running
    if !running
        return
    SetTimer Pulse, 0
    curMacro.stop()
    running := false
    Log("Stopped")
}

Pulse(*) {
    curMacro.tick()
}

ToggleRun(*) {
    if running
        Stop()
    else
        Start()
}

Bind() {
    global bound
    try {
        if bound
            Hotkey bound, "Off"
        Hotkey SETTINGS["hotkey"], ToggleRun, "On"
        bound := SETTINGS["hotkey"]
    } catch {
        Log("Can't use the hotkey " SETTINGS["hotkey"] ". Pick another one in Settings.")
    }
}

; ---------- talking to the client ----------
WriteFile(name, text) {   ; write then rename, so the client never reads half a file
    tmp := DATA "\" name ".tmp"
    try {
        f := FileOpen(tmp, "w", "UTF-8-RAW")
        f.Write(text)
        f.Close()
        FileMove tmp, DATA "\" name, 1
    }
}

WriteStatus() {
    scr := Seen()
    rob := scr = "none" ? "missing" : WinActive(WIN) ? "front" : "beside"
    t := running ? (A_TickCount - startedAt) // 1000 : 0
    WriteFile "status.json", '{"online":true,"running":' (running ? "true" : "false")
        . ',"paused":' (running && !WinActive(WIN) ? "true" : "false")
        . ',"screen":"' scr '","roblox":"' rob '","matches":' BeyStat() ',"uptime":' t '}'
}

WriteDetect() {
    scr := Seen()
    if scr = "none" {
        WriteFile "detect.json", '{"screen":"none"}'
        return
    }
    WinGetClientPos(, , &cw, &ch, WIN)
    tabs := "", boss := ""
    lit := TabLight()
    for x in TABX
        tabs .= (tabs = "" ? "" : ",") Round(x, 3)
    for x in BOSSLIT
        boss .= (boss = "" ? "" : ",") '"' Hex(x, .1855) '"'
    f := FindFight()
    fs := "none"
    if f
        fs := Round(f[1], 3) "," Round(f[2], 3)
    WriteFile "detect.json", '{"screen":"' scr '","hub":["' Hex(.452, .941) '","' Hex(.558, .941)
        . '"],"battle":["' Hex(.226, .925) '","' Hex(.753, .2) '"],"victory":["' Hex(.437, .905) '","' Hex(.558, .905)
        . '"],"r":' IconBlue("r") ',"g":' IconBlue("g")
        . ',"win":"' cw "x" ch '","tabs":[' tabs '],"tablit":' lit ',"boss":[' boss '],"bosslit":' SelBoss()
        . ',"menu":["' Hex(.06, .91) '","' Hex(.5, .2) '"],"playy":' Round(FindPlayBtn(), 3) ',"fight":"' fs '"}'
}

PollCmd() {
    Loop Files DATA "\cmd.*.txt" {
        cmd := ""
        try cmd := Trim(FileRead(A_LoopFilePath))
        try FileDelete A_LoopFilePath
        switch cmd {
            case "start": Start()
            case "stop": Stop()
            case "dock": DockRoblox()
            case "detect": WriteDetect()
            case "reload":
                LoadSettings()
                Bind()
                if running
                    SetTimer Pulse, SETTINGS["poll"]
                Log("Settings reloaded")
        }
    }
}

ParentWatch() {   ; the engine has no window, so it must not outlive the client
    if PARENT && !ProcessExist(PARENT)
        ExitApp
}

Shutdown(*) {
    try Send "{sc021 up}"   ; never leave F held down
    WriteFile "status.json", '{"online":false}'
}
OnExit Shutdown

DirCreate DATA
Log("Engine " VERSION " ready")
Bind()
SetTimer PollCmd, 150
SetTimer WriteStatus, 500
SetTimer ParentWatch, 2000
SetTimer ClashWatch, 25
SetTimer LaunchWatch, 20
SetTimer MoveWatch, 100
