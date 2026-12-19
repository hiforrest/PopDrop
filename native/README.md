# PopDrop 原生 helper

`PopDropTransfer.exe` 是 PopDrop 外部内容投放的最小后台组件。它只负责：

- 解封送 `IDataObject`；
- 对所有外部异步 HDROP 执行唯一一次 `GetData(CF_HDROP)`，并读取来源路径；
- 若 HDROP 来源已经位于目标目录，等待来源写入完成后认领原文件，不再同目录复制；
- 在 `IDataObjectAsyncCapability::EndOperation()` 后短暂观察所有适配器保存的本批
  图片，收敛来源程序延迟生成的同名缩略图或原图；
- 读取 `FILEDESCRIPTORW/FILECONTENTS`、
  PNG/DIB 和明确 URL；
- 分块写入隐藏的 `.popdrop-part`；
- 原子落盘、安全自动改名、网络来源标记；
- 以原子 INI 状态文件向 AHK 报告进度，并响应取消标记。

它不读取浏览器 Cookie、聊天数据库或应用私有缓存，不注入其他进程，也不执行下载结果。

`PopDropPreview.exe` 是自 0.10.0 引入的文件内容预览组件。它是惰性启动的常驻进程，
通过当前 PopDrop 进程独占命名的共享内存和事件收发请求。主界面不读取文件，
也不调用 Shell/WIC/IFilter。组件严格按以下顺序取内容：

1. `preview-cache-v1` 中身份、时间、尺寸桶和规格版本都匹配的自有缓存；
2. WIC 对大小与安全边界允许的本地普通图片执行首帧缩放解码；
3. 仅在原图超限、解码器不可用或非图片格式时，最后使用
   `SIIGBF_THUMBNAILONLY | SIIGBF_INCACHEONLY` 返回的 Windows 已有真实缩略图。

主 ListView 的缩略图增强也复用同一协议，但使用独立进程与独立命名对象，不会占用悬浮预览
会话。缓存未命中时先发低优先级缓存命令，再回读受限 BGRA 像素；AHK 只负责加入 ImageList，
不在可见界面线程调用 Shell，也不生成 BMP 中间文件。

文本/Markdown/CSV 使用最多 512 KiB 的有界读取和 GDI 静态绘制；长逻辑行先按当前
字体显式切分为视觉行，再逐行单行绘制。Ticket 09 统一请求微软雅黑 UI，字号随位图短边调整，文字 Renderer 缓存规格为 6（其他为 4）。布局变化由 AHK 复用已校验像素帧，不重复请求 Helper。PDF 优先复用系统已有缩略图，首次生成时
优先调用同目录的非 V8/XFA `pdfium.dll` 按需读取并渲染第一页；DLL 不存在或加载
失败时，回退到 Win32 原生只读随机访问流和 Windows 自带 `Windows.Data.Pdf`。
DOCX 在 Helper 内调用 Windows IFilter 提取开头语义文本，
失败时回退系统真实缩略图。IFilter 和 Shell 扩展都只运行在可终止 Helper 中；
不启动 Word，不使用 Office COM，也不执行宏、OLE、ActiveX 或外部关系。

直接解码会拒绝仅在线云占位、超出配置边界的源文件和无法安全缩小的图像。
优先使用 `IWICBitmapSourceTransform`；不支持缩放转换的解码器只有在预计展开内存
不超限时才进入回退路径。预览进程由主程序放入约 512 MiB 的 Job Object；
图片请求 3 秒、文档请求 12 秒达到硬期限后会被真正终止并惰性重启。

悬浮预览只为本次实际悬浮的项目在面板隐藏期生成清晰缓存；ListView 缩略图则可在面板可见时
通过独立 Helper 会话低优先级串行生成同格式缓存，使类型图标逐项替换为真实缩略图。两条路径
均不在 GUI 线程解码或调用 Shell。无 Alpha 使用质量约
82 的 JPEG；有 Alpha 使用真彩压缩 PNG。本版本没有引入调色板量化依赖：
编码超过 2 MiB 时按 1024、768、512 逐级缩小，仍超限便不落盘。缓存文件使用
SHA-256 名称，清理只接受 `preview-cache-v1` 下符合格式且非重解析点的普通文件。
Ticket 08 起预览协议为 6，悬浮与缩略图 Helper 使用同一 `Local\PopDrop.PreviewCache.v1` 互斥对象协调自有缓存访问，主程序负责独立分批清理。Helper 不再在生成请求中全量遍历缓存；命中时显式更新访问及写入时间，失败时回退即时渲染。关闭自有缓存时生成请求可直接返回像素，不写入磁盘缓存。主程序和两个架构的 Preview Helper 必须同步更新，不能混用协议 5 的旧二进制。
WIC 无法解码的格式会在这一后台阶段调用 Windows Shell 缩略图处理器生成真实
缩略图；`THUMBNAILONLY` 仍禁止图标回退。即时悬浮阶段继续使用 `INCACHEONLY`。

## 构建

要求 Windows 10/11、PowerShell 5.1+，以及 Visual Studio 2022 Build Tools 的
“使用 C++ 的桌面开发”工作负载和随附的当前 Windows SDK。先构建 Helper：

```powershell
powershell -ExecutionPolicy Bypass -File .\native\build.ps1
```

为了获得更可靠的 PDF 首屏预览，可在设置页启用“PDF 预览”并确认下载，或显式安装
PDFium 非 V8 构建：

```powershell
powershell -ExecutionPolicy Bypass -File .\native\install-pdfium.ps1
```

下载信息由 `native\pdfium-component.ini` 集中维护，默认写入固定 GitHub TGZ
发行包地址。`PackageType` 支持 `Dll`、`Zip`、`Tgz`；改用自托管 HTTPS 地址时
必须同时填写 SHA-256。ZIP/TGZ 会自动检查并解压。64 位 Windows 默认只下载 x64
包并把 `pdfium.dll` 放到 `native\bin\x64`；如需同时
测试 32 位 AutoHotkey，追加 `-Architecture All`。安装脚本固定发布版本并验证 GitHub
发布元数据中的 SHA-256。Helper 通过运行时动态加载 PDFium，因此安装 DLL 后无需再次
编译，只需重启 PopDrop。未执行安装脚本时仍可使用 Windows 内置 PDF 后备。

脚本同时生成：

- `native\bin\x64\PopDropTransfer.exe`
- `native\bin\x86\PopDropTransfer.exe`
- `native\bin\x64\PopDropPreview.exe`
- `native\bin\x86\PopDropPreview.exe`

旧的 Helper 二进制不能代替本次构建产物；若本地残留历史版本 0.9.0，则既不能作为 v2.2.1 正式 Helper，也不满足握手兼容要求。发布 v2.2.1 前必须在 Windows SDK / MSVC 环境运行本目录的
`build.ps1`，确保 Transfer `HelperVersion=2.2.1`；PDFium 安装可在构建前后进行。v2.2.1 保持传输协议 2、预览协议 6 不变，主程序额外接受经确认协议未变化的 2.2.0、2.1.9、2.1.8、2.1.7、2.1.6、2.1.5、2.1.4、2.1.3、2.1.1、2.0 与 1.1.2 Transfer Helper，不会把 0.9.0 或其他未知版本当作兼容版本。

AHK 源码按自身位数选择 `native\bin\<架构>` 中对应文件；正式编译包优先从
`PopDrop.exe` 同目录加载两个 Helper，并保留源码目录兼容回退。若启用 PDFium，`pdfium.dll`
需与实际运行的 `PopDropPreview.exe` 同目录。Helper 协议版本写在请求或共享内存头中；
不兼容版本会失败而不会猜测字段。握手还会校验 `HelperVersion`。

## 故障隔离

helper 为独立、非提权进程。崩溃不会终止 PopDrop；主程序检测到进程退出后把批次标记
为失败。未完成文件始终使用 `.popdrop-part` 且带 Hidden 属性，启动时/定时清理陈旧
运行目录及可验证的同批孤立 part；目标离线时保留清理记录供以后重试。活动任务只能
由当前 PopDrop 会话的取消文件控制。

`TYMED_ISTORAGE` 目前会明确拒绝；支持 `TYMED_ISTREAM` 和 `TYMED_HGLOBAL`。

## 第三方组件

两个 Helper 的编译仍只链接 Windows SDK、Shell、WIC、Windows Search IFilter、
BCrypt 和 MSVC 运行库。PDFium 是用户显式安装、运行时动态加载的 BSD 风格许可
组件；源码包不捆绑它。没有引入 MuPDF、Poppler、pngquant、libimagequant 或商业
授权组件。
