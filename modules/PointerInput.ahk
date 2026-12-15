; Pointer gestures, selection semantics, drag detection and pinned reordering.

FileViewLeftButtonDown(wParam, lParam, msg, hwnd) {
    global FileView, RecentView, ItemPaths, RecentItemPaths, ItemOpenContexts
    global DragPaths, DragItemContexts, SelectedFilePaths
    global DragSourceHwnd, DragStartX, DragStartY, DragStarted
    global PinnedReorderActive, PinnedReorderPath
    global TextSourceReorderActive, TextSourceReorderPath
    global TextSourceReorderSourceId
    global ManualSourceReorderActive, ManualSourceReorderPath
    global ManualSourceReorderSourceId
    global FilePointerGesture, FilePointerGestureSerial, FilePointerPreviousClick
    global FolderGroupHeaderGesture, ActiveWorkspaceId
    global OPEN_MODE_SINGLE

    isMainView := IsObject(FileView) && hwnd = FileView.Hwnd
    if isMainView {
        list := FileView
        pathMap := ItemPaths
    } else if IsObject(RecentView) && hwnd = RecentView.Hwnd {
        list := RecentView
        pathMap := RecentItemPaths
    } else
        return
    ; 先取 Windows 消息时间，后续命中测试/预览不改变本次输入身份。
    inputTick := MainHotkeyEventTick()
    if IsObject(FileOpenTraceState())
        FileOpenTraceMark("pointer-input", "message=" msg,
            {Hwnd: hwnd, InputTick: inputTick})
    previousClick := FilePointerPreviousClick
    FilePointerPreviousClick := 0
    if IsObject(FilePointerGesture) && FilePointerGesture.Active
        previousClick := 0
    CancelInternalReorder()
    x := SignedMouseCoordinate(lParam & 0xFFFF)
    y := SignedMouseCoordinate((lParam >> 16) & 0xFFFF)
    ; ListView has no LVN_GROUPHEADERCLICK notification. Resolve the native
    ; group-header hit before item hit-testing and consume the whole gesture,
    ; otherwise icon view can treat the same point as an item/selection area.
    CancelFolderGroupHeaderGesture()
    if isMainView {
        markerPath := HitTestPinnedBreakMarker(hwnd, x, y)
        if markerPath != "" {
            CancelFilePointerGesture()
            FolderGroupHeaderGesture := {Hwnd: hwnd, PinnedBreakPath: markerPath,
                WorkspaceId: ActiveWorkspaceId, PathMap: ItemPaths}
            PreviewSuppress("pinned-break", false)
            DllCall("user32\SetCapture", "ptr", hwnd, "ptr")
            return 0
        }
        descriptor := FindSourceGroupHeaderAtPoint(hwnd, x, y)
        if IsObject(descriptor) && HasProp(descriptor, "GroupId")
            && descriptor.GroupId {
            ; The right-aligned native task link must be left to the ListView
            ; so it can emit LVN_LINKCLICK. Everywhere else the established
            ; whole-header collapse gesture is unchanged.
            if IsSaveDialogGroupTaskPoint(
                hwnd, descriptor.GroupId, x, y)
                return
            CancelFilePointerGesture()
            FolderGroupHeaderGesture := {
                Hwnd: hwnd,
                GroupId: descriptor.GroupId
            }
            PreviewSuppress("group-header", false)
            DllCall("user32\SetCapture", "ptr", hwnd, "ptr")
            return 0
        }
    }
    row := HitTestListRow(hwnd, x, y)
    ; The mouse message carries the Ctrl/Shift state captured by Windows when
    ; this exact press was queued. Preserve it for WM_LBUTTONDBLCLK so a quick
    ; key release before the later ListView notification cannot turn a prepend
    ; gesture into an ordinary quick send.
    modifiers := GetPointerModifierMaskForMouseMessage(wParam)
    target := CaptureFilePointerTarget(list, row)
    if !IsObject(target) || target.Hwnd != hwnd
        || ObjPtr(target.PathMap) != ObjPtr(pathMap) {
        FileOpenTraceMark("reject", "reason=press-view-changed", {Hwnd: hwnd, Row: row})
        return
    }
    path := target.Path
    selectedSnapshot := []
    mainDragSnapshot := 0
    if isMainView {
        ; ItemSelect updates SelectedFilePaths through a zero-delay timer.
        ; When a Ctrl/Shift/marquee selection is followed immediately by a
        ; drag, that cache can still describe the previous selection. Freeze
        ; the native ListView state now, before default WM_LBUTTONDOWN handling
        ; has a chance to collapse a multi-selection onto the clicked row.
        mainDragSnapshot := CaptureMainPointerDragSnapshot(hwnd, row)
        selectedSnapshot := mainDragSnapshot.Selection
        SelectedFilePaths := selectedSnapshot.Clone()
    } else if row && path != "" && IsListRowSelected(hwnd, row)
        selectedSnapshot.Push(path)

    serial := ++FilePointerGestureSerial
    FilePointerGesture := NewFilePointerGesture(target, serial, x, y,
        msg = 0x0203, modifiers, selectedSnapshot, inputTick, previousClick)
    FileOpenTraceMark("pointer-down", "message=" msg, FilePointerGesture)
    if !row
        PreviewSuppress("marquee", false)

    DragPaths := []
    DragItemContexts := []
    if row && pathMap.Has(row) {
        if isMainView && IsObject(mainDragSnapshot) {
            ; Paths and row contexts come from the same atomic native-selection
            ; snapshot, so an interrupt cannot leave a multi-file path set with
            ; only one row context (or vice versa).
            DragPaths := mainDragSnapshot.Paths
            DragItemContexts := mainDragSnapshot.Contexts
        } else {
            DragPaths.Push(pathMap[row])
            DragItemContexts := BuildDragItemContexts(hwnd, row, DragPaths)
        }
    }
    DragSourceHwnd := hwnd
    DragStartX := x
    DragStartY := y
    DragStarted := false
    PinnedReorderActive := false
    PinnedReorderPath := ""
    TextSourceReorderActive := false
    TextSourceReorderPath := ""
    TextSourceReorderSourceId := ""
    ManualSourceReorderActive := false
    ManualSourceReorderPath := ""
    ManualSourceReorderSourceId := ""
    pressedContext := row && ItemOpenContexts.Has(row)
        ? ItemOpenContexts[row] : 0
    ; 只根据按下行的显示上下文识别排序手势。相同路径也可能同时出现在
    ; Files 来源中，不能仅凭它存在于 PinnedPaths 就把来源项目当成固定项。
    if isMainView && DragPaths.Length = 1 && row
        && IsObject(pressedContext)
        && pressedContext.Area = "Pinned"
        && PathsEqual(DragPaths[1], path)
        PinnedReorderPath := DragPaths[1]
    if isMainView && DragPaths.Length = 1 && row
        && IsObject(pressedContext)
        && pressedContext.Area = "Source"
        && HasProp(pressedContext, "SourceId")
        && HasProp(pressedContext, "FolderPinned")
        && pressedContext.FolderPinned
        && PathsEqual(DragPaths[1], path) {
        TextSourceReorderPath := path
        TextSourceReorderSourceId := pressedContext.SourceId
    }
    if isMainView && DragPaths.Length = 1 && row
        && IsObject(pressedContext)
        && HasProp(pressedContext, "SourceId")
        && IsManualSourceReorderRow(row, pressedContext.SourceId)
        && PathsEqual(DragPaths[1], path) {
        ManualSourceReorderPath := path
        ManualSourceReorderSourceId := pressedContext.SourceId
    }

    ; 原生 ListView 会在按下已选项时先收敛多选。消息返回后恢复快照，
    ; 因而超过阈值的拖拽仍能显示并发送整组选择；未拖拽的释放再收敛。
    if isMainView && modifiers = 0 && path != ""
        && selectedSnapshot.Length > 1
        && ArrayContainsPath(selectedSnapshot, path)
        && !IsListItemFolder(FileView, row, path)
        && GetEffectiveOpenMode(GetListItemOpenContext(FileView, row))
            = OPEN_MODE_SINGLE {
        SetTimer(RestorePointerSelection.Bind(serial), -1)
    }
}

FileViewMouseMove(wParam, lParam, msg, hwnd) {
    global DragPaths, DragItemContexts, DragSourceHwnd
    global DragStartX, DragStartY, DragStarted, StatusText, StatusKind
    global PinnedReorderActive, PinnedReorderPath
    global TextSourceReorderActive, TextSourceReorderPath
    global TextSourceReorderSourceId
    global ManualSourceReorderActive, ManualSourceReorderPath
    global ManualSourceReorderSourceId
    global FilePointerGesture

    PreviewHandleMouseMove(hwnd, lParam)
    if IsObject(FilePointerGesture) && FilePointerGesture.Active
        && hwnd = FilePointerGesture.Hwnd
        && GetKeyState("LButton", "P") {
        pointerX := SignedMouseCoordinate(lParam & 0xFFFF)
        pointerY := SignedMouseCoordinate((lParam >> 16) & 0xFFFF)
        thresholdX := DllCall("user32\GetSystemMetrics",
            "int", 68, "int") ; SM_CXDRAG（已按当前 DPI 虚拟化）
        thresholdY := DllCall("user32\GetSystemMetrics",
            "int", 69, "int") ; SM_CYDRAG
        if Abs(pointerX - FilePointerGesture.X) >= thresholdX
            || Abs(pointerY - FilePointerGesture.Y) >= thresholdY
            FilePointerGesture.Dragging := true
    }

    if !DragPaths.Length || DragStarted || hwnd != DragSourceHwnd || !GetKeyState("LButton", "P")
        return
    x := SignedMouseCoordinate(lParam & 0xFFFF)
    y := SignedMouseCoordinate((lParam >> 16) & 0xFFFF)
    thresholdX := DllCall("user32\GetSystemMetrics", "int", 68, "int") ; SM_CXDRAG
    thresholdY := DllCall("user32\GetSystemMetrics", "int", 69, "int") ; SM_CYDRAG
    if !InternalReorderActive()
        && Abs(x - DragStartX) < thresholdX && Abs(y - DragStartY) < thresholdY
        return

    ; 在整个固定项原生分组矩形内保持排序态。只要求命中某个图块会让
    ; 图块间留白、列表行的非标签区域或快速移动意外切进 OLE，排序因而
    ; 几乎无法触发。进入 Files/Launcher 分组或离开面板时才转为 OLE。
    screenPoint := ClientToScreenPoint(hwnd, x, y)
    reorderDropTarget := PinnedReorderPath != ""
        ? ResolveDropTarget(screenPoint.X, screenPoint.Y) : 0
    if TextSourceReorderPath != ""
        reorderDropTarget := ResolveDropTarget(screenPoint.X, screenPoint.Y)
    if ManualSourceReorderPath != ""
        reorderDropTarget := ResolveDropTarget(screenPoint.X, screenPoint.Y)
    if ManualSourceReorderPath != ""
        && IsObject(reorderDropTarget)
        && HasProp(reorderDropTarget, "SourceId")
        && StrLower(reorderDropTarget.SourceId)
            = StrLower(ManualSourceReorderSourceId) {
        if !ManualSourceReorderActive {
            ManualSourceReorderActive := true
            PreviewSuppress("manual-source-reorder", false)
            DllCall("user32\SetCapture", "ptr", hwnd, "ptr")
            SetTimer(PollInternalReorderFeedback, 30)
            StatusKind := "user"
            StatusText.Text := "在当前来源内拖到另一个项目可调整顺序。"
        }
        UpdateInternalReorderFeedback(hwnd, x, y, reorderDropTarget)
        return
    }
    if ManualSourceReorderActive {
        ManualSourceReorderActive := false
        ReleaseInternalReorderCapture(hwnd)
    }
    ManualSourceReorderPath := ""
    ManualSourceReorderSourceId := ""
    if TextSourceReorderPath != ""
        && IsObject(reorderDropTarget)
        && reorderDropTarget.Type = "TextSource"
        && StrLower(reorderDropTarget.SourceId)
            = StrLower(TextSourceReorderSourceId) {
        if !TextSourceReorderActive {
            TextSourceReorderActive := true
            PreviewSuppress("text-source-reorder", false)
            DllCall("user32\SetCapture", "ptr", hwnd, "ptr")
            SetTimer(PollInternalReorderFeedback, 30)
            StatusKind := "user"
            StatusText.Text := "在当前文件夹的置顶文本块内可调整顺序。"
        }
        UpdateInternalReorderFeedback(hwnd, x, y, reorderDropTarget)
        return
    }
    if TextSourceReorderActive {
        TextSourceReorderActive := false
        ReleaseInternalReorderCapture(hwnd)
    }
    TextSourceReorderPath := ""
    TextSourceReorderSourceId := ""
    if PinnedReorderPath != ""
        && ShouldContinuePinnedReorder(reorderDropTarget) {
        if !PinnedReorderActive {
            PinnedReorderActive := true
            PreviewSuppress("pinned-reorder", false)
            DllCall("user32\SetCapture", "ptr", hwnd, "ptr")
            SetTimer(PollInternalReorderFeedback, 30)
            StatusKind := "user"
            StatusText.Text := IsTextWorkspace()
                ? "在固定项内可调整顺序；独立文本块拖到来源会移动，文件链接会复制。"
                : "在固定项内拖到另一个项目可调整顺序；拖到来源可复制。"
        }
        UpdateInternalReorderFeedback(hwnd, x, y, reorderDropTarget)
        return
    }
    if PinnedReorderActive {
        PinnedReorderActive := false
        ReleaseInternalReorderCapture(hwnd)
    }
    PinnedReorderPath := ""

    DragStarted := true
    PreviewSuppress("drag", false)
    paths := DragPaths
    itemContexts := DragItemContexts
    DragPaths := []
    DragItemContexts := []
    existingPaths := []
    for path in paths {
        if FileExist(path) && !ArrayContainsPath(existingPaths, path)
            existingPaths.Push(path)
    }
    if existingPaths.Length {
        StatusKind := "user"
        StatusText.Text := "本次拖拽包含 " existingPaths.Length " 个项目。"
        DllCall("user32\UpdateWindow", "ptr", StatusText.Hwnd)
        if IsTextWorkspace() && AllTextBlockPaths(existingPaths)
            && !GetKeyState("Alt", "P") {
            try {
                text := JoinTextBlocks(existingPaths)
                BeginTextDrag(text, DragSourceHwnd, existingPaths,
                    NormalizeInternalDragItems(existingPaths, itemContexts))
                for path in existingPaths
                    RecordTextBlockUse(path)
            } catch as err
                ShowPanelMsgBox(err.Message, "无法拖出文本块", "Iconx")
        } else
            BeginShellDrag(existingPaths, DragSourceHwnd,
                NormalizeInternalDragItems(existingPaths, itemContexts))
        PreviewRecoverAfterInteraction()
    }
    ; OLE 拖拽返回时原始按键释放通常已被拖放循环消费。
    CancelFilePointerGesture()
}

FileViewLeftButtonUp(wParam, lParam, msg, hwnd) {
    global FileView, ItemPaths, PinnedReorderActive, PinnedReorderPath
    global StatusText
    global TextSourceReorderActive, TextSourceReorderPath
    global TextSourceReorderSourceId
    global ManualSourceReorderActive, ManualSourceReorderPath
    global ManualSourceReorderSourceId
    global DragPaths, DragItemContexts, DragStarted, StatusKind, ViewMode

    if CompleteFolderGroupHeaderClick(hwnd, lParam)
        return 0

    if !PinnedReorderActive && !TextSourceReorderActive
        && !ManualSourceReorderActive {
        ProcessFilePointerUp(hwnd, lParam)
        DragPaths := []
        DragItemContexts := []
        DragStarted := false
        PinnedReorderPath := ""
        TextSourceReorderPath := ""
        TextSourceReorderSourceId := ""
        ManualSourceReorderPath := ""
        ManualSourceReorderSourceId := ""
        PreviewRecoverAfterInteraction()
        return
    }

    ; Resolve against the current native geometry and item identity before
    ; ending capture. The same resolver drives the insertion feedback.
    kind := TextSourceReorderActive ? "text"
        : ManualSourceReorderActive ? "manual" : "pinned"
    sourcePath := TextSourceReorderActive ? TextSourceReorderPath
        : ManualSourceReorderActive ? ManualSourceReorderPath : PinnedReorderPath
    sourceId := TextSourceReorderActive ? TextSourceReorderSourceId
        : ManualSourceReorderActive ? ManualSourceReorderSourceId : ""
    traceToken := MainHotkeyTraceBegin("internal-reorder-release")
    MainHotkeyTraceMark("internal-reorder-release-input",
        "input_tick=" MainHotkeyEventTick())
    previousCritical := A_IsCritical
    Critical("On")
    try {
        x := SignedMouseCoordinate(lParam & 0xFFFF)
        y := SignedMouseCoordinate((lParam >> 16) & 0xFFFF)
        target := ResolveInternalReorderPlacement(hwnd, x, y)
        CancelFilePointerGesture()
        PreviewRecoverAfterInteraction()
        StatusKind := "default"
        if !IsObject(target) {
            MainHotkeyTraceMark("internal-reorder-release-noop")
            SetBackgroundStatus("顺序未更改", 1500)
            return 0
        }

        ; Revalidate the current order in the commit functions. A no-op
        ; never queues a save. The worker confirms durable persistence later.
        EnsureReorderConfigCurrent()
        adjusted := kind = "manual"
            ? ReorderManualSourcePath(sourceId, sourcePath,
                target.Path, target.After)
            : kind = "text"
            ? ReorderTextSourcePinnedPath(sourceId, sourcePath,
                target.Path, target.After)
            : ReorderPinnedPath(sourcePath, target.Path, target.After)
        if adjusted {
            MainHotkeyTraceMark("internal-reorder-release-adjusted")
            RefreshInternalReorderSaveStatus()
        } else {
            MainHotkeyTraceMark("internal-reorder-release-noop")
            SetBackgroundStatus("顺序未更改", 1500)
        }
    } catch as err {
        MainHotkeyTraceMark("internal-reorder-release-failed")
        if InternalReorderActive()
            CancelFilePointerGesture()
        StatusKind := "default"
        SetBackgroundStatus("排序未完成，请检查当前顺序")
        ShowPanelMsgBox("排序未完成：`n" err.Message,
            "排序失败", "Iconx")
    } finally {
        Critical(previousCritical)
        MainHotkeyTraceEnd(traceToken)
    }
    return 0
}

CompleteFolderGroupHeaderClick(hwnd, lParam) {
    global FolderGroupHeaderGesture, ActiveWorkspaceId, ItemPaths
    if !IsObject(FolderGroupHeaderGesture)
        return false

    gesture := FolderGroupHeaderGesture
    FolderGroupHeaderGesture := 0
    if DllCall("user32\GetCapture", "ptr") = gesture.Hwnd
        DllCall("user32\ReleaseCapture")
    ; End the temporary hover suppression before toggling. A collapse may then
    ; intentionally hide the preview without this cleanup reopening it.
    PreviewRecoverAfterInteraction()

    if hwnd = gesture.Hwnd {
        x := SignedMouseCoordinate(lParam & 0xFFFF)
        y := SignedMouseCoordinate((lParam >> 16) & 0xFFFF)
        if HasProp(gesture, "PinnedBreakPath") {
            if StrLower(gesture.WorkspaceId) = StrLower(ActiveWorkspaceId)
                && ObjPtr(gesture.PathMap) = ObjPtr(ItemPaths)
                && PathsEqual(gesture.PinnedBreakPath, HitTestPinnedBreakMarker(hwnd, x, y))
                EditPinnedBreak(gesture.WorkspaceId, gesture.PinnedBreakPath, false)
        } else {
            descriptor := FindSourceGroupHeaderAtPoint(hwnd, x, y)
            if IsObject(descriptor) && HasProp(descriptor, "GroupId")
                && descriptor.GroupId = gesture.GroupId
                ToggleFolderGroupCollapsed(gesture.GroupId)
        }
    }
    return true
}

; 事件到达时冻结业务身份，禁止延迟回调用当前列表的行号重新解释旧事件。
CaptureFilePointerTarget(list, row) {
    global FileView, RecentView, ItemPaths, RecentItemPaths, ActiveWorkspaceId
    global PanelRenderInProgress
    if PanelRenderInProgress || !IsObject(list)
        return 0
    if IsObject(FileView) && list.Hwnd = FileView.Hwnd
        pathMap := ItemPaths
    else if IsObject(RecentView) && list.Hwnd = RecentView.Hwnd
        pathMap := RecentItemPaths
    else
        return 0
    path := row && pathMap.Has(row) ? pathMap[row] : ""
    return {Hwnd: list.Hwnd, Row: row, Path: path, PathMap: pathMap,
        WorkspaceId: ActiveWorkspaceId, TextWorkspace: IsTextWorkspace(),
        Key: path != "" ? GetDisplayedItemActivationKey(list.Hwnd, row, path) : ""}
}

NewFilePointerGesture(target, serial, x, y, doubleClick, modifiers, selection,
    inputTick, previousClick) {
    target.Serial := serial
    target.Active := true
    target.X := x
    target.Y := y
    target.DownTick := A_TickCount
    target.InputTick := inputTick
    target.DoubleClick := doubleClick
    target.PreviousClick := doubleClick ? previousClick : 0
    target.Selection := selection
    target.Modifiers := modifiers
    target.OpenRegion := target.Row && target.Path != ""
    target.ChildControl := false
    target.Dragging := false
    target.Marquee := !target.Row
    target.Cancelled := false
    return target
}

SameFilePointerTarget(left, right) {
    return IsObject(left) && IsObject(right)
        && left.Hwnd = right.Hwnd && left.Row = right.Row
        && left.WorkspaceId = right.WorkspaceId
        && ObjPtr(left.PathMap) = ObjPtr(right.PathMap)
        && left.Key != "" && left.Key = right.Key
        && PathsEqual(left.Path, right.Path)
}

IsMatchingFileDoubleClick(gesture) {
    previous := gesture.PreviousClick
    if !SameFilePointerTarget(previous, gesture)
        return false
    elapsed := gesture.InputTick - previous.InputTick
    return elapsed >= 0
        && elapsed <= DllCall("user32\GetDoubleClickTime", "uint")
}

ProcessFilePointerUp(hwnd, lParam) {
    global FilePointerGesture, FileView, RecentView
    upTick := MainHotkeyEventTick()
    if IsTrackedFileViewHwnd(hwnd) && IsObject(FileOpenTraceState())
        FileOpenTraceMark("pointer-up-input", "", {Hwnd: hwnd, InputTick: upTick})
    if !IsObject(FilePointerGesture) || !FilePointerGesture.Active {
        if IsTrackedFileViewHwnd(hwnd)
            FileOpenTraceMark("pointer-up-unmatched", "", {Hwnd: hwnd})
        return
    }
    gesture := FilePointerGesture
    if hwnd != gesture.Hwnd || upTick < gesture.InputTick
        return
    if IsObject(FileView) && hwnd = FileView.Hwnd
        list := FileView
    else if IsObject(RecentView) && hwnd = RecentView.Hwnd
        list := RecentView
    else
        return

    x := SignedMouseCoordinate(lParam & 0xFFFF)
    y := SignedMouseCoordinate((lParam >> 16) & 0xFFFF)
    MarkFilePointerReleaseMovement(gesture, x, y)
    row := HitTestListRow(hwnd, x, y)
    ProcessFilePointerRelease(list, row, , 0, gesture.Serial)
}

MarkFilePointerReleaseMovement(gesture, x, y) {
    ; 即使繁忙时缺少 WM_MOUSEMOVE，也不得把跨越拖拽阈值的释放作为打开。
    thresholdX := DllCall("user32\GetSystemMetrics", "int", 68, "int")
    thresholdY := DllCall("user32\GetSystemMetrics", "int", 69, "int")
    if Abs(x - gesture.X) >= thresholdX || Abs(y - gesture.Y) >= thresholdY
        gesture.Dragging := true
}

FileViewClick(list, row, *) {
    FileOpenTraceNotification("click-event", list.Hwnd, row)
    TryFilePointerNotificationRelease(list, row)
}

FileViewDoubleClickObserved(list, row, *) {
    ; OnEvent 可能延迟、重复或失去所属热视图。它不是第二条启动路径；
    ; 只允许在当前已捕获的双击确实完成释放时作为同一手势的补充入口。
    global FilePointerGesture
    FileOpenTraceNotification("double-click-event", list.Hwnd, row)
    if IsObject(FilePointerGesture) && FilePointerGesture.DoubleClick
        TryFilePointerNotificationRelease(list, row)
}

TryFilePointerNotificationRelease(list, row) {
    global FilePointerGesture
    if !IsObject(FilePointerGesture) || !FilePointerGesture.Active
        || FilePointerGesture.Hwnd != list.Hwnd || FilePointerGesture.Row != row
        || !row || GetKeyState("LButton", "P")
        return
    gesture := FilePointerGesture
    ; NM_CLICK 可补足原生控件吞掉的 WM_LBUTTONUP，但不能凭旧通知的
    ; 行号结束另一手势。至少要核对当前指针、行映射与冻结的目标。
    point := Buffer(8, 0)
    if !DllCall("user32\GetCursorPos", "ptr", point.Ptr)
        return
    sx := NumGet(point, 0, "int"), sy := NumGet(point, 4, "int")
    if !ScreenPointInWindow(list.Hwnd, sx, sy)
        return
    client := ScreenToClientPoint(list.Hwnd, sx, sy)
    if HitTestListRow(list.Hwnd, client.X, client.Y) != row
        return
    if !SameFilePointerTarget(gesture, CaptureFilePointerTarget(list, row))
        return
    MarkFilePointerReleaseMovement(gesture, client.X, client.Y)
    ProcessFilePointerRelease(list, row, , 0, gesture.Serial)
}

ProcessFilePointerRelease(list, row, releaseModifiers := unset, launcher := 0,
    expectedSerial := 0) {
    global FilePointerGesture, FilePointerPreviousClick, FilePointerGestureSerial
    global FileView, OPEN_MODE_SINGLE
    previousCritical := A_IsCritical
    Critical("On")
    try {
        if !IsObject(FilePointerGesture) || !FilePointerGesture.Active
            || FilePointerGesture.Hwnd != list.Hwnd
            || (expectedSerial && FilePointerGesture.Serial != expectedSerial)
            return false
        gesture := FilePointerGesture
        ; 消费后才执行动作。焦点变化、对话框及重复通知均不能重入。
        FilePointerGesture := 0
        FilePointerPreviousClick := 0
    } finally Critical(previousCritical)
    if !IsSet(releaseModifiers)
        releaseModifiers := GetPointerModifierMask()
    FileOpenTraceMark("pointer-release",
        "release_row=" row ";release_modifiers=" releaseModifiers, gesture)
    if gesture.Cancelled || gesture.Dragging || gesture.Marquee
        || gesture.ChildControl || !gesture.OpenRegion {
        FileOpenTraceMark("reject", "reason=gesture", gesture)
        return false
    }
    if !SameFilePointerTarget(gesture, CaptureFilePointerTarget(list, row)) {
        FileOpenTraceMark("reject", "reason=target-changed", gesture)
        return false
    }

    ; 模式解析仍使用现有来源/全局规则，Recent 不继承其他来源。
    path := gesture.Path
    isMain := IsObject(FileView) && list.Hwnd = FileView.Hwnd
    isText := isMain && IsTextWorkspace() && IsTextBlockPath(path)
    isFolder := IsListItemFolder(list, row, path)
    mode := GetEffectiveOpenMode(GetListItemOpenContext(list, row))
    FileOpenTraceMark("resolved", "mode=" mode ";folder=" isFolder
        . ";text=" isText ";area=" GetListItemOpenContext(list, row).Area, gesture)

    if FilePointerGestureSerial != gesture.Serial
        || !SameFilePointerTarget(gesture, CaptureFilePointerTarget(list, row)) {
        FileOpenTraceMark("reject", "reason=activation-superseded", gesture)
        return false
    }
    plain := gesture.Modifiers = 0 && releaseModifiers = 0
    textPrepend := isText && gesture.Modifiers = 1 && (releaseModifiers & 0x0E) = 0
    if !plain && !textPrepend {
        FileOpenTraceMark("reject", "reason=modifiers", gesture)
        return false
    }

    if !gesture.DoubleClick {
        ; 只记录已完成且目标仍有效的第一击。不能与拖拽、旧行或长时间
        ; 以前的输入组合；单击模式仍使用原来的无修饰键释放语义。
        FilePointerPreviousClick := gesture
        if !plain || isFolder || mode != OPEN_MODE_SINGLE {
            FileOpenTraceMark("waiting-double", "", gesture)
            return false
        }
        CollapseListSelectionToRow(list, row)
        ; 保留原来的有界时间窗去重，并限定在本工作区/视图映射内。
        activationKey := gesture.WorkspaceId "|" gesture.Hwnd
            . "|" ObjPtr(gesture.PathMap) "|" gesture.Key
        if ShouldSuppressRepeatedPointerActivation(activationKey) {
            FileOpenTraceMark("reject", "reason=single-repeat", gesture)
            return false
        }
        return SubmitDefaultFileOpen(path, gesture, "single-click", launcher)
    }

    if !IsMatchingFileDoubleClick(gesture) {
        FileOpenTraceMark("reject", "reason=unmatched-first-click", gesture)
        return false
    }
    if !isText && gesture.PreviousClick.Modifiers != 0 {
        FileOpenTraceMark("reject", "reason=first-click-modifiers", gesture)
        return false
    }
    ; Text 的双击分支与普通文件启动隔离，Ctrl 单独保留前置发送。
    if isText
        return DispatchFilePointerDoubleClick(list, row, gesture,
            textPrepend ? "text-prepend" : "text-send", launcher)
    if isMain && isFolder
        return DispatchFilePointerDoubleClick(list, row, gesture, "folder", launcher)
    if mode = OPEN_MODE_SINGLE {
        FileOpenTraceMark("reject", "reason=single-click-mode", gesture)
        return false
    }
    if gesture.Selection.Length > 1 {
        FileOpenTraceMark("reject", "reason=multiple-selection", gesture)
        return false
    }
    return DispatchFilePointerDoubleClick(list, row, gesture, "default", launcher)
}

RestorePointerSelection(serial) {
    global FilePointerGesture, FileView, ItemPaths
    if !IsObject(FilePointerGesture) || !FilePointerGesture.Active
        || FilePointerGesture.Serial != serial
        || FilePointerGesture.Hwnd != FileView.Hwnd
        || FilePointerGesture.Modifiers != 0
        || !GetKeyState("LButton", "P")
        return
    snapshot := FilePointerGesture.Selection
    if snapshot.Length <= 1
        return
    FileView.Modify(0, "-Select")
    for row, path in ItemPaths {
        if ArrayContainsPath(snapshot, path)
            FileView.Modify(row, "Select")
    }
    if FilePointerGesture.Row
        FileView.Modify(FilePointerGesture.Row, "Focus Vis")
}

CollapseListSelectionToRow(list, row, updateImmediately := false) {
    list.Modify(0, "-Select -Focus")
    list.Modify(row, "Select Focus Vis")
    if updateImmediately
        UpdateSelectionStatus()
    else
        SetTimer(UpdateSelectionStatus, -1)
}

GetPointerModifierMask() {
    mask := 0
    if GetKeyState("Ctrl", "P")
        mask |= 0x01
    if GetKeyState("Shift", "P")
        mask |= 0x02
    if GetKeyState("Alt", "P")
        mask |= 0x04
    if GetKeyState("LWin", "P") || GetKeyState("RWin", "P")
        mask |= 0x08
    return mask
}

GetPointerModifierMaskForMouseMessage(wParam) {
    mask := GetPointerModifierMask()
    if wParam & 0x0008 ; MK_CONTROL
        mask |= 0x01
    if wParam & 0x0004 ; MK_SHIFT
        mask |= 0x02
    return mask
}

GetDisplayedItemActivationKey(hwnd, row, path) {
    global FileView, RecentView, ItemOpenContexts
    normalizedKey := PathKey(path)
    if normalizedKey = ""
        return ""
    if IsObject(FileView) && hwnd = FileView.Hwnd {
        if ItemOpenContexts.Has(row) {
            context := ItemOpenContexts[row]
            if context.Area = "Source"
                return "source|" StrLower(context.SourceId)
                    . "|" normalizedKey
            if context.Area = "Pinned"
                return "pinned|" normalizedKey
        }
        return "main|" normalizedKey
    }
    if IsObject(RecentView) && hwnd = RecentView.Hwnd
        return "recent|" normalizedKey
    return ""
}

ShouldSuppressRepeatedPointerActivation(key) {
    global LastPointerActivationKey, LastPointerActivationTick
    now := A_TickCount
    doubleClickTime := DllCall("user32\GetDoubleClickTime", "uint")
    elapsed := LastPointerActivationTick = 0
        ? doubleClickTime + 1
        : ElapsedTickMilliseconds(LastPointerActivationTick, now)
    if key = LastPointerActivationKey && elapsed <= doubleClickTime
        return true
    LastPointerActivationKey := key
    LastPointerActivationTick := now
    return false
}

ElapsedTickMilliseconds(earlier, later) {
    if later >= earlier
        return later - earlier
    return (0xFFFFFFFF - earlier) + later + 1
}

CancelFilePointerGesture(*) {
    global FilePointerGesture, FilePointerPreviousClick, FilePointerGestureSerial
    global DragPaths, DragItemContexts, DragStarted
    FilePointerGestureSerial += 1
    if IsObject(FilePointerGesture) {
        FilePointerGesture.Cancelled := true
        FileOpenTraceMark("cancel", "reason=interaction-cancelled", FilePointerGesture)
    }
    FilePointerGesture := 0
    FilePointerPreviousClick := 0
    CancelInternalReorder()
    DragPaths := []
    DragItemContexts := []
    DragStarted := false
    CancelFolderGroupHeaderGesture()
}

CancelFolderGroupHeaderGesture(*) {
    global FolderGroupHeaderGesture
    if !IsObject(FolderGroupHeaderGesture)
        return false
    gesture := FolderGroupHeaderGesture
    FolderGroupHeaderGesture := 0
    if HasProp(gesture, "Hwnd")
        && DllCall("user32\GetCapture", "ptr") = gesture.Hwnd
        DllCall("user32\ReleaseCapture")
    PreviewRecoverAfterInteraction()
    return true
}

CancelFilePointerGestureForHwnd(hwnd) {
    global FilePointerGesture, FilePointerPreviousClick
    global FolderGroupHeaderGesture, DragSourceHwnd
    if IsObject(FilePointerPreviousClick) && FilePointerPreviousClick.Hwnd = hwnd
        FilePointerPreviousClick := 0
    if InternalReorderActive() && DragSourceHwnd = hwnd {
        CancelFilePointerGesture()
        return
    }
    if IsObject(FolderGroupHeaderGesture)
        && FolderGroupHeaderGesture.Hwnd = hwnd
        CancelFolderGroupHeaderGesture()
    if IsObject(FilePointerGesture)
        && FilePointerGesture.Active
        && FilePointerGesture.Hwnd = hwnd
        CancelFilePointerGesture()
}

IsTrackedFileViewHwnd(hwnd) {
    global FileView, RecentView
    return (IsObject(FileView) && hwnd = FileView.Hwnd)
        || (IsObject(RecentView) && hwnd = RecentView.Hwnd)
}

FileViewGotFocus(wParam, lParam, msg, hwnd) {
    global FileView
    if IsObject(FileView) && hwnd = FileView.Hwnd
        ; Let the common control finish WM_SETFOCUS before correcting a view
        ; mode that changed while Seer or another child window owned focus.
        SetTimer(EnsureActiveTextBlockCardView.Bind(true), -1)
}

FileViewRightButtonDown(wParam, lParam, msg, hwnd) {
    global PendingContextMenuMouseShift, PendingContextMenuKeyboardAlternate
    if IsTrackedFileViewHwnd(hwnd) {
        CancelFilePointerGesture()
        PreviewSuppress("context-menu", false)
        if PendingContextMenuKeyboardAlternate.Has(hwnd)
            PendingContextMenuKeyboardAlternate.Delete(hwnd)
        ; ContextMenu is raised after the button message. Capture Shift now so
        ; a quick key release cannot turn Shift+right-click into a default-menu
        ; invocation.
        PendingContextMenuMouseShift[hwnd] := GetKeyState("Shift", "P")
    }
}

FileViewContextMenuKeyDown(wParam, lParam, msg, hwnd) {
    global PendingContextMenuKeyboardAlternate, PendingContextMenuMouseShift
    global StatusKind
    if !IsTrackedFileViewHwnd(hwnd)
        return
    if wParam = 0x1B && InternalReorderActive() {
        CancelFilePointerGesture()
        PreviewRecoverAfterInteraction()
        StatusKind := "default"
        SetBackgroundStatus("已取消排序", 1500)
        return 0
    }
    PreviewHandleKeyDown(wParam, hwnd, lParam)
    static VK_F10 := 0x79
    static VK_APPS := 0x5D
    if PendingContextMenuMouseShift.Has(hwnd)
        PendingContextMenuMouseShift.Delete(hwnd)
    if wParam = VK_APPS {
        ; AppsKey always opens the configured default, even if Shift happens
        ; to be held for an unrelated selection gesture.
        PendingContextMenuKeyboardAlternate[hwnd] := false
    } else if wParam = VK_F10 && GetKeyState("Shift", "P") {
        PendingContextMenuKeyboardAlternate[hwnd] := true
    }
}

FileViewCancelInteraction(wParam, lParam, msg, hwnd) {
    if IsTrackedFileViewHwnd(hwnd) {
        ; The feedback poll re-resolves geometry after native scrolling.
        if InternalReorderActive()
            return
        CancelFilePointerGesture()
        PreviewSuppress("scroll", true)
    }
}

FileViewCancelMode(wParam, lParam, msg, hwnd) {
    if IsTrackedFileViewHwnd(hwnd)
        CancelFilePointerGestureForHwnd(hwnd)
}

FileViewCaptureChanged(wParam, lParam, msg, hwnd) {
    global InternalReorderReleasingCapture
    if InternalReorderReleasingCapture
        return
    ; 原生 ListView 在正常释放期间也会发 WM_CAPTURECHANGED。此时物理
    ; 左键已抬起，NM_CLICK/WM_LBUTTONUP 仍需消费手势，不能提前清除。
    ; 只有按键仍按住时的捕获转移才是真正的取消/外部抢占。
    if IsTrackedFileViewHwnd(hwnd) && GetKeyState("LButton", "P")
        CancelFilePointerGestureForHwnd(hwnd)
}

FileViewKillFocus(wParam, lParam, msg, hwnd) {
    ResetTextBlockImeCompositionForFocusLoss(hwnd)
    if IsTrackedFileViewHwnd(hwnd) {
        CancelFilePointerGestureForHwnd(hwnd)
        PreviewHide("focus", true)
    }
}

SignedMouseCoordinate(value) {
    return value >= 0x8000 ? value - 0x10000 : value
}

PointInsideControl(hwnd, x, y) {
    if x < 0 || y < 0
        return false
    rect := Buffer(16, 0)
    if !DllCall("user32\GetClientRect", "ptr", hwnd, "ptr", rect.Ptr)
        return false
    return x < NumGet(rect, 8, "int") && y < NumGet(rect, 12, "int")
}

HitTestListRow(hwnd, x, y) {
    hitInfo := Buffer(24, 0)
    NumPut("int", x, hitInfo, 0)
    NumPut("int", y, hitInfo, 4)
    zeroBasedRow := DllCall("user32\SendMessageW", "ptr", hwnd,
        "uint", 0x1012, "ptr", 0, "ptr", hitInfo.Ptr, "int") ; LVM_HITTEST
    return zeroBasedRow >= 0 ? zeroBasedRow + 1 : 0
}

HitTestListItemBounds(hwnd, x, y) {
    row := HitTestListRow(hwnd, x, y)
    if row
        return row
    if !PointInsideControl(hwnd, x, y)
        return 0
    itemCount := DllCall("user32\SendMessageW", "ptr", hwnd,
        "uint", 0x1004, "ptr", 0, "ptr", 0, "int") ; LVM_GETITEMCOUNT
    firstVisible := DllCall("user32\SendMessageW", "ptr", hwnd,
        "uint", 0x1027, "ptr", 0, "ptr", 0, "int") + 1 ; LVM_GETTOPINDEX
    perPage := DllCall("user32\SendMessageW", "ptr", hwnd,
        "uint", 0x1028, "ptr", 0, "ptr", 0, "int") ; LVM_GETCOUNTPERPAGE
    firstCandidate := Max(1, firstVisible - 12)
    lastCandidate := Min(itemCount,
        firstVisible + Max(64, perPage + 48))
    Loop lastCandidate - firstCandidate + 1 {
        candidateRow := firstCandidate + A_Index - 1
        bounds := GetListItemBounds(hwnd, candidateRow)
        if IsObject(bounds)
            && x >= bounds.Left && x < bounds.Right
            && y >= bounds.Top && y < bounds.Bottom
            return candidateRow
    }
    return 0
}

HitTestPinnedReorderRow(hwnd, x, y) {
    global FileView, ItemOpenContexts
    if !IsObject(FileView) || hwnd != FileView.Hwnd
        return 0

    row := HitTestListRow(hwnd, x, y)
    if IsPinnedItemRow(row) && PointInListRect(x, y, GetListItemBounds(hwnd, row))
        return row
    ; A real source item is never a pin, even if a native group rectangle
    ; overlaps its edge. Only supplement a missing or inconsistent hit.
    if row && ItemOpenContexts.Has(row) && !IsPinnedItemRow(row)
        && PointInListRect(x, y, GetListItemBounds(hwnd, row))
        return 0

    ; LVM_HITTEST 在图标/标签之外的可见行区域可能返回 -1。使用原生
    ; LVIR_BOUNDS 补充命中，兼容缩略图、列表视图、DPI、缩放和滚动。
    for candidateRow, context in ItemOpenContexts {
        if context.Area != "Pinned"
            continue
        itemRect := GetListItemBounds(hwnd, candidateRow)
        if IsObject(itemRect)
            && x >= itemRect.Left && x < itemRect.Right
            && y >= itemRect.Top && y < itemRect.Bottom
            return candidateRow
    }
    return 0
}

HitTestTextSourceReorderRow(hwnd, x, y, sourceId) {
    global FileView, ItemOpenContexts
    if !IsObject(FileView) || hwnd != FileView.Hwnd
        return 0
    row := HitTestListRow(hwnd, x, y)
    if IsTextSourcePinnedReorderRow(row, sourceId)
        return row
    for candidateRow, context in ItemOpenContexts {
        if !IsTextSourcePinnedReorderRow(candidateRow, sourceId)
            continue
        itemRect := GetListItemBounds(hwnd, candidateRow)
        if IsObject(itemRect)
            && x >= itemRect.Left && x < itemRect.Right
            && y >= itemRect.Top && y < itemRect.Bottom
            return candidateRow
    }
    return 0
}

IsTextSourcePinnedReorderRow(row, sourceId) {
    global ItemOpenContexts
    if !row || !ItemOpenContexts.Has(row)
        return false
    context := ItemOpenContexts[row]
    return context.Area = "Source"
        && HasProp(context, "FolderPinned") && context.FolderPinned
        && StrLower(context.SourceId) = StrLower(sourceId)
}

HitTestManualSourceReorderRow(hwnd, x, y, sourceId) {
    global FileView, ItemOpenContexts
    if !IsObject(FileView) || hwnd != FileView.Hwnd
        return 0
    row := HitTestListRow(hwnd, x, y)
    if IsManualSourceReorderRow(row, sourceId)
        return row
    for candidateRow, context in ItemOpenContexts {
        if !IsManualSourceReorderRow(candidateRow, sourceId)
            continue
        itemRect := GetListItemBounds(hwnd, candidateRow)
        if IsObject(itemRect)
            && x >= itemRect.Left && x < itemRect.Right
            && y >= itemRect.Top && y < itemRect.Bottom
            return candidateRow
    }
    return 0
}

IsManualSourceReorderRow(row, sourceId) {
    global ItemOpenContexts, LastValidFolderSettings, SORT_MANUAL
    if !row || !ItemOpenContexts.Has(row)
        return false
    context := ItemOpenContexts[row]
    if context.Area != "Source" || !HasProp(context, "SourceId")
        || StrLower(context.SourceId) != StrLower(sourceId)
        return false
    if !HasProp(context, "FolderPinned") || context.FolderPinned
        return false
    for folder in LastValidFolderSettings {
        if StrLower(folder.SourceId) = StrLower(sourceId)
            return folder.SortMode = SORT_MANUAL
    }
    return false
}

IsPinnedItemRow(row) {
    global ItemOpenContexts
    return row && ItemOpenContexts.Has(row)
        && ItemOpenContexts[row].Area = "Pinned"
}

GetListItemBounds(hwnd, row) {
    if !row
        return 0
    itemRect := Buffer(16, 0)
    NumPut("int", 0, itemRect, 0) ; LVIR_BOUNDS
    if !DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x100E,
        "ptr", row - 1, "ptr", itemRect.Ptr, "ptr")
        return 0
    return {
        Left: NumGet(itemRect, 0, "int"),
        Top: NumGet(itemRect, 4, "int"),
        Right: NumGet(itemRect, 8, "int"),
        Bottom: NumGet(itemRect, 12, "int")
    }
}

CaptureMainPointerDragSnapshot(hwnd, clickedRow) {
    global FileView, ItemPaths, ItemOpenContexts
    result := {Selection: [], Paths: [], Contexts: []}
    previousCritical := A_IsCritical
    Critical("On")
    try {
        if !IsObject(FileView) || hwnd != FileView.Hwnd
            return result

        selectedRows := GetSelectedFileRows()
        clickedSelected := false
        for selectedRow in selectedRows {
            if !ItemPaths.Has(selectedRow)
                continue
            selectedPath := ItemPaths[selectedRow]
            result.Selection.Push(selectedPath)
            if selectedRow = clickedRow
                clickedSelected := true
        }

        ; Drag the whole native selection only when the mouse-down row was
        ; already part of it. Clicking an unselected row keeps the established
        ; single-item drag behavior.
        dragRows := clickedSelected ? selectedRows
            : (clickedRow ? [clickedRow] : [])
        for dragRow in dragRows {
            if !ItemPaths.Has(dragRow)
                continue
            dragPath := ItemPaths[dragRow]
            result.Paths.Push(dragPath)
            context := ItemOpenContexts.Has(dragRow)
                ? CloneDropItemContext(ItemOpenContexts[dragRow])
                : {Area: "Unknown"}
            context.Path := dragPath
            result.Contexts.Push(context)
        }
        return result
    } finally {
        Critical(previousCritical)
    }
}

BuildDragItemContexts(hwnd, clickedRow, paths) {
    global FileView, RecentView, ItemPaths, ItemOpenContexts, RecentItemPaths
    result := []
    if IsObject(FileView) && hwnd = FileView.Hwnd {
        selectedRows := GetSelectedFileRows()
        useSelected := selectedRows.Length > 1
            && clickedRow && IsListRowSelected(hwnd, clickedRow)
        rows := useSelected ? selectedRows : [clickedRow]
        for row in rows {
            if !ItemPaths.Has(row)
                continue
            context := ItemOpenContexts.Has(row)
                ? CloneDropItemContext(ItemOpenContexts[row])
                : {Area: "Unknown"}
            context.Path := ItemPaths[row]
            result.Push(context)
        }
    } else if IsObject(RecentView) && hwnd = RecentView.Hwnd
        && clickedRow && RecentItemPaths.Has(clickedRow) {
        result.Push({Area: "Recent", Path: RecentItemPaths[clickedRow]})
    }
    return result
}

CloneDropItemContext(context) {
    clone := {Area: HasProp(context, "Area") ? context.Area : "Unknown"}
    for property in ["WorkspaceId", "SourceId", "SourcePath",
        "SourceMode", "GroupId"] {
        if HasProp(context, property)
            clone.%property% := context.%property%
    }
    return clone
}

NormalizeInternalDragItems(paths, contexts) {
    result := []
    for path in paths {
        item := {Path: path, Area: "Unknown"}
        matching := []
        for context in contexts {
            if HasProp(context, "Path") && PathsEqual(context.Path, path)
                matching.Push(context)
        }
        if matching.Length = 1 {
            item := CloneDropItemContext(matching[1])
            item.Path := path
        } else if matching.Length > 1 {
            first := matching[1]
            uniform := true
            for context in matching {
                if context.Area != first.Area {
                    uniform := false
                    break
                }
                if context.Area = "Source"
                    && (!HasProp(context, "SourceId")
                        || !HasProp(first, "SourceId")
                        || StrLower(context.SourceId) != StrLower(first.SourceId)) {
                    uniform := false
                    break
                }
            }
            if uniform {
                item := CloneDropItemContext(first)
                item.Path := path
            } else
                item := {Path: path, Area: "Mixed"}
        }
        result.Push(item)
    }
    return result
}

; A reorder mark is painted by the existing ListView custom-draw seam.
; It is not a selection, a child window, or an input target.
InternalReorderActive() {
    global PinnedReorderActive, TextSourceReorderActive, ManualSourceReorderActive
    return PinnedReorderActive || TextSourceReorderActive || ManualSourceReorderActive
}

CancelInternalReorder() {
    global PinnedReorderActive, PinnedReorderPath
    global TextSourceReorderActive, TextSourceReorderPath, TextSourceReorderSourceId
    global ManualSourceReorderActive, ManualSourceReorderPath, ManualSourceReorderSourceId
    global DragSourceHwnd
    wasActive := InternalReorderActive()
    PinnedReorderActive := false
    TextSourceReorderActive := false
    ManualSourceReorderActive := false
    PinnedReorderPath := ""
    TextSourceReorderPath := ""
    TextSourceReorderSourceId := ""
    ManualSourceReorderPath := ""
    ManualSourceReorderSourceId := ""
    if wasActive {
        ReleaseInternalReorderCapture(DragSourceHwnd)
        return true
    }
    ResetInternalReorderFeedback()
    return false
}

ReleaseInternalReorderCapture(hwnd) {
    global InternalReorderReleasingCapture
    ResetInternalReorderFeedback()
    if hwnd && DllCall("user32\GetCapture", "ptr") = hwnd {
        InternalReorderReleasingCapture := true
        try DllCall("user32\ReleaseCapture")
        finally InternalReorderReleasingCapture := false
    }
}

ResetInternalReorderFeedback() {
    global InternalReorderIndex, InternalReorderUpTick
    SetTimer(PollInternalReorderFeedback, 0)
    SetInternalReorderMark(0)
    InternalReorderIndex := 0
    InternalReorderUpTick := 0
}

GetInternalReorderPathIndex(kind, sourceId) {
    global PinnedPaths
    paths := kind = "pinned" ? PinnedPaths
        : kind = "text" ? GetTextSourcePinnedPaths(sourceId)
        : GetManualReorderOrder(sourceId, &folder, &folderIndex)
    if !IsObject(paths)
        return 0
    indexes := Map()
    for index, path in paths
        indexes[PathKey(path)] := index
    return indexes
}

ResolveInternalReorderPlacement(hwnd, x, y, dropTarget := unset,
    fresh := true) {
    global FileView, ItemPaths, ItemOpenContexts, ActiveWorkspaceId
    global DragSourceHwnd, PinnedReorderPath
    global TextSourceReorderActive, TextSourceReorderPath, TextSourceReorderSourceId
    global ManualSourceReorderActive, ManualSourceReorderPath, ManualSourceReorderSourceId
    global InternalReorderIndex
    if !InternalReorderActive() || !IsObject(FileView)
        || hwnd != FileView.Hwnd || hwnd != DragSourceHwnd
        || !PointInsideControl(hwnd, x, y)
        return 0
    if !IsSet(dropTarget) {
        screen := ClientToScreenPoint(hwnd, x, y)
        dropTarget := ResolveDropTarget(screen.X, screen.Y)
    }
    if !IsObject(dropTarget) || !HasProp(dropTarget, "GroupId")
        || !dropTarget.GroupId
        || !HasProp(dropTarget, "WorkspaceId")
        || StrLower(dropTarget.WorkspaceId) != StrLower(ActiveWorkspaceId)
        return 0
    kind := TextSourceReorderActive ? "text"
        : ManualSourceReorderActive ? "manual" : "pinned"
    sourceId := kind = "text" ? TextSourceReorderSourceId
        : kind = "manual" ? ManualSourceReorderSourceId : ""
    sourcePath := kind = "text" ? TextSourceReorderPath
        : kind = "manual" ? ManualSourceReorderPath : PinnedReorderPath
    if kind = "pinned" {
        if !ShouldContinuePinnedReorder(dropTarget)
            return 0
        row := HitTestPinnedReorderRow(hwnd, x, y)
    } else {
        if !HasProp(dropTarget, "SourceId")
            || StrLower(dropTarget.SourceId) != StrLower(sourceId)
            || (kind = "text" && dropTarget.Type != "TextSource")
            return 0
        row := kind = "text" ? HitTestTextSourceReorderRow(hwnd, x, y, sourceId)
            : HitTestManualSourceReorderRow(hwnd, x, y, sourceId)
    }
    if !row || !ItemPaths.Has(row) || !ItemOpenContexts.Has(row)
        return 0
    context := ItemOpenContexts[row]
    if context.GroupId != dropTarget.GroupId
        || StrLower(context.WorkspaceId) != StrLower(ActiveWorkspaceId)
        return 0
    bounds := GetListItemBounds(hwnd, row)
    if !IsObject(bounds) || bounds.Right <= bounds.Left || bounds.Bottom <= bounds.Top
        return 0
    ; Read the actual native layout. Details rows sort vertically; icon
    ; and existing Text tile layouts sort horizontally.
    view := DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x108F,
        "ptr", 0, "ptr", 0, "ptr")
    horizontal := view != 1 && view != 3
    after := ReorderPlaceAfter(bounds, x, y, horizontal)
    if fresh || !IsObject(InternalReorderIndex)
        InternalReorderIndex := GetInternalReorderPathIndex(kind, sourceId)
    indexes := InternalReorderIndex
    targetPath := ItemPaths[row]
    sourceKey := PathKey(sourcePath), targetKey := PathKey(targetPath)
    if !IsObject(indexes) || !indexes.Has(sourceKey) || !indexes.Has(targetKey)
        return 0
    canMove := kind = "pinned"
        ? IsPinnedLayoutMove(indexes[sourceKey], indexes[targetKey], after,
            ActivePinnedVisualBreaks())
        : IsReorderMove(indexes[sourceKey], indexes[targetKey], after)
    if !canMove
        return 0
    return {Hwnd: hwnd, Path: targetPath, After: after,
        Horizontal: horizontal, Bounds: bounds}
}

UpdateInternalReorderFeedback(hwnd, x, y, dropTarget := unset) {
    if IsSet(dropTarget)
        placement := ResolveInternalReorderPlacement(hwnd, x, y, dropTarget, false)
    else {
        screen := ClientToScreenPoint(hwnd, x, y)
        placement := ResolveInternalReorderPlacement(hwnd, x, y,
            ResolveDropTarget(screen.X, screen.Y), false)
    }
    if !IsObject(placement) {
        SetInternalReorderMark(0)
        return
    }
    bounds := placement.Bounds
    thickness := Max(1, DllCall("kernel32\MulDiv", "int", 2,
        "int", Max(96, DllCall("user32\GetDpiForWindow", "ptr", hwnd, "uint")),
        "int", 96, "int"))
    if placement.Horizontal {
        edge := placement.After ? bounds.Right : bounds.Left
        left := edge - Floor(thickness / 2)
        right := left + thickness
        top := bounds.Top
        bottom := bounds.Bottom
    } else {
        edge := placement.After ? bounds.Bottom : bounds.Top
        top := edge - Floor(thickness / 2)
        bottom := top + thickness
        left := bounds.Left
        right := bounds.Right
    }
    SetInternalReorderMark({Hwnd: hwnd, Left: left, Top: top,
        Right: right, Bottom: bottom})
}

PollInternalReorderFeedback(*) {
    global DragSourceHwnd, FileView, InternalReorderUpTick
    if !InternalReorderActive() {
        ResetInternalReorderFeedback()
        return
    }
    hwnd := DragSourceHwnd
    if !IsObject(FileView) || FileView.Hwnd != hwnd
        || !DllCall("user32\IsWindowVisible", "ptr", hwnd, "int") {
        CancelFilePointerGesture()
        return
    }
    if !GetKeyState("LButton", "P") {
        ; Allow a queued WM_LBUTTONUP to commit before recovering a genuinely
        ; lost release. Never commit from the polling timer.
        if !InternalReorderUpTick
            InternalReorderUpTick := A_TickCount
        else if A_TickCount - InternalReorderUpTick > 150 {
            CancelFilePointerGesture()
            PreviewRecoverAfterInteraction()
        }
        return
    }
    InternalReorderUpTick := 0
    if DllCall("user32\GetCapture", "ptr") != hwnd {
        CancelFilePointerGesture()
        PreviewRecoverAfterInteraction()
        return
    }
    point := Buffer(8, 0)
    if !DllCall("user32\GetCursorPos", "ptr", point.Ptr, "int")
        return
    client := ScreenToClientPoint(hwnd, NumGet(point, 0, "int"),
        NumGet(point, 4, "int"))
    UpdateInternalReorderFeedback(hwnd, client.X, client.Y)
}

SetInternalReorderMark(mark) {
    global InternalReorderMark
    previous := InternalReorderMark
    if IsObject(previous) && IsObject(mark)
        && previous.Hwnd = mark.Hwnd && previous.Left = mark.Left
        && previous.Top = mark.Top && previous.Right = mark.Right
        && previous.Bottom = mark.Bottom
        return
    if !IsObject(previous) && !IsObject(mark)
        return
    InternalReorderMark := mark
    if IsObject(mark)
        MainHotkeyTraceMark("internal-reorder-mark-change")
    if IsObject(previous)
        InvalidateInternalReorderMark(previous)
    if IsObject(mark)
        InvalidateInternalReorderMark(mark)
}

InvalidateInternalReorderMark(mark) {
    if !DllCall("user32\IsWindow", "ptr", mark.Hwnd, "int")
        return
    rect := Buffer(16, 0)
    NumPut("int", mark.Left, "int", mark.Top, "int", mark.Right,
        "int", mark.Bottom, rect)
    DllCall("user32\InvalidateRect", "ptr", mark.Hwnd, "ptr", rect.Ptr, "int", 1)
}

DrawInternalReorderMark(customDraw) {
    global InternalReorderMark
    mark := InternalReorderMark
    if !IsObject(mark)
        return
    hdc := NumGet(customDraw + (A_PtrSize = 8 ? 32 : 16), "ptr")
    rect := Buffer(16, 0)
    NumPut("int", mark.Left, "int", mark.Top, "int", mark.Right,
        "int", mark.Bottom, rect)
    brush := DllCall("user32\GetSysColorBrush", "int", 13, "ptr") ; COLOR_HIGHLIGHT
    if DllCall("user32\FillRect", "ptr", hdc, "ptr", rect.Ptr, "ptr", brush, "int")
        MainHotkeyTraceMark("internal-reorder-mark-painted")
}

BuildInternalReorderRowPlan(visible, order) {
    byKey := Map()
    for entry in visible {
        key := PathKey(entry.Path)
        if byKey.Has(key)
            return 0
        byKey[key] := entry.Row
    }
    plan := []
    index := 0
    for path in order {
        key := PathKey(path)
        if !byKey.Has(key)
            continue
        index += 1
        row := visible[index].Row
        from := byKey[key]
        if row != from
            plan.Push({Row: row, From: from})
        byKey.Delete(key)
    }
    return index = visible.Length ? plan : 0
}

CollectInternalReorderVisibleRows(kind, sourceId) {
    global ItemPaths, ItemOpenContexts
    visible := []
    for row, context in ItemOpenContexts {
        eligible := kind = "pinned" ? context.Area = "Pinned"
            : context.Area = "Source"
                && HasProp(context, "SourceId")
                && StrLower(context.SourceId) = StrLower(sourceId)
                && HasProp(context, "FolderPinned")
                && (kind = "text" ? context.FolderPinned : !context.FolderPinned)
        if eligible && ItemPaths.Has(row)
            visible.Push({Row: row, Path: ItemPaths[row]})
    }
    ; Row maps are normally inserted in order; Map enumeration is not our
    ; ordering contract. Derive slot order from native row numbers explicitly.
    ordered := []
    for entry in visible {
        at := ordered.Length + 1
        while at > 1 && ordered[at - 1].Row > entry.Row
            at -= 1
        ordered.InsertAt(at, entry)
    }
    return ordered
}

ReadInternalReorderRow(row) {
    global FileView, ItemPaths, ItemLabels, ItemFolderPaths, ItemKinds, ItemOpenContexts
    item := Buffer(A_PtrSize = 8 ? 88 : 60, 0)
    NumPut("uint", 0x2 | 0x8, item, 0) ; LVIF_IMAGE | LVIF_STATE
    NumPut("int", row - 1, item, 4)
    NumPut("uint", 0x3, item, 16) ; LVIS_FOCUSED | LVIS_SELECTED
    if !DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
        "uint", 0x104B, "ptr", 0, "ptr", item.Ptr, "ptr")
        throw Error("无法读取排序项目的原生状态")
    return {Path: ItemPaths[row], Label: ItemLabels[row],
        FolderPath: ItemFolderPaths.Has(row) ? ItemFolderPaths[row] : "",
        HasFolderPath: ItemFolderPaths.Has(row), Kind: ItemKinds[row],
        Context: ItemOpenContexts[row], Text1: FileView.GetText(row, 1),
        Text2: FileView.GetText(row, 2),
        Image: NumGet(item, A_PtrSize = 8 ? 36 : 28, "int"),
        State: NumGet(item, 12, "uint") & 0x3}
}

WriteInternalReorderNativeRow(row, data) {
    global FileView
    ; Leave position, group, columns and image list untouched. Both displayed
    ; subitem strings and exact zero-based image index come from the old row.
    item := Buffer(A_PtrSize = 8 ? 88 : 60, 0)
    NumPut("uint", 0x1 | 0x2, item, 0) ; LVIF_TEXT | LVIF_IMAGE
    NumPut("int", row - 1, item, 4)
    text := data.Text1
    NumPut("ptr", StrPtr(text), item, A_PtrSize = 8 ? 24 : 20)
    NumPut("int", data.Image, item, A_PtrSize = 8 ? 36 : 28)
    if !DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
        "uint", 0x104C, "ptr", 0, "ptr", item.Ptr, "ptr")
        throw Error("无法更新排序项目的原生行")
    NumPut("uint", 0x1, item, 0)
    NumPut("int", 1, item, 8)
    text := data.Text2
    NumPut("ptr", StrPtr(text), item, A_PtrSize = 8 ? 24 : 20)
    if !DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
        "uint", 0x1074, "ptr", row - 1, "ptr", item.Ptr, "ptr")
        throw Error("无法更新排序项目的第二列")
}

SetInternalReorderNativeState(row, state) {
    global FileView
    item := Buffer(A_PtrSize = 8 ? 88 : 60, 0)
    NumPut("uint", state, item, 12)
    NumPut("uint", 0x3, item, 16)
    if !DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
        "uint", 0x102B, "ptr", row - 1, "ptr", item.Ptr, "ptr")
        throw Error("无法恢复排序项目的选择状态")
}

ApplyInternalReorderLocalView(kind, sourceId, order) {
    global FileView, ItemPaths, ItemLabels, ItemFolderPaths, ItemKinds, ItemOpenContexts
    global ThumbnailEnhanceQueue, ThumbnailNativePreviewJob, ThumbnailEnhanceGeneration
    global ActiveWorkspaceId, PanelRenderedWorkspaceId, PanelRenderedScanRevision
    global PanelRenderedScanComplete, CurrentScanRevision, CurrentScanComplete
    global PanelRenderSignature, DropGroupSelectionRestoreInProgress, SelectedFilePaths
    global PanelRenderInProgress, GroupDropTargets
    if !IsObject(FileView) || PanelRenderInProgress
        || StrLower(PanelRenderedWorkspaceId) != StrLower(ActiveWorkspaceId)
        return false
    plan := BuildInternalReorderRowPlan(
        CollectInternalReorderVisibleRows(kind, sourceId), order)
    if !IsObject(plan)
        return false
    checkPinnedLayout := false
    if kind = "pinned" && !IsTextWorkspace() && GroupDropTargets.Has(1) {
        descriptor := GroupDropTargets[1]
        oldSignature := HasProp(descriptor, "NativeBreakSignature")
            ? descriptor.NativeBreakSignature : ""
        nextSignature := PinnedBreakSignature(ActivePinnedVisualBreaks())
        checkPinnedLayout := oldSignature != nextSignature
    }
    if !plan.Length {
        if kind = "pinned" && !IsTextWorkspace() {
            PreviewInvalidateList("reorder")
            previousRestore := DropGroupSelectionRestoreInProgress
            DropGroupSelectionRestoreInProgress := true
            FileView.Opt("-Redraw")
            try {
                if !ApplyPinnedNativeLayout(ActivePinnedVisualBreaks(), order.Length) {
                    PanelRenderSignature := ""
                    return false
                }
            } catch {
                PanelRenderSignature := ""
                return false
            } finally {
                FileView.Opt("+Redraw")
                DropGroupSelectionRestoreInProgress := previousRestore
            }
            DllCall("user32\InvalidateRect", "ptr", FileView.Hwnd,
                "ptr", 0, "int", true)
            if checkPinnedLayout {
                DllCall("user32\UpdateWindow", "ptr", FileView.Hwnd)
                if !PinnedNativeVisualOrderMatches(ActivePinnedVisualBreaks(), order.Length) {
                    PanelRenderSignature := ""
                    return false
                }
            }
        }
        PanelRenderSignature := ComputePanelRenderSignature()
        PanelRenderedScanRevision := CurrentScanRevision
        PanelRenderedScanComplete := CurrentScanComplete
        return true
    }
    trace := MainHotkeyTraceBegin("internal-reorder-local-view")
    previousRestore := DropGroupSelectionRestoreInProgress
    DropGroupSelectionRestoreInProgress := true
    oldRows := Map(), rowMoves := Map()
    try {
        for move in plan {
            oldRows[move.Row] := ReadInternalReorderRow(move.Row)
            rowMoves[move.From] := move.Row
        }
        selectionMark := DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
            "uint", 0x1042, "ptr", 0, "ptr", 0, "int") + 1
        PreviewInvalidateList("reorder")
        FileView.Opt("-Redraw")
        try {
            for move in plan {
                data := oldRows[move.From]
                WriteInternalReorderNativeRow(move.Row, data)
            }
            ; Publish every row map before restoring selection or allowing
            ; custom-draw callbacks to inspect the new identities.
            for move in plan {
                row := move.Row, data := oldRows[move.From]
                ItemPaths[row] := data.Path
                ItemLabels[row] := data.Label
                ItemKinds[row] := data.Kind
                ItemOpenContexts[row] := data.Context
                if data.HasFolderPath
                    ItemFolderPaths[row] := data.FolderPath
                else if ItemFolderPaths.Has(row)
                    ItemFolderPaths.Delete(row)
            }
            if kind = "pinned" && !IsTextWorkspace()
                && !ApplyPinnedNativeLayout(ActivePinnedVisualBreaks(), order.Length)
                throw Error("无法更新固定项原生分隔边界。")
            for move in plan
                SetInternalReorderNativeState(move.Row, 0)
            for move in plan
                SetInternalReorderNativeState(move.Row, oldRows[move.From].State)
            if selectionMark && rowMoves.Has(selectionMark)
                DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
                    "uint", 0x1043, "ptr", 0,
                    "ptr", rowMoves[selectionMark] - 1, "ptr")
            for task in ThumbnailEnhanceQueue
                RemapInternalReorderThumbnailTask(task, rowMoves, oldRows)
            if IsObject(ThumbnailNativePreviewJob) {
                task := ThumbnailNativePreviewJob.Task
                if task.ViewHwnd = FileView.Hwnd
                    && StrLower(task.WorkspaceId) = StrLower(ActiveWorkspaceId)
                    RemapInternalReorderThumbnailTask(task, rowMoves, oldRows)
            }
            SelectedFilePaths := []
            for row in GetSelectedFileRows()
                SelectedFilePaths.Push(ItemPaths[row])
            PanelRenderSignature := ComputePanelRenderSignature()
            PanelRenderedScanRevision := CurrentScanRevision
            PanelRenderedScanComplete := CurrentScanComplete
        } finally FileView.Opt("+Redraw")
        if checkPinnedLayout {
            DllCall("user32\InvalidateRect", "ptr", FileView.Hwnd,
                "ptr", 0, "int", true)
            DllCall("user32\UpdateWindow", "ptr", FileView.Hwnd)
            if !PinnedNativeVisualOrderMatches(ActivePinnedVisualBreaks(), order.Length)
                throw Error("固定项原生视觉顺序与逻辑顺序不一致。")
        } else {
            for move in plan
                InvalidateNativeListRow(FileView.Hwnd, move.Row)
        }
        MainHotkeyTraceMark("internal-reorder-local-rows", "count=" plan.Length)
        return true
    } catch as err {
        PanelRenderSignature := ""
        MainHotkeyTraceMark("internal-reorder-local-fallback", err.What)
        return false
    } finally {
        DropGroupSelectionRestoreInProgress := previousRestore
        MainHotkeyTraceEnd(trace)
    }
}

RemapInternalReorderThumbnailTask(task, rowMoves, oldRows) {
    global ThumbnailEnhanceGeneration
    if task.Generation = ThumbnailEnhanceGeneration
        && rowMoves.Has(task.Row)
        && PathsEqual(oldRows[task.Row].Path, task.Path)
        task.Row := rowMoves[task.Row]
}

CanUseInternalReorderLocalView() {
    global PanelRenderedWorkspaceId, ActiveWorkspaceId
    global PanelRenderedScanRevision, CurrentScanRevision
    global PanelRenderedScanComplete, CurrentScanComplete
    global PanelRenderSignature, PanelRenderInProgress, PanelRenderPending
    return CurrentScanComplete && !PanelRenderInProgress && !PanelRenderPending
        && StrLower(PanelRenderedWorkspaceId) = StrLower(ActiveWorkspaceId)
        && PanelRenderedScanRevision = CurrentScanRevision
        && PanelRenderedScanComplete = CurrentScanComplete
        && PanelRenderSignature != ""
}

RenderInternalReorder(kind, sourceId, order, allowLocal := true) {
    global FileView
    ; Capture the old state before a native update can partially fail.
    restore := CaptureViewState([])
    if !allowLocal || !ApplyInternalReorderLocalView(kind, sourceId, order) {
        MainHotkeyTraceMark("internal-reorder-full-view-fallback")
        if !PopulatePanel()
            throw Error("排序已调整，视图尚未完成更新。")
        RestoreStableScanViewState(restore)
    }
    ; Synchronously paint the already updated ListView, not the whole panel.
    ; This provides a native paint-return proxy, not a DWM presentation claim.
    trace := MainHotkeyTraceBegin("internal-reorder-paint")
    try DllCall("user32\UpdateWindow", "ptr", FileView.Hwnd)
    finally MainHotkeyTraceEnd(trace)
    MainHotkeyTraceMark("internal-reorder-view-ready")
}

EnsureReorderConfigCurrent() {
    global SettingsController, InternalReorderSettingsReload
    if InternalReorderSettingsReload
        throw Error("配置正在重新加载，请完成后再排序。")
    if IsObject(SettingsController)
        throw Error("请先关闭设置窗口，再调整项目顺序。")
    if !InternalReorderSaveBusy() && ConfigFileChangedSinceLoad()
        throw Error("配置已在外部修改，未保存本次顺序。请刷新配置后重试。")
}

ReorderPinnedPath(sourcePath, targetPath, placeAfter) {
    global PinnedPaths, ActiveWorkspaceId, Workspaces, CurrentScanResult
    workspace := FindWorkspace(ActiveWorkspaceId, Workspaces)
    if !IsObject(workspace)
        return false
    candidate := BuildPinnedLayoutMove(PinnedPaths,
        WorkspacePinnedBreaks(workspace.Value), sourcePath, targetPath, placeAfter)
    if !IsObject(candidate)
        return false
    order := candidate.Paths
    orderChanged := !PathArraysEqual(PinnedPaths, order)
    ; Invisible boundaries must not turn an equivalent list/Text drop into
    ; an apparent successful reorder. Icon view can change just the boundary.
    if !orderChanged && !ActivePinnedVisualBreaks().Length
        return false
    allowLocal := CanUseInternalReorderLocalView()
    nextResult := orderChanged ? CurrentScanResult.Clone() : 0
    QueueInternalReorderSave("pinned", ActiveWorkspaceId, "", order, candidate.Breaks)
    workspace.Value.PinnedBreaks := candidate.Breaks
    RestoreActivePinnedPaths(order)
    ; A boundary-only change is presentation metadata, not scan data.
    if orderChanged
        PublishReorderedScanSnapshot(nextResult, "pinned-order-change")
    RenderInternalReorder("pinned", "", order, allowLocal)
    return true
}

GetManualReorderOrder(sourceId, &folder, &folderIndex) {
    global LastValidFolderSettings, CurrentScanResult, SORT_MANUAL
    folder := 0
    folderIndex := 0
    for index, candidate in LastValidFolderSettings {
        if StrLower(candidate.SourceId) = StrLower(sourceId) {
            folder := candidate
            folderIndex := index
            break
        }
    }
    if !IsObject(folder) || folder.SortMode != SORT_MANUAL
        || folderIndex > CurrentScanResult.Folders.Length
        return 0
    scan := CurrentScanResult.Folders[folderIndex]
    if scan.State = "Pending" || scan.State = "Unavailable"
        return 0
    order := HasProp(folder, "ManualOrder") ? folder.ManualOrder.Clone() : []
    seen := Map()
    for path in order
        seen[PathKey(path)] := true
    for item in scan.Files {
        key := PathKey(item.Path)
        if !seen.Has(key) {
            order.Push(item.Path)
            seen[key] := true
        }
    }
    return order
}

ReorderManualSourcePath(sourceId, sourcePath, targetPath, placeAfter) {
    global Workspaces, CurrentScanResult

    original := GetManualReorderOrder(sourceId, &folder, &folderIndex)
    if !IsObject(original)
        return false
    order := BuildReorderedPaths(original, sourcePath, targetPath, placeAfter)
    if !IsObject(order)
        return false

    allowLocal := CanUseInternalReorderLocalView()
    ; Prepare the independent scan candidate before publication. The previous
    ; complete snapshot and the worker's pending result may share folder refs.
    nextResult := CurrentScanResult.Clone()
    nextResult.Folders := CurrentScanResult.Folders.Clone()
    scan := CurrentScanResult.Folders[folderIndex].Clone()
    scanFiles := scan.Files.Clone()
    ApplyManualFileOrder(&scanFiles, order)
    scan.Files := scanFiles
    nextResult.Folders[folderIndex] := scan

    QueueInternalReorderSave("manual", sourceId, folder.Path, order)
    folder.ManualOrder := order.Clone()
    for workspace in Workspaces {
        for source in workspace.Sources {
            if StrLower(source.SourceId) = StrLower(sourceId)
                source.ManualOrder := order.Clone()
        }
    }
    PublishReorderedScanSnapshot(nextResult, "manual-order-change")
    RenderInternalReorder("manual", sourceId, order, allowLocal)
    return true
}

PublishReorderedScanSnapshot(nextResult, reason) {
    global CurrentScanResult, CurrentScanRevision, CurrentScanComplete
    global LastValidFolderSettings, CurrentConfigFingerprint, ActiveWorkspaceId
    global PanelRenderSignature, RecentRenderSignature, ScanResultLoaded
    global WorkerRunning, WorkerWorkspaceId, WorkerFingerprint
    global ScanCacheWritePending
    CurrentConfigFingerprint := ComputeConfigFingerprint(LastValidFolderSettings)
    nextResult.Fingerprint := CurrentConfigFingerprint
    nextResult.WorkspaceId := ActiveWorkspaceId
    CurrentScanResult := nextResult
    CurrentScanRevision := NextScanContentRevision()
    PanelRenderSignature := ""
    RecentRenderSignature := ""
    CurrentScanComplete := CurrentScanComplete
        && IsScanResultStructurallyComplete(nextResult, LastValidFolderSettings)
    if ScanResultLoaded
        RememberCurrentWorkspaceSnapshot()
    if CurrentScanComplete {
        ; Replace any older deferred snapshot for the same workspace now,
        ; rather than letting an old job win a later cache-write timer race.
        SetTimer(FlushPendingScanCacheWrite, 0)
        ScanCacheWritePending := false
        QueueDeferredWorkspaceSnapshotWrite(nextResult, ActiveWorkspaceId,
            CurrentConfigFingerprint)
    }
    if !CurrentScanComplete || (WorkerRunning
        && StrLower(WorkerWorkspaceId) = StrLower(ActiveWorkspaceId)
        && WorkerFingerprint != CurrentConfigFingerprint)
        StartBackgroundScan(0, reason, false)
}

IsReorderMove(sourceIndex, targetIndex, placeAfter) {
    return sourceIndex > 0 && targetIndex > 0 && sourceIndex != targetIndex
        && (placeAfter ? sourceIndex != targetIndex + 1
            : sourceIndex != targetIndex - 1)
}

BuildReorderedPaths(paths, sourcePath, targetPath, placeAfter) {
    sourceIndex := FindPathIndex(paths, sourcePath)
    targetIndex := FindPathIndex(paths, targetPath)
    if !IsReorderMove(sourceIndex, targetIndex, placeAfter)
        return 0
    result := paths.Clone()
    moved := result.RemoveAt(sourceIndex)
    if sourceIndex < targetIndex
        targetIndex -= 1
    result.InsertAt(targetIndex + (placeAfter ? 1 : 0), moved)
    return result
}

ReorderPlaceAfter(bounds, x, y, horizontal) {
    return horizontal ? x >= Floor((bounds.Left + bounds.Right) / 2)
        : y >= Floor((bounds.Top + bounds.Bottom) / 2)
}

WriteManualSourceOrder(sourceId, sourceRoot, order, tempPath) {
    global CONFIG_VERSION
    doc := OpenPopDropConfig(tempPath)
    WriteSourcePathSection(doc, "SourceManualOrder:" sourceId,
        sourceRoot, order)
    doc.SetValue("General", "ConfigVersion", CONFIG_VERSION, 1)
    doc.Save()
}

PathArraysEqual(left, right) {
    if left.Length != right.Length
        return false
    for index, path in left {
        if !PathsEqual(path, right[index])
            return false
    }
    return true
}
