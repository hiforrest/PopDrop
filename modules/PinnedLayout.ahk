; Ticket 06: logical pinned layout. BreakAfter contains one-based boundaries
; between real pins; paths remain the only entries seen by file/scan operations.

ParsePinnedBreaks(raw, count) {
    result := []
    if raw = "" || count < 2
        return result
    seen := Map()
    for token in StrSplit(raw, ",") {
        token := Trim(token)
        if !RegExMatch(token, "^\d{1,9}$")
            continue
        index := Integer(token)
        if index >= 1 && index < count
            seen[index] := true
    }
    Loop count - 1 {
        if seen.Has(A_Index)
            result.Push(A_Index)
    }
    return result
}

PinnedBreakSignature(breaks) {
    return JoinArray(breaks, ",")
}

WorkspacePinnedBreaks(workspace) {
    return HasProp(workspace, "PinnedBreaks") ? workspace.PinnedBreaks : []
}

ActivePinnedBreaks() {
    global Workspaces, ActiveWorkspaceId
    found := FindWorkspace(ActiveWorkspaceId, Workspaces)
    return IsObject(found) ? WorkspacePinnedBreaks(found.Value) : []
}

ActivePinnedVisualBreaks() {
    global ViewMode
    return !IsTextWorkspace() && ViewMode != "List" ? ActivePinnedBreaks() : []
}

PinnedSegmentForIndex(index, breaks) {
    segment := 1
    for boundary in breaks {
        if index <= boundary
            break
        segment += 1
    }
    return segment
}

ChangePinnedLayoutBreak(paths, breaks, path, insert) {
    index := FindPathIndex(paths, path)
    if !index || index >= paths.Length
        return 0
    result := []
    found := false
    for boundary in breaks {
        if boundary = index
            found := true
        else
            result.Push(boundary)
    }
    if insert = found
        return 0
    if insert
        result.Push(index)
    return ParsePinnedBreaks(PinnedBreakSignature(result), paths.Length)
}

IsPinnedLayoutMove(sourceIndex, targetIndex, placeAfter, breaks) {
    return sourceIndex > 0 && targetIndex > 0 && sourceIndex != targetIndex
        && (IsReorderMove(sourceIndex, targetIndex, placeAfter)
            || PinnedSegmentForIndex(sourceIndex, breaks)
                != PinnedSegmentForIndex(targetIndex, breaks))
}

BuildPinnedLayoutMove(paths, breaks, sourcePath, targetPath, placeAfter) {
    sourceIndex := FindPathIndex(paths, sourcePath)
    targetIndex := FindPathIndex(paths, targetPath)
    if !IsPinnedLayoutMove(sourceIndex, targetIndex, placeAfter, breaks)
        return 0
    if !breaks.Length {
        order := BuildReorderedPaths(paths, sourcePath, targetPath, placeAfter)
        return IsObject(order) ? {Paths: order, Breaks: []} : 0
    }

    segments := [[]]
    nextBoundary := 1
    for index, path in paths {
        segments[segments.Length].Push(path)
        if nextBoundary <= breaks.Length && index = breaks[nextBoundary] {
            segments.Push([])
            nextBoundary += 1
        }
    }
    source := segments[PinnedSegmentForIndex(sourceIndex, breaks)]
    target := segments[PinnedSegmentForIndex(targetIndex, breaks)]
    moved := source.RemoveAt(FindPathIndex(source, sourcePath))
    at := FindPathIndex(target, targetPath)
    target.InsertAt(at + (placeAfter ? 1 : 0), moved)
    order := [], nextBreaks := []
    for segment in segments {
        if !segment.Length
            continue
        if order.Length
            nextBreaks.Push(order.Length)
        for path in segment
            order.Push(path)
    }
    return {Paths: order, Breaks: nextBreaks}
}

; Ordinary pin operations preserve the group of surviving items, remove empty
; groups, and place new prepended pins in the first segment. Rename/move callers
; may supply confirmed Shell path mappings, so a rename is not a new pin.
ProjectPinnedBreaks(oldPaths, oldBreaks, newPaths, mappings := 0) {
    result := []
    if !oldBreaks.Length || newPaths.Length < 2
        return result
    groups := Map()
    segment := 1, cursor := 1
    for index, path in oldPaths {
        if IsObject(mappings) {
            mapped := ResolveMovedPathMapping(path, mappings)
            if mapped != ""
                path := mapped
        }
        key := PathKey(path)
        if !groups.Has(key)
            groups[key] := segment
        if cursor <= oldBreaks.Length && index = oldBreaks[cursor] {
            segment += 1
            cursor += 1
        }
    }
    previous := 0
    for index, path in newPaths {
        key := PathKey(path)
        group := groups.Has(key) ? groups[key] : 1
        if previous && group != previous
            result.Push(index - 1)
        previous := group
    }
    return result
}

LoadWorkspacePinnedBreaks(workspaceId, count) {
    global ConfigPath
    raw := IniRead(ConfigPath, "WorkspacePinned:" workspaceId, "BreakAfter", "")
    return ParsePinnedBreaks(raw, count)
}

; All logical pinned rows still belong to business group 1. Native headerless
; segments have a separate reserved ID range, not source IDs or file rows.
PinnedNativeGroupId(segment) {
    return segment = 1 ? 1 : 0x40000000 + segment
}

IsPinnedNativeGroupId(groupId) {
    return groupId = 1 || groupId > 0x40000001
}

NativePinnedSegmentCount(hwnd) {
    count := 1
    while DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x10A1,
        "ptr", PinnedNativeGroupId(count + 1), "ptr", 0, "int")
        count += 1 ; LVM_HASGROUP
    return count
}

; Reassign only native group membership. The ListView retains its actual
; item count, HWND, images, row numbers and selection. In details view use
; one native group, retaining the saved boundaries for icon view.
ApplyPinnedNativeLayout(breaks, count) {
    global FileView, ItemOpenContexts, GroupDropTargets
    if !count || !IsObject(FileView) || !ItemOpenContexts.Has(1)
        || ItemOpenContexts[1].Area != "Pinned"
        return true
    hwnd := FileView.Hwnd
    oldCount := NativePinnedSegmentCount(hwnd)
    desiredCount := breaks.Length + 1
    descriptor := GroupDropTargets.Has(1) ? GroupDropTargets[1] : 0
    signature := PinnedBreakSignature(breaks)
    if oldCount = desiredCount && IsObject(descriptor)
        && HasProp(descriptor, "NativeBreakSignature")
        && descriptor.NativeBreakSignature = signature
        return true
    if oldCount = 1 && desiredCount = 1 {
        if IsObject(descriptor) {
            descriptor.NativeSegmentCount := 1
            descriptor.NativeBreakSignature := ""
            descriptor.NativeBreakRows := Map()
        }
        return true
    }
    if !ItemOpenContexts.Has(count) || ItemOpenContexts[count].Area != "Pinned"
        return false
    if IsObject(descriptor)
        descriptor.NativeBreakSignature := "invalid"

    ; A native group's visual member order is not the ListView item-index
    ; order after incremental LVIF_GROUPID changes. In particular a row
    ; entering an already populated continuation may be appended after its
    ; later-indexed neighbour. Empty the existing pinned groups first; the
    ; new groups then receive their members in ascending logical row order.
    ; The temporary group exists only inside the caller's redraw suspension.
    stagingId := 0x40000001
    staged := oldCount > 1
    states := []
    selectionMark := 0
    if staged {
        selectionMark := DllCall("user32\SendMessageW", "ptr", hwnd,
            "uint", 0x1042, "ptr", 0, "ptr", 0, "int")
        Loop count
            states.Push(DllCall("user32\SendMessageW", "ptr", hwnd,
                "uint", 0x102C, "ptr", A_Index - 1, "ptr", 0x3, "uint"))
        if InsertListGroup(stagingId, "", false, true) < 0
            return false
        Loop count {
            if !SetListItemGroup(A_Index, stagingId)
                return false
        }
    }

    ; New segments go directly after the preceding pinned segment, before
    ; all the source groups. Native IDs for existing sources do not change.
    Loop Max(0, desiredCount - oldCount) {
        segment := oldCount + A_Index
        if InsertListGroup(PinnedNativeGroupId(segment), "", false,
            true, segment - 1) < 0
            return false
    }
    segment := 1
    Loop count {
        row := A_Index
        groupId := PinnedNativeGroupId(segment)
        if NativeListRowGroupId(hwnd, row - 1) != groupId
            && !SetListItemGroup(row, groupId)
            return false
        if segment <= breaks.Length && row = breaks[segment]
            segment += 1
    }
    ; Remove only empty native segments, never the real pinned group or items.
    Loop Max(0, oldCount - desiredCount) {
        segment := oldCount - A_Index + 1
        if DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x1096,
            "ptr", PinnedNativeGroupId(segment), "ptr", 0, "int") < 0
            return false ; LVM_REMOVEGROUP
    }
    if staged {
        if DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x1096,
            "ptr", stagingId, "ptr", 0, "int") < 0
            return false
        ; Group reassignment must not alter the selection or focus of a row
        ; that was not part of the path permutation.
        Loop count {
            actual := DllCall("user32\SendMessageW", "ptr", hwnd,
                "uint", 0x102C, "ptr", A_Index - 1, "ptr", 0x3, "uint")
            if actual != states[A_Index]
                SetInternalReorderNativeState(A_Index, states[A_Index])
        }
        DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x1043,
            "ptr", 0, "ptr", selectionMark, "ptr")
    }
    if IsObject(descriptor) {
        descriptor.NativeSegmentCount := desiredCount
        descriptor.NativeBreakSignature := signature
        descriptor.NativeBreakRows := Map()
        for boundary in breaks
            descriptor.NativeBreakRows[boundary] := true
    }
    ; Native reflow and marker changes can affect untouched rows as well.
    DllCall("user32\InvalidateRect", "ptr", hwnd, "ptr", 0, "int", false)
    return true
}

; Drop resolution and group feedback continue to use a single logical pinned
; rectangle, including the inter-segment gap. Header hit-testing still uses
; the actual first native group header (not the union).
GetLogicalDropGroupRect(hwnd, groupId) {
    global GroupDropTargets, FileView
    rect := GetListGroupRect(hwnd, groupId)
    if !IsObject(rect) || groupId != 1 || !GroupDropTargets.Has(1)
        || !IsObject(FileView) || hwnd != FileView.Hwnd
        return rect
    descriptor := GroupDropTargets[1]
    if !HasProp(descriptor, "NativeSegmentCount")
        || descriptor.NativeSegmentCount < 2
        return rect
    Loop descriptor.NativeSegmentCount - 1 {
        part := GetListGroupRect(hwnd, PinnedNativeGroupId(A_Index + 1))
        if !IsObject(part)
            continue
        rect := {Left: Min(rect.Left, part.Left), Top: Min(rect.Top, part.Top),
            Right: Max(rect.Right, part.Right), Bottom: Max(rect.Bottom, part.Bottom)}
    }
    return rect
}

PinnedBreakMarkerRect(row) {
    global FileView, ItemOpenContexts, GroupDropTargets
    if !GroupDropTargets.Has(1)
        || !HasProp(GroupDropTargets[1], "NativeSegmentCount")
        || GroupDropTargets[1].NativeSegmentCount < 2
        || !IsPinnedItemRow(row) || !IsPinnedItemRow(row + 1)
        return 0
    hwnd := FileView.Hwnd
    descriptor := GroupDropTargets[1]
    if !HasProp(descriptor, "NativeBreakRows") || !descriptor.NativeBreakRows.Has(row)
        return 0
    iconRect := GetFileViewIconBounds(row)
    bounds := GetListItemBounds(hwnd, row)
    if !IsObject(iconRect) || !IsObject(bounds)
        return 0
    dpi := Max(96, DllCall("user32\GetDpiForWindow", "ptr", hwnd, "uint"))
    size := Min(iconRect.Bottom - iconRect.Top, bounds.Right - bounds.Left,
        Max(12, Round(15 * dpi / 96)))
    if size < 8
        return 0
    left := Max(bounds.Left, Min(bounds.Right - size, iconRect.Right + 1))
    top := Max(bounds.Top, iconRect.Top)
    return {Left: left, Top: top, Right: left + size, Bottom: top + size}
}

DrawPinnedBreakMarker(hdc, row) {
    rect := PinnedBreakMarkerRect(row)
    if !IsObject(rect)
        return
    native := Buffer(16, 0)
    NumPut("int", rect.Left, "int", rect.Top, "int", rect.Right,
        "int", rect.Bottom, native)
    brush := DllCall("user32\GetSysColorBrush", "int", 13, "ptr") ; HIGHLIGHT
    DllCall("user32\FillRect", "ptr", hdc, "ptr", native.Ptr, "ptr", brush)
    oldColor := DllCall("gdi32\SetTextColor", "ptr", hdc,
        "uint", DllCall("user32\GetSysColor", "int", 14, "uint"), "uint")
    oldMode := DllCall("gdi32\SetBkMode", "ptr", hdc, "int", 1, "int")
    try DllCall("user32\DrawTextW", "ptr", hdc, "wstr", "↵", "int", -1,
        "ptr", native.Ptr, "uint", 0x25, "int") ; CENTER | VCENTER | SINGLELINE
    finally {
        DllCall("gdi32\SetTextColor", "ptr", hdc, "uint", oldColor)
        DllCall("gdi32\SetBkMode", "ptr", hdc, "int", oldMode)
    }
}

HitTestPinnedBreakMarker(hwnd, x, y) {
    global FileView, GroupDropTargets, ItemPaths
    if !IsObject(FileView) || FileView.Hwnd != hwnd
        || !GroupDropTargets.Has(1)
        || !HasProp(GroupDropTargets[1], "NativeSegmentCount")
        || GroupDropTargets[1].NativeSegmentCount < 2
        || !PointInsideControl(hwnd, x, y)
        return ""
    row := HitTestPinnedReorderRow(hwnd, x, y)
    if !row || !ItemPaths.Has(row)
        return ""
    return PointInListRect(x, y, PinnedBreakMarkerRect(row)) ? ItemPaths[row] : ""
}

EditPinnedBreak(workspaceId, path, insert, *) {
    global ActiveWorkspaceId, PinnedPaths, Workspaces, ViewMode
    if StrLower(workspaceId) != StrLower(ActiveWorkspaceId)
        || IsTextWorkspace() || ViewMode = "List"
        return false
    previousCritical := A_IsCritical
    Critical("On")
    try {
        EnsureReorderConfigCurrent()
        found := FindWorkspace(workspaceId, Workspaces)
        if !IsObject(found)
            return false
        breaks := ChangePinnedLayoutBreak(PinnedPaths,
            WorkspacePinnedBreaks(found.Value), path, insert)
        if !IsObject(breaks)
            return false
        allowLocal := CanUseInternalReorderLocalView()
        QueueInternalReorderSave("pinned", workspaceId, "", PinnedPaths, breaks)
        found.Value.PinnedBreaks := breaks
        RenderInternalReorder("pinned", "", PinnedPaths, allowLocal)
        RefreshInternalReorderSaveStatus()
        return true
    } catch as err {
        ShowPanelMsgBox("换行调整未完成：`n" err.Message,
            "固定项换行", "Iconx")
        RefreshInternalReorderSaveStatus()
        return false
    } finally Critical(previousCritical)
}


; Read the displayed icon geometry, not just LVIF_GROUPID. A successful
; native membership write is insufficient if the group's visual order
; differs from the logical row order. This check runs after redraw is
; re-enabled, only when a segmented layout has been changed.
PinnedNativeVisualOrderMatches(breaks, count) {
    global FileView
    if !IsObject(FileView) || !count
        return true
    if DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
        "uint", 0x108F, "ptr", 0, "ptr", 0, "ptr") != 0
        return true ; LV_VIEW_ICON only
    previous := 0
    segment := 1
    Loop count {
        row := A_Index
        if NativeListRowGroupId(FileView.Hwnd, row - 1) != PinnedNativeGroupId(segment)
            return false
        icon := GetFileViewIconBounds(row)
        if !IsObject(icon)
            icon := GetListItemBounds(FileView.Hwnd, row)
        if !IsObject(icon) || icon.Right <= icon.Left || icon.Bottom <= icon.Top
            return false
        if IsObject(previous) {
            ; Icon centers use the native row pitch. A new natural row may
            ; restart at the left; a manual boundary MUST advance vertically.
            top := icon.Top, priorTop := previous.Top
            if top < priorTop
                || (top = priorTop && icon.Left <= previous.Left)
                || (row > 1 && segment > 1 && row - 1 = breaks[segment - 1]
                    && top <= priorTop)
                return false
        }
        previous := icon
        if segment <= breaks.Length && row = breaks[segment]
            segment += 1
    }
    return true
}
