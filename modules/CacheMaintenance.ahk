; PopDrop-owned cache lifecycle. The main process owns deletion; the native
; preview helpers share a non-blocking mutex for cache reads/writes/deletion.
; A round snapshots names incrementally, then processes the stable snapshot.
; Checkpoints are atomic and contain no authority to delete: every path and
; policy is checked again against the live filesystem before deletion.

InitializeCacheMaintenance() {
    global CacheDir, CacheMaintenanceDirectory, CacheMaintenanceRound
    CancelCacheMaintenanceOpportunity()
    if CacheMaintenancePathKey(CacheMaintenanceDirectory) != CacheMaintenancePathKey(CacheDir) {
        CacheMaintenanceRound := 0
        CacheMaintenanceDirectory := CacheDir
    }
    ScheduleCacheMaintenanceAfterHide()
}

ScheduleCacheMaintenanceAfterHide() {
    global PanelVisible, CacheDir, CacheMaintenanceTimer
    global CacheMaintenanceGeneration, CacheMaintenanceYieldRequested
    if PanelVisible || CacheDir = ""
        return false
    CancelCacheMaintenanceOpportunity()
    CacheMaintenanceYieldRequested := false
    CacheMaintenanceTimer := RunCacheMaintenanceOpportunity.Bind(++CacheMaintenanceGeneration)
    SetTimer(CacheMaintenanceTimer, -10000)
    return true
}

CancelCacheMaintenanceOpportunity() {
    global CacheMaintenanceTimer, CacheMaintenanceGeneration, CacheMaintenanceYieldRequested
    if IsObject(CacheMaintenanceTimer)
        try SetTimer(CacheMaintenanceTimer, 0)
    CacheMaintenanceTimer := 0
    CacheMaintenanceGeneration += 1
    CacheMaintenanceYieldRequested := true
}

CacheMaintenancePreviewChanged() {
    global CacheMaintenancePreviewDirty, CacheMaintenanceTimer, CacheMaintenanceRunning, PanelVisible
    CacheMaintenancePreviewDirty := true
    if !PanelVisible && !CacheMaintenanceRunning && IsObject(CacheMaintenanceTimer)
        SetTimer(CacheMaintenanceTimer, -10000)
}

RunCacheMaintenanceOpportunity(generation) {
    global PanelVisible, CacheDir, CacheWritable, CacheMaintenanceGeneration
    global CacheMaintenanceTimer, CacheMaintenanceRunning, CacheMaintenanceYieldRequested
    global CacheMaintenanceRound, CacheMaintenancePreviewDirty
    if generation != CacheMaintenanceGeneration || PanelVisible
        return
    delay := 10000
    if CacheMaintenanceRunning || CacheMaintenanceHigherPriorityWorkActive() {
        SetTimer(CacheMaintenanceTimer, -delay)
        return
    }
    CacheMaintenanceRunning := true
    CacheMaintenanceYieldRequested := false
    traceToken := MainHotkeyTraceBegin("cache-maintenance")
    try {
        if !CacheWritable || !CacheMaintenanceSafePath(CacheDir, true)
            throw Error("cache-root-unavailable-or-unsafe")
        if !IsObject(CacheMaintenanceRound)
            CacheMaintenanceRound := CacheMaintenanceLoad(CacheDir)
        round := CacheMaintenanceRound
        if round.CompletedDate != "" && round.CompletedDate != CacheMaintenanceToday()
            round := CacheMaintenanceRound := CacheMaintenanceNewRound(CacheDir)
        if CacheMaintenancePreviewDirty {
            CacheMaintenancePreviewDirty := false
            if round.Preview.State = "Completed" {
                round.Preview := CacheMaintenanceNewCategory()
                round.CompletedDate := ""
                round.CompletedAt := ""
            } else
                round.Preview.Dirty := true
        }
        if round.CompletedDate = "" {
            CacheMaintenanceRunBatch(round)
            CacheMaintenanceSave(round)
        }
        delay := round.CompletedDate != "" ? 900000 : 2000
        if !CacheMaintenanceCategoryReady(round.Runtime) && !CacheMaintenanceCategoryReady(round.Preview)
            delay := round.CompletedDate != "" ? 900000 : 60000
    } catch as err {
        ; Never report completion if the checkpoint could not be committed.
        if IsSet(round) {
            round.CompletedDate := ""
            round.CompletedAt := ""
            round.LastError := err.Message
            try CacheMaintenanceSave(round)
        }
        MainHotkeyTraceMark("cache-maintenance-error", SubStr(err.Message, 1, 200))
        delay := 60000
    } finally {
        CacheMaintenanceRunning := false
        MainHotkeyTraceEnd(traceToken)
        if generation = CacheMaintenanceGeneration && !PanelVisible && IsObject(CacheMaintenanceTimer)
            SetTimer(CacheMaintenanceTimer, -delay)
    }
}

CacheMaintenanceHigherPriorityWorkActive() {
    global WorkerRunning, InactiveScanJob, ScanCacheWritePending, DeferredWorkspaceSnapshotWrites
    global PreviewCacheActive, PreviewHoverCacheQueue, PreviewEnabled, PreviewCacheEnabled, PreviewSession
    global ThumbnailCacheWorkerJob, ThumbnailNativePreviewJob, ForegroundFileJob
    global MainHotkeyActionRunning, SettingsCommitInProgress, ConfigEditInProgress
    global PanelWorkspaceSwitchRunning, PanelRenderInProgress
    if WorkerRunning || IsObject(InactiveScanJob) || ScanCacheWritePending
        || DeferredWorkspaceSnapshotWrites.Count || PreviewCacheActive
        || IsObject(ThumbnailCacheWorkerJob) || IsObject(ThumbnailNativePreviewJob)
        || IsObject(ForegroundFileJob) || MainHotkeyActionRunning
        || PanelWorkspaceSwitchRunning || PanelRenderInProgress
        || SettingsCommitInProgress || ConfigEditInProgress
        || InternalReorderSaveBusy() || CrossGroupDropBusy()
        || PreviewSession.State = "Loading" || PreviewSession.State = "DocumentGenerating"
        return true
    return PreviewHasActiveTransfer()
}

CacheMaintenanceNewCategory() {
    return {State: "Pending", Phase: "Discover", Entries: Map(), Order: [],
        Index: 1, CheckedItems: 0, RemovedItems: 0, SkippedItems: 0, FailedItems: 0,
        BudgetHits: 0, LimitReached: 0, Retry: 0, Dirty: 0, NextAt: "", Reason: "",
        StartedAt: "", CompletedAt: "", Bytes: 0, Count: 0, Finder: 0, ChildFinder: 0,
        ChildActive: 0, ChildUnknown: 0, ChildIdentity: "", SqlCursor: ""}
}

CacheMaintenanceNewRound(root) {
    return {Root: root, StartedAt: A_Now, CompletedDate: "", CompletedAt: "",
        Runtime: CacheMaintenanceNewCategory(), Preview: CacheMaintenanceNewCategory(),
        Turn: "Runtime", LastError: ""}
}

CacheMaintenanceCategoryReady(category) {
    return category.State != "Completed" && (category.NextAt = "" || category.NextAt <= A_Now)
}

CacheMaintenanceRunBatch(round, maxMilliseconds := 150) {
    global CacheMaintenanceYieldRequested
    name := round.Turn
    other := name = "Runtime" ? "Preview" : "Runtime"
    if !CacheMaintenanceCategoryReady(round.%name%)
        name := other
    category := round.%name%
    round.Turn := name = "Runtime" ? "Preview" : "Runtime"
    if CacheMaintenanceCategoryReady(category) {
        if category.State = "RetryPending" || category.State = "Failed" {
            category.Phase := "Discover", category.Entries := Map(), category.Order := []
            category.Index := 1, category.Bytes := 0, category.Count := 0
            category.Finder := 0, category.ChildFinder := 0, category.Retry := 0
            category.ChildActive := 0, category.ChildUnknown := 0, category.ChildIdentity := "", category.SqlCursor := ""
        }
        category.State := "InProgress", category.NextAt := "", category.LimitReached := 0
        if category.StartedAt = ""
            category.StartedAt := A_Now
        limits := {StartedTick: A_TickCount, Inspected: 0, Deleted: 0,
            MaxInspected: 256, MaxDeleted: 24, MaxMilliseconds: maxMilliseconds,
            Root: round.Root, Yielded: false, LimitReached: false}
        try {
            CacheMaintenanceSave(round)
            ; Checkpoint I/O is not a reason to starve the next work item.
            limits.StartedTick := A_TickCount
            while CacheMaintenanceCanContinue(limits) {
                if category.Phase = "Discover" {
                    if !CacheMaintenanceDiscover(round, name, category, limits) {
                        CacheMaintenancePrepare(category, name)
                        category.Phase := "Process"
                    }
                } else if category.Phase = "Process" {
                    if category.Index > category.Order.Length {
                        category.Phase := name = "Runtime" ? "SQLite" : "Finish"
                        continue
                    }
                    if CacheMaintenanceProcess(round, name, category, limits) {
                        category.Index += 1
                        category.ChildFinder := 0, category.ChildActive := 0, category.ChildUnknown := 0, category.ChildIdentity := ""
                    }
                } else if category.Phase = "SQLite" {
                    if CacheMaintenancePruneSQLite(category, limits)
                        category.Phase := "Finish"
                } else {
                    if category.Retry || category.Dirty {
                        category.State := "RetryPending"
                        category.NextAt := DateAdd(A_Now, category.Retry ? 300 : 2, "Seconds")
                        category.Dirty := 0
                    } else {
                        category.State := "Completed", category.CompletedAt := A_Now
                        category.Entries := Map(), category.Order := [], category.Index := 1
                    }
                    break
                }
            }
            if category.State = "InProgress" {
                category.State := limits.Yielded ? "Yielded" : "Partial"
                category.LimitReached := limits.LimitReached ? 1 : 0
                category.BudgetHits += category.LimitReached
            }
        } catch as err {
            category.State := "Failed", category.Reason := err.Message
            category.NextAt := DateAdd(A_Now, 300, "Seconds")
            category.Finder := 0, category.ChildFinder := 0
        }
    }
    if round.Runtime.State = "Completed" && round.Preview.State = "Completed" {
        round.CompletedDate := CacheMaintenanceToday(), round.CompletedAt := A_Now
    }
    return round
}

CacheMaintenanceCanContinue(limits) {
    global PanelVisible, CacheMaintenanceYieldRequested, CacheDir
    ; Let queued AHK events run at item boundaries, including panel show.
    Sleep(-1)
    if PanelVisible || CacheMaintenanceYieldRequested || CacheMaintenanceHigherPriorityWorkActive()
        || CacheMaintenancePathKey(limits.Root) != CacheMaintenancePathKey(CacheDir) {
        limits.Yielded := true
        return false
    }
    if limits.Inspected >= limits.MaxInspected || limits.Deleted >= limits.MaxDeleted
        || ElapsedTickMilliseconds(limits.StartedTick, A_TickCount) >= limits.MaxMilliseconds {
        limits.LimitReached := true
        return false
    }
    return true
}

; A live enumeration handle avoids repeatedly scanning the first 256 names.
; After restart, the persisted name snapshot is deduplicated during discovery.
class CacheMaintenanceFinder {
    __New(root) {
        this.Root := root, this.Data := Buffer(592, 0), this.Handle := 0
        this.First := true, this.Done := false
    }
    Next() {
        if this.Done
            return 0
        if this.First {
            this.First := false
            this.Handle := DllCall("kernel32\FindFirstFileW", "wstr", this.Root "\*", "ptr", this.Data, "ptr")
            if this.Handle = -1 {
                code := A_LastError
                this.Handle := 0, this.Done := true
                if code != 2 && code != 18
                    throw Error("enumeration-error-" code)
                return 0
            }
        } else if !DllCall("kernel32\FindNextFileW", "ptr", this.Handle, "ptr", this.Data, "int") {
            code := A_LastError
            this.Close()
            if code != 18
                throw Error("enumeration-error-" code)
            return 0
        }
        return {Name: StrGet(this.Data.Ptr + 44, "UTF-16"), Attr: NumGet(this.Data, 0, "uint")}
    }
    Close() {
        if this.Handle
            DllCall("kernel32\FindClose", "ptr", this.Handle)
        this.Handle := 0, this.Done := true
    }
    __Delete() {
        this.Close()
    }
}

CacheMaintenanceDiscover(round, name, category, limits) {
    root := name = "Runtime" ? round.Root : round.Root "\preview-cache-v1"
    if !IsObject(category.Finder) {
        if !DirExist(root) && name = "Preview" && !FileExist(root)
            return false
        if !CacheMaintenanceSafePath(root, true)
            throw Error("unsafe-cache-directory")
        category.Finder := CacheMaintenanceFinder(root)
        category.Dirty := 0
    }
    entry := category.Finder.Next()
    if !IsObject(entry) {
        category.Finder := 0
        return false
    }
    limits.Inspected += 1, category.CheckedItems += 1
    if entry.Name = "." || entry.Name = ".."
        return true
    directory := !!(entry.Attr & 16)
    kind := name = "Runtime" ? CacheMaintenanceNameKind(entry.Name, directory)
        : CacheMaintenancePreviewKind(entry.Name, directory)
    if kind = "" || (entry.Attr & 0x400) {
        category.SkippedItems += 1
        return true
    }
    path := root "\" entry.Name
    info := CacheMaintenanceStat(path)
    if !IsObject(info) {
        CacheMaintenanceRetry(category, "stat-failed: " entry.Name)
        return true
    }
    category.Entries[StrLower(entry.Name)] := {Kind: kind, Stamp: info.Stamp, Bytes: info.Bytes}
    return true
}

CacheMaintenancePrepare(category, name, restore := false) {
    text := "", groups := Map(), groupText := ""
    if !restore
        category.Bytes := 0, category.Count := 0
    for leaf, entry in category.Entries {
        ; Preview temp files precede LRU entries; stable name breaks ties.
        text .= (name = "Preview" ? (entry.Kind = "Preview" ? "1" : "0") entry.Stamp "|" : "") leaf "`n"
        if name = "Preview" && entry.Kind = "Preview" && !restore
            category.Bytes += entry.Bytes, category.Count += 1
        if entry.Kind = "Corrupt" && RegExMatch(leaf, "^index\.db\.corrupt-(\d{14})", &match)
            groups[match[1]] := true
    }
    category.Order := []
    for line in StrSplit(Sort(RTrim(text, "`n"), "D`n"), "`n") {
        if line != ""
            category.Order.Push(name = "Preview" ? StrSplit(line, "|")[2] : line)
    }
    for stamp in groups
        groupText .= stamp "`n"
    category.KeepGroups := Map()
    for stamp in StrSplit(Sort(RTrim(groupText, "`n"), "R D`n"), "`n") {
        if stamp != "" && category.KeepGroups.Count < 3
            category.KeepGroups[stamp] := true
    }
}

CacheMaintenanceProcess(round, name, category, limits) {
    global PreviewCacheMaxMB, PreviewCacheMaxItems, PreviewCacheUnreferencedDays
    leaf := category.Order[category.Index], entry := category.Entries[leaf]
    root := name = "Runtime" ? round.Root : round.Root "\preview-cache-v1"
    path := root "\" leaf
    limits.Inspected += 1, category.CheckedItems += 1
    ; The preview mutex is shared with both native helper sessions. No wait
    ; on the GUI thread, and no lock held across a timer yield.
    lock := name = "Preview" ? CacheMaintenancePreviewLock() : 0
    if name = "Preview" && !lock {
        CacheMaintenanceRetry(category, "preview-cache-busy")
        return true
    }
    previousCritical := A_IsCritical
    Critical("On")
    try {
        if !CacheMaintenanceCanDeleteNow(limits) {
            limits.Yielded := true
            return false
        }
        attr := DllCall("kernel32\GetFileAttributesW", "wstr", path, "uint")
        if attr = 0xFFFFFFFF {
            if A_LastError != 2 && A_LastError != 3
                CacheMaintenanceRetry(category, "attributes-failed: " leaf)
            else if entry.Kind = "Preview"
                category.Bytes -= entry.Bytes, category.Count -= 1
            return true
        }
        directory := !!(attr & 16)
        kind := name = "Runtime" ? CacheMaintenanceNameKind(leaf, directory)
            : CacheMaintenancePreviewKind(leaf, directory)
        if kind != entry.Kind || !CacheMaintenanceSafePath(path, directory) {
            category.SkippedItems += 1, category.Reason := "unsafe-or-changed: " leaf
            return true
        }
        if name = "Runtime" && CacheMaintenancePathIsActive(path) {
            CacheMaintenanceRetry(category, "active: " leaf)
            return true
        }
        info := CacheMaintenanceStat(path)
        if !IsObject(info) {
            CacheMaintenanceRetry(category, "stat-failed: " leaf)
            return true
        }
        age := CacheMaintenanceAge(info.Stamp)
        if kind = "Preview" {
            ; A hit or replacement after discovery invalidates the old LRU
            ; position. Retain it and resnapshot rather than evict on stale data.
            if info.Stamp != entry.Stamp || info.Bytes != entry.Bytes {
                CacheMaintenanceRetry(category, "preview-changed: " leaf)
                category.Bytes += info.Bytes - entry.Bytes
                return true
            }
            eligible := age >= PreviewCacheUnreferencedDays * 86400
                || category.Bytes > PreviewCacheMaxMB * 1048576 || category.Count > PreviewCacheMaxItems
        } else if name = "Preview"
            eligible := age >= 86400
        else if kind = "Corrupt" {
            RegExMatch(leaf, "^index\.db\.corrupt-(\d{14})", &match)
            eligible := CacheMaintenanceAge(match[1]) >= 7 * 86400 || !category.KeepGroups.Has(match[1])
        } else if kind = "V4" {
            if !CacheMaintenanceMigrateV4(path) {
                CacheMaintenanceRetry(category, "v4-migration-unverified")
                return true
            }
            eligible := true
        } else
            eligible := CacheMaintenanceShouldDelete(kind, leaf, age, false, CacheMaintenanceWorkspaceFiles())
        if !eligible && !category.ChildActive {
            category.SkippedItems += 1
            return true
        }
        if directory {
            ; A directory's mtime changes when its own children are removed.
            ; Continue an already-started cleanup, but never recurse or delete
            ; unknown children. The parent is removed only if empty.
            identity := CacheMaintenanceDirectoryIdentity(path)
            if identity = "" || (category.ChildActive && category.ChildIdentity != identity) {
                CacheMaintenanceRetry(category, "scan-directory-changed: " leaf)
                return true
            }
            category.ChildActive := 1, category.ChildIdentity := identity
            return CacheMaintenanceProcessDirectory(path, category, limits)
        }
        if CacheMaintenanceDelete(path, false, category, limits) && kind = "Preview"
            category.Bytes -= entry.Bytes, category.Count -= 1
        return true
    } finally {
        if lock
            CacheMaintenanceReleaseLock(lock)
        Critical(previousCritical)
    }
}

CacheMaintenanceCanDeleteNow(limits) {
    global CacheDir, PanelVisible, CacheMaintenanceYieldRequested
    return !PanelVisible && !CacheMaintenanceYieldRequested
        && CacheMaintenancePathKey(limits.Root) = CacheMaintenancePathKey(CacheDir)
        && !CacheMaintenanceHigherPriorityWorkActive()
}

CacheMaintenanceProcessDirectory(path, category, limits) {
    if limits.Inspected >= limits.MaxInspected
        return false
    if !IsObject(category.ChildFinder)
        category.ChildFinder := CacheMaintenanceFinder(path)
    child := category.ChildFinder.Next()
    if !IsObject(child) {
        category.ChildFinder := 0
        ; Unknown children are not a deletion failure; never attempt to remove
        ; their parent. An unexpected new child still makes handle deletion fail.
        if category.ChildUnknown {
            category.SkippedItems += 1
            category.Reason := "directory-retained: " path
        } else if !CacheMaintenanceDelete(path, true, category, limits)
            category.Reason := "directory-retained: " path
        return true
    }
    limits.Inspected += 1, category.CheckedItems += 1
    if child.Name = "." || child.Name = ".."
        return false
    if (child.Attr & 0x410) || !RegExMatch(child.Name, "i)^(?:source-\d{4}|recent|complete)\.ini(?:\.writing)?$") {
        category.ChildUnknown := 1
        category.SkippedItems += 1, category.Reason := "unknown-scan-child: " child.Name
        return false
    }
    childPath := path "\" child.Name
    if RegExMatch(child.Name, "i)\.writing$") {
        info := CacheMaintenanceStat(childPath)
        if !IsObject(info) || CacheMaintenanceAge(info.Stamp) < 10800 {
            CacheMaintenanceRetry(category, "scan-writing-retained: " child.Name)
            return false
        }
    }
    CacheMaintenanceDelete(childPath, false, category, limits)
    return false
}

CacheMaintenanceNameKind(name, isDirectory) {
    if isDirectory && RegExMatch(name, "i)^(?:ready-[0-9A-F]{16}-[0-9A-F]{8}|inactive-[0-9A-F]{16}-[0-9A-F]{8}\.ready)$")
        return "Transient"
    if isDirectory
        return ""
    if RegExMatch(name, "i)^(?:request-[0-9A-F]{16}-[0-9A-F]{8}\.ini|inactive-[0-9A-F]{16}-[0-9A-F]{8}\.request\.ini|thumbnail-[0-9A-F]{16}-[0-9A-F]{8}\.(?:request|ready)\.ini|fgfile-[0-9A-F]{8}-[0-9A-F]{4,8}\.result)$")
        return "Transient"
    if RegExMatch(name, "i)^(?:workspace-[0-9A-F]{8}\.ini\.writing(?:\.writing)?|thumbnail-[0-9A-F]{16}-[0-9A-F]{8}\.ready\.ini\.writing|fgfile-[0-9A-F]{8}-[0-9A-F]{4,8}\.result\.writing|\.write-test-\d+|cache-maintenance-\d+-\d+-\d+\.writing)$")
        return "Writing"
    if RegExMatch(name, "i)^scan-cache-v[1-3]\.ini$")
        return "Legacy"
    if StrLower(name) = "scan-cache-v4.ini"
        return "V4"
    if RegExMatch(name, "i)^workspace-[0-9A-F]{8}\.ini$")
        return "Workspace"
    if RegExMatch(name, "i)^index\.db\.corrupt-\d{14}(?:-(?:wal|shm))?$")
        return "Corrupt"
    return ""
}

CacheMaintenancePreviewKind(name, directory) {
    if directory
        return ""
    if RegExMatch(name, "i)^[0-9a-f]{64}\.(?:png|jpg)$")
        return "Preview"
    ; Only .writing has a confirmed producer in the supplied source.
    if RegExMatch(name, "i)^[0-9a-f]{64}\.(?:png|jpg)\.writing$")
        return "Writing"
    return ""
}

CacheMaintenanceShouldDelete(kind, name, ageSeconds, active, validWorkspaceFiles) {
    if active
        return false
    if kind = "Transient"
        return ageSeconds >= 900
    if kind = "Writing"
        return ageSeconds >= 10800
    if kind = "Legacy"
        return ageSeconds >= 86400
    if kind = "Workspace"
        return !validWorkspaceFiles.Has(StrLower(name)) && ageSeconds >= 7 * 86400
    return false
}

CacheMaintenanceWorkspaceFiles() {
    global Workspaces
    names := Map()
    for workspace in Workspaces
        names[StrLower("workspace-" HashString(StrLower(workspace.Id)) ".ini")] := true
    return names
}

CacheMaintenanceWorkerKey(path) {
    SplitPath(path, &leaf)
    if RegExMatch(leaf, "i)^(?:request|ready)-([0-9A-F]{16}-[0-9A-F]{8})(?:\.ini)?$", &m)
        return "scan-" StrLower(m[1])
    if RegExMatch(leaf, "i)^((?:inactive|thumbnail)-[0-9A-F]{16}-[0-9A-F]{8}|fgfile-[0-9A-F]{8}-[0-9A-F]{4,8})\.", &m)
        return StrLower(m[1])
    return ""
}

; Workers hold a named object for their entire lifetime, even if the main
; process crashes. A new main process will not delete their IPC artifacts.
CacheMaintenanceWorkerGuard(path) {
    key := CacheMaintenanceWorkerKey(path)
    if key = ""
        return 0
    return DllCall("kernel32\CreateMutexW", "ptr", 0, "int", 0, "wstr", "Local\PopDrop.CacheWorker." key, "ptr")
}

CacheMaintenancePathIsActive(path) {
    global WorkerRequestPath, WorkerReadyPath, InactiveScanJob, ThumbnailCacheWorkerJob, ForegroundFileJob
    key := CacheMaintenancePathKey(path)
    for active in [WorkerRequestPath, WorkerReadyPath]
        if active != "" && key = CacheMaintenancePathKey(active)
            return true
    for job in [InactiveScanJob, ThumbnailCacheWorkerJob, ForegroundFileJob] {
        if !IsObject(job)
            continue
        for prop in ["RequestPath", "ReadyPath", "ReadyWritingPath", "ResultPath"]
            if HasProp(job, prop) && (key = CacheMaintenancePathKey(job.%prop%) || key = CacheMaintenancePathKey(job.%prop% ".writing"))
                return true
    }
    workerKey := CacheMaintenanceWorkerKey(path)
    if workerKey != "" {
        handle := DllCall("kernel32\OpenMutexW", "uint", 0x100000, "int", 0, "wstr", "Local\PopDrop.CacheWorker." workerKey, "ptr")
        code := A_LastError
        if handle {
            DllCall("kernel32\CloseHandle", "ptr", handle)
            return true
        }
        if code != 2
            return true
    }
    return false
}

CacheMaintenancePathKey(path) {
    return StrLower(RTrim(StrReplace(path, "/", "\"), "\"))
}

CacheMaintenanceSafePath(path, directory) {
    ; Reject non-local, non-canonical paths and every reparse ancestor.
    if !RegExMatch(path, "i)^[a-z]:\\[^\\]") || InStr(path, "/")
        return false
    full := Buffer(65536, 0)
    size := DllCall("kernel32\GetFullPathNameW", "wstr", path, "uint", 32768, "ptr", full, "ptr", 0, "uint")
    if !size || size >= 32768 || CacheMaintenancePathKey(StrGet(full)) != CacheMaintenancePathKey(path)
        return false
    current := path
    first := true
    while StrLen(current) > 3 {
        attr := DllCall("kernel32\GetFileAttributesW", "wstr", current, "uint")
        if attr = 0xFFFFFFFF || (attr & 0x400) || (!!(attr & 16) != (first ? directory : true))
            return false
        first := false
        SplitPath(current, , &parent)
        if parent = current || parent = ""
            return false
        current := parent
    }
    return true
}

CacheMaintenanceDirectoryIdentity(path) {
    handle := DllCall("kernel32\CreateFileW", "wstr", path, "uint", 0x80,
        "uint", 7, "ptr", 0, "uint", 3, "uint", 0x02200000, "ptr", 0, "ptr")
    if handle = -1
        return ""
    try {
        info := Buffer(52, 0)
        if !DllCall("kernel32\GetFileInformationByHandle", "ptr", handle, "ptr", info, "int")
            || (NumGet(info, 0, "uint") & 0x400)
            return ""
        return Format("{:08X}-{:08X}-{:08X}", NumGet(info, 28, "uint"), NumGet(info, 44, "uint"), NumGet(info, 48, "uint"))
    } finally DllCall("kernel32\CloseHandle", "ptr", handle)
}

CacheMaintenanceStat(path) {
    try {
        modified := FileGetTime(path, "M")
        access := FileGetTime(path, "A")
        ; Explicit native touches update both times. Older caches also have
        ; an explicit access timestamp, so keep the newer of the two.
        stamp := InStr(path, "\preview-cache-v1\") && CacheMaintenancePreviewKind(GetFileName(path), false) = "Preview"
            ? (access > modified ? access : modified) : modified
        return {Stamp: stamp, Bytes: DirExist(path) ? 0 : FileGetSize(path)}
    } catch
        return 0
}

CacheMaintenanceAge(stamp) {
    if !RegExMatch(stamp, "^\d{14}$")
        return 0
    try return Max(0, DateDiff(A_Now, stamp, "Seconds"))
    catch
        return 0
}

CacheMaintenanceRetry(category, reason) {
    category.FailedItems += 1, category.Retry := 1, category.Reason := reason
}

CacheMaintenanceDelete(path, directory, category, limits, nonemptyAllowed := false) {
    if limits.Deleted >= limits.MaxDeleted
        return false
    limits.Deleted += 1
    if !CacheMaintenanceSafePath(path, directory) {
        category.SkippedItems += 1, category.Reason := "unsafe-delete: " path
        return false
    }
    ; Open the exact object with exclusive sharing, refuse reparse points,
    ; verify its resolved path, and delete by handle (not a second path lookup).
    handle := DllCall("kernel32\CreateFileW", "wstr", path, "uint", 0x10080,
        "uint", 0, "ptr", 0, "uint", 3, "uint", 0x02200000, "ptr", 0, "ptr")
    if handle = -1 {
        code := A_LastError
        if code != 2 && code != 3
            CacheMaintenanceRetry(category, "open-delete-" code ": " path)
        return false
    }
    try {
        final := Buffer(65536, 0), info := Buffer(52, 0)
        length := DllCall("kernel32\GetFinalPathNameByHandleW", "ptr", handle, "ptr", final, "uint", 32768, "uint", 0, "uint")
        if !length || length >= 32768 || CacheMaintenancePathKey(SubStr(StrGet(final), 5)) != CacheMaintenancePathKey(path)
            || !DllCall("kernel32\GetFileInformationByHandle", "ptr", handle, "ptr", info, "int")
            || (NumGet(info, 0, "uint") & 0x400) {
            category.SkippedItems += 1, category.Reason := "unsafe-handle: " path
            return false
        }
        disposition := Buffer(1, 1)
        if !DllCall("kernel32\SetFileInformationByHandle", "ptr", handle, "int", 4, "ptr", disposition, "uint", 1, "int") {
            code := A_LastError
            if nonemptyAllowed && code = 145
                category.SkippedItems += 1
            else
                CacheMaintenanceRetry(category, "delete-" code ": " path)
            return false
        }
        category.RemovedItems += 1
        return true
    } finally DllCall("kernel32\CloseHandle", "ptr", handle)
}

CacheMaintenancePreviewLock() {
    handle := DllCall("kernel32\CreateMutexW", "ptr", 0, "int", 0, "wstr", "Local\PopDrop.PreviewCache.v1", "ptr")
    if !handle
        return 0
    result := DllCall("kernel32\WaitForSingleObject", "ptr", handle, "uint", 0, "uint")
    if result = 0 || result = 0x80
        return handle
    DllCall("kernel32\CloseHandle", "ptr", handle)
    return 0
}

CacheMaintenanceReleaseLock(handle) {
    DllCall("kernel32\ReleaseMutex", "ptr", handle)
    DllCall("kernel32\CloseHandle", "ptr", handle)
}

CacheMaintenanceToday() {
    return FormatTime(A_Now, "yyyyMMdd")
}

; The INI remains human-readable. Entry sections are read with FileRead rather
; than the Win32 profile section size limit. Only known leaf names are loaded.
CacheMaintenanceLoad(root) {
    round := CacheMaintenanceNewRound(root)
    path := root "\cache-maintenance.ini"
    if !FileExist(path)
        return round
    if !CacheMaintenanceSafePath(path, false)
        throw Error("unsafe-maintenance-state")
    try {
        data := FileRead(path, "RAW")
        if data.Size < 2 || Mod(data.Size, 2) || NumGet(data, 0, "ushort") != 0xFEFF
            throw Error("invalid-checkpoint-encoding")
        raw := StrGet(data.Ptr + 2, (data.Size - 2) // 2, "UTF-16")
        if !RegExMatch(raw, "s)^(.*);Checksum=([0-9A-F]{8})\r\n$", &checksum)
            || CacheMaintenanceChecksum(checksum[1]) != checksum[2]
            throw Error("invalid-checkpoint-checksum")
        ; Parse metadata from the same checksum-verified bytes, rather than
        ; reopening the path through the Windows profile cache.
        sections := Map(), current := ""
        for line in StrSplit(checksum[1], "`n", "`r") {
            if RegExMatch(line, "^\[(.+)\]$", &heading) {
                current := heading[1]
                if current = "Maintenance" || current = "Runtime" || current = "Preview"
                    sections[current] := Map()
                continue
            }
            if !sections.Has(current) || !InStr(line, "=")
                continue
            pair := StrSplit(line, "=", , 2)
            sections[current][pair[1]] := pair[2]
        }
        if !sections.Has("Maintenance") || !sections.Has("Runtime") || !sections.Has("Preview")
            || sections["Maintenance"].Get("Version", "") != "2"
            throw Error("legacy-or-unknown-maintenance-state")
        for key in ["StartedAt", "CompletedDate", "CompletedAt", "Turn", "LastError"]
            round.%key% := sections["Maintenance"].Get(key, round.%key%)
        if round.Turn != "Runtime" && round.Turn != "Preview"
            throw Error("invalid-turn")
        for name in ["Runtime", "Preview"] {
            category := round.%name%
            for key in ["State", "Phase", "NextAt", "Reason", "StartedAt", "CompletedAt", "SqlCursor", "ChildIdentity"]
                category.%key% := sections[name].Get(key, category.%key%)
            for key in ["Index", "CheckedItems", "RemovedItems", "SkippedItems", "FailedItems", "BudgetHits", "LimitReached", "Retry", "Dirty", "Bytes", "Count", "ChildActive", "ChildUnknown"] {
                category.%key% := Integer(sections[name].Get(key, category.%key%))
                if category.%key% < 0
                    throw Error("invalid-counter")
            }
            if !RegExMatch(category.State, "^(Pending|InProgress|Partial|Yielded|RetryPending|Completed|Failed)$")
                || !RegExMatch(category.Phase, "^(Discover|Process|SQLite|Finish)$") || category.Index < 1
                throw Error("invalid-phase")
        }
        section := ""
        for line in StrSplit(checksum[1], "`n", "`r") {
            if RegExMatch(line, "^\[(Runtime|Preview)Entries\]$", &m) {
                section := m[1]
                continue
            }
            if SubStr(line, 1, 1) = "[" {
                section := ""
                continue
            }
            if section = "" || line = ""
                continue
            if !RegExMatch(line, "^([^=]+)=(\w+)\|(\d{14})\|(\d+)$", &m)
                throw Error("invalid-entry")
            kind := section = "Runtime" ? CacheMaintenanceNameKind(m[1], false) : CacheMaintenancePreviewKind(m[1], false)
            if kind = "" && section = "Runtime"
                kind := CacheMaintenanceNameKind(m[1], true)
            if kind = "" || kind != m[2]
                throw Error("invalid-entry-kind")
            round.%section%.Entries[StrLower(m[1])] := {Kind: kind, Stamp: m[3], Bytes: Integer(m[4])}
        }
        for name in ["Runtime", "Preview"] {
            category := round.%name%
            if category.Phase != "Discover" && category.State != "Completed" {
                CacheMaintenancePrepare(category, name, true)
                if category.Index > category.Order.Length + 1
                    throw Error("invalid-cursor")
            }
        }
        if round.CompletedDate != "" && (round.Runtime.State != "Completed" || round.Preview.State != "Completed" || !RegExMatch(round.CompletedDate, "^\d{8}$"))
            throw Error("invalid-completion")
        return round
    } catch as err {
        round := CacheMaintenanceNewRound(root)
        round.LastError := "state-rebuilt: " err.Message
        return round
    }
}

CacheMaintenanceSave(round) {
    if !CacheMaintenanceSafePath(round.Root, true)
        throw Error("unsafe-checkpoint-root")
    path := round.Root "\cache-maintenance.ini"
    temp := round.Root "\cache-maintenance-" DllCall("kernel32\GetCurrentProcessId", "uint") "-" A_TickCount "-" Random(1, 2147483647) ".writing"
    if FileExist(path) && !CacheMaintenanceSafePath(path, false)
        throw Error("unsafe-checkpoint-path")
    runtime := round.Runtime, preview := round.Preview
    state := round.CompletedDate != "" ? "Completed" : "Partial"
    if state != "Completed" {
        for candidate in ["InProgress", "Failed", "RetryPending", "Yielded", "Partial", "Pending"] {
            if runtime.State = candidate || preview.State = candidate {
                state := candidate
                break
            }
        }
    }
    text := "[Maintenance]`r`nVersion=2`r`nState=" state "`r`n"
    for key in ["StartedAt", "CompletedDate", "CompletedAt", "Turn", "LastError"]
        text .= key "=" CacheMaintenanceOneLine(round.%key%) "`r`n"
    for key in ["CheckedItems", "RemovedItems", "SkippedItems", "FailedItems", "BudgetHits"]
        text .= key "=" (runtime.%key% + preview.%key%) "`r`n"
    text .= "LimitReached=" (state = "Completed" ? 0 : Max(runtime.LimitReached, preview.LimitReached)) "`r`n"
    for name in ["Runtime", "Preview"] {
        category := round.%name%
        text .= "`r`n[" name "]`r`n"
        for key in ["State", "Phase", "NextAt", "Reason", "StartedAt", "CompletedAt", "SqlCursor", "ChildIdentity", "Index", "CheckedItems", "RemovedItems", "SkippedItems", "FailedItems", "BudgetHits", "LimitReached", "Retry", "Dirty", "Bytes", "Count", "ChildActive", "ChildUnknown"]
            text .= key "=" CacheMaintenanceOneLine(category.%key%) "`r`n"
        text .= "`r`n[" name "Entries]`r`n"
        for leaf, entry in category.Entries
            text .= leaf "=" entry.Kind "|" entry.Stamp "|" entry.Bytes "`r`n"
    }
    text .= ";Checksum=" CacheMaintenanceChecksum(text) "`r`n"
    ; CREATE_NEW prevents truncating a pre-existing file/hardlink. UTF-16
    ; with BOM keeps the diagnostics readable by Windows INI tools.
    data := Buffer((StrLen(text) + 2) * 2, 0)
    NumPut("ushort", 0xFEFF, data, 0)
    StrPut(text, data.Ptr + 2, StrLen(text) + 1, "UTF-16")
    bytes := (StrLen(text) + 1) * 2
    handle := DllCall("kernel32\CreateFileW", "wstr", temp, "uint", 0x40000000,
        "uint", 0, "ptr", 0, "uint", 1, "uint", 0x00200000, "ptr", 0, "ptr")
    if handle = -1
        throw Error("checkpoint-open-failed")
    try {
        written := 0
        if !DllCall("kernel32\WriteFile", "ptr", handle, "ptr", data, "uint", bytes, "uint*", &written, "ptr", 0, "int")
            || written != bytes || !DllCall("kernel32\FlushFileBuffers", "ptr", handle, "int")
            throw Error("checkpoint-write-failed")
    } finally DllCall("kernel32\CloseHandle", "ptr", handle)
    if !DllCall("kernel32\MoveFileExW", "wstr", temp, "wstr", path, "uint", 9, "int")
        throw Error("checkpoint-replace-failed")
}

CacheMaintenanceChecksum(text) {
    data := Buffer((StrLen(text) + 1) * 2, 0)
    StrPut(text, data, "UTF-16")
    return Format("{:08X}", DllCall("ntdll\RtlComputeCrc32", "uint", 0, "ptr", data, "uint", StrLen(text) * 2, "uint"))
}

CacheMaintenanceOneLine(value) {
    return SubStr(StrReplace(StrReplace(String(value), "`r", " "), "`n", " "), 1, 500)
}

CacheMaintenancePruneSQLite(category, limits) {
    global Workspaces, CacheDir, RuntimeIndexAvailable
    if !RuntimeIndexAvailable && !FileExist(CacheDir "\index.db")
        return true
    if !CacheMaintenanceSafePath(CacheDir "\index.db", false) {
        CacheMaintenanceRetry(category, "unsafe-index")
        return true
    }
    previousCritical := A_IsCritical
    Critical("On")
    try {
        if !CacheMaintenanceCanDeleteNow(limits) {
            limits.Yielded := true
            return false
        }
        result := RuntimeIndexPruneWorkspaceSnapshots(Workspaces, category.SqlCursor)
        limits.Inspected += 1, category.CheckedItems += result.Checked
        if !result.Ok {
            CacheMaintenanceRetry(category, "sqlite-prune-failed")
            return true
        }
        category.SqlCursor := result.Cursor
        limits.Deleted += result.Removed, category.RemovedItems += result.Removed
        return !result.More
    } finally Critical(previousCritical)
}

; Migrate only a structurally complete, currently identifiable workspace.
; Never overwrite a different current snapshot. A restart after the durable
; move can verify the same destination and finish deleting the source.
CacheMaintenanceMigrateV4(path) {
    global CacheDir, RuntimeIndexAvailable
    ; A maintenance migration must not initiate recovery of an existing
    ; unavailable database just to prove that a legacy cache is deletable.
    indexPath := CacheDir "\index.db"
    if FileExist(indexPath) && (!RuntimeIndexAvailable || !CacheMaintenanceSafePath(indexPath, false))
        return false
    source := ReadScanResult(path)
    if !IsObject(source) || source.Version != 4 || source.Kind != "Snapshot" || source.WorkspaceId = "" || source.Fingerprint = ""
        return false
    workspace := FindWorkspace(source.WorkspaceId)
    if !IsObject(workspace) || !WorkspaceSnapshotFingerprintCurrent(source.WorkspaceId, source.Fingerprint)
        || !IsScanResultStructurallyComplete(source, workspace.Value.Sources)
        return false
    target := CacheDir "\workspace-" HashString(StrLower(source.WorkspaceId)) ".ini"
    if FileExist(target) {
        if !CacheMaintenanceSafePath(target, false)
            return false
        existing := ReadScanResult(target, "", source.Fingerprint, source.WorkspaceId)
        if !IsObject(existing) || existing.Version != 5 || !CacheMaintenanceSnapshotsEqual(source, existing)
            return false
    } else {
        temp := target ".writing"
        if FileExist(temp) || FileExist(temp ".writing")
            return false
        try {
            WriteScanResultAtomic(source, temp, true)
            if !CacheMaintenanceSnapshotsEqual(source, ReadScanResult(temp, "", source.Fingerprint, source.WorkspaceId))
                return false
            handle := DllCall("kernel32\CreateFileW", "wstr", temp, "uint", 0x40000000, "uint", 0, "ptr", 0, "uint", 3, "uint", 0x00200000, "ptr", 0, "ptr")
            if handle = -1
                return false
            try flushed := DllCall("kernel32\FlushFileBuffers", "ptr", handle, "int")
            finally DllCall("kernel32\CloseHandle", "ptr", handle)
            if !flushed || !DllCall("kernel32\MoveFileExW", "wstr", temp, "wstr", target, "uint", 8, "int")
                return false
        } catch
            return false
    }
    if FileExist(CacheDir "\index.db") && !CacheMaintenanceSafePath(CacheDir "\index.db", false)
        return false
    return CacheMaintenanceSnapshotsEqual(source, LoadWorkspaceSnapshot(source.WorkspaceId, source.Fingerprint))
}

CacheMaintenanceSnapshotsEqual(left, right) {
    if !IsObject(right) || left.Fingerprint != right.Fingerprint || StrLower(left.WorkspaceId) != StrLower(right.WorkspaceId)
        || left.Folders.Length != right.Folders.Length || left.Recent.Length != right.Recent.Length
        return false
    for i, folder in left.Folders {
        other := right.Folders[i]
        if folder.Name != other.Name || folder.Path != other.Path || folder.State != other.State || folder.Files.Length != other.Files.Length
            return false
        for j, item in folder.Files
            for prop in ["Path", "Name", "Modified", "IsDirectory", "TimeKind"]
                if item.%prop% != other.Files[j].%prop%
                    return false
    }
    for i, item in left.Recent
        for prop in ["Path", "Name", "Modified"]
            if item.%prop% != right.Recent[i].%prop%
                return false
    return true
}
