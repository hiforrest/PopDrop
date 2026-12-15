; Internal reorder persistence only. One worker owns config.ini at a time.
; Other configuration writers drain this queue before opening their transaction.
; An unsuccessful or uncertain commit remains visibly pending until retried
; or explicitly discarded. Never rebase a failed write on an external edit.

InternalReorderSaveState() {
    static state := {Pending: Map(), Job: 0, Baseline: 0, Error: "",
        Serial: 0, Draining: false}
    return state
}

InternalReorderSaveBusy() {
    state := InternalReorderSaveState()
    return state.Pending.Count > 0 || IsObject(state.Job)
}

InternalReorderSaveStatus() {
    state := InternalReorderSaveState()
    if !InternalReorderSaveBusy()
        return ""
    return state.Error != ""
        ? "顺序未保存 · 点击状态栏重试或放弃"
        : "顺序已调整 · 保存中…"
}

RefreshInternalReorderSaveStatus() {
    global StatusText, StatusKind, StatusTimerToken
    text := InternalReorderSaveStatus()
    if text = "" || !IsSet(StatusText) || !IsObject(StatusText)
        return false
    if StatusText.Text != text {
        StatusKind := "background"
        StatusTimerToken += 1
        StatusText.Text := text
    }
    return true
}

QueueInternalReorderSave(kind, id, root, order, breaks := unset) {
    global ConfigPath, LoadedConfigStamp
    state := InternalReorderSaveState()
    if !InternalReorderSaveBusy() {
        if ConfigFileChangedSinceLoad()
            throw Error("配置已在外部修改，请刷新配置后重试排序。")
        baseline := FileRead(ConfigPath, "RAW")
        if GetConfigFileStamp() != LoadedConfigStamp
            throw Error("读取排序配置期间发生外部修改。")
        state.Baseline := baseline
    }
    ; Each logical section retains only its latest desired sequence.
    ; The immutable in-flight batch is never mutated by another gesture.
    key := kind ":" StrLower(id)
    record := {Kind: kind, Id: id, Root: root, Order: order.Clone()}
    if kind = "pinned"
        record.Breaks := IsSet(breaks) ? breaks.Clone() : []
    state.Pending[key] := record
    RefreshInternalReorderSaveStatus()
    if state.Error = "" && !IsObject(state.Job)
        SetTimer(PollInternalReorderSave, -1)
    return true
}

WriteInternalReorderRequest(directory, batch, baseline, configPath) {
    payload := configPath "`n" batch.Count "`n"
    for _, record in batch {
        payload .= record.Kind "`n" record.Id "`n" record.Root "`n"
            . record.Order.Length "`n"
        for path in record.Order
            payload .= path "`n"
        if record.Kind = "pinned"
            payload .= (record.Breaks.Length ? PinnedBreakSignature(record.Breaks) : "-") "`n"
    }
    FileAppend(payload, directory "\request.txt", "UTF-16")
    file := FileOpen(directory "\baseline.bin", "w", "CP0")
    try {
        if file.RawWrite(baseline, baseline.Size) != baseline.Size
            throw Error("无法写入排序事务基线。")
    } finally file.Close()
}

StartInternalReorderSave(state) {
    global ConfigPath
    if IsObject(state.Job) || !state.Pending.Count || state.Error != ""
        return false
    state.Serial += 1
    directory := A_Temp "\PopDrop-reorder-"
        . DllCall("kernel32\GetCurrentProcessId", "uint")
        . "-" MainHotkeyClock() "-" state.Serial
    batch := state.Pending
    try {
        DirCreate(directory)
        WriteInternalReorderRequest(directory, batch, state.Baseline, ConfigPath)
        process := StartScanWorkerProcess(directory "\request.txt", directory,
            "--internal-reorder-save-worker", true)
        state.Job := {Batch: batch, Directory: directory,
            Handle: process.Handle, Started: MainHotkeyClock()}
        state.Pending := Map()
        MainHotkeyTraceMark("internal-reorder-save-start",
            "sections=" batch.Count)
        return true
    } catch as err {
        state.Error := err.Message
        try DirDelete(directory, true)
        return false
    }
}

MergeFailedInternalReorderBatch(state, batch) {
    ; Newer desired sequences win, even when the earlier batch fails.
    for key, record in batch {
        if !state.Pending.Has(key)
            state.Pending[key] := record
    }
}

CompleteInternalReorderSave(state) {
    global ConfigPath, LoadedConfigStamp
    job := state.Job
    if !IsObject(job)
        return false
    ; A real process handle, not a recycled PID, is the completion authority.
    if DllCall("kernel32\WaitForSingleObject", "ptr", job.Handle,
        "uint", 0, "uint") != 0
        return false
    state.Job := 0
    DllCall("kernel32\CloseHandle", "ptr", job.Handle)
    try {
        resultPath := job.Directory "\result.txt"
        if !FileExist(resultPath)
            throw Error("排序保存进程异常退出，未收到提交确认。")
        lines := StrSplit(FileRead(resultPath, "UTF-16"), "`n", "`r")
        if lines.Length < 2 || lines[1] != "OK"
            throw Error(lines.Length >= 2 ? lines[2] : "排序保存失败。")
        committed := FileRead(job.Directory "\committed.bin", "RAW")
        ; Only acknowledge exactly the bytes the transaction committed.
        ; A subsequent external edit must not become our next write baseline.
        if !FileExist(ConfigPath)
            || !BuffersEqual(committed, FileRead(ConfigPath, "RAW"))
            throw Error("保存后配置又被外部修改，未确认当前排序。")
        state.Baseline := committed
        LoadedConfigStamp := lines[2]
        MainHotkeyTraceMark("internal-reorder-save-confirmed",
            "elapsed_ms=" (MainHotkeyClock() - job.Started))
    } catch as err {
        MergeFailedInternalReorderBatch(state, job.Batch)
        state.Error := err.Message
        MainHotkeyTraceMark("internal-reorder-save-failed")
    } finally {
        try DirDelete(job.Directory, true)
    }
    return true
}

PollInternalReorderSave(*) {
    global StatusKind
    state := InternalReorderSaveState()
    previousCritical := A_IsCritical
    Critical("On")
    try {
        SetTimer(PollInternalReorderSave, 0)
        if IsObject(state.Job)
            CompleteInternalReorderSave(state)
        if !IsObject(state.Job) && state.Pending.Count && state.Error = ""
            StartInternalReorderSave(state)
        if InternalReorderSaveBusy() {
            RefreshInternalReorderSaveStatus()
            if state.Error = "" || IsObject(state.Job)
                SetTimer(PollInternalReorderSave, -30)
            return false
        }
        state.Baseline := 0
        state.Error := ""
        StatusKind := "default"
        SetBackgroundStatus("已保存顺序", 3000)
        ; Existing hidden-period policy decides when scan/index maintenance
        ; can persist the now-confirmed snapshot.
        SetTimer(FlushDeferredWorkspaceSnapshotWrites, -750)
        return true
    } finally Critical(previousCritical)
}

FlushInternalReorderSaves(timeoutMs := 15000) {
    state := InternalReorderSaveState()
    if !InternalReorderSaveBusy()
        return true
    if state.Draining
        return false
    previousCritical := A_IsCritical
    Critical("On")
    state.Draining := true
    try {
        started := MainHotkeyClock()
        while InternalReorderSaveBusy() {
            PollInternalReorderSave()
            if state.Error != ""
                return false
            if !InternalReorderSaveBusy()
                return true
            if MainHotkeyClock() - started >= timeoutMs
                return false ; never terminate an uncertain atomic replacement
            Sleep(15)
        }
        return true
    } finally {
        state.Draining := false
        Critical(previousCritical)
    }
}

HandleInternalReorderSaveStatus() {
    state := InternalReorderSaveState()
    if !InternalReorderSaveBusy()
        return false
    if state.Error = ""
        return true
    answer := ShowPanelMsgBox(
        "当前顺序尚未可靠保存：`n" state.Error
        . "`n`n是：重试原事务（不会覆盖外部修改）。"
        . "`n否：放弃未确认顺序，重新读取磁盘配置。"
        . "`n取消：保留当前未保存顺序。", "排序尚未保存",
        "YesNoCancel Icon!")
    if answer = "Yes" {
        state.Error := ""
        RefreshInternalReorderSaveStatus()
        SetTimer(PollInternalReorderSave, -1)
    } else if answer = "No" {
        DiscardInternalReorderSaves()
    }
    return true
}

DiscardInternalReorderSaves() {
    global DeferredWorkspaceSnapshotWrites, ScanCacheWritePending
    global WorkspaceScanSnapshots, WorkspaceFileViewStates
    global CurrentConfigFingerprint, CurrentScanComplete, ScanResultLoaded
    global PanelRenderSignature, RecentRenderSignature, PanelVisible, StatusKind
    state := InternalReorderSaveState()
    if IsObject(state.Job)
        return false
    previousCritical := A_IsCritical
    Critical("On")
    try {
        state.Pending := Map()
        state.Baseline := 0
        state.Error := ""
        SetTimer(PollInternalReorderSave, 0)
        ; No optimistic cache or old Text-source frame may survive a discard.
        DeferredWorkspaceSnapshotWrites.Clear()
        ScanCacheWritePending := false
        WorkspaceScanSnapshots.Clear()
        for _, view in WorkspaceFileViewStates
            view.RenderSignature := ""
        CurrentConfigFingerprint := ""
        CurrentScanComplete := false
        ScanResultLoaded := false
        PanelRenderSignature := ""
        RecentRenderSignature := ""
        LoadSettings()
        LoadDiskScanCache()
        PopulatePanel()
        PopulateRecentSidebar()
        StartBackgroundScan(0, "manual", false)
        StatusKind := "default"
        SetBackgroundStatus("已放弃未确认顺序，重新读取配置", 3000)
        return true
    } catch as err {
        ShowPanelMsgBox("重新读取配置失败：`n" err.Message,
            "排序恢复失败", "Iconx")
        return false
    } finally Critical(previousCritical)
}

ReadInternalReorderRequest(requestPath) {
    lines := StrSplit(FileRead(requestPath, "UTF-16"), "`n", "`r")
    if lines.Length < 2
        throw Error("排序保存请求不完整")
    cursor := 3
    count := Integer(lines[2])
    if count < 1
        throw Error("排序保存请求没有内容")
    batch := []
    Loop count {
        if cursor + 3 > lines.Length
            throw Error("排序保存请求缺少字段")
        kind := lines[cursor], id := lines[cursor + 1]
        root := lines[cursor + 2], length := Integer(lines[cursor + 3])
        cursor += 4
        if (kind != "pinned" && kind != "manual" && kind != "text")
            || id = "" || length < 1 || cursor + length - 1 > lines.Length
            throw Error("排序保存请求字段无效")
        order := []
        Loop length {
            path := lines[cursor]
            cursor += 1
            if path = ""
                throw Error("排序保存请求含空路径")
            order.Push(path)
        }
        record := {Kind: kind, Id: id, Root: root, Order: order}
        if kind = "pinned" {
            if cursor > lines.Length
                throw Error("固定项排序请求缺少换行字段")
            raw := lines[cursor]
            cursor += 1
            if raw = "-"
                raw := ""
            record.Breaks := ParsePinnedBreaks(raw, order.Length)
            if raw != PinnedBreakSignature(record.Breaks)
                throw Error("固定项排序请求含无效换行字段")
        }
        batch.Push(record)
    }
    if cursor != lines.Length + 1
        && !(cursor = lines.Length && lines[cursor] = "")
        throw Error("排序保存请求含额外内容")
    return {ConfigPath: lines[1], Batch: batch}
}

WriteInternalReorderBatch(batch, tempPath) {
    ; Reuse the three existing config section writers and their format rules.
    for record in batch {
        if record.Kind = "pinned"
            WriteWorkspacePinnedOrderConfig(record.Id, record.Order, tempPath,
                record.Breaks)
        else if record.Kind = "manual"
            WriteManualSourceOrder(record.Id, record.Root, record.Order, tempPath)
        else
            WriteTextSourceReorderConfig(record.Id, record.Order, tempPath)
    }
}

RunInternalReorderSaveWorker(requestPath, directory) {
    global ConfigPath, LoadedConfigStamp
    result := ""
    try {
        request := ReadInternalReorderRequest(requestPath)
        ConfigPath := request.ConfigPath
        baseline := FileRead(directory "\baseline.bin", "RAW")
        AtomicConfigEdit(WriteInternalReorderBatch.Bind(request.Batch),
            baseline, directory "\committed.bin")
        result := "OK`n" LoadedConfigStamp
    } catch as err {
        result := "ERROR`n" StrReplace(StrReplace(err.Message, "`r", " "), "`n", " ")
    }
    try {
        FileAppend(result, directory "\result.tmp", "UTF-16")
        FileMove(directory "\result.tmp", directory "\result.txt", 1)
    }
}
