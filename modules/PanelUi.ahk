; Main panel construction, layout, display modes and window behavior.

BuildPanel() {
    global Panel, FileView, RecentLabel, RecentView
    global DisplayButton, WindowModeButton, PinnedDropButton, StatusText
    global ItemCountText, PinForegroundFileButton
    global ClipboardPinnedButton, RefreshButton, RemovePinnedButton
    global ExpandAllFoldersButton, CollapseAllFoldersButton
    global SettingsButton, TextBlockSearchFrame, TextBlockSearchEdit
    global TextBlockSearchTitleOnlyCheck, TextBlockSearchTitleOnly
    global TransferStatusText
    global APP_VERSION, WorkspaceTabs, WorkspaceMoreButton
    global WorkspaceBottomRule
    global UiScaleFactor, PanelUiScaleFactor
    global PANEL_TAB_HEIGHT_PX, PANEL_TAB_FONT_PX
    global PANEL_TAB_PADDING_X_PX, PANEL_TAB_PADDING_Y_PX
    global PANEL_SIDE_BUTTON_SIZE, PANEL_SIDE_TOOLBAR_WIDTH
    global PANEL_SIDE_SEPARATOR_HEIGHT
    global PANEL_MIN_WIDTH
    global FolderDropAddSourceButton, FolderDropPinnedZone
    global ToolbarSeparators

    PanelUiScaleFactor := UiScaleFactor
    Panel := Gui("+Resize +MinSize" PanelScale(PANEL_MIN_WIDTH)
        "x" PanelScale(380),
        "PopDrop v" APP_VERSION)
    Panel.MarginX := PanelScale(12)
    ; The toolbar is a fixed 42-DIP band. Keep the tuned control row one DIP
    ; below the previous centered position, without changing the list boundary.
    Panel.MarginY := PanelScale(7)
    Panel.SetFont("s" Round(9 * UiScaleFactor), "Microsoft YaHei UI")

    ; Navigation owns the top row. No controls belong to these navigation
    ; pages: workspace contents are independent sibling HWNDs switched by the
    ; application. Use a plain Tab deliberately. AddTab3 creates a separate
    ; themed ahk_dlg page host which AutoHotkey positions above the tab strip;
    ; on Windows 10 at 96 DPI its top two pixels cover every tab item.
    tabHeight := PanelPixelsToGui(PANEL_TAB_HEIGHT_PX, Panel.Hwnd)
    WorkspaceTabs := Panel.AddTab(
        "xm ym w" PanelScale(620) " h" tabHeight " -Wrap", [""])
    ; AHK's sNN uses points, not pixels. 14 px at 96 DPI equals 10.5 pt.
    tabPointSize := PANEL_TAB_FONT_PX * 72.0 / 96.0
    WorkspaceTabs.SetFont("s" tabPointSize, "Microsoft YaHei UI")
    ApplyWorkspaceTabPadding()
    EnableWorkspaceTabItemPadding()
    WorkspaceTabs.OnEvent("Change", MainWorkspaceChanged)
    WorkspaceTabs.UseTab()
    WorkspaceMoreButton := AddUiButton(Panel,
        ScalePanelGuiOptions("x640 ym+1 w82"), "更多 ▾",
        PanelUiScaleFactor)
    WorkspaceMoreButton.OnEvent("Click", ShowWorkspaceMoreMenu)

    ; The action rail is intentionally separate from the content ListView so
    ; its hover surface can never cover the native vertical scrollbar.
    RefreshButton := AddPanelIconButton(Panel,
        "x0 y0 w" PanelScale(PANEL_SIDE_BUTTON_SIZE)
            " h" PanelScale(PANEL_SIDE_BUTTON_SIZE),
        "assets\toolbar\btn-refresh.png", "刷新当前工作区内容", RefreshPanel)
    ExpandAllFoldersButton := AddPanelIconButton(Panel,
        "x0 y0 w" PanelScale(PANEL_SIDE_BUTTON_SIZE)
            " h" PanelScale(PANEL_SIDE_BUTTON_SIZE),
        "assets\toolbar\btn-expansion.png",
        "展开当前工作区的全部文件夹", ExpandAllFolderGroups)
    CollapseAllFoldersButton := AddPanelIconButton(Panel,
        "x0 y0 w" PanelScale(PANEL_SIDE_BUTTON_SIZE)
            " h" PanelScale(PANEL_SIDE_BUTTON_SIZE),
        "assets\toolbar\btn-collapse.png",
        "收起当前工作区的全部文件夹（固定项除外）",
        CollapseAllFolderGroups)
    ClipboardPinnedButton := AddPanelIconButton(Panel,
        "x0 y0 w" PanelScale(PANEL_SIDE_BUTTON_SIZE)
            " h" PanelScale(PANEL_SIDE_BUTTON_SIZE),
        "assets\toolbar\btn-paste.png",
        "将剪贴板文本添加到固定项（文本块工作区）",
        AddClipboardTextToPinned, "",
        "assets\toolbar\btn-paste-gray.png")
    PinnedDropButton := AddPanelIconButton(Panel,
        "x0 y0 w" PanelScale(PANEL_SIDE_BUTTON_SIZE)
            " h" PanelScale(PANEL_SIDE_BUTTON_SIZE),
        "assets\toolbar\btn-add.png", "添加固定项", AddPinnedFiles)
    PinForegroundFileButton := AddPanelIconButton(Panel,
        "x0 y0 w" PanelScale(PANEL_SIDE_BUTTON_SIZE)
            " h" PanelScale(PANEL_SIDE_BUTTON_SIZE),
        "assets\toolbar\btn-add-active.png",
        "固定前台文件（将前台程序正在编辑的文件加入固定项）",
        PinForegroundEditingFile)
    RemovePinnedButton := AddPanelIconButton(Panel,
        "x0 y0 w" PanelScale(PANEL_SIDE_BUTTON_SIZE)
            " h" PanelScale(PANEL_SIDE_BUTTON_SIZE),
        "assets\toolbar\btn-remove.png", "移除所选固定项",
        RemovePinnedFile)
    DisplayButton := AddPanelIconButton(Panel,
        "x0 y0 w" PanelScale(PANEL_SIDE_BUTTON_SIZE)
            " h" PanelScale(PANEL_SIDE_BUTTON_SIZE),
        "assets\toolbar\btn-eye.png", "显示方式与预览选项",
        ShowDisplayMenu)
    BuildDisplayMenu()
    SettingsButton := AddPanelIconButton(Panel,
        "x0 y0 w" PanelScale(PANEL_SIDE_BUTTON_SIZE)
            " h" PanelScale(PANEL_SIDE_BUTTON_SIZE),
        "assets\toolbar\btn-setting.png", "打开设置", OpenConfig)
    WindowModeButton := AddPanelIconButton(Panel,
        "x0 y0 w" PanelScale(PANEL_SIDE_BUTTON_SIZE)
            " h" PanelScale(PANEL_SIDE_BUTTON_SIZE),
        "assets\toolbar\btn-pin-off.png", "窗口置顶：关",
        ToggleWindowMode, "assets\toolbar\btn-pin-on.png")
    ToolbarSeparators := []
    Loop 6
        ToolbarSeparators.Push(AddPanelDashedSeparator(Panel,
            "x0 y0 w" PanelScale(PANEL_SIDE_TOOLBAR_WIDTH)
                " h" Max(1, PanelScale(PANEL_SIDE_SEPARATOR_HEIGHT))))
    ; Search is a composite field: the border belongs to the full band while
    ; the borderless Edit is physically narrower than the title-only area.
    ; Long input, the caret and selection therefore cannot run under the
    ; checkbox at any DPI or panel width.
    TextBlockSearchFrame := Panel.AddText(
        ScalePanelGuiOptions(
            "x12 y42 w716 h26 Hidden +Border -Tabstop +0x04000000"), "")
    TextBlockSearchEdit := AddUiEdit(Panel,
        ScalePanelGuiOptions(
            "x16 y43 w620 h24 Hidden -Border -E0x200 +0x04000000"), "")
    TextBlockSearchEdit.OnEvent("Change", TextBlockSearchChanged)
    DllCall("user32\SendMessageW", "ptr", TextBlockSearchEdit.Hwnd,
        "uint", 0x1501, "ptr", 1,
        "wstr", "空格分隔多个关键字（AND）", "ptr")
    TextBlockSearchTitleOnlyCheck := Panel.AddCheckBox(
        ScalePanelGuiOptions(
            "x644 y43 w76 h24 Hidden +0x04000000"), "仅标题")
    TextBlockSearchTitleOnlyCheck.Value := TextBlockSearchTitleOnly ? 1 : 0
    TextBlockSearchTitleOnlyCheck.OnEvent("Click",
        TextBlockSearchTitleOnlyChanged)
    ; Pre-create the smart drop surfaces. They cover only the top navigation
    ; band; the independent right action rail remains visible.
    FolderDropAddSourceButton := Panel.AddButton(
        ScalePanelGuiOptions("x12 y0 w742 h30 Hidden -Tabstop +0x2000"),
        "+ 松开，将文件添加为来源")
    FolderDropAddSourceButton.Visible := false
    FolderDropPinnedZone := Panel.AddButton(
        ScalePanelGuiOptions("x532 y0 w222 h30 Hidden -Tabstop +0x2000"),
        "⭐ 松开，将文件加入固定项")
    FolderDropPinnedZone.Visible := false

    FileView := CreatePanelFileView()

    RecentLabel := Panel.AddText(ScalePanelGuiOptions(
        "x740 y42 w220 h22 +0x200"), "最近打开")
    RecentLabel.SetFont("s" Round(10 * PanelUiScaleFactor) " Bold")
    RecentView := Panel.AddListView(ScalePanelGuiOptions(
        "x740 y68 w220 h466 Report -Hdr -Multi"), ["文件"])
    RecentView.OnEvent("Click", FileViewClick)
    RecentView.OnEvent("DoubleClick", FileViewDoubleClickObserved)
    RecentView.OnEvent("ContextMenu", RecentContextMenu)
    RecentView.OnEvent("ItemSelect", RecentItemSelect)

    ; The native Tab border is theme-dependent and does not reach the action
    ; rail. Draw one explicit divider over the ListView top edge instead.
    ; Lighter divider per review: #b9b9b9. It overlays the selected tab
    ; bottom edge and the file area top border.
    WorkspaceBottomRule := AddPanelSolidRule(Panel,
        "x0 y0 w10 h1",
        0x00B9B9B9)
    StatusText := Panel.AddText(ScalePanelGuiOptions(
        "xm y+0 w604 h42 +0xD +0x100"), "已是最新")
    StatusText.OnEvent("Click", HandleStatusAction)
    ; Keep the count as workspace state only. It is intentionally not a
    ; footer control: long paths and status details own all remaining width.
    ItemCountText := {Text: "共0项"}
    TransferStatusText := Panel.AddText(
        ScalePanelGuiOptions("x+8 yp w84 h42 +0xD +0x100"), "↓下载")
    TransferStatusText.OnEvent("Click", OpenTransferCenter)
    Panel.OnEvent("Close", HandlePanelClose)
    Panel.OnEvent("Escape", HandlePanelEscape)
    Panel.OnEvent("Size", ResizePanel)
    ; OLE IDropTarget is registered after the panel is built. Do not also
    ; enable WM_DROPFILES: one physical drop must have exactly one owner.
    UpdateWindowModeButton()
    SyncWorkspaceControls()
    UpdateWorkspaceTypeUi()
}

CreatePanelFileView(visible := true) {
    global Panel, DropTargetObjects
    ; Multi-select is the native ListView default. In icon view this enables
    ; Ctrl-click, Shift range selection and marquee selection on blank space.
    ; Replace ListView's default two-pixel WS_EX_CLIENTEDGE with one flat
    ; border. Its top row is shared with WorkspaceBottomRule and the tab-item
    ; bottom, leaving exactly one visible separator instead of a dark/white
    ; sunken pair. Cached workspace views all use this same constructor.
    options := "xm y42 w716 h492 Icon +0x100 -E0x200 +Border"
    if !visible
        options .= " Hidden"
    view := Panel.AddListView(ScalePanelGuiOptions(options),
        ["文件", "修改时间"])
    view.OnEvent("Click", FileViewClick)
    view.OnEvent("DoubleClick", FileViewDoubleClickObserved)
    view.OnEvent("ContextMenu", FileViewContextMenu)
    view.OnEvent("ItemSelect", FileViewItemSelect)
    InstallFileViewColumnResizeTracking(view)
    ; Preserve the existing buffered/transparent ListView rendering. Group
    ; header clicks are handled by PointerInput because common controls do not
    ; expose the previously assumed LVN_GROUPHEADERCLICK notification.
    DllCall("user32\SendMessageW", "ptr", view.Hwnd, "uint", 0x1036,
        "ptr", 0x410000, "ptr", 0x410000, "ptr")
    ; The first view exists before InitDropTarget. Lazy hot views are children
    ; created later and must join the already registered OLE target explicitly.
    for targetPtr, _ in DropTargetObjects {
        RegisterDropTargetWindow(view.Hwnd, targetPtr)
        break
    }
    return view
}

ApplyFileViewGroupSpacing(hwnd) {
    global FileViewGroupTopSpacing, FileViewGroupBottomSpacing
    global FileViewGroupMetricBases
    if !hwnd
        return false

    ; LVGROUPMETRICS uses native pixels. Capture the control's themed defaults
    ; once per HWND, then add the configured DIP values without compounding on
    ; refresh or settings reload.
    if !FileViewGroupMetricBases.Has(hwnd) {
        current := Buffer(48, 0)
        NumPut("uint", 48, current, 0)
        NumPut("uint", 0x1, current, 4) ; LVGMF_BORDERSIZE
        DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x109C,
            "ptr", 0, "ptr", current.Ptr, "ptr") ; LVM_GETGROUPMETRICS
        FileViewGroupMetricBases[hwnd] := {
            Left: NumGet(current, 8, "uint"),
            Top: NumGet(current, 12, "uint"),
            Right: NumGet(current, 16, "uint"),
            Bottom: NumGet(current, 20, "uint")
        }
    }

    base := FileViewGroupMetricBases[hwnd]
    metrics := Buffer(48, 0)
    NumPut("uint", 48, metrics, 0)
    NumPut("uint", 0x1, metrics, 4) ; LVGMF_BORDERSIZE
    NumPut("uint", base.Left, metrics, 8)
    NumPut("uint", base.Top
        + PanelPhysicalScale(FileViewGroupTopSpacing, hwnd), metrics, 12)
    NumPut("uint", base.Right, metrics, 16)
    NumPut("uint", base.Bottom
        + PanelPhysicalScale(FileViewGroupBottomSpacing, hwnd), metrics, 20)
    DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x109B,
        "ptr", 0, "ptr", metrics.Ptr, "ptr") ; LVM_SETGROUPMETRICS
    return true
}

SyncWorkspaceControls(forceTabRebuild := true, updateTypeUi := true,
    updateSettings := true) {
    global WorkspaceTabs, WorkspaceTabIds, WorkspaceMoreButton
    global WorkspaceMoreMenu, WorkspaceOverflowIds
    global WORKSPACE_VISIBLE_TAB_LIMIT
    global Workspaces, ActiveWorkspaceId, SettingsController
    if IsObject(WorkspaceTabs) {
        previousTabIds := WorkspaceTabIds.Clone()
        activeIndex := 0
        for index, workspace in Workspaces {
            if StrLower(workspace.Id) = StrLower(ActiveWorkspaceId)
                activeIndex := index
        }
        visibleIndexes := ResolveWorkspaceTabIndexes(
            Workspaces.Length, activeIndex, WORKSPACE_VISIBLE_TAB_LIMIT)
        WorkspaceTabIds := []
        WorkspaceOverflowIds := []
        names := []
        selected := 1
        for index, workspace in Workspaces {
            if ArrayContainsNumber(visibleIndexes, index) {
                names.Push(workspace.Name)
                WorkspaceTabIds.Push(workspace.Id)
                if index = activeIndex
                    selected := names.Length
            } else {
                WorkspaceOverflowIds.Push(workspace.Id)
            }
        }
        membershipChanged := forceTabRebuild
            || WorkspaceTabIds.Length != previousTabIds.Length
        if !membershipChanged {
            for index, workspaceId in WorkspaceTabIds {
                if StrLower(workspaceId) != StrLower(previousTabIds[index]) {
                    membershipChanged := true
                    break
                }
            }
        }
        if membershipChanged {
            WorkspaceTabs.Delete()
            if names.Length
                WorkspaceTabs.Add(names)
            WorkspaceMoreMenu := BuildWorkspaceMoreMenu()
            WorkspaceMoreButton.Visible := WorkspaceOverflowIds.Length > 0
            ApplyWorkspaceTabPadding()
        }
        if names.Length && WorkspaceTabs.Value != selected
            WorkspaceTabs.Choose(selected)
    }
    if updateSettings && IsObject(SettingsController)
        try RefreshSettingsWorkspaceControls(SettingsController)
    if updateTypeUi
        UpdateWorkspaceTypeUi()
}

ResolveWorkspaceTabIndexes(workspaceCount, activeIndex, visibleLimit := 8) {
    result := []
    visibleCount := Min(Max(0, visibleLimit), Max(0, workspaceCount))
    Loop visibleCount
        result.Push(A_Index)
    ; Keep the active workspace represented by a real selected tab even when
    ; it was originally beyond the first eight entries.
    if activeIndex > visibleLimit && activeIndex <= workspaceCount
        && result.Length
        result[result.Length] := activeIndex
    return result
}

ArrayContainsNumber(values, needle) {
    for value in values {
        if value = needle
            return true
    }
    return false
}

BuildWorkspaceMoreMenu() {
    global WorkspaceOverflowIds
    menuObj := Menu()
    labels := Map()
    for workspaceId in WorkspaceOverflowIds {
        found := FindWorkspace(workspaceId)
        if !IsObject(found)
            continue
        label := found.Value.Name
        baseLabel := label
        suffix := 2
        while labels.Has(StrLower(label)) {
            label := baseLabel " (" suffix ")"
            suffix += 1
        }
        labels[StrLower(label)] := true
        menuObj.Add(label, SelectWorkspaceFromMoreMenu.Bind(workspaceId))
    }
    return menuObj
}

ShowWorkspaceMoreMenu(*) {
    global WorkspaceMoreButton, WorkspaceMoreMenu, WorkspaceOverflowIds
    if !IsObject(WorkspaceMoreButton) || !IsObject(WorkspaceMoreMenu)
        || !WorkspaceOverflowIds.Length
        return
    rect := Buffer(16, 0)
    if !DllCall("user32\GetWindowRect", "ptr", WorkspaceMoreButton.Hwnd,
        "ptr", rect.Ptr, "int")
        return
    previousMenuCoordMode := A_CoordModeMenu
    BeginAutoHidePause()
    try {
        CoordMode("Menu", "Screen")
        WorkspaceMoreMenu.Show(
            NumGet(rect, 0, "int"), NumGet(rect, 12, "int"))
    } finally {
        CoordMode("Menu", previousMenuCoordMode)
        EndAutoHidePause()
    }
}

SelectWorkspaceFromMoreMenu(workspaceId, *) {
    QueuePanelWorkspaceSwitch(workspaceId)
}

UpdateWorkspaceTypeUi() {
    global TextBlockSearchFrame, TextBlockSearchEdit
    global TextBlockSearchTitleOnlyCheck, TextBlockSearchTitleOnly
    global RefreshButton, PinnedDropButton
    global ClipboardPinnedButton, RemovePinnedButton, TextBlockSearchQuery
    global WorkspaceTabs, WorkspaceMoreButton, WorkspaceOverflowIds
    global PanelLayoutWidth
    textMode := IsTextWorkspace()
    if IsObject(TextBlockSearchFrame)
        TextBlockSearchFrame.Visible := textMode
    if IsObject(TextBlockSearchEdit) {
        TextBlockSearchEdit.Visible := textMode
        if !textMode {
            TextBlockSearchQuery := ""
            TextBlockSearchEdit.Value := ""
        }
    }
    if IsObject(TextBlockSearchTitleOnlyCheck) {
        TextBlockSearchTitleOnlyCheck.Visible := textMode
        if textMode
            TextBlockSearchTitleOnlyCheck.Value := TextBlockSearchTitleOnly ? 1 : 0
    }
    ApplyWorkspaceSearchNativeState(textMode)
    if IsObject(ClipboardPinnedButton) {
        ClipboardPinnedButton.Visible := true
        SetPanelIconButtonEnabled(ClipboardPinnedButton, textMode)
    }
    if IsObject(WorkspaceMoreButton)
        WorkspaceMoreButton.Visible := WorkspaceOverflowIds.Length > 0
    LayoutWorkspaceNavigation(PanelLayoutWidth)
    if IsObject(Panel) && Panel.Hwnd
        && DllCall("user32\IsWindowVisible", "ptr", Panel.Hwnd, "int")
        RequestNativeLayout()
    UpdateClipboardPinnedButton()
    RedrawPanelToolbar()
}

EnforceWorkspaceSearchVisibility() {
    global TextBlockSearchFrame, TextBlockSearchEdit
    global TextBlockSearchTitleOnlyCheck, TextBlockSearchTitleOnly
    global TextBlockSearchQuery
    global TextBlockSelectFirstPending
    if !IsObject(TextBlockSearchEdit)
        return false
    textMode := IsTextWorkspace()
    changed := TextBlockSearchEdit.Visible != textMode
    if IsObject(TextBlockSearchFrame)
        TextBlockSearchFrame.Visible := textMode
    TextBlockSearchEdit.Visible := textMode
    if IsObject(TextBlockSearchTitleOnlyCheck) {
        TextBlockSearchTitleOnlyCheck.Visible := textMode
        if textMode
            TextBlockSearchTitleOnlyCheck.Value := TextBlockSearchTitleOnly ? 1 : 0
    }
    ApplyWorkspaceSearchNativeState(textMode)
    if !textMode {
        if TextBlockSearchQuery != ""
            TextBlockSearchQuery := ""
        TextBlockSelectFirstPending := true
        if TextBlockSearchEdit.Value != ""
            TextBlockSearchEdit.Value := ""
    }
    return changed
}

ApplyWorkspaceSearchNativeState(textMode, repaintNow := false) {
    global TextBlockSearchFrame, TextBlockSearchEdit
    global TextBlockSearchTitleOnlyCheck
    controls := [TextBlockSearchFrame, TextBlockSearchEdit,
        TextBlockSearchTitleOnlyCheck]
    for control in controls {
        if !IsObject(control) || !control.Hwnd
            continue
        hwnd := control.Hwnd
        if !textMode {
            DllCall("user32\ShowWindow", "ptr", hwnd, "int", 0)
            continue
        }
        ; Retained ListView HWNDs are created later than the search controls.
        ; A fast swap can therefore leave the Edit correctly marked Visible
        ; but below a sibling native window. Restore both visibility and
        ; sibling z-order; frame -> edit -> checkbox leaves interactive parts
        ; above the shared border without moving or activating them.
        DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0,
            "int", 0, "int", 0, "int", 0, "int", 0,
            "uint", 0x0053, "int")
            ; SWP_NOSIZE | NOMOVE | NOACTIVATE | SHOWWINDOW
        DllCall("user32\ShowWindow", "ptr", hwnd, "int", 5)
        ; RDW_FRAME is important for Button-class checkboxes: without it,
        ; Windows can validate the child after its overlapping frame sibling
        ; moved while leaving only the hover-state repaint able to reveal the
        ; label. The immediate path is used only for these three fixed-size
        ; native controls, never for the potentially large ListView.
        redrawFlags := 0x0001 | 0x0004 | 0x0400
            | (repaintNow ? 0x0100 : 0)
        DllCall("user32\RedrawWindow", "ptr", hwnd,
            "ptr", 0, "ptr", 0, "uint", redrawFlags, "int")
    }
    return true
}

RedrawPanelToolbar() {
    global Panel, PANEL_TOOLBAR_HEIGHT
    if !IsObject(Panel)
        return
    hwnd := Panel.Hwnd
    if !hwnd || !DllCall("user32\IsWindowVisible", "ptr", hwnd, "int")
        return

    ; Moving and hiding sibling controls invalidates each child, but Windows
    ; does not reliably erase their former parent-background rectangles in the
    ; same event turn. That leaves old button frames visible until WM_MOUSEMOVE
    ; causes piecemeal painting. Invalidate the toolbar band on the parent and
    ; synchronously redraw every child only after the final layout is in place.
    clientRect := Buffer(16, 0)
    if !DllCall("user32\GetClientRect", "ptr", hwnd,
        "ptr", clientRect.Ptr, "int")
        return
    dpi := DllCall("user32\GetDpiForWindow", "ptr", hwnd, "uint")
    if !dpi
        dpi := A_ScreenDPI
    toolbarBottom := DllCall("kernel32\MulDiv",
        "int", PanelScale(PANEL_TOOLBAR_HEIGHT),
        "int", dpi, "int", 96, "int")
    NumPut("int", 0, clientRect, 0)
    NumPut("int", 0, clientRect, 4)
    NumPut("int", Max(0, NumGet(clientRect, 8, "int")), clientRect, 8)
    NumPut("int", Max(1, toolbarBottom), clientRect, 12)
    flags := 0x0001 | 0x0004 | 0x0080 | 0x0100
        ; RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN | RDW_UPDATENOW
    DllCall("user32\RedrawWindow", "ptr", hwnd, "ptr", clientRect.Ptr,
        "ptr", 0, "uint", flags, "int")
}

MainWorkspaceChanged(control, *) {
    global WorkspaceTabIds, ActiveWorkspaceId
    global LastWorkspaceTabMessageLagMs, LastWorkspaceTabQueuedTick
    global LastWorkspaceTabQueuedId
    index := control.Value
    if index < 1 || index > WorkspaceTabIds.Length
        return
    targetId := WorkspaceTabIds[index]
    if StrLower(targetId) = StrLower(ActiveWorkspaceId)
        return
    messageTick := DllCall("user32\GetMessageTime", "uint")
    LastWorkspaceTabMessageLagMs := messageTick
        ? ElapsedTickMilliseconds(messageTick, A_TickCount & 0xFFFFFFFF) : -1
    LastWorkspaceTabQueuedTick := A_TickCount
    LastWorkspaceTabQueuedId := targetId
    ; Native tab clicks use the same latest-target dispatcher as keyboard
    ; switching. Do not synchronously stop an inactive scanner here: process
    ; termination and IPC cleanup can take longer than the visual swap. The
    ; generation-gated post-paint maintenance owns that work instead.
    if !QueuePanelWorkspaceSwitch(targetId, 1, "main")
        SyncWorkspaceControls()
}

RequestActivateWorkspace(workspaceId, origin := "main") {
    global SettingsController
    if IsObject(SettingsController)
        return RequestSettingsWorkspaceSwitch(
            SettingsController, workspaceId, origin)
    return ActivateWorkspace(workspaceId)
}

ActivateWorkspace(workspaceId, mainHotkeyAction := 0) {
    global SettingsCommitInProgress
    if SettingsCommitInProgress
        return false
    global MainHotkeyInput
    global ActiveWorkspaceId, ActiveWorkspaceType
    global PanelVisible, StatusKind, FileView
    global LastFileWorkspaceId
    global SourceWatcherRecentDirty
    global ContentUpdateMode, CONTENT_UPDATE_ACCURACY
    global CurrentScanComplete
    global WorkspaceSwitchFastVisualCommit
    global WorkspaceViewNeedsDeferredRefresh
    global WORKSPACE_POST_PAINT_DELAY_MS
    global LastWorkspaceTabMessageLagMs, LastWorkspaceTabQueuedTick
    global LastWorkspaceTabQueuedId
    traceToken := MainHotkeyTraceBegin("workspace-activate")
    try {
    switchStartedTick := A_TickCount
    messageLagMs := -1
    dispatchLagMs := -1
    if StrLower(LastWorkspaceTabQueuedId) = StrLower(workspaceId) {
        messageLagMs := LastWorkspaceTabMessageLagMs
        dispatchLagMs := ElapsedTickMilliseconds(
            LastWorkspaceTabQueuedTick, switchStartedTick)
        LastWorkspaceTabQueuedId := ""
    }
    rememberMs := 0
    bindMs := 0
    viewMs := 0
    hotViewReady := false
    if IsObject(mainHotkeyAction) {
        if !MainHotkeyInput.IsCurrent(mainHotkeyAction)
            return false
    } else
        ResetMainHotkeyGesture(0, "manual-activation")
    found := FindWorkspace(workspaceId)
    if !IsObject(found)
        return false
    if StrLower(workspaceId) = StrLower(ActiveWorkspaceId) {
        SyncWorkspaceControls()
        return true
    }
    previousWorkspaceId := ActiveWorkspaceId
    previousCritical := A_IsCritical
    switchError := 0
    recoveredPreviousView := false
    Critical("On")
    try {
    PreviewSuppress("workspace", false)
    ResetActiveDropSession(true)
    previousWorkspaceType := ActiveWorkspaceType
    phaseTick := A_TickCount
    RememberActiveWorkspaceFileView()
    ClearTextBlockSearch(false)
    rememberMs := ElapsedTickMilliseconds(phaseTick, A_TickCount)
    phaseTick := A_TickCount
    if !BindRuntimeWorkspace(found.Value)
        throw Error("无法绑定目标工作区运行时状态。")
    bindMs := ElapsedTickMilliseconds(phaseTick, A_TickCount)
    StatusKind := "default"
    ; A workspace switch changes several sibling controls and may also rebuild
    ; the native ListView. Always finish it as one visual transaction: even if
    ; rendering raises, the finally block restores the active view geometry,
    ; search visibility and right-rail paint instead of leaving a half-switched
    ; blank panel on screen.
    phaseTick := A_TickCount
    try {
        hotViewReady := ActivateWorkspaceFileView()
        if !hotViewReady {
            ; A retained native view must be offered before any SQLite/INI
            ; access. Disk cache latency is unbounded on a busy or sleeping
            ; volume and must never sit between the selected Tab and its frame.
            if !ScanResultLoaded
                LoadDiskScanCache()
            PopulatePanel()
        }
    } finally {
        EnforceWorkspaceSearchVisibility()
        workspaceTypeChanged := ParseWorkspaceType(previousWorkspaceType)
            != ParseWorkspaceType(ActiveWorkspaceType)
        WorkspaceSwitchFastVisualCommit := hotViewReady
            && !workspaceTypeChanged
        CommitWorkspaceSwitchVisuals()
    }
    viewMs := ElapsedTickMilliseconds(phaseTick, A_TickCount)
    if PanelVisible && IsObject(FileView) {
        if IsTextWorkspace()
            RestoreTextBlockSearchFocus()
        else
            FileView.Focus()
    }
    } catch as err {
        switchError := err
        recoveredPreviousView := RecoverPreviousWorkspaceAfterSwitchFailure(
            previousWorkspaceId)
    } finally {
        try {
            ; Binding and rollback do not update recent Files. Only a
            ; successful activation result is allowed to commit the memory.
            RememberSuccessfulFileWorkspace(found.Value,
                !IsObject(switchError))
            if !IsObject(switchError) {
                ScheduleActiveWorkspacePersistence(
                    ActiveWorkspaceId, LastFileWorkspaceId)
            }
        } finally {
            Critical(previousCritical)
        }
        ; Hot-view hits swap the native ListView HWND without PopulatePanel(),
        ; so preview identity must advance on every workspace transition.
        PreviewInvalidateList("workspace")
        PreviewRecoverAfterInteraction()
    }
    if IsObject(switchError) {
        totalMs := ElapsedTickMilliseconds(switchStartedTick, A_TickCount)
        QueueWorkspacePerformanceTrace("switch",
            "workspace=" workspaceId "`thot=0`terror=1"
            . "`tmessageLagMs=" messageLagMs
            . "`tdispatchMs=" dispatchLagMs
            . "`trememberMs=" rememberMs "`tbindMs=" bindMs
            . "`tviewMs=" viewMs "`ttotalMs=" totalMs)
        RecordWorkspaceSwitchFailure(workspaceId, switchError,
            recoveredPreviousView)
        try SetUserStatus(recoveredPreviousView
            ? "工作区切换未完成，已恢复上一个完整视图"
            : "工作区切换失败，请重试")
        return false
    }
    ; Recent/sidebar maintenance and source reconciliation are not required to
    ; expose an already-rendered hot view.  Queue them after returning to the
    ; message loop so a burst of clicks can commit the next target first.
    QueueWorkspaceActivationMaintenance(ActiveWorkspaceId,
        PanelVisible ? WORKSPACE_POST_PAINT_DELAY_MS
            : MainHotkeyDoubleTolerance() + 40,
        WorkspaceViewNeedsDeferredRefresh)
    totalMs := ElapsedTickMilliseconds(switchStartedTick, A_TickCount)
    MainHotkeyTraceMark("workspace-switch-result",
        "hot=" (hotViewReady ? 1 : 0)
        . ";remember_ms=" rememberMs ";bind_ms=" bindMs
        . ";view_ms=" viewMs ";total_ms=" totalMs)
    if !hotViewReady || totalMs >= 32 || messageLagMs >= 32
        QueueWorkspacePerformanceTrace("switch",
            "workspace=" workspaceId "`thot=" (hotViewReady ? 1 : 0)
            . "`terror=0`tmessageLagMs=" messageLagMs
            . "`tdispatchMs=" dispatchLagMs
            . "`trememberMs=" rememberMs "`tbindMs=" bindMs
            . "`tviewMs=" viewMs "`ttotalMs=" totalMs)
    return true
    } finally MainHotkeyTraceEnd(traceToken)
}

RecoverPreviousWorkspaceAfterSwitchFailure(previousWorkspaceId) {
    global ActiveWorkspaceId, WorkspaceSwitchRecoveryActive
    global WorkspaceSwitchFastVisualCommit
    if WorkspaceSwitchRecoveryActive || previousWorkspaceId = ""
        return false
    found := FindWorkspace(previousWorkspaceId)
    if !IsObject(found)
        return false
    WorkspaceSwitchRecoveryActive := true
    try {
        if StrLower(ActiveWorkspaceId) != StrLower(previousWorkspaceId)
            && !BindRuntimeWorkspace(found.Value)
            return false
        ; This is the exact frame that was visible immediately before the
        ; failed switch. It is safe to restore even if it represented an
        ; in-progress scan; all row maps and its HWND were saved together.
        if !ActivateWorkspaceFileView()
            return false
        EnforceWorkspaceSearchVisibility()
        WorkspaceSwitchFastVisualCommit := true
        return CommitWorkspaceSwitchVisuals()
    } catch {
        return false
    } finally {
        WorkspaceSwitchRecoveryActive := false
    }
}

RecordWorkspaceSwitchFailure(workspaceId, err, recovered) {
    global DataRootDir
    try {
        line := FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss")
            . "`tworkspace=" workspaceId
            . "`trecovered=" (recovered ? 1 : 0)
            . "`t" err.Message
            . "`t" err.What ":" err.Line "`r`n"
        FileAppend(line, DataRootDir "\workspace-switch-errors.log", "UTF-8")
    }
}

QueueWorkspacePerformanceTrace(kind, detail) {
    global WORKSPACE_PERFORMANCE_LOG_ENABLED
    global WorkspacePerformanceLogQueue, WorkspacePerformanceLogScheduled
    if !WORKSPACE_PERFORMANCE_LOG_ENABLED
        return false
    line := FormatTime(A_Now, "yyyy-MM-dd HH:mm:ss")
        . "`t" kind "`t" detail "`r`n"
    WorkspacePerformanceLogQueue.Push(line)
    while WorkspacePerformanceLogQueue.Length > 64
        WorkspacePerformanceLogQueue.RemoveAt(1)
    if !WorkspacePerformanceLogScheduled {
        WorkspacePerformanceLogScheduled := true
        SetTimer(FlushWorkspacePerformanceTrace, -400)
    }
    return true
}

FlushWorkspacePerformanceTrace(force := false) {
    global WORKSPACE_PERFORMANCE_LOG_ENABLED
    global WorkspacePerformanceLogQueue, WorkspacePerformanceLogScheduled
    global DataRootDir, PanelVisible
    WorkspacePerformanceLogScheduled := false
    if !WORKSPACE_PERFORMANCE_LOG_ENABLED {
        WorkspacePerformanceLogQueue := []
        return false
    }
    if !WorkspacePerformanceLogQueue.Length
        return
    if PanelVisible && !force {
        WorkspacePerformanceLogScheduled := true
        SetTimer(FlushWorkspacePerformanceTrace, -750)
        return
    }
    payload := ""
    for line in WorkspacePerformanceLogQueue
        payload .= line
    WorkspacePerformanceLogQueue := []
    try {
        logPath := DataRootDir "\workspace-performance.log"
        if FileExist(logPath) && FileGetSize(logPath) > 524288 {
            try FileDelete(logPath ".previous")
            FileMove(logPath, logPath ".previous", 1)
        }
        FileAppend(payload, logPath, "UTF-8")
    }
}

QueueWorkspaceActivationMaintenance(workspaceId, delayMs := 1,
    refreshPresentedView := false) {
    global WorkspaceActivationMaintenanceGeneration
    global WorkspaceActivationMaintenanceWorkspaceId
    global WORKSPACE_VIEW_REFRESH_DELAY_MS
    generation := ++WorkspaceActivationMaintenanceGeneration
    WorkspaceActivationMaintenanceWorkspaceId := workspaceId
    SetTimer(FinishWorkspaceActivation.Bind(workspaceId, generation),
        -Max(1, delayMs))
    if refreshPresentedView
        SetTimer(RefreshPresentedWorkspaceView.Bind(workspaceId, generation),
            -Max(WORKSPACE_VIEW_REFRESH_DELAY_MS, delayMs))
    return true
}

FinishWorkspaceActivation(workspaceId, generation) {
    global ActiveWorkspaceId, WorkspaceActivationMaintenanceGeneration
    global WorkspaceActivationMaintenanceWorkspaceId
    global ScanResultLoaded, CurrentScanComplete, ContentUpdateMode
    global CONTENT_UPDATE_ACCURACY, ShowRecentSidebar, SourceWatcherRecentDirty
    global WORKSPACE_SCAN_START_DELAY_MS
    traceToken := MainHotkeyTraceBegin("workspace-maintenance")
    try {
    if generation != WorkspaceActivationMaintenanceGeneration
        return false
    if StrLower(workspaceId) != StrLower(WorkspaceActivationMaintenanceWorkspaceId)
        return false
    if StrLower(workspaceId) != StrLower(ActiveWorkspaceId)
        return false

    try {
        ; A hot view normally restores its matching scan object directly. This
        ; disk fallback is therefore cold-only and still runs after first paint.
        if !ScanResultLoaded
            LoadDiskScanCache()
        ; Worker cancellation can close a process and recursively clean its IPC
        ; directory. Keep it behind the already-painted target ListView.
        CancelStaleWorkspaceWorker()
        PopulateRecentSidebar()
        ReconcileSourceWatchers()
        refreshKeys := GetWorkspaceRefreshSourceKeys(ActiveWorkspaceId, true)
        needsFullScan := !ScanResultLoaded || !CurrentScanComplete
            || ContentUpdateMode = CONTENT_UPDATE_ACCURACY
        includeRecent := ShowRecentSidebar && (!ScanResultLoaded
            || SourceWatcherRecentDirty)
        if needsFullScan || refreshKeys.Count || includeRecent
            SetTimer(StartWorkspaceActivationScan.Bind(workspaceId,
                generation, refreshKeys, needsFullScan, includeRecent),
                -WORKSPACE_SCAN_START_DELAY_MS)
        return true
    } catch as err {
        ; This callback runs from a timer. Keep the already-presented workspace
        ; interactive and report failure without an AHK exception dialog.
        RecordWorkspaceSwitchFailure(workspaceId, err, true)
        try SetUserStatus("内容已显示，后台刷新失败；可点击刷新重试")
        return false
    }
    } finally MainHotkeyTraceEnd(traceToken)
}

StartWorkspaceActivationScan(workspaceId, generation, refreshKeys,
    needsFullScan, includeRecent) {
    global ActiveWorkspaceId, WorkspaceActivationMaintenanceGeneration
    global WorkspaceActivationMaintenanceWorkspaceId
    if generation != WorkspaceActivationMaintenanceGeneration
        || StrLower(workspaceId)
            != StrLower(WorkspaceActivationMaintenanceWorkspaceId)
        || StrLower(workspaceId) != StrLower(ActiveWorkspaceId)
        return false
    try {
        if needsFullScan
            return StartBackgroundScan(0, "workspace", includeRecent)
        if refreshKeys.Count || includeRecent
            return StartBackgroundScan(refreshKeys, "workspace", includeRecent)
        return true
    } catch as err {
        RecordWorkspaceSwitchFailure(workspaceId, err, true)
        try SetUserStatus("内容已显示，后台刷新失败；可点击刷新重试")
        return false
    }
}

RefreshPresentedWorkspaceView(workspaceId, generation) {
    global ActiveWorkspaceId, WorkspaceActivationMaintenanceGeneration
    global WorkspaceActivationMaintenanceWorkspaceId
    global CurrentScanComplete, CurrentScanRevision
    global PanelRenderedScanRevision, PanelVisible
    if generation != WorkspaceActivationMaintenanceGeneration
        return false
    if StrLower(workspaceId)
        != StrLower(WorkspaceActivationMaintenanceWorkspaceId)
        || StrLower(workspaceId) != StrLower(ActiveWorkspaceId)
        || !PanelVisible
        return false
    if !CurrentScanComplete
        || PanelRenderedScanRevision = CurrentScanRevision
        return false
    ; The cached frame remains fully interactive because its row maps and
    ; HWND were restored together. Rebuild only after that frame has painted;
    ; rapid A -> B -> C input invalidates this callback by generation.
    try return PopulatePanel()
    catch {
        return false
    }
}

CaptureRenderedPinnedViewState(itemPaths, itemOpenContexts,
    workspaceId) {
    paths := []
    ownerValid := true
    row := 1
    while itemPaths.Has(row) && itemOpenContexts.Has(row) {
        context := itemOpenContexts[row]
        if !IsObject(context) || !HasProp(context, "Area")
            || context.Area != "Pinned"
            break
        if !HasProp(context, "WorkspaceId")
            || StrLower(context.WorkspaceId) != StrLower(workspaceId)
            ownerValid := false
        paths.Push(itemPaths[row])
        row += 1
    }
    return {
        Paths: paths,
        Signature: JoinNormalizedPaths(paths),
        OwnerValid: ownerValid
    }
}

CachedPinnedViewMatchesActiveWorkspace(state) {
    global ActiveWorkspaceType, ActiveWorkspaceId, PinnedPaths
    global WORKSPACE_TYPE_TEXT
    if !IsObject(state)
        || !HasProp(state, "RenderedPinnedPaths")
        || !HasProp(state, "RenderedPinnedSignature")
        || !HasProp(state, "RenderedPinnedOwnerValid")
        || !state.RenderedPinnedOwnerValid
        return false

    ; File workspaces show the persisted fixed list verbatim, so sequence and
    ; count must match exactly. Text workspaces may hide fixed rows under the
    ; active search query; their underlying full PinnedSignature is already
    ; checked separately, so only ownership/subset validity is required here.
    if ParseWorkspaceType(ActiveWorkspaceType) != WORKSPACE_TYPE_TEXT
        return state.RenderedPinnedSignature
            = JoinNormalizedPaths(PinnedPaths)

    for path in state.RenderedPinnedPaths {
        if !ArrayContainsPath(PinnedPaths, path)
            return false
    }
    return true
}

NativeListRowGroupId(listHwnd, zeroBasedRow) {
    itemSize := A_PtrSize = 8 ? 88 : 60
    groupOffset := A_PtrSize = 8 ? 52 : 40
    item := Buffer(itemSize, 0)
    NumPut("uint", 0x100, item, 0) ; LVIF_GROUPID
    NumPut("int", zeroBasedRow, item, 4)
    ok := DllCall("user32\SendMessageW", "ptr", listHwnd,
        "uint", 0x104B, "ptr", 0, "ptr", item.Ptr, "ptr") ; LVM_GETITEMW
    return ok ? NumGet(item, groupOffset, "int") : -2147483648
}

CachedNativePinnedGroupMatchesState(state) {
    if !IsObject(state) || !HasProp(state, "Control")
        || !IsObject(state.Control) || !state.Control.Hwnd
        || !HasProp(state, "RenderedPinnedPaths")
        return false
    hwnd := state.Control.Hwnd
    if !DllCall("user32\IsWindow", "ptr", hwnd, "int")
        return false
    expected := state.RenderedPinnedPaths.Length
    total := DllCall("user32\SendMessageW", "ptr", hwnd,
        "uint", 0x1004, "ptr", 0, "ptr", 0, "ptr") ; LVM_GETITEMCOUNT
    if total < expected
        return false
    ; With no rendered pinned rows, group id 1 belongs to the first source.
    ; Treating that row as an unexpected pinned row rejected every otherwise
    ; valid hot view for the overwhelmingly common zero-pinned workspace.
    if expected = 0
        return true
    breaks := ActivePinnedVisualBreaks()
    segment := 1
    Loop expected {
        if NativeListRowGroupId(hwnd, A_Index - 1) != PinnedNativeGroupId(segment)
            return false
        if segment <= breaks.Length && A_Index = breaks[segment]
            segment += 1
    }
    ; Physical continuation groups are still part of the same logical
    ; pinned region; reject extra native pin rows or obsolete segments.
    if NativePinnedSegmentCount(hwnd) != breaks.Length + 1
        return false
    if total > expected && IsPinnedNativeGroupId(NativeListRowGroupId(hwnd, expected))
        return false
    return true
}

RememberActiveWorkspaceFileView() {
    global ActiveWorkspaceId, ActiveWorkspaceType
    global FileView, WorkspaceFileViewStates
    global ItemPaths, ItemLabels, ItemFolderPaths, ItemKinds, ItemOpenContexts
    global GroupFolderPaths, GroupDropTargets, SelectedFilePaths
    global ThumbnailImageList, ThumbnailImageListEdge, ThumbnailIconCache
    global ThumbnailEnhanceQueue, ThumbnailEnhanceGeneration
    global PanelRenderSignature, PanelRenderedWorkspaceId
    global PanelRenderedScanComplete
    global TextBlockSearchIndex, TextBlockSearchQueue, TextBlockSearchQuery
    global TextBlockSelectFirstPending, ItemCountText, StatusText, StatusKind
    global CurrentScanResult, CurrentConfigFingerprint, PinnedPaths
    global ViewMode, ThumbnailSize, PanelRenderedScanRevision
    global SaveDialogTaskLinksVisible
    if ActiveWorkspaceId = "" || !IsObject(FileView)
        return false
    SetTimer(EnhanceNextThumbnail, 0)
    SetTimer(BuildNextTextBlockSearchIndex, 0)
    renderedPinned := CaptureRenderedPinnedViewState(
        ItemPaths, ItemOpenContexts, ActiveWorkspaceId)
    WorkspaceFileViewStates[StrLower(ActiveWorkspaceId)] := {
        WorkspaceId: ActiveWorkspaceId,
        WorkspaceType: ActiveWorkspaceType,
        Control: FileView,
        ItemPaths: ItemPaths,
        ItemLabels: ItemLabels,
        ItemFolderPaths: ItemFolderPaths,
        ItemKinds: ItemKinds,
        ItemOpenContexts: ItemOpenContexts,
        GroupFolderPaths: GroupFolderPaths,
        GroupDropTargets: GroupDropTargets,
        SelectedFilePaths: SelectedFilePaths,
        ImageList: ThumbnailImageList,
        ImageListEdge: ThumbnailImageListEdge,
        IconCache: ThumbnailIconCache,
        EnhanceQueue: ThumbnailEnhanceQueue,
        EnhanceGeneration: ThumbnailEnhanceGeneration,
        RenderSignature: PanelRenderSignature,
        RenderedWorkspaceId: PanelRenderedWorkspaceId,
        SearchIndex: TextBlockSearchIndex,
        SearchQueue: TextBlockSearchQueue,
        SearchQuery: TextBlockSearchQuery,
        SelectFirstPending: TextBlockSelectFirstPending,
        CountText: IsObject(ItemCountText) ? ItemCountText.Text : "",
        StatusText: IsObject(StatusText) ? StatusText.Text : "",
        StatusKind: StatusKind,
        ScanResult: CurrentScanResult,
        ConfigFingerprint: CurrentConfigFingerprint,
        ; Pin arrays are intentionally mutated in-place. Cache validity must
        ; compare their CONTENT, not their object address.
        PinnedPaths: PinnedPaths.Clone(),
        PinnedSignature: JoinNormalizedPaths(PinnedPaths),
        PinnedBreakSignature: PinnedBreakSignature(ActivePinnedBreaks()),
        RenderedPinnedPaths: renderedPinned.Paths,
        RenderedPinnedSignature: renderedPinned.Signature,
        RenderedPinnedOwnerValid: renderedPinned.OwnerValid,
        ViewMode: ViewMode,
        ThumbnailSize: ThumbnailSize,
        RenderRevision: PanelRenderedScanRevision,
        RenderedScanComplete: PanelRenderedScanComplete,
        LayoutSignature: WorkspaceFileViewLayoutSignature(),
        SaveTaskLinksVisible: SaveDialogTaskLinksVisible
    }
    return true
}

ActivateWorkspaceFileView() {
    global ActiveWorkspaceId, ActiveWorkspaceType, PanelVisible
    global FileView, WorkspaceFileViewStates
    global ItemPaths, ItemLabels, ItemFolderPaths, ItemKinds, ItemOpenContexts
    global GroupFolderPaths, GroupDropTargets, SelectedFilePaths
    global ThumbnailImageList, ThumbnailImageListEdge, ThumbnailIconCache
    global ThumbnailEnhanceQueue, ThumbnailEnhanceGeneration
    global PanelRenderSignature, PanelRenderedWorkspaceId
    global PanelRenderedScanComplete
    global TextBlockSearchIndex, TextBlockSearchQueue, TextBlockSearchQuery
    global TextBlockSelectFirstPending, TextBlockSearchEdit
    global ItemCountText, StatusText, StatusKind
    global CurrentScanResult, CurrentConfigFingerprint, PinnedPaths
    global ViewMode, ThumbnailSize, CurrentScanComplete, ScanResultLoaded
    global CurrentScanRevision, PanelRenderedScanRevision
    global WorkspaceViewNeedsDeferredRefresh
    global SaveDialogTaskLinksVisible
    global WorkspaceSwitchRecoveryActive
    traceToken := MainHotkeyTraceBegin("hot-view-activate")
    try {

    WorkspaceViewNeedsDeferredRefresh := false
    oldView := FileView
    key := StrLower(ActiveWorkspaceId)
    if WorkspaceFileViewStates.Has(key) {
        state := WorkspaceFileViewStates[key]
        ; The map owns inactive views only. Once restored, remove this entry so
        ; a later active refresh cannot leave stale maps or a destroyed image
        ; list referenced by cleanup; leaving the workspace saves it anew.
        WorkspaceFileViewStates.Delete(key)
        FileView := state.Control
        ItemPaths := state.ItemPaths
        ItemLabels := state.ItemLabels
        ItemFolderPaths := state.ItemFolderPaths
        ItemKinds := state.ItemKinds
        ItemOpenContexts := state.ItemOpenContexts
        GroupFolderPaths := state.GroupFolderPaths
        GroupDropTargets := state.GroupDropTargets
        SelectedFilePaths := state.SelectedFilePaths
        ThumbnailImageList := state.ImageList
        ThumbnailImageListEdge := state.ImageListEdge
        ThumbnailIconCache := state.IconCache
        ThumbnailEnhanceQueue := state.EnhanceQueue
        ThumbnailEnhanceGeneration := state.EnhanceGeneration
        PanelRenderSignature := state.RenderSignature
        PanelRenderedWorkspaceId := state.RenderedWorkspaceId
        PanelRenderedScanRevision := state.RenderRevision
        PanelRenderedScanComplete := HasProp(state, "RenderedScanComplete")
            ? state.RenderedScanComplete : false
        TextBlockSearchIndex := state.SearchIndex
        TextBlockSearchQueue := state.SearchQueue
        TextBlockSearchQuery := state.SearchQuery
        TextBlockSelectFirstPending := state.SelectFirstPending
        if IsObject(ItemCountText)
            ItemCountText.Text := state.CountText
        if IsObject(StatusText)
            StatusText.Text := state.StatusText
        StatusKind := state.StatusKind
    } else {
        FileView := CreatePanelFileView(false)
        ItemPaths := Map()
        ItemLabels := Map()
        ItemFolderPaths := Map()
        ItemKinds := Map()
        ItemOpenContexts := Map()
        GroupFolderPaths := Map()
        GroupDropTargets := Map()
        SelectedFilePaths := []
        ThumbnailImageList := 0
        ThumbnailImageListEdge := 0
        ThumbnailIconCache := Map()
        ThumbnailEnhanceQueue := []
        ThumbnailEnhanceGeneration += 1
        PanelRenderSignature := ""
        PanelRenderedWorkspaceId := ""
        PanelRenderedScanRevision := 0
        PanelRenderedScanComplete := false
        TextBlockSearchIndex := Map()
        TextBlockSearchQueue := []
        TextBlockSearchQuery := ""
        TextBlockSelectFirstPending := true
    }

    layoutMatches := IsSet(state)
        && HasProp(state, "LayoutSignature")
        && state.LayoutSignature = WorkspaceFileViewLayoutSignature()
    if !layoutMatches
        ApplyFileViewGroupSpacing(FileView.Hwnd)
    ; Every cached view follows the active view's current geometry. This keeps
    ; hidden views correct after the panel was resized while another tab was
    ; active, without running the full layout pipeline on the switch path.
    if IsObject(oldView) && oldView.Hwnd != FileView.Hwnd {
        oldView.GetPos(&x, &y, &width, &height)
        FileView.GetPos(&targetX, &targetY, &targetWidth, &targetHeight)
        if targetX != x || targetY != y
            || targetWidth != width || targetHeight != height
            FileView.Move(x, y, width, height)
        oldView.Visible := false
    }
    if IsObject(TextBlockSearchEdit)
        TextBlockSearchEdit.Value := TextBlockSearchQuery

    ; Presentation safety and freshness are intentionally separate. A complete
    ; frame with the exact workspace/config/layout ownership is safe to show
    ; even when an inactive scanner has published a newer revision. Its maps
    ; and native HWND move together, so all clicks remain scoped correctly;
    ; the newer rows are rebuilt by a generation-gated post-paint callback.
    presentable := IsSet(state)
        && PanelRenderSignature != ""
        && HasProp(state, "WorkspaceId")
        && StrLower(state.WorkspaceId) = StrLower(ActiveWorkspaceId)
        && HasProp(state, "WorkspaceType")
        && ParseWorkspaceType(state.WorkspaceType)
            = ParseWorkspaceType(ActiveWorkspaceType)
        && StrLower(state.RenderedWorkspaceId) = StrLower(ActiveWorkspaceId)
        && state.ConfigFingerprint = CurrentConfigFingerprint
        && HasProp(state, "PinnedSignature")
        && state.PinnedSignature = JoinNormalizedPaths(PinnedPaths)
        && HasProp(state, "PinnedBreakSignature")
        && state.PinnedBreakSignature = PinnedBreakSignature(ActivePinnedBreaks())
        && CachedPinnedViewMatchesActiveWorkspace(state)
        && CachedNativePinnedGroupMatchesState(state)
        && HasProp(state, "RenderedScanComplete")
        && (state.RenderedScanComplete || WorkspaceSwitchRecoveryActive)
        && layoutMatches
        && HasProp(state, "SaveTaskLinksVisible")
        && state.SaveTaskLinksVisible = !!PanelInvocationSelectionDialog()
        && state.SearchQuery = TextBlockSearchQuery
    if presentable && !ScanResultLoaded && IsObject(state.ScanResult) {
        ; The rendered rows were built from this exact scan object. Restoring
        ; it is an O(1) memory assignment and avoids a post-paint SQLite/INI
        ; read that could block a second rapid Tab click.
        CurrentScanResult := state.ScanResult
        ScanResultLoaded := true
        CurrentScanComplete := state.RenderedScanComplete
        CurrentScanRevision := state.RenderRevision
        RememberCurrentWorkspaceSnapshot()
    }
    hotViewCurrent := IsSet(state) && CurrentScanComplete
        && presentable
        && state.RenderRevision = CurrentScanRevision
    WorkspaceViewNeedsDeferredRefresh := presentable && !hotViewCurrent
    MainHotkeyTraceMark("hot-view-result",
        "presentable=" (presentable ? 1 : 0)
        . ";current=" (hotViewCurrent ? 1 : 0)
        . ";cached=" (IsSet(state) ? 1 : 0)
        . ";layout_match=" (layoutMatches ? 1 : 0))
    FileView.Visible := presentable
    if presentable {
        ; The cached native group tasks were validated against the current
        ; invocation above. Adopt that state in O(1) instead of calling the
        ; general updater, whose Save-dialog branch walks every source group.
        SaveDialogTaskLinksVisible := state.SaveTaskLinksVisible
        SetTimer(WatchSaveDialogGroupTaskLinks,
            SaveDialogTaskLinksVisible ? 250 : 0)
        if ThumbnailEnhanceQueue.Length
            SetTimer(EnhanceNextThumbnail, -1)
        if PanelVisible && TextBlockSearchQueue.Length
            SetTimer(BuildNextTextBlockSearchIndex, 10)
    }
    return presentable
    } finally MainHotkeyTraceEnd(traceToken)
}

WorkspaceFileViewLayoutSignature() {
    global FileView, ViewMode, ThumbnailSize
    global ThumbnailHorizontalGap, ThumbnailVerticalGap, ThumbnailTextLines
    global FileViewGroupTopSpacing, FileViewGroupBottomSpacing
    global TextBlockCardWidth, TextBlockCardHeight
    dpi := A_ScreenDPI
    if IsObject(FileView) && FileView.Hwnd {
        viewDpi := DllCall("user32\GetDpiForWindow", "ptr", FileView.Hwnd,
            "uint")
        if viewDpi
            dpi := viewDpi
    }
    return dpi "|" ViewMode "|" ThumbnailSize
        . "|" ThumbnailHorizontalGap "|" ThumbnailVerticalGap
        . "|" ThumbnailTextLines
        . "|" FileViewGroupTopSpacing "|" FileViewGroupBottomSpacing
        . "|" TextBlockCardWidth "|" TextBlockCardHeight
}

CommitWorkspaceSwitchVisuals() {
    global Panel, FileView, WorkspaceSwitchFastVisualCommit
    traceToken := MainHotkeyTraceBegin("workspace-visual-commit")
    try {
    fastCommit := WorkspaceSwitchFastVisualCommit
    ; Consume this one-shot decision immediately. An exception, a hidden-panel
    ; activation or an unrelated later call must use the full fallback.
    WorkspaceSwitchFastVisualCommit := false
    if !IsObject(Panel) || !Panel.Hwnd || !IsObject(FileView)
        return false
    panelHwnd := Panel.Hwnd
    if !DllCall("user32\IsWindowVisible", "ptr", panelHwnd, "int")
        return false

    if fastCommit {
        ; This branch stays independent of item count. In particular, avoid
        ; the full view-mode setter: label normalization rewrites every row.
        EnsureActiveWorkspaceViewMode()
        FileView.Visible := true
        DllCall("user32\RedrawWindow", "ptr", FileView.Hwnd, "ptr", 0,
            "ptr", 0, "uint", 0x0001, "int") ; RDW_INVALIDATE
        ; The retained ListView is only one child of the panel. Explicitly
        ; invalidate the constant-size chrome set as well: otherwise a native
        ; Edit/checkbox or one owner-drawn rail icon can retain a validated
        ; blank region after the HWND swap. This queues paint but never forces
        ; RDW_UPDATENOW, so Tab dispatch still returns immediately.
        InvalidateWorkspaceChromeAfterSwitch()
        ; Return to the message loop before painting. Forcing RDW_UPDATENOW
        ; here makes the Tab notification wait on ListView paint/layout.
        return true
    }

    ; PostMessage(WM_SIZE) is intentionally used by ordinary deferred layout,
    ; but it is too late for the end of a workspace switch: focus and another
    ; tab notification can arrive before that message. Send the same native
    ; notification synchronously so AHK performs its normal DPI conversion.
    clientRect := Buffer(16, 0)
    if !DllCall("user32\GetClientRect", "ptr", panelHwnd,
        "ptr", clientRect.Ptr, "int")
        return false
    clientWidth := NumGet(clientRect, 8, "int")
        - NumGet(clientRect, 0, "int")
    clientHeight := NumGet(clientRect, 12, "int")
        - NumGet(clientRect, 4, "int")
    packedSize := (clientWidth & 0xFFFF)
        | ((clientHeight & 0xFFFF) << 16)
    DllCall("user32\SendMessageW", "ptr", panelHwnd, "uint", 0x0005,
        "uptr", 0, "uptr", packedSize, "ptr") ; WM_SIZE
    ; WM_SIZE and a newly created/hot-swapped native ListView are allowed to
    ; change their internal view state independently. Reassert the product view
    ; contract after sizing: text workspaces are always card tiles, while file
    ; workspaces follow the configured thumbnail/list setting.
    ApplyViewMode()
    FileView.Visible := true
    ResetPanelIconVisualState()
    UpdateSaveDialogGroupTaskLinks()

    ; Repaint the complete sibling tree after every child has its final bounds.
    ; This covers the independent right rail as well as the top toolbar; the
    ; old toolbar-only invalidation could leave the refresh icon unpainted.
    redrawFlags := 0x0001 | 0x0004 | 0x0080 | 0x0100
        ; RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN | RDW_UPDATENOW
    DllCall("user32\RedrawWindow", "ptr", panelHwnd, "ptr", 0,
        "ptr", 0, "uint", redrawFlags, "int")
    InvalidateWorkspaceChromeAfterSwitch()
    return true
    } finally MainHotkeyTraceEnd(traceToken)
}

InvalidateWorkspaceChromeAfterSwitch() {
    global TextBlockSearchFrame, TextBlockSearchEdit
    global TextBlockSearchTitleOnlyCheck, WorkspaceBottomRule
    ; These controls are a constant-size set and paint only cached memory
    ; bitmaps/native chrome. Finish them synchronously after the retained
    ; ListView swap so no checkbox label or rail slot waits for mouse hover.
    ApplyWorkspaceSearchNativeState(IsTextWorkspace(), true)
    ResetPanelIconVisualState(true)
    if IsObject(WorkspaceBottomRule) && WorkspaceBottomRule.Hwnd
        DllCall("user32\RedrawWindow", "ptr", WorkspaceBottomRule.Hwnd,
            "ptr", 0, "ptr", 0,
            "uint", 0x0001 | 0x0004, "int")
            ; RDW_INVALIDATE | RDW_ERASE (asynchronous)
    return true
}

BindRuntimeWorkspace(workspace) {
    global ActiveWorkspaceId, ActiveWorkspaceName, ActiveWorkspaceType
    global FolderSettings, PinnedPaths, LastValidFolderSettings
    global LastValidWorkspaceId, ConfigErrors, ConfigErrorsShown
    global CurrentConfigFingerprint, CurrentScanResult, ScanResultLoaded
    global CurrentScanComplete, CurrentScanRevision
    global CurrentHiddenBySource, WorkspaceScanSnapshots
    global CacheDir, CacheFilePath
    global PanelRenderSignature, RecentRenderSignature
    traceToken := MainHotkeyTraceBegin("workspace-bind")
    try {

    if !IsObject(workspace) || workspace.Id = ""
        return false
    DeferPendingCurrentScanCacheWrite()
    RememberCurrentWorkspaceSnapshot()

    previousWorkspaceType := ActiveWorkspaceType
    ActiveWorkspaceId := workspace.Id
    ActiveWorkspaceName := workspace.Name
    ActiveWorkspaceType := workspace.Type
    FolderSettings := workspace.SourceRefs
    PinnedPaths := workspace.PinnedPaths

    ConfigErrorsShown := false
    ConfigErrors := HasProp(workspace, "RuntimeErrors")
        ? workspace.RuntimeErrors.Clone() : workspace.Errors.Clone()
    if workspace.Valid {
        LastValidFolderSettings := workspace.Sources
        LastValidWorkspaceId := workspace.Id
    } else if !LastValidFolderSettings.Length
        || StrLower(LastValidWorkspaceId) != StrLower(workspace.Id) {
        LastValidFolderSettings := workspace.Sources
        LastValidWorkspaceId := workspace.Id
    }

    CurrentConfigFingerprint := ComputeConfigFingerprint(
        LastValidFolderSettings, workspace.Id, workspace.Type,
        workspace.PinnedPaths)
    CacheFilePath := CacheDir "\workspace-"
        . HashString(StrLower(workspace.Id)) ".ini"
    CurrentHiddenBySource := Map()
    snapshotKey := StrLower(workspace.Id)
    if WorkspaceScanSnapshots.Has(snapshotKey)
        && WorkspaceScanSnapshots[snapshotKey].Fingerprint
            = CurrentConfigFingerprint {
        snapshot := WorkspaceScanSnapshots[snapshotKey]
        CurrentScanResult := snapshot.Result
        ScanResultLoaded := true
        CurrentScanComplete := HasProp(snapshot, "Complete")
            ? snapshot.Complete
            : IsScanResultStructurallyComplete(
                CurrentScanResult, LastValidFolderSettings)
        CurrentScanRevision := HasProp(snapshot, "Revision")
            ? snapshot.Revision : NextScanContentRevision()
    } else {
        CurrentScanResult := {
            Folders: [], Recent: [], HiddenCount: 0, HiddenItems: []}
        ScanResultLoaded := false
        CurrentScanComplete := false
        CurrentScanRevision := NextScanContentRevision()
    }
    PanelRenderSignature := ""
    RecentRenderSignature := ""
    typeChanged := ParseWorkspaceType(previousWorkspaceType)
        != ParseWorkspaceType(workspace.Type)
    SyncWorkspaceControls(false, typeChanged)
    return true
    } finally MainHotkeyTraceEnd(traceToken)
}

DeferPendingCurrentScanCacheWrite() {
    global ScanCacheWritePending
    global ActiveWorkspaceId, CurrentConfigFingerprint, CurrentScanResult
    if !ScanCacheWritePending || ActiveWorkspaceId = ""
        return false
    ; The existing cache timer uses active globals. Capture the old identity
    ; before rebinding, but never write a scan snapshot while the panel is
    ; visible: even deferred SQLite/INI work can delay the next Tab message.
    SetTimer(FlushPendingScanCacheWrite, 0)
    ScanCacheWritePending := false
    QueueDeferredWorkspaceSnapshotWrite(
        CurrentScanResult, ActiveWorkspaceId, CurrentConfigFingerprint)
    return true
}

QueueDeferredWorkspaceSnapshotWrite(result, workspaceId, fingerprint) {
    global DeferredWorkspaceSnapshotWrites
    if workspaceId = "" || !IsObject(result)
        return false
    snapshot := CloneScanResultForWorker(result)
    snapshot.Fingerprint := fingerprint
    snapshot.WorkspaceId := workspaceId
    DeferredWorkspaceSnapshotWrites[StrLower(workspaceId)] := {
        Result: snapshot,
        WorkspaceId: workspaceId,
        Fingerprint: fingerprint
    }
    SetTimer(FlushDeferredWorkspaceSnapshotWrites, -750)
    return true
}

FlushDeferredWorkspaceSnapshotWrites(force := false) {
    global DeferredWorkspaceSnapshotWrites, PanelVisible
    traceToken := MainHotkeyTraceBegin("snapshot-flush")
    try {
    if !DeferredWorkspaceSnapshotWrites.Count
        return true
    if InternalReorderSaveBusy() || (PanelVisible && !force) {
        SetTimer(FlushDeferredWorkspaceSnapshotWrites, -750)
        return false
    }
    pending := DeferredWorkspaceSnapshotWrites
    DeferredWorkspaceSnapshotWrites := Map()
    success := true
    for _, job in pending {
        if !WorkspaceSnapshotFingerprintCurrent(job.WorkspaceId, job.Fingerprint)
            continue
        if !WriteWorkspaceSnapshot(
            job.Result, job.WorkspaceId, job.Fingerprint)
            success := false
    }
    return success
    } finally MainHotkeyTraceEnd(traceToken)
}

CancelStaleWorkspaceWorker() {
    global WorkerRunning, WorkerWorkspaceId, ActiveWorkspaceId
    global WorkerPid, PendingRefresh, PendingFullRefresh
    global PendingScanSourceKeys, PendingIncludeRecent
    global InactiveScanJob
    global PanelVisible
    traceToken := MainHotkeyTraceBegin("worker-cancel-stale")
    try {
    if IsObject(InactiveScanJob)
        && StrLower(InactiveScanJob.WorkspaceId) = StrLower(ActiveWorkspaceId)
        CancelInactiveWorkspaceScan(false)
    if !WorkerRunning
        return
    if StrLower(WorkerWorkspaceId) = StrLower(ActiveWorkspaceId) {
        ; A previous visible Tab switch may have paused this worker in an old
        ; build. Reassert its liveness monitor whenever ownership is active.
        SetTimer(PollWorkerResult, 75)
        return
    }
    if PanelVisible {
        ; The worker is already isolated in another process. Stop polling it,
        ; but do not terminate the process or recursively delete its IPC tree
        ; while the Tab message loop is visible. The timer itself stays alive
        ; and performs only an O(1) identity check, so returning to the worker's
        ; workspace can consume its completion marker instead of getting stuck.
        SetTimer(PollWorkerResult, 75)
        return false
    }
    if WorkerPid && ProcessExist(WorkerPid)
        try ProcessClose(WorkerPid)
    FinishWorker(false)
    PendingRefresh := false
    PendingFullRefresh := false
    PendingScanSourceKeys := Map()
    PendingIncludeRecent := false
    } finally MainHotkeyTraceEnd(traceToken)
}

ScheduleActiveWorkspacePersistence(workspaceId, lastFileWorkspaceId) {
    global PendingActiveWorkspacePersistId
    global PendingLastFileWorkspacePersistId
    global ActiveWorkspacePersistAttempts
    global ACTIVE_WORKSPACE_PERSIST_DELAY_MS
    global PanelVisible
    PendingActiveWorkspacePersistId := workspaceId
    PendingLastFileWorkspacePersistId := lastFileWorkspaceId
    ActiveWorkspacePersistAttempts := 0
    SetTimer(PersistPendingActiveWorkspaceState, 0)
    if !PanelVisible
        SetTimer(PersistPendingActiveWorkspaceState,
            -ACTIVE_WORKSPACE_PERSIST_DELAY_MS)
}

PersistPendingActiveWorkspaceState(force := false, *) {
    global PendingActiveWorkspacePersistId
    global PendingLastFileWorkspacePersistId
    global ActiveWorkspacePersistAttempts
    global PanelVisible
    traceToken := MainHotkeyTraceBegin("workspace-state-save")
    try {
    workspaceId := PendingActiveWorkspacePersistId
    lastFileWorkspaceId := PendingLastFileWorkspacePersistId
    if workspaceId = ""
        return true
    if PanelVisible && !force
        return false
    try AtomicConfigEdit(
        WriteActiveWorkspaceState.Bind(workspaceId, lastFileWorkspaceId))
    catch {
        ActiveWorkspacePersistAttempts += 1
        if ActiveWorkspacePersistAttempts < 2
            SetTimer(PersistPendingActiveWorkspaceState, -1000)
        else
            SetBackgroundStatus("工作区已切换，状态保存失败", 3000)
        return false
    }
    if StrLower(PendingActiveWorkspacePersistId) = StrLower(workspaceId)
        && StrLower(PendingLastFileWorkspacePersistId)
            = StrLower(lastFileWorkspaceId) {
        PendingActiveWorkspacePersistId := ""
        PendingLastFileWorkspacePersistId := ""
        ActiveWorkspacePersistAttempts := 0
    }
    return true
    } finally MainHotkeyTraceEnd(traceToken)
}

FlushPendingActiveWorkspacePersistence(throwOnFailure := false) {
    global PendingActiveWorkspacePersistId
    SetTimer(PersistPendingActiveWorkspaceState, 0)
    if PendingActiveWorkspacePersistId = ""
        return true
    saved := PersistPendingActiveWorkspaceState(true)
    if !saved && throwOnFailure
        throw Error("当前工作区状态尚未写入配置文件。")
    return saved
}

WriteActiveWorkspaceState(workspaceId, lastFileWorkspaceId, tempPath) {
    phase := MainHotkeyTraceBegin("state-doc-open")
    try doc := OpenPopDropConfig(tempPath)
    finally MainHotkeyTraceEnd(phase)
    phase := MainHotkeyTraceBegin("state-doc-edit")
    try {
        doc.SetValue("Workspaces", "Active", workspaceId, 3)
        doc.SetValue("General", "LastFileWorkspaceId", lastFileWorkspaceId, 1)
    } finally MainHotkeyTraceEnd(phase)
    phase := MainHotkeyTraceBegin("state-doc-save")
    try doc.Save()
    finally MainHotkeyTraceEnd(phase)
}

ApplyWindowMode() {
    global Panel, WindowMode, PanelVisible
    global WINDOW_MODE_ALWAYS_ON_TOP, WINDOW_MODE_TEMPORARY, WINDOW_MODE_NORMAL
    global AutoHideNativeTemporaryEnabled

    if !IsObject(Panel)
        return

    switch WindowMode {
        case WINDOW_MODE_ALWAYS_ON_TOP, WINDOW_MODE_TEMPORARY:
            Panel.Opt("+AlwaysOnTop")

        case WINDOW_MODE_NORMAL:
            Panel.Opt("-AlwaysOnTop")

        default:
            Panel.Opt("+AlwaysOnTop")
    }
    PreviewApplyWindowMode()
    if QuickViewActive
        QuickPreviewYieldPanelTopmost()
    AutoHideNativeTemporaryEnabled := WindowMode = WINDOW_MODE_TEMPORARY

    if WindowMode = WINDOW_MODE_TEMPORARY && PanelVisible
        StartAutoHideWatchdog()
    else
        StopAutoHideWatchdog()
    if WindowMode != WINDOW_MODE_TEMPORARY {
        CrossGroupDropForgetPanelFocus()
        CancelAutoHideCheck()
    }
}

; ──── 临时面板自动隐藏 ────

InitAutoHideNativeWatchdog() {
    global Panel, AutoHideNativeTimerId, AutoHideNativeTimerCallback
    global AutoHideNativePanelHwnd, AUTO_HIDE_NATIVE_HIDDEN_MESSAGE
    if AutoHideNativeTimerId || !IsObject(Panel)
        return !!AutoHideNativeTimerId
    AutoHideNativePanelHwnd := Panel.Hwnd
    OnMessage(AUTO_HIDE_NATIVE_HIDDEN_MESSAGE, AutoHideNativeHidden)
    AutoHideNativeTimerCallback := CallbackCreate(
        AutoHideNativeTimerProc, "Fast", 4)
    ; A Win32 TimerProc remains installed for the process lifetime. Unlike
    ; AHK SetTimer it is never stopped when the panel hides, so a corrupt
    ; PanelVisible flag or a terminated AHK timer cannot disable this guard.
    AutoHideNativeTimerId := DllCall("user32\SetTimer",
        "ptr", 0, "uptr", 0, "uint", 100,
        "ptr", AutoHideNativeTimerCallback, "uptr")
    return !!AutoHideNativeTimerId
}

CleanupAutoHideNativeWatchdog() {
    global AutoHideNativeTimerId, AutoHideNativeTimerCallback
    global AutoHideNativePanelHwnd, AUTO_HIDE_NATIVE_HIDDEN_MESSAGE
    if AutoHideNativeTimerId
        DllCall("user32\KillTimer", "ptr", 0,
            "uptr", AutoHideNativeTimerId, "int")
    AutoHideNativeTimerId := 0
    OnMessage(AUTO_HIDE_NATIVE_HIDDEN_MESSAGE, AutoHideNativeHidden, 0)
    if AutoHideNativeTimerCallback
        CallbackFree(AutoHideNativeTimerCallback)
    AutoHideNativeTimerCallback := 0
    AutoHideNativePanelHwnd := 0
}

AutoHideNativeTimerProc(hwnd, message, timerId, tick) {
    global AutoHideNativePanelHwnd, AutoHideNativeTemporaryEnabled
    global AutoHideNativeShownTick
    global AUTO_HIDE_NATIVE_HIDDEN_MESSAGE
    panelHwnd := AutoHideNativePanelHwnd
    if !AutoHideNativeTemporaryEnabled || !panelHwnd
        || !DllCall("user32\IsWindowVisible", "ptr", panelHwnd, "int")
        return
    if AutoHideNativeShownTick
        && ElapsedTickMilliseconds(AutoHideNativeShownTick, tick) < 300
        return
    ; Mouse-up precedes IDropTarget::Drop. The source application is still
    ; foreground while PopDrop reads IDataObject and saves the payload, so
    ; foreground ownership alone is not evidence that the user left.
    if IncomingDropProtectsAutoHide(tick)
        return
    foreground := DllCall("user32\GetForegroundWindow", "ptr")
    if !foreground || foreground = panelHwnd
        return
    if CrossGroupDropProtectsAutoHide(foreground)
        return
    if QuickPreviewNativeProtectsAutoHide(foreground, tick)
        return
    ; Same-process popups and any window explicitly owned by the panel are
    ; legitimate menus/dialogs, not evidence that the user left PopDrop.
    processId := 0
    DllCall("user32\GetWindowThreadProcessId", "ptr", foreground,
        "uint*", &processId, "uint")
    if processId = DllCall("kernel32\GetCurrentProcessId", "uint")
        return
    owner := foreground
    Loop 16 {
        owner := DllCall("user32\GetWindow", "ptr", owner,
            "uint", 4, "ptr") ; GW_OWNER
        if !owner
            break
        if owner = panelHwnd
            return
    }
    ; Do not tear down the drag source/target while a physical gesture is in
    ; progress. The next 100 ms tick after release makes the final decision.
    if (DllCall("user32\GetAsyncKeyState", "int", 1, "short") & 0x8000)
        || (DllCall("user32\GetAsyncKeyState", "int", 2, "short") & 0x8000)
        || (DllCall("user32\GetAsyncKeyState", "int", 4, "short") & 0x8000)
        return
    ; Hide the real HWND first. Internal cleanup is deliberately a second
    ; phase, so the user's visible result does not depend on any AHK state.
    CrossGroupDropTraceFocus("hide-native-timer", foreground)
    DllCall("user32\ShowWindow", "ptr", panelHwnd, "int", 0)
    DllCall("user32\PostMessageW", "ptr", A_ScriptHwnd,
        "uint", AUTO_HIDE_NATIVE_HIDDEN_MESSAGE,
        "ptr", foreground, "ptr", 0, "int")
}

AutoHideNativeHidden(wParam, lParam, msg, hwnd) {
    global Panel, PanelVisible
    if !IsObject(Panel)
        return
    ; The native timer hides first and posts cleanup second. A hotkey may show
    ; the same HWND again before this queued message is dispatched; never let
    ; that stale cleanup tear down the new visible session.
    if Panel.Hwnd && DllCall("user32\IsWindowVisible",
        "ptr", Panel.Hwnd, "int")
        return
    ; Synchronize AHK-owned preview, drag and selection state after the native
    ; guard has already made the panel invisible.
    CrossGroupDropTraceFocus("hide-native-cleanup", wParam)
    if PanelVisible
        HidePanel()
    else {
        CancelAutoHideCheck()
        StopAutoHideWatchdog()
        PreviewPanelHidden()
    }
}

InitAutoHideForegroundHook() {
    global AutoHideForegroundHook, AutoHideForegroundCallback
    global AUTO_HIDE_FOREGROUND_MESSAGE
    if AutoHideForegroundHook
        return true
    OnMessage(AUTO_HIDE_FOREGROUND_MESSAGE,
        AutoHideExternalForegroundChanged)
    if !AutoHideForegroundCallback
        AutoHideForegroundCallback := CallbackCreate(
            AutoHideForegroundWinEvent, "Fast", 7)
    ; EVENT_SYSTEM_FOREGROUND, WINEVENT_OUTOFCONTEXT | SKIPOWNPROCESS.
    ; This receives a signal for a real switch to another application even
    ; when WM_ACTIVATE was swallowed by OLE, a menu loop or rapid hotkey work.
    AutoHideForegroundHook := DllCall("user32\SetWinEventHook",
        "uint", 0x0003, "uint", 0x0003, "ptr", 0,
        "ptr", AutoHideForegroundCallback, "uint", 0, "uint", 0,
        "uint", 0x0000 | 0x0002, "ptr")
    return !!AutoHideForegroundHook
}

CleanupAutoHideForegroundHook() {
    global AutoHideForegroundHook, AutoHideForegroundCallback
    global AUTO_HIDE_FOREGROUND_MESSAGE
    if AutoHideForegroundHook
        DllCall("user32\UnhookWinEvent",
            "ptr", AutoHideForegroundHook, "int")
    AutoHideForegroundHook := 0
    OnMessage(AUTO_HIDE_FOREGROUND_MESSAGE,
        AutoHideExternalForegroundChanged, 0)
    if AutoHideForegroundCallback
        CallbackFree(AutoHideForegroundCallback)
    AutoHideForegroundCallback := 0
}

AutoHideForegroundWinEvent(hook, event, hwnd, objectId, childId,
    eventThread, eventTime) {
    global AUTO_HIDE_FOREGROUND_MESSAGE
    if hwnd
        DllCall("user32\PostMessageW", "ptr", A_ScriptHwnd,
            "uint", AUTO_HIDE_FOREGROUND_MESSAGE,
            "ptr", hwnd, "ptr", 0, "int")
}

AutoHideExternalForegroundChanged(wParam, lParam, msg, hwnd) {
    global Panel, PanelVisible, WindowMode, WINDOW_MODE_TEMPORARY
    if WindowMode != WINDOW_MODE_TEMPORARY
        || !PanelVisible || !IsObject(Panel)
        return
    foreground := AutoHideForegroundWindow()
    if IsObject(CrossGroupDropQueue().FocusJob)
        CrossGroupDropTraceFocus("foreground-event", foreground)
    if !foreground || foreground = Panel.Hwnd
        || IsOwnedByPanel(foreground)
        return
    if CrossGroupDropProtectsAutoHide(foreground)
        return
    if QuickPreviewSessionOwnsWindow(foreground) {
        StartAutoHideWatchdog()
        return
    }
    CancelFilePointerGesture()
    ; Repair a watchdog that an earlier hide/drag race may have stopped, then
    ; independently queue the decisive foreground check.
    StartAutoHideWatchdog()
    ScheduleAutoHideCheck(30)
}

AutoHideForegroundWindow() {
    return DllCall("user32\GetForegroundWindow", "ptr")
}

PanelActivationChanged(wParam, lParam, msg, hwnd) {
    global Panel, WindowMode
    global WINDOW_MODE_TEMPORARY

    if !IsSet(Panel) || !IsObject(Panel) || hwnd != Panel.Hwnd
        return

    activationState := wParam & 0xFFFF
    if IsObject(CrossGroupDropQueue().FocusJob)
        CrossGroupDropTraceFocus(activationState ? "panel-activated" : "panel-deactivated")
    if activationState != 0 {
        ; A native ListView can return from an external preview with its view
        ; style reset to icon mode. Correct it after activation completes even
        ; when keyboard focus remains in the search Edit.
        SetTimer(EnsureActiveTextBlockCardView.Bind(true), -1)
        return
    }

    if WindowMode != WINDOW_MODE_TEMPORARY
        return

    ; WA_INACTIVE = 0
    CancelFilePointerGesture()
    ScheduleAutoHideCheck(150)
}

ScheduleAutoHideCheck(delayMs := 150) {
    global WindowMode, PanelVisible
    global WINDOW_MODE_TEMPORARY

    if WindowMode != WINDOW_MODE_TEMPORARY || !PanelVisible
        return

    SetTimer(TryAutoHidePanel, -Abs(delayMs))
}

CancelAutoHideCheck() {
    SetTimer(TryAutoHidePanel, 0)
}

StartAutoHideWatchdog() {
    SetTimer(AutoHideWatchdog, 100)
}

StopAutoHideWatchdog() {
    SetTimer(AutoHideWatchdog, 0)
}

AutoHideWatchdog() {
    global Panel, PanelVisible, WindowMode, WINDOW_MODE_TEMPORARY
    global CudaTextDragCapture, ActiveDropSession
    if WindowMode != WINDOW_MODE_TEMPORARY
        || !PanelVisible || !IsObject(Panel) {
        StopAutoHideWatchdog()
        return
    }

    ; Never infer OLE completion from mouse-up alone: Windows releases the
    ; button before calling IDropTarget::Drop. Only reap a genuinely abandoned
    ; hover session after its bounded dispatch lease expires.
    buttonsDown := GetKeyState("LButton", "P")
        || GetKeyState("RButton", "P") || GetKeyState("MButton", "P")
    if !buttonsDown {
        if IsObject(CudaTextDragCapture)
            try FinishCudaTextDragCapture(false)
        if IsObject(ActiveDropSession)
            && !IncomingDropProtectsAutoHide()
            try ResetActiveDropSession(true)
    }

    if IncomingDropProtectsAutoHide()
        return

    activeHwnd := AutoHideForegroundWindow()
    if activeHwnd = Panel.Hwnd
        || (activeHwnd && IsOwnedByPanel(activeHwnd))
        return
    if CrossGroupDropProtectsAutoHide(activeHwnd)
        return
    if QuickPreviewSessionOwnsWindow(activeHwnd)
        return
    ; This independent path does not rely on WM_ACTIVATE arriving. A short
    ; one-shot delay retains the existing protection for an in-progress click.
    ScheduleAutoHideCheck(60)
}

TryAutoHidePanel() {
    global Panel, PanelVisible, WindowMode, AutoHidePauseDepth
    global WINDOW_MODE_TEMPORARY, QuickViewActive, AutoHidePanelShownTick

    if WindowMode != WINDOW_MODE_TEMPORARY
        return

    if !PanelVisible || !IsObject(Panel)
        return

    if AutoHidePanelShownTick
        && ElapsedTickMilliseconds(AutoHidePanelShownTick, A_TickCount) < 300 {
        ScheduleAutoHideCheck(100)
        return
    }

    if IncomingDropProtectsAutoHide() {
        ScheduleAutoHideCheck(100)
        return
    }

    ; Check actual foreground ownership before consulting pause bookkeeping.
    ; A menu or owned dialog naturally keeps the panel alive without relying
    ; on a fragile counter.
    activeHwnd := AutoHideForegroundWindow()
    if activeHwnd = Panel.Hwnd
        return
    if activeHwnd && IsOwnedByPanel(activeHwnd)
        return
    if CrossGroupDropProtectsAutoHide(activeHwnd) {
        ScheduleAutoHideCheck(100)
        return
    }

    ; 用户可能正在点击或刚开始拖动，等待物理按键释放
    if GetKeyState("LButton", "P")
        || GetKeyState("RButton", "P")
        || GetKeyState("MButton", "P") {
        ScheduleAutoHideCheck(100)
        return
    }

    ; Only the actual external preview window may retain PopDrop. A stale
    ; QuickViewActive flag must never protect an unrelated foreground app.
    if QuickViewActive && QuickPreviewSessionOwnsWindow(activeHwnd) {
        ScheduleAutoHideCheck(100)
        return
    }
    ; A same-process menu or modal GUI can legitimately own a pause. Once a
    ; different process is truly foreground and mouse buttons are up, the
    ; user's intent to leave PopDrop is authoritative and stale bookkeeping
    ; cannot veto temporary-mode hiding.
    if AutoHidePauseDepth > 0
        && AutoHideForegroundBelongsToCurrentProcess(activeHwnd)
        && AutoHidePauseHasLiveOwner() {
        ScheduleAutoHideCheck(100)
        return
    }
    ; No live modal/drag owner remains: repair a stale counter rather than
    ; allowing it to permanently disable the product's core temporary mode.
    if AutoHidePauseDepth > 0
        AutoHidePauseDepth := 0

    CrossGroupDropTraceFocus("hide-ahk-timer", activeHwnd)
    HidePanel()
}

AutoHideForegroundBelongsToCurrentProcess(hwnd) {
    if !hwnd
        return false
    processId := 0
    DllCall("user32\GetWindowThreadProcessId", "ptr", hwnd,
        "uint*", &processId, "uint")
    return processId
        && processId = DllCall("kernel32\GetCurrentProcessId", "uint")
}

AutoHidePauseHasLiveOwner() {
    global SettingsController, SettingsDialog, SourceRemovalDialog
    global ActiveDropSession, CudaTextDragCapture, QuickViewActive
    global ActiveInternalDragContext
    global ContextMenuDispatchActive, SourceMenuDispatchActive
    return AutoHideGuiOwnerAlive(SettingsController)
        || AutoHideGuiOwnerAlive(SettingsDialog)
        || AutoHideGuiOwnerAlive(SourceRemovalDialog)
        || IsObject(ActiveDropSession)
        || IsObject(CudaTextDragCapture)
        || IsObject(ActiveInternalDragContext)
        || ContextMenuDispatchActive || SourceMenuDispatchActive
        || QuickViewActive
}

AutoHideGuiOwnerAlive(value) {
    if !IsObject(value)
        return false
    candidate := HasProp(value, "Gui") ? value.Gui : value
    if !IsObject(candidate) || !HasProp(candidate, "Hwnd")
        return false
    return candidate.Hwnd
        && DllCall("user32\IsWindow", "ptr", candidate.Hwnd, "int")
        && DllCall("user32\IsWindowVisible",
            "ptr", candidate.Hwnd, "int")
}

IsOwnedByPanel(hwnd) {
    global Panel

    if !hwnd || !IsObject(Panel)
        return false

    if hwnd = Panel.Hwnd
        return true

    static GW_OWNER := 4
    current := hwnd

    ; 设置上限，避免异常窗口关系造成无限循环
    Loop 16 {
        current := DllCall(
            "user32\GetWindow",
            "ptr", current,
            "uint", GW_OWNER,
            "ptr"
        )

        if !current
            return false

        if current = Panel.Hwnd
            return true
    }

    return false
}

; ──── 自动隐藏暂停机制 ────

BeginAutoHidePause() {
    global AutoHidePauseDepth

    AutoHidePauseDepth += 1
    CancelAutoHideCheck()
}

EndAutoHidePause() {
    global AutoHidePauseDepth

    AutoHidePauseDepth := Max(0, AutoHidePauseDepth - 1)

    if AutoHidePauseDepth = 0
        ScheduleAutoHideCheck(100)
}

BuildTrayMenu() {
    global ActiveHotkey, APP_VERSION
    if A_IsCompiled {
        TraySetIcon(A_ScriptFullPath, -555, true)
    } else {
        TraySetIcon(A_ScriptDir "\assets\tray.ico", 1, true)
    }
    A_TrayMenu.Delete()
    A_TrayMenu.Add("显示/隐藏面板（" ActiveHotkey "）", TogglePanel)
    A_TrayMenu.Add()
    A_TrayMenu.Add("设置", OpenConfig)
    A_TrayMenu.Add("高级设置", OpenConfigFile)
    A_TrayMenu.Add()
    A_TrayMenu.Add("关于 PopDrop", OpenAboutPopDrop)
    A_TrayMenu.Add()
    A_TrayMenu.Add("退出", RequestExitPopDrop)
    A_TrayMenu.Default := "显示/隐藏面板（" ActiveHotkey "）"
    A_IconTip := "PopDrop v" APP_VERSION
}

RequestExitPopDrop(*) {
    if CrossGroupDropBusy() {
        ShowPanelMsgBox("跨栏文件操作仍在进行中，请等待明确结果后退出。",
            "文件操作进行中", "Icon!")
        return
    }
    if !FlushInternalReorderSaves() {
        ShowPanelMsgBox("排序尚未可靠保存，已取消退出。"
            . "`n请打开面板，点击状态栏重试或放弃未保存顺序。",
            "无法退出", "Icon!")
        return
    }
    if PrepareExitWithTransfers()
        ExitApp()
}

; Only the current foreground application is relevant. Do not enumerate
; background windows or poll for fullscreen state. Disabled is a fast path.
ShouldSuppressFullscreenHotkey() {
    global SuppressPanelInFullscreen
    return SuppressPanelInFullscreen && IsForegroundApplicationFullscreen()
}

IsForegroundApplicationFullscreen() {
    previousCritical := A_IsCritical
    Critical("On")
    previousDpi := 0
    try {
        hwnd := DllCall("user32\GetForegroundWindow", "ptr")
        if !hwnd || !DllCall("user32\IsWindowVisible", "ptr", hwnd, "int")
            || DllCall("user32\IsIconic", "ptr", hwnd, "int")
            return false
        pid := 0
        if !DllCall("user32\GetWindowThreadProcessId", "ptr", hwnd,
            "uint*", &pid, "uint") || !pid
            || pid = DllCall("kernel32\GetCurrentProcessId", "uint")
            return false ; PopDrop's own panel and dialogs remain operable.
        windowClass := WindowClassByHwnd(hwnd)
        if windowClass = "" || windowClass = "Progman" || windowClass = "WorkerW"
            || windowClass = "Shell_TrayWnd" || windowClass = "Shell_SecondaryTrayWnd"
            return false
        style := DllCall("user32\GetWindowLongW", "ptr", hwnd, "int", -16, "uint")
        ; With an auto-hidden taskbar, a normal maximized window may cover
        ; the whole monitor. A maximized captioned window is not fullscreen.
        if (style & 0x00C00000) = 0x00C00000
            && DllCall("user32\IsZoomed", "ptr", hwnd, "int")
            return false
        cloaked := Buffer(4, 0)
        if DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd,
            "uint", 14, "ptr", cloaked.Ptr, "uint", 4, "int") = 0
            && NumGet(cloaked, 0, "uint")
            return false

        ; Per-monitor aware coordinates, including negative secondary-screen
        ; origins. Restore the original thread context before any GUI work.
        previousDpi := DllCall("user32\SetThreadDpiAwarenessContext", "ptr", -3, "ptr")
        if !previousDpi
            return false
        monitor := DllCall("user32\MonitorFromWindow", "ptr", hwnd, "uint", 0, "ptr")
        if !monitor
            return false
        info := Buffer(40, 0)
        NumPut("uint", info.Size, info)
        if !DllCall("user32\GetMonitorInfoW", "ptr", monitor, "ptr", info.Ptr, "int")
            return false
        frame := Buffer(16, 0)
        ; DWMWA_EXTENDED_FRAME_BOUNDS excludes invisible resize borders.
        if DllCall("dwmapi\DwmGetWindowAttribute", "ptr", hwnd,
            "uint", 9, "ptr", frame.Ptr, "uint", frame.Size, "int") != 0 {
            if !DllCall("user32\GetWindowRect", "ptr", hwnd, "ptr", frame.Ptr, "int")
                return false
        }
        return FullscreenBoundsCoverMonitor(frame, info)
            && DllCall("user32\GetForegroundWindow", "ptr") = hwnd
    } catch {
        ; Unavailable geometry/API or a disappearing window must not lock
        ; the user out of shortcuts.
        return false
    } finally {
        if previousDpi
            DllCall("user32\SetThreadDpiAwarenessContext", "ptr", previousDpi, "ptr")
        Critical(previousCritical)
    }
}

FullscreenBoundsCoverMonitor(frame, monitorInfo) {
    ; MONITORINFO.rcMonitor, not rcWork: a normal maximized window normally
    ; leaves the taskbar outside its visible frame.
    left := NumGet(monitorInfo, 4, "int")
    top := NumGet(monitorInfo, 8, "int")
    right := NumGet(monitorInfo, 12, "int")
    bottom := NumGet(monitorInfo, 16, "int")
    return right > left && bottom > top
        && NumGet(frame, 0, "int") <= left && NumGet(frame, 4, "int") <= top
        && NumGet(frame, 8, "int") >= right && NumGet(frame, 12, "int") >= bottom
}

InstallHotkey(newHotkey, strict := false) {
    global ActiveHotkey, ActiveHotkeyRelease, ConfiguredHotkey
    global MainHotkeyInput
    if newHotkey = ActiveHotkey
        return

    ResetMainHotkeyGesture(1, "registration-begin")
    try {
        if ActiveHotkey != ""
            try Hotkey(MainHotkeyDownName(ActiveHotkey), "Off")
        if ActiveHotkeyRelease != ""
            try Hotkey(ActiveHotkeyRelease, "Off")
        if strict {
            ActiveHotkey := ""
            ActiveHotkeyRelease := ""
        }
        try {
            ActiveHotkeyRelease := InstallMainHotkeyBindings(newHotkey,
                MainHotkeyInput, CanMainHotkeyOpenText,
                QueueMainHotkeyAction, ShouldSuppressFullscreenHotkey)
        } catch as err {
            if strict
                throw err
            ShowPanelMsgBox("快捷键配置无效：" newHotkey "`n已改用 F2。`n`n" err.Message,
                "PopDrop", "Icon!")
            newHotkey := "F2"
            ConfiguredHotkey := newHotkey
            AtomicConfigSetValue("General", "Hotkey", newHotkey)
            ActiveHotkeyRelease := InstallMainHotkeyBindings(newHotkey,
                MainHotkeyInput, CanMainHotkeyOpenText,
                QueueMainHotkeyAction, ShouldSuppressFullscreenHotkey)
        }
        ActiveHotkey := newHotkey
    } finally {
        ResetMainHotkeyGesture(-1, "registration-end")
    }
}

CanMainHotkeyOpenText() {
    global DoubleHotkeyWorkspaceId, Workspaces
    return ResolveMainHotkeyTextId(DoubleHotkeyWorkspaceId, Workspaces) != ""
}

QueueMainHotkeyAction(action) {
    global PanelShowFinishGeneration, MainHotkeyInput
    ; A hold may mature after the foreground changed. Discard the entire
    ; gesture before it can invalidate a pending panel-show completion.
    if action.Source != "Single" && ShouldSuppressFullscreenHotkey() {
        CancelMainHotkeyHoldTimer(MainHotkeyInput)
        MainHotkeyInput.Reset(MainHotkeyClock())
        return
    }
    ; A newer accepted action supersedes deferred first-show completion.
    PanelShowFinishGeneration += 1
    ScheduleMainHotkeyAction()
}

ScheduleMainHotkeyAction() {
    global MainHotkeyInput, MainHotkeyActionRunning, MAIN_HOTKEY_WAKE_MESSAGE
    if !MainHotkeyInput.Queue.Length || MainHotkeyActionRunning
        return
    ; A posted private message can wake the action runner without waiting
    ; for the next AHK timer service opportunity. Keep the original one-shot
    ; timer as a fallback even when PostMessage succeeds.
    posted := DllCall("user32\PostMessageW", "ptr", A_ScriptHwnd,
        "uint", MAIN_HOTKEY_WAKE_MESSAGE, "uptr", 0, "ptr", 0, "int")
    SetTimer(ProcessMainHotkeyAction, -1)
    MainHotkeyTraceMark("dispatch-request", "posted=" (posted ? 1 : 0))
}

WakeMainHotkeyAction(wParam, lParam, msg, hwnd) {
    if hwnd != A_ScriptHwnd
        return
    ProcessMainHotkeyAction("message")
}

MainHotkeyBackgroundPollDeferred() {
    global MainHotkeyInput, MainHotkeyActionRunning, SettingsCommitInProgress
    return SettingsCommitInProgress || MainHotkeyActionRunning
        || MainHotkeyInput.NeedsForegroundPriority(MainHotkeyClock())
}

ProcessMainHotkeyAction(wake := "timer") {
    global MainHotkeyInput, MainHotkeyActionRunning
    ; This timer's thread ends after draining the actions. Sleep(-1) below
    ; can still dispatch keyboard messages, but cannot run unrelated timers
    ; between workspace activation and the first visible frame.
    Thread("NoTimers", true)
    previousCritical := A_IsCritical
    Critical("On")
    try {
        if MainHotkeyActionRunning || !MainHotkeyInput.Queue.Length
            return
        MainHotkeyActionRunning := true
        SetTimer(ProcessMainHotkeyAction, 0)
        MainHotkeyTraceMark("dispatch-wake", "via=" wake)
    } finally {
        Critical(previousCritical)
    }
    try {
        Loop 4 {
            Critical("On")
            try action := MainHotkeyInput.Take()
            finally Critical(previousCritical)
            if !IsObject(action)
                break
            MainHotkeyTraceMark("action-start", "input_tick=" action.Tick
                . ";kind=" action.Kind ";source=" action.Source
                . ";generation=" action.Generation)
            try PresentMainHotkeyWorkspace(action)
            catch as err {
                RecordWorkspaceSwitchFailure("main-hotkey", err, false)
                MainHotkeyTraceMark("action-error", "input_tick=" action.Tick
                    . ";line=" err.Line)
                try SetUserStatus("主快捷键操作失败，请重试")
            } finally MainHotkeyTraceMark("action-end",
                "input_tick=" action.Tick ";kind=" action.Kind)
        }
    } finally {
        Critical("On")
        try {
            MainHotkeyActionRunning := false
            ScheduleMainHotkeyAction()
        } finally {
            Critical(previousCritical)
        }
    }
}

PresentMainHotkeyWorkspace(action) {
    global MainHotkeyInput, PanelVisible, ActiveWorkspaceId
    global LastFileWorkspaceId, MainHotkeyWorkspaceMode
    global DoubleHotkeyWorkspaceId, Workspaces
    previousCritical := A_IsCritical
    ; Workspace activation already has a critical native visual transaction.
    ; Extend the same protection to planning/capture and to hide, so an
    ; explicit manual switch cannot be followed by a stale half-action.
    Critical("On")
    try {
        if !MainHotkeyInput.IsCurrent(action)
            return false
        if ShouldSuppressFullscreenHotkey() {
            CancelMainHotkeyHoldTimer(MainHotkeyInput)
            MainHotkeyInput.Reset(MainHotkeyClock())
            return false
        }
        plan := ResolveMainHotkeyAction(action.Kind, PanelVisible,
            ActiveWorkspaceId, LastFileWorkspaceId,
            MainHotkeyWorkspaceMode, DoubleHotkeyWorkspaceId, Workspaces)
        MainHotkeyTraceMark("plan", "input_tick=" action.Tick
            . ";kind=" plan.Kind ";target=" plan.WorkspaceId
            . ";source=" action.Source ";generation=" action.Generation)
        if plan.Kind = "Hide" {
            ; This is part of the current gesture, not an explicit external
            ; cancellation. A released second press can still open Text.
            HidePanelCore()
            return true
        }
        if plan.Kind = "Notice" {
            if PanelVisible
                SetUserStatus("没有有效的文件工作区，请检查设置")
            else
                TrayTip("没有有效的文件工作区，请检查设置。", "PopDrop", 0x2)
            return false
        }
        if plan.Kind != "Show"
            return false
        if !PanelVisible
            CaptureTextBlockReturnTarget()
        if !ActivateMainHotkeyWorkspaceTarget(plan.WorkspaceId, action)
            return false
    } finally {
        Critical(previousCritical)
    }

    ; Drain queued input after a slow synchronous activation. The hook
    ; message timestamps retain the original press interval. Do not show
    ; or finish an obsolete Single after its Text action has been accepted.
    drainTrace := MainHotkeyTraceBegin("input-drain")
    try Sleep(-1)
    finally MainHotkeyTraceEnd(drainTrace)
    Critical("On")
    try {
        if !MainHotkeyInput.IsCurrent(action) {
            MainHotkeyTraceMark("superseded", "input_tick=" action.Tick)
            return false
        }
        if ShouldSuppressFullscreenHotkey() {
            CancelMainHotkeyHoldTimer(MainHotkeyInput)
            MainHotkeyInput.Reset(MainHotkeyClock())
            return false
        }
        finishDelay := action.Kind = "Single"
            ? MainHotkeyDoubleTolerance() + 40 : 1
        if !PanelVisible {
            if !ShowPanelInstant(finishDelay)
                return false
        } else {
            QueuePanelShowFinish(finishDelay)
            ActivatePanelWindowSafely(true)
        }
        RememberPresentedFileWorkspace()
        MainHotkeyTraceMark("action-presented", "input_tick=" action.Tick
            . ";kind=" action.Kind)
        return true
    } finally {
        Critical(previousCritical)
    }
}

ActivatePanelWindowSafely(restore := false) {
    global Panel
    CancelCacheMaintenanceOpportunity()
    if !IsObject(Panel) || !Panel.Hwnd
        return false
    hwnd := Panel.Hwnd
    if !DllCall("user32\IsWindow", "ptr", hwnd, "int")
        return false

    ; Use the HWND directly. AHK's WinActivate performs a fresh window-title
    ; lookup and throws if native auto-hide changes visibility in that small
    ; interval. These HWND operations do not throw, so display completion can
    ; continue even when Windows declines foreground activation.
    if restore && DllCall("user32\IsIconic", "ptr", hwnd, "int")
        DllCall("user32\ShowWindow", "ptr", hwnd, "int", 9) ; SW_RESTORE
    else if !DllCall("user32\IsWindowVisible", "ptr", hwnd, "int")
        DllCall("user32\ShowWindow", "ptr", hwnd, "int", 5) ; SW_SHOW
    DllCall("user32\BringWindowToTop", "ptr", hwnd, "int")
    DllCall("user32\SetForegroundWindow", "ptr", hwnd, "int")
    return true
}

ShowPanelInstant(finishDelayMs) {
    global Panel, PanelVisible, WindowWidth, WindowHeight
    global WindowMode, WINDOW_MODE_TEMPORARY, AutoHidePauseDepth
    global AutoHidePanelShownTick, AutoHideNativeShownTick
    global PanelShowFinishGeneration
    traceToken := MainHotkeyTraceBegin("show-instant")
    try {
    if !IsObject(Panel)
        return false

    ; Keep the last complete native frame visible. Configuration loading and
    ; refresh checks are deliberately moved to FinishPanelShow().
    ;
    ; The sole exception is a stale Save-dialog task link. If this invocation
    ; is ordinary, rebuild while hidden so the historical native frame is never
    ; exposed by Panel.Show().
    PrepareSaveDialogTaskLinksBeforePanelShow()
    PreviewBeginPanelSession()
    ApplyWindowMode()
    ; When the previous session ended in Text, the hidden FileView may still
    ; carry Text's search-band offset. Apply the final geometry while the
    ; window is hidden so the first visible frame is already stable.
    ResizePanel(Panel, 0, PanelScale(WindowWidth), PanelScale(WindowHeight))
    AutoHideNativeShownTick := A_TickCount
    Panel.Show("w" PanelScale(WindowWidth) " h" PanelScale(WindowHeight))
    PanelVisible := true
    MainHotkeyTraceMark("native-show-return")
    ResumeVisibleTextBlockSearchIndex()
    ; ResizePanel runs while hidden so the first frame has final geometry.
    ; Force one bounded synchronous paint after Show: Windows can otherwise
    ; preserve a validated-but-empty child slot until hover invalidates it.
    ResetPanelIconVisualState(true)
    AutoHidePauseDepth := 0
    AutoHidePanelShownTick := A_TickCount
    if WindowMode = WINDOW_MODE_TEMPORARY
        StartAutoHideWatchdog()
    QueuePanelShowFinish(finishDelayMs)
    ActivatePanelWindowSafely()
    return true
    } finally MainHotkeyTraceEnd(traceToken)
}

QueuePanelShowFinish(delayMs := 1) {
    global PanelShowFinishGeneration
    generation := ++PanelShowFinishGeneration
    SetTimer(FinishPanelShow.Bind(generation), -Max(1, delayMs))
    return true
}

FinishPanelShow(generation) {
    global MainHotkeyActionRunning, PanelShowFinishGeneration, PanelVisible
    previousCritical := A_IsCritical
    ; A queued input notification has priority over old post-show work.
    Critical("Off")
    Sleep(-1)
    Critical("On")
    try {
        if generation != PanelShowFinishGeneration || !PanelVisible
            return false
        if MainHotkeyActionRunning {
            SetTimer(FinishPanelShow.Bind(generation), -10)
            return false
        }
        MainHotkeyActionRunning := true
    } finally {
        Critical(previousCritical)
    }
    ; The same runner owns both presentation and deferred show completion.
    ; A newer Text action cannot be overwritten by a resumed old finish.
    try return FinishPanelShowCore(generation)
    finally {
        Critical("On")
        try {
            MainHotkeyActionRunning := false
            ScheduleMainHotkeyAction()
        } finally {
            Critical(previousCritical)
        }
    }
}

FinishPanelShowCore(generation) {
    global Panel, PanelVisible, ConfiguredHotkey, ActiveHotkey
    global ScanResultLoaded, StatusKind, CurrentScanComplete
    global WorkerRunning, ShowRecentSidebar
    global StatusText, PanelShowFinishGeneration
    traceToken := MainHotkeyTraceBegin("show-finish")
    try {
    if generation != PanelShowFinishGeneration || !PanelVisible
        return false

    ; Reloading an unchanged config rebuilds Tab state and synchronously
    ; redraws the toolbar, creating a deterministic flash after every summon.
    ; Internal writers keep LoadedConfigStamp current, so only a genuine
    ; external/config-file change needs the expensive reload path.
    ; A worker may have replaced config before the main thread receives its
    ; acknowledgment. Do not reload a partial/older optimistic sequence.
    configChanged := !InternalReorderSaveBusy() && ConfigFileChangedSinceLoad()
    if generation != PanelShowFinishGeneration || !PanelVisible
        return false
    if configChanged {
        if !LoadSettingsGuarded(generation)
            return false
        ApplyWindowMode()
        if ConfiguredHotkey != ActiveHotkey {
            InstallHotkey(ConfiguredHotkey)
            BuildTrayMenu()
        }
        InstallWorkspaceHotkeys()
    }
    ; F2's same-workspace fast path does not call BindRuntimeWorkspace().
    ; Reassert the runtime pin alias before deciding the retained frame is
    ; current. A mismatch clears PanelRenderSignature and is rebuilt below.
    RepairActiveWorkspacePinnedRuntimeBinding()
    if EnforceWorkspaceSearchVisibility()
        RequestNativeLayout()
    if !ScanResultLoaded
        LoadDiskScanCache()
    if !IsPanelRenderCurrent()
        PopulatePanel()
    ; A retained same-workspace frame can survive across F2 summons. Reapply
    ; the invocation-specific task links even when no ListView rebuild occurred.
    UpdateSaveDialogGroupTaskLinks()
    if !IsRecentRenderCurrent()
        PopulateRecentSidebar()
    SetTimer(UpdateSelectionStatus, 0)
    if ScanResultLoaded && !WorkerRunning {
        StatusKind := "default"
        StatusText.Text := "已是最新"
    }
    RedrawFooterTextControls()
    UpdateWindowModeButton()
    ; UpdateWindowModeButton can swap the pin bitmap after the first visible
    ; paint. Commit that state immediately together with the other rail icons.
    ResetPanelIconVisualState(true)
    CheckRefreshPolicyOnShow()
    ; StartBackgroundScan coalesces an already-active matching worker and
    ; safely replaces a stale one. Do not let a stale WorkerRunning flag block
    ; repair of an incomplete retained frame.
    if !CurrentScanComplete
        StartBackgroundScan(0, "incomplete-show", ShowRecentSidebar)
    RestoreTextBlockSearchFocus()
    SetTimer(RequestNativeLayout, -30)
    return true
    } finally MainHotkeyTraceEnd(traceToken)
}

ResetMainHotkeyGesture(suspendDelta := 0, reason := "external") {
    global MainHotkeyInput, PanelShowFinishGeneration
    previousCritical := A_IsCritical
    Critical("On")
    try {
        MainHotkeyInput.SuspendDepth += suspendDelta
        CancelMainHotkeyHoldTimer(MainHotkeyInput)
        MainHotkeyInput.Reset(MainHotkeyClock())
        MainHotkeyTraceMark("gesture-reset", "reason=" reason
            . ";generation=" MainHotkeyInput.Generation
            . ";suspended=" MainHotkeyInput.SuspendDepth)
        PanelShowFinishGeneration += 1
        SetTimer(ProcessMainHotkeyAction, 0)
    } finally {
        Critical(previousCritical)
    }
}

RepairActiveWorkspacePinnedRuntimeBinding() {
    global Workspaces, ActiveWorkspaceId, PinnedPaths
    global PanelRenderSignature

    if ActiveWorkspaceId = ""
        return false
    found := FindWorkspace(ActiveWorkspaceId, Workspaces)
    if !IsObject(found) || !IsObject(found.Value.PinnedPaths)
        return false

    authoritative := found.Value.PinnedPaths
    ; The common case is already the authoritative object. In that case
    ; comparing every path with Windows path normalization is redundant.
    if IsObject(PinnedPaths) && ObjPtr(PinnedPaths) = ObjPtr(authoritative)
        return false
    contentChanged := !IsObject(PinnedPaths)
        || !PathArraysEqual(PinnedPaths, authoritative)

    ; The active runtime should always alias the model owned by the active
    ; workspace. Internal OLE/IFileOperation is re-entrant, so repair a
    ; transient cross-workspace alias without changing either workspace model
    ; or config. Even equal-content arrays are rebound to restore the invariant.
    if !IsObject(PinnedPaths)
        || ObjPtr(PinnedPaths) != ObjPtr(authoritative)
        PinnedPaths := authoritative

    ; Only a real content mismatch requires a ListView rebuild. Pointer-only
    ; repair is invisible and keeps the normal F2 path allocation-free.
    if contentChanged
        PanelRenderSignature := ""
    return contentChanged
}

RememberSuccessfulFileWorkspace(workspace, succeeded := true) {
    global LastFileWorkspaceId
    if !succeeded || !IsValidHotkeyWorkspace(workspace, "Files")
        || LastFileWorkspaceId = workspace.Id
        return false
    LastFileWorkspaceId := workspace.Id
    return true
}

RememberPresentedFileWorkspace() {
    global ActiveWorkspaceId, LastFileWorkspaceId
    found := FindWorkspace(ActiveWorkspaceId)
    if IsObject(found) && RememberSuccessfulFileWorkspace(found.Value)
        ScheduleActiveWorkspacePersistence(
            ActiveWorkspaceId, LastFileWorkspaceId)
}

ActivateMainHotkeyWorkspaceTarget(targetId, action) {
    global ActiveWorkspaceId, PanelVisible
    if targetId = ""
        return false
    if StrLower(targetId) = StrLower(ActiveWorkspaceId) {
        ; Same-workspace F2 activation intentionally avoids a full workspace
        ; switch, but it still must restore the active workspace's runtime pin
        ; alias. A Tab switch already does this through BindRuntimeWorkspace().
        repaired := RepairActiveWorkspacePinnedRuntimeBinding()
        ; If the panel is hidden, correct the retained native frame before it
        ; becomes visible again. This only runs on an actual mismatch.
        if repaired && !PanelVisible
            PopulatePanel()
        return true
    }
    return ActivateWorkspace(targetId, action)
}

InstallWorkspaceHotkeys(strict := false) {
    global ActiveWorkspaceHotkeys, Workspaces, ConfiguredHotkey, ActiveHotkey
    global WorkspaceHotkeyPressed
    ; Workspace activation reloads config synchronously. Do not tear down and
    ; recreate the hotkey whose callback is still processing this key press.
    if WorkspaceHotkeyPressed.Count {
        if strict
            throw Error("工作区快捷键尚未释放，请释放后重试。")
        SetTimer(InstallWorkspaceHotkeysAfterRelease, -20)
        return
    }
    for hotkeyName, workspaceId in ActiveWorkspaceHotkeys {
        if StrLower(hotkeyName) != StrLower(ActiveHotkey)
            try Hotkey(hotkeyName, "Off")
    }
    ActiveWorkspaceHotkeys := Map()
    for workspace in Workspaces {
        hotkeyName := Trim(workspace.Hotkey)
        if hotkeyName = ""
            continue
        if StrLower(hotkeyName) = StrLower(ConfiguredHotkey)
            continue
        try {
            Hotkey(hotkeyName,
                HandleWorkspaceHotkey.Bind(workspace.Id, hotkeyName), "On")
            ActiveWorkspaceHotkeys[hotkeyName] := workspace.Id
        } catch as err {
            if strict
                throw err
        }
    }
}

InstallWorkspaceHotkeysAfterRelease() {
    global WorkspaceHotkeyPressed
    if WorkspaceHotkeyPressed.Count {
        SetTimer(InstallWorkspaceHotkeysAfterRelease, -20)
        return
    }
    InstallWorkspaceHotkeys()
}

HandleWorkspaceHotkey(workspaceId, hotkeyName, *) {
    global WorkspaceHotkeyPressed, WorkspaceHotkeyLastDispatch, SettingsCommitInProgress
    if SettingsCommitInProgress
        return
    key := StrLower(Trim(hotkeyName))
    baseKey := MainHotkeyBaseKey(hotkeyName)
    now := A_TickCount
    ; Also reject already-queued repeat callbacks which can run just after the
    ; physical key was released and therefore no longer satisfy GetKeyState.
    if WorkspaceHotkeyLastDispatch.Has(key)
        && ElapsedTickMilliseconds(
            WorkspaceHotkeyLastDispatch[key], now) < 350
        return
    if baseKey != "" && GetKeyState(baseKey, "P") {
        ; Auto-repeat and callbacks queued before InstallWorkspaceHotkeys()
        ; rebinds the current hotkey belong to the same physical press.
        if WorkspaceHotkeyPressed.Has(key)
            return
        WorkspaceHotkeyPressed[key] := baseKey
        SetTimer(WorkspaceHotkeyReleasePoll, 10)
    }
    WorkspaceHotkeyLastDispatch[key] := now
    ShowWorkspaceByHotkey(workspaceId)
}

WorkspaceHotkeyReleasePoll() {
    global WorkspaceHotkeyPressed
    released := []
    for hotkeyName, baseKey in WorkspaceHotkeyPressed {
        if !GetKeyState(baseKey, "P")
            released.Push(hotkeyName)
    }
    for hotkeyName in released
        WorkspaceHotkeyPressed.Delete(hotkeyName)
    if !WorkspaceHotkeyPressed.Count
        SetTimer(WorkspaceHotkeyReleasePoll, 0)
}

ShowWorkspaceByHotkey(workspaceId, *) {
    global PanelVisible, ActiveWorkspaceId, Panel
    if ShouldSuppressFullscreenHotkey()
        return false
    ResetMainHotkeyGesture(0, "workspace-hotkey")
    if !PanelVisible
        CaptureTextBlockReturnTarget()
    if StrLower(workspaceId) != StrLower(ActiveWorkspaceId)
        ActivateWorkspace(workspaceId)
    if ShouldSuppressFullscreenHotkey()
        return false
    if !PanelVisible
        ShowAndRefresh()
    else {
        ActivatePanelWindowSafely(true)
        if IsTextWorkspace()
            RestoreTextBlockSearchFocus()
    }
}

TogglePanel(*) {
    global PanelVisible, Panel, WindowMode
    global WINDOW_MODE_NORMAL

    if !PanelVisible {
        ShowAndRefresh()
        return
    }

    ; 普通窗口模式：面板被覆盖或最小化时，第一次按快捷键应恢复并带到前台
    if WindowMode = WINDOW_MODE_NORMAL
        && !WinActive("ahk_id " Panel.Hwnd) {
        ActivatePanelWindowSafely(true)
        return
    }

    HidePanel()
}

ShowAndRefresh(*) {
    global Panel, PanelVisible, ConfiguredHotkey, ActiveHotkey, WindowWidth, WindowHeight
    global ScanResultLoaded, StatusKind, AutoHidePanelShownTick
    global WindowMode, WINDOW_MODE_TEMPORARY, AutoHidePauseDepth
    global AutoHideNativeShownTick
    global CurrentScanComplete, WorkerRunning, ShowRecentSidebar
    PreviewBeginPanelSession()
    LoadSettings()
    ApplyWindowMode()
    if ConfiguredHotkey != ActiveHotkey {
        InstallHotkey(ConfiguredHotkey)
        BuildTrayMenu()
    }
    InstallWorkspaceHotkeys()
    AutoHideNativeShownTick := A_TickCount
    Panel.Show("w" PanelScale(WindowWidth) " h" PanelScale(WindowHeight))
    PanelVisible := true
    MainHotkeyTraceMark("native-show-return")
    ResumeVisibleTextBlockSearchIndex()
    ; A hidden panel has no legitimate modal/menu pause owner. Begin every
    ; visible session clean so no previous session can poison later summons.
    AutoHidePauseDepth := 0
    AutoHidePanelShownTick := A_TickCount
    if WindowMode = WINDOW_MODE_TEMPORARY
        StartAutoHideWatchdog()
    ActivatePanelWindowSafely()

    if !ScanResultLoaded
        LoadDiskScanCache()
    if !IsPanelRenderCurrent()
        PopulatePanel()
    if !IsRecentRenderCurrent()
        PopulateRecentSidebar()
    ; 清除 ListView 添加过程中可能因自动选中触发的文件路径更新
    SetTimer(UpdateSelectionStatus, 0)
    if ScanResultLoaded && !WorkerRunning {
        StatusKind := "default"
        StatusText.Text := "已是最新"
    }
    RedrawFooterTextControls()
    UpdateWindowModeButton()
    CheckRefreshPolicyOnShow()
    ; A worker may have been canceled after publishing only part of a cold
    ; scan. Reopening within the same process must actively repair it instead
    ; of waiting for the next daily/consistency calibration.
    if !CurrentScanComplete
        StartBackgroundScan(0, "incomplete-show", ShowRecentSidebar)
    RestoreTextBlockSearchFocus()
    RememberPresentedFileWorkspace()
    ; First-show stabilization pass: some workspace-dependent controls settle
    ; only after the native window is visible and populated.
    SetTimer(RequestNativeLayout, -30)
}

ApplyWindowIcon() {
    global Panel, PanelIconHandle
    ; 编译版已经使用 Ahk2Exe 嵌入的主图标。源码模式只加载一次 .ico；
    ; 旧实现每次刷新都重新 LoadImage，造成图标句柄泄漏。
    if A_IsCompiled || PanelIconHandle
        return
    iconPath := A_ScriptDir "\assets\app.ico"
    if !FileExist(iconPath)
        return
    hIcon := DllCall("LoadImageW", "ptr", 0, "str", iconPath,
        "uint", 1, "int", 0, "int", 0, "uint", 0x10, "ptr") ; IMAGE_ICON, LR_LOADFROMFILE
    if hIcon {
        PanelIconHandle := hIcon
        ; The GUI is still hidden here. AutoHotkey's SendMessage window lookup
        ; ignores hidden windows by default, so address the HWND directly.
        DllCall("user32\SendMessageW", "ptr", Panel.Hwnd,
            "uint", 0x80, "ptr", 0, "ptr", hIcon, "ptr") ; WM_SETICON, ICON_SMALL
        DllCall("user32\SendMessageW", "ptr", Panel.Hwnd,
            "uint", 0x80, "ptr", 1, "ptr", hIcon, "ptr") ; WM_SETICON, ICON_BIG
    }
}

RefreshPanel(*) {
    global ShowRecentSidebar
    StartBackgroundScan(0, "manual", ShowRecentSidebar)
}

HidePanel(*) {
    ResetMainHotkeyGesture(0, "explicit-hide")
    return HidePanelCore()
}

HidePanelCore() {
    global Panel, PanelVisible, SourceRemovalDialog, AutoHidePauseDepth
    global SaveDialogTaskLinksVisible, PanelRenderSignature
    traceToken := MainHotkeyTraceBegin("hide")
    CrossGroupDropTraceFocus("hide-core-enter")
    try {
    if AutoHideGuiOwnerAlive(SourceRemovalDialog) {
        try WinActivate("ahk_id " SourceRemovalDialog.Hwnd)
        return
    }
    ; A failed/destroyed confirmation callback must not permanently turn the
    ; panel into an unhideable topmost window.
    if IsObject(SourceRemovalDialog)
        SourceRemovalDialog := 0
    CrossGroupDropForgetPanelFocus()
    CancelFilePointerGesture()
    SetTimer(BuildNextTextBlockSearchIndex, 0)
    ResetPanelIconHover()
    CloseExternalQuickPreview(true, false)
    PreviewPanelHidden()
    CancelAutoHideCheck()
    StopAutoHideWatchdog()
    ResetActiveDropSession(true)
    SetTimer(WatchSaveDialogGroupTaskLinks, 0)
    if SaveDialogTaskLinksVisible {
        ; Do not rebuild while hidden. Make the retained frame ineligible for
        ; reuse so the next ordinary invocation recreates source groups cleanly.
        PanelRenderSignature := ""
    }
    ; Internal Shell drag/drop can re-enter the AHK message loop. Before the
    ; hidden-session scan/cache work begins, restore the one runtime alias that
    ; must always belong to ActiveWorkspaceId.
    RepairActiveWorkspacePinnedRuntimeBinding()
    Panel.Hide()
    PanelVisible := false
    MainHotkeyTraceMark("native-hide-return")
    AutoHidePauseDepth := 0
    ResetTextBlockSearchSession(false)
    ; Give a rapid reopen/double press first access to the UI thread. This
    ; grace period delays background work only, never a foreground show.
    SetTimer(RunPendingConsistencyCheckAfterHide, -750)
    SetTimer(CancelStaleWorkspaceWorker, -760)
    SetTimer(StartDeferredVisibleBackgroundScan, -770)
    SetTimer(FlushPendingScanCacheWrite, -780)
    SetTimer(FlushDeferredWorkspaceSnapshotWrites, -790)
    SetTimer(FlushWorkspacePerformanceTrace, -800)
    SetTimer(ImportNextWarmedThumbnail, -810)
    SetTimer(EnhanceNextThumbnail, -820)
    SetTimer(PersistPendingActiveWorkspaceState, -830)
    SetTimer(StartNextInactiveWorkspaceScan, -840)
    SetTimer(ScheduleCacheMaintenanceAfterHide, -850)
    } finally MainHotkeyTraceEnd(traceToken)
}

HandlePanelClose(*) {
    HidePanel()
    return true
}

HandlePanelEscape(*) {
    global EscapeHidesPanel, StatusKind
    if InternalReorderActive() {
        CancelFilePointerGesture()
        PreviewRecoverAfterInteraction()
        StatusKind := "default"
        SetBackgroundStatus("已取消排序", 1500)
        return true
    }
    if CloseExternalQuickPreview()
        return true
    if ClearTextBlockSearch()
        return true
    if EscapeHidesPanel
        HidePanel()
    return true
}

ResizePanel(guiObj, minMax, width, height) {
    global FileView, RecentLabel, RecentView, StatusText, ItemCountText
    global TransferStatusText, WorkspaceBottomRule
    global TextBlockSearchFrame, TextBlockSearchEdit
    global TextBlockSearchTitleOnlyCheck
    global ShowRecentSidebar, PanelLayoutWidth
    global PANEL_TOOLBAR_HEIGHT, PANEL_FOOTER_HEIGHT
    global PANEL_SIDE_TOOLBAR_WIDTH, PANEL_SIDE_TOOLBAR_GAP
    global PANEL_SIDE_TOOLBAR_EDGE_GAP, PANEL_CONTENT_TOP_OFFSET_PX
    global PANEL_RECENT_SIDEBAR_MIN_CONTENT_WIDTH
    traceToken := MainHotkeyTraceBegin("resize")
    try {
    if minMax = -1
        return
    PreviewSuppress("resize", true)
    PanelLayoutWidth := width
    ; Finalize the native Tab crop before measuring it for the drag overlay.
    ; The overlay must follow the real HWND geometry, including the owner-
    ; painted bottom extension and per-monitor DPI rounding.
    LayoutWorkspaceNavigation(width)
    ResizeFolderDropControls(width)
    ; Start content two physical pixels inside the cropped navigation Tab.
    ; The explicit rule, flat ListView border and tab-item bottom therefore
    ; occupy one row. The optional offset still moves the complete content
    ; band as a unit when a future theme needs manual tuning.
    contentTop := GetWorkspaceContentTop()
        + PanelPixelsToGui(PANEL_CONTENT_TOP_OFFSET_PX, guiObj.Hwnd)
    footerHeight := PanelScale(PANEL_FOOTER_HEIGHT)
    outerMargin := PanelScale(12)
    ; The rail metrics are logical DIPs. Gui.Move applies the monitor DPI, so
    ; the toolbar occupies the same real-world size at 100%, 150% and 200%.
    sideToolbarWidth := PanelScale(PANEL_SIDE_TOOLBAR_WIDTH)
    sideToolbarGap := PanelScale(PANEL_SIDE_TOOLBAR_GAP)
    sideToolbarEdgeGap := PanelScale(PANEL_SIDE_TOOLBAR_EDGE_GAP)
    contentWidth := Max(PanelScale(200),
        width - outerMargin - sideToolbarWidth - sideToolbarGap
            - sideToolbarEdgeGap)
    contentHeight := Max(PanelScale(160),
        height - contentTop - footerHeight)

    searchVisible := IsTextWorkspace()
        && IsObject(TextBlockSearchEdit) && TextBlockSearchEdit.Visible
    searchHeight := searchVisible ? PanelScale(26) : 0
    ; Text and file modes share the explicit divider's exact physical row.
    ; A mode-specific gap would separate the ListView's top edge from the
    ; divider and recreate the stacked grey/white rows at 96 DPI.
    contentTopGap := 0
    ; The search frame and the flat ListView each own a one-pixel border.
    ; Without overlap those adjacent rows look like a two-pixel black rule.
    ; Share the frame's bottom device pixel with the ListView's top border.
    searchBottomOverlap := searchVisible
        ? PanelPixelsToGui(1, guiObj.Hwnd) : 0
    fileContentTop := contentTop + searchHeight + contentTopGap
        - searchBottomOverlap
    fileContentHeight := Max(PanelScale(100),
        contentHeight - searchHeight - contentTopGap
            + searchBottomOverlap)

    LayoutSideToolbar(width, contentTop, contentHeight)
    fileRight := outerMargin + contentWidth
    ; The recent sidebar needs 280 + 12 + 190 logical pixels. Preserve the
    ; user's preference but hide only its layout when a side-docked panel is
    ; narrower; widening the panel restores it automatically.
    layoutRecentSidebar := ShowRecentSidebar
        && contentWidth >= PanelScale(PANEL_RECENT_SIDEBAR_MIN_CONTENT_WIDTH)
    if layoutRecentSidebar {
        sidebarWidth := Min(PanelScale(280),
            Max(PanelScale(190), Floor(contentWidth * 0.28)))
        contentGap := PanelScale(12)
        mainWidth := Max(PanelScale(280),
            contentWidth - sidebarWidth - contentGap)
        sidebarX := outerMargin + mainWidth + contentGap
        if searchVisible
            LayoutTextBlockSearchBand(outerMargin,
                contentTop + contentTopGap, mainWidth, searchHeight)
        FileView.Move(outerMargin, fileContentTop,
            mainWidth, fileContentHeight)
        fileRight := outerMargin + mainWidth
        RecentLabel.Move(sidebarX, fileContentTop,
            sidebarWidth, PanelScale(22))
        RecentView.Move(sidebarX, fileContentTop + PanelScale(26),
            sidebarWidth, Max(PanelScale(154),
                fileContentHeight - PanelScale(26)))
        RecentView.ModifyCol(1,
            Max(PanelScale(120), sidebarWidth - PanelScale(8)))
        RecentLabel.Visible := true
        RecentView.Visible := true
    } else {
        if searchVisible
            LayoutTextBlockSearchBand(outerMargin,
                contentTop + contentTopGap, contentWidth, searchHeight)
        FileView.Move(outerMargin, fileContentTop,
            contentWidth, fileContentHeight)
        RecentLabel.Visible := false
        RecentView.Visible := false
    }

    LayoutWorkspaceBottomRule(outerMargin, fileRight - outerMargin, contentTop)


    ; Keep the transfer affordance inside the file region. Its right edge is
    ; exactly the same as FileView's right edge, never under the icon rail.
    transferWidth := PanelScale(84)
    footerTop := height - footerHeight
    footerGap := PanelScale(8)
    transferX := fileRight - transferWidth
    stateWidth := Max(PanelScale(100),
        transferX - footerGap - outerMargin)
    StatusText.Move(outerMargin, footerTop, stateWidth, footerHeight)
    TransferStatusText.Move(transferX,
        footerTop, transferWidth, footerHeight)
    ; Moving the active ListView can change sibling z-order even when the AHK
    ; Visible property remains true. Reassert the complete search band only
    ; after every content HWND has reached its final bounds.
    ApplyWorkspaceSearchNativeState(searchVisible, true)
    } finally MainHotkeyTraceEnd(traceToken)
}

LayoutTextBlockSearchBand(x, y, width, height) {
    global TextBlockSearchFrame, TextBlockSearchEdit
    global TextBlockSearchTitleOnlyCheck
    if !IsObject(TextBlockSearchFrame) || !IsObject(TextBlockSearchEdit)
        return
    scopeWidth := TextBlockSearchScopeWidth(width)
    dividerX := x + width - scopeWidth
    ; The static frame is the only owner of the search border. Gui.AddEdit
    ; normally adds WS_EX_CLIENTEDGE even with -Border, so construction also
    ; removes E0x200. Keep the Edit and checkbox one device pixel inside the
    ; side/bottom edges and two device pixels below the top edge. Native Edit
    ; and CheckBox backgrounds can otherwise paint one pixel above their
    ; nominal client area and cover the frame's top stroke at some DPI values.
    borderInset := PanelPixelsToGui(1, TextBlockSearchFrame.Hwnd)
    topInset := PanelPixelsToGui(2, TextBlockSearchFrame.Hwnd)
    innerY := y + topInset
    innerHeight := Max(PanelScale(18),
        height - topInset - borderInset)
    editX := x + borderInset
    editWidth := Max(PanelScale(72), dividerX - editX)
    TextBlockSearchFrame.Move(x, y, width, height)
    TextBlockSearchEdit.Move(editX, innerY, editWidth, innerHeight)
    if IsObject(TextBlockSearchTitleOnlyCheck)
        TextBlockSearchTitleOnlyCheck.Move(
            dividerX + PanelScale(7), innerY,
            Max(PanelScale(68), scopeWidth - PanelScale(9)),
            innerHeight)
}

TextBlockSearchScopeWidth(width, scaleFactor := 0) {
    global PanelUiScaleFactor
    ; ResizePanel can receive a floating-point Gui width after DPI conversion.
    ; Use regular division and Floor instead of the integer-only // operator,
    ; which rejects a Float such as 640.0 before Min/Max can evaluate it.
    if scaleFactor <= 0 {
        scaleFactor := IsSet(PanelUiScaleFactor) ? PanelUiScaleFactor : 1.0
    }
    minimumWidth := Round(78 * scaleFactor)
    maximumWidth := Round(88 * scaleFactor)
    widthThird := Floor(width / 3)
    return Min(maximumWidth, Max(minimumWidth, widthThird))
}

LayoutWorkspaceBottomRule(fileLeft, fileWidth, contentTop) {
    global Panel, WorkspaceBottomRule
    if !IsObject(Panel) || !IsObject(WorkspaceBottomRule)
        || !Panel.Hwnd || !WorkspaceBottomRule.Hwnd
        return

    ruleHeight := Max(1, PanelPixelsToGui(1, Panel.Hwnd))
    WorkspaceBottomRule.Move(
        fileLeft, contentTop, Max(1, fileWidth), ruleHeight)
    DllCall("user32\SetWindowPos", "ptr", WorkspaceBottomRule.Hwnd,
        "ptr", 0, "int", 0, "int", 0, "int", 0, "int", 0,
        "uint", 0x0013, "int")
    DllCall("user32\InvalidateRect", "ptr", WorkspaceBottomRule.Hwnd,
        "ptr", 0, "int", 1)
    DllCall("user32\UpdateWindow", "ptr", WorkspaceBottomRule.Hwnd)
}

EnableWorkspaceTabItemPadding() {
    global WorkspaceTabs, WorkspaceTabPaintSubclassCallback
    if !IsObject(WorkspaceTabs) || !WorkspaceTabs.Hwnd
        return
    if !WorkspaceTabPaintSubclassCallback
        WorkspaceTabPaintSubclassCallback := CallbackCreate(
            WorkspaceTabItemSubclass, "", 6)
    DllCall("comctl32\SetWindowSubclass",
        "ptr", WorkspaceTabs.Hwnd,
        "ptr", WorkspaceTabPaintSubclassCallback,
        "uptr", 0x50445449,
        "uptr", 0,
        "int")
}

WorkspaceTabItemSubclass(hwnd, msg, wParam, lParam, subclassId, refData) {
    global WorkspaceTabPaintSubclassCallback
    if msg = 0x000F { ; WM_PAINT
        ; Paint exactly once. The previous version let Windows paint first and
        ; then painted a second expanded selected tab on top, creating the
        ; visible double white layer.
        if DrawWorkspaceTabItems(hwnd)
            return 0
    }
    if msg = 0x0318 { ; WM_PRINTCLIENT
        ; Some parent redraw paths ask a child to print into an existing DC
        ; instead of sending WM_PAINT. Never let that fallback resurrect the
        ; Windows 10 themed page highlight that this owner painter removes.
        if wParam && PaintWorkspaceTabItems(hwnd, wParam)
            return 0
    }
    if msg = 0x0014 ; WM_ERASEBKGND
        return 1
    if msg = 0x0082 { ; WM_NCDESTROY
        if WorkspaceTabPaintSubclassCallback
            DllCall("comctl32\RemoveWindowSubclass",
                "ptr", hwnd, "ptr", WorkspaceTabPaintSubclassCallback,
                "uptr", subclassId, "int")
    }
    return DllCall("comctl32\DefSubclassProc",
        "ptr", hwnd, "uint", msg, "ptr", wParam, "ptr", lParam, "ptr")
}

DrawWorkspaceTabItems(hwnd) {
    paint := Buffer(A_PtrSize = 8 ? 72 : 64, 0)
    hdc := DllCall("user32\BeginPaint", "ptr", hwnd,
        "ptr", paint.Ptr, "ptr")
    if !hdc
        return false

    try return PaintWorkspaceTabItems(hwnd, hdc)
    finally DllCall("user32\EndPaint", "ptr", hwnd, "ptr", paint.Ptr)
}

PaintWorkspaceTabItems(hwnd, hdc) {
    if !hwnd || !hdc
        return false

    itemCount := DllCall("user32\SendMessageW", "ptr", hwnd,
        "uint", 0x1304, "ptr", 0, "ptr", 0, "ptr") ; TCM_GETITEMCOUNT

    clientRect := Buffer(16, 0)
    DllCall("user32\GetClientRect", "ptr", hwnd, "ptr", clientRect.Ptr)
    backgroundBrush := DllCall("user32\GetSysColorBrush",
        "int", 15, "ptr") ; COLOR_BTNFACE
    DllCall("user32\FillRect", "ptr", hdc,
        "ptr", clientRect.Ptr, "ptr", backgroundBrush)

    if itemCount <= 0 {
        return true
    }
    theme := DllCall("uxtheme\OpenThemeData",
        "ptr", hwnd, "wstr", "TAB", "ptr")
    selectedIndex := DllCall("user32\SendMessageW", "ptr", hwnd,
        "uint", 0x130B, "ptr", 0, "ptr", 0, "int") ; TCM_GETCURSEL

    hFont := DllCall("user32\SendMessageW", "ptr", hwnd,
        "uint", 0x0031, "ptr", 0, "ptr", 0, "ptr") ; WM_GETFONT
    oldFont := hFont
        ? DllCall("gdi32\SelectObject", "ptr", hdc, "ptr", hFont, "ptr")
        : 0
    oldBkMode := DllCall("gdi32\SetBkMode",
        "ptr", hdc, "int", 1, "int") ; TRANSPARENT
    oldTextColor := DllCall("gdi32\SetTextColor", "ptr", hdc,
        "uint", DllCall("user32\GetSysColor",
            "int", 8, "uint"), "uint") ; COLOR_WINDOWTEXT

    try {
        ; Draw normal items first, selected item last so its native overlap is
        ; preserved exactly like a normal Windows tab strip.
        Loop itemCount {
            itemIndex := A_Index - 1
            if itemIndex != selectedIndex
                DrawWorkspaceTabItem(hwnd, hdc, theme, itemIndex, false)
        }
        if selectedIndex >= 0 && selectedIndex < itemCount
            DrawWorkspaceTabItem(hwnd, hdc, theme, selectedIndex, true)
    } finally {
        if oldFont
            DllCall("gdi32\SelectObject", "ptr", hdc,
                "ptr", oldFont, "ptr")
        DllCall("gdi32\SetBkMode", "ptr", hdc, "int", oldBkMode)
        DllCall("gdi32\SetTextColor", "ptr", hdc, "uint", oldTextColor)
        if theme
            DllCall("uxtheme\CloseThemeData", "ptr", theme)
    }
    return true
}

DrawWorkspaceTabItem(hwnd, hdc, theme, itemIndex, selected) {
    global PANEL_TAB_BOTTOM_MARGIN_PX
    global PANEL_TAB_UNSELECTED_BOTTOM_INSET_PX
    global PANEL_TAB_TEXT_VERTICAL_EXTRA_PX, PANEL_TAB_TEXT_Y_OFFSET_PX

    itemRect := Buffer(16, 0)
    if !DllCall("user32\SendMessageW", "ptr", hwnd,
        "uint", 0x130A, "ptr", itemIndex,
        "ptr", itemRect.Ptr, "ptr") ; TCM_GETITEMRECT
        return

    label := WorkspaceTabLabelAt(itemIndex)
    if label = ""
        return

    left := NumGet(itemRect, 0, "int")
    top := NumGet(itemRect, 4, "int")
    right := NumGet(itemRect, 8, "int")
    bottom := NumGet(itemRect, 12, "int")

    ; FitWorkspaceTabsToHeader() reserves the full selected-tab extension in
    ; the child HWND. Normal tabs use the same extension minus a one-pixel
    ; inset, removing the visible gap while preserving selection hierarchy.
    selectedExpandX := selected ? 2 : 0
	selectedExpandTop := selected ? 2 : 0
    bottomInset := selected ? 0
        : Max(0, PANEL_TAB_UNSELECTED_BOTTOM_INSET_PX)
    visibleBottomExtension := Max(0,
        PANEL_TAB_BOTTOM_MARGIN_PX - bottomInset)

	paintRect := Buffer(16, 0)
	NumPut("int", left - selectedExpandX, paintRect, 0)
	NumPut("int", top - selectedExpandTop, paintRect, 4)
	NumPut("int", right + selectedExpandX, paintRect, 8)
	NumPut("int", bottom + visibleBottomExtension, paintRect, 12)

    ; Do not stretch TABP_TABITEM over the artificial bottom extension.
    ; Windows 10 embeds a two-pixel white page highlight in that themed
    ; bitmap; stretching every item made the highlight join into the exact
    ; full-width stripe reported at 96 DPI. Paint a stable system-colour
    ; surface and a one-device-pixel frame instead. The selected tab remains
    ; COLOR_WINDOW, normal tabs and the unused row remain COLOR_BTNFACE.
    fillBrush := DllCall("user32\GetSysColorBrush",
        "int", selected ? 5 : 15, "ptr") ; COLOR_WINDOW / COLOR_BTNFACE
    DllCall("user32\FillRect", "ptr", hdc,
        "ptr", paintRect.Ptr, "ptr", fillBrush)
    frameBrush := DllCall("user32\GetSysColorBrush",
        "int", 16, "ptr") ; COLOR_BTNSHADOW
    DllCall("user32\FrameRect", "ptr", hdc,
        "ptr", paintRect.Ptr, "ptr", frameBrush)

    stateId := selected ? 3 : 1 ; TIS_SELECTED / TIS_NORMAL

    ; Give the label MORE vertical room than the native item, rather than
    ; subtracting top/bottom padding from it. This is the opposite of v5.7.
    textRect := Buffer(16, 0)
    extra := Max(0, PANEL_TAB_TEXT_VERTICAL_EXTRA_PX)
    yOffset := PANEL_TAB_TEXT_Y_OFFSET_PX
    NumPut("int", left + 4, textRect, 0)
    NumPut("int", top - extra + yOffset, textRect, 4)
    NumPut("int", Max(left + 5, right - 4), textRect, 8)
    NumPut("int", bottom + extra + yOffset, textRect, 12)

    drawFlags := 0x0001 | 0x0004 | 0x0020 | 0x0800 | 0x8000
        ; CENTER | VCENTER | SINGLELINE | NOPREFIX | END_ELLIPSIS
    if theme {
        DllCall("uxtheme\DrawThemeText",
            "ptr", theme, "ptr", hdc,
            "int", 1, "int", stateId,
            "wstr", label, "int", -1,
            "uint", drawFlags, "uint", 0,
            "ptr", textRect.Ptr, "int")
    } else {
        DllCall("user32\DrawTextW", "ptr", hdc,
            "wstr", label, "int", -1,
            "ptr", textRect.Ptr, "uint", drawFlags, "int")
    }
}

WorkspaceTabLabelAt(itemIndex) {
    global WorkspaceTabIds, Workspaces
    arrayIndex := itemIndex + 1
    if arrayIndex < 1 || arrayIndex > WorkspaceTabIds.Length
        return ""
    workspaceId := WorkspaceTabIds[arrayIndex]
    for workspace in Workspaces {
        if StrLower(workspace.Id) = StrLower(workspaceId)
            return workspace.Name
    }
    return ""
}

CleanupWorkspaceTabItemPadding() {
    global WorkspaceTabs, WorkspaceTabPaintSubclassCallback
    if WorkspaceTabPaintSubclassCallback {
        if IsObject(WorkspaceTabs) && WorkspaceTabs.Hwnd
            && DllCall("user32\IsWindow", "ptr", WorkspaceTabs.Hwnd, "int")
            DllCall("comctl32\RemoveWindowSubclass",
                "ptr", WorkspaceTabs.Hwnd,
                "ptr", WorkspaceTabPaintSubclassCallback,
                "uptr", 0x50445449, "int")
        CallbackFree(WorkspaceTabPaintSubclassCallback)
    }
    WorkspaceTabPaintSubclassCallback := 0
}

ApplyWorkspaceTabPadding() {
    global WorkspaceTabs
    global PANEL_TAB_PADDING_X_PX, PANEL_TAB_PADDING_Y_PX
    if !IsObject(WorkspaceTabs) || !WorkspaceTabs.Hwnd
        return
    ; TCM_SETPADDING applies to selected and unselected items alike.
    packedPadding := (PANEL_TAB_PADDING_X_PX & 0xFFFF)
        | ((PANEL_TAB_PADDING_Y_PX & 0xFFFF) << 16)
    DllCall("user32\SendMessageW", "ptr", WorkspaceTabs.Hwnd,
        "uint", 0x132B, "ptr", 0, "ptr", packedPadding, "ptr")
    DllCall("user32\SetWindowPos", "ptr", WorkspaceTabs.Hwnd,
        "ptr", 0, "int", 0, "int", 0, "int", 0, "int", 0,
        "uint", 0x0037, "int")
    DllCall("user32\InvalidateRect", "ptr", WorkspaceTabs.Hwnd,
        "ptr", 0, "int", 1)
}

LayoutWorkspaceNavigation(width) {
    global Panel, WorkspaceTabs, WorkspaceMoreButton, TextBlockSearchEdit
    global PANEL_TAB_HEIGHT_PX
    global PANEL_SIDE_TOOLBAR_WIDTH, PANEL_SIDE_TOOLBAR_GAP
    global PANEL_SIDE_TOOLBAR_EDGE_GAP
    if !IsObject(WorkspaceTabs)
        return
    outer := PanelScale(12)
    gap := PanelScale(6)
    ; Lift the tab strip by exactly one visible pixel.
    rowY := PanelScale(6) - PanelPixelsToGui(1, Panel.Hwnd)
    rowHeight := PanelPixelsToGui(PANEL_TAB_HEIGHT_PX, Panel.Hwnd)
    railWidth := PanelScale(PANEL_SIDE_TOOLBAR_WIDTH)
    railGap := PanelScale(PANEL_SIDE_TOOLBAR_GAP)
    railEdgeGap := PanelScale(PANEL_SIDE_TOOLBAR_EDGE_GAP)
    right := width - railWidth - railGap - railEdgeGap
    ; Text-block search is laid out inside the file region by ResizePanel.
    if IsObject(WorkspaceMoreButton) && WorkspaceMoreButton.Visible {
        moreWidth := PanelScale(82)
        right -= moreWidth
        WorkspaceMoreButton.Move(right, PanelScale(7),
            moreWidth, PanelScale(26))
        right -= gap
    }
    WorkspaceTabs.Move(outer, rowY,
        Max(PanelScale(180), right - outer), rowHeight)
    ApplyWorkspaceTabPadding()
    FitWorkspaceTabsToHeader()
}

FitWorkspaceTabsToHeader() {
    global WorkspaceTabs, PANEL_TAB_BOTTOM_MARGIN_PX
    if !IsObject(WorkspaceTabs) || !WorkspaceTabs.Hwnd
        return

    ; TCM_ADJUSTRECT(FALSE) locates the page client area, not the first pixel
    ; of the themed page frame. Windows 10 draws that frame several pixels
    ; above pageTop, so using pageTop as the crop height exposes a white stripe.
    ; Keep it only as a no-item fallback; real tabs are cropped at the exclusive
    ; bottom returned by TCM_GETITEMRECT.
    displayRect := Buffer(16, 0)
    if !DllCall("user32\GetClientRect", "ptr", WorkspaceTabs.Hwnd,
        "ptr", displayRect.Ptr, "int")
        return
    DllCall("user32\SendMessageW", "ptr", WorkspaceTabs.Hwnd,
        "uint", 0x1328, "ptr", 0, "ptr", displayRect.Ptr, "ptr")
    pageTop := NumGet(displayRect, 4, "int")

    ; Find the lowest real tab item because a themed control can vary its item
    ; metrics by Windows version and DPI.
    itemCount := DllCall("user32\SendMessageW", "ptr", WorkspaceTabs.Hwnd,
        "uint", 0x1304, "ptr", 0, "ptr", 0, "ptr") ; TCM_GETITEMCOUNT
    maxItemBottom := 0
    itemRect := Buffer(16, 0)
    Loop itemCount {
        if DllCall("user32\SendMessageW", "ptr", WorkspaceTabs.Hwnd,
            "uint", 0x130A, "ptr", A_Index - 1,
            "ptr", itemRect.Ptr, "ptr") ; TCM_GETITEMRECT
            maxItemBottom := Max(maxItemBottom,
                NumGet(itemRect, 12, "int"))
    }

    ; RECT.bottom is exclusive. Reserve the same owner-painted extension used
    ; by DrawWorkspaceTabItem(), then crop before the native page pane. r39's
    ; content offset is zeroed so the file region keeps exactly the same Y.
    targetHeight := maxItemBottom > 0
        ? maxItemBottom + Max(0, PANEL_TAB_BOTTOM_MARGIN_PX) : pageTop
    if targetHeight <= 0
        return

    windowRect := Buffer(16, 0)
    if !DllCall("user32\GetWindowRect", "ptr", WorkspaceTabs.Hwnd,
        "ptr", windowRect.Ptr, "int")
        return
    controlWidth := Max(1, NumGet(windowRect, 8, "int")
        - NumGet(windowRect, 0, "int"))

    ; Crop before the themed page pane starts. This remains correct even when
    ; custom painting temporarily falls back to DefSubclassProc.
    DllCall("user32\SetWindowPos", "ptr", WorkspaceTabs.Hwnd, "ptr", 0,
        "int", 0, "int", 0, "int", controlWidth,
        "int", targetHeight, "uint", 0x0016, "int")

    ; A rectangular HWND still gives the Windows 10 Tab theme ownership of
    ; the complete bottom extension. It can therefore repaint a white page
    ; strip to the right of the last real item even though WM_PAINT normally
    ; fills that area with COLOR_BTNFACE. Restrict the child window itself:
    ; the full-width region ends at the native item bottom, while the extra
    ; height exists only underneath actual tab buttons. The system then has
    ; no drawable surface on which the stray page strip can reappear.
    if !ApplyWorkspaceTabVisibleRegion(WorkspaceTabs.Hwnd,
        controlWidth, maxItemBottom > 0 ? maxItemBottom : targetHeight,
        targetHeight) {
        ; Allocation failure must not leave a stale region from a previous
        ; width. Fall back to the fully repainted rectangular header.
        DllCall("user32\SetWindowRgn", "ptr", WorkspaceTabs.Hwnd,
            "ptr", 0, "int", 1, "int")
    }
}

ApplyWorkspaceTabVisibleRegion(hwnd, controlWidth, headerBottom,
    targetHeight) {
    global PANEL_TAB_BOTTOM_MARGIN_PX
    if !hwnd || controlWidth <= 0 || headerBottom <= 0 || targetHeight <= 0
        return false

    headerBottom := Min(headerBottom, targetHeight)
    visibleRegion := DllCall("gdi32\CreateRectRgn",
        "int", 0, "int", 0,
        "int", controlWidth, "int", headerBottom, "ptr")
    if !visibleRegion
        return false

    regionTransferred := false
    try {
        itemCount := DllCall("user32\SendMessageW", "ptr", hwnd,
            "uint", 0x1304, "ptr", 0, "ptr", 0, "ptr")
            ; TCM_GETITEMCOUNT
        itemRect := Buffer(16, 0)
        Loop itemCount {
            if !DllCall("user32\SendMessageW", "ptr", hwnd,
                "uint", 0x130A, "ptr", A_Index - 1,
                "ptr", itemRect.Ptr, "ptr") ; TCM_GETITEMRECT
                continue

            ; Selected items expand two pixels horizontally. Reserving the
            ; same allowance for every item keeps this region independent of
            ; selection changes; the normal painter leaves its intended
            ; one-pixel bottom inset in the panel background colour.
            left := Max(0, NumGet(itemRect, 0, "int") - 2)
            right := Min(controlWidth,
                NumGet(itemRect, 8, "int") + 2)
            itemBottom := Min(targetHeight,
                NumGet(itemRect, 12, "int")
                    + Max(0, PANEL_TAB_BOTTOM_MARGIN_PX))
            if right <= left || itemBottom <= headerBottom
                continue

            itemRegion := DllCall("gdi32\CreateRectRgn",
                "int", left, "int", headerBottom,
                "int", right, "int", itemBottom, "ptr")
            if !itemRegion
                continue
            try DllCall("gdi32\CombineRgn",
                "ptr", visibleRegion, "ptr", visibleRegion,
                "ptr", itemRegion, "int", 2, "int") ; RGN_OR
            finally DllCall("gdi32\DeleteObject", "ptr", itemRegion, "int")
        }

        ; On success Windows owns visibleRegion. Do not delete it locally.
        if DllCall("user32\SetWindowRgn", "ptr", hwnd,
            "ptr", visibleRegion, "int", 1, "int") {
            regionTransferred := true
            return true
        }
    } finally {
        if !regionTransferred
            DllCall("gdi32\DeleteObject", "ptr", visibleRegion, "int")
    }
    return false
}

GetWorkspaceContentTop() {
    global Panel, WorkspaceTabs, PANEL_TOOLBAR_HEIGHT
    global PANEL_CONTENT_TAB_OVERLAP_PX
    fallback := PanelScale(PANEL_TOOLBAR_HEIGHT)
    if !IsObject(Panel) || !IsObject(WorkspaceTabs)
        || !Panel.Hwnd || !WorkspaceTabs.Hwnd
        return fallback

    rect := Buffer(16, 0)
    if !DllCall("user32\GetWindowRect", "ptr", WorkspaceTabs.Hwnd,
        "ptr", rect.Ptr, "int")
        return fallback

    ; RECT contains two POINTs. Map them from screen pixels into the panel's
    ; client pixels. MapWindowPoints may validly return zero, so don't treat
    ; its return value as a success/failure flag.
    DllCall("user32\MapWindowPoints", "ptr", 0, "ptr", Panel.Hwnd,
        "ptr", rect.Ptr, "uint", 2)

    bottomPx := NumGet(rect, 12, "int")
    if bottomPx <= 0
        return fallback

    ; RECT.bottom is exclusive. Two physical pixels move the content from
    ; below the tab-item frame onto it. The one-pixel flat ListView border and
    ; WorkspaceBottomRule then cover that frame on one shared device row.
    overlapPx := Max(0, PANEL_CONTENT_TAB_OVERLAP_PX)
    return PanelPixelsToGui(Max(0, bottomPx - overlapPx), Panel.Hwnd)
}

LayoutSideToolbar(width, contentTop, contentHeight) {
    global Panel
    global RefreshButton, ExpandAllFoldersButton, CollapseAllFoldersButton
    global ClipboardPinnedButton, PinnedDropButton, PinForegroundFileButton
    global RemovePinnedButton, DisplayButton, SettingsButton
    global WindowModeButton, ToolbarSeparators
    global PANEL_SIDE_BUTTON_SIZE, PANEL_SIDE_TOOLBAR_EDGE_GAP
    global PANEL_SIDE_BUTTON_GAP, PANEL_SIDE_SEPARATOR_GAP
    global PANEL_SIDE_SEPARATOR_HEIGHT
    if !IsObject(RefreshButton)
        return
    ; Logical DIP metrics are deliberately passed directly to Gui.Move. A
    ; 32-DIP icon becomes 32 physical px at 100% and 64 px at 200%.
    railWidth := PanelScale(PANEL_SIDE_BUTTON_SIZE)
    edgeGap := PanelScale(PANEL_SIDE_TOOLBAR_EDGE_GAP)
    buttonGap := PanelScale(PANEL_SIDE_BUTTON_GAP)
    separatorGap := PanelScale(PANEL_SIDE_SEPARATOR_GAP)
    separatorHeight := Max(1, PanelScale(PANEL_SIDE_SEPARATOR_HEIGHT))
    topGap := PanelScale(1)
    buttons := [RefreshButton, ClipboardPinnedButton,
        ExpandAllFoldersButton, CollapseAllFoldersButton, PinnedDropButton,
        PinForegroundFileButton, RemovePinnedButton, DisplayButton,
        SettingsButton, WindowModeButton]
    ; Reference order and groups:
    ; refresh | paste | expand + collapse | add + pin-foreground + remove
    ;   | display | settings | pin
    separatorAfter := Map(1, 1, 2, 2, 4, 3, 7, 4, 8, 5, 9, 6)
    separatorCount := separatorAfter.Count
    plainGapCount := buttons.Length - 1 - separatorCount
    fixedHeight := topGap
        + separatorCount * (separatorGap * 2 + separatorHeight)
        + plainGapCount * buttonGap
    minimumButtonSize := PanelScale(24)
    availableButtonSize := Floor((contentHeight - fixedHeight)
        / buttons.Length)
    buttonSize := Min(railWidth,
        Max(minimumButtonSize, availableButtonSize))
    railX := width - edgeGap - railWidth
    x := railX + Floor((railWidth - buttonSize) / 2)
    y := contentTop + topGap
    for index, control in buttons {
        ; Rail actions are never workspace-specific. Reassert visibility before
        ; positioning so a stale child-window state cannot leave one slot (most
        ; visibly the settings gear) blank after rapid view swaps.
        control.Visible := true
        control.Move(x, y, buttonSize, buttonSize)
        y += buttonSize
        if separatorAfter.Has(index) {
            separator := ToolbarSeparators[separatorAfter[index]]
            separator.Visible := true
            y += separatorGap
            separator.Move(railX, y, railWidth, separatorHeight)
            DllCall("user32\InvalidateRect", "ptr", separator.Hwnd,
                "ptr", 0, "int", 1)
            DllCall("user32\UpdateWindow", "ptr", separator.Hwnd)
            y += separatorHeight + separatorGap
        } else if index < buttons.Length {
            y += buttonGap
        }
    }
}

ResizeFolderDropControls(width) {
    global FolderDropAddSourceButton, FolderDropPinnedZone
    global FolderDropUiMode
    global PANEL_SIDE_TOOLBAR_WIDTH, PANEL_SIDE_TOOLBAR_GAP
    global PANEL_SIDE_TOOLBAR_EDGE_GAP
    if !IsObject(FolderDropAddSourceButton)
        return
    panelHwnd := DllCall("user32\GetParent",
        "ptr", FolderDropAddSourceButton.Hwnd, "ptr")
    sideWidth := PanelScale(PANEL_SIDE_TOOLBAR_WIDTH)
    sideGap := PanelScale(PANEL_SIDE_TOOLBAR_GAP)
    edgeGap := PanelScale(PANEL_SIDE_TOOLBAR_EDGE_GAP)
    contentWidth := width - PanelScale(12) - sideWidth - sideGap - edgeGap
    contentWidth := Max(PanelScale(160), contentWidth)
    overlayY := 0
    overlayHeight := PanelScale(30)
    GetWorkspaceTabOverlayBounds(panelHwnd, &overlayY, &overlayHeight)
    if FolderDropUiMode = "FoldersSplit" && IsObject(FolderDropPinnedZone) {
        splitGap := PanelPixelsToGui(4, panelHwnd)
        leftWidth := Floor((contentWidth - splitGap) * 0.7)
        rightWidth := contentWidth - splitGap - leftWidth
        FolderDropAddSourceButton.Move(PanelScale(12), overlayY,
            leftWidth, overlayHeight)
        FolderDropPinnedZone.Move(PanelScale(12) + leftWidth + splitGap,
            overlayY, rightWidth, overlayHeight)
    } else {
        FolderDropAddSourceButton.Move(PanelScale(12), overlayY,
            contentWidth, overlayHeight)
    }
}

GetWorkspaceTabOverlayBounds(panelHwnd, &overlayY, &overlayHeight) {
    global WorkspaceTabs
    if !panelHwnd || !IsObject(WorkspaceTabs) || !WorkspaceTabs.Hwnd
        return false

    rect := Buffer(16, 0)
    if !DllCall("user32\GetWindowRect", "ptr", WorkspaceTabs.Hwnd,
        "ptr", rect.Ptr, "int")
        return false

    ; RECT is two POINTs. Map physical screen pixels into the panel client,
    ; then convert once to Gui coordinates. MapWindowPoints can validly return
    ; zero, so its return value is not a failure signal.
    DllCall("user32\MapWindowPoints", "ptr", 0, "ptr", panelHwnd,
        "ptr", rect.Ptr, "uint", 2)
    topPx := NumGet(rect, 4, "int")
    bottomPx := NumGet(rect, 12, "int")
    if bottomPx <= topPx
        return false

    overlayY := PanelPixelsToGui(topPx, panelHwnd)
    overlayHeight := PanelPixelsToGui(bottomPx - topPx, panelHwnd)
    return true
}

ShowFolderDropMode(mode := "Folders", itemCount := 1,
    workspaceName := "") {
    global FolderDropAddSourceButton, FolderDropPinnedZone
    global FolderDropUiVisible, FolderDropUiMode
    global ActiveWorkspaceName, PanelLayoutWidth
    if !IsObject(FolderDropAddSourceButton)
        return
    if workspaceName = ""
        workspaceName := ActiveWorkspaceName
    if mode = "Files"
        sourceText := "⭐ 松开，将文件加入固定项"
    else
        sourceText := "+ 松开，将文件添加为来源"
    pinnedText := mode = "FoldersSplit"
        ? "⭐ 松开，将文件加入固定项"
        : ""
    ; DragOver can arrive hundreds of times per second. Text assignment on a
    ; native Button invalidates its parent, so do nothing when the complete
    ; overlay state is already current.
    if FolderDropUiVisible && FolderDropUiMode = mode
        && FolderDropAddSourceButton.Text = sourceText
        && (!IsObject(FolderDropPinnedZone)
            || FolderDropPinnedZone.Text = pinnedText)
        return
    FolderDropAddSourceButton.Text := sourceText
    if IsObject(FolderDropPinnedZone)
        FolderDropPinnedZone.Text := pinnedText
    FolderDropUiMode := mode
    ResizeFolderDropControls(PanelLayoutWidth)
    ResetPanelIconHover()
    FolderDropAddSourceButton.Visible := true
    if IsObject(FolderDropPinnedZone)
        FolderDropPinnedZone.Visible := mode = "FoldersSplit"
    ; Never hide the native Tab: the cached ListViews and their registered OLE
    ; targets depend on it remaining visible. Overlay this sibling above the
    ; navigation controls instead, leaving every content drop target alive.
    DllCall("user32\SetWindowPos", "ptr",
        FolderDropAddSourceButton.Hwnd, "ptr", 0,
        "int", 0, "int", 0, "int", 0, "int", 0,
        "uint", 0x0053, "int") ; NOMOVE|NOSIZE|NOACTIVATE|SHOWWINDOW
    if mode = "FoldersSplit" && IsObject(FolderDropPinnedZone)
        DllCall("user32\SetWindowPos", "ptr",
            FolderDropPinnedZone.Hwnd, "ptr", 0,
            "int", 0, "int", 0, "int", 0, "int", 0,
            "uint", 0x0053, "int")
    FolderDropUiVisible := true
}

HideFolderDropMode() {
    global FolderDropAddSourceButton, FolderDropPinnedZone
    global FolderDropUiVisible, FolderDropUiMode
    ; The normal state is already hidden. Avoid rebuilding Tab/status UI on
    ; every DragOver when a visible pinned group is the active drop target.
    if !FolderDropUiVisible
        return
    SetDropToolbarHover()
    if IsObject(FolderDropAddSourceButton)
        FolderDropAddSourceButton.Visible := false
    if IsObject(FolderDropPinnedZone)
        FolderDropPinnedZone.Visible := false
    UpdateWorkspaceTypeUi()
    FolderDropUiVisible := false
    FolderDropUiMode := ""
}

RequestNativeLayout() {
    global WorkspaceTabs
    ; Do not dereference the global Panel object here. During startup/workspace
    ; synchronization this helper can run while that global is still in its
    ; numeric sentinel state. The tab control already exists at every valid
    ; call site, so obtain the owner HWND directly from Win32 instead.
    if !IsObject(WorkspaceTabs) || !WorkspaceTabs.Hwnd
        return
    panelHwnd := DllCall("user32\GetParent",
        "ptr", WorkspaceTabs.Hwnd, "ptr")
    if !panelHwnd
        return
    if !DllCall("user32\IsWindowVisible", "ptr", panelHwnd, "int")
        return

    ; Gui.OnEvent("Size") receives DPI-adjusted coordinates only when AHK
    ; dispatches a real WM_SIZE. Calling ResizePanel directly bypasses that
    ; conversion and makes controls too wide on high-DPI displays.
    clientRect := Buffer(16, 0)
    if !DllCall("user32\GetClientRect",
        "ptr", panelHwnd, "ptr", clientRect.Ptr)
        return
    clientWidth := NumGet(clientRect, 8, "int") - NumGet(clientRect, 0, "int")
    clientHeight := NumGet(clientRect, 12, "int") - NumGet(clientRect, 4, "int")
    packedSize := (clientWidth & 0xFFFF) | ((clientHeight & 0xFFFF) << 16)
    DllCall("user32\PostMessageW", "ptr", panelHwnd, "uint", 0x0005,
        "uptr", 0, "uptr", packedSize) ; WM_SIZE
}

BuildDisplayMenu() {
    global DisplayMenu
    DisplayMenu := Menu()
    DisplayMenu.Add("缩略图", SetDisplayViewFromMenu.Bind("Thumbnail"), "Radio")
    DisplayMenu.Add("列表", SetDisplayViewFromMenu.Bind("List"), "Radio")
    DisplayMenu.Add()
    DisplayMenu.Add("文件预览", ToggleFilePreviewFromMenu)
    DisplayMenu.Add("近期栏", ToggleRecentSidebarFromMenu)
}

SetMenuChecked(menuObj, itemName, isChecked) {
    if isChecked
        menuObj.Check(itemName)
    else
        menuObj.Uncheck(itemName)
}

SyncDisplayMenuState() {
    global DisplayMenu, ViewMode, PreviewEnabled, ShowRecentSidebar
    if !IsObject(DisplayMenu)
        return
    SetMenuChecked(DisplayMenu, "缩略图", ViewMode = "Thumbnail")
    SetMenuChecked(DisplayMenu, "列表", ViewMode = "List")
    SetMenuChecked(DisplayMenu, "文件预览", PreviewEnabled)
    SetMenuChecked(DisplayMenu, "近期栏", ShowRecentSidebar)
}

ShowDisplayMenu(*) {
    global DisplayButton, DisplayMenu
    if !IsObject(DisplayButton) || !IsObject(DisplayMenu)
        return

    SyncDisplayMenuState()
    buttonRect := Buffer(16, 0)
    if !DllCall("user32\GetWindowRect", "ptr", DisplayButton.Hwnd,
        "ptr", buttonRect.Ptr)
        return
    menuX := NumGet(buttonRect, 0, "int")
    menuY := NumGet(buttonRect, 12, "int")
    previousMenuCoordMode := A_CoordModeMenu
    BeginAutoHidePause()
    PreviewSuppress("display-menu", false)
    try {
        ; GetWindowRect and Menu Screen coordinates are both physical screen
        ; pixels in this per-monitor-DPI-aware process. Using client values
        ; here would make AutoHotkey scale the horizontal offset a second time.
        CoordMode("Menu", "Screen")
        ; Native menus automatically keep themselves inside the active
        ; monitor's work area, including negative-coordinate monitors.
        DisplayMenu.Show(menuX, menuY)
    } catch as err {
        ShowPanelMsgBox(
            "无法打开显示菜单：`n" err.Message,
            "显示菜单",
            "Iconx"
        )
    } finally {
        CoordMode("Menu", previousMenuCoordMode)
        PreviewRecoverAfterInteraction()
        EndAutoHidePause()
    }
}

SetDisplayViewFromMenu(mode, *) {
    try SetViewMode(mode)
    catch as err
        ShowPanelMsgBox("无法切换视图：`n" err.Message, "显示菜单", "Iconx")
}

ToggleFilePreviewFromMenu(*) {
    global PreviewEnabled
    try SetFilePreviewEnabled(!PreviewEnabled)
    catch as err
        ShowPanelMsgBox("无法切换文件预览：`n" err.Message, "显示菜单", "Iconx")
}

ToggleRecentSidebarFromMenu(*) {
    global ShowRecentSidebar
    try SetRecentSidebarVisible(!ShowRecentSidebar)
    catch as err
        ShowPanelMsgBox("无法切换近期栏：`n" err.Message, "显示菜单", "Iconx")
}

SetViewMode(mode, persist := true) {
    global ViewMode, FileView, PinnedPaths
    normalized := StrLower(Trim(mode)) = "list" ? "List" : "Thumbnail"
    if normalized = ViewMode
        return false

    previous := ViewMode
    if persist
        AtomicConfigSetValue("General", "ViewMode", normalized)
    try {
        PreviewSuppress("view", true)
        ViewMode := normalized
        if IsObject(FileView) {
            ApplyViewMode()
            if !IsTextWorkspace()
                && !ApplyPinnedNativeLayout(ActivePinnedVisualBreaks(), PinnedPaths.Length)
                if !PopulatePanel()
                    throw Error("无法切换固定项布局。")
        }
    } catch {
        ViewMode := previous
        if persist
            try AtomicConfigSetValue("General", "ViewMode", previous)
        if IsObject(FileView) {
            try {
                ApplyViewMode()
                if !IsTextWorkspace()
                    && !ApplyPinnedNativeLayout(ActivePinnedVisualBreaks(), PinnedPaths.Length)
                    PopulatePanel()
            }
        }
        throw
    }
    return true
}

SetFilePreviewEnabled(enabled, persist := true) {
    global PreviewEnabled
    enabled := !!enabled
    if enabled = PreviewEnabled
        return false

    previous := PreviewEnabled
    if persist
        AtomicConfigSetValue("Preview", "Enabled", enabled ? "1" : "0")
    try {
        PreviewEnabled := enabled
        ; This is the existing central shutdown/restart path. Disabling
        ; invalidates the generation, cancels pending work and hides the GUI.
        PreviewSettingsChanged()
    } catch {
        PreviewEnabled := previous
        if persist
            try AtomicConfigSetValue("Preview", "Enabled", previous ? "1" : "0")
        try PreviewSettingsChanged()
        throw
    }
    try SyncSettingsDisplayStateFromRuntime()
    return true
}

SetRecentSidebarVisible(enabled, persist := true) {
    global ShowRecentSidebar, RecentView, Panel
    enabled := !!enabled
    if enabled = ShowRecentSidebar
        return false

    previous := ShowRecentSidebar
    if persist
        AtomicConfigSetValue("General", "ShowRecentSidebar", enabled ? "1" : "0")
    try {
        PreviewSuppress("recent", true)
        ShowRecentSidebar := enabled
        if enabled && IsObject(RecentView)
            PopulateRecentSidebar()
        if IsObject(Panel)
            RequestNativeLayout()
    } catch {
        ShowRecentSidebar := previous
        if persist
            try AtomicConfigSetValue("General", "ShowRecentSidebar",
                previous ? "1" : "0")
        if previous && IsObject(RecentView)
            try PopulateRecentSidebar()
        if IsObject(Panel)
            try RequestNativeLayout()
        throw
    }
    try SyncSettingsDisplayStateFromRuntime()
    if persist {
        ReconcileSourceWatchers(true)
        if enabled
            StartBackgroundScan(Map(), "recent-toggle", true)
    }
    return true
}

ToggleWindowMode(*) {
    global WindowMode
    global WINDOW_MODE_ALWAYS_ON_TOP, WINDOW_MODE_TEMPORARY

    previousMode := WindowMode
    WindowMode := WindowMode = WINDOW_MODE_ALWAYS_ON_TOP
        ? WINDOW_MODE_TEMPORARY
        : WINDOW_MODE_ALWAYS_ON_TOP

    try AtomicConfigSetValue("General", "WindowMode", WindowMode)
    catch as err {
        WindowMode := previousMode
        ShowPanelMsgBox(
            "无法保存窗口模式：`n" err.Message,
            "切换置顶模式失败",
            "Iconx"
        )
        return
    }

    ApplyWindowMode()
    UpdateWindowModeButton()
}

UpdateWindowModeButton() {
    global WindowModeButton
    global WindowMode, WINDOW_MODE_ALWAYS_ON_TOP
    if IsObject(WindowModeButton) {
        enabled := WindowMode = WINDOW_MODE_ALWAYS_ON_TOP
        SetPanelIconButtonAlternate(WindowModeButton, enabled)
        SetPanelIconButtonSelected(WindowModeButton, enabled)
        SetPanelIconButtonTooltip(WindowModeButton,
            enabled ? "窗口置顶：开（点击关闭）" : "窗口置顶：关（点击开启）")
    }
}

EnsureActiveWorkspaceViewMode() {
    global FileView, ViewMode
    if !IsObject(FileView) || !FileView.Hwnd
        return false
    expectedView := IsTextWorkspace() ? 4 : (ViewMode = "List" ? 1 : 0)
    currentView := DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
        "uint", 0x108F, "ptr", 0, "ptr", 0, "ptr") ; LVM_GETVIEW
    if currentView = expectedView
        return true
    ; Rare self-healing fallback only. Cached layout signatures prevent a
    ; settings change from entering the fast branch with stale row geometry.
    ApplyViewMode()
    return DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
        "uint", 0x108F, "ptr", 0, "ptr", 0, "ptr") = expectedView
}

InstallFileViewColumnResizeTracking(view) {
    global FileListHeaderSubclassCallback
    if !IsObject(view) || !view.Hwnd
        return false
    if !FileListHeaderSubclassCallback
        FileListHeaderSubclassCallback := CallbackCreate(
            FileListHeaderSubclass, "", 6)
    return !!DllCall("comctl32\SetWindowSubclass",
        "ptr", view.Hwnd, "ptr", FileListHeaderSubclassCallback,
        "uptr", 0x50444C43, "uptr", view.Hwnd, "int")
}

FileListHeaderSubclass(hwnd, msg, wParam, lParam, subclassId, refData) {
    global FileListHeaderSubclassCallback
    if msg = 0x004E && lParam { ; WM_NOTIFY from the ListView's header child
        hwndFrom := NumGet(lParam + 0, "ptr")
        code := NumGet(lParam + 0, A_PtrSize * 2, "int")
        if code = -307 || code = -327 { ; HDN_ENDTRACKA / HDN_ENDTRACKW
            headerHwnd := DllCall("user32\SendMessageW", "ptr", hwnd,
                "uint", 0x101F, "ptr", 0, "ptr", 0, "ptr") ; LVM_GETHEADER
            if headerHwnd && hwndFrom = headerHwnd
                QueueFileListTitleColumnWidthPersistence(hwnd)
        }
    } else if msg = 0x0082 { ; WM_NCDESTROY
        if FileListHeaderSubclassCallback
            DllCall("comctl32\RemoveWindowSubclass",
                "ptr", hwnd, "ptr", FileListHeaderSubclassCallback,
                "uptr", subclassId, "int")
    }
    return DllCall("comctl32\DefSubclassProc",
        "ptr", hwnd, "uint", msg, "ptr", wParam, "ptr", lParam, "ptr")
}

QueueFileListTitleColumnWidthPersistence(listHwnd) {
    global FileView, ViewMode
    if ViewMode != "List" || IsTextWorkspace()
        return false
    if !IsObject(FileView) || !FileView.Hwnd || FileView.Hwnd != listHwnd
        return false
    ; HDN_ENDTRACK arrives while the header is still unwinding its drag
    ; notification. Persist on the next message turn so LVM_GETCOLUMNWIDTH
    ; observes the final committed width and config I/O never runs in WndProc.
    SetTimer(PersistFileListTitleColumnWidth, -1)
    return true
}

PersistFileListTitleColumnWidth(*) {
    global FileView, ViewMode, FileListTitleColumnWidth, PanelUiScaleFactor
    if ViewMode != "List" || IsTextWorkspace()
        return false
    if !IsObject(FileView) || !FileView.Hwnd
        return false
    widthPx := DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
        "uint", 0x101D, "ptr", 0, "ptr", 0, "ptr") ; LVM_GETCOLUMNWIDTH
    if widthPx <= 0
        return false
    ; LVM_GETCOLUMNWIDTH returns native pixels. Remove only PopDrop's own UI
    ; scale while persisting. Restore uses LVM_SETCOLUMNWIDTH directly, so the
    ; value does not pass through Gui.ListView.ModifyCol's GUI DPI scaling a
    ; second time. Existing v2.1.8 persisted widths therefore remain valid.
    uiScale := PanelUiScaleFactor > 0 ? PanelUiScaleFactor : 1.0
    logicalWidth := Round(widthPx / uiScale)
    logicalWidth := Max(64, Min(logicalWidth, 4096))
    if logicalWidth = FileListTitleColumnWidth
        return false
    try AtomicConfigSetValue("General", "FileListTitleColumnWidth", logicalWidth)
    catch
        return false
    FileListTitleColumnWidth := logicalWidth
    return true
}

SetFileListTitleColumnWidth(width) {
    global FileView
    if !IsObject(FileView) || !FileView.Hwnd
        return false
    widthPx := Max(1, PanelScale(width))
    ; LVM_SETCOLUMNWIDTH consumes native pixels, exactly matching the value
    ; observed through LVM_GETCOLUMNWIDTH after a manual Header drag.
    return !!DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
        "uint", 0x101E, "ptr", 0, "ptr", widthPx, "ptr")
}

ApplyViewMode() {
    global FileView, ViewMode, FileListTitleColumnWidth
    if IsTextWorkspace() {
        ApplyTextBlockCardView()
        return
    }
    if ViewMode = "List" {
        DllCall("user32\SendMessageW", "ptr", FileView.Hwnd, "uint", 0x108E,
            "ptr", 1, "ptr", 0, "ptr") ; LVM_SETVIEW, LV_VIEW_DETAILS
        SetFileListTitleColumnWidth(FileListTitleColumnWidth)
        FileView.ModifyCol(2, PanelScale(132))
        ApplyFileViewLabels(false)
    } else {
        DllCall("user32\SendMessageW", "ptr", FileView.Hwnd, "uint", 0x108E,
            "ptr", 0, "ptr", 0, "ptr") ; LVM_SETVIEW, LV_VIEW_ICON
        ApplyThumbnailLayout()
        ApplyFileViewLabels(true)
    }
}

ApplyThumbnailLayout() {
    global FileView, ThumbnailSize, ThumbnailHorizontalGap, ThumbnailVerticalGap
    global ThumbnailTextLines

    ; LVM_SETICONSPACING expects the distance from one icon origin to the next,
    ; not the amount of blank space. Reserve the configured number of label
    ; lines separately so a small gap cannot clip or distort square images.
    ; LVS_NOLABELWRAP makes the one-line setting control actual label wrapping,
    ; instead of merely reducing the reserved height and clipping line two.
    FileView.Opt(ThumbnailTextLines = 1 ? "+0x80" : "-0x80")
    ; LVM_SETICONSPACING uses raw pixels, matching the configured thumbnail
    ; edge and ImageList. Windows DPI must not multiply these values again.
    horizontalSpacing := PanelScale(
        ThumbnailSize + ThumbnailHorizontalGap)
    verticalSpacing := PanelScale(
        ThumbnailSize + ThumbnailVerticalGap)
        + GetThumbnailLabelReserve()
    horizontalSpacing := Max(4, Min(horizontalSpacing, 0xFFFF))
    verticalSpacing := Max(4, Min(verticalSpacing, 0xFFFF))
    packedSpacing := (horizontalSpacing & 0xFFFF)
        | ((verticalSpacing & 0xFFFF) << 16)

    FileView.ModifyCol(1, horizontalSpacing)
    DllCall("user32\SendMessageW", "ptr", FileView.Hwnd, "uint", 0x1035,
        "ptr", 0, "ptr", packedSpacing, "ptr") ; LVM_SETICONSPACING
}

GetThumbnailLabelReserve() {
    global FileView, ThumbnailTextLines

    ; Use the ListView's real font metrics so the safety reserve also follows
    ; Windows DPI/font scaling. The fallback matches the 9 pt UI font.
    lineHeight := PanelScale(20)
    hdc := DllCall("user32\GetDC", "ptr", FileView.Hwnd, "ptr")
    if hdc {
        hFont := DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
            "uint", 0x31, "ptr", 0, "ptr", 0, "ptr") ; WM_GETFONT
        oldFont := hFont
            ? DllCall("gdi32\SelectObject", "ptr", hdc, "ptr", hFont, "ptr")
            : 0
        metrics := Buffer(64, 0)
        if DllCall("gdi32\GetTextMetricsW", "ptr", hdc, "ptr", metrics.Ptr, "int")
            lineHeight := Max(1, NumGet(metrics, 0, "int")
                + NumGet(metrics, 16, "int"))
        if oldFont
            DllCall("gdi32\SelectObject", "ptr", hdc, "ptr", oldFont, "ptr")
        DllCall("user32\ReleaseDC", "ptr", FileView.Hwnd, "ptr", hdc)
    }
    return lineHeight * ThumbnailTextLines + Max(8, Round(lineHeight * 0.4))
}

ApplyFileViewLabels(thumbnailMode) {
    global FileView, ItemLabels, ThumbnailTextLines

    shortenLabels := thumbnailMode && ThumbnailTextLines = 1
    hdc := 0
    oldFont := 0
    if shortenLabels {
        hdc := DllCall("user32\GetDC", "ptr", FileView.Hwnd, "ptr")
        if hdc {
            hFont := DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
                "uint", 0x31, "ptr", 0, "ptr", 0, "ptr") ; WM_GETFONT
            if hFont
                oldFont := DllCall("gdi32\SelectObject",
                    "ptr", hdc, "ptr", hFont, "ptr")
        }
    }

    try {
        for row, fullLabel in ItemLabels {
            visibleLabel := shortenLabels
                ? FitThumbnailLabel(fullLabel, hdc)
                : fullLabel
            FileView.Modify(row, "", visibleLabel)
        }
    } finally {
        if hdc {
            if oldFont
                DllCall("gdi32\SelectObject",
                    "ptr", hdc, "ptr", oldFont, "ptr")
            DllCall("user32\ReleaseDC", "ptr", FileView.Hwnd, "ptr", hdc)
        }
    }
}

FitThumbnailLabel(label, hdc) {
    global ThumbnailSize

    ; Native icon labels add a small horizontal margin around the measured
    ; text. Leave six pixels on each side so the complete painted label stays
    ; within the square thumbnail width and cannot touch a neighbouring item.
    maxTextWidth := Max(PanelScale(8), PanelScale(ThumbnailSize - 12))
    measuredWidth := MeasureListViewText(label, hdc)
    if measuredWidth >= 0 && measuredWidth <= maxTextWidth
        return label

    ellipsis := "…"
    ellipsisWidth := MeasureListViewText(ellipsis, hdc)
    if measuredWidth < 0 || ellipsisWidth < 0 {
        ; GetDC is expected to succeed for a live ListView. Keep a conservative
        ; fallback for unusual themes or teardown timing.
        fallbackCharWidth := PanelScale(14)
        fallbackLength := Max(1, Floor(maxTextWidth / fallbackCharWidth))
        return StrLen(label) <= fallbackLength
            ? label
            : SubStr(label, 1, Max(0, fallbackLength - 1)) ellipsis
    }
    if ellipsisWidth > maxTextWidth
        return ellipsis

    low := 0
    high := StrLen(label)
    while low < high {
        middle := Ceil((low + high) / 2)
        candidate := SubStr(label, 1, middle) ellipsis
        if MeasureListViewText(candidate, hdc) <= maxTextWidth
            low := middle
        else
            high := middle - 1
    }
    return SubStr(label, 1, low) ellipsis
}

MeasureListViewText(text, hdc) {
    if !hdc
        return -1
    size := Buffer(8, 0)
    if !DllCall("gdi32\GetTextExtentPoint32W", "ptr", hdc, "wstr", text,
        "int", StrLen(text), "ptr", size.Ptr, "int")
        return -1
    return NumGet(size, 0, "int")
}
