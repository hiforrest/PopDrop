; Process cleanup and native resource release.

Cleanup(*) {
    global DropCallbacks, DataCallbacks, ThumbnailImageList, MainInstanceMutex
    global WorkerRunning, WorkerPid, WorkerRequestPath, WorkerReadyPath, PanelIconHandle
    global FileOperationSinkCallbacks, DropTargetCallbacks
    global OpenAppActionSerialTasks
    global SourceRemovalDialog
    ; Reload/normal process exit must not abandon an in-flight replacement.
    ; Returning nonzero cancels an ordinary AHK exit before cleanup starts.
    if CrossGroupDropBusy() {
        try ShowPanelMsgBox("跨栏文件操作仍在进行中，已取消退出或重载。"
            . "`n请等待明确的操作结果后再退出。", "文件操作进行中", "Icon!")
        return 1
    }
    if !FlushInternalReorderSaves() {
        try ShowPanelMsgBox("排序尚未可靠保存，已取消退出或重载。"
            . "`n请打开面板，点击状态栏重试或放弃未保存顺序。",
            "排序尚未保存", "Icon!")
        return 1
    }
    CrossGroupDropCleanupIntentHooks()
    MainHotkeyTraceFlush()
    FileOpenTraceFlush()
    StopAutoHideWatchdog()
    CancelAutoHideCheck()
    SetTimer(WorkspaceHotkeyReleasePoll, 0)
    SetTimer(InstallWorkspaceHotkeysAfterRelease, 0)
    CleanupAutoHideNativeWatchdog()
    CleanupAutoHideForegroundHook()
    SetTimer(PollWorkerResult, 0)
    SetTimer(EnhanceNextThumbnail, 0)
    CleanupThumbnailCacheWorker()
    SetTimer(FlushWorkspacePerformanceTrace, 0)
    FlushWorkspacePerformanceTrace(true)
    CancelCacheMaintenanceOpportunity()
    FlushPendingActiveWorkspacePersistence()
    FlushDeferredWorkspaceSnapshotWrites(true)
    FlushPendingScanCacheWrite(true)
    CleanupSourceWatchers()
    CancelInactiveWorkspaceScan(false)
    ShutdownRuntimeIndex()
    FinishCudaTextDragCapture(false)
    RestoreCudaTextNoDropCursor()
    CleanupQuickPreview()
    CleanupPreview()
    CleanupPinnedLinkIcons()
    CleanupTextSourcePinIcons()
    CleanupPanelIconButtons()
    CleanupPanelDashedSeparators()
    CleanupPanelSolidRules()
    CleanupWorkspaceTabItemPadding()
    for taskId, task in OpenAppActionSerialTasks {
        try SetTimer(task.PollCallback, 0)
        if task.ProcessHandle
            try DllCall("kernel32\CloseHandle", "ptr", task.ProcessHandle)
    }
    OpenAppActionSerialTasks.Clear()
    if IsObject(SourceRemovalDialog)
        try SourceRemovalDialog.Destroy()
    SourceRemovalDialog := 0
    CleanupExternalTransfers()
    if WorkerRunning && WorkerPid && ProcessExist(WorkerPid)
        try ProcessClose(WorkerPid)
    try FileDelete(WorkerRequestPath)
    if WorkerReadyPath != ""
        && RegExMatch(WorkerReadyPath, "i)\\ready-[0-9A-F-]+$")
        try DirDelete(WorkerReadyPath, true)
    ResetActiveDropSession(false)
    EndIncomingDropGesture(true)
    RevokePanelDropTargets()
    for callbackPtr in DropCallbacks
        CallbackFree(callbackPtr)
    for callbackPtr in DataCallbacks
        CallbackFree(callbackPtr)
    for callbackPtr in FileOperationSinkCallbacks
        CallbackFree(callbackPtr)
    for callbackPtr in DropTargetCallbacks
        CallbackFree(callbackPtr)
    CleanupWorkspaceFileViews()
    CleanupShellSystemImageLists()
    if PanelIconHandle
        DllCall("user32\DestroyIcon", "ptr", PanelIconHandle)
    if MainInstanceMutex
        DllCall("kernel32\CloseHandle", "ptr", MainInstanceMutex)
    DllCall("ole32\OleUninitialize")
}

CleanupWorkspaceFileViews() {
    global WorkspaceFileViewStates, ThumbnailImageList
    global FileViewGroupMetricBases
    imageLists := Map()
    if ThumbnailImageList
        imageLists[ThumbnailImageList] := true
    for _, state in WorkspaceFileViewStates {
        if state.ImageList
            imageLists[state.ImageList] := true
    }
    for imageList, _ in imageLists
        DllCall("comctl32\ImageList_Destroy", "ptr", imageList)
    WorkspaceFileViewStates.Clear()
    FileViewGroupMetricBases.Clear()
    ThumbnailImageList := 0
}

CleanupShellSystemImageLists() {
    global ShellSystemImageLists
    for _, imageList in ShellSystemImageLists {
        if imageList
            try ObjRelease(imageList)
    }
    ShellSystemImageLists.Clear()
}
