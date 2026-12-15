; T05 本地可选诊断。默认关闭；不写配置、不发送网络请求、不读取文本块正文。
; Windows 退出时一次写出，避免每次鼠标输入都同步写盘。
FileOpenTraceState() {
    static state := EnvGet("POPDROP_FILE_OPEN_TRACE") = "1"
        ? {Lines: [], Targets: Map(), Next: 1, Dropped: 0} : 0
    return state
}

FileOpenTraceField(target, name, fallback := "") {
    return IsObject(target) && HasProp(target, name) ? target.%name% : fallback
}

FileOpenTraceEscape(value) {
    return StrReplace(StrReplace(StrReplace(value "", "`t", " "), "`r", " "), "`n", " ")
}

FileOpenTraceMark(event, detail := "", target := 0, path := "") {
    global ActiveWorkspaceId, ActiveWorkspaceType, ViewMode
    global PanelRenderGeneration, PanelWorkspaceSwitchGeneration, PanelVisible
    state := FileOpenTraceState()
    if !IsObject(state)
        return
    previousCritical := A_IsCritical
    Critical("On")
    try {
        if path = ""
            path := FileOpenTraceField(target, "Path")
        targetId := ""
        if path != "" {
            key := PathKey(path)
            if !state.Targets.Has(key)
                state.Targets[key] := state.Targets.Count + 1
            targetId := state.Targets[key]
        }
        ; 文本工作区中的文件名可能由正文生成。只保留会话内匿名目标编号。
        if FileOpenTraceField(target, "TextWorkspace", IsTextWorkspace())
            path := ""
        selected := FileOpenTraceField(target, "Selection", 0)
        fields := [MainHotkeyClock(), event,
            FileOpenTraceField(target, "Serial"),
            FileOpenTraceField(target, "InputTick"),
            ActiveWorkspaceId, ActiveWorkspaceType, ViewMode,
            PanelRenderGeneration, PanelWorkspaceSwitchGeneration, PanelVisible ? 1 : 0,
            FileOpenTraceField(target, "WorkspaceId"),
            FileOpenTraceField(target, "Hwnd"), FileOpenTraceField(target, "Row"),
            targetId, path, FileOpenTraceField(target, "Modifiers"),
            FileOpenTraceField(target, "DoubleClick"),
            FileOpenTraceField(target, "Dragging"),
            FileOpenTraceField(target, "Marquee"),
            FileOpenTraceField(target, "Cancelled"),
            IsObject(selected) ? selected.Length : "",
            DllCall("user32\GetCapture", "ptr"), detail]
        line := ""
        for index, value in fields
            line .= (index = 1 ? "" : "`t") FileOpenTraceEscape(value)
        ; 滚动保留最近 50000 条，长期运行后仍能保存最新故障。
        if state.Lines.Length < 50000
            state.Lines.Push(line "`r`n")
        else {
            state.Lines[state.Next] := line "`r`n"
            state.Next := Mod(state.Next, 50000) + 1
            state.Dropped += 1
        }
    } catch {
        ; 日志本身失败不得破坏生产交互。
        state.Dropped += 1
    } finally Critical(previousCritical)
}

FileOpenTraceNotification(event, hwnd, row) {
    global FilePointerGesture
    if !IsObject(FileOpenTraceState())
        return
    target := IsObject(FilePointerGesture) && FilePointerGesture.Hwnd = hwnd
        && FilePointerGesture.Row = row ? FilePointerGesture : {Hwnd: hwnd, Row: row}
    FileOpenTraceMark(event, "tracked=" (IsTrackedFileViewHwnd(hwnd) ? 1 : 0), target)
}

FileOpenTraceFlush() {
    state := FileOpenTraceState()
    if !IsObject(state)
        return
    try {
        pid := DllCall("kernel32\GetCurrentProcessId", "uint")
        path := A_Temp "\popdrop-file-open-" pid ".tsv"
        header := "tick_ms`tevent`tserial`tinput_tick`tactive_workspace`tworkspace_type"
            . "`tview_mode`trender_generation`tswitch_generation`tvisible"
            . "`ttarget_workspace`thwnd`trow`ttarget_id`tpath`tmodifiers"
            . "`tdouble_click`tdragging`tmarquee`tcancelled`tselected_count`tcapture_hwnd`tdetail`r`n"
        if FileExist(path)
            FileDelete(path)
        file := FileOpen(path, "w", "UTF-8")
        try {
            file.Write(header)
            Loop state.Lines.Length {
                index := Mod(state.Next + A_Index - 2, state.Lines.Length) + 1
                file.Write(state.Lines[index])
            }
            ; 独立结尾记录，达到上限时也不会丢失截断提示。
            summary := MainHotkeyClock() "`ttrace-summary"
            Loop 20
                summary .= "`t"
            file.Write(summary "`tdropped=" state.Dropped "`r`n")
        } finally file.Close()
    } catch {
        ; 诊断文件不可写不阻止正常退出。
    }
}
