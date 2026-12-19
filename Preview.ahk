; PopDrop 0.10 file-content preview.
; The UI process owns only hit testing, a generation-checked state machine,
; bounded shared-memory copies and GDI presentation. Shell, WIC, file
; identity, hashing and cache I/O live in PopDropPreview.exe.

global PREVIEW_PROTOCOL_VERSION := 6
global PREVIEW_MAP_BYTES := 4268288
global PREVIEW_PATH_OFFSET := 256
global PREVIEW_PATH_CHARS := 32768
global PREVIEW_CACHE_ROOT_OFFSET := 65792
global PREVIEW_CACHE_ROOT_CHARS := 4096
global PREVIEW_PIXEL_OFFSET := 73984
global PREVIEW_MAX_PIXEL_BYTES := 4194304

global PreviewEnabled := true
global PreviewSizePercent := 50
global PreviewMode := "Inside"
global PreviewWidthDip := 400
global PreviewHoverDelayMs := 350
global PreviewSwitchDelayMs := 120
global PreviewLeaveGraceMs := 140
global PreviewPreviousHoldMs := 500
global PreviewBackgroundColor := 0x00000000
global PreviewBackgroundOpacity := 255
global PreviewKeyboardDelayMs := 250
global PreviewCacheEnabled := true
global PreviewCacheStartAfterHiddenSeconds := 10
global PreviewCacheMaxMB := 256
global PreviewCacheMaxItems := 1000
global PreviewCacheItemMaxKB := 2048
global PreviewCacheUnreferencedDays := 7
global PreviewDirectImageMaxFileMB := 64
global PreviewDirectImageMaxEdge := 65535
global PreviewDirectImageMaxPixelsMP := 160
global PreviewDirectImageMaxExpandedMB := 256
global PreviewDocumentEnabled := true
global PreviewPdfEnabled := false
global PreviewShowFileInfo := true
global PreviewDocumentStatusDelayMs := 120
global PreviewDocumentLongStatusMs := 5000
global PreviewDocumentHardTimeoutMs := 12000
global PreviewDocumentThemeVersion := 1

global PreviewGeneration := 0
global PreviewListInstance := 0
global PreviewPanelSession := 0
global PreviewRequestSerial := 0
global PreviewInputAuthority := ""
global PreviewSession := {
    State: "Hidden", Path: "", Hwnd: 0, Row: 0,
    Generation: 0, ListInstance: 0, PanelSession: 0,
    RequestId: 0, RequestStarted: 0, VisiblePath: "",
    Suppression: "", CacheCommand: false,
    DocumentGeneration: false, StatusKind: "", StatusFrame: 0,
    TransportRetryCount: 0
}
global PreviewNegativeCache := Map()
global PreviewHoverCacheQueue := []
global PreviewCacheCompletedThisHiddenSession := 0
global PreviewCacheSucceededThisHiddenSession := 0
global PreviewCacheFailedThisHiddenSession := 0
global PreviewCacheActive := false
global PreviewSessionDisabled := false
global PreviewRestartTicks := []

global PreviewMapHandle := 0
global PreviewMapView := 0
global PreviewRequestEvent := 0
global PreviewResponseEvent := 0
global PreviewShutdownEvent := 0
global PreviewHelperPid := 0
global PreviewJobHandle := 0
global PreviewObjectBase := ""
; AutoHotkey low-numbered OnMessage callbacks may re-enter a timer even while
; it is Critical. Keep the mapping alive explicitly while a header/pixel copy
; is in progress; helper shutdown is deferred until the last reader leaves.
global PreviewMapAccessDepth := 0
global PreviewHelperClosePending := 0
global PreviewHelperCloseRunning := false

global PreviewWindow := 0
global PreviewCanvasDc := 0
global PreviewCanvasBitmap := 0
global PreviewCanvasOldBitmap := 0
global PreviewCanvasWidth := 0
global PreviewCanvasHeight := 0
global PreviewStatusRect := 0
global PreviewFrame := 0

PreviewDocumentExtensions() {
    static extensions := Map(
        "md", "markdown", "markdown", "markdown",
        "txt", "text", "log", "text", "ini", "text", "cfg", "text",
        "conf", "text", "json", "code", "jsonc", "code",
        "yaml", "code", "yml", "code", "xml", "code", "ahk", "code",
        "c", "code", "cc", "code", "cpp", "code", "cxx", "code",
        "h", "code", "hh", "code", "hpp", "code", "cs", "code",
        "java", "code", "kt", "code", "kts", "code", "go", "code",
        "rs", "code", "swift", "code", "py", "code", "pyw", "code",
        "js", "code", "jsx", "code", "ts", "code", "tsx", "code",
        "html", "code", "htm", "code", "css", "code", "scss", "code",
        "less", "code", "sql", "code", "ps1", "code", "psm1", "code",
        "bat", "code", "cmd", "code", "sh", "code", "zsh", "code",
        "toml", "code", "properties", "code", "gradle", "code",
        "cmake", "code", "dockerfile", "code", "vue", "code",
        "svelte", "code", "rb", "code", "php", "code", "lua", "code",
        "r", "code", "dart", "code", "ex", "code", "exs", "code",
        "csv", "table", "tsv", "table",
        "pdf", "pdf", "docx", "docx")
    return extensions
}

PreviewDocumentKind(path) {
    global PreviewDocumentEnabled, PreviewPdfEnabled
    if !PreviewDocumentEnabled
        return ""
    SplitPath(path, , , &extension)
    extensions := PreviewDocumentExtensions()
    key := StrLower(extension)
    if !extensions.Has(key)
        return ""
    kind := extensions[key]
    return kind = "pdf" && !PreviewPdfEnabled ? "" : kind
}

PreviewIsSupportedDocumentPath(path) {
    SplitPath(path, , , &extension)
    return PreviewDocumentExtensions().Has(StrLower(extension))
}

PreviewLooksLikeDocument(path) {
    return PreviewDocumentKind(path) != ""
}

LoadPreviewSettings(settingErrors := 0) {
    global ConfigPath
    global PreviewEnabled, PreviewSizePercent, PreviewMode, PreviewWidthDip
    global PreviewHoverDelayMs
    global PreviewSwitchDelayMs, PreviewLeaveGraceMs, PreviewPreviousHoldMs
    global PreviewBackgroundColor, PreviewBackgroundOpacity
    global PreviewKeyboardDelayMs
    global PreviewCacheEnabled
    global PreviewCacheStartAfterHiddenSeconds, PreviewCacheMaxMB
    global PreviewCacheMaxItems, PreviewCacheItemMaxKB
    global PreviewCacheUnreferencedDays, PreviewDirectImageMaxFileMB
    global PreviewDirectImageMaxEdge, PreviewDirectImageMaxPixelsMP
    global PreviewDirectImageMaxExpandedMB, PreviewDocumentEnabled
    global PreviewPdfEnabled, PreviewShowFileInfo, PreviewCacheActive

    loadedEnabled := PreviewReadBoolean("Enabled", true, settingErrors)
    previousDocumentEnabled := PreviewDocumentEnabled
    previousPdfEnabled := PreviewPdfEnabled
    previousSize := PreviewSizePercent
    previousMode := PreviewMode
    previousWidth := PreviewWidthDip
    previousFileInfo := PreviewShowFileInfo
    previousCacheEnabled := PreviewCacheEnabled
    previousBackgroundColor := PreviewBackgroundColor
    previousBackgroundOpacity := PreviewBackgroundOpacity
    PreviewMode := PreviewReadMode(settingErrors)
    PreviewWidthDip := PreviewReadInteger(
        "Width", ConfigDefaultInteger("Preview", "Width", 400),
        180, 640, settingErrors)
    PreviewSizePercent := PreviewReadInteger(
        "SizePercent", ConfigDefaultInteger("Preview", "SizePercent", 50),
        20, 100, settingErrors)
    PreviewHoverDelayMs := PreviewReadInteger(
        "HoverDelayMs", ConfigDefaultInteger("Preview", "HoverDelayMs", 350),
        50, 2000, settingErrors)
    PreviewSwitchDelayMs := PreviewReadInteger(
        "SwitchDelayMs", ConfigDefaultInteger("Preview", "SwitchDelayMs", 120),
        0, 1000, settingErrors)
    PreviewLeaveGraceMs := PreviewReadInteger(
        "LeaveGraceMs", ConfigDefaultInteger("Preview", "LeaveGraceMs", 140),
        0, 1000, settingErrors)
    PreviewPreviousHoldMs := PreviewReadInteger(
        "PreviousPreviewHoldMs",
        ConfigDefaultInteger("Preview", "PreviousPreviewHoldMs", 500),
        0, 3000, settingErrors)
    PreviewBackgroundColor := PreviewReadColor(
        "BackgroundColor",
        ConfigDefaultValue("Preview", "BackgroundColor", "#000000"),
        settingErrors)
    PreviewBackgroundOpacity := PreviewReadInteger(
        "BackgroundOpacity",
        ConfigDefaultInteger("Preview", "BackgroundOpacity", 255),
        0, 255, settingErrors)
    PreviewKeyboardDelayMs := PreviewReadInteger(
        "KeyboardDelayMs", ConfigDefaultInteger("Preview", "KeyboardDelayMs", 250),
        50, 2000, settingErrors)
    PreviewCacheEnabled := PreviewReadBoolean(
        "CacheEnabled", ConfigDefaultBoolean("Preview", "CacheEnabled", true),
        settingErrors)
    PreviewCacheStartAfterHiddenSeconds := PreviewReadInteger(
        "CacheStartAfterHiddenSeconds",
        ConfigDefaultInteger("Preview", "CacheStartAfterHiddenSeconds", 10),
        3, 300, settingErrors)
    PreviewCacheMaxMB := PreviewReadInteger(
        "CacheMaxMB", ConfigDefaultInteger("Preview", "CacheMaxMB", 256),
        16, 4096, settingErrors)
    PreviewCacheMaxItems := PreviewReadInteger(
        "CacheMaxItems", ConfigDefaultInteger("Preview", "CacheMaxItems", 1000),
        10, 50000, settingErrors)
    PreviewCacheItemMaxKB := PreviewReadInteger(
        "CacheItemMaxKB", ConfigDefaultInteger("Preview", "CacheItemMaxKB", 2048),
        128, 2048, settingErrors)
    PreviewCacheUnreferencedDays := PreviewReadInteger(
        "CacheUnreferencedDays",
        ConfigDefaultInteger("Preview", "CacheUnreferencedDays", 7),
        1, 365, settingErrors)
    PreviewDirectImageMaxFileMB := PreviewReadInteger(
        "DirectImageMaxFileMB",
        ConfigDefaultInteger("Preview", "DirectImageMaxFileMB", 64),
        1, 256, settingErrors)
    PreviewDirectImageMaxEdge := PreviewReadInteger(
        "DirectImageMaxEdge",
        ConfigDefaultInteger("Preview", "DirectImageMaxEdge", 65535),
        1024, 65535, settingErrors)
    PreviewDirectImageMaxPixelsMP := PreviewReadInteger(
        "DirectImageMaxPixelsMP",
        ConfigDefaultInteger("Preview", "DirectImageMaxPixelsMP", 160),
        1, 500, settingErrors)
    PreviewDirectImageMaxExpandedMB := PreviewReadInteger(
        "DirectImageMaxExpandedMB",
        ConfigDefaultInteger("Preview", "DirectImageMaxExpandedMB", 256),
        16, 512, settingErrors)
    PreviewDocumentEnabled := PreviewReadBoolean(
        "DocumentEnabled", ConfigDefaultBoolean("Preview", "DocumentEnabled", true),
        settingErrors)
    PreviewPdfEnabled := PreviewReadBoolean(
        "PdfEnabled", ConfigDefaultBoolean("Preview", "PdfEnabled", false),
        settingErrors)
    PreviewShowFileInfo := PreviewReadBoolean(
        "ShowFileInfo", ConfigDefaultBoolean("Preview", "ShowFileInfo", true),
        settingErrors)
    if previousCacheEnabled && !PreviewCacheEnabled {
        PreviewCacheActive := false
        SetTimer(PreviewBeginCachePass, 0)
        SetTimer(PreviewSendNextCacheRequest, 0)
        SetTimer(PreviewWriteScheduledCacheStatus, 0)
        CancelNativeThumbnailCacheForSettings()
        PreviewTerminateCacheHelper()
    }
    enabledChanged := SetFilePreviewEnabled(loadedEnabled, false)
    if !enabledChanged
        && (previousSize != PreviewSizePercent
            || previousMode != PreviewMode || previousWidth != PreviewWidthDip
            || previousFileInfo != PreviewShowFileInfo
            || previousCacheEnabled != PreviewCacheEnabled
            || previousBackgroundColor != PreviewBackgroundColor
            || previousBackgroundOpacity != PreviewBackgroundOpacity
            || previousDocumentEnabled != PreviewDocumentEnabled
            || previousPdfEnabled != PreviewPdfEnabled)
        PreviewSettingsChanged()
}

PreviewReadMode(settingErrors := 0) {
    global ConfigPath
    raw := StrLower(Trim(IniRead(ConfigPath, "Preview", "Side", "Inside")))
    if raw = "left"
        return "Left"
    if raw = "right"
        return "Right"
    ; Auto was the old default; preserve the accepted in-window default for
    ; users who never explicitly selected an external side.
    if raw != "inside" && raw != "auto" && raw != "" && IsObject(settingErrors)
        settingErrors.Push("[Preview] Side 无效，已使用窗口内。")
    return "Inside"
}

PreviewReadBoolean(key, defaultValue, settingErrors := 0) {
    global ConfigPath
    raw := Trim(IniRead(ConfigPath, "Preview", key,
        defaultValue ? "1" : "0"))
    if raw = "0"
        return false
    if raw = "1"
        return true
    if IsObject(settingErrors)
        settingErrors.Push("[Preview] " key " 必须为 0 或 1，已恢复默认值。")
    return defaultValue
}

PreviewReadInteger(key, defaultValue, minimum, maximum, settingErrors := 0) {
    global ConfigPath
    raw := Trim(IniRead(ConfigPath, "Preview", key, defaultValue))
    try value := Integer(raw)
    catch {
        if IsObject(settingErrors)
            settingErrors.Push("[Preview] " key " 不是整数，已恢复默认值。")
        return defaultValue
    }
    if value < minimum || value > maximum {
        if IsObject(settingErrors)
            settingErrors.Push("[Preview] " key " 超出范围，已恢复默认值。")
        return defaultValue
    }
    return value
}

PreviewReadColor(key, defaultValue, settingErrors := 0) {
    global ConfigPath
    raw := Trim(IniRead(ConfigPath, "Preview", key, defaultValue))
    color := PreviewColorRefFromText(raw, -1)
    if color >= 0
        return color
    if IsObject(settingErrors)
        settingErrors.Push("[Preview] " key
            . " 必须为 #RRGGBB 格式，已恢复默认值。")
    return PreviewColorRefFromText(defaultValue, 0x00000000)
}

PreviewColorRefFromText(text, fallback := 0x00000000) {
    if !RegExMatch(Trim(text), "i)^#([0-9a-f]{6})$", &match)
        return fallback
    rgb := Integer("0x" match[1])
    return ((rgb & 0x0000FF) << 16)
        | (rgb & 0x00FF00)
        | ((rgb & 0xFF0000) >> 16)
}

PreviewSettingsChanged() {
    global PreviewEnabled, PreviewCacheEnabled, PreviewDocumentEnabled
    global PreviewPdfEnabled
    global PreviewGeneration
    global PreviewCacheActive, PreviewSession
    PreviewGeneration += 1
    if !PreviewCacheEnabled {
        PreviewCacheActive := false
        SetTimer(PreviewBeginCachePass, 0)
        SetTimer(PreviewSendNextCacheRequest, 0)
        if PreviewSession.CacheCommand
            SetTimer(PreviewCancelCacheHard.Bind(
                PreviewSession.RequestId), -300)
    }
    if !PreviewEnabled
        PreviewHide("disabled", true)
    else {
        if !PreviewDocumentEnabled || (!PreviewPdfEnabled
            && PreviewDocumentKindIgnoringSettings(PreviewSession.Path) = "pdf")
            PreviewCancelDocumentDisplay()
        PreviewHide("settings", true)
        PreviewRecoverAfterInteraction()
    }
}

PreviewDocumentKindIgnoringSettings(path) {
    SplitPath(path, , , &extension)
    extensions := PreviewDocumentExtensions()
    key := StrLower(extension)
    return extensions.Has(key) ? extensions[key] : ""
}

PreviewCancelDocumentDisplay() {
    global PreviewSession, PreviewGeneration
    if PreviewIsSupportedDocumentPath(PreviewSession.Path) {
        if PreviewSession.State = "Loading"
            || PreviewSession.State = "DocumentGenerating"
            PreviewTerminateCacheHelper()
        PreviewHide("documents-disabled", true)
    }
    PreviewGeneration += 1
    SetTimer(PreviewShowDocumentStatus, 0)
    SetTimer(PreviewShowDocumentLongStatus, 0)
    SetTimer(PreviewDocumentAnimationTick, 0)
    SetTimer(PreviewDocumentHardTimeout, 0)
}

PreviewBeginPanelSession() {
    global PreviewPanelSession, PreviewGeneration, PreviewSession
    global PreviewCacheActive, PreviewSessionDisabled, PreviewRestartTicks
    traceToken := MainHotkeyTraceBegin("preview-show-session")
    try {
    ; Showing the panel is an explicit retry boundary for the preview helper.
    ; Per-file negative cache still prevents one bad file from crash-looping.
    PreviewSessionDisabled := false
    PreviewRestartTicks := []
    PreviewSession.TransportRetryCount := 0
    PreviewPanelSession += 1
    PreviewGeneration += 1
    PreviewCacheActive := false
    SetTimer(PreviewBeginCachePass, 0)
    SetTimer(PreviewWriteScheduledCacheStatus, 0)
    if PreviewSession.CacheCommand {
        cacheRequestId := PreviewSession.RequestId
        SetTimer(PreviewCancelCacheHard.Bind(cacheRequestId), -300)
    }
    PreviewHide("show", true)
    } finally MainHotkeyTraceEnd(traceToken)
}

PreviewWriteScheduledCacheStatus() {
    global PanelVisible, PreviewCacheActive, MainHotkeyActionRunning
    if PanelVisible || PreviewCacheActive
        return
    if MainHotkeyActionRunning {
        SetTimer(PreviewWriteScheduledCacheStatus, -750)
        return
    }
    PreviewWriteCacheStatus("Scheduled")
}

PreviewPanelHidden() {
    global PreviewCacheStartAfterHiddenSeconds
    global PreviewCacheCompletedThisHiddenSession
    global PreviewCacheSucceededThisHiddenSession
    global PreviewCacheFailedThisHiddenSession
    traceToken := MainHotkeyTraceBegin("preview-hide-session")
    try {
    PreviewHide("panel-hidden", true)
    PreviewCacheCompletedThisHiddenSession := 0
    PreviewCacheSucceededThisHiddenSession := 0
    PreviewCacheFailedThisHiddenSession := 0
    ; Status is diagnostic metadata, not part of the hide transaction.
    SetTimer(PreviewWriteScheduledCacheStatus, -750)
    SetTimer(PreviewBeginCachePass,
        -(PreviewCacheStartAfterHiddenSeconds * 1000))
    } finally MainHotkeyTraceEnd(traceToken)
}

PreviewInvalidateList(reason := "") {
    global PreviewListInstance, PreviewGeneration
    PreviewListInstance += 1
    PreviewGeneration += 1
    CloseExternalQuickPreview()
    PreviewHide("list-" reason, true)
}

PreviewHandleMouseMove(hwnd, lParam) {
    global PreviewEnabled, PreviewSessionDisabled, PreviewInputAuthority
    global PreviewSession
    if !PreviewEnabled || PreviewSessionDisabled || !IsTrackedFileViewHwnd(hwnd)
        return
    PreviewTrackMouseLeave(hwnd)
    if PreviewSession.State = "Suppressed"
        return
    x := SignedMouseCoordinate(lParam & 0xFFFF)
    y := SignedMouseCoordinate((lParam >> 16) & 0xFFFF)
    ; The message already came from this exact active ListView HWND. Native
    ; filename infotips are top-level popups and must not veto the candidate.
    if !PointInsideControl(hwnd, x, y) {
        PreviewScheduleLeave()
        return
    }
    row := HitTestListItemBounds(hwnd, x, y)
    candidate := PreviewCandidateForRow(hwnd, row)
    PreviewInputAuthority := "mouse"
    if !IsObject(candidate) {
        PreviewScheduleLeave()
        return
    }
    PreviewArmCandidate(candidate.Path, hwnd, row, "mouse")
}

PreviewTrackMouseLeave(hwnd) {
    size := A_PtrSize = 8 ? 24 : 16
    track := Buffer(size, 0)
    NumPut("uint", size, track, 0)
    NumPut("uint", 0x00000002, track, 4) ; TME_LEAVE
    NumPut("ptr", hwnd, track, 8)
    DllCall("user32\TrackMouseEvent", "ptr", track.Ptr)
}

FileViewMouseLeave(wParam, lParam, msg, hwnd) {
    if IsTrackedFileViewHwnd(hwnd)
        PreviewScheduleLeave()
}

PreviewScheduleLeave() {
    global PreviewLeaveGraceMs, PreviewPreviousHoldMs, PreviewSession
    delay := PreviewLeaveGraceMs
    if PreviewSession.State = "Visible" || PreviewSession.VisiblePath != ""
        delay := Max(delay, PreviewPreviousHoldMs)
    SetTimer(PreviewLeaveExpired, -Max(1, delay))
}

PreviewLeaveExpired() {
    global PreviewInputAuthority
    if PreviewInputAuthority = "mouse"
        PreviewHide("leave", true)
}

PreviewCandidateForRow(hwnd, row) {
    global FileView, RecentView, ItemPaths, ItemKinds, RecentItemPaths
    if !row
        return 0
    if IsObject(FileView) && hwnd = FileView.Hwnd {
        if !ItemPaths.Has(row)
            return 0
        path := ItemPaths[row]
        if path = "" || !FileExist(path) || DirExist(path)
            return 0
        ; Filesystem truth wins over stale hot-view metadata.
        if !ItemKinds.Has(row) || ItemKinds[row] != "File"
            ItemKinds[row] := "File"
        return {Path: path, Row: row, Hwnd: hwnd}
    }
    if IsObject(RecentView) && hwnd = RecentView.Hwnd
        && RecentItemPaths.Has(row) {
        path := RecentItemPaths[row]
        if path != "" && FileExist(path) && !DirExist(path)
            return {Path: path, Row: row, Hwnd: hwnd}
    }
    return 0
}

PreviewArmCandidate(path, hwnd, row, authority) {
    global PreviewSession, PreviewGeneration, PreviewListInstance
    global PreviewPanelSession, PreviewHoverDelayMs, PreviewSwitchDelayMs
    global PreviewKeyboardDelayMs, PreviewNegativeCache
    global PreviewPreviousHoldMs
    if path = ""
        return
    if PreviewDocumentKindIgnoringSettings(path) != ""
        && PreviewDocumentKind(path) = "" {
        PreviewHide("document-type-disabled", true)
        return
    }
    SetTimer(PreviewLeaveExpired, 0)
    sameLiveCandidate := PreviewSession.Path = path
        && PreviewSession.Hwnd = hwnd
        && PreviewSession.ListInstance = PreviewListInstance
        && PreviewSession.PanelSession = PreviewPanelSession
        && PreviewSession.Generation = PreviewGeneration
    if sameLiveCandidate
        && (PreviewSession.State = "Armed"
            || PreviewSession.State = "Loading"
            || PreviewSession.State = "Visible"
            || PreviewSession.State = "Error")
        return
    if PreviewNegativeCache.Has(PathKey(path)) {
        failure := PreviewNegativeCache[PathKey(path)]
        if failure.Stamp != PreviewFileStamp(path)
            PreviewNegativeCache.Delete(PathKey(path))
        else if failure.Permanent {
            PreviewSession.Path := path
            PreviewSession.State := "Error"
            PreviewPresentFallbackCard(path)
            return
        } else if ElapsedTickMilliseconds(
            failure.Tick, A_TickCount) < failure.RetryMs {
            PreviewSession.Path := path
            PreviewSession.State := "Error"
            PreviewPresentFallbackCard(path)
            return
        }
        else
            PreviewNegativeCache.Delete(PathKey(path))
    }
    wasVisible := PreviewSession.State = "Visible"
        || PreviewSession.VisiblePath != ""
    PreviewGeneration += 1
    PreviewSession.State := "Armed"
    PreviewSession.Path := path
    PreviewSession.Hwnd := hwnd
    PreviewSession.Row := row
    PreviewSession.Generation := PreviewGeneration
    PreviewSession.ListInstance := PreviewListInstance
    PreviewSession.PanelSession := PreviewPanelSession
    PreviewSession.CacheCommand := false
    PreviewSession.TransportRetryCount := 0
    delay := PreviewCandidateDelay(wasVisible, authority)
    SetTimer(PreviewIssueArmedRequest, -Max(1, delay))
    if wasVisible
        ; Keep the old frame until the replacement is ready, with a bounded
        ; maximum so a failed/slow request cannot leave misleading content.
        SetTimer(PreviewExpireStaleContent,
            -Max(1, PreviewPreviousHoldMs))
}

PreviewFileStamp(path) {
    data := Buffer(36, 0)
    if !DllCall("kernel32\GetFileAttributesExW", "wstr", path,
        "int", 0, "ptr", data.Ptr, "int")
        return "missing"
    size := (NumGet(data, 28, "uint") << 32) | NumGet(data, 32, "uint")
    write := (NumGet(data, 24, "uint") << 32) | NumGet(data, 20, "uint")
    return size "|" write
}

PreviewCandidateDelay(wasVisible, authority) {
    global PreviewHoverDelayMs, PreviewSwitchDelayMs, PreviewKeyboardDelayMs
    return authority = "keyboard"
        ? PreviewKeyboardDelayMs
        : (wasVisible ? PreviewSwitchDelayMs : PreviewHoverDelayMs)
}

PreviewGenerationMatches(generation, listInstance, panelSession) {
    global PreviewGeneration, PreviewListInstance, PreviewPanelSession
    return generation = PreviewGeneration
        && listInstance = PreviewListInstance
        && panelSession = PreviewPanelSession
}

PreviewExpireStaleContent() {
    global PreviewSession
    if PreviewSession.State = "Armed" || PreviewSession.State = "Loading"
        PreviewHideWindowOnly()
}

PreviewRetryArmedTransport(delayMs := 40) {
    global PreviewSession
    if PreviewSession.State != "Armed"
        return false
    if PreviewSession.TransportRetryCount >= 4
        return false
    PreviewSession.TransportRetryCount += 1
    SetTimer(PreviewIssueArmedRequest, -Max(1, delayMs))
    return true
}

PreviewFailInteractiveTransport(path) {
    global PreviewSession
    PreviewRememberFailure(path, 9)
    PreviewSession.State := "Error"
    PreviewPresentFallbackCard(path)
    return false
}

PreviewIssueArmedRequest() {
    global PreviewSession, PreviewEnabled, PreviewSessionDisabled
    if !PreviewEnabled || PreviewSessionDisabled
        return
    if PreviewSession.State != "Armed"
        return
    PreviewSendRequest(1, PreviewSession.Path)
}

PreviewHandleKeyDown(vk, hwnd, lParam := 0) {
    global PreviewInputAuthority, FileView, RecentView
    static navigationKeys := Map(
        0x25, true, 0x26, true, 0x27, true, 0x28, true,
        0x24, true, 0x23, true, 0x21, true, 0x22, true)
    if vk = 0x20 {
        if !IsPanelQuickPreviewAvailable()
            return
        ; Use the hovered row when focus is elsewhere; otherwise retain the
        ; current preview candidate. Auto-repeat must not relaunch the viewer.
        if (lParam && ((lParam >> 30) & 1))
            return
        path := PreviewSession.Path
        if path = "" {
            point := Buffer(8, 0)
            if DllCall("user32\GetCursorPos", "ptr", point.Ptr) {
                sx := NumGet(point, 0, "int"), sy := NumGet(point, 4, "int")
                list := hwnd = FileView.Hwnd ? FileView : RecentView
                if IsObject(list) && ScreenPointInWindow(list.Hwnd, sx, sy) {
                    cp := ScreenToClientPoint(list.Hwnd, sx, sy)
                    row := HitTestListItemBounds(list.Hwnd, cp.X, cp.Y)
                    candidate := PreviewCandidateForRow(list.Hwnd, row)
                    if IsObject(candidate)
                        path := candidate.Path
                }
            }
        }
        if path != ""
            OpenExternalQuickPreview(path)
        return
    }
    if vk = 0x0D || vk = 0x1B {
        PreviewHide("key-action", true)
        return
    }
    if vk = 0x79 || vk = 0x5D {
        PreviewSuppress("context-menu", false)
        return
    }
    if navigationKeys.Has(vk) {
        PreviewInputAuthority := "keyboard"
        SetTimer(PreviewArmFocusedRow.Bind(hwnd), -1)
        QuickPreviewScheduleUpdate()
    }
}

PreviewArmFocusedRow(hwnd) {
    global FileView, RecentView
    if IsObject(FileView) && hwnd = FileView.Hwnd
        row := FileView.GetNext(0, "F")
    else if IsObject(RecentView) && hwnd = RecentView.Hwnd {
        row := RecentView.GetNext(0, "F")
        if !row
            row := RecentView.GetNext(0)
    } else
        return
    candidate := PreviewCandidateForRow(hwnd, row)
    if IsObject(candidate)
        PreviewArmCandidate(candidate.Path, hwnd, row, "keyboard")
    else
        PreviewHide("keyboard-empty", true)
}

PreviewSuppress(reason, recover := false) {
    global PreviewSession, PreviewGeneration
    PreviewGeneration += 1
    PreviewSession.State := "Suppressed"
    PreviewSession.Suppression := reason
    PreviewSession.Generation := PreviewGeneration
    PreviewHideWindowOnly()
    SetTimer(PreviewIssueArmedRequest, 0)
    if recover
        SetTimer(PreviewRecoverFromCursor, -180)
}

PreviewRecoverAfterInteraction() {
    SetTimer(PreviewRecoverFromCursor, -1)
}

PreviewRecoverFromCursor() {
    global PreviewEnabled, PreviewSessionDisabled, PreviewSession
    global PanelVisible, FileView, RecentView, PreviewInputAuthority
    if !PreviewEnabled || PreviewSessionDisabled || !PanelVisible
        return
    point := Buffer(8, 0)
    if !DllCall("user32\GetCursorPos", "ptr", point.Ptr)
        return
    sx := NumGet(point, 0, "int")
    sy := NumGet(point, 4, "int")
    for list in [FileView, RecentView] {
        if !IsObject(list) || !ScreenPointInWindow(list.Hwnd, sx, sy)
            continue
        if !PreviewScreenPointHitsList(list.Hwnd, sx, sy)
            continue
        clientPoint := ScreenToClientPoint(list.Hwnd, sx, sy)
        row := HitTestListItemBounds(
            list.Hwnd, clientPoint.X, clientPoint.Y)
        candidate := PreviewCandidateForRow(list.Hwnd, row)
        PreviewSession.Suppression := ""
        if IsObject(candidate) {
            PreviewInputAuthority := "mouse"
            PreviewSession.State := "Hidden"
            PreviewArmCandidate(candidate.Path, list.Hwnd, row, "mouse")
        } else
            PreviewHide("recover-empty", true)
        return
    }
    PreviewHide("recover-outside", true)
}

PreviewScreenPointHitsList(listHwnd, screenX, screenY) {
    packedPoint := (screenY << 32) | (screenX & 0xFFFFFFFF)
    hit := DllCall("user32\WindowFromPoint", "int64", packedPoint, "ptr")
    if hit = listHwnd
        || (hit && DllCall("user32\IsChild",
            "ptr", listHwnd, "ptr", hit, "int"))
        return true
    ; Cursor recovery has no source HWND, so keep an occlusion check here.
    ; Accept only popup owner chains rooted in this exact ListView.
    owner := hit ? DllCall("user32\GetWindow",
        "ptr", hit, "uint", 4, "ptr") : 0 ; GW_OWNER
    Loop 8 {
        if !owner
            break
        if owner = listHwnd
            return true
        if DllCall("user32\IsChild",
            "ptr", listHwnd, "ptr", owner, "int")
            return true
        owner := DllCall("user32\GetWindow",
            "ptr", owner, "uint", 4, "ptr")
    }
    return false
}

PanelMovingOrSizing(wParam, lParam, msg, hwnd) {
    global Panel
    if IsObject(Panel) && hwnd = Panel.Hwnd
        PreviewSuppress("move-size", false)
}

PanelExitMoveSize(wParam, lParam, msg, hwnd) {
    global Panel
    if IsObject(Panel) && hwnd = Panel.Hwnd
        PreviewRecoverAfterInteraction()
}

PreviewHide(reason := "", invalidate := false) {
    global PreviewSession, PreviewGeneration
    global PreviewDocumentLongStatusMs
    traceToken := MainHotkeyTraceBegin("preview-hide")
    try {
    wasDirectDocument := PreviewSession.State = "Loading"
        && PreviewIsSupportedDocumentPath(PreviewSession.Path)
    wasDocumentGeneration := PreviewSession.DocumentGeneration
    keepDocumentGeneration := wasDocumentGeneration
        && ElapsedTickMilliseconds(
            PreviewSession.RequestStarted, A_TickCount)
            >= PreviewDocumentLongStatusMs
    SetTimer(PreviewIssueArmedRequest, 0)
    SetTimer(PreviewExpireStaleContent, 0)
    SetTimer(PreviewShowDocumentStatus, 0)
    SetTimer(PreviewShowDocumentLongStatus, 0)
    SetTimer(PreviewDocumentAnimationTick, 0)
    if wasDirectDocument
        PreviewTerminateCacheHelper()
    if wasDocumentGeneration && !keepDocumentGeneration {
        SetTimer(PreviewDocumentHardTimeout, 0)
        PreviewTerminateCacheHelper()
    }
    if invalidate
        PreviewGeneration += 1
    PreviewSession.State := "Hidden"
    PreviewSession.Path := keepDocumentGeneration ? PreviewSession.Path : ""
    PreviewSession.VisiblePath := ""
    PreviewSession.Generation := PreviewGeneration
    PreviewSession.CacheCommand := false
    PreviewSession.DocumentGeneration := keepDocumentGeneration
    PreviewSession.StatusKind := ""
    PreviewHideWindowOnly()
    } finally MainHotkeyTraceEnd(traceToken)
}

ResolvePreviewHelper() {
    architecture := A_PtrSize = 8 ? "x64" : "x86"
    packagedPath := A_ScriptDir "\PopDropPreview.exe"
    sourcePath := A_ScriptDir "\native\bin\" architecture
        . "\PopDropPreview.exe"
    ; Official compiled packages place the helper beside PopDrop.exe. Source
    ; runs keep using native\bin so development and release layouts both work.
    if A_IsCompiled && FileExist(packagedPath)
        return packagedPath
    if FileExist(sourcePath)
        return sourcePath
    return FileExist(packagedPath) ? packagedPath : ""
}

PreviewEnsureHelper() {
    global PreviewMapHandle, PreviewMapView, PreviewRequestEvent
    global PreviewResponseEvent, PreviewShutdownEvent, PreviewObjectBase
    global PreviewHelperPid, PreviewJobHandle, PREVIEW_MAP_BYTES
    global PREVIEW_PROTOCOL_VERSION, PreviewSessionDisabled
    global PreviewMapAccessDepth, PreviewHelperCloseRunning
    if PreviewSessionDisabled
        return false
    if PreviewHelperPid && ProcessExist(PreviewHelperPid)
        return true
    ; Never replace the global mapping while an interrupted response handler
    ; still owns the previous one. Its deferred retry will start a helper once
    ; that bounded access has completed.
    if PreviewMapAccessDepth > 0 || PreviewHelperCloseRunning
        return false
    PreviewCloseHelperObjects(false)
    token := Format("{:08X}{:08X}", A_TickCount,
        DllCall("kernel32\GetCurrentProcessId", "uint"))
    PreviewObjectBase := "Local\PopDropPreview-" token
    PreviewMapHandle := DllCall("kernel32\CreateFileMappingW",
        "ptr", -1, "ptr", 0, "uint", 0x04, "uint", 0,
        "uint", PREVIEW_MAP_BYTES, "wstr", PreviewObjectBase "-Map", "ptr")
    if !PreviewMapHandle
        return false
    PreviewMapView := DllCall("kernel32\MapViewOfFile",
        "ptr", PreviewMapHandle, "uint", 0xF001F, "uint", 0, "uint", 0,
        "uptr", PREVIEW_MAP_BYTES, "ptr")
    PreviewRequestEvent := DllCall("kernel32\CreateEventW",
        "ptr", 0, "int", 0, "int", 0,
        "wstr", PreviewObjectBase "-Request", "ptr")
    PreviewResponseEvent := DllCall("kernel32\CreateEventW",
        "ptr", 0, "int", 0, "int", 0,
        "wstr", PreviewObjectBase "-Response", "ptr")
    PreviewShutdownEvent := DllCall("kernel32\CreateEventW",
        "ptr", 0, "int", 1, "int", 0,
        "wstr", PreviewObjectBase "-Shutdown", "ptr")
    if !PreviewMapView || !PreviewRequestEvent
        || !PreviewResponseEvent || !PreviewShutdownEvent {
        PreviewCloseHelperObjects(false)
        return false
    }
    access := PreviewBeginMapAccess()
    try {
        if !IsObject(access)
            return false
        mapView := access.View
        if !mapView
            return false
        DllCall("ntdll\RtlZeroMemory", "ptr", mapView,
            "uptr", PREVIEW_MAP_BYTES)
        NumPut("uint", 0x56504450, mapView, 0) ; PDPV
        NumPut("uint", PREVIEW_PROTOCOL_VERSION, mapView, 4)
    } finally PreviewEndMapAccess(access)
    helperPath := ResolvePreviewHelper()
    if helperPath = "" {
        PreviewCloseHelperObjects(false)
        return false
    }
    try Run('"' helperPath '" --shared "' PreviewObjectBase '"',
        A_ScriptDir, "Hide", &PreviewHelperPid)
    catch {
        PreviewCloseHelperObjects(false)
        return false
    }
    PreviewAssignHelperJob()
    return true
}

PreviewAssignHelperJob() {
    global PreviewJobHandle, PreviewHelperPid
    PreviewJobHandle := DllCall("kernel32\CreateJobObjectW",
        "ptr", 0, "ptr", 0, "ptr")
    if !PreviewJobHandle
        return
    size := A_PtrSize = 8 ? 144 : 112
    info := Buffer(size, 0)
    NumPut("uint", 0x2100, info, 16) ; PROCESS_MEMORY | KILL_ON_JOB_CLOSE
    NumPut("uptr", 512 * 1024 * 1024, info, A_PtrSize = 8 ? 112 : 96)
    if !DllCall("kernel32\SetInformationJobObject", "ptr", PreviewJobHandle,
        "int", 9, "ptr", info.Ptr, "uint", size, "int")
        return
    process := DllCall("kernel32\OpenProcess", "uint", 0x0501,
        "int", 0, "uint", PreviewHelperPid, "ptr")
    if process {
        DllCall("kernel32\AssignProcessToJobObject",
            "ptr", PreviewJobHandle, "ptr", process)
        DllCall("kernel32\CloseHandle", "ptr", process)
    }
}

PreviewSendRequest(command, path) {
    global PreviewMapView, PreviewResponseEvent, PreviewRequestEvent
    global PreviewRequestSerial, PreviewSession, PreviewGeneration
    global PreviewListInstance, PreviewPanelSession
    global PREVIEW_PATH_OFFSET, PREVIEW_PATH_CHARS
    global PREVIEW_CACHE_ROOT_OFFSET, PREVIEW_CACHE_ROOT_CHARS
    global PreviewSizePercent, PreviewMode, PreviewWidthDip, Panel, CacheDir
    global PreviewCacheEnabled, PreviewCacheMaxMB, PreviewCacheMaxItems
    global PreviewCacheItemMaxKB, PreviewCacheUnreferencedDays
    global PreviewDirectImageMaxFileMB, PreviewDirectImageMaxEdge
    global PreviewDirectImageMaxPixelsMP, PreviewDirectImageMaxExpandedMB
    global PreviewDocumentThemeVersion
    PreviewSession.Path := path
    if !PreviewEnsureHelper() {
        ; Helper shutdown/map replacement can briefly overlap an interrupted
        ; response reader. Retry interactive hover work instead of poisoning
        ; the file with a long negative-cache entry on the first collision.
        if command = 1 {
            if PreviewRetryArmedTransport()
                return false
            return PreviewFailInteractiveTransport(path)
        }
        if command != 2 {
            PreviewRememberFailure(path)
            PreviewSession.State := "Error"
            PreviewPresentFallbackCard(path)
        }
        return false
    }
    requestId := ++PreviewRequestSerial
    dpi := DllCall("user32\GetDpiForWindow", "ptr", Panel.Hwnd, "uint")
    if !dpi
        dpi := 96
    panelRect := Buffer(16, 0)
    DllCall("user32\GetWindowRect", "ptr", Panel.Hwnd, "ptr", panelRect.Ptr)
    panelHeight := Max(180,
        NumGet(panelRect, 12, "int") - NumGet(panelRect, 4, "int"))
    bounds := PreviewPanelClientBounds()
    requestedWidth := IsObject(bounds)
        ? Max(1, Floor(bounds.Width * PreviewSizePercent / 100)) : 400
    requestedHeight := IsObject(bounds)
        ? Max(1, Floor(bounds.Height * PreviewSizePercent / 100)) : panelHeight
    if PreviewMode != "Inside" {
        requestedWidth := Round(PreviewWidthDip * dpi / 96)
        requestedHeight := panelHeight
    }
    cacheEdge := Min(1024, panelHeight)
    access := PreviewBeginMapAccess()
    try {
        if !IsObject(access) {
            if command = 1 {
                if PreviewRetryArmedTransport()
                    return false
                return PreviewFailInteractiveTransport(path)
            }
            return false
        }
        mapView := access.View
        if !mapView || !PreviewResponseEvent || !PreviewRequestEvent {
            if command = 1 {
                if PreviewRetryArmedTransport()
                    return false
                return PreviewFailInteractiveTransport(path)
            }
            return false
        }
        NumPut("uint", command, mapView, 8)
        NumPut("uint", 0, mapView, 12)
        NumPut("int64", PreviewGeneration, mapView, 16)
        NumPut("int64", PreviewListInstance, mapView, 24)
        NumPut("int64", PreviewPanelSession, mapView, 32)
        NumPut("int64", requestId, mapView, 40)
        NumPut("uint", command != 1 ? cacheEdge : Min(1024, requestedWidth),
            mapView, 48)
        NumPut("uint", command != 1 ? cacheEdge : Min(1024, requestedHeight),
            mapView, 52)
        NumPut("uint", PreviewDirectImageMaxFileMB, mapView, 56)
        NumPut("uint", PreviewDirectImageMaxEdge, mapView, 60)
        NumPut("uint", PreviewDirectImageMaxPixelsMP, mapView, 64)
        NumPut("uint", PreviewDirectImageMaxExpandedMB, mapView, 68)
        if PreviewCacheEnabled
            CacheMaintenancePreviewChanged()
        NumPut("uint", PreviewCacheEnabled ? 1 : 0, mapView, 72)
        NumPut("uint", PreviewCacheMaxMB, mapView, 76)
        NumPut("uint", PreviewCacheMaxItems, mapView, 80)
        NumPut("uint", PreviewCacheItemMaxKB, mapView, 84)
        NumPut("uint", PreviewCacheUnreferencedDays, mapView, 88)
        NumPut("uint", cacheEdge, mapView, 92)
        NumPut("uint", dpi, mapView, 96)
        NumPut("uint", PreviewDocumentThemeVersion, mapView, 100)
        StrPut(path, mapView + PREVIEW_PATH_OFFSET,
            PREVIEW_PATH_CHARS, "UTF-16")
        StrPut(CacheDir "\preview-cache-v1",
            mapView + PREVIEW_CACHE_ROOT_OFFSET,
            PREVIEW_CACHE_ROOT_CHARS, "UTF-16")
        DllCall("kernel32\ResetEvent", "ptr", PreviewResponseEvent)
        PreviewSession.State := command = 3 ? "DocumentGenerating" : "Loading"
        PreviewSession.RequestId := requestId
        PreviewSession.RequestStarted := A_TickCount
        PreviewSession.Generation := PreviewGeneration
        PreviewSession.ListInstance := PreviewListInstance
        PreviewSession.PanelSession := PreviewPanelSession
        PreviewSession.CacheCommand := command = 2
        PreviewSession.DocumentGeneration := command = 3
        PreviewSession.TransportRetryCount := 0
        DllCall("kernel32\SetEvent", "ptr", PreviewRequestEvent)
    } finally PreviewEndMapAccess(access)
    SetTimer(PreviewPollResponse, 15)
    if command = 1 && PreviewLooksLikeDocument(path) {
        SetTimer(PreviewShowDocumentStatus, -120)
        SetTimer(PreviewShowDocumentLongStatus, -5000)
    }
    return true
}

PreviewPollResponse() {
    global PreviewResponseEvent, PreviewMapView, PreviewSession
    global PreviewGeneration, PreviewListInstance, PreviewPanelSession
    if !PreviewResponseEvent || !PreviewMapView {
        SetTimer(PreviewPollResponse, 0)
        if PreviewSession.CacheCommand {
            PreviewFinishCacheRequest(false)
            return
        }
        if PreviewSession.State = "Loading"
            || PreviewSession.State = "DocumentGenerating" {
            PreviewHide("transport-reset", true)
            PreviewRecoverAfterInteraction()
        }
        return
    }
    response := PreviewTakeResponseSnapshot()
    if IsObject(response) {
        SetTimer(PreviewPollResponse, 0)
        requestId := response.RequestId
        generation := response.Generation
        listInstance := response.ListInstance
        panelSession := response.PanelSession
        if requestId != PreviewSession.RequestId
            return
        if !PreviewGenerationMatches(
                generation, listInstance, panelSession) {
            if PreviewSession.DocumentGeneration {
                PreviewSession.DocumentGeneration := false
                PreviewStopDocumentStatusTimers()
            }
            if PreviewSession.State = "Loading"
                || PreviewSession.State = "DocumentGenerating" {
                PreviewHide("stale-response", true)
                PreviewRecoverAfterInteraction()
            }
            return
        }
        status := response.Status
        if PreviewSession.DocumentGeneration {
            if status != 2 || !IsObject(response.Pixels) {
                PreviewFinishDocumentGeneration(status)
                return
            }
            PreviewSession.DocumentGeneration := false
        }
        if PreviewSession.CacheCommand {
            PreviewFinishCacheRequest(status = 2)
            return
        }
        if status != 2 {
            if status = 4 && PreviewLooksLikeDocument(PreviewSession.Path) {
                PreviewBeginDocumentGeneration(PreviewSession.Path)
                return
            }
            if PreviewLooksLikeDocument(PreviewSession.Path)
                PreviewShowDocumentError(status)
            else {
                PreviewRememberFailure(PreviewSession.Path, status)
                PreviewSession.State := "Error"
                PreviewPresentFallbackCard(PreviewSession.Path)
            }
            return
        }
        PreviewStopDocumentStatusTimers()
        width := response.Width
        height := response.Height
        stride := response.Stride
        if !IsObject(response.Pixels) {
            PreviewRememberFailure(PreviewSession.Path)
            PreviewHide("invalid-result", false)
            return
        }
        sourceKind := response.SourceKind
        if PreviewPresentPixels(
            width, height, stride, sourceKind, response.Pixels) {
            PreviewSession.State := "Visible"
            PreviewSession.VisiblePath := PreviewSession.Path
            PreviewQueueHoverCache(PreviewSession.Path, sourceKind)
        } else
            PreviewHide("no-space", false)
        return
    }
    if PreviewSession.State = "Loading"
        && ElapsedTickMilliseconds(
            PreviewSession.RequestStarted, A_TickCount)
            >= (PreviewLooksLikeDocument(PreviewSession.Path)
                ? 12000 : 3000) {
        SetTimer(PreviewPollResponse, 0)
        if PreviewSession.CacheCommand {
            PreviewTerminateCacheHelper()
            PreviewFinishCacheRequest(false)
            return
        }
        failedPath := PreviewSession.Path
        PreviewTerminateHungHelper()
        if PreviewLooksLikeDocument(failedPath) {
            PreviewSession.Path := failedPath
            PreviewShowDocumentError(10)
        } else {
            PreviewRememberFailure(failedPath)
            PreviewSession.Path := failedPath
            PreviewSession.State := "Error"
            PreviewPresentFallbackCard(failedPath)
        }
    }
}

PreviewTakeResponseSnapshot() {
    global PreviewResponseEvent, PREVIEW_MAP_BYTES, PREVIEW_PIXEL_OFFSET
    global PREVIEW_MAX_PIXEL_BYTES
    access := PreviewBeginMapAccess()
    try {
        if !IsObject(access)
            return 0
        mapView := access.View
        if !mapView || !PreviewResponseEvent
            return 0
        if DllCall("kernel32\WaitForSingleObject",
            "ptr", PreviewResponseEvent, "uint", 0, "uint") != 0
            return 0
        response := {
            Status: NumGet(mapView, 12, "uint"),
            Generation: NumGet(mapView, 16, "int64"),
            ListInstance: NumGet(mapView, 24, "int64"),
            PanelSession: NumGet(mapView, 32, "int64"),
            RequestId: NumGet(mapView, 40, "int64"),
            Width: NumGet(mapView, 128, "uint"),
            Height: NumGet(mapView, 132, "uint"),
            Stride: NumGet(mapView, 136, "uint"),
            SourceKind: NumGet(mapView, 140, "uint"),
            Pixels: 0
        }
        if response.Status != 2
            return response
        if !PreviewPixelLayoutIsValid(
            response.Width, response.Height, response.Stride)
            return response
        pixelBytes := response.Stride * response.Height
        pixels := Buffer(pixelBytes, 0)
        DllCall("ntdll\RtlMoveMemory", "ptr", pixels.Ptr,
            "ptr", mapView + PREVIEW_PIXEL_OFFSET, "uptr", pixelBytes)
        response.Pixels := pixels
        return response
    } finally PreviewEndMapAccess(access)
}

PreviewPixelLayoutIsValid(width, height, stride) {
    global PREVIEW_MAX_PIXEL_BYTES, PREVIEW_MAP_BYTES, PREVIEW_PIXEL_OFFSET
    if !width || !height || !stride
        return false
    ; Division-first bounds avoid trusting products derived from helper-owned
    ; metadata, even though AutoHotkey uses signed 64-bit integers here.
    if width > Floor(PREVIEW_MAX_PIXEL_BYTES / 4)
        return false
    widthBytes := width * 4
    if stride < widthBytes
        return false
    available := Min(PREVIEW_MAX_PIXEL_BYTES,
        PREVIEW_MAP_BYTES - PREVIEW_PIXEL_OFFSET)
    return height <= Floor(available / stride)
}

PreviewRememberFailure(path, status := 3) {
    global PreviewNegativeCache
    if path = ""
        return
    permanent := status = 5 || status = 6
    retryMs := status = 9 ? 20000
        : (status = 7 ? 30000 : (status = 10 ? 600000 : 60000))
    PreviewNegativeCache[PathKey(path)] := {
        Tick: A_TickCount, RetryMs: retryMs, Permanent: permanent,
        Status: status, Stamp: PreviewFileStamp(path)
    }
}

PreviewBeginDocumentGeneration(path) {
    global PreviewDocumentStatusDelayMs, PreviewDocumentLongStatusMs
    global PreviewDocumentHardTimeoutMs
    if !PreviewSendRequest(3, path) {
        PreviewShowDocumentError(7)
        return
    }
    SetTimer(PreviewShowDocumentStatus, -PreviewDocumentStatusDelayMs)
    SetTimer(PreviewShowDocumentLongStatus, -PreviewDocumentLongStatusMs)
    SetTimer(PreviewDocumentHardTimeout, -PreviewDocumentHardTimeoutMs)
}

PreviewShowDocumentStatus() {
    global PreviewSession, PreviewCacheEnabled
    if PreviewSession.State != "DocumentGenerating"
        && PreviewSession.State != "Loading"
        return
    PreviewSession.StatusKind := "initial"
    PreviewSession.StatusFrame := 0
    PreviewPresentStatusCard(
        "首次预览正在生成…", PreviewCacheEnabled ? "完成后将自动缓存" : "完成后将显示预览", true)
    SetTimer(PreviewDocumentAnimationTick, 350)
}

PreviewShowDocumentLongStatus() {
    global PreviewSession
    if PreviewSession.State != "DocumentGenerating"
        && PreviewSession.State != "Loading"
        return
    PreviewSession.StatusKind := "long"
    PreviewSession.StatusFrame := 0
    PreviewPresentStatusCard(
        "预览生成时间较长", "正在后台处理，稍后再次悬浮可查看", true)
}

PreviewDocumentAnimationTick() {
    global PreviewSession, PreviewCacheEnabled
    if (PreviewSession.State != "DocumentGenerating"
        && PreviewSession.State != "Loading")
        || PreviewSession.StatusKind = "" {
        SetTimer(PreviewDocumentAnimationTick, 0)
        return
    }
    PreviewSession.StatusFrame := Mod(PreviewSession.StatusFrame + 1, 4)
    if PreviewSession.StatusKind = "long"
        PreviewPresentStatusCard(
            "预览生成时间较长",
            "正在后台处理，稍后再次悬浮可查看", true, true)
    else
        PreviewPresentStatusCard(
            "首次预览正在生成…", PreviewCacheEnabled ? "完成后将自动缓存" : "完成后将显示预览", true, true)
}

PreviewDocumentHardTimeout() {
    global PreviewSession
    if !PreviewSession.DocumentGeneration
        return
    failedPath := PreviewSession.Path
    PreviewTerminateHungHelper()
    PreviewRememberFailure(failedPath, 10)
    wasVisibleRequest := PreviewSession.State = "DocumentGenerating"
    PreviewSession.State := wasVisibleRequest ? "Error" : "Hidden"
    PreviewSession.DocumentGeneration := false
    PreviewStopDocumentStatusTimers()
    if wasVisibleRequest
        PreviewPresentStatusCard(
            "暂时无法生成预览", "处理时间超过限制", false)
}

PreviewFinishDocumentGeneration(status) {
    global PreviewSession
    path := PreviewSession.Path
    PreviewSession.DocumentGeneration := false
    PreviewStopDocumentStatusTimers()
    if status = 2 {
        PreviewSendRequest(1, path)
        return
    }
    PreviewShowDocumentError(status)
}

PreviewStopDocumentStatusTimers() {
    global PreviewSession
    SetTimer(PreviewShowDocumentStatus, 0)
    SetTimer(PreviewShowDocumentLongStatus, 0)
    SetTimer(PreviewDocumentAnimationTick, 0)
    SetTimer(PreviewDocumentHardTimeout, 0)
    PreviewSession.StatusKind := ""
}

PreviewShowDocumentError(status) {
    global PreviewSession
    path := PreviewSession.Path
    PreviewStopDocumentStatusTimers()
    PreviewSession.State := "Error"
    PreviewSession.DocumentGeneration := false
    PreviewRememberFailure(path, status)
    if status = 5
        PreviewPresentFallbackCard(path)
    else if status = 6
        PreviewPresentFallbackCard(path)
    else if status = 7
        PreviewPresentFallbackCard(path)
    else if status = 10
        PreviewPresentFallbackCard(path)
    else
        PreviewPresentFallbackCard(path)
}

PreviewTerminateHungHelper() {
    global PreviewHelperPid, PreviewRestartTicks, PreviewSessionDisabled
    if PreviewHelperPid && ProcessExist(PreviewHelperPid)
        try ProcessClose(PreviewHelperPid)
    now := A_TickCount
    kept := []
    for tick in PreviewRestartTicks {
        if ElapsedTickMilliseconds(tick, now) <= 60000
            kept.Push(tick)
    }
    kept.Push(now)
    PreviewRestartTicks := kept
    PreviewCloseHelperObjects(false)
    if kept.Length > 3
        PreviewSessionDisabled := true
}

PreviewTerminateCacheHelper() {
    global PreviewHelperPid
    if PreviewHelperPid && ProcessExist(PreviewHelperPid)
        try ProcessClose(PreviewHelperPid)
    PreviewCloseHelperObjects(false)
}

; Client-coordinate layout, independent of monitor position and content type.
; Each corner has a horizontal and vertical avoidance option. Prefer the
; largest usable rectangle, then the opposite corner; keep the previous
; option within a small score band to prevent oscillation around the center.
PreviewCalculatePlacement(width, height, cursorX, cursorY, dpi, percent,
    previous := 0) {
    margin := Max(2, Round(6 * dpi / 96))
    gap := Max(1, Round(48 * dpi / 96))
    quantum := Max(1, Round(16 * dpi / 96))
    minSize := Max(1, Round(24 * dpi / 96))
    targetW := Min(Floor(width * percent / 100), width - 2 * margin)
    targetH := Min(Floor(height * percent / 100), height - 2 * margin)
    if targetW < minSize || targetH < minSize
        return 0
    best := 0
    stable := 0
    for right in [false, true] {
        for bottom in [false, true] {
            for horizontal in [true, false] {
                w := targetW, h := targetH
                if horizontal {
                    available := right ? width - margin - cursorX - gap
                        : cursorX - gap - margin
                    if available < w
                        w := Floor(available / quantum) * quantum
                } else {
                    available := bottom ? height - margin - cursorY - gap
                        : cursorY - gap - margin
                    if available < h
                        h := Floor(available / quantum) * quantum
                }
                if w < minSize || h < minSize
                    continue
                x := right ? width - margin - w : margin
                y := bottom ? height - margin - h : margin
                ; Normalize distances so a wide panel does not overwhelm the
                ; vertical preference. Distance only breaks near-area ties.
                distance := Abs((right ? width : 0) - cursorX) / width
                    + Abs((bottom ? height : 0) - cursorY) / height
                score := 100 * w * h / (targetW * targetH) + 12 * distance
                key := (right ? "R" : "L") . (bottom ? "B" : "T")
                    . (horizontal ? "X" : "Y")
                candidate := {X: x, Y: y, Width: w, Height: h,
                    Dpi: dpi, Key: key, Score: score}
                if !IsObject(best) || score > best.Score
                    best := candidate
                if IsObject(previous) && key = previous.Key
                    stable := candidate
            }
        }
    }
    if IsObject(stable) && stable.Score >= best.Score - 5
        return stable
    return best
}

PreviewPanelClientBounds() {
    global Panel
    if !IsObject(Panel)
        return 0
    rect := Buffer(16, 0)
    origin := Buffer(8, 0)
    if !DllCall("user32\GetClientRect", "ptr", Panel.Hwnd, "ptr", rect.Ptr)
        || !DllCall("user32\ClientToScreen", "ptr", Panel.Hwnd, "ptr", origin.Ptr)
        return 0
    x := NumGet(origin, 0, "int"), y := NumGet(origin, 4, "int")
    w := NumGet(rect, 8, "int"), h := NumGet(rect, 12, "int")
    dpi := DllCall("user32\GetDpiForWindow", "ptr", Panel.Hwnd, "uint")
    return {X: x, Y: y, Width: w, Height: h, Dpi: dpi ? dpi : 96}
}

PreviewCalculateSidePlacement(panelRect, work, dpi, mode, widthDip) {
    if mode != "Left" && mode != "Right"
        return 0
    gap := Round(4 * dpi / 96)
    minWidth := Round(180 * dpi / 96)
    workRight := work.X + work.Width
    workBottom := work.Y + work.Height
    edge := mode = "Left" ? Min(panelRect.X - gap, workRight)
        : Max(panelRect.X + panelRect.Width + gap, work.X)
    available := mode = "Left" ? edge - work.X : workRight - edge
    width := Min(Round(widthDip * dpi / 96), available)
    height := Min(panelRect.Height, work.Height)
    if width < minWidth || height <= 0
        return 0
    return {X: mode = "Left" ? edge - width : edge,
        Y: Max(work.Y, Min(panelRect.Y, workBottom - height)),
        Width: width, Height: height, Dpi: dpi, Key: mode}
}

PreviewCurrentSidePlacement(work, dpi) {
    global Panel, PreviewMode, PreviewWidthDip, PreviewFrame
    rect := Buffer(16, 0)
    if !DllCall("user32\GetWindowRect", "ptr", Panel.Hwnd, "ptr", rect.Ptr)
        return 0
    x := NumGet(rect, 0, "int"), y := NumGet(rect, 4, "int")
    ; AHK identifiers are case-insensitive: never assign a rectangle to Panel.
    panelRect := {X: x, Y: y, Width: NumGet(rect, 8, "int") - x,
        Height: NumGet(rect, 12, "int") - y}
    r := PreviewCalculateSidePlacement(panelRect, work, dpi, PreviewMode, PreviewWidthDip)
    if !IsObject(r)
        return 0
    ; Keep the original compact external image height (documents and
    ; generating cards use the available panel height).
    frame := PreviewFrame
    if IsObject(frame) {
        if frame.Kind = "status" && frame.StatusKind = "fallback"
            r.Height := Min(r.Height, Round(360 * dpi / 96))
        else if frame.Kind = "pixels" && frame.SourceKind < 4 {
            padding := PreviewCanvasPadding(r.Width, r.Height, dpi)
            infoHeight := PreviewFileInfoHeight(r.Height, dpi)
            fit := PreviewFitPixels(frame.Width, frame.Height,
                Max(1, r.Width - 2 * padding),
                Max(1, r.Height - 2 * padding - infoHeight),
                frame.SourceKind = 2 ? 1000.0 : 1.0)
            r.Height := Min(r.Height, fit.Height + 2 * padding + infoHeight)
        }
    }
    r.Y := Max(work.Y, Min(panelRect.Y, work.Y + work.Height - r.Height))
    return r
}

PreviewCurrentPlacement() {
    global PreviewSizePercent, PreviewStatusRect, Panel, PreviewMode
    bounds := PreviewPanelClientBounds()
    if !IsObject(bounds)
        return 0
    ; If the panel is partly offscreen, use only its visible client area.
    monitor := DllCall("user32\MonitorFromWindow", "ptr", Panel.Hwnd,
        "uint", 2, "ptr")
    info := Buffer(40, 0)
    NumPut("uint", 40, info, 0)
    if DllCall("user32\GetMonitorInfoW", "ptr", monitor, "ptr", info.Ptr) {
        if PreviewMode != "Inside" {
            workX := NumGet(info, 20, "int"), workY := NumGet(info, 24, "int")
            work := {X: workX, Y: workY,
                Width: NumGet(info, 28, "int") - workX,
                Height: NumGet(info, 32, "int") - workY}
            return PreviewCurrentSidePlacement(work, bounds.Dpi)
        }
        right := Min(bounds.X + bounds.Width, NumGet(info, 28, "int"))
        bottom := Min(bounds.Y + bounds.Height, NumGet(info, 32, "int"))
        bounds.X := Max(bounds.X, NumGet(info, 20, "int"))
        bounds.Y := Max(bounds.Y, NumGet(info, 24, "int"))
        bounds.Width := right - bounds.X
        bounds.Height := bottom - bounds.Y
    }
    if PreviewMode != "Inside" || bounds.Width <= 0 || bounds.Height <= 0
        return 0
    point := Buffer(8, 0)
    if !DllCall("user32\GetCursorPos", "ptr", point.Ptr)
        return 0
    ; Keyboard-triggered previews also avoid the cursor. Clamp an outside
    ; cursor to the nearest edge instead of positioning outside the panel.
    x := Max(0, Min(bounds.Width, NumGet(point, 0, "int") - bounds.X))
    y := Max(0, Min(bounds.Height, NumGet(point, 4, "int") - bounds.Y))
    signature := bounds.X "|" bounds.Y "|" bounds.Width "|" bounds.Height
        . "|" bounds.Dpi "|" x "|" y "|" PreviewSizePercent
    if IsObject(PreviewStatusRect) && HasProp(PreviewStatusRect, "Input")
        && PreviewStatusRect.Input = signature
        return PreviewStatusRect
    r := PreviewCalculatePlacement(bounds.Width, bounds.Height,
        x, y, bounds.Dpi, PreviewSizePercent, PreviewStatusRect)
    if IsObject(r) {
        r.X += bounds.X
        r.Y += bounds.Y
        r.Input := signature
    }
    return r
}

PreviewPresentStatusCard(line1, line2 := "", animated := false,
    internalOnly := false) {
    global PreviewSession, PreviewFrame
    if internalOnly && (!IsObject(PreviewFrame) || PreviewFrame.Kind != "status"
        || !PreviewFrame.Animated)
        return false
    generation := PreviewSession.Generation
    frame := {Kind: "status", Line1: line1, Line2: line2,
        Animated: animated, StatusKind: PreviewSession.StatusKind,
        StatusFrame: PreviewSession.StatusFrame, Icon: 0}
    if frame.StatusKind = "fallback"
        frame.Icon := LoadHighResolutionShellLookupIcon(
            PreviewSession.Path, 0, false, true, 128)
    if generation != PreviewSession.Generation {
        PreviewReleaseFrame(frame)
        return false
    }
    return PreviewShowFrame(frame)
}

PreviewPresentFallbackCard(path) {
    global PreviewSession
    PreviewSession.StatusKind := "fallback"
    SplitPath(path, &name)
    return PreviewPresentStatusCard(name, PreviewFormatFileDetails(path), false)
}

PreviewFormatFileDetails(path) {
    size := 0
    try size := FileGetSize(path)
    catch
        size := 0
    if size >= 1024 * 1024
        sizeText := Format("{:.1f} MB", size / 1024 / 1024)
    else
        sizeText := Format("{:.1f} KB", Max(0.1, size / 1024))
    modified := "修改时间不可用"
    try modified := FormatTime(FileGetTime(path, "M"), "yyyy-MM-dd HH:mm")
    return sizeText "    " modified
}

PreviewBuildStatusCanvas(width, height, dpi, frame) {
    global PreviewCanvasDc, PreviewCanvasBitmap, PreviewCanvasOldBitmap
    global PreviewCanvasWidth, PreviewCanvasHeight
    global PreviewBackgroundColor
    line1 := frame.Line1, line2 := frame.Line2
    screenDc := DllCall("user32\GetDC", "ptr", 0, "ptr")
    dc := DllCall("gdi32\CreateCompatibleDC",
        "ptr", screenDc, "ptr")
    bitmap := DllCall("gdi32\CreateCompatibleBitmap",
        "ptr", screenDc, "int", width, "int", height, "ptr")
    DllCall("user32\ReleaseDC", "ptr", 0, "ptr", screenDc)
    if !dc || !bitmap {
        PreviewReleaseCanvasObjects(dc, bitmap, 0)
        return false
    }
    oldBitmap := DllCall("gdi32\SelectObject",
        "ptr", dc, "ptr", bitmap, "ptr")
    rect := Buffer(16, 0)
    NumPut("int", width, rect, 8)
    NumPut("int", height, rect, 12)
    cardBackground := frame.StatusKind = "fallback"
        ? PreviewBackgroundColor : 0x00F8F8F8
    background := DllCall("gdi32\CreateSolidBrush",
        "uint", cardBackground, "ptr")
    DllCall("user32\FillRect", "ptr", dc,
        "ptr", rect.Ptr, "ptr", background)
    DllCall("gdi32\DeleteObject", "ptr", background)
    DllCall("gdi32\SetBkMode", "ptr", dc, "int", 1)
    DllCall("gdi32\SetTextColor", "ptr", dc,
        "uint", frame.StatusKind = "fallback" ? 0x00D5D5D5 : 0x003A342F)
    lineHeight := Max(1, Min(Round(24 * dpi / 96), Floor((height - 2 * PreviewCanvasPadding(width, height, dpi)) / 2)))
    titleSize := DllCall("kernel32\MulDiv",
        "int", frame.StatusKind = "fallback" ? 14 : 15,
        "int", dpi, "int", 96, "int")
    bodySize := DllCall("kernel32\MulDiv",
        "int", frame.StatusKind = "fallback" ? 14 : 12,
        "int", dpi, "int", 96, "int")
    titleSize := Max(1, Min(titleSize, lineHeight - 2))
    bodySize := Max(1, Min(bodySize, lineHeight - 2))
    titleFont := DllCall("gdi32\CreateFontW",
        "int", -titleSize, "int", 0, "int", 0, "int", 0,
        "int", 600, "uint", 0, "uint", 0, "uint", 0,
        "uint", 1, "uint", 0, "uint", 0, "uint", 5,
        "uint", 0, "wstr", "Microsoft YaHei UI", "ptr")
    bodyFont := DllCall("gdi32\CreateFontW",
        "int", -bodySize, "int", 0, "int", 0, "int", 0,
        "int", 400, "uint", 0, "uint", 0, "uint", 0,
        "uint", 1, "uint", 0, "uint", 0, "uint", 5,
        "uint", 0, "wstr", "Microsoft YaHei UI", "ptr")
    oldFont := DllCall("gdi32\SelectObject",
        "ptr", dc, "ptr", titleFont, "ptr")
    if frame.Animated {
        suffixes := ["", " ·", " ··", " ···"]
        line1 .= suffixes[frame.StatusFrame + 1]
    }
    padding := PreviewCanvasPadding(width, height, dpi)
    textHeight := lineHeight * (line2 = "" ? 1 : 2)
    iconSize := frame.Icon ? Max(0, Min(Round(112 * dpi / 96),
        width - 2 * padding, height - 3 * padding - textHeight)) : 0
    top := Max(padding, Floor((height - textHeight - iconSize
        - (iconSize ? padding : 0)) / 2))
    if iconSize {
        DllCall("user32\DrawIconEx", "ptr", dc,
            "int", Floor((width - iconSize) / 2), "int", top,
            "ptr", frame.Icon, "int", iconSize, "int", iconSize,
            "uint", 0, "ptr", 0, "uint", 3)
        top += iconSize + padding
    }
    PreviewDrawCompactLine(dc, line1, padding, top,
        width - padding, top + lineHeight)
    if line2 != "" {
        DllCall("gdi32\SelectObject", "ptr", dc, "ptr", bodyFont, "ptr")
        DllCall("gdi32\SetTextColor", "ptr", dc,
            "uint", frame.StatusKind = "fallback" ? 0x00B3A79E : 0x00706055)
        PreviewDrawCompactLine(dc, line2, padding, top + lineHeight,
            width - padding, top + textHeight)
    }
    DllCall("gdi32\SelectObject", "ptr", dc, "ptr", oldFont, "ptr")
    DllCall("gdi32\DeleteObject", "ptr", titleFont)
    DllCall("gdi32\DeleteObject", "ptr", bodyFont)
    border := DllCall("gdi32\CreateSolidBrush",
        "uint", 0x00D7D3CD, "ptr")
    DllCall("user32\FrameRect", "ptr", dc,
        "ptr", rect.Ptr, "ptr", border)
    DllCall("gdi32\DeleteObject", "ptr", border)
    previousDc := PreviewCanvasDc
    previousBitmap := PreviewCanvasBitmap
    previousOldBitmap := PreviewCanvasOldBitmap
    PreviewCanvasDc := dc
    PreviewCanvasBitmap := bitmap
    PreviewCanvasOldBitmap := oldBitmap
    PreviewCanvasWidth := width
    PreviewCanvasHeight := height
    PreviewReleaseCanvasObjects(previousDc, previousBitmap, previousOldBitmap)
    return true
}

PreviewDrawCompactLine(dc, text, left, top, right, bottom) {
    rect := Buffer(16, 0)
    NumPut("int", left, "int", top, "int", right, "int", bottom, rect)
    DllCall("user32\DrawTextW", "ptr", dc, "wstr", text, "int", -1,
        "ptr", rect.Ptr, "uint", 0x1 | 0x4 | 0x20 | 0x8000 | 0x800)
}

PreviewPresentPixels(sourceWidth, sourceHeight, sourceStride,
    sourceKind := 0, sourcePixels := 0) {
    global PreviewSession, PreviewShowFileInfo
    if !IsObject(sourcePixels)
        return false
    name := "", details := ""
    if PreviewShowFileInfo {
        SplitPath(PreviewSession.Path, &name)
        details := PreviewFormatFileDetails(PreviewSession.Path)
    }
    frame := {Kind: "pixels", Width: sourceWidth, Height: sourceHeight,
        Stride: sourceStride, SourceKind: sourceKind, Pixels: sourcePixels,
        Name: name, Details: details, Icon: 0}
    return PreviewShowFrame(frame)
}

PreviewReleaseFrame(frame) {
    if IsObject(frame) && frame.Icon
        DllCall("user32\DestroyIcon", "ptr", frame.Icon)
}

PreviewShowFrame(frame) {
    global PreviewFrame
    priorCritical := A_IsCritical
    Critical("On")
    try {
        old := PreviewFrame
        PreviewFrame := frame
        PreviewReleaseFrame(old)
        if !PreviewUpdatePlacement(true)
            return false
        SetTimer(PreviewUpdatePlacement, 33)
        return true
    } finally Critical(priorCritical)
}

; Only a displayed frame owns this timer and its bounded pixel snapshot.
; Position-only movement reuses the existing bitmap. Size changes render from
; the already validated response; no helper requests/cache work on mouse move.
PreviewUpdatePlacement(force := false) {
    global Panel, PanelVisible, PreviewFrame, PreviewStatusRect
    global PreviewWindow, PreviewBackgroundOpacity
    priorCritical := A_IsCritical
    Critical("On")
    try {
        if !IsObject(PreviewFrame) {
            SetTimer(PreviewUpdatePlacement, 0)
            return false
        }
        if !PanelVisible || !IsObject(Panel)
            || !DllCall("user32\IsWindowVisible", "ptr", Panel.Hwnd) {
            PreviewHideWindowOnly()
            return false
        }
        r := PreviewCurrentPlacement()
        if !IsObject(r) {
            PreviewHideWindowOnly()
            return false
        }
        previous := PreviewStatusRect
        sameSize := IsObject(previous) && r.Width = previous.Width
            && r.Height = previous.Height && r.Dpi = previous.Dpi
        samePosition := IsObject(previous) && r.X = previous.X && r.Y = previous.Y
        if !force && sameSize && samePosition {
            PreviewStatusRect := r
            return true
        }
        frame := PreviewFrame
        redraw := force || !sameSize
            || (frame.Kind = "pixels" && PreviewBackgroundOpacity < 255)
        if redraw {
            if frame.Kind = "status"
                ok := PreviewBuildStatusCanvas(r.Width, r.Height, r.Dpi, frame)
            else {
                padding := PreviewCanvasPadding(r.Width, r.Height, r.Dpi)
                infoHeight := PreviewFileInfoHeight(r.Height, r.Dpi)
                scaleLimit := frame.SourceKind = 2 || frame.SourceKind >= 4
                    ? 1000.0 : 1.0
                fit := PreviewFitPixels(frame.Width, frame.Height,
                    Max(1, r.Width - padding * 2),
                    Max(1, r.Height - padding * 2 - infoHeight), scaleLimit)
                ok := PreviewBuildCanvas(r.Width, r.Height, padding,
                    fit.Width, fit.Height, frame.Width, frame.Height,
                    frame.Stride, frame.Pixels, r.X, r.Y, r.Dpi,
                    frame.Name, frame.Details)
            }
            if !ok {
                PreviewHideWindowOnly()
                return false
            }
        }
        if !PreviewEnsureWindow() {
            PreviewHideWindowOnly()
            return false
        }
        zorder := PreviewIsTopmostMode() ? -1 : -2
        flags := 0x0010 | 0x0040 ; NOACTIVATE | SHOWWINDOW
        if IsObject(previous)
            flags |= 0x0004 ; NOZORDER
        if !DllCall("user32\SetWindowPos", "ptr", PreviewWindow.Hwnd,
            "ptr", zorder, "int", r.X, "int", r.Y,
            "int", r.Width, "int", r.Height, "uint", flags) {
            PreviewHideWindowOnly()
            return false
        }
        PreviewStatusRect := r
        if redraw {
            DllCall("user32\InvalidateRect", "ptr", PreviewWindow.Hwnd,
                "ptr", 0, "int", 0)
            DllCall("user32\UpdateWindow", "ptr", PreviewWindow.Hwnd)
        }
        return true
    } finally Critical(priorCritical)
}

PreviewCanvasPadding(width, height, dpi) {
    return Max(1, Min(Round(6 * dpi / 96), Floor(Min(width, height) / 8)))
}

PreviewFileInfoHeight(height, dpi) {
    global PreviewShowFileInfo
    return PreviewShowFileInfo ? Min(Round(44 * dpi / 96), Floor(height / 2)) : 0
}

PreviewFitPixels(sourceWidth, sourceHeight, maxWidth, maxHeight, scaleLimit := 1.0) {
    scale := Min(scaleLimit, maxWidth / sourceWidth, maxHeight / sourceHeight)
    return {Width: Max(1, Floor(sourceWidth * scale)),
        Height: Max(1, Floor(sourceHeight * scale))}
}

PreviewBuildCanvas(windowWidth, windowHeight, padding, drawWidth, drawHeight,
    sourceWidth, sourceHeight, sourceStride, sourcePixels, screenX, screenY,
    dpi := 96, name := "", details := "") {
    global PreviewCanvasDc, PreviewCanvasBitmap, PreviewCanvasOldBitmap
    global PreviewCanvasWidth, PreviewCanvasHeight
    global PreviewBackgroundColor, PreviewBackgroundOpacity
    global PreviewShowFileInfo, PreviewWindow
    if !IsObject(sourcePixels)
        return false
    canvasDc := 0
    canvasBitmap := 0
    canvasOldBitmap := 0
    sourceDc := 0
    sourceBitmap := 0
    oldSource := 0
    patternDc := 0
    patternBitmap := 0
    patternOldBitmap := 0
    checkerBrush := 0
    lightBrush := 0
    darkBrush := 0
    border := 0
    try {
        screenDc := DllCall("user32\GetDC", "ptr", 0, "ptr")
        canvasDc := DllCall("gdi32\CreateCompatibleDC",
            "ptr", screenDc, "ptr")
        canvasBitmap := DllCall("gdi32\CreateCompatibleBitmap",
            "ptr", screenDc, "int", windowWidth, "int", windowHeight, "ptr")
        DllCall("user32\ReleaseDC", "ptr", 0, "ptr", screenDc)
        if !canvasDc || !canvasBitmap
            return false
        canvasOldBitmap := DllCall("gdi32\SelectObject",
            "ptr", canvasDc, "ptr", canvasBitmap, "ptr")

        ; Prepare the replacement image completely while the old frame stays
        ; visible. Only the final desktop sample and composition occur during
        ; the bounded hidden interval.
        sourceInfo := Buffer(40, 0)
        NumPut("uint", 40, sourceInfo, 0)
        NumPut("int", sourceWidth, sourceInfo, 4)
        NumPut("int", -sourceHeight, sourceInfo, 8)
        NumPut("ushort", 1, sourceInfo, 12)
        NumPut("ushort", 32, sourceInfo, 14)
        NumPut("uint", 0, sourceInfo, 16)
        sourceDc := DllCall("gdi32\CreateCompatibleDC",
            "ptr", canvasDc, "ptr")
        sourceBits := 0
        sourceBitmap := DllCall("gdi32\CreateDIBSection", "ptr", sourceDc,
            "ptr", sourceInfo.Ptr, "uint", 0, "ptr*", &sourceBits,
            "ptr", 0, "uint", 0, "ptr")
        if !sourceBitmap || !sourceBits
            return false
        oldSource := DllCall("gdi32\SelectObject",
            "ptr", sourceDc, "ptr", sourceBitmap, "ptr")
        destinationStride := sourceWidth * 4
        if sourceStride = destinationStride
            DllCall("ntdll\RtlMoveMemory", "ptr", sourceBits,
                "ptr", sourcePixels.Ptr, "uptr", destinationStride * sourceHeight)
        else {
            Loop sourceHeight {
                rowOffset := A_Index - 1
                DllCall("ntdll\RtlMoveMemory",
                    "ptr", sourceBits + rowOffset * destinationStride,
                    "ptr", sourcePixels.Ptr + rowOffset * sourceStride,
                    "uptr", destinationStride)
            }
        }

        ; Build one reusable 2x2 checker tile before hiding the old frame.
        ; Filling the image area with a pattern brush is one GDI operation,
        ; replacing thousands of per-cell FillRect calls in the hidden phase.
        tile := Max(6, Floor(padding))
        patternSize := tile * 2
        patternDc := DllCall("gdi32\CreateCompatibleDC",
            "ptr", canvasDc, "ptr")
        patternBitmap := DllCall("gdi32\CreateCompatibleBitmap",
            "ptr", canvasDc, "int", patternSize, "int", patternSize, "ptr")
        if !patternDc || !patternBitmap
            return false
        patternOldBitmap := DllCall("gdi32\SelectObject",
            "ptr", patternDc, "ptr", patternBitmap, "ptr")
        lightBrush := DllCall("gdi32\CreateSolidBrush",
            "uint", 0x00D8D8D8, "ptr")
        darkBrush := DllCall("gdi32\CreateSolidBrush",
            "uint", 0x00B8B8B8, "ptr")
        patternRect := Buffer(16, 0)
        NumPut("int", patternSize, patternRect, 8)
        NumPut("int", patternSize, patternRect, 12)
        DllCall("user32\FillRect", "ptr", patternDc,
            "ptr", patternRect.Ptr, "ptr", lightBrush)
        for cellOrigin in [{X: tile, Y: 0}, {X: 0, Y: tile}] {
            cell := Buffer(16, 0)
            NumPut("int", cellOrigin.X, cell, 0)
            NumPut("int", cellOrigin.Y, cell, 4)
            NumPut("int", cellOrigin.X + tile, cell, 8)
            NumPut("int", cellOrigin.Y + tile, cell, 12)
            DllCall("user32\FillRect", "ptr", patternDc,
                "ptr", cell.Ptr, "ptr", darkBrush)
        }
        checkerBrush := DllCall("gdi32\CreatePatternBrush",
            "ptr", patternBitmap, "ptr")
        if !checkerBrush
            return false

        ; Opaque mode never samples the desktop and therefore never hides the
        ; old preview during a switch. Translucent compatibility mode must
        ; briefly hide it to avoid recursively capturing the preview itself.
        if PreviewBackgroundOpacity < 255 && IsObject(PreviewWindow)
            DllCall("user32\ShowWindow", "ptr", PreviewWindow.Hwnd, "int", 0)
        PreviewPaintConfiguredBackground(canvasDc,
            windowWidth, windowHeight, screenX, screenY,
            PreviewBackgroundColor, PreviewBackgroundOpacity)
        infoHeight := PreviewFileInfoHeight(windowHeight, dpi)
        imageAreaHeight := Max(1, windowHeight - padding * 2 - infoHeight)
        imageX := Floor((windowWidth - drawWidth) / 2)
        imageY := padding + Max(0, Floor((imageAreaHeight - drawHeight) / 2))
        imageRect := Buffer(16, 0)
        NumPut("int", imageX, imageRect, 0)
        NumPut("int", imageY, imageRect, 4)
        NumPut("int", imageX + drawWidth, imageRect, 8)
        NumPut("int", imageY + drawHeight, imageRect, 12)
        DllCall("user32\FillRect", "ptr", canvasDc,
            "ptr", imageRect.Ptr, "ptr", checkerBrush)
        blend := Buffer(4, 0)
        NumPut("uchar", 255, blend, 2)
        NumPut("uchar", 1, blend, 3) ; AC_SRC_ALPHA
        DllCall("msimg32\AlphaBlend", "ptr", canvasDc,
            "int", imageX, "int", imageY, "int", drawWidth, "int", drawHeight,
            "ptr", sourceDc, "int", 0, "int", 0,
            "int", sourceWidth, "int", sourceHeight,
            "uint", NumGet(blend, 0, "uint"))
        if PreviewShowFileInfo
            PreviewDrawFileInfo(canvasDc, windowWidth, windowHeight,
                padding, dpi, name, details)
        rect := Buffer(16, 0)
        NumPut("int", windowWidth, rect, 8)
        NumPut("int", windowHeight, rect, 12)
        border := DllCall("gdi32\CreateSolidBrush",
            "uint", 0x00505050, "ptr")
        DllCall("user32\FrameRect", "ptr", canvasDc,
            "ptr", rect.Ptr, "ptr", border)

        ; Atomic canvas swap: WM_PAINT sees either the complete old frame or
        ; the complete new frame, never a partially constructed bitmap.
        previousCanvasDc := PreviewCanvasDc
        previousCanvasBitmap := PreviewCanvasBitmap
        previousCanvasOldBitmap := PreviewCanvasOldBitmap
        PreviewCanvasDc := canvasDc
        PreviewCanvasBitmap := canvasBitmap
        PreviewCanvasOldBitmap := canvasOldBitmap
        PreviewCanvasWidth := windowWidth
        PreviewCanvasHeight := windowHeight
        canvasDc := 0
        canvasBitmap := 0
        canvasOldBitmap := 0
        PreviewReleaseCanvasObjects(previousCanvasDc,
            previousCanvasBitmap, previousCanvasOldBitmap)
        return true
    } finally {
        if sourceDc && oldSource
            DllCall("gdi32\SelectObject", "ptr", sourceDc,
                "ptr", oldSource)
        if sourceBitmap
            DllCall("gdi32\DeleteObject", "ptr", sourceBitmap)
        if sourceDc
            DllCall("gdi32\DeleteDC", "ptr", sourceDc)
        if patternDc && patternOldBitmap
            DllCall("gdi32\SelectObject", "ptr", patternDc,
                "ptr", patternOldBitmap)
        if checkerBrush {
            DllCall("gdi32\DeleteObject", "ptr", checkerBrush)
            checkerBrush := 0
        }
        if patternBitmap
            DllCall("gdi32\DeleteObject", "ptr", patternBitmap)
        if patternDc
            DllCall("gdi32\DeleteDC", "ptr", patternDc)
        for object in [checkerBrush, lightBrush, darkBrush, border] {
            if object
                DllCall("gdi32\DeleteObject", "ptr", object)
        }
        if canvasDc && canvasOldBitmap
            DllCall("gdi32\SelectObject", "ptr", canvasDc,
                "ptr", canvasOldBitmap)
        if canvasBitmap
            DllCall("gdi32\DeleteObject", "ptr", canvasBitmap)
        if canvasDc
            DllCall("gdi32\DeleteDC", "ptr", canvasDc)
    }
}

PreviewDrawFileInfo(targetDc, width, height, padding, dpi, name, details) {
    infoHeight := PreviewFileInfoHeight(height, dpi)
    lineHeight := Max(1, Floor(infoHeight / 2))
    barTop := height - padding - infoHeight
    fontHeight := Max(1, Min(Round(13 * dpi / 96), lineHeight - 2))
    font := DllCall("gdi32\CreateFontW", "int", -fontHeight,
        "int", 0, "int", 0, "int", 0, "int", 400, "uint", 0,
        "uint", 0, "uint", 0, "uint", 1, "uint", 0, "uint", 0,
        "uint", 0, "uint", 0, "wstr", "Microsoft YaHei UI", "ptr")
    old := DllCall("gdi32\SelectObject", "ptr", targetDc, "ptr", font, "ptr")
    DllCall("gdi32\SetBkMode", "ptr", targetDc, "int", 1)
    DllCall("gdi32\SetTextColor", "ptr", targetDc, "uint", 0x00B3A79E)
    PreviewDrawCompactLine(targetDc, details, padding, barTop,
        width - padding, barTop + lineHeight)
    DllCall("gdi32\SetTextColor", "ptr", targetDc, "uint", 0x00D5D5D5)
    PreviewDrawCompactLine(targetDc, name, padding, barTop + lineHeight,
        width - padding, height - padding)
    DllCall("gdi32\SelectObject", "ptr", targetDc, "ptr", old, "ptr")
    DllCall("gdi32\DeleteObject", "ptr", font)
}

PreviewPaintConfiguredBackground(targetDc, width, height,
    screenX, screenY, color, opacity) {
    rect := Buffer(16, 0)
    NumPut("int", width, rect, 8)
    NumPut("int", height, rect, 12)
    fallbackBrush := DllCall("gdi32\CreateSolidBrush",
        "uint", color, "ptr")
    DllCall("user32\FillRect", "ptr", targetDc,
        "ptr", rect.Ptr, "ptr", fallbackBrush)
    DllCall("gdi32\DeleteObject", "ptr", fallbackBrush)
    if opacity >= 255
        return

    screenDc := DllCall("user32\GetDC", "ptr", 0, "ptr")
    if screenDc {
        DllCall("gdi32\BitBlt", "ptr", targetDc,
            "int", 0, "int", 0, "int", width, "int", height,
            "ptr", screenDc, "int", screenX, "int", screenY,
            "uint", 0x40CC0020, "int") ; SRCCOPY | CAPTUREBLT
        DllCall("user32\ReleaseDC", "ptr", 0, "ptr", screenDc)
    }

    shadeDc := DllCall("gdi32\CreateCompatibleDC",
        "ptr", targetDc, "ptr")
    shadeBitmap := shadeDc
        ? DllCall("gdi32\CreateCompatibleBitmap", "ptr", targetDc,
            "int", 1, "int", 1, "ptr") : 0
    if !shadeDc || !shadeBitmap {
        if shadeBitmap
            DllCall("gdi32\DeleteObject", "ptr", shadeBitmap)
        if shadeDc
            DllCall("gdi32\DeleteDC", "ptr", shadeDc)
        return
    }
    oldShade := DllCall("gdi32\SelectObject", "ptr", shadeDc,
        "ptr", shadeBitmap, "ptr")
    pixelRect := Buffer(16, 0)
    NumPut("int", 1, pixelRect, 8)
    NumPut("int", 1, pixelRect, 12)
    shadeBrush := DllCall("gdi32\CreateSolidBrush",
        "uint", color, "ptr")
    DllCall("user32\FillRect", "ptr", shadeDc,
        "ptr", pixelRect.Ptr, "ptr", shadeBrush)
    DllCall("gdi32\DeleteObject", "ptr", shadeBrush)
    blend := Buffer(4, 0)
    NumPut("uchar", Max(0, Min(255, opacity)), blend, 2)
    DllCall("msimg32\AlphaBlend", "ptr", targetDc,
        "int", 0, "int", 0, "int", width, "int", height,
        "ptr", shadeDc, "int", 0, "int", 0, "int", 1, "int", 1,
        "uint", NumGet(blend, 0, "uint"), "int")
    DllCall("gdi32\SelectObject", "ptr", shadeDc,
        "ptr", oldShade, "ptr")
    DllCall("gdi32\DeleteObject", "ptr", shadeBitmap)
    DllCall("gdi32\DeleteDC", "ptr", shadeDc)
}

PreviewEnsureWindow() {
    global PreviewWindow, Panel
    if IsObject(PreviewWindow)
        return true
    ; Layered WS_EX_TRANSPARENT passes input through to panel controls.
    ; NOACTIVATE preserves ListView focus and keyboard navigation.
    PreviewWindow := Gui("-Caption +ToolWindow +Owner" Panel.Hwnd
        . " +E0x08080020", "PopDrop Preview")
    if !DllCall("user32\SetLayeredWindowAttributes", "ptr", PreviewWindow.Hwnd,
        "uint", 0, "uchar", 255, "uint", 2) {
        PreviewWindow.Destroy()
        PreviewWindow := 0
        return false
    }
    PreviewWindow.MarginX := 0
    PreviewWindow.MarginY := 0
    OnMessage(0x000F, PreviewWindowPaint) ; WM_PAINT
    PreviewApplyWindowMode()
    return true
}

PreviewWindowPaint(wParam, lParam, msg, hwnd) {
    global PreviewWindow, PreviewCanvasDc
    global PreviewCanvasWidth, PreviewCanvasHeight
    if !IsObject(PreviewWindow) || hwnd != PreviewWindow.Hwnd
        return
    paint := Buffer(A_PtrSize = 8 ? 72 : 64, 0)
    hdc := DllCall("user32\BeginPaint", "ptr", hwnd,
        "ptr", paint.Ptr, "ptr")
    if hdc && PreviewCanvasDc
        DllCall("gdi32\BitBlt", "ptr", hdc, "int", 0, "int", 0,
            "int", PreviewCanvasWidth, "int", PreviewCanvasHeight,
            "ptr", PreviewCanvasDc, "int", 0, "int", 0, "uint", 0x00CC0020)
    DllCall("user32\EndPaint", "ptr", hwnd, "ptr", paint.Ptr)
    return 0
}

PreviewIsTopmostMode() {
    global WindowMode, WINDOW_MODE_NORMAL
    return WindowMode != WINDOW_MODE_NORMAL
}

PreviewApplyWindowMode() {
    global PreviewWindow
    if !IsObject(PreviewWindow)
        return
    zorder := PreviewIsTopmostMode() ? -1 : -2
    ; SWP_NOACTIVATE keeps z-order changes from activating the tool window.
    DllCall("user32\SetWindowPos", "ptr", PreviewWindow.Hwnd,
        "ptr", zorder, "int", 0, "int", 0, "int", 0, "int", 0,
        "uint", 0x0001 | 0x0002 | 0x0010) ; NOSIZE|NOMOVE|NOACTIVATE
}

PreviewHideWindowOnly() {
    global PreviewWindow, PreviewFrame, PreviewStatusRect
    priorCritical := A_IsCritical
    Critical("On")
    try {
        SetTimer(PreviewUpdatePlacement, 0)
        if IsObject(PreviewWindow)
            DllCall("user32\ShowWindow", "ptr", PreviewWindow.Hwnd, "int", 0)
        old := PreviewFrame
        PreviewFrame := 0
        PreviewStatusRect := 0
        PreviewReleaseFrame(old)
        PreviewReleaseCanvas()
    } finally Critical(priorCritical)
}

PreviewReleaseCanvas() {
    global PreviewCanvasDc, PreviewCanvasBitmap, PreviewCanvasOldBitmap
    global PreviewCanvasWidth, PreviewCanvasHeight
    dc := PreviewCanvasDc, bitmap := PreviewCanvasBitmap, old := PreviewCanvasOldBitmap
    PreviewCanvasDc := 0
    PreviewCanvasBitmap := 0
    PreviewCanvasOldBitmap := 0
    PreviewCanvasWidth := 0
    PreviewCanvasHeight := 0
    PreviewReleaseCanvasObjects(dc, bitmap, old)
}

PreviewReleaseCanvasObjects(canvasDc, canvasBitmap, oldBitmap) {
    if canvasDc && oldBitmap
        DllCall("gdi32\SelectObject", "ptr", canvasDc,
            "ptr", oldBitmap)
    if canvasBitmap
        DllCall("gdi32\DeleteObject", "ptr", canvasBitmap)
    if canvasDc
        DllCall("gdi32\DeleteDC", "ptr", canvasDc)
}

PreviewQueueHoverCache(path, sourceKind) {
    global PreviewHoverCacheQueue, PreviewCacheEnabled
    if !PreviewCacheEnabled
        return
    ; 1=image cache, 4=text already cached by the foreground worker,
    ; 6=document cache. Only uncached original/Shell results need the
    ; low-priority hidden-session snapshot pass.
    if sourceKind != 2 && sourceKind != 3 && sourceKind != 5
        return
    if !PreviewLooksLikeImage(path) && !PreviewLooksLikeDocument(path)
        return
    if !ArrayContainsPath(PreviewHoverCacheQueue, path)
        PreviewHoverCacheQueue.Push(path)
}

PreviewLooksLikeImage(path) {
    SplitPath(path, , , &extension)
    return InStr("|jpg|jpeg|jpe|png|gif|bmp|dib|tif|tiff|webp|heic|heif|avif|"
        . "ico|dng|cr2|cr3|nef|arw|rw2|orf|raf|", "|"
        . StrLower(extension) "|")
}

PreviewBeginCachePass() {
    global PanelVisible, PreviewEnabled, PreviewCacheEnabled
    global PreviewCacheActive
    if PanelVisible || !PreviewEnabled || !PreviewCacheEnabled
        return
    SetTimer(PreviewWriteScheduledCacheStatus, 0)
    ; The helper already runs at IDLE priority and serializes its work. Do not
    ; let a long scan/transfer keep an entire hidden session cache-free.
    PreviewCacheActive := true
    PreviewWriteCacheStatus("Started")
    PreviewSendNextCacheRequest()
}

PreviewHasActiveTransfer() {
    global TransferBatches
    for id, batch in TransferBatches {
        if !batch.Completed
            return true
    }
    return false
}

PreviewSendNextCacheRequest() {
    global PreviewCacheActive, PreviewCacheCompletedThisHiddenSession
    global PreviewCacheSucceededThisHiddenSession
    global PreviewHoverCacheQueue
    global PanelVisible, PreviewGeneration
    if !PreviewCacheActive || PanelVisible
        return
    if PreviewCacheSucceededThisHiddenSession >= 50
        || PreviewCacheCompletedThisHiddenSession >= 100 {
        PreviewCacheActive := false
        PreviewWriteCacheStatus("LimitReached")
        return
    }
    path := ""
    while PreviewHoverCacheQueue.Length && path = ""
        path := PreviewHoverCacheQueue.RemoveAt(1)
    if path = "" {
        PreviewCacheActive := false
        PreviewWriteCacheStatus("Completed")
        return
    }
    PreviewGeneration += 1
    PreviewWriteCacheStatus("Requesting", path)
    if !PreviewSendRequest(2, path)
        PreviewFinishCacheRequest(false)
}

PreviewFinishCacheRequest(success) {
    global PreviewSession, PreviewCacheCompletedThisHiddenSession
    global PreviewCacheSucceededThisHiddenSession
    global PreviewCacheFailedThisHiddenSession
    PreviewSession.CacheCommand := false
    PreviewSession.State := "Hidden"
    PreviewCacheCompletedThisHiddenSession += 1
    if success
        PreviewCacheSucceededThisHiddenSession += 1
    else
        PreviewCacheFailedThisHiddenSession += 1
    PreviewWriteCacheStatus(success ? "ItemSucceeded" : "ItemFailed",
        PreviewSession.Path)
    SetTimer(PreviewSendNextCacheRequest, -200)
}

PreviewWriteCacheStatus(stage, path := "") {
    global CacheDir, PreviewHoverCacheQueue
    global PreviewCacheCompletedThisHiddenSession
    global PreviewCacheSucceededThisHiddenSession
    global PreviewCacheFailedThisHiddenSession
    traceToken := MainHotkeyTraceBegin("preview-status-write")
    try {
    try {
        root := CacheDir "\preview-cache-v1"
        if !DirExist(root)
            DirCreate(root)
        statusPath := root "\cache-status.ini"
        IniWrite(A_Now, statusPath, "Cache", "Updated")
        IniWrite(stage, statusPath, "Cache", "Stage")
        IniWrite(PreviewHoverCacheQueue.Length, statusPath,
            "Cache", "HoverQueueRemaining")
        IniWrite(0, statusPath, "Cache", "VisibleQueueRemaining")
        IniWrite(PreviewCacheCompletedThisHiddenSession, statusPath,
            "Cache", "Attempted")
        IniWrite(PreviewCacheSucceededThisHiddenSession, statusPath,
            "Cache", "Succeeded")
        IniWrite(PreviewCacheFailedThisHiddenSession, statusPath,
            "Cache", "Failed")
        if path != ""
            IniWrite(path, statusPath, "Cache", "LastPath")
    }
    } finally MainHotkeyTraceEnd(traceToken)
}

PreviewCancelCacheHard(requestId) {
    global PreviewSession
    if PreviewSession.RequestId = requestId
        PreviewTerminateCacheHelper()
}

PreviewCloseHelperObjects(signalShutdown := true) {
    global PreviewMapHandle, PreviewMapView, PreviewRequestEvent
    global PreviewResponseEvent, PreviewShutdownEvent, PreviewHelperPid
    global PreviewJobHandle, PreviewMapAccessDepth
    global PreviewHelperClosePending, PreviewHelperCloseRunning
    if PreviewMapAccessDepth > 0 || PreviewHelperCloseRunning {
        PreviewHelperClosePending := Max(PreviewHelperClosePending,
            signalShutdown ? 2 : 1)
        return
    }
    PreviewHelperCloseRunning := true
    ; Publish the detached state before any Win32 cleanup. Re-entrant mouse
    ; messages can no longer begin an access to handles being destroyed.
    mapView := PreviewMapView
    requestEvent := PreviewRequestEvent
    responseEvent := PreviewResponseEvent
    shutdownEvent := PreviewShutdownEvent
    mapHandle := PreviewMapHandle
    jobHandle := PreviewJobHandle
    helperPid := PreviewHelperPid
    PreviewMapHandle := 0
    PreviewMapView := 0
    PreviewRequestEvent := 0
    PreviewResponseEvent := 0
    PreviewShutdownEvent := 0
    PreviewHelperPid := 0
    PreviewJobHandle := 0
    if signalShutdown && shutdownEvent
        DllCall("kernel32\SetEvent", "ptr", shutdownEvent)
    if signalShutdown && helperPid {
        process := DllCall("kernel32\OpenProcess",
            "uint", 0x00100000, "int", 0, "uint", helperPid, "ptr")
        if process {
            DllCall("kernel32\WaitForSingleObject",
                "ptr", process, "uint", 300, "uint")
            DllCall("kernel32\CloseHandle", "ptr", process)
        }
    }
    if mapView
        DllCall("kernel32\UnmapViewOfFile", "ptr", mapView)
    for handle in [requestEvent, responseEvent,
        shutdownEvent, mapHandle, jobHandle] {
        if handle
            DllCall("kernel32\CloseHandle", "ptr", handle)
    }
    PreviewHelperCloseRunning := false
    pending := PreviewHelperClosePending
    PreviewHelperClosePending := 0
    if pending
        SetTimer(PreviewCloseHelperObjects.Bind(pending = 2), -1)
}

PreviewBeginMapAccess() {
    global PreviewMapAccessDepth, PreviewMapView
    if PreviewMapAccessDepth > 0
        return 0
    previousCritical := A_IsCritical
    Critical("On")
    PreviewMapAccessDepth := 1
    return {View: PreviewMapView,
        PreviousCritical: previousCritical, Active: true}
}

PreviewEndMapAccess(access) {
    global PreviewMapAccessDepth, PreviewHelperClosePending
    if !IsObject(access) || !access.Active
        return
    access.Active := false
    PreviewMapAccessDepth := 0
    previousCritical := access.PreviousCritical
    Critical(previousCritical)
    if PreviewMapAccessDepth || !PreviewHelperClosePending
        return
    pending := PreviewHelperClosePending
    PreviewHelperClosePending := 0
    SetTimer(PreviewCloseHelperObjects.Bind(pending = 2), -1)
}

CleanupPreview() {
    global PreviewWindow
    SetTimer(PreviewPollResponse, 0)
    SetTimer(PreviewBeginCachePass, 0)
    SetTimer(PreviewSendNextCacheRequest, 0)
    PreviewHideWindowOnly()
    PreviewReleaseCanvas()
    if IsObject(PreviewWindow)
        try PreviewWindow.Destroy()
    PreviewWindow := 0
    PreviewCloseHelperObjects(true)
}

RunPreviewSelfTests() {
    global PreviewGeneration, PreviewListInstance, PreviewPanelSession
    RunPreviewPlacementSelfTests()
    RunPreviewSidePlacementSelfTests()
    RunPreviewSideWindowSelfTests()
    RunPreviewSizeConfigSelfTests()
    AssertSelfTest(PreviewCandidateDelay(false, "mouse") = 350,
        "预览首次悬浮默认 350ms")
    AssertSelfTest(PreviewCandidateDelay(true, "mouse") = 120,
        "预览切换默认 120ms")
    AssertSelfTest(PreviewCandidateDelay(false, "keyboard") = 250,
        "预览键盘默认 250ms")
    AssertSelfTest(PreviewColorRefFromText("#112233", -1) = 0x00332211,
        "预览背景 RGB 正确转换为 GDI COLORREF")
    AssertSelfTest(PreviewColorRefFromText("112233", -1) = -1,
        "预览背景颜色拒绝无 # 的格式")
    AssertSelfTest(PreviewLooksLikeImage("C:\Temp\photo.JPEG"),
        "图片候选扩展名大小写不敏感")
    AssertSelfTest(!PreviewLooksLikeImage("C:\Temp\document.pdf"),
        "非图片不进入原图缓存生成队列")
    AssertSelfTest(PreviewIsSupportedDocumentPath("C:\Temp\readme.MD"),
        "Markdown 文档候选扩展名大小写不敏感")
    AssertSelfTest(PreviewIsSupportedDocumentPath("C:\Temp\report.pdf"),
        "PDF 文档候选被集中扩展名表识别")
    AssertSelfTest(PreviewIsSupportedDocumentPath("C:\Temp\report.docx"),
        "DOCX 文档候选被集中扩展名表识别")
    AssertSelfTest(!PreviewIsSupportedDocumentPath("C:\Temp\sheet.xlsx"),
        "本版本不把 XLSX 交给自研悬浮预览")
    generation := PreviewGeneration
    listInstance := PreviewListInstance
    panelSession := PreviewPanelSession
    AssertSelfTest(PreviewGenerationMatches(
        generation, listInstance, panelSession),
        "预览三重会话身份匹配")
    AssertSelfTest(!PreviewGenerationMatches(
        generation + 1, listInstance, panelSession),
        "旧 Generation 失效")
    AssertSelfTest(!PreviewGenerationMatches(
        generation, listInstance + 1, panelSession),
        "旧列表实例失效")
    AssertSelfTest(!PreviewGenerationMatches(
        generation, listInstance, panelSession + 1),
        "旧面板显示会话失效")
    AssertSelfTest(PreviewPixelLayoutIsValid(320, 200, 1280),
        "紧密 32 位预览像素布局有效")
    AssertSelfTest(PreviewPixelLayoutIsValid(319, 200, 1280),
        "带来源行填充的预览像素布局有效")
    AssertSelfTest(!PreviewPixelLayoutIsValid(320, 200, 1279),
        "短于可见像素宽度的来源行被拒绝")
    AssertSelfTest(!PreviewPixelLayoutIsValid(65535, 65535, 262140),
        "超过共享映射容量的预览布局被拒绝")
}

; Public layout seam: client pixels in, non-overlapping preview rectangle out.
RunPreviewPlacementSelfTests() {
    for sample in [
        {X: 80, Y: 80, Right: true, Bottom: true},
        {X: 720, Y: 80, Right: false, Bottom: true},
        {X: 80, Y: 520, Right: true, Bottom: false},
        {X: 720, Y: 520, Right: false, Bottom: false}] {
        r := PreviewCalculatePlacement(800, 600, sample.X, sample.Y, 96, 50)
        AssertSelfTest(IsObject(r) && r.Width = 400 && r.Height = 300
            && (r.X > 100) = sample.Right && (r.Y > 100) = sample.Bottom,
            "50% 预览在四角使用对侧空间")
    }
    previous := 0
    for dpi in [96, 144, 192] {
        for percent in [20, 50, 100] {
            Loop 21 {
                x := (A_Index - 1) * 20
                Loop 21 {
                    y := (A_Index - 1) * 15
                    r := PreviewCalculatePlacement(400, 300, x, y, dpi, percent, previous)
                    gap := Round(48 * dpi / 96)
                    AssertSelfTest(IsObject(r) && r.X >= 0 && r.Y >= 0
                        && r.X + r.Width <= 400 && r.Y + r.Height <= 300
                        && r.Width <= Floor(400 * percent / 100)
                        && r.Height <= Floor(300 * percent / 100)
                        && (r.X + r.Width <= x - gap || r.X >= x + gap
                            || r.Y + r.Height <= y - gap || r.Y >= y + gap),
                        "预览边界、百分比上限及光标避让")
                    previous := r
                }
            }
        }
    }
    a := PreviewCalculatePlacement(800, 600, 399, 299, 96, 50)
    b := PreviewCalculatePlacement(800, 600, 401, 301, 96, 50, a)
    AssertSelfTest(a.X = b.X && a.Y = b.Y
        && a.Width = b.Width && a.Height = b.Height,
        "光标在中央微移不触发布局跳动")
    AssertSelfTest(!IsObject(PreviewCalculatePlacement(30, 30, 15, 15, 96, 50)),
        "无法避让时不显示预览")
    wide := PreviewFitPixels(1200, 600, 300, 300)
    tall := PreviewFitPixels(600, 1200, 300, 300)
    small := PreviewFitPixels(40, 20, 300, 300)
    AssertSelfTest(wide.Width = 300 && wide.Height = 150
        && tall.Width = 150 && tall.Height = 300
        && small.Width = 40 && small.Height = 20,
        "横图、竖图保持比例，小图不强制放大")

}

RunPreviewSizeConfigSelfTests() {
    global ConfigPath, CONFIG_VERSION
    savedPath := ConfigPath
    path := A_Temp "\PopDrop-preview-size-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint") "-" A_TickCount ".ini"
    try {
        ; A valid legacy PopDrop document without the new SizePercent key.
        ; OpenPopDropConfig requires General; Save also requires ConfigVersion.
        FileAppend("; <PopDrop:area 1>`r`n[General]`r`nConfigVersion="
            . CONFIG_VERSION "`r`nUnknown=keep`r`n"
            . "[Preview]`r`nSide=Right`r`nWidth=400`r`nUnrelated=keep`r`n"
            . "; <PopDrop:area 2>`r`n; <PopDrop:area 3>`r`n"
            . "; <PopDrop:area 4>`r`n; <PopDrop:area 5>`r`n"
            . "; <PopDrop:area 6>`r`n", path, "UTF-16")
        ConfigPath := path
        AssertSelfTest(IniRead(path, "Preview", "SizePercent", "missing") = "missing",
            "旧配置测试样本确实缺少百分比设置")
        AssertSelfTest(PreviewReadInteger("SizePercent", 50, 20, 100) = 50,
            "旧配置缺少百分比时默认50%")
        doc := OpenPopDropConfig(path)
        EnsurePreviewConfigDefaults(doc)
        doc.Save()
        AssertSelfTest(PreviewReadMode() = "Right", "旧配置明确的右侧偏好继续生效")
        AssertSelfTest(IniRead(path, "Preview", "SizePercent") = "50",
            "旧配置补齐百分比默认值")
        draft := LoadSettingsIntoDraft()
        draft.General.PreviewMode := PreviewReadMode()
        baseline := SettingsGeneralEntries(draft)
        draft.General.PreviewSizePercent := 75
        delta := SettingsChangedEntries(baseline, SettingsGeneralEntries(draft))
        AssertSelfTest(delta.Count = 1 && delta.Has("PreviewSizePercent"),
            "预览区大小单独保存，不触及其他标量")
        WriteSettingsGeneralChanges(delta, path)
        AssertSelfTest(PreviewReadInteger("SizePercent", 50, 20, 100) = 75
            && IniRead(path, "General", "ConfigVersion") = CONFIG_VERSION
            && IniRead(path, "General", "Unknown") = "keep"
            && IniRead(path, "Preview", "Unrelated") = "keep"
            && IniRead(path, "Preview", "Width") = "400"
            && IniRead(path, "Preview", "Side") = "Right",
            "百分比持久化，保留旧配置与未知值")
        ; Persist mode through the same scalar settings writer.
        baseline := SettingsGeneralEntries(draft)
        draft.General.PreviewMode := "Left"
        delta := SettingsChangedEntries(baseline, SettingsGeneralEntries(draft))
        AssertSelfTest(delta.Count = 1 && delta.Has("PreviewMode"),
            "预览模式独立保存")
        WriteSettingsGeneralChanges(delta, path)
        AssertSelfTest(PreviewReadMode() = "Left"
            && IniRead(path, "Preview", "SizePercent") = "75",
            "左侧模式持久化且保留窗口内百分比")
        baseline := SettingsGeneralEntries(draft)
        draft.General.PreviewMode := "Inside"
        WriteSettingsGeneralChanges(
            SettingsChangedEntries(baseline, SettingsGeneralEntries(draft)), path)
        AssertSelfTest(IniRead(path, "Preview", "Side") = "Inside"
            && PreviewReadMode() = "Inside", "窗口内模式持久化")
        IniDelete(path, "Preview", "Side")
        AssertSelfTest(PreviewReadMode() = "Inside", "缺少预览模式时默认窗口内")
        IniWrite("Auto", path, "Preview", "Side")
        AssertSelfTest(PreviewReadMode() = "Inside", "旧Auto配置默认窗口内")
        IniWrite("invalid", path, "Preview", "Side")
        AssertSelfTest(PreviewReadMode() = "Inside", "无效模式恢复窗口内")
        for invalid in ["19", "101", "abc"] {
            IniWrite(invalid, path, "Preview", "SizePercent")
            AssertSelfTest(PreviewReadInteger("SizePercent", 50, 20, 100) = 50,
                "无效百分比恢复默认值")
        }
    } finally {
        ConfigPath := savedPath
        try FileDelete(path)
    }
}

RunPreviewSidePlacementSelfTests() {
    work := {X: -1920, Y: -100, Width: 1920, Height: 1080}
    panelRect := {X: -1400, Y: 100, Width: 800, Height: 600}
    left := PreviewCalculateSidePlacement(panelRect, work, 96, "Left", 400)
    right := PreviewCalculateSidePlacement(panelRect, work, 96, "Right", 400)
    AssertSelfTest(IsObject(left) && left.X = -1804 && left.Y = 100
        && left.Width = 400 && left.Height = 600,
        "左侧模式按旧宽度与间隔显示在窗口外")
    AssertSelfTest(IsObject(right) && right.X = -596 && right.Y = 100
        && right.Width = 400 && right.Height = 600,
        "右侧模式按旧宽度与间隔显示在窗口外")
    panelRect.X := -1700
    left := PreviewCalculateSidePlacement(panelRect, work, 96, "Left", 400)
    AssertSelfTest(IsObject(left) && left.X = -1920 && left.Width = 216,
        "左侧空间不足时收窄至工作区边界")
    panelRect.X := -1800
    AssertSelfTest(!IsObject(PreviewCalculateSidePlacement(panelRect, work, 96, "Left", 400)),
        "固定侧空间不足180 DIP时隐藏，不跳到另一侧")
    panelRect := {X: -1400, Y: 700, Width: 800, Height: 600}
    right := PreviewCalculateSidePlacement(panelRect, work, 96, "Right", 400)
    AssertSelfTest(right.Y = 380 && right.Y + right.Height = 980,
        "侧边预览底部限制在工作区内")
    panelRect := {X: -2800, Y: 200, Width: 1600, Height: 1200}
    work := {X: -3840, Y: -200, Width: 3840, Height: 2160}
    left := PreviewCalculateSidePlacement(panelRect, work, 192, "Left", 400)
    AssertSelfTest(IsObject(left) && left.X = -3608 && left.Width = 800
        && left.Height = 1200, "200% DPI下侧边间距及宽度按DIP缩放")
    panelRect.X := -1600
    AssertSelfTest(!IsObject(PreviewCalculateSidePlacement(panelRect, work, 192, "Right", 400)),
        "右侧没有空间时隐藏")
}

; Exercise the real window-facing seam, not just rectangle arithmetic.
; A layout calculation must never replace the application's Gui object.
RunPreviewSideWindowSelfTests() {
    global Panel, PreviewMode, PreviewWidthDip, PreviewFrame
    savedPanel := Panel
    savedMode := PreviewMode
    savedWidth := PreviewWidthDip
    savedFrame := PreviewFrame
    testGui := Gui("+ToolWindow", "PopDrop 侧边预览窗口自测")
    try {
        testGui.Show("Hide x100 y100 w320 h240")
        Panel := testGui
        PreviewWidthDip := 400
        PreviewFrame := 0
        hwnd := testGui.Hwnd
        rect := Buffer(16, 0)
        AssertSelfTest(DllCall("user32\GetWindowRect", "ptr", hwnd, "ptr", rect.Ptr),
            "侧边预览自测成功创建真实窗口")
        bounds := PreviewPanelClientBounds()
        AssertSelfTest(IsObject(bounds), "侧边预览自测窗口客户区有效")
        dpi := bounds.Dpi
        x := NumGet(rect, 0, "int"), y := NumGet(rect, 4, "int")
        right := NumGet(rect, 8, "int"), bottom := NumGet(rect, 12, "int")
        ; Provide ample synthetic work area around the real window so the
        ; assertion is independent of monitor size, taskbar, and DPI.
        margin := Round(500 * dpi / 96)
        work := {X: x - margin, Y: y - margin,
            Width: right - x + 2 * margin, Height: bottom - y + 2 * margin}
        for mode in ["Left", "Right", "Left"] {
            PreviewMode := mode
            placement := PreviewCurrentSidePlacement(work, dpi)
            AssertSelfTest(IsObject(Panel) && ObjPtr(Panel) = ObjPtr(testGui)
                && Panel.Hwnd = hwnd, "侧边预览必须保留原始面板窗口：" mode)
            AssertSelfTest(IsObject(placement) && placement.Width = Round(400 * dpi / 96)
                && (mode = "Left" ? placement.X + placement.Width < x
                    : placement.X > right), "真实窗口侧边布局有效：" mode)
            AssertSelfTest(IsObject(PreviewPanelClientBounds()),
                "侧边布局后仍可读取面板客户区：" mode)
        }
        ; Even the early return for lack of room must preserve the window.
        noRoom := {X: x, Y: y, Width: right - x, Height: bottom - y}
        for mode in ["Left", "Right"] {
            PreviewMode := mode
            AssertSelfTest(!IsObject(PreviewCurrentSidePlacement(noRoom, dpi)),
                "所选侧没有空间时隐藏预览：" mode)
            AssertSelfTest(IsObject(Panel) && ObjPtr(Panel) = ObjPtr(testGui)
                && Panel.Hwnd = hwnd, "侧边空间不足时保留面板窗口：" mode)
        }
        PreviewMode := "Inside"
        AssertSelfTest(IsObject(PreviewPanelClientBounds()),
            "左右侧切回窗口内时面板窗口仍有效")
    } finally {
        Panel := savedPanel
        PreviewMode := savedMode
        PreviewWidthDip := savedWidth
        PreviewFrame := savedFrame
        testGui.Destroy()
    }
}
