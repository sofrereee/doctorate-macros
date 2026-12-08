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
VERSION := "v0.17 beta"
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

ClickAt(fx, fy) {
    WinGetClientPos(, , &w, &h, WIN)
    MouseMove Round(fx * (w - 1)), Round(fy * (h - 1)), 0
    Sleep 80
    Click
}

Near(c, r, g, b, tol) => Abs(((c >> 16) & 255) - r) <= tol && Abs(((c >> 8) & 255) - g) <= tol && Abs((c & 255) - b) <= tol
if !Near(0x2CB523, 44, 181, 35, 0) || Near(0x000000, 44, 181, 35, 35)
    throw Error("Near() self-check failed")

Hex(fx, fy) => Format("{:06X}", Grab(fx, fy))

Seen() {   ; hub = green PLAY button, battle = blue HP panel + red opponent panel, victory = orange Continue button
    if !WinExist(WIN) || WinGetMinMax(WIN) = -1
        return "none"
    if IsGreen(Grab(.452, .941)) && IsGreen(Grab(.558, .941))
        return "hub"
    if Near(Grab(.226, .925), 0, 54, 98, 45) && Near(Grab(.753, .2), 98, 4, 2, 50)
        return "battle"
    if Near(Grab(.437, .905), 240, 148, 10, 45) && Near(Grab(.558, .905), 243, 155, 25, 45)
        return "victory"
    return "other"
}

Log(msg) {   ; the client reads this file
    try FileAppend FormatTime(, "HH:mm:ss") "  " msg "`n", LOGFILE, "UTF-8"
}

; ---------- macro: Bey Rivals NPC farm ----------
lastFocus := 0, lastSt := ""
battling := false, misses := 0, hubSince := 0, lastQ := 0, lastClick := 0, firstTick := true, sawBattle := false, matches := 0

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

UseMoves() {   ; called every tick during a battle; presses at most one ready move per tick
    b := BEYS[Min(Setting("bey", "beyname"), BEYS.Length)]
    hud := Setting("bey", "hudmoves") && !b.auto   ; Auto mode never reads the HUD: it presses each key on its own timer, whatever the move is called
    for sl in ["r", "g", "v", "e", "space"] {
        if b.moves.Get(sl, "") = "" || !Setting("bey", sl "_on")
            continue
        if A_TickCount - lastUse[sl] < 900   ; give the HUD a moment to switch to its cooldown number
            continue
        if hud && SLOTPT.Has(sl) {
            if IconBlue(sl) < 3
                continue
        } else {
            cd := Setting("bey", sl "_cd")
            if cd < 1 || A_TickCount - lastUse[sl] < cd * 1000 + 300   ; +0.3 s because the HUD counts in whole seconds
                continue
        }
        Tap(sl)
        lastUse[sl] := A_TickCount
        Log("Used " StrUpper(sl) ": " b.moves[sl])
        return
    }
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
    if !running || !curMacro || curMacro.id != "bey" || !Setting("bey", "launch") || !WinActive(WIN)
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

; ---- Clash minigame: a dial with a green zone, a white needle sweeps across it, press Q when the needle is on the green.
; Everything is read from the picture: the macro finds the green zone itself, then presses Q when the needle covers it.
CLASHBOX := [.40, .62, .60, .90]   ; where the dial sits (fractions of the Roblox client area); the hub PLAY button is below this
clashPts := [], clashSeen := 0, clashArmed := false, clashCount := 0, clashScan := 0

ClashWatch() {   ; every 25 ms while the Bey macro runs; one fast screen grab per tick, the rest is read from memory
    global clashPts, clashSeen, clashArmed, clashCount, clashScan
    if !running || !curMacro || curMacro.id != "bey" || !Setting("bey", "clash") || !WinActive(WIN)
        return
    WinGetClientPos(&cx, &cy, &cw, &ch, WIN)
    x1 := cx + Round(CLASHBOX[1] * (cw - 1))
    y1 := cy + Round(CLASHBOX[2] * (ch - 1))
    bw := cx + Round(CLASHBOX[3] * (cw - 1)) - x1 + 1
    bh := cy + Round(CLASHBOX[4] * (ch - 1)) - y1 + 1
    s := Snap(x1, y1, bw, bh)
    if clashPts.Length {
        ng := 0, nw := 0
        for pt in clashPts {
            c := s.Px(cx + Round(pt[1] * (cw - 1)) - x1, cy + Round(pt[2] * (ch - 1)) - y1)
            if IsGreen(c) {
                ng++
            } else if ((c >> 16) & 255) >= 190 && ((c >> 8) & 255) >= 190 && (c & 255) >= 190 {
                nw++   ; white = the needle
            }
        }
        n := clashPts.Length
        if ng + nw >= n * 0.6 && nw <= n * 0.5 {   ; the dial is on screen
            clashSeen := A_TickCount
            if nw = 0 {   ; needle is off the green: ready for its next pass
                clashArmed := true
            } else if clashArmed && ng >= 1 {   ; needle just reached the middle of the green
                clashArmed := false
                Send "{sc010 down}"
                Sleep 30
                Send "{sc010 up}"
                clashCount++
                Log("Clash: pressed Q on the green (" clashCount " so far)")
            }
            return
        }
        clashArmed := false
    }
    ; dial not on screen: now and then look for a green zone (never during the launch countdown)
    if A_TickCount - clashScan < 120 || A_TickCount - launchSeen < 3000
        return
    clashScan := A_TickCount
    pool := []
    j := 0
    while j < bh {
        i := 0
        while i < bw {
            if IsGreen(s.Px(i, j))
                pool.Push([i, j])
            i += 3
        }
        j += 3
    }
    if pool.Length < 8 || pool.Length > 150   ; too small = noise, too big = a green character or wall, not the dial
        return
    mx := 0, my := 0, minx := bw, maxx := 0, miny := bh, maxy := 0
    for pt in pool {
        mx += pt[1], my += pt[2]
        minx := Min(minx, pt[1]), maxx := Max(maxx, pt[1])
        miny := Min(miny, pt[2]), maxy := Max(maxy, pt[2])
    }
    if maxx - minx > cw * 0.12 || maxy - miny > cw * 0.12
        return
    if Seen() != "other"
        return
    mx /= pool.Length
    my /= pool.Length
    far := 0
    for pt in pool
        far := Max(far, Sqrt((pt[1] - mx) ** 2 + (pt[2] - my) ** 2))
    keep := []
    for pt in pool
        if Sqrt((pt[1] - mx) ** 2 + (pt[2] - my) ** 2) <= far * 0.5   ; middle of the green, not its edges
            keep.Push([(x1 + pt[1] - cx) / (cw - 1), (y1 + pt[2] - cy) / (ch - 1)])
    if keep.Length < 3
        return
    clashPts := keep
    Log("Clash dial found (" keep.Length " points to watch)")
}

BeyStart(*) {
    global firstTick, matches, sawBattle, hubSince, clashPts
    clashPts := []   ; re-find the dial on every Start
    for k in lastUse
        lastUse[k] := 0
    firstTick := true
    matches := 0
    sawBattle := false
    hubSince := 0
}

BeyStop(*) {
    global battling, misses
    if battling
        Send "{sc021 up}"
    battling := false
    misses := 0
}

BeyStat(*) => matches

BeyTick(*) {
    global battling, misses, hubSince, lastQ, lastClick, firstTick, sawBattle, matches, lastFocus, lastSt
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
    if st = "battle" {
        misses := 0
        hubSince := 0
        if !battling {
            Send "{sc021 down}"   ; hold F = defense for the whole fight
            battling := true
            sawBattle := true
            Log("Battle started: holding F")
        }
        UseMoves()
        return
    }
    if battling && ++misses < 3   ; ignore the brief white flashes mid-fight
        return
    BeyStop()
    if st = "victory" && sawBattle {   ; the results screen also means one match is done (auto queue can skip the hub)
        matches++
        sawBattle := false
        Log("Match finished (" matches " so far)")
    }
    if st = "victory" && Setting("bey", "skipvictory") {
        hubSince := 0
        if A_TickCount - lastClick > 1500 {
            ClickAt(.5, .905)   ; the Continue button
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
        if A_TickCount - lastQ >= Setting("bey", "qtap") && A_TickCount - clashSeen > 1500 && A_TickCount - launchSeen > 1500 {   ; get-set prompt + launch ring; no blind Q taps while the Clash dial is up
            Tap("q")
            lastQ := A_TickCount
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
MACROS.Push(BEY)

MS := Map()   ; macro settings, key "id.field"
LoadSettings() {
    SETTINGS["hotkey"] := IniRead(CFG, "client", "hotkey", "F6")
    SETTINGS["poll"] := IntOf(IniRead(CFG, "client", "poll", 400), 400, 100)
    SETTINGS["ontop"] := IntOf(IniRead(CFG, "client", "ontop", 0), 0)
    SETTINGS["dockresize"] := IntOf(IniRead(CFG, "client", "dockresize", 1), 1, 0)
    SETTINGS["dockw"] := IntOf(IniRead(CFG, "client", "dockw", 440), 440, 300)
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

Start(id := "bey") {
    global running, curMacro, startedAt
    if running
        return
    curMacro := BEY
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
    WriteFile "detect.json", '{"screen":"' scr '","hub":["' Hex(.452, .941) '","' Hex(.558, .941)
        . '"],"battle":["' Hex(.226, .925) '","' Hex(.753, .2) '"],"victory":["' Hex(.437, .905) '","' Hex(.558, .905)
        . '"],"r":' IconBlue("r") ',"g":' IconBlue("g") '}'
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
