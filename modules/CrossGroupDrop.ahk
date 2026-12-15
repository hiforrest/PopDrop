; Internal cross-group file transfers. The UI owns the queue and publishes
; confirmed results; the worker owns only filesystem/Shell operations.
CrossGroupDropQueue() {
    static queue := {Pending: [], Active: 0, Serial: 0, Polling: false,
        FocusJob: 0}
    return queue
}

CrossGroupDropBusy() {
    queue := CrossGroupDropQueue()
    return queue.Pending.Length > 0 || IsObject(queue.Active) || queue.Polling
}

QueueCrossGroupDrop(operation, paths, targetPath, context) {
    global ActiveInternalDragContext, Panel, PanelVisible, WindowMode
    global WINDOW_MODE_TEMPORARY
    queue := CrossGroupDropQueue()
    if CrossGroupDropBusy()
        throw Error("已有跨栏文件操作进行中，请等待明确结果后重试。")
    if (operation != "copy" && operation != "move") || !paths.Length
        throw Error("没有可受理的跨栏文件操作。")
    queue.Serial += 1
    job := {Id: queue.Serial, Operation: operation, Paths: paths.Clone(),
        TargetPath: targetPath, Context: context, Directory: "", Handle: 0,
        Pid: 0, SourceReturned: !IsObject(ActiveInternalDragContext),
        UserLeft: false, LeaveReason: "", FocusFinished: false,
        FocusFinishedTick: 0, FocusStableTick: 0, IntentHooksReady: false}
    if PanelVisible && IsObject(Panel) && WindowMode = WINDOW_MODE_TEMPORARY {
        queue.FocusJob := job
        job.IntentHooksReady := CrossGroupDropStartIntentHooks()
        SetTimer(CrossGroupDropSettleFocus, 100)
        CrossGroupDropTraceFocus("focus-begin")
    }
    queue.Pending.Push(job)
    SetTimer(PollCrossGroupDrop, 25)
    action := operation = "copy" ? "复制" : "移动"
    try SetCrossGroupAcceptedStatus("已受理：" action " " paths.Length " 个项目到「"
        . context.TargetName "」，等待完成…")
    MainHotkeyTraceMark("cross-group-drop-accepted", "job=" job.Id)
    return {Accepted: true, Success: 0, Failed: 0, Changed: false}
}

; The target's Drop callback can return before DoDragDrop and the source's
; focus restoration finish. Do not launch the Shell worker in that gap.
CrossGroupDropSourceReturned() {
    queue := CrossGroupDropQueue()
    if !queue.Pending.Length
        return
    job := queue.Pending[1]
    if job.SourceReturned
        return
    job.SourceReturned := true
    CrossGroupDropTraceFocus("source-returned")
}

CrossGroupDropWorkerOwnsWindow(hwnd, pid) {
    if !pid
        return false
    Loop 16 {
        if !hwnd
            break
        processId := 0
        DllCall("user32\GetWindowThreadProcessId", "ptr", hwnd,
            "uint*", &processId, "uint")
        if processId = pid
            return true
        hwnd := DllCall("user32\GetWindow", "ptr", hwnd,
            "uint", 4, "ptr") ; GW_OWNER
    }
    return false
}

; Mouse motion, release and programmatic activation are not user intent.
; Only a new, deliberate input outside the panel/worker or an explicit
; app-switch shortcut relinquishes the focus handoff.
CrossGroupDropShouldProtectAutoHide(sourceReturned, userLeft) {
    return !sourceReturned || !userLeft
}

CrossGroupDropProtectsAutoHide(foreground) {
    job := CrossGroupDropQueue().FocusJob
    return IsObject(job)
        && CrossGroupDropShouldProtectAutoHide(job.SourceReturned, job.UserLeft)
}

CrossGroupDropMouseIntent(message, flags, inside) {
    ; WM_LBUTTONDOWN/RBUTTONDOWN/MBUTTONDOWN/XBUTTONDOWN only.
    if (flags & 0x3) || (message != 0x201 && message != 0x204
        && message != 0x207 && message != 0x20B)
        return ""
    return inside ? "inside-click" : "outside-click"
}

CrossGroupDropKeyboardIntent(message, vk, flags, inside, ctrlDown) {
    if (flags & 0x12) || (message != 0x100 && message != 0x104)
        return "" ; injected input or key-up
    if ((flags & 0x20) && (vk = 9 || vk = 0x1B))
        || (ctrlDown && vk = 0x1B) || vk = 0x5B || vk = 0x5C
        return "app-switch"
    if (vk >= 0xA0 && vk <= 0xA5) || vk = 0x10 || vk = 0x11 || vk = 0x12
        return "" ; a drag modifier alone is not a departure
    return inside ? "" : "outside-key"
}

CrossGroupDropIntentHooks() {
    static hooks := {Mouse: 0, Keyboard: 0, MouseCallback: 0, KeyboardCallback: 0}
    return hooks
}

CrossGroupDropStartIntentHooks() {
    hooks := CrossGroupDropIntentHooks()
    if hooks.Mouse && hooks.Keyboard
        return true
    try {
        if !hooks.MouseCallback
            hooks.MouseCallback := CallbackCreate(CrossGroupDropMouseHook, "Fast", 3)
        if !hooks.KeyboardCallback
            hooks.KeyboardCallback := CallbackCreate(CrossGroupDropKeyboardHook, "Fast", 3)
        module := DllCall("kernel32\GetModuleHandleW", "ptr", 0, "ptr")
        if !hooks.Mouse
            hooks.Mouse := DllCall("user32\SetWindowsHookExW", "int", 14,
                "ptr", hooks.MouseCallback, "ptr", module, "uint", 0, "ptr")
        if !hooks.Keyboard
            hooks.Keyboard := DllCall("user32\SetWindowsHookExW", "int", 13,
                "ptr", hooks.KeyboardCallback, "ptr", module, "uint", 0, "ptr")
        if hooks.Mouse && hooks.Keyboard
            return true
    } catch {
        ; If unavailable, settle on a bounded fallback after the worker ends.
    }
    CrossGroupDropStopIntentHooks()
    return false
}

CrossGroupDropStopIntentHooks() {
    hooks := CrossGroupDropIntentHooks()
    if hooks.Mouse && DllCall("user32\UnhookWindowsHookEx", "ptr", hooks.Mouse, "int")
        hooks.Mouse := 0
    if hooks.Keyboard && DllCall("user32\UnhookWindowsHookEx", "ptr", hooks.Keyboard, "int")
        hooks.Keyboard := 0
}

CrossGroupDropCleanupIntentHooks() {
    CrossGroupDropForgetPanelFocus("shutdown")
    hooks := CrossGroupDropIntentHooks()
    ; Do not free a callback if Windows has not confirmed its unhook.
    if !hooks.Mouse && hooks.MouseCallback {
        CallbackFree(hooks.MouseCallback)
        hooks.MouseCallback := 0
    }
    if !hooks.Keyboard && hooks.KeyboardCallback {
        CallbackFree(hooks.KeyboardCallback)
        hooks.KeyboardCallback := 0
    }
}

CrossGroupDropIntentWindowInside(hwnd, job) {
    if !hwnd
        return false
    root := DllCall("user32\GetAncestor", "ptr", hwnd, "uint", 2, "ptr")
    if root
        hwnd := root
    return IsOwnedByPanel(hwnd)
        || AutoHideForegroundBelongsToCurrentProcess(hwnd)
        || (job.Handle && CrossGroupDropWorkerOwnsWindow(hwnd, job.Pid))
}

; These low-level callbacks never consume input, activate windows, log keys
; or perform I/O. They only update the current handoff's intent flag.
CrossGroupDropMouseHook(code, message, data) {
    if code >= 0 {
        try {
            job := CrossGroupDropQueue().FocusJob
            if IsObject(job)
                && CrossGroupDropMouseIntent(message, NumGet(data, 12, "uint"), false) != "" {
                hwnd := DllCall("user32\WindowFromPoint", "int64",
                    NumGet(data, 0, "int64"), "ptr")
                inside := CrossGroupDropIntentWindowInside(hwnd, job)
                job.UserLeft := !inside
                job.LeaveReason := inside ? "" : "outside-click"
            }
        } catch {
        }
    }
    return DllCall("user32\CallNextHookEx", "ptr", 0, "int", code,
        "uptr", message, "ptr", data, "ptr")
}

CrossGroupDropKeyboardHook(code, message, data) {
    if code >= 0 {
        try {
            job := CrossGroupDropQueue().FocusJob
            if IsObject(job) {
                flags := NumGet(data, 8, "uint")
                if !(flags & 0x12) && (message = 0x100 || message = 0x104) {
                    inside := CrossGroupDropIntentWindowInside(AutoHideForegroundWindow(), job)
                    ctrlDown := !!(DllCall("user32\GetAsyncKeyState", "int", 0x11, "short") & 0x8000)
                    intent := CrossGroupDropKeyboardIntent(message,
                        NumGet(data, 0, "uint"), flags, inside, ctrlDown)
                    if intent != "" {
                        job.UserLeft := true
                        job.LeaveReason := intent
                    }
                }
            }
        } catch {
        }
    }
    return DllCall("user32\CallNextHookEx", "ptr", 0, "int", code,
        "uptr", message, "ptr", data, "ptr")
}

CrossGroupDropTraceFocus(event, foreground := unset) {
    global Panel
    if !IsObject(MainHotkeyTraceState())
        return
    try {
        job := CrossGroupDropQueue().FocusJob
        fg := IsSet(foreground) ? foreground : AutoHideForegroundWindow()
        pid := 0
        if fg
            DllCall("user32\GetWindowThreadProcessId", "ptr", fg,
                "uint*", &pid, "uint")
        hwnd := IsObject(Panel) ? Panel.Hwnd : 0
        visible := hwnd && DllCall("user32\IsWindowVisible", "ptr", hwnd, "int")
        detail := "fg=" fg ";fg_pid=" pid ";panel=" hwnd ";native_visible=" (!!visible)
        if IsObject(job)
            detail .= ";job=" job.Id ";worker_pid=" job.Pid
                . ";source_returned=" job.SourceReturned ";user_left=" job.UserLeft
                . ";reason=" job.LeaveReason ";finished=" job.FocusFinished
                . ";hooks=" job.IntentHooksReady
        MainHotkeyTraceMark("cross-group-" event, detail)
    } catch {
    }
}

CrossGroupDropForgetPanelFocus(reason := "explicit-hide-or-mode") {
    queue := CrossGroupDropQueue()
    if IsObject(queue.FocusJob)
        CrossGroupDropTraceFocus("focus-clear-" reason)
    queue.FocusJob := 0
    SetTimer(CrossGroupDropSettleFocus, 0)
    CrossGroupDropStopIntentHooks()
}

CrossGroupDropMaySettleFocus(panelForeground, refreshPending, stableMs) {
    return panelForeground && !refreshPending && stableMs >= 750
}

CrossGroupDropSettleFocus(*) {
    global Panel, PanelVisible, PendingFileOperationRefresh
    job := CrossGroupDropQueue().FocusJob
    if !IsObject(job) {
        SetTimer(CrossGroupDropSettleFocus, 0)
        return
    }
    if !job.FocusFinished
        return
    if !PanelVisible || !IsObject(Panel)
        || !DllCall("user32\IsWindowVisible", "ptr", Panel.Hwnd, "int") {
        CrossGroupDropForgetPanelFocus("not-visible")
        return
    }
    fg := AutoHideForegroundWindow()
    if job.UserLeft {
        CrossGroupDropForgetPanelFocus("user-left")
        return
    }
    now := A_TickCount
    if fg = Panel.Hwnd && !PendingFileOperationRefresh {
        if !job.FocusStableTick
            job.FocusStableTick := now
        if CrossGroupDropMaySettleFocus(true, PendingFileOperationRefresh,
            ElapsedTickMilliseconds(job.FocusStableTick, now))
            CrossGroupDropForgetPanelFocus("foreground-stable")
    } else
        job.FocusStableTick := 0
    ; A hook installation failure must not disable temporary mode forever.
    if IsObject(CrossGroupDropQueue().FocusJob) && !job.IntentHooksReady
        && ElapsedTickMilliseconds(job.FocusFinishedTick, now) >= 1500
        CrossGroupDropForgetPanelFocus("hook-fallback")
}

CrossGroupDropFinishFocus(job) {
    global Panel, PanelVisible, WindowMode, WINDOW_MODE_TEMPORARY
    global AutoHidePanelShownTick, AutoHideNativeShownTick
    queue := CrossGroupDropQueue()
    if !IsObject(queue.FocusJob) || queue.FocusJob != job
        return
    job.FocusFinished := true
    job.FocusFinishedTick := A_TickCount
    job.FocusStableTick := 0
    CrossGroupDropTraceFocus("focus-worker-finished")
    if !PanelVisible || !IsObject(Panel) || WindowMode != WINDOW_MODE_TEMPORARY
        || !DllCall("user32\IsWindowVisible", "ptr", Panel.Hwnd, "int") {
        CrossGroupDropForgetPanelFocus("not-visible")
        return
    }
    if job.UserLeft {
        CrossGroupDropForgetPanelFocus("user-left")
        return
    }
    ; Restore at most once. Do not clear the guard merely because activation
    ; was attempted: Windows may reject it or another refresh may be pending.
    foreground := AutoHideForegroundWindow()
    if foreground != Panel.Hwnd && !IsOwnedByPanel(foreground) {
        AutoHidePanelShownTick := A_TickCount
        AutoHideNativeShownTick := A_TickCount
        try WinActivate("ahk_id " Panel.Hwnd)
    }
    StartAutoHideWatchdog()
    CrossGroupDropTraceFocus("focus-restore-return")
}

SetCrossGroupAcceptedStatus(text) {
    global StatusText, StatusKind, CurrentStatusAction, StatusTimerToken
    global LastOpenAppUndoState
    if !IsObject(StatusText)
        return
    ; Do not call RedrawFooterTextControls here: the reorder-save indicator
    ; could replace the acceptance text before it ever reaches the screen.
    ; Its ordinary timer and retry/abandon action remain intact.
    CurrentStatusAction := 0
    LastOpenAppUndoState := 0
    StatusKind := "user"
    StatusTimerToken += 1
    StatusText.Text := text
    DllCall("user32\InvalidateRect", "ptr", StatusText.Hwnd,
        "ptr", 0, "int", 1)
    DllCall("user32\UpdateWindow", "ptr", StatusText.Hwnd)
}

PollCrossGroupDrop(*) {
    global ActiveDropSession, PanelRenderInProgress, ConfigEditInProgress
    global ActiveWorkspaceId, FileView, PanelVisible
    queue := CrossGroupDropQueue()
    if queue.Polling || IsObject(ActiveDropSession) || PanelRenderInProgress
        || ConfigEditInProgress || InternalReorderActive()
        || IncomingDropProtectsAutoHide()
        || (queue.Pending.Length && !queue.Pending[1].SourceReturned)
        return
    queue.Polling := true
    try {
        if IsObject(queue.Active) {
            job := queue.Active
            wait := DllCall("kernel32\WaitForSingleObject",
                "ptr", job.Handle, "uint", 0, "uint")
            if wait = 0x102
                return
            if wait != 0 && ProcessExist(job.Pid) {
                if !HasProp(job, "WaitError") {
                    job.WaitError := true
                    SetUserStatus("跨栏操作进程状态无法确认；请检查源文件和目标，勿重复操作。")
                }
                return ; do not start overlapping work on an unconfirmed handle
            }
            DllCall("kernel32\CloseHandle", "ptr", job.Handle)
            job.Handle := 0
            try {
                result := ReadCrossGroupDropResult(job.Directory "\result.txt")
                state := result.State
                ; The worker cannot read live workspace pin state.
                pinned := []
                for path in state.PinnedMappingFailures {
                    if IsPathPinnedInAnyWorkspace(path)
                        pinned.Push(path)
                }
                state.PinnedMappingFailures := pinned
                viewState := 0
                if StrLower(job.Context.WorkspaceId) = StrLower(ActiveWorkspaceId)
                    && IsObject(FileView)
                    viewState := CaptureViewState(job.Paths)
                MainHotkeyTraceMark("cross-group-native-result",
                    "job=" job.Id ";prepare_ms=" result.PrepareMs
                    . ";shell_ms=" result.ShellMs ";success=" state.Success
                    . ";failed=" state.Failed ";aborted=" state.Aborted)
                completion := CompleteShellFileOperation(job.Operation,
                    job.TargetPath, job.Context, result.Prepared, state, viewState, true)
                MainHotkeyTraceMark("cross-group-result-published",
                    "job=" job.Id ";success=" completion.Success
                    . ";failed=" completion.Failed ";skipped=" completion.Skipped
                    . ";aborted=" completion.Aborted)
                if !PanelVisible && (state.Error != "" || state.Failed)
                    TrayTip("请打开 PopDrop 检查操作结果。", "跨栏文件操作未完全完成")
                try DirDelete(job.Directory, true)
            } catch as err {
                ; A worker may have changed files before losing its result.
                ; Never claim success or automatically replay this request.
                SetActionStatus("跨栏操作结果未确认；请检查源文件、目标和固定项，勿直接重试",
                    OpenFolderInFileManager.Bind(job.TargetPath))
                MainHotkeyTraceMark("cross-group-result-uncertain", "job=" job.Id)
                try StartBackgroundScan(0, "file-operation", false)
                ShowPanelMsgBox("跨栏文件操作结果未确认：`n" err.Message
                    . "`n请检查源文件、目标文件夹和固定项后再决定是否重试。"
                    . "`n诊断目录：" job.Directory, "跨栏操作需要检查", "Icon!")
            } finally {
                try CrossGroupDropFinishFocus(job)
                finally queue.Active := 0
            }
        }
        if !IsObject(queue.Active) && queue.Pending.Length {
            job := queue.Pending.RemoveAt(1)
            job.Directory := A_Temp "\PopDrop-cross-drop-"
                . DllCall("kernel32\GetCurrentProcessId", "uint")
                . "-" MainHotkeyClock() "-" job.Id
            try {
                DirCreate(job.Directory)
                WriteCrossGroupDropRequest(job.Directory, job.Operation,
                    job.Paths, job.TargetPath, job.Context.TargetSourceId,
                    job.Context.InternalItems)
                process := StartScanWorkerProcess(job.Directory "\request.txt",
                    job.Directory, "--cross-group-drop-worker", true)
                job.Handle := process.Handle
                job.Pid := process.Pid
                queue.Active := job
                MainHotkeyTraceMark("cross-group-worker-start", "job=" job.Id)
                CrossGroupDropTraceFocus("focus-worker-start")
            } catch as err {
                try DirDelete(job.Directory, true)
                SetUserStatus("跨栏文件操作未启动：" err.Message)
                MainHotkeyTraceMark("cross-group-worker-start-failed", "job=" job.Id)
                try CrossGroupDropFinishFocus(job)
            }
        }
        if !queue.Pending.Length && !IsObject(queue.Active)
            SetTimer(PollCrossGroupDrop, 0)
    } finally queue.Polling := false
}

; Length-prefixed UTF-16 fields preserve whitespace, Unicode, and multiline
; diagnostic text without escaping path strings or using a command shell.
WriteCrossGroupDropPacket(path, fields) {
    payload := ""
    for field in fields {
        text := field ""
        payload .= StrLen(text) ":" text
    }
    FileAppend(payload, path, "UTF-16")
}

ReadCrossGroupDropPacket(path) {
    payload := FileRead(path, "UTF-16")
    fields := []
    cursor := 1
    while cursor <= StrLen(payload) {
        colon := InStr(payload, ":", false, cursor)
        if !colon
            throw Error("跨栏操作数据包缺少字段长度。")
        lengthText := SubStr(payload, cursor, colon - cursor)
        if !RegExMatch(lengthText, "^\d{1,9}$")
            throw Error("跨栏操作数据包字段长度无效。")
        length := Integer(lengthText)
        cursor := colon + 1
        if length > StrLen(payload) - cursor + 1
            throw Error("跨栏操作数据包不完整。")
        fields.Push(length ? SubStr(payload, cursor, length) : "")
        cursor += length
    }
    return fields
}

CrossGroupDropTake(fields, &cursor) {
    if cursor > fields.Length
        throw Error("跨栏操作数据包缺少字段。")
    value := fields[cursor]
    cursor += 1
    return value
}

CrossGroupDropTakeCount(fields, &cursor, width := 1) {
    count := Integer(CrossGroupDropTake(fields, &cursor))
    if count < 0 || count * width > fields.Length - cursor + 1
        throw Error("跨栏操作数据包项目数无效。")
    return count
}

CrossGroupDropTakeArray(fields, &cursor) {
    count := CrossGroupDropTakeCount(fields, &cursor)
    values := []
    Loop count
        values.Push(CrossGroupDropTake(fields, &cursor))
    return values
}

WriteCrossGroupDropRequest(directory, operation, paths, targetPath,
    targetSourceId, internalItems) {
    fields := ["T03-request-1", operation, targetPath, targetSourceId,
        paths.Length]
    for path in paths
        fields.Push(path)
    fields.Push(internalItems.Length)
    for item in internalItems
        fields.Push(item.Path, item.Area,
            HasProp(item, "SourcePath") ? item.SourcePath : "",
            HasProp(item, "SourceId") ? item.SourceId : "")
    WriteCrossGroupDropPacket(directory "\request.txt", fields)
}

ReadCrossGroupDropRequest(path) {
    fields := ReadCrossGroupDropPacket(path)
    cursor := 1
    if CrossGroupDropTake(fields, &cursor) != "T03-request-1"
        throw Error("跨栏操作请求版本不一致。")
    operation := CrossGroupDropTake(fields, &cursor)
    target := CrossGroupDropTake(fields, &cursor)
    sourceId := CrossGroupDropTake(fields, &cursor)
    paths := CrossGroupDropTakeArray(fields, &cursor)
    items := []
    count := CrossGroupDropTakeCount(fields, &cursor, 4)
    Loop count {
        itemPath := CrossGroupDropTake(fields, &cursor)
        area := CrossGroupDropTake(fields, &cursor)
        sourcePath := CrossGroupDropTake(fields, &cursor)
        itemSourceId := CrossGroupDropTake(fields, &cursor)
        items.Push({Path: itemPath, Area: area, SourcePath: sourcePath,
            SourceId: itemSourceId})
    }
    if cursor != fields.Length + 1 || !paths.Length || target = ""
        || (operation != "copy" && operation != "move")
        throw Error("跨栏操作请求无效。")
    return {Operation: operation, Target: target, Paths: paths,
        Context: {InternalItems: items, TargetSourceId: sourceId}}
}

WriteCrossGroupDropResult(directory, prepared, state, prepareMs, shellMs) {
    fields := ["T03-result-1", prepared.Skipped, prepared.NoOp,
        state.Success, state.Failed, state.Changed ? 1 : 0,
        state.Aborted ? 1 : 0, state.PerformHr, state.Error, prepareMs, shellMs]
    for values in [prepared.ValidPaths, state.ResultPaths,
        state.Details, state.PinnedMappingFailures] {
        fields.Push(values.Length)
        for value in values
            fields.Push(value)
    }
    fields.Push(state.Mappings.Count)
    for _, mapping in state.Mappings
        fields.Push(mapping.OldPath, mapping.NewPath)
    WriteCrossGroupDropPacket(directory "\result.tmp", fields)
    FileMove(directory "\result.tmp", directory "\result.txt", 1)
}

ReadCrossGroupDropResult(path) {
    fields := ReadCrossGroupDropPacket(path)
    cursor := 1
    if CrossGroupDropTake(fields, &cursor) != "T03-result-1"
        throw Error("跨栏操作结果版本不一致。")
    prepared := {Skipped: Integer(CrossGroupDropTake(fields, &cursor)),
        NoOp: Integer(CrossGroupDropTake(fields, &cursor)), AdoptedPaths: []}
    state := {Success: Integer(CrossGroupDropTake(fields, &cursor)),
        Failed: Integer(CrossGroupDropTake(fields, &cursor)),
        Changed: !!Integer(CrossGroupDropTake(fields, &cursor)),
        Aborted: !!Integer(CrossGroupDropTake(fields, &cursor)),
        PerformHr: Integer(CrossGroupDropTake(fields, &cursor)),
        Error: CrossGroupDropTake(fields, &cursor), Adopted: 0,
        Mappings: Map()}
    prepareMs := Integer(CrossGroupDropTake(fields, &cursor))
    shellMs := Integer(CrossGroupDropTake(fields, &cursor))
    prepared.ValidPaths := CrossGroupDropTakeArray(fields, &cursor)
    state.ResultPaths := CrossGroupDropTakeArray(fields, &cursor)
    state.Details := CrossGroupDropTakeArray(fields, &cursor)
    prepared.ValidationDetails := state.Details.Clone()
    state.PinnedMappingFailures := CrossGroupDropTakeArray(fields, &cursor)
    count := CrossGroupDropTakeCount(fields, &cursor, 2)
    Loop count {
        oldPath := CrossGroupDropTake(fields, &cursor)
        newPath := CrossGroupDropTake(fields, &cursor)
        state.Mappings[PathKey(oldPath)] := {OldPath: oldPath, NewPath: newPath}
    }
    if cursor != fields.Length + 1
        throw Error("跨栏操作结果包含额外字段。")
    return {Prepared: prepared, State: state,
        PrepareMs: prepareMs, ShellMs: shellMs}
}

RunCrossGroupDropWorker(requestPath, directory) {
    ; Early worker routing happens before main-instance globals initialize.
    global FileOperationSinkVTable := 0
    global FileOperationSinkCallbacks := []
    global FileOperationSinks := Map()
    global DropFolderValidationCache := Map()
    prepared := {ValidPaths: [], AdoptedPaths: [], Skipped: 0,
        NoOp: 0, ValidationDetails: []}
    state := {Success: 0, Failed: 0, Changed: false, Aborted: false,
        PerformHr: 0x80004005, Error: "", ResultPaths: [], Details: [],
        PinnedMappingFailures: [], Mappings: Map()}
    prepareMs := 0
    shellMs := 0
    started := MainHotkeyClock()
    initialized := false
    owner := 0
    try {
        request := ReadCrossGroupDropRequest(requestPath)
        validation := ValidateDropFolder(request.Target, true)
        if !validation.Available || !validation.Writable
            throw Error("目标不可用：" validation.Reason)
        prepared := PrepareShellFileOperation(request.Operation, request.Paths,
            request.Target, request.Context)
        hr := DllCall("ole32\OleInitialize", "ptr", 0, "int")
        if !HResultSucceeded(hr)
            throw Error("无法初始化 Windows Shell 操作。")
        initialized := true
        InitFileOperationProgressSink()
        prepareMs := MainHotkeyClock() - started
        shellStart := MainHotkeyClock()
        ; Give Shell dialogs a worker-owned HWND without showing a new main
        ; window or making the interactive panel their modal owner.
        owner := Gui("+ToolWindow -Caption")
        state := RunPreparedShellFileOperation(request.Operation,
            request.Target, prepared, owner.Hwnd, true)
        shellMs := MainHotkeyClock() - shellStart
    } catch as err {
        state.Error := err.Message
        state.Details.Push(err.Message)
    } finally {
        for callback in FileOperationSinkCallbacks
            CallbackFree(callback)
        if IsObject(owner)
            try owner.Destroy()
        if initialized
            DllCall("ole32\OleUninitialize")
    }
    WriteCrossGroupDropResult(directory, prepared, state, prepareMs, shellMs)
}
