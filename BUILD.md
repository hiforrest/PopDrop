# PopDrop 构建与验证

PopDrop 主程序使用 AutoHotkey v2；外部内容投放和文件预览 helper 使用 Windows C++。
当前源码版本为 v2.2.1，配置版本为 31。

## 环境

- Windows 10 或 Windows 11
- 系统自带 `WinSQLite3.dll`（Windows 10/11 标准组件；不可用时自动回退 INI 快照）
- AutoHotkey v2（运行源码与 `--self-test`）
- Ahk2Exe（仅编译 `PopDrop.exe` 时需要）
- Visual Studio 2022 Build Tools，“使用 C++ 的桌面开发”工作负载
  （构建 `PopDropTransfer.exe` 与 `PopDropPreview.exe` 时需要）

## 验证源码

在项目目录运行：

```powershell
AutoHotkey64.exe .\PopDrop.ahk --self-test
python -m unittest discover -s tests -v
```

第一条执行 Windows API、配置文档往返、动作参数转义和现有纯逻辑自检。第二条执行
跨平台静态与纯逻辑回归测试，其中包含终端首尾换行清理、宿主识别契约、单次投送、
中文自然语言规则正反例和普通窗口回归。

固定项手动换行专项验证（Ticket 06）：

```powershell
AutoHotkey64.exe /ErrorStdOut /Validate .\PopDrop.ahk
AutoHotkey64.exe /ErrorStdOut .\PopDrop.ahk --self-test-pinned-layout
AutoHotkey64.exe /ErrorStdOut .\PopDrop.ahk --self-test
```

专项自测覆盖排列边界、配置往返、异步保存竞争、原生布局及窗口宽度变化、连续跨行与行内排序。使用临时配置和原生测试控件，无需人工操作鼠标；全量自测也包含该专项。退出码为 0 表示该次自测成功。真实鼠标交互、绘制和主观响应速度仍以 Windows 人工验收为准，验收记录见 [Ticket 06](.scratch/popdrop-i1/issues/06-pinned-items-manual-line-breaks.md)。

## 缓存生命周期专项验证（Ticket 08）

先退出正在运行的 PopDrop，覆盖本轮正式源码，在完整 repository 中执行：

```powershell
Set-Location -LiteralPath 'D:\_P\26\PopDrop-dev\dev'
$ahk = 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'
if (-not (Test-Path -LiteralPath $ahk)) { $ahk = (Get-Command AutoHotkey64.exe -ErrorAction Stop).Source }
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\native\build.ps1
if ($LASTEXITCODE -ne 0) { throw '原生构建不通过，停止测试' }
foreach ($argsList in @(
    @('/ErrorStdOut', '/Validate', '.\PopDrop.ahk'),
    @('/ErrorStdOut', '.\PopDrop.ahk', '--self-test-cache-maintenance'),
    @('/ErrorStdOut', '.\PopDrop.ahk', '--self-test')
)) {
    & $ahk @argsList | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "不通过：$($argsList -join ' ')" }
    Write-Host "通过：$($argsList -join ' ')"
}
```

专项自测使用全新临时缓存目录，覆盖期限、分类、检查/删除额度、检查点恢复、
前台让出、失败重试、v4 迁移、SQLite 快照与预览 LRU；不使用真实用户缓存目录。
Helper 协议已升为 6，必须先重新编译 x64/x86 Helper，随后用源码模式启动验证。
真实面板响应、原生 Helper 并发和实际历史缓存处理仍需 Windows 人工验收。
自测失败时保留完整错误输出，不将未执行项目判为通过。

## 文件预览专项验证（Ticket 09）

退出旧 PopDrop，在 repository 根目录重新构建 Helper 后执行：

```powershell
Set-Location -LiteralPath 'D:\_P\26\PopDrop-dev\dev'
$ahk = 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'
if (-not (Test-Path -LiteralPath $ahk)) { $ahk = (Get-Command AutoHotkey64.exe -ErrorAction Stop).Source }
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\native\build.ps1
if ($LASTEXITCODE -ne 0) { throw '原生构建不通过，停止测试' }
foreach ($argsList in @(
    @('/ErrorStdOut', '/Validate', '.\PopDrop.ahk'),
    @('/ErrorStdOut', '.\PopDrop.ahk', '--self-test-preview'),
    @('/ErrorStdOut', '.\PopDrop.ahk', '--self-test')
)) {
    & $ahk @argsList | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "不通过：$($argsList -join ' ')" }
    Write-Host "通过：$($argsList -join ' ')"
}
```

专项覆盖窗口内避让、双侧布局、DPI 和屏幕边界、配置往返及真实 GUI 对象保持；
全量自测还覆盖 Transfer Helper 版本兼容。R05 功能验收通过，R06 版本同步后需重新构建
x64/x86 Helpers 并复验。配置版本 31、Transfer IPC 2、Preview IPC 6 保持不变；
文字 Renderer 缓存规格为 6，其他为 4。无需清空缓存。
详见 [Ticket 09](.scratch/popdrop-i1/issues/09-file-preview-in-window.md)。

## 构建外部投放 helper

```powershell
powershell -ExecutionPolicy Bypass -File .\native\build.ps1
```

输出位置及 x86/x64 打包规则见 [native/README.md](native/README.md)。源码模式按
AutoHotkey 位数从 `native\bin\<架构>` 加载两个 Helper；编译版优先从 `PopDrop.exe`
同目录加载 `PopDropTransfer.exe` 与 `PopDropPreview.exe`，并保留源码目录兼容回退。

## 编译主程序

使用 Ahk2Exe 编译 `PopDrop.ahk`。入口文件中的编译指令会设置应用图标、托盘资源、
产品名和文件版本。

### 编译命令

```powershell
& 'C:\Program Files\AutoHotkey\Compiler\Ahk2Exe.exe' /in 'PopDrop.ahk' /out 'PopDrop.exe' /icon 'assets\app.ico'
```

> **注意：** Ahk2Exe 是 GUI 程序，在 Git Bash 中运行可能静默失败（退出码 3 且无有效
> 错误信息）。建议使用 **PowerShell** 执行编译。
> 
> 在 Git Bash 中可通过 `MSYS2_ARG_CONV_EXCL='*'` 禁止路径转换来绕过：
> ```bash
> MSYS2_ARG_CONV_EXCL='*' '/c/Program Files/AutoHotkey/Compiler/Ahk2Exe.exe' \
>   /in 'D:\GProgram\PopDrop\PopDrop.ahk' \
>   /out 'D:\GProgram\PopDrop\PopDrop.exe' \
>   /base 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe'
> ```

### 常见问题

#### 编译报 "Failed to compile" 但脚本自测通过

**根因：** 解释器存根文件（`*.bin`）是 v1 版本，无法解析 `#Requires AutoHotkey v2.0`。

**正确的修复——使用 `/base` 参数：** 不要替换 `.bin` 文件。直接指定 v2 解释器为 Base 文件：

```powershell
& 'C:\Program Files\AutoHotkey\Compiler\Ahk2Exe.exe' `
  /in 'PopDrop.ahk' `
  /out 'PopDrop.exe' `
  /base 'C:\Program Files\AutoHotkey\v2\AutoHotkey64.exe' `
  /compress 0
```

**原理：** Ahk2Exe 根据 Base 文件的扩展名决定脚本嵌入方式：
- `.exe` 后缀 → 脚本写入 `RCDATA #1` 资源，v2 解释器启动时自动加载
- `.bin` 后缀 → 使用旧式 `>AUTOHOTKEY SCRIPT<` 资源名，v2 解释器无法识别

因此不能把 `AutoHotkey64.exe` 改名为 `.bin` 使用——编译出来的 EXE 会退化为普通解释器模式，
运行时找同名的 `.ahk` 文件，报 "Script file not found"。

#### 编译后运行报 "Script file not found"

**现象：** 编译成功，但运行 `PopDrop.exe` 时报找不到 `PopDrop.ahk`。

**根因：** 编译时用了错误的 Base 文件（被替换为 `AutoHotkey64.exe` 的 `.bin` 存根）。
生成的 EXE 实际上是解释器，不是独立程序。

**验证：** 把 `PopDrop.exe` 复制到没有 `PopDrop.ahk` 的空目录运行，如果报 "Script file not found"
说明编译有问题。正确编译的 EXE 是独立运行的。

**修复：** 使用上一条 `/base` 参数重新编译。

### 发布清单

发布前请同时带上：

- `PopDropTransfer.exe`（与主程序同目录，x64 架构）
- `PopDropPreview.exe`（与主程序同目录，x64 架构）
- `config.example.ini`（用户复制为 `config.ini` 使用）
- `assets/`（含 `icon-lnk.ico`；源码模式及编译版的运行时回退需要，编译时也会嵌入资源 556）
- `README.md`、`USAGE.md`、`CHANGELOG.md`、`THIRD_PARTY_NOTICES.md`
- `native/install-pdfium.ps1` 和 `native/pdfium-component.ini`（可选 PDF 预览）
- 第三方许可（`native/third_party/pdfium/LICENSE`）

不要把 x86 helper 与 x64 主程序混用。启动时的 helper 版本握手会明确拒绝不兼容
组件，而不是继续运行旧二进制。
