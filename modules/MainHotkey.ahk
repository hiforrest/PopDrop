; Main shortcut input and action contract. No GUI or timers in the state machine.

class MainHotkeyInputState {
    __New() {
        this.Held := false
        this.LastEdgeTick := -1
        this.First := 0
        this.HoldPress := 0
        this.HoldTimer := 0 ; adapter-owned, never used by the pure decisions
        this.BaseKey := ""
        this.Queue := []
        this.Generation := 0
        this.CancelTick := -1
        this.RegistrationTick := -1
        this.SuspendDepth := 0
        this.LastDecision := "initial"
        this.LastGap := -1
    }

    KeyDown(tick, textAvailable, suppressed := false) {
        this.LastGap := -1
        if tick < this.RegistrationTick || tick < this.LastEdgeTick {
            this.LastDecision := "stale-down"
            return false
        }
        if this.Held {
            this.LastDecision := "repeat"
            return false
        }
        this.Held := true
        this.LastEdgeTick := tick
        if this.SuspendDepth || tick < this.CancelTick {
            this.LastDecision := "cancelled-down"
            return false
        }
        if suppressed {
            ; Consume the physical press, but do not let it start or complete
            ; a double/hold gesture after the foreground changes.
            this.Reset(tick)
            this.LastDecision := "fullscreen-suppressed"
            return false
        }
        first := this.First
        this.HoldPress := 0
        if IsObject(first) {
            elapsed := tick - first.Tick
            this.LastGap := elapsed
            if elapsed >= 0 && elapsed <= MainHotkeyDoubleTolerance() {
                this.First := 0
                ; An unavailable Text target consumes the second edge but
                ; leaves the original single action intact.
                if !textAvailable {
                    this.LastDecision := "double-disabled"
                    return false
                }
                first.Superseded := true
                this.LastDecision := "double"
                return this.Enqueue("Text", tick, "Double")
            }
        }
        this.LastDecision := "single"
        this.First := this.Enqueue("Single", tick, "Single")
        this.HoldPress := this.First
        return this.First
    }

    KeyUp(tick := unset, textAvailable := false) {
        if IsSet(tick) && (tick < this.RegistrationTick || tick < this.LastEdgeTick) {
            this.LastDecision := "stale-up"
            return false
        }
        if !this.Held {
            this.LastDecision := "duplicate-up"
            return false
        }
        ; A release arriving after a blocked deadline is authoritative
        ; historical evidence of the duration. No repeat event is required.
        action := IsSet(tick) ? this.HoldDue(this.HoldPress, tick, textAvailable)
            : false
        this.Held := false
        if IsSet(tick)
            this.LastEdgeTick := tick
        this.HoldPress := 0
        this.LastDecision := IsObject(action) ? "hold-on-release" : "release"
        return action
    }

    HoldDue(press, tick, textAvailable) {
        if !this.Held || this.SuspendDepth || !IsObject(press)
            || !IsObject(this.HoldPress)
            || ObjPtr(press) != ObjPtr(this.HoldPress)
            || !this.IsCurrent(press)
            || tick - press.Tick < MainHotkeyHoldThreshold()
            return false
        this.HoldPress := 0
        ; A disabled target is still exactly one ordinary Single.
        if !textAvailable {
            this.First := 0
            this.LastDecision := "hold-disabled"
            return false
        }
        this.First := 0
        press.Superseded := true
        this.LastDecision := "hold"
        return this.Enqueue("Text", press.Tick + MainHotkeyHoldThreshold(), "Hold")
    }

    Enqueue(kind, tick, source) {
        action := {Kind: kind, Tick: tick, Source: source,
            Generation: this.Generation, Superseded: false}
        this.Queue.Push(action)
        return action
    }

    NeedsForegroundPriority(now) {
        ; This is a scheduling hint only, not another gesture classifier.
        ; A pending action takes priority regardless of how old it is.
        if this.Queue.Length
            return true
        first := this.First
        return this.IsCurrent(first) && now - first.Tick <= MainHotkeyDoubleTolerance()
    }

    Take() {
        while this.Queue.Length {
            action := this.Queue.RemoveAt(1)
            if this.IsCurrent(action)
                return action
        }
        return 0
    }

    IsCurrent(action) {
        return IsObject(action) && !action.Superseded
            && action.Generation = this.Generation
    }

    Reset(tick) {
        ; Do not release a held key on cancellation. Only a real key-up
        ; permits another down edge (re-registration samples the new key).
        this.First := 0
        this.HoldPress := 0
        this.Queue := []
        this.Generation += 1
        this.CancelTick := tick
    }
}

MainHotkeyDoubleTolerance() {
    return 600
}

MainHotkeyHoldThreshold() {
    return 600
}

MainHotkeyClock() {
    return DllCall("kernel32\GetTickCount64", "uint64")
}

MainHotkeyEventTick() {
    ; The keyboard-hook thread posts each hotkey edge to AHK's message
    ; queue. Read the message time BEFORE UI work, not A_TickCount at
    ; dispatch/completion. Recover the 64-bit uptime across DWORD wrap.
    tick := DllCall("user32\GetMessageTime", "uint")
    return MainHotkeyUnwrapMessageTick(tick, MainHotkeyClock())
}

MainHotkeyUnwrapMessageTick(tick, now) {
    ; Select the nearest 64-bit epoch. A small forward difference between
    ; the message clock and the sampled uptime must not become an event
    ; almost 49.7 days old.
    delta := (now - tick) & 0xFFFFFFFF
    if delta >= 0x80000000
        delta -= 0x100000000
    return now - delta
}

MainHotkeyDownName(hotkeyName) {
    return InStr(hotkeyName, "$") ? hotkeyName : "$" hotkeyName
}

MainHotkeyBaseKey(hotkeyName) {
    key := RegExReplace(Trim(hotkeyName), "i)\s+Up$")
    return RegExReplace(key, "^[~*$<>^!+#]+")
}

MainHotkeyReleaseName(hotkeyName) {
    baseKey := MainHotkeyBaseKey(hotkeyName)
    return baseKey = "" ? "" : "~*" baseKey " Up"
}

; Reuse AHK's keyboard hook for both edges so a down/up/down sequence
; queued during a Critical workspace switch is processed in input order.
; No polling of the *current* physical state for historical events.
InstallMainHotkeyBindings(hotkeyName, input, textAvailable, onQueued,
    shouldSuppress := 0) {
    if RegExMatch(Trim(hotkeyName), "i)\s+Up$")
        throw Error("主快捷键必须在按下时触发。")
    downName := MainHotkeyDownName(hotkeyName)
    releaseName := MainHotkeyReleaseName(hotkeyName)
    input.RegistrationTick := MainHotkeyClock()
    Hotkey(downName,
        CollectMainHotkeyDown.Bind(input, textAvailable, onQueued, shouldSuppress), "On T1 B0")
    try {
        if releaseName = ""
            throw Error("主快捷键没有可识别的释放键。")
        Hotkey(releaseName,
            CollectMainHotkeyUp.Bind(input, textAvailable, onQueued), "On T1 B0")
        input.BaseKey := MainHotkeyBaseKey(hotkeyName)
        input.Held := GetKeyState(input.BaseKey, "P")
        input.LastEdgeTick := input.RegistrationTick
    } catch as err {
        try Hotkey(downName, "Off")
        if releaseName != ""
            try Hotkey(releaseName, "Off")
        throw err
    }
    return releaseName
}

CollectMainHotkeyDown(input, textAvailable, onQueued, shouldSuppress, *) {
    tick := MainHotkeyEventTick()
    ; These are top-level hotkey threads. Do not turn Critical off before
    ; returning: an intervening timer could suspend the collector while its
    ; T1/B0 hotkey slot is still occupied, losing a later edge.
    Critical("On")
    suppressed := !input.Held && !input.SuspendDepth
        && IsObject(shouldSuppress) && shouldSuppress.Call()
    action := input.KeyDown(tick, textAvailable.Call(), suppressed)
    if input.LastDecision = "fullscreen-suppressed"
        CancelMainHotkeyHoldTimer(input)
    MainHotkeyTraceMark("key-down", "input_tick=" tick
        . ";accepted=" (IsObject(action) ? action.Kind : "none")
        . ";decision=" input.LastDecision ";gap_ms=" input.LastGap
        . ";generation=" input.Generation)
    if IsObject(action) {
        CancelMainHotkeyHoldTimer(input)
        if action.Source = "Single" {
            action.PhysicalAtDispatch := GetKeyState(input.BaseKey, "P")
            ScheduleMainHotkeyHold(input, action, textAvailable, onQueued)
        }
        onQueued.Call(action)
    }
    MainHotkeyTraceMark("collector-exit", "edge=down;input_tick=" tick)
}

CollectMainHotkeyUp(input, textAvailable, onQueued, *) {
    tick := MainHotkeyEventTick()
    Critical("On")
    action := input.KeyUp(tick, textAvailable.Call())
    if !input.Held
        CancelMainHotkeyHoldTimer(input)
    MainHotkeyTraceMark("key-up", "input_tick=" tick
        . ";accepted=" (IsObject(action) ? action.Kind : "none")
        . ";decision=" input.LastDecision
        . ";generation=" input.Generation ";held=" (input.Held ? 1 : 0))
    if IsObject(action) {
        MainHotkeyTraceMark("hold-trigger", "input_tick=" action.Tick
            . ";source=release;generation=" input.Generation)
        onQueued.Call(action)
    }
    MainHotkeyTraceMark("collector-exit", "edge=up;input_tick=" tick)
}

CancelMainHotkeyHoldTimer(input) {
    if IsObject(input.HoldTimer)
        SetTimer(input.HoldTimer, 0)
    input.HoldTimer := 0
}

ScheduleMainHotkeyHold(input, press, textAvailable, onQueued) {
    callback := CollectMainHotkeyHold.Bind(input, press, textAvailable, onQueued)
    input.HoldTimer := callback
    remaining := press.Tick + MainHotkeyHoldThreshold() - MainHotkeyClock()
    SetTimer(callback, -Max(1, remaining))
}

CollectMainHotkeyHold(input, press, textAvailable, onQueued) {
    ; Process already queued release/second-down notifications before
    ; promoting a timer. The token is rechecked after the message drain.
    Critical("Off")
    Sleep(-1)
    Critical("On")
    if !IsObject(input.HoldPress)
        || ObjPtr(press) != ObjPtr(input.HoldPress)
        return
    input.HoldTimer := 0
    now := MainHotkeyClock()
    if now - press.Tick < MainHotkeyHoldThreshold() {
        ScheduleMainHotkeyHold(input, press, textAvailable, onQueued)
        return
    }
    ; Only the live hold timer may consult current physical state.
    ; If a known physical press has already been released, let the queued
    ; release's original timestamp decide whether it reached 600 ms.
    ; External injected or delayed edges may lack a physical-state sample;
    ; those continue to use the ordered hook notifications.
    if press.PhysicalAtDispatch && !GetKeyState(input.BaseKey, "P") {
        MainHotkeyTraceMark("hold-await-release", "input_tick=" press.Tick)
        return
    }
    action := input.HoldDue(press, now, textAvailable.Call())
    if IsObject(action) {
        MainHotkeyTraceMark("hold-trigger", "input_tick=" action.Tick
            . ";source=timer;generation=" input.Generation)
        onQueued.Call(action)
    }
}

; Opt-in diagnostics. The standalone input probe can use this module without
; the PopDrop UI. No key contents, text body, source path or config are logged.
MainHotkeyTraceState() {
    static state := EnvGet("POPDROP_HOTKEY_TRACE") = "1"
        ? {Lines: [], NextId: 0, Dropped: 0} : 0
    return state
}

MainHotkeyTraceMark(event, detail := "", spanId := 0) {
    global PanelVisible, ActiveWorkspaceId, ActiveWorkspaceType
    global MainHotkeyActionRunning
    state := MainHotkeyTraceState()
    if !IsObject(state)
        return
    previousCritical := A_IsCritical
    Critical("On")
    try {
        if state.Lines.Length >= 30000 {
            state.Dropped += 1
            return
        }
        visible := IsSet(PanelVisible) ? (PanelVisible ? 1 : 0) : "-"
        workspace := IsSet(ActiveWorkspaceId) ? ActiveWorkspaceId : "-"
        type := IsSet(ActiveWorkspaceType) ? ActiveWorkspaceType : "-"
        running := IsSet(MainHotkeyActionRunning)
            ? (MainHotkeyActionRunning ? 1 : 0) : "-"
        state.Lines.Push(MainHotkeyClock() "`t" event "`t" spanId
            . "`t" visible "`t" workspace "`t" type "`t" running
            . "`t" detail "`r`n")
    } catch {
        ; Diagnostics must never break input collection or rendering.
    } finally Critical(previousCritical)
}

MainHotkeyTraceBegin(name) {
    state := MainHotkeyTraceState()
    if !IsObject(state)
        return 0
    previousCritical := A_IsCritical
    Critical("On")
    try {
        id := ++state.NextId
        token := {Id: id, Name: name, Tick: MainHotkeyClock()}
        MainHotkeyTraceMark("begin", name, id)
        return token
    } finally Critical(previousCritical)
}

MainHotkeyTraceEnd(token) {
    if IsObject(token)
        MainHotkeyTraceMark("end", token.Name
            . ";elapsed_ms=" (MainHotkeyClock() - token.Tick), token.Id)
}

MainHotkeyTraceFlush() {
    state := MainHotkeyTraceState()
    if !IsObject(state)
        return
    try {
        MainHotkeyTraceMark("session-end", "dropped=" state.Dropped)
        pid := DllCall("kernel32\GetCurrentProcessId", "uint")
        path := A_Temp "\popdrop-hotkey-" pid ".tsv"
        payload := "tick_ms`tevent`tspan`tvisible`tworkspace`ttype`trunner`tdetail`r`n"
        for line in state.Lines
            payload .= line
        ; The summary is not subject to the in-memory record cap.
        payload .= MainHotkeyClock() "`ttrace-summary`t0`t-`t-`t-`t-`tdropped="
            . state.Dropped "`r`n"
        if FileExist(path)
            FileDelete(path)
        FileAppend(payload, path, "UTF-8")
    } catch {
        ; A diagnostic file failure must not prevent normal app shutdown.
    }
}
