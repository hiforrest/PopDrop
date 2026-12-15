# Windows PowerShell 5.1 / PowerShell 7. 仅在独立临时副本中测量。
param(
    [Parameter(Mandatory=$true)]
    [ValidateSet('before','after','slow')][string]$Version,
    [string]$BaselineZip = '',
    [string]$Ahk = 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = [Console]::OutputEncoding
$repo = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path -LiteralPath $Ahk -PathType Leaf)) {
    throw '无法判定（UNAVAILABLE）：未找到 AutoHotkey v2。'
}
if ($Version -eq 'before' -and -not (Test-Path -LiteralPath $BaselineZip -PathType Leaf)) {
    throw '未执行（NOT EXECUTED）：before 需要原始 popdrop-T03-R01-input.zip 的完整路径。'
}
$mutex = $null
try {
    $mutex = [Threading.Mutex]::OpenExisting('Local\PopDrop.Main')
    throw '未执行（NOT EXECUTED）：请先通过托盘退出所有 PopDrop 实例。'
} catch [Threading.WaitHandleCannotBeOpenedException] {
    # No running instance.
} finally {
    if ($null -ne $mutex) { $mutex.Dispose() }
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$root = Join-Path $env:TEMP "PopDrop-T03-R01-$Version-$stamp"
$app = Join-Path $root 'app'
$results = Join-Path $repo "t03-r01-results\$Version-$stamp"
New-Item -ItemType Directory -Path $app,$results | Out-Null
Get-ChildItem -LiteralPath $repo -File -Filter '*.ahk' |
    ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $app }
foreach ($name in @('modules','assets')) {
    Copy-Item -LiteralPath (Join-Path $repo $name) -Destination $app -Recurse
}
if ($Version -eq 'before') {
    $baseline = Join-Path $root 'baseline'
    Expand-Archive -LiteralPath $BaselineZip -DestinationPath $baseline
    $ticket = Join-Path $baseline '.scratch\popdrop-i1\issues\03-cross-group-drop-feedback-and-speed.md'
    if (-not (Test-Path -LiteralPath $ticket)) {
        throw '无法判定（UNAVAILABLE）：输入 ZIP 不含本轮 Ticket。'
    }
    Get-ChildItem -LiteralPath $baseline -Recurse -File |
        Where-Object { $_.Extension -in @('.ahk','.inc') } |
        ForEach-Object {
            $relative = $_.FullName.Substring($baseline.Length + 1)
            if ($relative -notmatch '^tools\\') {
                $dst = Join-Path $app $relative
                if (-not (Test-Path -LiteralPath (Split-Path -Parent $dst))) {
                    throw "无法判定（UNAVAILABLE）：基线文件路径不匹配：$relative"
                }
                Copy-Item -LiteralPath $_.FullName -Destination $dst -Force
            }
        }
    $baseDrop = [IO.File]::ReadAllText((Join-Path $app 'modules\DropTarget.ahk'))
    if ($baseDrop -notmatch 'SetListGroupSelected\(FileView.Hwnd, groupId, true\)') {
        throw '无法判定（UNAVAILABLE）：原始 ZIP 不是本轮旧整组选择基线。'
    }
}
# A disposable configuration with two ordinary source groups, no personal data.
$a = Join-Path $root 'A'
$b = Join-Path $root 'B'
New-Item -ItemType Directory -Path $a,$b | Out-Null
[IO.File]::WriteAllText((Join-Path $a 'a-move.txt'), 'PopDrop-T03-R01')
[IO.File]::WriteAllText((Join-Path $a 'z-anchor-A.txt'), 'A')
[IO.File]::WriteAllText((Join-Path $b 'z-anchor-B.txt'), 'B')
$cfg = [IO.File]::ReadAllText((Join-Path $repo 'config.example.utf8.ini'))
$cfg = $cfg -replace '(?m)^Path=%USERPROFILE%\\Documents\r?$', ('Path=' + $a)
$cfg = $cfg -replace '(?m)^Path=%USERPROFILE%\\Downloads\r?$', ('Path=' + $b)
$cfg = $cfg -replace '(?m)^Name=文档\r?$', 'Name=来源 A'
$cfg = $cfg -replace '(?m)^Name=下载\r?$', 'Name=来源 B'
$cfg = $cfg -replace '(?m)^SortMode=ModifiedDesc\r?$', 'SortMode=NameAsc'
$cfg = $cfg -replace '(?m)^ViewMode=.*$', 'ViewMode=List'
$cfg = $cfg -replace '(?m)^ShowRecentSidebar=.*$', 'ShowRecentSidebar=0'
$cfg = $cfg -replace '(?m)^WindowHeight=.*$', 'WindowHeight=700'
$cfg = $cfg -replace '(?m)^StartupEnabled=.*$', 'StartupEnabled=0'
$cfg = $cfg -replace '(?m)^DoubleHotkeyWorkspaceId=.*$', 'DoubleHotkeyWorkspaceId='
$cfg = $cfg -replace '(?m)^Path00[12]=%USERPROFILE%\\(?:Desktop|Downloads)\r?$', ''
# Disable only [Preview] Enabled, not the noise filter.
$cfg = [regex]::Replace($cfg, '(?ms)(^\[Preview\]\r?\n.*?^Enabled=)1(?=\r?$)', '${1}0')
if ($cfg -notmatch [regex]::Escape('Path=' + $a) -or
    $cfg -notmatch [regex]::Escape('Path=' + $b)) {
    throw '无法判定（UNAVAILABLE）：隔离测试来源配置失败。'
}
[IO.File]::WriteAllText((Join-Path $app 'config.ini'), $cfg, [Text.Encoding]::Unicode)

function Patch-Copy([string]$Relative,[string]$Old,[string]$New) {
    $path = Join-Path $app $Relative
    $text = [IO.File]::ReadAllText($path).Replace("`r`n","`n")
    $Old = $Old.Replace("`r`n","`n")
    $New = $New.Replace("`r`n","`n")
    $index = $text.IndexOf($Old,[StringComparison]::Ordinal)
    if ($index -lt 0) { throw "无法判定（UNAVAILABLE）：测量接缝不匹配：$Relative" }
    $text = $text.Substring(0,$index) + $New + $text.Substring($index+$Old.Length)
    [IO.File]::WriteAllText($path,$text,(New-Object System.Text.UTF8Encoding($true)))
}

# Both versions: measure refresh dispatch, observed scan commit and rendering.
Patch-Copy 'modules\FileOperations.ahk' @'
    StartBackgroundScan(0, "file-operation", false)
}

CollectConfirmedMovedSourcePaths
'@ @'
    MainHotkeyTraceMark("cross-group-refresh-request")
    StartBackgroundScan(0, "file-operation", false)
    MainHotkeyTraceMark("cross-group-refresh-return")
}

CollectConfirmedMovedSourcePaths
'@
Patch-Copy 'modules\ScanCacheIntegrity.inc' @'
            if IsObject(Panel) && PanelVisible {
                if !WorkerStartedWithComplete || WorkerMainChanged
                    || PendingFileOperationRefresh
                    PopulatePanel()
'@ @'
            t03Refresh := PendingFileOperationRefresh
            if t03Refresh
                MainHotkeyTraceMark("cross-group-scan-committed")
            if IsObject(Panel) && PanelVisible {
                if !WorkerStartedWithComplete || WorkerMainChanged
                    || PendingFileOperationRefresh
                    PopulatePanel()
                if t03Refresh
                    MainHotkeyTraceMark("cross-group-scan-rendered")
'@

if ($Version -eq 'before') {
    Patch-Copy 'modules\DropTarget.ahk' @'
    BeginIncomingDropCommit()
    try {
'@ @'
    BeginIncomingDropCommit()
    MainHotkeyTraceMark("cross-group-drop-enter")
    try {
'@
    Patch-Copy 'modules\DropTarget.ahk' @'
    if IsObject(FileView) && groupId {
        SetListGroupSelected(FileView.Hwnd, groupId, true)
'@ @'
    if IsObject(FileView) && groupId {
        MainHotkeyTraceMark("cross-group-target-change")
        SetListGroupSelected(FileView.Hwnd, groupId, true)
'@
    Patch-Copy 'modules\ContextMenus.ahk' @'
        if stage = 2 { ; CDDS_POSTPAINT
            if hasMark
                DrawInternalReorderMark(lParam)
            return 0
        }
'@ @'
        global ActiveDropHighlightedGroup
        hasDrop := ActiveDropHighlightedGroup != 0
        if stage = 2 { ; CDDS_POSTPAINT
            if hasMark
                DrawInternalReorderMark(lParam)
            if hasDrop
                MainHotkeyTraceMark("cross-group-target-painted")
            return 0
        }
'@
    Patch-Copy 'modules\ContextMenus.ahk' 'return stage = 1 && hasMark ? result | 0x10 : result' 'return stage = 1 && (hasMark || hasDrop) ? result | 0x10 : result'
    Patch-Copy 'modules\FileOperations.ahk' @'
        if !queued
            throw Error("没有项目能够加入 Windows Shell 操作队列。")

        BeginAutoHidePause()
        try performHr := ComCall(21, fileOperation)
        finally EndAutoHidePause()
'@ @'
        if !queued
            throw Error("没有项目能够加入 Windows Shell 操作队列。")

        BeginAutoHidePause()
        MainHotkeyTraceMark("cross-group-native-start")
        try performHr := ComCall(21, fileOperation)
        finally {
            MainHotkeyTraceMark("cross-group-native-end")
            EndAutoHidePause()
        }
'@
    Patch-Copy 'modules\DropTarget.ahk' @'
                    ExecuteLocalDrop(session.Paths, target, effect,
                        session.InternalItems, session.SourceKind)
'@ @'
                    t03Result := ExecuteLocalDrop(session.Paths, target, effect,
                        session.InternalItems, session.SourceKind)
                    MainHotkeyTraceMark("cross-group-drop-accepted")
                    if HasProp(t03Result, "Success")
                        MainHotkeyTraceMark("cross-group-result-published",
                            "success=" t03Result.Success
                            . ";failed=" t03Result.Failed
                            . ";skipped=" (HasProp(t03Result, "Skipped") ? t03Result.Skipped : 0)
                            . ";aborted=" (HasProp(t03Result, "Aborted") ? t03Result.Aborted : 0))
'@
} elseif ($Version -eq 'slow') {
    Patch-Copy 'modules\CrossGroupDrop.ahk' @'
        shellStart := MainHotkeyClock()
'@ @'
        shellStart := MainHotkeyClock()
        Sleep(3000) ; only in the disposable slow-I/O fixture
'@
}

# Validate the complete included script before running the native experiment.
$validation = @(& $Ahk '/ErrorStdOut=UTF-8' '/Validate' (Join-Path $app 'PopDrop.ahk') 2>&1 |
    ForEach-Object { $_.ToString() })
$code = $LASTEXITCODE
@("exit=$code") + $validation | Set-Content -LiteralPath (Join-Path $results 'validate.txt') -Encoding UTF8
if ($code -ne 0) { throw "不通过（FAIL）：语法验证失败：$results" }

$oldTrace = @{}
Get-ChildItem -LiteralPath $env:TEMP -Filter 'popdrop-hotkey-*.tsv' -File |
    ForEach-Object { $oldTrace[$_.FullName] = $_.LastWriteTimeUtc.Ticks }
$oldEnv = $env:POPDROP_HOTKEY_TRACE
$env:POPDROP_HOTKEY_TRACE = '1'
try {
    Write-Host "测量模式：$Version；独立测试副本：$app"
    if ($Version -eq 'slow') {
        Write-Host 'F2 打开面板，将 a-move.txt 从 A 拖到 B；受理后立即滚动/切换显示、确认仍响应；3 秒后观察真实结果。完成后从托盘正常退出。'
    } else {
        Write-Host 'F2 打开面板，待两组加载完毕；将 a-move.txt 在 A、B 之间交替移动 30 次。每次等新位置可见后再反向移动；不按 Ctrl/Shift，不操作 z-anchor 文件。完成后从托盘正常退出。'
    }
    $runOutput = @(& $Ahk '/ErrorStdOut=UTF-8' (Join-Path $app 'PopDrop.ahk') 2>&1 |
        ForEach-Object { $_.ToString() })
    $code = $LASTEXITCODE
    @("exit=$code") + $runOutput | Set-Content -LiteralPath (Join-Path $results 'run.txt') -Encoding UTF8
} finally {
    if ($null -eq $oldEnv) { Remove-Item Env:\POPDROP_HOTKEY_TRACE -ErrorAction SilentlyContinue }
    else { $env:POPDROP_HOTKEY_TRACE = $oldEnv }
}
$traces = @(Get-ChildItem -LiteralPath $env:TEMP -Filter 'popdrop-hotkey-*.tsv' -File |
    Where-Object { -not $oldTrace.ContainsKey($_.FullName) -or $oldTrace[$_.FullName] -ne $_.LastWriteTimeUtc.Ticks })
if ($traces.Count -ne 1) {
    throw "无法判定（UNAVAILABLE）：新 trace 数=$($traces.Count)，预期 1。结果：$results"
}
$trace = Join-Path $results 'trace.tsv'
Copy-Item -LiteralPath $traces[0].FullName -Destination $trace
$rows = @(Import-Csv -LiteralPath $trace -Delimiter "`t" -Encoding UTF8)
$enters = @()
for ($i=0; $i -lt $rows.Count; $i++) {
    if ($rows[$i].event -eq 'cross-group-drop-enter') { $enters += $i }
}
function Tick($Row) { return [long]$Row.tick_ms }
function First-Event($Window,[string]$Event) {
    return ($Window | Where-Object { $_.event -eq $Event } | Select-Object -First 1)
}
function Delta($Start,$End) {
    if ($null -eq $Start -or $null -eq $End) { return $null }
    return ((Tick $End) - (Tick $Start))
}
function Detail-Int($Row,[string]$Key) {
    if ($null -eq $Row) { return $null }
    $m = [regex]::Match([string]$Row.detail, "(?:^|;)$Key=(\d+)(?:;|$)")
    if ($m.Success) { return [int]$m.Groups[1].Value }
    return $null
}

$samples = @()
$failureCount = 0
$missing = 0
for ($k=0; $k -lt $enters.Count; $k++) {
    $idx = $enters[$k]
    $prev = if ($k -eq 0) {0} else {$enters[$k-1]+1}
    $end = if ($k+1 -lt $enters.Count) {$enters[$k+1]-1} else {$rows.Count-1}
    $pre = @()
    if ($idx -gt $prev) { $pre = @($rows[$prev..($idx-1)]) }
    $post = @($rows[$idx..$end])
    $change = $pre | Where-Object { $_.event -eq 'cross-group-target-change' } | Select-Object -Last 1
    $paint = $null
    if ($null -ne $change) {
        $paint = $pre | Where-Object { $_.event -eq 'cross-group-target-painted' -and (Tick $_) -ge (Tick $change) } | Select-Object -First 1
    }
    $ack = First-Event $post 'cross-group-drop-accepted'
    $result = First-Event $post 'cross-group-result-published'
    $native = First-Event $post 'cross-group-native-result'
    $nativeStart = First-Event $post 'cross-group-native-start'
    $nativeEnd = First-Event $post 'cross-group-native-end'
    $refresh = First-Event $post 'cross-group-refresh-request'
    $refreshReturn = First-Event $post 'cross-group-refresh-return'
    $scan = First-Event $post 'cross-group-scan-committed'
    $render = First-Event $post 'cross-group-scan-rendered'
    $shellMs = if ($Version -eq 'before') { Delta $nativeStart $nativeEnd } else { Detail-Int $native 'shell_ms' }
    $prepareMs = if ($Version -eq 'before') { Delta $rows[$idx] $nativeStart } else { Detail-Int $native 'prepare_ms' }
    $success = (Detail-Int $result 'success') -eq 1 -and (Detail-Int $result 'failed') -eq 0 -and
        (Detail-Int $result 'skipped') -eq 0 -and (Detail-Int $result 'aborted') -eq 0
    if (-not $success) { $failureCount++ }
    $targetMs = Delta $change $paint
    $ackMs = Delta $rows[$idx] $ack
    if ($null -eq $targetMs -or $null -eq $ackMs -or $null -eq $shellMs -or $null -eq $result -or
        $null -eq $scan -or $null -eq $render) { $missing++ }
    $samples += [pscustomobject]@{
        sequence=$k+1; target_to_paint_ms=$targetMs; drop_callback_to_feedback_ms=$ackMs
        prepare_ms=$prepareMs; shell_ms=$shellMs
        drop_callback_to_result_ms=(Delta $rows[$idx] $result)
        refresh_dispatch_ms=(Delta $refresh $refreshReturn)
        refresh_to_scan_observed_ms=(Delta $refresh $scan)
        scan_render_ms=(Delta $scan $render)
        success=$success
    }
}
$samples | Export-Csv -LiteralPath (Join-Path $results 'samples.csv') -NoTypeInformation -Encoding UTF8
$metrics = @('target_to_paint_ms','drop_callback_to_feedback_ms','prepare_ms','shell_ms',
    'drop_callback_to_result_ms','refresh_dispatch_ms','refresh_to_scan_observed_ms','scan_render_ms')
$summary = foreach ($metric in $metrics) {
    $values = @($samples | ForEach-Object { $_.$metric } |
        Where-Object { $null -ne $_ -and $_ -ge 0 } | Sort-Object)
    if ($values.Count) {
        [pscustomobject]@{metric=$metric; n=$values.Count
            P50=$values[[int][Math]::Ceiling(.50*$values.Count)-1]
            P95=$values[[int][Math]::Ceiling(.95*$values.Count)-1]
            Max=$values[-1]}
    }
}
$summary | Export-Csv -LiteralPath (Join-Path $results 'summary.csv') -NoTypeInformation -Encoding UTF8
$summary | Format-Table -AutoSize | Out-Host
$expected = if ($Version -eq 'slow') {1} else {30}
$finalFolder = if ($expected % 2) {$b} else {$a}
$otherFolder = if ($expected % 2) {$a} else {$b}
$finalFile = Join-Path $finalFolder 'a-move.txt'
$otherFile = Join-Path $otherFolder 'a-move.txt'
$fileOK = (Test-Path -LiteralPath $finalFile -PathType Leaf) -and
    -not (Test-Path -LiteralPath $otherFile) -and
    ([IO.File]::ReadAllText($finalFile) -eq 'PopDrop-T03-R01')
$traceOK = @($rows | Where-Object { $_.event -eq 'trace-summary' -and $_.detail -eq 'dropped=0' }).Count -eq 1
$complete = $code -eq 0 -and $samples.Count -eq $expected -and $missing -eq 0 -and
    $traceOK -and $fileOK
$status = if ($samples.Count -eq $expected -and (-not $fileOK -or $failureCount -gt 0)) {
    '不通过（FAIL）：文件或操作结果异常'
} elseif (-not $complete) {
    '无法判定（UNAVAILABLE）：采集不完整或运行环境异常'
} else {
    '通过（PASS）：本组采集完整且结果正确'
}
@("状态=$status","模式=$Version","样本数=$($samples.Count)","失败数=$failureCount",
    "缺失样本=$missing","最终文件=$fileOK","trace完整=$traceOK",
    '注意：反馈计时起点是 OLE Drop 回调，不包含物理松手至回调调度延迟；不能单独作为完整 PF-01 的通过证据。') |
    Set-Content -LiteralPath (Join-Path $results 'result.txt') -Encoding UTF8
Write-Host "$status；样本=$($samples.Count)，失败=$failureCount，缺失=$missing。"
Write-Host "结果目录：$results；隔离测试文件：$root"
