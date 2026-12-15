# Windows PowerShell 5.1 / 7；隔离前后源码、配置、缓存和测试文件。
# 默认真实 Windows 鼠标输入 + 外部启动替身；-RealLaunch 会调用真实默认应用。
param(
    [Parameter(Mandatory=$true)][string]$BaselineZip,
    [string]$Ahk = 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe',
    [ValidateRange(30,200)][int]$Samples = 30,
    [switch]$RealLaunch
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$repo = Split-Path -Parent $PSScriptRoot
if (!(Test-Path -LiteralPath $Ahk -PathType Leaf)) { throw 'UNAVAILABLE（无法判定）：未找到 AutoHotkey v2。' }
if (!(Test-Path -LiteralPath $BaselineZip -PathType Leaf)) { throw 'NOT EXECUTED（未执行）：找不到原始 input ZIP。' }
try {
    $mutex = [Threading.Mutex]::OpenExisting('Local\PopDrop.Main')
    $mutex.Dispose()
    throw 'NOT EXECUTED（未执行）：请先从托盘退出所有 PopDrop 实例。'
} catch [Threading.WaitHandleCannotBeOpenedException] {}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$root = Join-Path $env:TEMP "PopDrop-T05-R01-$stamp"
$results = Join-Path $repo "t05-r01-results\$stamp"
$baseline = Join-Path $root 'baseline'
$sourceA = Join-Path $root 'source-a'
$sourceB = Join-Path $root 'source-b'
New-Item -ItemType Directory -Path $root,$results,$baseline,$sourceA,$sourceB | Out-Null
Expand-Archive -LiteralPath $BaselineZip -DestinationPath $baseline
if (!(Test-Path -LiteralPath (Join-Path $baseline '.scratch\popdrop-i1\issues\05-reliable-file-double-click.md'))) {
    throw 'UNAVAILABLE（无法判定）：原始 ZIP 不包含 Ticket 05。'
}
$fixture = Join-Path $sourceA 'T05 fixture.txt'
[IO.File]::WriteAllText($fixture,'PopDrop T05 fixture')
$cfg = [IO.File]::ReadAllText((Join-Path $repo 'config.example.utf8.ini'))
$cfg = $cfg -replace '(?m)^Path=%USERPROFILE%\\Documents\r?$', ('Path=' + $sourceA)
$cfg = $cfg -replace '(?m)^Path=%USERPROFILE%\\Downloads\r?$', ('Path=' + $sourceB)
$cfg = $cfg -replace '(?m)^WindowMode=.*$', 'WindowMode=always_on_top'
$cfg = $cfg -replace '(?m)^ViewMode=.*$', 'ViewMode=List'
$cfg = $cfg -replace '(?m)^ThumbnailPolicy=.*$', 'ThumbnailPolicy=Fast'
$cfg = $cfg -replace '(?m)^StartupEnabled=.*$', 'StartupEnabled=0'
$cfg = [regex]::Replace($cfg, '(?ms)(^\[Preview\]\r?\n.*?^Enabled=)1(?=\r?$)', '${1}0')
if (!$cfg.Contains('Path=' + $sourceA) -or !$cfg.Contains('Path=' + $sourceB)) {
    throw 'UNAVAILABLE（无法判定）：隔离来源配置不匹配。'
}
$utf8bom = New-Object System.Text.UTF8Encoding($true)
function Replace-Exact([string]$path,[string]$old,[string]$new) {
    $txt = [IO.File]::ReadAllText($path).Replace("`r`n","`n")
    $old = $old.Replace("`r`n","`n"); $new = $new.Replace("`r`n","`n")
    $pos = $txt.IndexOf($old,[StringComparison]::Ordinal)
    if ($pos -lt 0 -or $txt.IndexOf($old,$pos+$old.Length,[StringComparison]::Ordinal) -ge 0) {
        throw "UNAVAILABLE（无法判定）：测量接缝不唯一或不匹配：$path"
    }
    [IO.File]::WriteAllText($path,($txt.Substring(0,$pos)+$new+$txt.Substring($pos+$old.Length)),$utf8bom)
}

if (-not ('PopDropT05Mouse' -as [type])) {
    Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class PopDropT05Mouse {
    [StructLayout(LayoutKind.Sequential)]
    public struct POINT { public int X; public int Y; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int x,int y);
    [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
    [DllImport("user32.dll")] public static extern void mouse_event(uint flags,uint dx,uint dy,uint data,UIntPtr extra);
    [DllImport("kernel32.dll")] public static extern ulong GetTickCount64();
    public static long HwndAt(int x,int y) { return WindowFromPoint(new POINT {X=x,Y=y}).ToInt64(); }
    public static void Down() { mouse_event(2,0,0,0,UIntPtr.Zero); }
    public static void Up() { mouse_event(4,0,0,0,UIntPtr.Zero); }
}
'@
}
[void][PopDropT05Mouse]::SetProcessDPIAware()
function Quantile($values,[double]$p) {
    $sorted = @($values | Sort-Object)
    if (!$sorted.Count) { return $null }
    return $sorted[[Math]::Max(0,[int][Math]::Ceiling($p*$sorted.Count)-1)]
}
function Wait-Ready($proc,[string]$path) {
    $deadline = (Get-Date).AddSeconds(45)
    while (!(Test-Path -LiteralPath $path)) {
        if ($proc.HasExited) { throw 'UNAVAILABLE（无法判定）：隔离 PopDrop 提前退出，请检查日志。' }
        if ((Get-Date) -gt $deadline) { throw 'UNAVAILABLE（无法判定）：初始窗口或扫描超时。' }
        Start-Sleep -Milliseconds 100
    }
    # 文件由一次 FileAppend 写出；避免读到尚未完成的记录。
    Start-Sleep -Milliseconds 200
    $r = @(Import-Csv -LiteralPath $path -Delimiter "`t")
    if ($r.Count -ne 1 -or !$r[0].hwnd) { throw 'UNAVAILABLE（无法判定）：坐标记录不完整。' }
    return $r[0]
}
# Event 1000 的 EventData 数值为十六进制；兼容有名称及旧式无名称字段。
function Convert-T05EventHex([string]$value) {
    if ($value -notmatch '^(?:0x)?[0-9a-f]+$') { return $null }
    try { return [Convert]::ToUInt64(($value -replace '^0x',''),16) } catch { return $null }
}
function Find-T05KnownExitCrash([int]$processId,[long]$startFileTime,[string]$exe,[datetime]$stopTime) {
    # 日志可能滞后于进程退出。只查询停止请求附近的 Application Error 1000。
    $deadline = (Get-Date).AddSeconds(20)
    do {
        $records = @(Get-WinEvent -FilterHashtable @{
            LogName='Application'; ProviderName='Application Error'; Id=1000
            StartTime=$stopTime.AddSeconds(-2)
        } -ErrorAction SilentlyContinue)
        foreach ($record in $records) {
            $raw = $record.ToXml()
            $xml = [xml]$raw
            $nodes = @($xml.Event.EventData.Data)
            $data = @{}
            foreach ($node in $nodes) {
                if ($node -is [System.Xml.XmlElement] -and $node.HasAttribute('Name')) {
                    $data[$node.GetAttribute('Name')] = $node.InnerText
                }
            }
            # Windows 10 某些版本的 Application Error 1000 没有命名字段。
            # 仅在全部无名称且具有完整标准字段时使用固定插入字符串顺序。
            if ($data.Count -eq 0 -and $record.Properties.Count -ge 13) {
                $v = $record.Properties
                $data = @{
                    AppName=[string]$v[0].Value; AppVersion=[string]$v[1].Value
                    ModuleName=[string]$v[3].Value; ExceptionCode=[string]$v[6].Value
                    FaultingOffset=[string]$v[7].Value; ProcessId=[string]$v[8].Value
                    ProcessCreationTime=[string]$v[9].Value; AppPath=[string]$v[10].Value
                }
            }
            if ((Convert-T05EventHex $data.ProcessId) -ne [uint64]$processId -or
                (Convert-T05EventHex $data.ProcessCreationTime) -ne [uint64]$startFileTime -or
                $data.AppPath -ne $exe -or
                $data.AppName -ne 'AutoHotkey64.exe' -or
                $data.AppVersion -ne '2.0.26.0' -or
                $data.ModuleName -ne 'gdiplus.DLL_unloaded' -or
                (Convert-T05EventHex $data.ExceptionCode) -ne [uint64]3221225477 -or
                (Convert-T05EventHex $data.FaultingOffset) -ne [uint64]37418) { continue }
            return [pscustomobject]@{RecordId=$record.RecordId; Xml=$raw}
        }
        if ((Get-Date) -ge $deadline) { break }
        Start-Sleep -Milliseconds 500
    } while ($true)
    return $null
}
$launchMode = if ($RealLaunch) {'真实默认应用'} else {'外部动作替身（仅请求边界）'}
Write-Host "测试方式：$launchMode。请保持桌面解锁，测试期间不要操作鼠标键盘。"
if ($RealLaunch) { Write-Host "真实模式将尝试启动同一测试文本 $($Samples*2) 次；请事先确认 .txt 默认应用无首次提示。" }

$oldEnv = @{}
foreach ($key in @('POPDROP_T05_REAL_LAUNCH','POPDROP_T05_FIXTURE','POPDROP_FILE_OPEN_TRACE','POPDROP_HOTKEY_TRACE')) {
    $oldEnv[$key] = [Environment]::GetEnvironmentVariable($key,'Process')
}
$env:POPDROP_T05_REAL_LAUNCH = if ($RealLaunch) {'1'} else {'0'}
$env:POPDROP_T05_FIXTURE = $fixture
$env:POPDROP_FILE_OPEN_TRACE = '0'
$env:POPDROP_HOTKEY_TRACE = '0'
$all = @()
$summaries = @()
$proc = $null
$stdoutFile = $null
$stderrFile = $null
$stdoutTask = $null
$stderrTask = $null
try {
    foreach ($version in @('before','after')) {
        $app = Join-Path $root $version
        New-Item -ItemType Directory -Path $app | Out-Null
        Get-ChildItem -LiteralPath $repo -File -Filter '*.ahk' | Copy-Item -Destination $app
        foreach ($dir in @('modules','assets')) {
            Copy-Item -LiteralPath (Join-Path $repo $dir) -Destination $app -Recurse
        }
        if (Test-Path -LiteralPath (Join-Path $repo 'native\bin')) {
            New-Item -ItemType Directory -Path (Join-Path $app 'native') | Out-Null
            Copy-Item -LiteralPath (Join-Path $repo 'native\bin') -Destination (Join-Path $app 'native') -Recurse
        }
        if ($version -eq 'before') {
            Get-ChildItem -LiteralPath $baseline -Recurse -File | Where-Object {
                $_.Extension -in @('.ahk','.inc') -and $_.FullName.Substring($baseline.Length+1) -notmatch '^tools\\'
            } | ForEach-Object {
                $relative = $_.FullName.Substring($baseline.Length+1)
                Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $app $relative) -Force
            }
        }
        $entry = Join-Path $app 'PopDrop.ahk'
        $pointer = Join-Path $app 'modules\PointerInput.ahk'
        $item = Join-Path $app 'modules\ItemActions.ahk'
        [IO.File]::WriteAllText((Join-Path $app 'config.ini'),$cfg,[Text.Encoding]::Unicode)
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'T05-R01-Perf.ahk') -Destination $app
        Replace-Exact (Join-Path $app 'modules\CoreUtilities.ahk') '    return startup "\PopDrop.lnk"' '    return A_ScriptDir "\t05-isolated-startup.lnk"'
        Replace-Exact $entry 'OnMessage(0x004E, FileViewNotify)         ; WM_NOTIFY (group header click)' "OnMessage(0x004E, FileViewNotify)         ; WM_NOTIFY (group header click)`nSetTimer(T05PerfReady, -1000)"
        Replace-Exact $pointer '    isMainView := IsObject(FileView) && hwnd = FileView.Hwnd' "    T05PerfObserveInput(msg, hwnd)`n    isMainView := IsObject(FileView) && hwnd = FileView.Hwnd"
        if ($version -eq 'before') {
            Replace-Exact $item '    try Run(path)' '    try T05PerfLaunch(path)'
        } else {
            Replace-Exact $item '            Run(path)' '            T05PerfLaunch(path)'
        }
        [IO.File]::AppendAllText($entry,"`r`n#Include T05-R01-Perf.ahk`r`n",$utf8bom)
        $label = if ($version -eq 'before') {'修改前'} else {'修改后'}
        Write-Host "$label：开始 $Samples 次原生双击测量。"
        # PS 5.1 的 Start-Process 会重建环境字典，大小写重复的变量可能使其失败。
        # 直接启动 .NET Process，不访问 Environment/EnvironmentVariables，让 Windows 继承原环境。
        $startInfo = New-Object System.Diagnostics.ProcessStartInfo
        $startInfo.FileName = (Resolve-Path -LiteralPath $Ahk).ProviderPath
        $startInfo.Arguments = '/ErrorStdOut "' + $entry + '"'
        $startInfo.WorkingDirectory = $app
        $startInfo.UseShellExecute = $false
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        $stdoutFile = [IO.File]::Open((Join-Path $results "$version-stdout.txt"), [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        $stderrFile = [IO.File]::Open((Join-Path $results "$version-stderr.txt"), [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        $proc = [Diagnostics.Process]::Start($startInfo)
        if ($null -eq $proc) { throw "UNAVAILABLE（无法判定）：$label 未取得隔离进程对象。" }
        # 在进程仍运行时保留句柄，退出后仍可查询真实退出码。
        [void]$proc.Handle
        $processId = $proc.Id
        $processStartFileTime = $proc.StartTime.ToFileTimeUtc()
        # 两路同时异步写入原始字节，避免管道写满，也不改变日志编码。
        $stdoutTask = $proc.StandardOutput.BaseStream.CopyToAsync($stdoutFile)
        $stderrTask = $proc.StandardError.BaseStream.CopyToAsync($stderrFile)
        $ready = Wait-Ready $proc (Join-Path $app 't05-ready.tsv')
        $x = [int]$ready.x; $y = [int]$ready.y; $hwnd = [long]$ready.hwnd
        $dc = [int]$ready.double_click_ms
        $hold = [Math]::Max(1,[Math]::Min(25,[int][Math]::Floor($dc/4)))
        $gap = [Math]::Max(1,[Math]::Min(60,[int][Math]::Floor($dc/4)))
        $settle = if ($RealLaunch) {[Math]::Max(1200,$dc+200)} else {[Math]::Max(650,$dc+200)}
        $windows = @()
        for ($i=1; $i -le $Samples; $i++) {
            if ($proc.HasExited) { throw "UNAVAILABLE（无法判定）：$label 进程在样本 $i 前退出。" }
            if (![PopDropT05Mouse]::SetCursorPos($x,$y) -or [PopDropT05Mouse]::HwndAt($x,$y) -ne $hwnd) {
                throw "UNAVAILABLE（无法判定）：$label 样本 $i 的目标窗口被遮挡或坐标失效。"
            }
            $start = [long][PopDropT05Mouse]::GetTickCount64()
            [PopDropT05Mouse]::Down()
            try { Start-Sleep -Milliseconds $hold } finally { [PopDropT05Mouse]::Up() }
            Start-Sleep -Milliseconds $gap
            [PopDropT05Mouse]::Down()
            try { Start-Sleep -Milliseconds $hold } finally { [PopDropT05Mouse]::Up() }
            Start-Sleep -Milliseconds $settle
            $end = [long][PopDropT05Mouse]::GetTickCount64()
            $windows += [pscustomobject]@{sample=$i;start=$start;end=$end}
        }
        $windows | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath (Join-Path $results "$version-input-windows.csv")
        # 最后一个采样窗口之后仍须存活；提前退出不适用退出阶段例外。
        if ($proc.HasExited) { throw "UNAVAILABLE（无法判定）：$label 在停止请求前提前退出（退出码 $($proc.ExitCode)）。" }
        $stopTime = Get-Date
        New-Item -ItemType File -Path (Join-Path $app 't05-stop') | Out-Null
        if (!$proc.WaitForExit(15000)) { throw 'UNAVAILABLE（无法判定）：隔离应用未正常退出；检查是否出现默认应用或错误弹窗。' }
        $exitCode = $proc.ExitCode
        if ($null -eq $exitCode) { throw "UNAVAILABLE（无法判定）：$label 未能读取隔离应用退出码。" }
        # 不使用无限等待；若其他进程继承了管道，也不会永久卡在日志收尾。
        if (![Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]@($stdoutTask,$stderrTask), 5000)) {
            throw "UNAVAILABLE（无法判定）：$label 标准输出或标准错误日志收尾超时（退出码 $exitCode）。"
        }
        $stdoutFile.Dispose()
        $stdoutFile = $null
        $stderrFile.Dispose()
        $stderrFile = $null
        $stdoutTask = $null
        $stderrTask = $null
        $proc.StandardOutput.Dispose()
        $proc.StandardError.Dispose()
        $proc.Dispose()
        $proc = $null
        $exitInfo = [pscustomobject][ordered]@{
            version=$version; process_id=$processId; exit_code=$exitCode
            exit_status='UNCONFIRMED'; crash_event_record_id=''
        }
        $exitPath = Join-Path $results "$version-exit.csv"
        $exitInfo | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath $exitPath
        # 保存可用证据，即使退出码不被允许也不丢弃已采集的记录。
        $eventPath = Join-Path $app 't05-events.tsv'
        $ackPath = Join-Path $app 't05-stop-ack.tsv'
        $probeError = Join-Path $app 't05-probe-error.txt'
        foreach ($evidencePath in @($ackPath,$probeError)) {
            if (Test-Path -LiteralPath $evidencePath -PathType Leaf) {
                Copy-Item -LiteralPath $evidencePath -Destination (Join-Path $results ($version+'-'+[IO.Path]::GetFileName($evidencePath)))
            }
        }
        # 保留原事件日志文件名（兼容既有分析流程）。
        if (Test-Path -LiteralPath $eventPath -PathType Leaf) {
            Copy-Item -LiteralPath $eventPath -Destination (Join-Path $results "$version-events.tsv")
        }
        if ($exitCode -ne 0 -and $exitCode -ne -1073741819) {
            throw "UNAVAILABLE（无法判定）：$label 隔离应用退出码 $exitCode。"
        }
        if ($windows.Count -ne $Samples -or
            !(Test-Path -LiteralPath $eventPath -PathType Leaf) -or
            !(Test-Path -LiteralPath $ackPath -PathType Leaf) -or
            (Test-Path -LiteralPath $probeError)) {
            throw "UNAVAILABLE（无法判定）：$label 缺少完整采样或正常停止确认，或探针报错（退出码 $exitCode）。"
        }
        $events = @(Import-Csv -LiteralPath $eventPath -Delimiter "`t")
        $ack = [IO.File]::ReadAllText($ackPath).TrimEnd([char[]]"`r`n")
        if ($ack -cne ("$processId`t" + $events.Count)) {
            throw "UNAVAILABLE（无法判定）：$label 停止确认中的进程或事件数量不匹配（退出码 $exitCode）。"
        }
        if ($exitCode -eq -1073741819) {
            $crash = Find-T05KnownExitCrash $processId $processStartFileTime $startInfo.FileName $stopTime
            if ($null -eq $crash) {
                throw "UNAVAILABLE（无法判定）：$label 退出码 $exitCode，但未取得匹配本进程的已知 GDI+ 退出崩溃事件。"
            }
            [IO.File]::WriteAllText((Join-Path $results "$version-exit-crash.xml"),$crash.Xml,$utf8bom)
            $exitInfo.exit_status = 'KNOWN_GDIPLUS_EXIT_CRASH'
            $exitInfo.crash_event_record_id = $crash.RecordId
            Write-Warning "$label：已确认已知 GDI+ 退出崩溃（退出码 $exitCode，事件记录 $($crash.RecordId)）；仅继续独立性能判定，不视为正常退出。"
        } else {
            $exitInfo.exit_status = 'CLEAN_EXIT'
        }
        $exitInfo | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath $exitPath
        $rows = @()
        foreach ($w in $windows) {
            $within = @($events | Where-Object { [long]$_.tick_ms -ge $w.start -and [long]$_.tick_ms -le $w.end })
            $double = @($within | Where-Object event -eq 'double')
            $submit = @($within | Where-Object event -eq 'submit')
            $result = @($within | Where-Object event -eq 'result')
            $why = ''; $latency = $null; $handler = $null; $dispatch = $null; $launch = $null
            if ($double.Count -ne 1) { $why = '原生双击输入次数不为 1' }
            elseif ($submit.Count -ne 1) { $why = '打开请求次数不为 1' }
            elseif ($submit[0].path -ne $fixture) { $why = '打开目标不正确' }
            elseif ($result.Count -ne 1 -or $result[0].result -ne 'accepted' -or $result[0].path -ne $fixture) { $why = '启动边界未返回受理' }
            else {
                $latency = [long]$submit[0].tick_ms - [long]$double[0].input_tick
                $handler = [long]$submit[0].tick_ms - [long]$double[0].tick_ms
                $dispatch = [long]$double[0].tick_ms - [long]$double[0].input_tick
                $launch = [long]$result[0].call_ms
                if ($latency -lt 0 -or $handler -lt 0 -or $dispatch -lt 0 -or $launch -lt 0) { $why = '事件时间顺序不成立' }
            }
            $rows += [pscustomobject]@{
                version=$version; sample=$w.sample; result= $(if ($why) {'FAIL'} else {'PASS'})
                reason=$why; input_count=$double.Count; request_count=$submit.Count
                latency_ms=$latency; handler_ms=$handler; queue_ms=$dispatch; launch_call_ms=$launch
            }
        }
        $all += $rows
        $ok = @($rows | Where-Object result -eq 'PASS')
        $outside = 0
        foreach ($e in @($events | Where-Object { $_.event -in @('double','submit','result') })) {
            $t = [long]$e.tick_ms
            $owners = @($windows | Where-Object { $t -ge $_.start -and $t -le $_.end })
            if ($owners.Count -ne 1) { $outside++ }
        }
        $p95 = Quantile @($ok | ForEach-Object latency_ms) .95
        $status = if ($ok.Count -eq $Samples -and $p95 -le 150 -and $outside -eq 0) {'PASS'} else {'FAIL'}
        $sum = [ordered]@{
            version=$version; launch_mode=$launchMode; samples=$Samples; valid=$ok.Count
            failures=($Samples-$ok.Count); outside_events=$outside; result=$status
        }
        foreach ($field in @('latency_ms','handler_ms','queue_ms','launch_call_ms')) {
            $values = @($ok | ForEach-Object {$_.$field})
            $sum["${field}_p50"] = Quantile $values .50
            $sum["${field}_p95"] = Quantile $values .95
            $sum["${field}_max"] = Quantile $values 1
        }
        $sum['exit_code'] = $exitInfo.exit_code
        $sum['exit_status'] = $exitInfo.exit_status
        $sum['crash_event_record_id'] = $exitInfo.crash_event_record_id
        $summaries += [pscustomobject]$sum
        $rows | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath (Join-Path $results "$version-samples.csv")
        Write-Host "$label：$status；有效 $($ok.Count)/$Samples，失败 $($Samples-$ok.Count)，窗口外/重复归属事件 $outside，输入至提交 P95=$p95 毫秒。"
    }
    $all | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath (Join-Path $results 'samples.csv')
    $summaries | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath (Join-Path $results 'summary.csv')
    $summaries | Format-Table version,valid,failures,result,latency_ms_p50,latency_ms_p95,latency_ms_max,handler_ms_p95,launch_call_ms_p95 -AutoSize
    Write-Host "结果目录：$results"
    if (!$RealLaunch) { Write-Host '注意：替身模式的启动调用耗时不是 Windows Shell 耗时；真实应用呈现及关联错误须另行验收。' }
    if ($summaries[-1].result -ne 'PASS') { exit 1 }
} catch {
    Write-Host "UNAVAILABLE（无法判定）：$($_.Exception.Message)"
    Write-Host "结果和隔离现场：$results；$root"
    exit 2
} finally {
    try {
        if ($null -ne $proc) {
            # 仅停止本工具持有句柄的隔离主进程，不按 PID 重新查找进程。
            try {
                if (!$proc.HasExited) {
                    $proc.Kill()
                    if (!$proc.WaitForExit(5000)) { Write-Warning '隔离主进程停止超时。' }
                }
            } catch { Write-Warning "隔离主进程清理异常：$($_.Exception.Message)" }
            # 异常路径也尽量保留已采集的两路日志；清理等待有上限。
            $pending = [Threading.Tasks.Task[]]@(@($stdoutTask,$stderrTask) | Where-Object { $null -ne $_ })
            if ($pending.Count -gt 0) {
                try {
                    if (![Threading.Tasks.Task]::WaitAll($pending, 2000)) { Write-Warning '日志清理超时，已写入部分仍保留。' }
                } catch { Write-Warning "日志清理异常：$($_.Exception.Message)" }
            }
            foreach ($name in @('StandardOutput','StandardError')) {
                try { $proc.$name.Dispose() } catch { Write-Warning "进程输出流清理异常：$($_.Exception.Message)" }
            }
            try { $proc.Dispose() } catch { Write-Warning "进程句柄清理异常：$($_.Exception.Message)" }
        }
        foreach ($stream in @($stdoutFile,$stderrFile)) {
            if ($null -ne $stream) {
                try { $stream.Dispose() } catch { Write-Warning "日志文件清理异常：$($_.Exception.Message)" }
            }
        }
    } finally {
        foreach ($key in $oldEnv.Keys) {
            [Environment]::SetEnvironmentVariable($key,$oldEnv[$key],'Process')
        }
    }
}
