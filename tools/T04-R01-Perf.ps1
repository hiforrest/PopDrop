# Windows PowerShell 5.1 / 7：仅使用临时副本，不写入真实配置、启动项或数据。
param(
    [Parameter(Mandatory=$true)][string]$BaselineZip,
    [string]$Ahk = 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$repo = Split-Path -Parent $PSScriptRoot
if (!(Test-Path -LiteralPath $Ahk -PathType Leaf)) { throw '无法判定（UNAVAILABLE）：未找到 AutoHotkey v2。' }
if (!(Test-Path -LiteralPath $BaselineZip -PathType Leaf)) { throw '未执行（NOT EXECUTED）：找不到原始 input ZIP。' }
try {
    $m = [Threading.Mutex]::OpenExisting('Local\PopDrop.Main')
    $m.Dispose()
    throw '未执行（NOT EXECUTED）：请先通过托盘退出所有 PopDrop 实例。'
} catch [Threading.WaitHandleCannotBeOpenedException] {}
$root = Join-Path $env:TEMP ('PopDrop-T04-R01-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
$baseline = Join-Path $root 'baseline'
$results = Join-Path $repo ('t04-r01-results\' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff'))
New-Item -ItemType Directory -Path $root,$baseline,$results | Out-Null
Expand-Archive -LiteralPath $BaselineZip -DestinationPath $baseline
if (!(Test-Path -LiteralPath (Join-Path $baseline '.scratch\popdrop-i1\issues\04-settings-responsive-save.md'))) {
    throw '无法判定（UNAVAILABLE）：ZIP 不是本轮原始输入。'
}
$a = Join-Path $root 'source-A'
$b = Join-Path $root 'source-B'
New-Item -ItemType Directory -Path $a,$b | Out-Null
1..100 | ForEach-Object {
    [IO.File]::WriteAllText((Join-Path $a "A-$_.txt"), 'test')
    [IO.File]::WriteAllText((Join-Path $b "B-$_.txt"), 'test')
}
$cfg = [IO.File]::ReadAllText((Join-Path $repo 'config.example.utf8.ini'))
$cfg = $cfg -replace '(?m)^Path=%USERPROFILE%\\Documents\r?$', ('Path=' + $a)
$cfg = $cfg -replace '(?m)^Path=%USERPROFILE%\\Downloads\r?$', ('Path=' + $b)
$cfg = $cfg -replace '(?m)^WindowMode=.*$', 'WindowMode=normal'
$cfg = $cfg -replace '(?m)^ViewMode=.*$', 'ViewMode=List'
$cfg = $cfg -replace '(?m)^ThumbnailPolicy=.*$', 'ThumbnailPolicy=Fast'
$cfg = $cfg -replace '(?m)^StartupEnabled=.*$', 'StartupEnabled=0'
$cfg = $cfg -replace '(?m)^ThumbnailHorizontalGap=.*$', 'ThumbnailHorizontalGap=14'
$cfg = $cfg -replace '(?m)^Path00[12]=%USERPROFILE%\\(?:Desktop|Downloads)\r?$', ''
$cfg = [regex]::Replace($cfg, '(?ms)(^\[Preview\]\r?\n.*?^Enabled=)1(?=\r?$)', '${1}0')
if (!$cfg.Contains('Path=' + $a) -or !$cfg.Contains('Path=' + $b)) { throw '无法判定（UNAVAILABLE）：隔离来源配置错误。' }
$utf8bom = New-Object System.Text.UTF8Encoding($true)
function Replace-Exact([string]$path,[string]$old,[string]$new) {
    $txt = [IO.File]::ReadAllText($path).Replace("`r`n","`n")
    $old = $old.Replace("`r`n","`n"); $new = $new.Replace("`r`n","`n")
    $pos = $txt.IndexOf($old,[StringComparison]::Ordinal)
    if ($pos -lt 0) { throw "无法判定（UNAVAILABLE）：测量接缝不匹配：$path / $old" }
    [IO.File]::WriteAllText($path,($txt.Substring(0,$pos)+$new+$txt.Substring($pos+$old.Length)),$utf8bom)
}
$all = @()
foreach ($version in @('before','after')) {
    $app = Join-Path $root $version
    New-Item -ItemType Directory -Path $app | Out-Null
    Get-ChildItem -LiteralPath $repo -File -Filter '*.ahk' | Copy-Item -Destination $app
    foreach ($dir in @('modules','assets')) { Copy-Item -LiteralPath (Join-Path $repo $dir) -Destination $app -Recurse }
    # Use the complete canonical assets and current sources, overlay only the original supplied
    # source files for before. Both versions use the identical generated fixture.
    if ($version -eq 'before') {
        Get-ChildItem -LiteralPath $baseline -Recurse -File | Where-Object {
            $_.Extension -in @('.ahk','.inc') -and $_.FullName.Substring($baseline.Length+1) -notmatch '^tools\\'
        } | ForEach-Object {
            $relative = $_.FullName.Substring($baseline.Length+1)
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $app $relative) -Force
        }
    }
    $settings = Join-Path $app 'SettingsGui.ahk'
    $core = Join-Path $app 'modules\CoreUtilities.ahk'
    $entry = Join-Path $app 'PopDrop.ahk'
    [IO.File]::WriteAllText((Join-Path $app 'config.ini'),$cfg,[Text.Encoding]::Unicode)
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'T04-R01-Perf.ahk') -Destination $app
    Replace-Exact $core '    return startup "\PopDrop.lnk"' '    return A_ScriptDir "\t04-isolated-startup.lnk"'
    Replace-Exact $settings '    manager := {List: list, Up: up, Down: down}' "    manager := {List: list, Up: up, Down: down}`n    c.T04PerfManager := manager"
    Replace-Exact $entry 'InitFileOperationProgressSink()' "InitFileOperationProgressSink()`nSetTimer(T04PerfRun, -1000)"
    [IO.File]::AppendAllText($entry,"`r`n#Include T04-R01-Perf.ahk`r`n",$utf8bom)
    if ($version -eq 'before') {
        Replace-Exact $settings '    validation := ValidateSettingsDraft(c)' @'
    validationPhase := MainHotkeyTraceBegin("settings-validation")
    try validation := ValidateSettingsDraft(c)
    finally MainHotkeyTraceEnd(validationPhase)
'@
        Replace-Exact $settings @'
        CreateConfigBackup()
        AtomicConfigEdit(WriteSettingsDraft.Bind(c.Draft))
        ApplyStartupShortcut(c.Draft.General.StartupEnabled)
'@ @'
        writePhase := MainHotkeyTraceBegin("settings-write")
        CreateConfigBackup()
        AtomicConfigEdit(WriteSettingsDraft.Bind(c.Draft))
        MainHotkeyTraceEnd(writePhase)
        applyPhase := MainHotkeyTraceBegin("settings-apply")
        ApplyStartupShortcut(c.Draft.General.StartupEnabled)
'@
        Replace-Exact $settings @'
        BuildTrayMenu()
        PopulatePanel()
        PopulateRecentSidebar()
        StartBackgroundScan()
'@ @'
        BuildTrayMenu()
        MainHotkeyTraceEnd(applyPhase)
        redrawPhase := MainHotkeyTraceBegin("settings-redraw")
        PopulatePanel()
        PopulateRecentSidebar()
        MainHotkeyTraceEnd(redrawPhase)
        scanPhase := MainHotkeyTraceBegin("settings-scan-dispatch")
        StartBackgroundScan()
        MainHotkeyTraceEnd(scanPhase)
'@
        Replace-Exact $settings @'
        RefreshWorkspaceManagerList(c, manager, selectedId)
        SetUserStatus("工作区顺序已更新")
'@ @'
        RefreshWorkspaceManagerList(c, manager, selectedId)
        DllCall("user32\RedrawWindow", "ptr", manager.List.Hwnd,
            "ptr", 0, "ptr", 0, "uint", 0x185, "int")
        MainHotkeyTraceMark("settings-order-feedback")
        SetUserStatus("工作区顺序已更新")
'@
    }
    $env:POPDROP_HOTKEY_TRACE = '1'
    Write-Host "测量 $version：30 次普通编辑/保存、30 次工作区排序。请勿操作隔离窗口。"
    $proc = Start-Process -FilePath $Ahk -ArgumentList @('/ErrorStdOut',('"' + $entry + '"')) -WorkingDirectory $app -PassThru
    if (!$proc.WaitForExit(300000)) {
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        throw "无法判定（UNAVAILABLE）：$version 超时，检查是否有错误弹窗。隔离副本：$app"
    }
    $trace = Join-Path $env:TEMP ("popdrop-hotkey-" + $proc.Id + ".tsv")
    $probeResult = Join-Path $app 't04-probe-result.txt'
    if (!(Test-Path -LiteralPath $trace) -or !(Test-Path -LiteralPath $probeResult)) { throw "无法判定（UNAVAILABLE）：$version 未生成完整结果，隔离副本：$app" }
    Copy-Item -LiteralPath $trace -Destination (Join-Path $results "$version-trace.tsv")
    Copy-Item -LiteralPath $probeResult -Destination (Join-Path $results "$version-result.txt")
    $rows = Import-Csv -LiteralPath $trace -Delimiter "`t"
    $starts = @{}
    $sample = $null
    foreach ($r in $rows) {
        $t = [double]$r.tick_ms
        if ($r.event -eq 'settings-perf-begin') {
            $v = $r.detail.Split('|')
            $sample = [ordered]@{Version=$version; Case=$v[0]; Index=[int]$v[1]; TotalMs=0; FeedbackMs=$null; ValidationMs=0; WriteMs=0; ApplyMs=0; RedrawMs=0; ScanDispatchMs=0; ScanStartCalls=0; Result='未执行'; Start=$t}
        } elseif ($null -ne $sample -and $r.event -eq 'settings-order-feedback') {
            $sample.FeedbackMs = $t - $sample.Start
        } elseif ($null -ne $sample -and $r.event -eq 'begin') {
            $starts[$r.span] = @{Name=$r.detail; Tick=$t}
        } elseif ($null -ne $sample -and $r.event -eq 'end' -and $starts.ContainsKey($r.span)) {
            $sp = $starts[$r.span]; $starts.Remove($r.span)
            $ms = $t - $sp.Tick
            switch ($sp.Name) {
                'settings-validation' { $sample.ValidationMs += $ms }
                'settings-write' { $sample.WriteMs += $ms }
                'settings-apply' { $sample.ApplyMs += $ms }
                'settings-redraw' { $sample.RedrawMs += $ms }
                'settings-scan-dispatch' { $sample.ScanDispatchMs += $ms }
                'scan-start' { $sample.ScanStartCalls++ }
            }
        } elseif ($null -ne $sample -and $r.event -eq 'settings-perf-end') {
            $sample.TotalMs = $t - $sample.Start
            if ($sample.Case -eq 'edit') { $sample.FeedbackMs = $sample.TotalMs }
            if ($version -eq 'after') { $sample.ApplyMs = [Math]::Max(0,$sample.ApplyMs-$sample.RedrawMs) }
            $sample.Result = $r.detail.Split('|')[2]
            $all += [pscustomobject]$sample
            $sample = $null
        }
    }
    if ($proc.ExitCode -ne 0 -or (Get-Content -LiteralPath $probeResult -Raw) -notmatch '^PASS') {
        Write-Host "$version 不通过（FAIL）：详见 $probeResult"
    }
}
$all | Select-Object * -ExcludeProperty Start | Export-Csv -LiteralPath (Join-Path $results 'samples.csv') -Encoding UTF8 -NoTypeInformation
function Get-Stats($values) {
    $v = @($values | Sort-Object)
    if ($v.Count -eq 0) { return $null }
    $p50 = $v[[Math]::Ceiling($v.Count*0.5)-1]
    $p95 = $v[[Math]::Ceiling($v.Count*0.95)-1]
    return @{P50=[Math]::Round($p50,2); P95=[Math]::Round($p95,2); Max=[Math]::Round($v[-1],2)}
}
$summary = foreach ($version in @('before','after')) {
    foreach ($category in @('edit','save','order','scan-after-hide')) {
        $set = @($all | Where-Object { $_.Version -eq $version -and $_.Case -eq $category })
        $required = if ($category -eq 'scan-after-hide') { 1 } else { 30 }
        $failed = $required - @($set | Where-Object {$_.Result -eq 'PASS'}).Count
        foreach ($metric in @('TotalMs','FeedbackMs','ValidationMs','WriteMs','ApplyMs','RedrawMs','ScanDispatchMs')) {
            $values = @($set | Where-Object {$null -ne $_.$metric} | ForEach-Object { $_.$metric })
            $stat = Get-Stats $values
            if ($null -eq $stat) { continue }
            [pscustomobject]@{Version=$version; Case=$category; Metric=$metric; N=$values.Count; FailedOrMissing=$failed; P50=$stat.P50; P95=$stat.P95; Max=$stat.Max}
        }
    }
}
$summary | Export-Csv -LiteralPath (Join-Path $results 'summary.csv') -Encoding UTF8 -NoTypeInformation
$summary | Format-Table -AutoSize
$issues = @()
foreach ($rule in @(@('edit','FeedbackMs',150),@('order','FeedbackMs',150),@('save','TotalMs',500),@('order','TotalMs',500))) {
    $row = @($summary | Where-Object {$_.Version -eq 'after' -and $_.Case -eq $rule[0] -and $_.Metric -eq $rule[1]})
    if ($row.Count -ne 1 -or $row[0].N -ne 30 -or $row[0].FailedOrMissing -ne 0 -or $row[0].P95 -gt $rule[2]) {
        $issues += ($rule[0] + '/' + $rule[1])
    }
}
if ($issues.Count) { Write-Host ('不通过或无法判定：' + ($issues -join ', ')) }
else { Write-Host '通过（PASS）：after 样本的指定延迟阈值；仍需人工确认真实交互与功能。' }
Write-Host "结果目录：$results；原始隔离目录：$root"
