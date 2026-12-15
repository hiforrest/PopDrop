#Requires AutoHotkey v2.0
#SingleInstance Off
#NoTrayIcon
#Include ..\modules\MainHotkey.ahk

; Windows-only probe: an independent process injects F24 while the receiver
; is deliberately non-interruptible. Production registration and collection
; are reused verbatim; no PopDrop data/configuration is opened.

if A_Args.Length = 3 && A_Args[1] = "--send" {
    interval := Integer(A_Args[2])
    Sleep(100)
    firstTick := MainHotkeyClock()
    ProbeKey(true)
    Sleep(25)
    ProbeKey(true) ; repeat without release
    Sleep(25)
    ProbeKey(false)
    remaining := interval - (MainHotkeyClock() - firstTick)
    if remaining > 0
        Sleep(remaining)
    secondTick := MainHotkeyClock()
    ProbeKey(true)
    Sleep(30)
    ProbeKey(false)
    FileAppend(firstTick "`n" secondTick "`n", A_Args[3], "UTF-8")
    ExitApp(0)
}

global ProbeInput := MainHotkeyInputState()
global ProbeActions := []
global ProbeBlockMs := 0
global ProbeBlockStart := 0
global ProbeBlockEnd := 0
global ProbeComplete := false
global ProbeSingleCurrent := false
global ProbeFailureCount := 0
global ProbeUnavailableCount := 0
global ProbeReleaseName := ""
global ProbePath := A_Temp "\popdrop-main-hotkey-probe-"
    . DllCall("kernel32\GetCurrentProcessId", "uint") ".txt"

try {
    ProbeReleaseName := InstallMainHotkeyBindings("F24", ProbeInput,
        () => true, ProbeQueued)
    for blockedMs in [300, 500, 800] {
        for interval in [200, 700] {
            if FileExist(ProbePath)
                FileDelete(ProbePath)
            ProbeInput.Reset(MainHotkeyClock())
            ProbeActions := []
            ProbeBlockMs := blockedMs
            ProbeBlockStart := 0
            ProbeBlockEnd := 0
            ProbeComplete := false
            ProbeSingleCurrent := false
            command := '"' A_AhkPath '" "' A_ScriptFullPath '" --send '
                . interval ' "' ProbePath '"'
            Run(command, , "Hide", &senderPid)
            deadline := MainHotkeyClock() + 5000
            while MainHotkeyClock() < deadline {
                if FileExist(ProbePath) && ProbeComplete
                    && ProbeActions.Length >= 2 && !ProcessExist(senderPid)
                    break
                Sleep(20)
            }
            if ProcessExist(senderPid)
                try ProcessClose(senderPid)
            label := "阻塞 " blockedMs " ms；计划间隔 " interval " ms"
            if !FileExist(ProbePath) {
                ProbeUnavailableCount += 1
                FileAppend("无法判定（UNAVAILABLE）：" label
                    "；发送进程未提供时间证据。`n", "*")
                continue
            }
            times := StrSplit(Trim(FileRead(ProbePath), " `t`r`n"), "`n", "`r")
            if times.Length != 2 {
                ProbeUnavailableCount += 1
                FileAppend("无法判定（UNAVAILABLE）：" label
                    "；发送时间记录不完整。`n", "*")
                continue
            }
            sentFirst := Integer(times[1])
            sentSecond := Integer(times[2])
            actualGap := sentSecond - sentFirst
            expected := actualGap <= 600 ? "Text" : "Single"
            ; Verify that intended in-block edges really arrived in the
            ; blocking interval, rather than crediting a scheduling accident.
            expectedBlocked := interval < blockedMs
            if ProbeBlockStart && expectedBlocked
                && !(sentSecond >= ProbeBlockStart
                    && sentSecond <= ProbeBlockEnd) {
                ProbeUnavailableCount += 1
                FileAppend("无法判定（UNAVAILABLE）：" label
                    "；第二次输入没有落在模拟阻塞内，请重跑。`n", "*")
                continue
            }
            ok := ProbeComplete && ProbeActions.Length = 2
            if ok {
                first := ProbeActions[1]
                second := ProbeActions[2]
                observedGap := second.Tick - first.Tick
                ; GetMessageTime uses the Windows message clock, not a
                ; high-resolution hardware timestamp. Allow bounded clock/
                ; hook scheduling jitter, never classify a late dispatch
                ; timestamp as a valid physical interval.
                ok := first.Kind = "Single" && second.Kind = expected
                    && Abs(first.Tick - sentFirst) <= 50
                    && Abs(second.Tick - sentSecond) <= 50
                    && ProbeInput.IsCurrent(first) = (expected = "Single")
                if expectedBlocked && expected = "Text"
                    ok := ok && !ProbeSingleCurrent
                detail := "；发送间隔=" actualGap " ms；消息间隔="
                    . observedGap " ms；动作=" first.Kind "/" second.Kind
            } else
                detail := "；收到动作数=" ProbeActions.Length
            if ok
                FileAppend("通过（PASS）：" label detail "`n", "*")
            else {
                ProbeFailureCount += 1
                FileAppend("不通过（FAIL）：" label detail "`n", "*")
            }
        }
    }
} catch as err {
    ProbeFailureCount += 1
    FileAppend("不通过（FAIL）：原生输入探针异常：" err.Message
        "；行号 " err.Line "`n", "*")
} finally {
    try Hotkey(MainHotkeyDownName("F24"), "Off")
    if ProbeReleaseName != ""
        try Hotkey(ProbeReleaseName, "Off")
    if FileExist(ProbePath)
        try FileDelete(ProbePath)
}
if ProbeFailureCount {
    FileAppend("不通过（FAIL）：失败 " ProbeFailureCount
        " 项；无法判定 " ProbeUnavailableCount " 项。`n", "*")
    ExitApp(1)
}
if ProbeUnavailableCount {
    FileAppend("无法判定（UNAVAILABLE）：" ProbeUnavailableCount " 项。`n", "*")
    ExitApp(2)
}
FileAppend("通过（PASS）：六组原生输入时序测试。`n", "*")
ExitApp(0)

ProbeKey(down) {
    DllCall("user32\keybd_event", "uchar", 0x87, "uchar", 0,
        "uint", down ? 0 : 2, "uptr", 0)
}

ProbeQueued(action) {
    global ProbeActions
    ProbeActions.Push(action)
    if ProbeActions.Length = 1
        SetTimer(ProbeBlock, -1)
}

ProbeBlock() {
    global ProbeInput, ProbeBlockMs, ProbeBlockStart, ProbeBlockEnd
    global ProbeComplete, ProbeSingleCurrent
    Critical("On")
    try {
        first := ProbeInput.Take()
        ProbeBlockStart := MainHotkeyClock()
        DllCall("kernel32\Sleep", "uint", ProbeBlockMs)
        ProbeBlockEnd := MainHotkeyClock()
    } finally {
        Critical("Off")
    }
    Sleep(-1)
    ProbeSingleCurrent := ProbeInput.IsCurrent(first)
    ProbeComplete := true
}
