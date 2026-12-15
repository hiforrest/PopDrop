#Requires AutoHotkey v2.0
; 仅由 T05-R01-Perf.ps1 注入隔离副本，正式程序不自动运行本文件。
T05PerfState() {
    static state := {Ready: false, Hwnd: 0, Events: [],
        RealLaunch: EnvGet("POPDROP_T05_REAL_LAUNCH") = "1"}
    return state
}

T05PerfRecord(event, tick, inputTick := 0, path := "", result := "", callMs := 0) {
    state := T05PerfState()
    if state.Ready
        state.Events.Push(tick "`t" event "`t" inputTick "`t" path
            . "`t" result "`t" callMs "`r`n")
}

T05PerfObserveInput(msg, hwnd) {
    ; 在生产指针处理前读取消息时间。仅观测，不改变输入。
    inputTick := MainHotkeyEventTick()
    state := T05PerfState()
    if state.Ready && hwnd = state.Hwnd
        T05PerfRecord(msg = 0x0203 ? "double" : "down",
            MainHotkeyClock(), inputTick)
}

T05PerfLaunch(path) {
    state := T05PerfState()
    started := MainHotkeyClock()
    T05PerfRecord("submit", started, , path)
    try {
        if state.RealLaunch
            Run(path)
    } catch as err {
        ended := MainHotkeyClock()
        T05PerfRecord("result", ended, , path, "failed", ended - started)
        throw err
    }
    ended := MainHotkeyClock()
    T05PerfRecord("result", ended, , path, "accepted", ended - started)
}

T05PerfReady() {
    global FileView, ItemPaths, CurrentScanComplete, WorkerRunning
    state := T05PerfState()
    try {
        ShowAndRefresh()
        deadline := A_TickCount + 30000
        while !CurrentScanComplete || WorkerRunning {
            if A_TickCount >= deadline
                throw Error("初始扫描超过 30 秒")
            Sleep(50)
        }
        Sleep(300)
        expected := EnvGet("POPDROP_T05_FIXTURE")
        row := 0
        for candidate, path in ItemPaths {
            if PathsEqual(path, expected) {
                row := candidate
                break
            }
        }
        if !row
            throw Error("测试文件未出现在活动列表")
        FileView.Modify(row, "Vis")
        rect := GetListItemRect(FileView.Hwnd, row)
        if !IsObject(rect)
            throw Error("无法取得测试文件的原生行矩形")
        y := Floor((rect.Top + rect.Bottom) / 2)
        point := 0
        for offset in [5, 12, 25, 45, 80, 120, 160] {
            x := rect.Left + offset
            if PointInsideControl(FileView.Hwnd, x, y)
                && HitTestListRow(FileView.Hwnd, x, y) = row {
                point := ClientToScreenPoint(FileView.Hwnd, x, y)
                break
            }
        }
        if !IsObject(point)
            throw Error("没有可用的原生文件点击位置")
        state.Hwnd := FileView.Hwnd
        state.Ready := true
        FileAppend("x`ty`thwnd`tdouble_click_ms`r`n"
            . point.X "`t" point.Y "`t" state.Hwnd "`t"
            . DllCall("user32\GetDoubleClickTime", "uint") "`r`n",
            A_ScriptDir "\t05-ready.tsv", "UTF-8")
        SetTimer(T05PerfStopPoll, 100)
    } catch as err {
        FileAppend("UNAVAILABLE（无法判定）：" err.Message "`n",
            A_ScriptDir "\t05-probe-error.txt", "UTF-8")
        ExitApp(1)
    }
}

T05PerfStopPoll() {
    if !FileExist(A_ScriptDir "\t05-stop")
        return
    SetTimer(T05PerfStopPoll, 0)
    state := T05PerfState()
    state.Ready := false
    file := FileOpen(A_ScriptDir "\t05-events.tsv", "w", "UTF-8")
    try {
        file.Write("tick_ms`tevent`tinput_tick`tpath`tresult`tcall_ms`r`n")
        for line in state.Events
            file.Write(line)
    } finally file.Close()
    ; 仅在正常停止分支且事件文件已关闭后写确认；探测失败的 ExitApp(1) 不会写入。
    FileAppend(DllCall("kernel32\GetCurrentProcessId", "uint") "`t"
        . state.Events.Length "`r`n", A_ScriptDir "\t05-stop-ack.tsv", "UTF-8")
    ExitApp(0)
}
