#Requires AutoHotkey v2.0
; 仅由 T04-R01-Perf.ps1 注入隔离副本；不在正式 PopDrop 中自动执行。
T04PerfMark(kind, category, index, extra := "") {
    MainHotkeyTraceMark("settings-perf-" kind,
        category "|" index "|" extra)
}

T04PerfRun() {
    global ConfigPath, Workspaces, ActiveWorkspaceId, CurrentScanComplete
    global WorkerRunning, SettingsController
    resultPath := A_ScriptDir "\t04-probe-result.txt"
    try {
        ShowAndRefresh()
        deadline := A_TickCount + 30000
        while !CurrentScanComplete || WorkerRunning {
            if A_TickCount >= deadline
                throw Error("初始扫描未在 30 秒内完成")
            Sleep(50)
        }
        Sleep(200)
        Loop 30 {
            i := A_Index
            c := OpenSettingsGui()
            ShowSettingsPage(c, 4)
            Sleep(30)
            nextGap := Mod(i, 2) ? 15 : 14
            T04PerfMark("begin", "edit", i)
            c.ThumbnailHorizontalGap.Value := nextGap
            InterfaceControlChanged(c)
            DllCall("user32\RedrawWindow", "ptr", c.ThumbnailHorizontalGap.Hwnd,
                "ptr", 0, "ptr", 0, "uint", 0x185, "int")
            ok := c.Draft.General.ThumbnailHorizontalGap = nextGap
            T04PerfMark("end", "edit", i, ok ? "PASS" : "FAIL")
            T04PerfMark("begin", "save", i)
            ok := SaveSettingsDraftCore(c, true)
            ok := ok && !IsObject(SettingsController)
                && IniRead(ConfigPath, "General", "ThumbnailHorizontalGap", "") = nextGap
            T04PerfMark("end", "save", i, ok ? "PASS" : "FAIL")
            if !ok
                throw Error("设置保存结果错误，第 " i " 次")
            Sleep(30)
        }
        c := OpenSettingsGui()
        OpenWorkspaceManager(c)
        manager := c.T04PerfManager
        manager.List.Modify(1, "Select Focus Vis")
        id := c.Draft.Workspaces[1].Id
        active := ActiveWorkspaceId
        Loop 30 {
            i := A_Index
            direction := Mod(i, 2) ? 1 : -1
            expectedRow := direction = 1 ? 2 : 1
            T04PerfMark("begin", "order", i)
            MoveWorkspaceFromManager(c, manager, direction)
            ids := ParseStableIdOrder(IniRead(ConfigPath, "Workspaces", "Order", ""))
            ok := ids[expectedRow] = id && Workspaces[expectedRow].Id = id
                && c.Draft.Workspaces[expectedRow].Id = id
                && SelectedWorkspaceManagerRow(c, manager) = expectedRow
                && ActiveWorkspaceId = active
            T04PerfMark("end", "order", i, ok ? "PASS" : "FAIL")
            if !ok
                throw Error("工作区排序结果错误，第 " i " 次")
            Sleep(30)
        }
        CloseSettingsChild(c, c.Child)
        RequestCloseSettings(c)
        ; Scan dispatch may be deferred until hide; record it separately.
        T04PerfMark("begin", "scan-after-hide", 1)
        HidePanel()
        deadline := A_TickCount + 30000
        Sleep(300)
        while WorkerRunning {
            if A_TickCount >= deadline
                throw Error("隐藏后的刷新超过 30 秒")
            Sleep(50)
        }
        T04PerfMark("end", "scan-after-hide", 1, "PASS")
        FileAppend("PASS`n", resultPath, "UTF-8")
        ExitApp(0)
    } catch as err {
        FileAppend("FAIL: " err.Message "`n", resultPath, "UTF-8")
        ExitApp(1)
    }
}
