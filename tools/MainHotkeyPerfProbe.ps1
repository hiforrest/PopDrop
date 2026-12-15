[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)]
    [ValidateRange(1,2147483647)]
    [int]$ProcessId,
    [Parameter(Mandatory=$true)]
    [ValidateSet('baseline','R03','R04','R05','R06','R07')]
    [string]$Stage,
    [Parameter(Mandatory=$true)]
    [ValidateRange(1,8)]
    [int]$FilesTab,
    [Parameter(Mandatory=$true)]
    [ValidateRange(1,8)]
    [int]$TextTab,
    [ValidateRange(1,200)]
    [int]$Samples = 30,
    [switch]$GestureSweep,
    [ValidateRange(1,10)]
    [int]$SweepRepeats = 2,
    [string]$OutputDirectory = (Join-Path $env:TEMP 'PopDrop-Hotkey-Tests')
)
$ErrorActionPreference = 'Stop'
if ($FilesTab -eq $TextTab) { throw '文件区与文本区的可见 Tab 序号不能相同。' }

# Windows PowerShell 5.1 compatible; no third-party dependencies.
if (-not ('PopDropHotkeyPerfNative' -as [type])) {
    Add-Type -Language CSharp -TypeDefinition @'
using System;
using System.Text;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;

public static class PopDropHotkeyPerfNative {
    private delegate bool EnumProc(IntPtr hwnd, IntPtr param);
    [DllImport("user32.dll")] private static extern bool EnumWindows(EnumProc cb, IntPtr param);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern int GetWindowText(IntPtr hwnd, StringBuilder text, int count);
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint pid);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string title);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    private static extern IntPtr SendMessageTimeout(IntPtr hwnd, uint msg, UIntPtr wp, IntPtr lp, uint flags, uint timeout, out UIntPtr result);
    [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr hwnd, uint msg, UIntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] private static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
    [DllImport("kernel32.dll")] public static extern ulong GetTickCount64();
    [DllImport("kernel32.dll")] private static extern void SetLastError(uint error);

    public static IntPtr FindPanel(int processId) {
        IntPtr found = IntPtr.Zero;
        EnumWindows(delegate(IntPtr hwnd, IntPtr unused) {
            uint owner;
            GetWindowThreadProcessId(hwnd, out owner);
            if (owner != (uint)processId) return true;
            StringBuilder title = new StringBuilder(256);
            GetWindowText(hwnd, title, title.Capacity);
            if (title.ToString().StartsWith("PopDrop v", StringComparison.Ordinal)) {
                found = hwnd;
                return false;
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }
    public static IntPtr FindTab(IntPtr panel) {
        return FindWindowEx(panel, IntPtr.Zero, "SysTabControl32", null);
    }
    // One-based visible Tab index. Zero means unavailable/timeout.
    public static int SelectedTab(IntPtr tab) {
        UIntPtr result;
        IntPtr ok = SendMessageTimeout(tab, 0x130B, UIntPtr.Zero,
            IntPtr.Zero, 0x0003, 10, out result); // TCM_GETCURSEL
        if (ok == IntPtr.Zero) return 0;
        int index = unchecked((int)result.ToUInt64());
        return index < 0 ? 0 : index + 1;
    }
    public sealed class GestureObservation {
        public string State = "unknown";
        public string Initial = "";
        public string ReadHistory = "";
        public int Attempts = 0;
        public double ElapsedMs = 0;
        public long Tick = -1;
    }
    private static string ReadGestureState(IntPtr panel, IntPtr tab,
        int filesTab, int textTab, uint timeout) {
        if (!IsWindow(panel)) return "gone";
        if (!IsWindowVisible(panel)) return "hidden";
        if (IsIconic(panel)) return "minimized";
        if (!IsWindow(tab)) return "tab-invalid";
        UIntPtr result;
        SetLastError(0);
        IntPtr ok = SendMessageTimeout(tab, 0x130B, UIntPtr.Zero,
            IntPtr.Zero, 0x0003, timeout, out result);
        int error = Marshal.GetLastWin32Error();
        if (!IsWindow(panel)) return "gone";
        if (!IsWindowVisible(panel)) return "hidden";
        if (IsIconic(panel)) return "minimized";
        if (!IsWindow(tab)) return "tab-invalid";
        if (ok == IntPtr.Zero) return "read-error:" + error;
        int index = unchecked((int)result.ToUInt64());
        if (index < 0) return "no-selection";
        int selected = index + 1;
        if (selected == filesTab) return "files";
        if (selected == textTab) return "text";
        return "other:" + selected;
    }
    public static GestureObservation ObserveGesture(IntPtr panel,
        IntPtr tab, int filesTab, int textTab) {
        GestureObservation o = new GestureObservation();
        Stopwatch clock = Stopwatch.StartNew();
        o.Tick = (long)GetTickCount64();
        uint[] timeouts = {10, 30, 30};
        for (int i = 0; i < timeouts.Length; i++) {
            string state = ReadGestureState(panel, tab, filesTab, textTab, timeouts[i]);
            o.Attempts++;
            if (i == 0) o.Initial = state;
            if (i > 0) o.ReadHistory += "|";
            o.ReadHistory += state;
            o.State = state;
            // A real hidden/wrong/no-selection result is never retried.
            if (!state.StartsWith("read-error:", StringComparison.Ordinal)) break;
            if (i + 1 < timeouts.Length) Thread.Sleep(10);
        }
        if (o.State.StartsWith("read-error:", StringComparison.Ordinal))
            o.State = "unknown";
        o.ElapsedMs = clock.Elapsed.TotalMilliseconds;
        return o;
    }

    private static void Key(bool down) {
        keybd_event(0x71, 0, down ? 0U : 2U, UIntPtr.Zero); // F2
    }
    public static double Hide(IntPtr panel, int timeoutMs) {
        if (!IsWindow(panel) || !IsWindowVisible(panel)) return -1;
        Stopwatch watch = Stopwatch.StartNew();
        // The real WM_CLOSE handler calls HidePanel(); no process termination.
        if (!PostMessage(panel, 0x0010, UIntPtr.Zero, IntPtr.Zero)) return -1;
        while (watch.Elapsed.TotalMilliseconds < timeoutMs) {
            if (!IsWindow(panel)) return -1;
            if (!IsWindowVisible(panel)) return watch.Elapsed.TotalMilliseconds;
            Thread.Sleep(5);
        }
        return -1;
    }
    public sealed class GestureSample {
        public long FirstDown = -1;
        public long FirstUp = -1;
        public long SecondDown = -1;
        public long SecondUp = -1;
        public double TextWhileHeldMs = -1;
        public bool FilesBeforeSecond = false;
    }
    private static void WaitUntil(Stopwatch clock, double target) {
        while (clock.Elapsed.TotalMilliseconds < target) {
            double remaining = target - clock.Elapsed.TotalMilliseconds;
            Thread.Sleep((int)Math.Max(1, Math.Min(10, remaining)));
        }
    }
    // No synchronous window query before the second edge: do not let a
    // busy target process alter the requested double-press spacing.
    public static GestureSample SendGesture(IntPtr panel, IntPtr tab,
        int filesTab, int textTab, int gapMs, int holdMs, int dwellMs) {
        GestureSample result = new GestureSample();
        if (!IsWindow(panel) || !IsWindow(tab) || IsWindowVisible(panel))
            return result;
        Stopwatch clock = Stopwatch.StartNew();
        bool held = false;
        try {
            result.FirstDown = (long)GetTickCount64();
            Key(true);
            held = true;
            if (gapMs > 0) {
                if (dwellMs >= 300) {
                    WaitUntil(clock, 250);
                    Key(true); // repeat without a release
                }
                WaitUntil(clock, dwellMs);
                result.FirstUp = (long)GetTickCount64();
                Key(false);
                held = false;
                // Only for out-of-window tests, verify the first independent
                // Single had a visible Files result. Leave ample time before
                // sending the next edge even if the tab query times out.
                if (gapMs > 600) {
                    while (clock.Elapsed.TotalMilliseconds < gapMs - 50
                           && !result.FilesBeforeSecond) {
                        if (IsWindowVisible(panel) && !IsIconic(panel)
                            && SelectedTab(tab) == filesTab)
                            result.FilesBeforeSecond = true;
                        else
                            Thread.Sleep(5);
                    }
                }
                WaitUntil(clock, gapMs);
                result.SecondDown = (long)GetTickCount64();
                Key(true);
                held = true;
                WaitUntil(clock, clock.Elapsed.TotalMilliseconds + 40);
                result.SecondUp = (long)GetTickCount64();
                Key(false);
                held = false;
            } else {
                // Observe an actual visible Text target while the key is
                // still down on longer holds, not merely after key-up.
                while (clock.Elapsed.TotalMilliseconds < holdMs) {
                    if (holdMs >= 900 && clock.Elapsed.TotalMilliseconds >= 600
                        && result.TextWhileHeldMs < 0
                        && IsWindowVisible(panel) && !IsIconic(panel)
                        && SelectedTab(tab) == textTab) {
                        result.TextWhileHeldMs = clock.Elapsed.TotalMilliseconds;
                    }
                    Thread.Sleep(5);
                }
                result.FirstUp = (long)GetTickCount64();
                Key(false);
                held = false;
            }
        } finally {
            if (held) Key(false);
        }
        return result;
    }

    public sealed class Sample {
        public long InputTick = -1;
        public long SecondInputTick = -1;
        public double SecondGapMs = -1;
        public double FirstVisibleMs = -1;
        public double FirstTargetMs = -1;
        public double SecondTargetMs = -1;
        public int LastTab = 0;
    }
    // Native visibility and native selection are proxies, not screen pixels.
    // The second edge is sent by the independent process without waiting for
    // PopDrop's first action to complete.
    public static Sample Measure(IntPtr panel, IntPtr tab, int firstTab,
        int secondTab, int gapMs, int timeoutMs) {
        Sample result = new Sample();
        if (!IsWindow(panel) || IsWindowVisible(panel) || !IsWindow(tab))
            return result;
        bool pair = secondTab > 0;
        bool held = false, firstUp = false, secondDown = false, secondUp = false;
        Stopwatch watch = Stopwatch.StartNew();
        try {
            result.InputTick = (long)GetTickCount64();
            Key(true);
            held = true;
            while (watch.Elapsed.TotalMilliseconds < timeoutMs) {
                double elapsed = watch.Elapsed.TotalMilliseconds;
                if (!firstUp && elapsed >= 25) {
                    Key(false);
                    held = false;
                    firstUp = true;
                }
                if (pair && firstUp && !secondDown && elapsed >= gapMs) {
                    result.SecondGapMs = watch.Elapsed.TotalMilliseconds;
                    result.SecondInputTick = (long)GetTickCount64();
                    Key(true);
                    held = true;
                    secondDown = true;
                }
                if (secondDown && !secondUp &&
                    watch.Elapsed.TotalMilliseconds - result.SecondGapMs >= 25) {
                    Key(false);
                    held = false;
                    secondUp = true;
                }
                if (!IsWindow(panel) || !IsWindow(tab)) break;
                if (IsWindowVisible(panel) && !IsIconic(panel)) {
                    if (result.FirstVisibleMs < 0)
                        result.FirstVisibleMs = watch.Elapsed.TotalMilliseconds;
                    int selected = SelectedTab(tab);
                    if (selected > 0) result.LastTab = selected;
                    double observed = watch.Elapsed.TotalMilliseconds;
                    if (!secondDown && selected == firstTab && result.FirstTargetMs < 0)
                        result.FirstTargetMs = observed;
                    if (secondDown && selected == secondTab && result.SecondTargetMs < 0)
                        result.SecondTargetMs = observed - result.SecondGapMs;
                }
                if (!pair && firstUp && result.FirstTargetMs >= 0) break;
                if (pair && secondUp && result.SecondTargetMs >= 0) break;
                Thread.Sleep(5);
            }
        } finally {
            if (held) Key(false);
        }
        return result;
    }
}
'@
}

$proc = Get-Process -Id $ProcessId -ErrorAction Stop
$panel = [PopDropHotkeyPerfNative]::FindPanel($ProcessId)
if ($panel -eq [IntPtr]::Zero) {
    throw '无法判定（UNAVAILABLE）：此 PID 没有 PopDrop 主窗口。'
}
$tab = [PopDropHotkeyPerfNative]::FindTab($panel)
if ($tab -eq [IntPtr]::Zero) {
    throw '无法判定（UNAVAILABLE）：找不到主窗口的原生工作区 Tab。'
}
if (-not [PopDropHotkeyPerfNative]::IsWindowVisible($panel) -or
    [PopDropHotkeyPerfNative]::IsIconic($panel) -or
    [PopDropHotkeyPerfNative]::SelectedTab($tab) -ne $FilesTab) {
    throw '无法判定（UNAVAILABLE）：请先显示 PopDrop，并选中指定的文件区 Tab。'
}

if ($GestureSweep) {
    New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
    $gesturePath = Join-Path $OutputDirectory (
        'gesture-{0}-{1}-{2}.csv' -f $Stage,$ProcessId,(Get-Date -Format 'yyyyMMdd-HHmmss'))
    $gestureRows = New-Object 'System.Collections.Generic.List[object]'
    $cases = @()
    foreach ($gap in @(100,150,200,250,300,350,400,450,500,525,560,640,650,700)) {
        $cases += [pscustomobject]@{ Kind='double'; Gap=$gap; Hold=0; Dwell=40 }
    }
    $cases += [pscustomobject]@{ Kind='double'; Gap=300; Hold=0; Dwell=150 }
    $cases += [pscustomobject]@{ Kind='double'; Gap=450; Hold=0; Dwell=300 }
    $cases += [pscustomobject]@{ Kind='double'; Gap=550; Hold=0; Dwell=450 }
    foreach ($hold in @(300,500,650,900,1200)) {
        $cases += [pscustomobject]@{ Kind='hold'; Gap=0; Hold=$hold; Dwell=0 }
    }
    $planned = $cases.Count * $SweepRepeats
    $aborted = $false

    function Get-GesturePanelState {
        return [PopDropHotkeyPerfNative]::ObserveGesture($panel,$tab,$FilesTab,$TextTab)
    }
    function Set-GestureStart {
        $state = (Get-GesturePanelState).State
        if ($state -ne 'files') {
            if ($state -eq 'gone') { throw '主窗口已销毁。' }
            if ([PopDropHotkeyPerfNative]::IsWindowVisible($panel)) {
                if ([PopDropHotkeyPerfNative]::Hide($panel,8000) -lt 0) {
                    throw '无法隐藏上一组测试窗口。'
                }
            }
            Start-Sleep -Milliseconds 850
            $reset = [PopDropHotkeyPerfNative]::Measure($panel,$tab,$FilesTab,0,0,8000)
            if ($reset.FirstTargetMs -lt 0) { throw '无法恢复起始文件工作区。' }
            Start-Sleep -Milliseconds 750
        }
        if ([PopDropHotkeyPerfNative]::Hide($panel,8000) -lt 0) {
            throw '起始文件工作区隐藏失败。'
        }
        Start-Sleep -Milliseconds 1000
    }
    Write-Host "开始 $Stage 手势扫频，$planned 组；请勿操作鼠标或键盘。"
    try {
        for ($repeat=1; $repeat -le $SweepRepeats; $repeat++) {
            foreach ($case in $cases) {
                Set-GestureStart
                $r = [PopDropHotkeyPerfNative]::SendGesture(
                    $panel,$tab,$FilesTab,$TextTab,$case.Gap,$case.Hold,$case.Dwell)
                if ($r.FirstDown -lt 0 -or $r.FirstUp -lt 0) {
                    throw '无法发送完整输入序列。'
                }
                $actualHold = $r.FirstUp - $r.FirstDown
                $actualGap = if ($case.Kind -eq 'double') {
                    $r.SecondDown - $r.FirstDown
                } else { -1 }
                Start-Sleep -Milliseconds 850
                $observation1 = Get-GesturePanelState
                $state1 = $observation1.State
                Start-Sleep -Milliseconds 250
                $observation2 = Get-GesturePanelState
                $state2 = $observation2.State
                $expected = if ($case.Kind -eq 'double') {
                    if ($actualGap -le 600) { 'text' } else { 'hidden' }
                } elseif ($actualHold -ge 600) { 'text' } else { 'files' }
                $status = 'PASS'; $note = ''
                $edgeMs = if ($case.Kind -eq 'double') { $actualGap } else { $actualHold }
                if ($case.Kind -eq 'double' -and
                    ($r.SecondDown -lt 0 -or $r.SecondUp -lt 0 -or
                     $r.SecondDown -le $r.FirstUp -or $actualHold -ge 600 -or
                     ($r.SecondUp - $r.SecondDown) -ge 600)) {
                    $status = 'UNAVAILABLE'; $note = '发送边沿不满足独立短按条件'
                } elseif (($case.Kind -eq 'double' -and
                           (($case.Gap -le 600) -ne ($actualGap -le 600))) -or
                          ($case.Kind -eq 'hold' -and
                           (($case.Hold -ge 600) -ne ($actualHold -ge 600)))) {
                    $status = 'UNAVAILABLE'; $note = '发送调度异常，实际时间跨过计划判定边界'
                } elseif ([Math]::Abs($edgeMs - 600) -le 16) {
                    $status = 'UNAVAILABLE'; $note = '原生时钟边界±16 ms，需用实际回调时间和精确自测判断'
                } elseif (($state1 -notin @('gone','tab-invalid','unknown') -and $state1 -ne $expected) -or
                          ($state2 -notin @('gone','tab-invalid','unknown') -and $state2 -ne $expected)) {
                    $status = 'FAIL'; $note = '已读到错误最终状态或未保持稳定'
                } elseif ($state1 -in @('gone','tab-invalid','unknown') -or
                          $state2 -in @('gone','tab-invalid','unknown')) {
                    $status = 'UNAVAILABLE'; $note = '有限重试后仍无法读取原生窗口或选中 Tab'
                } elseif ($case.Kind -eq 'double' -and $actualGap -gt 600 -and
                          -not $r.FilesBeforeSecond) {
                    $status = 'FAIL'; $note = '超过双按窗口的首次单按未观察到 Files'
                } elseif ($case.Kind -eq 'hold' -and $actualHold -ge 900 -and
                          $r.TextWhileHeldMs -lt 0) {
                    $status = 'FAIL'; $note = '长按达到阈值后，在释放前未观察到 Text'
                }
                $gestureRows.Add([pscustomobject][ordered]@{
                    stage=$Stage; pid=$ProcessId; repetition=$repeat
                    gesture=$case.Kind; planned_gap_ms=$case.Gap
                    planned_hold_ms=$case.Hold; planned_first_dwell_ms=$case.Dwell
                    first_down_tick=$r.FirstDown
                    first_up_tick=$r.FirstUp; second_down_tick=$r.SecondDown
                    second_up_tick=$r.SecondUp; actual_gap_ms=$actualGap
                    actual_hold_ms=$actualHold
                    files_before_second=$r.FilesBeforeSecond
                    text_while_held_ms=[Math]::Round($r.TextWhileHeldMs,2)
                    expected=$expected; state1=$state1; state2=$state2
                    state1_tick=$observation1.Tick; state2_tick=$observation2.Tick
                    state1_initial=$observation1.Initial; state2_initial=$observation2.Initial
                    state1_reads=$observation1.ReadHistory; state2_reads=$observation2.ReadHistory
                    state1_attempts=$observation1.Attempts; state2_attempts=$observation2.Attempts
                    state1_read_ms=[Math]::Round($observation1.ElapsedMs,2)
                    state2_read_ms=[Math]::Round($observation2.ElapsedMs,2)
                    status=$status; note=$note
                })
                Write-Host ("{0}：{1} 实际 {2} ms；预期 {3}，实测 {4}/{5}；{6}" -f
                    $status,$case.Kind,$edgeMs,$expected,$state1,$state2,$note)
            }
        }
    } catch {
        $aborted = $true
        Write-Host ("手势扫频提前停止：" + $_.Exception.Message)
    } finally {
        $gestureRows | Export-Csv -LiteralPath $gesturePath -NoTypeInformation -Encoding UTF8
        $failed = @($gestureRows | Where-Object { $_.status -eq 'FAIL' }).Count
        $unknown = @($gestureRows | Where-Object { $_.status -eq 'UNAVAILABLE' }).Count
        $passed = @($gestureRows | Where-Object { $_.status -eq 'PASS' }).Count
        Write-Host "原始 CSV：$gesturePath"
        $retried = @($gestureRows | Where-Object { $_.state1_attempts -gt 1 -or $_.state2_attempts -gt 1 }).Count
        Write-Host "计划=$planned；PASS=$passed；FAIL=$failed；UNAVAILABLE=$unknown；NOT EXECUTED=$($planned-$gestureRows.Count)；含读取重试样本=$retried"
    }
    if ($failed -gt 0) { exit 1 }
    if ($aborted -or $unknown -gt 0 -or $gestureRows.Count -ne $planned) { exit 2 }
    exit 0
}

New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$csvPath = Join-Path $OutputDirectory (
    '{0}-{1}-{2}.csv' -f $Stage,$ProcessId,(Get-Date -Format 'yyyyMMdd-HHmmss'))
$rows = New-Object 'System.Collections.Generic.List[object]'
$timeout = 8000
$waits = @(750,1500,3000)
$aborted = $false

function Round-Ms([double]$Value) {
    if ($Value -lt 0) { return -1 }
    return [Math]::Round($Value,2)
}
function Add-SampleRow(
    [string]$Scenario, [int]$Number, [int]$HiddenWait,
    [double]$HideMs, $Measurement, [string]$Status, [string]$Note
) {
    if ($null -eq $Measurement) {
        $Measurement = New-Object 'PopDropHotkeyPerfNative+Sample'
    }
    $rows.Add([pscustomobject][ordered]@{
        stage = $Stage
        pid = $ProcessId
        scenario = $Scenario
        sample = $Number
        hidden_wait_ms = $HiddenWait
        hide_ms = (Round-Ms $HideMs)
        input_tick = $Measurement.InputTick
        second_input_tick = $Measurement.SecondInputTick
        second_gap_ms = (Round-Ms $Measurement.SecondGapMs)
        first_visible_ms = (Round-Ms $Measurement.FirstVisibleMs)
        first_target_ms = (Round-Ms $Measurement.FirstTargetMs)
        second_target_ms = (Round-Ms $Measurement.SecondTargetMs)
        last_tab = $Measurement.LastTab
        status = $Status
        note = $Note
    })
}
function Invoke-HideForTest {
    if (-not [PopDropHotkeyPerfNative]::IsWindow($panel)) {
        throw '环境异常：PopDrop 主窗口已销毁。'
    }
    return [PopDropHotkeyPerfNative]::Hide($panel,$timeout)
}
function Assert-VisibleFiles {
    if (-not [PopDropHotkeyPerfNative]::IsWindowVisible($panel) -or
        [PopDropHotkeyPerfNative]::SelectedTab($tab) -ne $FilesTab) {
        throw '未执行后续样本：准备状态已不是指定文件区。'
    }
}
function Show-Stats([string]$Scenario,[string]$Field) {
    $group = @($rows | Where-Object { $_.scenario -eq $Scenario })
    $values = @($group | Where-Object {
        $_.status -ne 'UNAVAILABLE' -and [double]$_.$Field -ge 0
    } | ForEach-Object { [double]$_.$Field } | Sort-Object)
    $n = $values.Count
    $unknown = @($group | Where-Object { $_.status -eq 'UNAVAILABLE' }).Count
    $failed = $group.Count - $n - $unknown
    $missing = $Samples - $group.Count
    $p50 = $null; $p95 = $null; $max = $null
    if ($n -gt 0) {
        $p50 = $values[[int]([Math]::Ceiling($n*0.50)-1)]
        $p95 = $values[[int]([Math]::Ceiling($n*0.95)-1)]
        $max = $values[-1]
    }
    $result = if ($failed -gt 0) { '不通过（FAIL）' }
        elseif ($unknown -gt 0) { '无法判定（UNAVAILABLE）' }
        elseif ($missing -gt 0 -or $Samples -lt 30) { '验收样本不足（NOT EXECUTED）' }
        elseif ($n -eq 0) { '无法判定（UNAVAILABLE）' }
        elseif ($p50 -le 100 -and $p95 -le 150 -and $max -lt 1000) { '通过（PASS）' }
        else { '不通过（FAIL）' }
    [pscustomobject][ordered]@{
        '版本'=$Stage; '场景'=$Scenario; '指标'=$Field
        '计划样本'=$Samples; '实测有效样本'=$n
        'P50(ms)'=$p50; 'P95(ms)'=$p95; '最大值(ms)'=$max
        '该指标缺失/失败数'=$failed; '环境无法判定数'=$unknown; '未执行数'=$missing
        '该指标性能目标'=$result
    } | Format-List | Out-Host
    if ($failed -gt 0) { return 1 }
    if ($unknown -gt 0 -or $missing -gt 0 -or $n -eq 0 -or $Samples -lt 30) { return 2 }
    if ($p50 -gt 100 -or $p95 -gt 150 -or $max -ge 1000) { return 1 }
    return 0
}

Write-Host "开始 $Stage 原生可见性批测，PID=$ProcessId，每组 $Samples 次。"
Write-Host '测量期间不要操作鼠标、键盘、切换窗口或调整设置。'
try {
    for ($i=1; $i -le $Samples; $i++) {
        $hiddenWait = $waits[($i-1) % $waits.Count]
        Assert-VisibleFiles

        # 1. Files -> hide -> F2 -> Files (control).
        $hide = Invoke-HideForTest
        if ($hide -lt 0) {
            Add-SampleRow 'files-reopen' $i $hiddenWait $hide $null 'FAIL' '隐藏未完成'
            throw '文件区隐藏超时或窗口消失。'
        }
        Start-Sleep -Milliseconds $hiddenWait
        $r = [PopDropHotkeyPerfNative]::Measure($panel,$tab,$FilesTab,0,0,$timeout)
        $ok = $r.FirstTargetMs -ge 0
        Add-SampleRow 'files-reopen' $i $hiddenWait $hide $r $(if($ok){'PASS'}else{'FAIL'}) $(if($ok){''}else{'未观察到正确文件区'})
        if (-not $ok) { throw '文件区唤出失败；保留本次原始结果，停止后续样本。' }
        Start-Sleep -Milliseconds 1000

        # 2. PF-01: hidden Files, two edges ~200 ms apart, target Text.
        $hide = Invoke-HideForTest
        if ($hide -lt 0) {
            Add-SampleRow 'double' $i 1000 $hide $null 'FAIL' '准备隐藏未完成'
            throw '双按准备阶段隐藏失败。'
        }
        Start-Sleep -Milliseconds 1000
        $r = [PopDropHotkeyPerfNative]::Measure($panel,$tab,$FilesTab,$TextTab,200,$timeout)
        if ($r.SecondGapMs -lt 0 -or $r.SecondGapMs -gt 400) {
            Add-SampleRow 'double' $i 1000 $hide $r 'UNAVAILABLE' '发送间隔不满足共同基线窗口'
            throw '环境无法判定：第二按发送时序异常。'
        }
        $ok = $r.FirstTargetMs -ge 0 -and $r.SecondTargetMs -ge 0
        Add-SampleRow 'double' $i 1000 $hide $r $(if($ok){'PASS'}else{'FAIL'}) $(if($ok){''}else{'未观察到一个或两个目标'})
        if ($r.SecondTargetMs -lt 0) { throw '双按未进入目标文本区；停止后续样本。' }
        Start-Sleep -Milliseconds 500

        # 3. Text -> real close/hide -> F2 -> Files (reported symptom).
        # Use the same close handler for all versions: R03's visible Text
        # F2 behavior differs from R04 and would otherwise bias comparison.
        $hide = Invoke-HideForTest
        if ($hide -lt 0) {
            Add-SampleRow 'text-reopen' $i $hiddenWait $hide $null 'FAIL' '文本区隐藏未完成'
            throw '文本区隐藏失败。'
        }
        Start-Sleep -Milliseconds $hiddenWait
        $r = [PopDropHotkeyPerfNative]::Measure($panel,$tab,$FilesTab,0,0,$timeout)
        $ok = $r.FirstTargetMs -ge 0
        Add-SampleRow 'text-reopen' $i $hiddenWait $hide $r $(if($ok){'PASS'}else{'FAIL'}) $(if($ok){''}else{'未观察到正确文件区'})
        if (-not $ok) { throw '文本区隐藏后的唤出失败；停止后续样本。' }
        Start-Sleep -Milliseconds 1000
        if (($i % 5) -eq 0 -or $i -eq $Samples) {
            Write-Host "已采集 $i/$Samples 组三场景。"
        }
    }
} catch {
    $aborted = $true
    Write-Host ("测试提前停止：" + $_.Exception.Message) -ForegroundColor Yellow
} finally {
    # Keep partial evidence too. Missing samples are never counted as passes.
    $rows | Export-Csv -LiteralPath $csvPath -NoTypeInformation -Encoding UTF8
    Write-Host "原始 CSV：$csvPath"
    $results = @(
        Show-Stats 'files-reopen' 'first_visible_ms'
        Show-Stats 'files-reopen' 'first_target_ms'
        Show-Stats 'double' 'first_visible_ms'
        Show-Stats 'double' 'first_target_ms'
        Show-Stats 'double' 'second_target_ms'
        Show-Stats 'text-reopen' 'first_visible_ms'
        Show-Stats 'text-reopen' 'first_target_ms'
    )
    Write-Host '说明：上述为 HWND 可见及 Tab 选中反馈，不是显示器首帧；PF-01 仍需屏幕可见性证据。'
}
$rowFailed = @($rows | Where-Object { $_.status -eq 'FAIL' }).Count
$rowUnknown = @($rows | Where-Object { $_.status -eq 'UNAVAILABLE' }).Count
$rowPassed = @($rows | Where-Object { $_.status -eq 'PASS' }).Count
Write-Host "总计：计划=$($Samples*3)；PASS=$rowPassed；FAIL=$rowFailed；UNAVAILABLE=$rowUnknown；NOT EXECUTED=$($Samples*3-$rows.Count)"
if ($results -contains 1 -or $rowFailed -gt 0) {
    Write-Host '总体性能验收：不通过（FAIL）' -ForegroundColor Red
    exit 1
}
if ($aborted -or $results -contains 2 -or $rowUnknown -gt 0) {
    Write-Host '总体性能验收：无法判定或未完成（UNAVAILABLE / NOT EXECUTED）'
    exit 2
}
Write-Host '总体性能验收：通过（PASS）' -ForegroundColor Green
exit 0
