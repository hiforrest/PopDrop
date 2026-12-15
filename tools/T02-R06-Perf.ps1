# R06: isolated real-mouse measurement; no canonical source/config edits.
param(
    [Parameter(Mandatory=$true)][ValidateSet('Prepare','Run','Manual')][string]$Action,
    [ValidateSet('before','after')][string]$Version = 'after',
    [ValidateSet('20','500')][int]$Count = 20,
    [switch]$Slow
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$testRoot = Join-Path $env:TEMP 'PopDrop-T02-R06'
$results = Join-Path $repo 't02-r06-results'
$ahk = 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'
if (-not (Test-Path -LiteralPath $ahk)) { throw '无法判定：找不到 AutoHotkey v2。' }
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = [Console]::OutputEncoding

function Assert-Closed {
    $mutex = $null
    try {
        $mutex = [System.Threading.Mutex]::OpenExisting('Local\PopDrop.Main')
        throw '请先通过托盘菜单退出所有 PopDrop 主实例。'
    } catch [System.Threading.WaitHandleCannotBeOpenedException] {
        # No main instance.
    } finally {
        if ($null -ne $mutex) { $mutex.Dispose() }
    }
}

Assert-Closed
if ($Action -eq 'Prepare') {
    if (Test-Path -LiteralPath $testRoot) {
        throw "未执行：测试目录已存在，为防止覆盖数据不自动删除：$testRoot"
    }
    if (Test-Path -LiteralPath $results) {
        throw "未执行：日志目录已存在，为防止覆盖数据不自动删除：$results"
    }
    $manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'T02-R06-perf-manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($entry in $manifest.hashes.PSObject.Properties) {
        $path = Join-Path $repo ($entry.Name.Replace('/','\'))
        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            throw "无法判定：缺少源码 $($entry.Name)"
        }
        if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $entry.Value) {
            throw "无法判定：本地源码与已验证 R05 输入不一致：$($entry.Name)"
        }
    }
    New-Item -ItemType Directory -Path $testRoot,$results | Out-Null
    $overlay = Join-Path $testRoot 'overlay'
    Expand-Archive -LiteralPath (Join-Path $PSScriptRoot 'T02-R06-perf-overlays.zip') -DestinationPath $overlay
    $fixture = Join-Path $testRoot 'files'
    New-Item -ItemType Directory -Path $fixture | Out-Null
    for ($i=1; $i -le 500; $i++) {
        $name = 'Item-{0:D3}.txt' -f $i
        [IO.File]::WriteAllText((Join-Path $fixture $name), $name)
    }
    $template = Get-Content -LiteralPath (Join-Path $overlay 'fixture-template.ini') -Raw -Encoding UTF8
    foreach ($v in @('before','after')) {
        foreach ($n in @(20,500)) {
            $dst = Join-Path $testRoot "$v-$n"
            New-Item -ItemType Directory -Path $dst | Out-Null
            Get-ChildItem -LiteralPath $repo -File -Filter '*.ahk' | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $dst }
            foreach ($name in @('modules','assets')) {
                Copy-Item -LiteralPath (Join-Path $repo $name) -Destination $dst -Recurse
            }
            foreach ($name in @('PopDropPreview.exe','PopDropTransfer.exe')) {
                $src = Join-Path $repo $name
                if (Test-Path -LiteralPath $src -PathType Leaf) { Copy-Item -LiteralPath $src -Destination $dst }
            }
            $native = Join-Path $repo 'native\bin'
            if (Test-Path -LiteralPath $native -PathType Container) {
                $nativeDst = Join-Path $dst 'native'
                New-Item -ItemType Directory -Path $nativeDst | Out-Null
                Copy-Item -LiteralPath $native -Destination $nativeDst -Recurse
            }
            # The nested overlay only replaces files inside the disposable copy.
            $srcOverlay = Join-Path $overlay $v
            Get-ChildItem -LiteralPath $srcOverlay -Recurse -File | ForEach-Object {
                $relative = $_.FullName.Substring($srcOverlay.Length + 1)
                $target = Join-Path $dst $relative
                Copy-Item -LiteralPath $_.FullName -Destination $target -Force
            }
            if ($v -eq 'before') {
                foreach ($name in $manifest.removeFromBefore) {
                    $path = Join-Path $dst ($name.Replace('/','\'))
                    if (Test-Path -LiteralPath $path -PathType Leaf) {
                        Remove-Item -LiteralPath $path
                    }
                }
            }
            # Keep the original six-area fixture; remove personal source references.
            $cfg = $template -replace '(?m)^Order=workspace-default,workspace-text-default\r?$', 'Order=workspace-default'
            $cfg = $cfg -replace '(?m)^DoubleHotkeyWorkspaceId=.*$', 'DoubleHotkeyWorkspaceId='
            $cfg = $cfg -replace '(?m)^SourceOrder=source-documents,source-downloads\r?$', 'SourceOrder='
            $cfg = $cfg -replace '(?ms)^\[Workspace:workspace-text-default\]\r?\n.*?(?=^; v0\.8)', ''
            $cfg = $cfg -replace '(?m)^ViewMode=Thumbnail\r?$', 'ViewMode=List'
            $cfg = $cfg -replace '(?m)^WindowMode=temporary\r?$', 'WindowMode=temporary'
            # Disable hover preview for consistent unobscured drag target measurement.
            $cfg = $cfg -replace '(?m)(^\[Preview\]\r?\n;[^\r\n]*\r?\n(?:;[^\r\n]*\r?\n)*)Enabled=1', '${1}Enabled=0'
            $cfg = $cfg -replace '(?m)^Path00[12]=%USERPROFILE%\\(?:Desktop|Downloads)\r?$', ''
            $pins = @('[WorkspacePinned:workspace-default]')
            for ($i=1; $i -le $n; $i++) {
                $pins += ('File{0:D3}={1}' -f $i,(Join-Path $fixture ('Item-{0:D3}.txt' -f $i)))
            }
            $cfg = $cfg -replace '(?m)^\[WorkspacePinned:workspace-default\]\r?$', ($pins -join "`r`n")
            if ($cfg -match '%USERPROFILE%\\(?:Documents|Downloads)' -or $cfg -notmatch '(?m)^ViewMode=List') {
                throw '无法判定：独立测试配置构造检查失败。'
            }
            $cfg = $cfg -replace '\r?\n', "`r`n"
            [IO.File]::WriteAllText((Join-Path $dst 'config.ini'), $cfg, [Text.Encoding]::Unicode)
            # Verify script loading before the user spends time dragging.
            $output = @(& $ahk '/ErrorStdOut=UTF-8' '/Validate' (Join-Path $dst 'PopDrop.ahk') 2>&1 | ForEach-Object {$_.ToString()})
            $code = $LASTEXITCODE
            @("exit=$code") + $output | Set-Content -LiteralPath (Join-Path $results "validate-$v-$n.txt") -Encoding UTF8
            if ($code -ne 0) { throw "不通过：$v-$n 语法验证失败；请回传日志目录。" }
            Write-Host "通过：$v-$n 测试副本及语法验证。"
        }
    }
    # A separate manual-acceptance fixture uses the original R05 code,
    # with no benchmark instrumentation and no need to open Settings.
    $manual = Join-Path $testRoot 'manual'
    Copy-Item -LiteralPath (Join-Path $testRoot 'after-20') -Destination $manual -Recurse
    Copy-Item -LiteralPath (Join-Path $repo 'modules\PointerInput.ahk') -Destination (Join-Path $manual 'modules\PointerInput.ahk') -Force
    $cfgPath = Join-Path $manual 'config.ini'
    $cfg = [IO.File]::ReadAllText($cfgPath)
    $cfg = $cfg -replace '(?m)^Order=workspace-default\r?$', 'Order=workspace-default,workspace-text-default'
    $cfg = $cfg -replace '(?m)^SourceOrder=\r?$', 'SourceOrder=manual-source,normal-source'
    $cfg = $cfg -replace '(?m)^DoubleHotkeyWorkspaceId=\r?$', 'DoubleHotkeyWorkspaceId=workspace-text-default'
    $extra = @('[Workspace:workspace-text-default]','Name=验收文本区','Type=Text','Hotkey=','SourceOrder=text-source','',
               '[WorkspacePinned:workspace-text-default]','')
    foreach ($kind in @('manual','normal','text')) {
        $folder = Join-Path $testRoot "$kind-source"
        New-Item -ItemType Directory -Path $folder | Out-Null
        $label = @{manual='手动排序来源'; normal='普通名称排序来源'; text='文本置顶来源'}[$kind]
        $workspace = if ($kind -eq 'text') {'workspace-text-default'} else {'workspace-default'}
        $sort = if ($kind -eq 'manual') {'Manual'} else {'NameAsc'}
        $extra += @("[Source:$kind-source]","WorkspaceId=$workspace","Name=$label","Path=$folder",
                    'Mode=Files','MaxFilesPerFolder=13','DisplayScope=FilesOnly',
                    'IncludeSubfolders=0',"SortMode=$sort",'FilterMode=All',
                    'NoiseFilterMode=Inherit','OpenFileMode=Inherit','')
        for ($i=1; $i -le 8; $i++) {
            $name = '{0}-{1:D2}.txt' -f $kind,$i
            [IO.File]::WriteAllText((Join-Path $folder $name), "PopDrop test $name")
        }
        if ($kind -eq 'manual') {
            $extra += '[SourceManualOrder:manual-source]'
            for ($i=1; $i -le 8; $i++) { $extra += ('Path{0:D3}=manual-{1:D2}.txt' -f $i,$i) }
            $extra += ''
        }
        if ($kind -eq 'text') {
            $extra += '[TextSourcePinned:text-source]'
            for ($i=1; $i -le 4; $i++) {
                $extra += ('File{0:D3}={1}' -f $i,(Join-Path $folder ('text-{0:D2}.txt' -f $i)))
            }
            $extra += ''
        }
    }
    $cfg = $cfg.Replace('[Sources]', (($extra -join "`r`n") + "`r`n[Sources]"))
    $cfg = $cfg -replace '\r?\n', "`r`n"
    [IO.File]::WriteAllText($cfgPath, $cfg, [Text.Encoding]::Unicode)
    Write-Host "人工验收副本：$manual"
    Write-Host "准备通过。测试目录：$testRoot"
    Write-Host "结果目录：$results"
    return
}

if ($Action -eq 'Manual') {
    $manual = Join-Path $testRoot 'manual'
    $worker = Join-Path $manual 'modules\InternalReorderSave.ahk'
    $original = Join-Path $repo 'modules\InternalReorderSave.ahk'
    if (-not (Test-Path -LiteralPath $worker)) { throw '未执行：请先成功执行 Prepare。' }
    $mode = if ($Slow) {'slow'} else {'normal'}
    $oldSlow = $env:POPDROP_T02_R06_SLOW
    try {
        if ($Slow) {
            Copy-Item -LiteralPath (Join-Path $testRoot 'overlay\slow\modules\InternalReorderSave.ahk') -Destination $worker -Force
            $env:POPDROP_T02_R06_SLOW = '1'
        } else {
            Copy-Item -LiteralPath $original -Destination $worker -Force
            Remove-Item Env:\POPDROP_T02_R06_SLOW -ErrorAction SilentlyContinue
        }
        $log = Join-Path $results ("manual-$mode-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
        $validation = @(& $ahk '/ErrorStdOut=UTF-8' '/Validate' (Join-Path $manual 'PopDrop.ahk') 2>&1 | ForEach-Object {$_.ToString()})
        $code = $LASTEXITCODE
        @("validate_exit=$code") + $validation | Set-Content -LiteralPath $log -Encoding UTF8
        if ($code -ne 0) { throw "不通过：人工验收副本语法验证失败；$log" }
        Write-Host "人工验收模式：$mode。F2 打开面板，完成后从托盘退出。"
        Push-Location -LiteralPath $manual
        try {
            $output = @(& $ahk '/ErrorStdOut=UTF-8' '.\PopDrop.ahk' 2>&1 | ForEach-Object {$_.ToString()})
            $code = $LASTEXITCODE
        } finally { Pop-Location }
        @("exit=$code") + $output | Add-Content -LiteralPath $log -Encoding UTF8
        Write-Host "人工验收进程退出码=$code；日志：$log"
    } finally {
        Copy-Item -LiteralPath $original -Destination $worker -Force
        if ($null -eq $oldSlow) { Remove-Item Env:\POPDROP_T02_R06_SLOW -ErrorAction SilentlyContinue }
        else { $env:POPDROP_T02_R06_SLOW = $oldSlow }
    }
    return
}

$dst = Join-Path $testRoot "$Version-$Count"
$traceDest = Join-Path $results "trace-$Version-$Count.tsv"
if (-not (Test-Path -LiteralPath (Join-Path $dst 'PopDrop.ahk'))) { throw '未执行：请先成功执行 Prepare。' }
if (Test-Path -LiteralPath $traceDest) { throw '未执行：本组日志已经存在，不覆盖。' }
$oldTrace = @{}
Get-ChildItem -LiteralPath $env:TEMP -Filter 'popdrop-hotkey-*.tsv' -File | ForEach-Object {
    $oldTrace[$_.FullName] = $_.LastWriteTimeUtc.Ticks
}
$oldEnv = $env:POPDROP_HOTKEY_TRACE
$env:POPDROP_HOTKEY_TRACE = '1'
try {
    Write-Host "正在运行：$Version / $Count 项。使用 F2 打开面板，完成本组拖拽后从托盘正常退出。"
    Push-Location -LiteralPath $dst
    try {
        $output = @(& $ahk '/ErrorStdOut=UTF-8' '.\PopDrop.ahk' 2>&1 | ForEach-Object {$_.ToString()})
        $code = $LASTEXITCODE
    } finally { Pop-Location }
    @("exit=$code") + $output | Set-Content -LiteralPath (Join-Path $results "run-$Version-$Count.txt") -Encoding UTF8
} finally {
    if ($null -eq $oldEnv) { Remove-Item Env:\POPDROP_HOTKEY_TRACE -ErrorAction SilentlyContinue }
    else { $env:POPDROP_HOTKEY_TRACE = $oldEnv }
}
$newTraces = @(Get-ChildItem -LiteralPath $env:TEMP -Filter 'popdrop-hotkey-*.tsv' -File | Where-Object {
    -not $oldTrace.ContainsKey($_.FullName) -or $oldTrace[$_.FullName] -ne $_.LastWriteTimeUtc.Ticks
})
if ($newTraces.Count -ne 1) {
    throw "无法判定：新追踪文件数量为 $($newTraces.Count)，预期 1。请回传现有结果。"
}
Copy-Item -LiteralPath $newTraces[0].FullName -Destination $traceDest
$rows = @(Import-Csv -LiteralPath $traceDest -Delimiter "`t" -Encoding UTF8)
$release = @($rows | Where-Object {$_.event -eq 'internal-reorder-release-input'}).Count
$ready = @($rows | Where-Object {$_.event -eq 'internal-reorder-view-ready'}).Count
$summary = @($rows | Where-Object {$_.event -eq 'trace-summary'})
Write-Host "释放事件=$release；视图绘制返回=$ready；进程退出码=$code"
if ($code -eq 0 -and $release -eq 30 -and $ready -eq 30 -and $summary.Count -eq 1 -and $summary[0].detail -eq 'dropped=0') {
    Write-Host '通过：本组采集完整（不代表 PF-01 已通过）。'
} else {
    Write-Host '无法判定：本组采集或拖拽数量异常。保留日志，不自动重跑。'
}
# Pair each actual input with the next corresponding native paint return.
# Do not substitute a timer-derived mark for a mouse-input sample.
function Format-Stats([string]$Name, [object[]]$Values) {
    $sorted = @($Values | Sort-Object)
    if ($sorted.Count -eq 0) { return "${Name}：样本=0；无法判定" }
    $p50 = $sorted[([int][Math]::Ceiling($sorted.Count * 0.50))-1]
    $p95 = $sorted[([int][Math]::Ceiling($sorted.Count * 0.95))-1]
    return ("{0}：样本={1}；P50={2} ms；P95={3} ms；最大={4} ms" -f $Name,$sorted.Count,$p50,$p95,$sorted[-1])
}
$releaseValues = @()
$markValues = @()
$workerValues = @()
$stageValues = @{}
$releaseTick = $null
$markTick = $null
$unpairedRelease = 0
$unpairedMark = 0
$timerMark = 0
$invalid = 0
foreach ($row in $rows) {
    $tick = [long]$row.tick_ms
    switch ($row.event) {
        'internal-reorder-release-input' {
            if ($null -ne $releaseTick) { $unpairedRelease++ }
            $releaseTick = $null
            if ($row.detail -match '^input_tick=(\d+)$') { $releaseTick = [long]$Matches[1] }
            else { $invalid++ }
        }
        'internal-reorder-view-ready' {
            if ($null -ne $releaseTick) {
                $elapsed = $tick - $releaseTick
                if ($elapsed -ge 0) { $releaseValues += $elapsed } else { $invalid++ }
                $releaseTick = $null
            }
        }
        'internal-reorder-mark-change' {
            if ($null -ne $markTick) { $unpairedMark++ }
            $markTick = $null
            if ($row.detail -match '^input_tick=(\d+)$') {
                if ([long]$Matches[1] -gt 0) { $markTick = [long]$Matches[1] }
                else { $timerMark++ }
            } else { $invalid++ }
        }
        'internal-reorder-mark-clear' {
            if ($null -ne $markTick) { $unpairedMark++ }
            $markTick = $null
        }
        'internal-reorder-mark-painted' {
            if ($null -ne $markTick) {
                $elapsed = $tick - $markTick
                if ($elapsed -ge 0) { $markValues += $elapsed } else { $invalid++ }
                $markTick = $null
            }
        }
        'internal-reorder-save-confirmed' {
            if ($row.detail -match '^elapsed_ms=(\d+)$') { $workerValues += [long]$Matches[1] }
        }
        'end' {
            if ($row.detail -match '^(internal-reorder-[^;]+);elapsed_ms=(\d+)$') {
                $name = $Matches[1]
                $elapsed = [long]$Matches[2]
                if (-not $stageValues.ContainsKey($name)) { $stageValues[$name] = @() }
                $stageValues[$name] += $elapsed
            }
        }
    }
}
if ($null -ne $releaseTick) { $unpairedRelease++ }
if ($null -ne $markTick) { $unpairedMark++ }
$stats = @("版本=$Version；项目数=$Count；计划释放样本=30",
           "释放事件=$release；绘制返回=$ready；无配对释放=$unpairedRelease；无配对标记=$unpairedMark；计时无效=$invalid；Timer 标记=$timerMark",
           "保存失败事件=$(@($rows | Where-Object {$_.event -eq 'internal-reorder-save-failed'}).Count)",
           (Format-Stats '真实松手消息到原生绘制返回（代理指标）' $releaseValues))
if ($Version -eq 'before') { $stats += '插入线：不适用，修改前无该功能。' }
else {
    $stats += Format-Stats '真实鼠标消息到插入线 FillRect 返回（代理指标）' $markValues
    $stats += Format-Stats '保存子进程启动到提交确认' $workerValues
}
foreach ($name in ($stageValues.Keys | Sort-Object)) { $stats += Format-Stats $name $stageValues[$name] }
$stats += '注意：不是物理屏幕呈现时间；无配对及无效样本不作为通过。'
$stats | Set-Content -LiteralPath (Join-Path $results "stats-$Version-$Count.txt") -Encoding UTF8
$stats | ForEach-Object { Write-Host $_ }
Write-Host "日志：$traceDest"
