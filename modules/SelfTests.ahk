; Windows runtime self-tests invoked by PopDrop.ahk --self-test.
; --self-test-main-hotkey runs the config/persistence, workspace and main-hotkey suites;
; it is not a pass for the full regression suite.

RunSelfTests(mainHotkeyOnly := false, fileOpenOnly := false) {
    global NO_EXTENSION_TOKEN
    global MODE_FILES, MODE_LAUNCHER, SCOPE_FILES_ONLY, SORT_NAME_ASC
    global OPEN_MODE_DOUBLE, OPEN_MODE_SINGLE, SOURCE_OPEN_MODE_INHERIT
    global CONTEXT_MENU_POPDROP, CONTEXT_MENU_SYSTEM
    global DROP_ADAPTER_HDROP, DROP_ADAPTER_VIRTUAL, DROP_ADAPTER_PNG
    global DROP_ADAPTER_URL, DROP_ADAPTER_TEXT, DROP_ADAPTER_UNSUPPORTED
    global WORKSPACE_TYPE_FILES, WORKSPACE_TYPE_TEXT
    global APP_VERSION
    testLabel := fileOpenOnly ? "self-test-file-open"
        : mainHotkeyOnly ? "self-test-main-hotkey" : "self-test"
    try {
        if fileOpenOnly {
            RunFileOpenSelfTests()
            FileAppend("文件打开行为自测：PASS（通过）`n", "*", "UTF-8")
            return
        }
        if mainHotkeyOnly {
            RunConfigDocumentSelfTests()
            RunWorkspacePersistenceSelfTests()
            RunWorkspaceSelfTests()
            RunMainHotkeySelfTests()
            FileAppend("PopDrop v" APP_VERSION " " testLabel ": PASS`n", "*", "UTF-8")
            return
        }
        RunConfigDocumentSelfTests()
        RunWorkspacePersistenceSelfTests()
        RunPreviewSelfTests()
        AssertSelfTest(IsCompatibleTransferHelperVersion(APP_VERSION)
            && IsCompatibleTransferHelperVersion("2.2.0")
            && IsCompatibleTransferHelperVersion("2.1.9")
            && !IsCompatibleTransferHelperVersion("0.9.0")
            && !IsCompatibleTransferHelperVersion("unknown"),
            "Transfer Helper 当前版本与旧协议兼容版本通过，未知版本拒绝")
        RunFileManagerSelfTests()
        RunFolderDropSelfTests()
        RunCrossGroupDropSelfTests()
        RunFolderSourceConfigSelfTests()
        RunSourceManagementSelfTests()
        RunSourceRemovalConfigSelfTests()
        RunNoiseFilterSelfTests()
        RunManualSortSelfTests()
        RunInternalReorderSelfTests()
        RunPinnedLayoutSelfTests()
        RunWorkspaceSelfTests()
        RunMainHotkeySelfTests()
        RunCacheMaintenanceSelfTests()
        RunOpenAppActionSelfTests()
        RunFileOpenSelfTests()
        RunForegroundFileSelfTests()
        AssertSelfTest(ShouldCaptureTextBlockPaste(
            true, true, "Cards", true),
            "文本卡片区 Ctrl+V 创建固定文本块")
        AssertSelfTest(ShouldCaptureTextBlockPaste(
            true, true, "Container", true),
            "文本工作区容器 Ctrl+V 创建固定文本块")
        AssertSelfTest(!ShouldCaptureTextBlockPaste(
            true, true, "Control", true),
            "输入控件 Ctrl+V 保持普通粘贴")
        AssertSelfTest(!ShouldCaptureTextBlockPaste(
            true, false, "Cards", true),
            "文件工作区 Ctrl+V 不创建文本块")
        AssertSelfTest(!ShouldCaptureTextBlockPaste(
            true, true, "Cards", false),
            "无文本剪贴板不创建文本块")
        AssertSelfTest(!ShouldCaptureTextBlockPaste(
            false, true, "Cards", true),
            "非活动面板不接管 Ctrl+V")
        tabIndexes := ResolveWorkspaceTabIndexes(12, 10, 8)
        AssertSelfTest(tabIndexes.Length = 8
            && tabIndexes[1] = 1 && tabIndexes[7] = 7
            && tabIndexes[8] = 10,
            "顶部最多显示八个工作区并保留当前工作区")
        tabIndexes := ResolveWorkspaceTabIndexes(4, 3, 8)
        AssertSelfTest(tabIndexes.Length = 4 && tabIndexes[3] = 3,
            "八个以内的工作区全部显示为 Tab")
        searchTerms := TextBlockSearchTerms(
            " Alpha   beta　GAMMA alpha ")
        AssertSelfTest(searchTerms.Length = 3
            && searchTerms[1] = "alpha"
            && searchTerms[2] = "beta"
            && searchTerms[3] = "gamma",
            "文本块搜索按半角或全角空格拆分并去重")
        AssertSelfTest(TextBlockHaystacksMatchTerms(
            "alpha title", "contains beta", ["alpha", "beta"]),
            "文本块多关键字可分别命中文件信息与正文")
        AssertSelfTest(!TextBlockHaystacksMatchTerms(
            "alpha title", "other body", ["alpha", "beta"]),
            "文本块多关键字使用 AND 语义")
        AssertSelfTest(TextBlockSearchScopeMatches(
            "alpha beta", "alpha source", "body", ["alpha", "beta"], true),
            "仅标题模式在可见标题内保持 AND 语义")
        AssertSelfTest(!TextBlockSearchScopeMatches(
            "alpha", "alpha source beta", "contains beta",
            ["alpha", "beta"], true),
            "仅标题模式排除正文、来源和路径命中")
        AssertSelfTest(TextBlockSearchScopeMatches(
            "alpha", "alpha source beta", "body", ["alpha", "beta"], false),
            "全文模式保持现有跨字段匹配")
        AssertSelfTest(TextBlockTitleFromPath(
            "C:\\Blocks\\Visible title.md") = "Visible title",
            "仅标题口径与卡片显示一致且不包含扩展名")
        ; Supply the scale explicitly: this regression test does not
        ; depend on a constructed panel or its current DPI.
        searchScopeWidth := TextBlockSearchScopeWidth(1920.0, 1.0)
        AssertSelfTest(Type(searchScopeWidth) = "Integer"
            && searchScopeWidth >= 78
            && searchScopeWidth <= 88,
            "文本搜索组合控件兼容 DPI 换算后的浮点 GUI 宽度")
        AssertSelfTest(ShouldHideTextSourceForSearch(
            true, "query", "Ready", 0),
            "文本搜索隐藏零命中的来源分栏")
        AssertSelfTest(!ShouldHideTextSourceForSearch(
            true, "", "Ready", 0),
            "无查询时保留原有空来源提示")
        AssertSelfTest(!ShouldHideTextSourceForSearch(
            true, "query", "Unavailable", 0),
            "搜索时仍保留目录不可用状态")
        AssertSelfTest(!ShouldHideTextSourceForSearch(
            false, "query", "Ready", 0),
            "文件工作区不受文本搜索分栏规则影响")
        AssertSelfTest(ShouldActivateTextBlockSearchResult(
            true, true, false),
            "文本搜索框空闲且结果就绪时 Enter 快速发送")
        AssertSelfTest(!ShouldActivateTextBlockSearchResult(
            true, true, true),
            "IME 组合输入期间 Enter 保留给输入法")
        AssertSelfTest(!ShouldActivateTextBlockSearchResult(
            false, true, false),
            "搜索框未聚焦时不接管 Enter")
        AssertSelfTest(!ShouldActivateTextBlockSearchResult(
            true, false, false),
            "没有搜索结果时不接管 Enter")
        AssertSelfTest(FormatFolderGroupHeader("下载", false) = "⋁ 下载"
            && FormatFolderGroupHeader("下载", true) = "⋀ 下载",
            "来源分栏标题使用展开与收起符号")
        AssertSelfTest(FolderGroupCollapseKey(
            "Workspace-A", "Source-A", "C:\One")
            != FolderGroupCollapseKey(
                "Workspace-B", "Source-A", "C:\One"),
            "来源折叠状态按工作区隔离")
        sourceGroupIds := SourceFolderGroupIds(Map(
            1, {Type: "Pinned", GroupId: 1},
            2, {Type: "Files", SourceId: "source-a", GroupId: 2},
            3, {Type: "Launcher", SourceId: "source-b", GroupId: 3},
            4, {Type: "TextPinned", GroupId: 4},
            5, {Type: "TextSource", SourceId: "source-c", GroupId: 5}))
        AssertSelfTest(sourceGroupIds.Length = 3
            && sourceGroupIds[1] = 2
            && sourceGroupIds[2] = 3
            && sourceGroupIds[3] = 5,
            "全部展开收起只包含来源分栏并排除固定项")
        AssertSelfTest(NormalizeEditedTextBlock(
            "`r`n正文`r`n`r`n") = "`n正文`n`n",
            "编辑文本块保留首尾空行")
        AssertSelfTest(NormalizeTerminalSendText(
            "`r`n`n  正文`r内部`n正文  `r`n")
            = "  正文`r内部`n正文  ",
            "终端正文只清理绝对首尾的混合换行")
        AssertSelfTest(NormalizeTerminalSendText(
            "  `r`n正文`r`n  ") = "  `r`n正文`r`n  ",
            "终端正文不跨越普通空格清理换行")
        AssertSelfTest(!TerminalTextHasMeaningfulContent(" `t　`r`n"),
            "终端空白正文停止发送")
        AssertSelfTest(TerminalTextHasLineBreak("第一行`r第二行"),
            "CR 也属于终端真实换行")
        safeChinese := "请分析以下内容，并给出清晰的修改建议：`r`n`r`n"
            . "## Windows Terminal compatibility`n"
            . "- 请保留 README.md、AutoHotkey v2 和 C++ 术语。`n"
            . "> 说明应使用 **中文自然语言**，不要改变原文。"
        AssertSelfTest(IsHighConfidenceChineseNaturalLanguage(safeChinese),
            "高置信度中文 Markdown 多行正文可以免二次确认")
        AssertSelfTest(!IsHighConfidenceChineseNaturalLanguage(
            "请执行以下命令：`n`ngit status`ngit push origin main"),
            "独立英文命令行使中文正文退出规则白名单")
        codeFence := Chr(96) Chr(96) Chr(96)
        AssertSelfTest(!IsHighConfidenceChineseNaturalLanguage(
            "请检查下面的脚本：`n" codeFence "powershell`nGet-Process`n"
            . codeFence),
            "代码围栏使中文正文退出规则白名单")
        AssertSelfTest(!IsHighConfidenceChineseNaturalLanguage(
            "请检查仓库状态：`ngit status | findstr modified"),
            "管道结构使中文正文退出规则白名单")
        AssertSelfTest(ParseGlobalOpenFileMode("") = OPEN_MODE_DOUBLE,
            "缺失全局打开方式回退为双击")
        AssertSelfTest(ParseGlobalOpenFileMode("broken") = OPEN_MODE_DOUBLE,
            "损坏全局打开方式回退为双击")
        AssertSelfTest(ParseGlobalOpenFileMode("singleclick") = OPEN_MODE_SINGLE,
            "全局单击方式大小写不敏感")
        AssertSelfTest(ParseSourceOpenFileMode("") = SOURCE_OPEN_MODE_INHERIT,
            "缺失来源打开方式继承全局")
        AssertSelfTest(ParseSourceOpenFileMode("unknown")
            = SOURCE_OPEN_MODE_INHERIT,
            "损坏来源打开方式继承全局")
        AssertSelfTest(ParseDefaultContextMenu("") = CONTEXT_MENU_POPDROP,
            "缺失默认右键菜单回退为 PopDrop")
        AssertSelfTest(ParseDefaultContextMenu("unknown") = CONTEXT_MENU_POPDROP,
            "损坏默认右键菜单回退为 PopDrop")
        AssertSelfTest(ParseDefaultContextMenu("system") = CONTEXT_MENU_SYSTEM,
            "默认右键菜单大小写不敏感")
        AssertSelfTest(ResolveContextMenuKind(
            CONTEXT_MENU_POPDROP, false) = CONTEXT_MENU_POPDROP,
            "PopDrop 默认普通操作")
        AssertSelfTest(ResolveContextMenuKind(
            CONTEXT_MENU_POPDROP, true) = CONTEXT_MENU_SYSTEM,
            "PopDrop 默认 Shift 反转")
        AssertSelfTest(ResolveContextMenuKind(
            CONTEXT_MENU_SYSTEM, false) = CONTEXT_MENU_SYSTEM,
            "系统菜单默认普通操作")
        AssertSelfTest(ResolveContextMenuKind(
            CONTEXT_MENU_SYSTEM, true) = CONTEXT_MENU_POPDROP,
            "系统菜单默认 Shift 反转")
        extensions := NormalizeOpenAppExtensions("PDF, .pdf, txt, <none>, none")
        AssertSelfTest(extensions.Length = 3, "扩展名去重")
        AssertSelfTest(extensions[1] = ".pdf", "扩展名小写及点号")
        AssertSelfTest(extensions[3] = NO_EXTENSION_TOKEN, "无扩展名类型")
        AssertSelfTest(GetFileExtensionType("C:\a\README") = NO_EXTENSION_TOKEN,
            "无扩展名识别")
        AssertSelfTest(GetFileExtensionType("C:\a\archive.tar.gz") = ".gz",
            "只取最后扩展名")
        actionExtensions := NormalizeActionExtensions(
            ".GZ, tar.gz, <none>, .tar.gz")
        AssertSelfTest(actionExtensions.Length = 3
            && actionExtensions[1] = ".tar.gz",
            "工具动作扩展名去重并优先最长后缀")
        AssertSelfTest(ActionExtensionMatchesPath(
            "C:\a\ARCHIVE.TAR.GZ", actionExtensions),
            "工具动作最长后缀匹配大小写不敏感")
        variables := {
            Item: "C:\空 格\右击 (1)&.tar.gz",
            Folder: "C:\空 格",
            Parent: "C:\",
            Name: "右击 (1)&.tar.gz",
            Stem: "右击 (1)&.tar",
            Ext: "gz",
            Date: "20260726", Time: "153045",
            DateTime: "20260726_153045",
            Index: 1, Count: 5, Size: "15KB"
        }
        renderedArg := ReplaceOpenAppActionVariables(
            "-o{folder}\{stem}-{index}of{count}-{date}", variables)
        AssertSelfTest(renderedArg =
            "-oC:\空 格\右击 (1)&.tar-1of5-20260726",
            "标量变量在单个参数内替换")
        specialArgs := ["x", variables.Item,
            renderedArg, "C:\第二个\中文 & (2).zip",
            "尾部\" . Chr(34)]
        commandLine := QuoteWindowsArgument("C:\Tools\7z.exe")
            . " " BuildWindowsParameterString(specialArgs)
        roundTrip := ParseWindowsCommandLineForSelfTest(commandLine)
        AssertSelfTest(roundTrip.Length = specialArgs.Length + 1
            && roundTrip[2] = specialArgs[1]
            && roundTrip[3] = specialArgs[2]
            && roundTrip[6] = specialArgs[5],
            "Windows 参数逐项转义可无损还原")
        invalidAction := {
            Name: "错误动作", Executable: "",
            TargetTypes: "Files", ExecutionMode: "Batch",
            Extensions: [], RequireCommonFolder: false,
            WorkingDirectoryMode: "Folder", WorkingDirectory: "",
            Confirm: false, Enabled: true,
            Args: ["--bad={unknown}", "prefix{items}"],
            Valid: true, ValidationError: ""
        }
        validation := ValidateOpenAppAction(invalidAction,
            {Path: "C:\Tools\tool.exe"}, false)
        AssertSelfTest(validation.Errors.Length >= 2,
            "未知变量和嵌入式 {items} 阻止保存")
        AssertSelfTest(IsExecutablePath("C:\Program Files\7-Zip\7z.exe"),
            "EXE 扩展名识别")
        AssertSelfTest(IsExecutablePath("C:\Tools\APP.EXE"),
            "EXE 扩展名大小写不敏感")
        AssertSelfTest(!IsExecutablePath("C:\Tools\script.cmd"),
            "拒绝脚本型程序")
        appIds := ParseOpenAppOrder("7z, everedit,7Z, guoheview")
        AssertSelfTest(appIds.Length = 3 && appIds[1] = "7z"
            && appIds[3] = "guoheview", "软件顺序解析及 ID 去重")
        AssertSelfTest(OpenAppIdBase(
            "C:\Program Files\7-Zip\7zG.exe") = "7zg",
            "从 EXE 文件名生成可读软件 ID")
        AssertSelfTest(OpenAppIdBase(
            "C:\Tools\My App!.exe") = "my-app",
            "可读软件 ID 字符规范化")
        AssertSelfTest(IsGuidOpenAppId(
            "16e792f3-dc35-422a-b61f-4fb325a2616b"),
            "识别旧版 UUID 软件 ID")
        AssertSelfTest(PathsEqual('"C:/Temp/Folder/"', "c:\temp\folder"),
            "Windows 路径规范比较")
        AssertSelfTest(IsSameOrDescendantPath(
            "C:\Temp\Folder\Child", "c:\temp\folder"),
            "后代路径识别")
        AssertSelfTest(IsSameOrDescendantPath(
            "C:\Temp\Folder", "c:\temp\folder"),
            "文件夹到自身目标识别")
        AssertSelfTest(!IsSameOrDescendantPath(
            "C:\Temp\Folder2", "c:\temp\folder"),
            "路径边界识别")
        dropFilesTarget := {
            Type: "Files", SourceId: "source-target", Name: "目标",
            Path: "C:\Target", Available: true, Reason: "", GroupId: 2}
        dropLauncherTarget := {
            Type: "Launcher", SourceId: "source-tools", Name: "工具",
            Path: "C:\Tools", Available: true, Reason: "", GroupId: 3}
        dropPinnedTarget := {
            Type: "Pinned", SourceId: "", Name: "固定项",
            Path: "", Available: true, Reason: "", GroupId: 1}
        addSourceTarget := {
            Type: "AddSource", SourceId: "", Name: "测试工作区",
            Path: "", Available: true, Reason: "", GroupId: 0}
        AssertSelfTest(ClassifyDropSource(
            [{Area: "Source"}], true) = "Source"
            && ClassifyDropSource([{Area: "Pinned"}], true) = "Pinned"
            && ClassifyDropSource([{Area: "Recent"}], true) = "Recent"
            && ClassifyDropSource([
                {Area: "Source"}, {Area: "Pinned"}], true) = "Mixed"
            && ClassifyDropSource([], false) = "External",
            "内部与外部来源上下文分类")
        AssertSelfTest(ResolveDropEffect(
            dropFilesTarget, 0, 3, "Source") = 2,
            "内部普通来源默认移动")
        for safeKind in ["Pinned", "Recent", "External", "Mixed"] {
            AssertSelfTest(ResolveDropEffect(
                dropFilesTarget, 0, 3, safeKind) = 1,
                safeKind " 默认安全复制")
        }
        AssertSelfTest(ResolveDropEffect(
            dropFilesTarget, 0x0008, 3, "Source") = 1,
            "Ctrl 请求复制")
        AssertSelfTest(ResolveDropEffect(
            dropFilesTarget, 0x0004, 3, "External") = 2,
            "Shift 请求移动")
        AssertSelfTest(ResolveDropEffect(
            dropFilesTarget, 0x0004, 1, "External") = 1,
            "不允许移动时安全回退复制")
        AssertSelfTest(ResolveDropEffect(
            dropFilesTarget, 0x0008, 2, "Source") = 0,
            "不允许复制时不能危险回退移动")
        AssertSelfTest(ResolveDropEffect(
            dropLauncherTarget, 0x0004, 3, "Source") = 1,
            "Launcher 始终使用复制效果")
        AssertSelfTest(ResolveDropEffect(
            dropPinnedTarget, 0x0004, 3, "Source") = 1,
            "固定项语义不受 Shift 改变")
        AssertSelfTest(ResolveDropEffect(
            addSourceTarget, 0, 3, "Source") = 1
            && ResolveDropEffect(
                addSourceTarget, 0x0008, 3, "Source") = 1
            && ResolveDropEffect(
                addSourceTarget, 0x0004, 3, "Source") = 1,
            "添加来源始终只返回 COPY")
        AssertSelfTest(ResolveDropEffect(
            addSourceTarget, 0, 2, "Source") = 0,
            "添加来源在 COPY 不可用时返回 NONE")
        AssertSelfTest(HDropShouldUseDirectAsyncTakeover(
            "External", dropFilesTarget, {Supported: true}),
            "外部异步 HDROP 不依赖 URL 直接接管")
        AssertSelfTest(!HDropShouldUseDirectAsyncTakeover(
            "External", dropFilesTarget, {Supported: false}),
            "同步外部 HDROP 保留本地路径链路")
        AssertSelfTest(!HDropShouldUseDirectAsyncTakeover(
            "Source", dropFilesTarget, {Supported: true}),
            "PopDrop 内部 HDROP 不交给外部 helper")
        AssertSelfTest(ShouldContinuePinnedReorder(dropPinnedTarget),
            "固定项原生分组内保持排序手势")
        AssertSelfTest(ShouldContinuePinnedReorder({
            Type: "TextPinned", Available: true, GroupId: 8}),
            "文本块固定项保持手动排序")
        AssertSelfTest(!ShouldContinuePinnedReorder({
            Type: "Pinned", Available: true, GroupId: 0}),
            "固定项工具栏按钮不进入内部排序")
        AssertSelfTest(!ShouldContinuePinnedReorder(dropFilesTarget),
            "固定项进入 Files 分组时切换为 OLE 拖放")
        AssertSelfTest(DropItemMatchesTargetSource({
            Area: "Source", SourceId: "source-target",
            SourcePath: "C:\Target"}, "c:\target", "source-other"),
            "同一来源路径识别为无操作")
        AssertSelfTest(DropItemMatchesTargetSource({
            Area: "Source", SourceId: "source-a",
            SourcePath: "C:\Shared"}, "c:\shared", "source-b"),
            "不同来源名称指向同一真实路径仍为无操作")
        AssertSelfTest(!DropItemMatchesTargetSource({
            Area: "Pinned"}, "C:\Target", "source-target"),
            "固定项拖到 Files 不误判为同来源")
        descriptor := ResolveDropTargetDescriptor({
            Type: "Files", SourceId: "s1", Name: "项目",
            Path: "C:\Project", GroupId: 4}, true, true)
        AssertSelfTest(descriptor.Type = "Files" && descriptor.Available
            && descriptor.SourceId = "s1", "Files 目标纯数据解析")
        descriptor := ResolveDropTargetDescriptor({
            Type: "Launcher", SourceId: "s2", Name: "工具",
            Path: "C:\Tools", GroupId: 5}, true, true)
        AssertSelfTest(descriptor.Type = "Launcher" && descriptor.Available,
            "Launcher 目标纯数据解析")
        descriptor := ResolveDropTargetDescriptor({
            Type: "Pinned", Name: "固定项", GroupId: 1})
        AssertSelfTest(descriptor.Type = "Pinned" && descriptor.Available,
            "Pinned 目标纯数据解析")
        descriptor := ResolveDropTargetDescriptor({
            Type: "Files", SourceId: "s3", Name: "离线",
            Path: "C:\Offline", GroupId: 6}, false, false)
        AssertSelfTest(!descriptor.Available && descriptor.Reason != "",
            "不可用来源解析为 Invalid 效果")
        descriptor := ResolveDropTargetDescriptor({
            Type: "Invalid", Name: "状态栏", GroupId: 0})
        AssertSelfTest(descriptor.Type = "Invalid" && !descriptor.Available,
            "Invalid 目标纯数据解析")
        AssertSelfTest(ResolveDropEffect(descriptor, 0, 3, "External") = 0,
            "Invalid 目标返回 DROPEFFECT_NONE")
        badFormat := Buffer(A_PtrSize = 8 ? 32 : 20, 0)
        FillHDropFormat(badFormat.Ptr)
        NumPut("ushort", 13, badFormat, 0)
        AssertSelfTest(!IsHDropFormat(badFormat.Ptr),
            "不支持的数据格式返回 DROPEFFECT_NONE 的前置判断")
        AssertSelfTest(ClassifyAvailableDropFormats(Map(
            "HDrop", true, "Url", true)).Adapter = DROP_ADAPTER_HDROP,
            "格式分类：本地文件优先于 URL")
        AssertSelfTest(ClassifyAvailableDropFormats(Map(
            "FileDescriptor", true, "FileContents", true,
            "Png", true, "Url", true)).Adapter = DROP_ADAPTER_VIRTUAL,
            "格式分类：虚拟文件优先于图片和 URL")
        AssertSelfTest(ClassifyAvailableDropFormats(Map(
            "Png", true, "Url", true)).Adapter = DROP_ADAPTER_PNG,
            "格式分类：图片优先于 URL")
        AssertSelfTest(ClassifyAvailableDropFormats(Map(
            "Url", true)).Adapter = DROP_ADAPTER_URL,
            "格式分类：明确 URL 最后兜底")
        AssertSelfTest(ClassifyAvailableDropFormats(Map(
            "UnicodeText", true)).Adapter = DROP_ADAPTER_TEXT,
            "纯 Unicode 文本进入文本适配器")
        textTarget := {Type: "TextSource", Available: true,
            Name: "话术", Path: "C:\Text", GroupId: 7}
        mixedDecision := {Adapter: DROP_ADAPTER_HDROP,
            HasUnicodeText: true, HasAnsiText: false}
        AssertSelfTest(SelectDropAdapterForTarget(
            mixedDecision, textTarget) = DROP_ADAPTER_TEXT,
            "文本目标优先使用 Unicode 正文")
        AssertSelfTest(SelectDropAdapterForTarget(
            mixedDecision, dropFilesTarget) = DROP_ADAPTER_HDROP,
            "文件目标保持 HDROP 语义")
        AssertSelfTest(ResolveDropEffect(textTarget, 0, 3, "External") = 1,
            "文本来源允许复制投放")
        draftPath := TextBlockInboxDirectory() "\draft.md"
        AssertSelfTest(ResolveDropEffect(
            textTarget, 0, 3, "Pinned", [draftPath]) = 2,
            "独立固定文本块默认移动到文本来源")
        AssertSelfTest(ResolveDropEffect(
            textTarget, 0x0008, 3, "Pinned", [draftPath]) = 1,
            "Ctrl 可显式复制独立文本块")
        AssertSelfTest(ResolveDropEffect(
            textTarget, 0, 3, "Pinned", ["C:\Text\reference.md"]) = 1,
            "普通固定文本块仍保持复制语义")
        AssertSelfTest(ResolveDropEffect(
            textTarget, 0x0004, 3, "Pinned",
            ["C:\Text\reference.md"]) = 0,
            "Shift 不能从固定链接移动原文件")
        mixedPinnedTextPaths := [draftPath, "C:\Text\reference.md"]
        AssertSelfTest(ResolveDropEffect(
            textTarget, 0, 3, "Pinned", mixedPinnedTextPaths) = 0,
            "独立文本块与链接混选时默认拒绝投放")
        AssertSelfTest(ResolveDropEffect(
            textTarget, 0x0008, 3, "Pinned", mixedPinnedTextPaths) = 1,
            "Ctrl 可统一复制独立文本块与链接混合选区")
        movedDraftMappings := Map()
        movedDraftMappings[PathKey(draftPath)] := {
            OldPath: draftPath, NewPath: "C:\Text\draft.md"}
        removeMovedContext := {
            RemoveMovedPinsWorkspaceId: "workspace-text-default",
            RemoveMovedPinnedPaths: [draftPath]}
        AssertSelfTest(ShouldRemoveMovedPinnedPath(
            "workspace-text-default", draftPath, movedDraftMappings,
            removeMovedContext),
            "成功分类的独立文本块从当前工作区固定项移除")
        AssertSelfTest(!ShouldRemoveMovedPinnedPath(
            "workspace-other", draftPath, movedDraftMappings,
            removeMovedContext),
            "其他工作区对同一文本块的链接继续保留")
        AssertSelfTest(ParseWorkspaceType("text") = WORKSPACE_TYPE_TEXT
            && ParseWorkspaceType("") = WORKSPACE_TYPE_FILES,
            "工作区类型解析兼容旧配置")
        ansiFormat := Buffer(A_PtrSize = 8 ? 32 : 20, 0)
        FillAnsiTextFormat(ansiFormat.Ptr)
        AssertSelfTest(IsAnsiTextFormat(ansiFormat.Ptr)
            && !IsUnicodeTextFormat(ansiFormat.Ptr),
            "文本拖出同时提供独立的 ANSI 格式")
        AssertSelfTest(MakeTextBlockTitle("# 角色`n`n你是产品专家")
            = "你是产品专家", "文本块标题跳过通用结构标题")
        AssertSelfTest(IsDuplicatePinnedCandidate(
            ["C:\A.txt"], [], "c:\a.txt"),
            "重复固定项按规范路径跳过")
        names := Map("tool.lnk", true, "tool (2).lnk", true)
        AssertSelfTest(MakeUniqueShortcutFileName("tool", names)
            = "tool (3).lnk", "Launcher 快捷方式唯一名称")
        AssertSelfTest(SanitizeShortcutBaseName("CON") = "CON_"
            && SanitizeShortcutBaseName("bad:name. ") = "bad_name",
            "Launcher 快捷方式名称清理")
        AssertSelfTest(ValidateRenameName("报告 2026.txt").Valid,
            "普通重命名名称有效")
        AssertSelfTest(!ValidateRenameName("").Valid
            && !ValidateRenameName("bad:name.txt").Valid
            && !ValidateRenameName("report.").Valid
            && !ValidateRenameName("CON.txt").Valid,
            "重命名拒绝空名称、非法字符、尾随句点和保留设备名")
        renameMappings := Map()
        renameMappings[PathKey("C:\Work\Old")] := {
            OldPath: "C:\Work\Old", NewPath: "C:\Work\New"}
        AssertSelfTest(ResolveMovedPathMapping(
            "C:\Work\Old\child.txt", renameMappings)
            = "C:\Work\New\child.txt",
            "重命名或移动文件夹时同步固定的后代路径")
        crossVolumeSnapshot := {Folders: [
            {Files: [
                {Path: "W:\Dump\2026\moved.webp"},
                {Path: "W:\Dump\2026\keep.webp"}]},
            {Files: [
                {Path: "D:\Download\moved.webp"}]}
        ]}
        removedCrossVolumeItems := RemoveMovedPathsFromScanResult(
            crossVolumeSnapshot, ["W:\Dump\2026\moved.webp"])
        AssertSelfTest(removedCrossVolumeItems = 1
            && crossVolumeSnapshot.Folders[1].Files.Length = 1
            && PathsEqual(
                crossVolumeSnapshot.Folders[1].Files[1].Path,
                "W:\Dump\2026\keep.webp")
            && crossVolumeSnapshot.Folders[2].Files.Length = 1,
            "跨磁盘移动后立即移除源卡片并保留目标卡片")
        movedFolderSnapshot := {Folders: [{Files: [
            {Path: "W:\Root\MovedFolder"},
            {Path: "W:\Root\MovedFolder\child.txt"},
            {Path: "W:\Root\keep.txt"}
        ]}]}
        removedMovedFolderItems := RemoveMovedPathsFromScanResult(
            movedFolderSnapshot, ["W:\Root\MovedFolder"])
        AssertSelfTest(removedMovedFolderItems = 2
            && movedFolderSnapshot.Folders[1].Files.Length = 1
            && PathsEqual(
                movedFolderSnapshot.Folders[1].Files[1].Path,
                "W:\Root\keep.txt"),
            "跨磁盘移动文件夹后同时移除缓存中的后代卡片")
        session := CreateDropSessionState()
        session.Paused := true
        MarkDropSessionFinished(session, "success")
        AssertSelfTest(session.Completed && !session.Paused
            && session.Outcome = "success", "拖拽成功状态清理")
        for outcome in ["failure", "cancel", "leave"] {
            state := CreateDropSessionState()
            state.Paused := true
            MarkDropSessionFinished(state, outcome)
            AssertSelfTest(state.Completed && !state.Paused,
                "拖拽" outcome "状态清理")
        }
        AssertSelfTest(ShouldSkipScannedFolder(
            "C:\Work\.git", ".git", [".git"], [], []),
            "全局排除名称进入扫描判断")
        AssertSelfTest(!ShouldSkipScannedFolder(
            "C:\Work\.git", ".git", [".git"], [],
            ["C:\Work\.git"]),
            "来源允许路径覆盖全局排除")
        AssertSelfTest(ShouldSkipScannedFolder(
            "C:\Work\build\bin", "bin", [],
            ["C:\Work\build"], []),
            "来源排除路径覆盖其后代")
        launcherSource := {
            Mode: MODE_FILES, IncludeSubfolders: true,
            DisplayScope: "RecursiveFiles", SortMode: "ModifiedDesc",
            Filter: {Mode: "All", Extensions: []},
            StripOrderPrefix: 0, HideExtensions: 0
        }
        ApplyLauncherSourceDefaults(launcherSource)
        AssertSelfTest(!launcherSource.IncludeSubfolders
            && launcherSource.DisplayScope = SCOPE_FILES_ONLY
            && launcherSource.SortMode = SORT_NAME_ASC
            && launcherSource.Filter.Mode = "Include"
            && JoinArray(launcherSource.Filter.Extensions, ",") = ".lnk,.url,.exe"
            && launcherSource.StripOrderPrefix
            && launcherSource.HideExtensions,
            "Launcher 文件夹类型应用完整默认特性")
        FileAppend("PopDrop v" APP_VERSION " " testLabel ": PASS`n", "*", "UTF-8")
    } catch as err {
        FileAppend("PopDrop v" APP_VERSION " " testLabel
            ": FAIL - " err.Message "`n", "*", "UTF-8")
        FileAppend("错误位置：" err.File ":" err.Line "`n"
            . "发生位置：" err.What "`n"
            . "附加信息：" err.Extra "`n"
            . "调用栈：`n" err.Stack "`n", "*", "UTF-8")
        ExitApp(1)
    }
}


RunWorkspacePersistenceSelfTests() {
    global ConfigPath, LoadedConfigStamp, CONFIG_VERSION
    previousPath := ConfigPath
    previousStamp := LoadedConfigStamp
    testPath := A_Temp "\PopDrop-workspace-persist-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint")
        . "-" A_TickCount ".ini"
    ; Already ordered, including same-rank sources and an unmanaged section.
    ; Use a large enough document to exercise the repeated-layout hot path.
    original := "; <PopDrop:area 1>`r`n[General]`r`n"
        . "ConfigVersion=" CONFIG_VERSION "`r`n"
        . "LastFileWorkspaceId=files-a`r`nThumbnailSize=96`r`n; 人工注释`r`nUnknown=a=b`r`n"
        . "; <PopDrop:area 2>`r`n; <PopDrop:area 3>`r`n"
        . "[Workspaces]`r`nOrder=files-a,files-b,text-a`r`nActive=files-a`r`n"
        . "[Workspace:files-a]`r`nName=文件`r`nType=Files`r`n"
        . "[Workspace:files-b]`r`nName=文件B`r`nType=Files`r`n"
        . "[Workspace:text-a]`r`nName=文本`r`nType=Text`r`n"
        . "[Sources]`r`nOrder=`r`n"
    Loop 160
        original .= "[Source:s-" Format("{:03}", A_Index) "]`r`n"
            . "WorkspaceId=files-a`r`nName=来源" A_Index "`r`n"
            . "Path=C:\test\folder-" A_Index "`r`n"
            . "; 保留注释`r`nExtra=a=b`r`n"
    original .= "[Unmanaged:keep]`r`nValue=未知节`r`n"
        . "; <PopDrop:area 4>`r`n[OpenApps]`r`nOrder=`r`n"
        . "; <PopDrop:area 5>`r`n[TransferFavorites]`r`n"
        . "; <PopDrop:area 6>`r`n[ExcludedFolderNames]`r`n"

    try {
        FileAppend(original, testPath, "UTF-16")
        ConfigPath := testPath
        doc := OpenPopDropConfig(testPath)
        AssertSelfTest(!doc.Dirty, "大规模有序配置不应被移动或改写")

        started := MainHotkeyClock()
        AtomicConfigEdit(WriteActiveWorkspaceState.Bind("text-a", "files-a"))
        elapsed := MainHotkeyClock() - started
        expected := StrReplace(original, "Active=files-a", "Active=text-a")
        AssertSelfTest(FileRead(testPath, "UTF-16") == expected,
            "状态保存只修改 Active，完整保留其他配置和布局")
        raw := FileRead(testPath, "RAW")
        AssertSelfTest(NumGet(raw, 0, "UShort") = 0xFEFF
            && NumGet(raw, 2, "UShort") != 0xFEFF,
            "状态保存保留单个 UTF-16LE BOM")
        AtomicConfigEdit(WriteActiveWorkspaceState.Bind("text-a", "files-a"))
        AssertSelfTest(BuffersEqual(raw, FileRead(testPath, "RAW")),
            "重复保存相同状态保持完全相同的配置字节")
        AtomicConfigEdit(WriteActiveWorkspaceState.Bind("files-b", "files-b"))
        expected := StrReplace(expected, "Active=text-a", "Active=files-b")
        expected := StrReplace(expected, "LastFileWorkspaceId=files-a",
            "LastFileWorkspaceId=files-b")
        AssertSelfTest(FileRead(testPath, "UTF-16") == expected,
            "最近 Files 与当前工作区一起提交，其他数据不变")

        RunSettingsTransactionSelfTests(testPath, expected)

        ; A concurrent external edit must not be overwritten by a stale
        ; private transaction copy. This deliberately changes the fixture,
        ; not the user's configuration.
        externalSuffix := "; 外部编辑必须保留`r`n"
        rejected := false
        try AtomicConfigEdit(InjectWorkspacePersistenceConflict.Bind(
            testPath, externalSuffix))
        catch as err
            rejected := InStr(err.Message, "其他程序修改") > 0
        AssertSelfTest(rejected
            && FileRead(testPath, "UTF-16") == expected externalSuffix,
            "状态保存拒绝外部写入冲突，保留外部修改")

        ; Both managed duplicate sections and duplicate keys remain invalid.
        malformed := [
            StrReplace(original, "[Sources]", "[Workspaces]`r`n[Sources]"),
            StrReplace(original, "Unknown=a=b", "Unknown=a=b`r`nUnknown=dup")]
        for text in malformed {
            FileDelete(testPath)
            FileAppend(text, testPath, "UTF-16")
            before := FileRead(testPath, "RAW")
            rejected := false
            try AtomicConfigEdit(WriteActiveWorkspaceState.Bind("text-a", "files-a"))
            catch as err
                rejected := InStr(err.Message, "重复配置") > 0
            AssertSelfTest(rejected && BuffersEqual(before,
                FileRead(testPath, "RAW")),
                "拒绝重复配置节或键且不修改原文件")
        }
        ; Exact buffer comparisons include NUL, high bytes, length and
        ; differences at the tail (not merely text equality).
        a := Buffer(4, 0), b := Buffer(4, 0)
        NumPut("UInt", 0xFF800100, a)
        NumPut("UInt", 0xFF800100, b)
        AssertSelfTest(BuffersEqual(a, b)
            && BuffersEqual(Buffer(0), Buffer(0))
            && !BuffersEqual(a, Buffer(3)), "配置字节比较：相等、空、长度不同")
        NumPut("UChar", 0xFE, b, 3)
        AssertSelfTest(!BuffersEqual(a, b), "配置字节比较：末尾高位字节不同")
        FileAppend("工作区保存自测：160 个来源节，首次事务 "
            . elapsed " ms（诊断值，不作为机器性能验收结论）`n", "*", "UTF-8")
    } finally {
        ConfigPath := previousPath
        LoadedConfigStamp := previousStamp
        try FileDelete(testPath)
        try FileDelete(testPath ".bak")
    }
}

RunSettingsTransactionSelfTests(testPath, expected) {
    ; Exercise actual atomic file commits with a temporary repository fixture.
    ; No GUI, user settings or real startup shortcut is touched.
    before := FileRead(testPath, "RAW")
    oldIds := ["files-a", "files-b", "text-a"]
    newIds := ["files-b", "files-a", "text-a"]
    workspaces := [{Id: "files-a", Pins: ["a"]},
        {Id: "files-b", Pins: ["b"]}, {Id: "text-a", Pins: ["text"]}]
    reordered := SettingsReorderedWorkspaces(workspaces, newIds)
    AssertSelfTest(reordered[1].Id = "files-b"
        && ObjPtr(reordered[1]) = ObjPtr(workspaces[2])
        && reordered[3].Pins[1] = "text",
        "调整工作区顺序保留稳定 ID 及原内容对象")
    SettingsCommitTransaction(WriteSettingsWorkspaceOrder.Bind(oldIds, newIds),
        () => true, () => true)
    changed := StrReplace(expected, "Order=files-a,files-b,text-a",
        "Order=files-b,files-a,text-a")
    AssertSelfTest(FileRead(testPath, "UTF-16") == changed,
        "工作区顺序即时保存仅修改 Order，保留 Active、最近 Files 及未知数据")
    SettingsCommitTransaction(WriteSettingsWorkspaceOrder.Bind(newIds, oldIds),
        () => true, () => true)
    AssertSelfTest(BuffersEqual(before, FileRead(testPath, "RAW")),
        "连续排序恢复原文件字节")
    rejected := false
    try SettingsCommitTransaction(
        WriteSettingsWorkspaceOrder.Bind(oldIds, ["files-a", "files-a", "text-a"]),
        () => true, () => true)
    catch
        rejected := true
    AssertSelfTest(rejected && BuffersEqual(before, FileRead(testPath, "RAW")),
        "拒绝重复工作区 ID，不修改已保存配置")

    baseline := Map("ThumbnailSize",
        {Section: "General", Key: "ThumbnailSize", Value: 96})
    same := Map("ThumbnailSize",
        {Section: "General", Key: "ThumbnailSize", Value: "96"})
    next := Map("ThumbnailSize",
        {Section: "General", Key: "ThumbnailSize", Value: "97"})
    AssertSelfTest(SettingsChangedEntries(baseline, same).Count = 0,
        "相同数值的控件文本不产生配置写入")
    delta := SettingsChangedEntries(baseline, next)
    SettingsCommitTransaction(WriteSettingsGeneralChanges.Bind(delta),
        () => true, () => true)
    AssertSelfTest(FileRead(testPath, "UTF-16")
        == StrReplace(expected, "ThumbnailSize=96", "ThumbnailSize=97"),
        "普通展示设置仅写入被修改的键")
    SettingsCommitTransaction(WriteSettingsGeneralChanges.Bind(baseline),
        () => true, () => true)
    AssertSelfTest(BuffersEqual(before, FileRead(testPath, "RAW")),
        "普通设置恢复原值后保持其他数据")

    state := {Applied: false, Restored: false}
    rejected := false
    try SettingsCommitTransaction(
        SettingsSelfTestWriteFailure.Bind(oldIds, newIds),
        () => state.Applied := true, () => state.Restored := true)
    catch
        rejected := true
    AssertSelfTest(rejected && !state.Applied && !state.Restored
        && BuffersEqual(before, FileRead(testPath, "RAW")),
        "注入写入异常：不应用运行时，不确认成功，原配置完整")
    rejected := false
    try SettingsCommitTransaction(
        WriteSettingsWorkspaceOrder.Bind(oldIds, newIds),
        SettingsSelfTestApplyFailure.Bind(state),
        () => state.Restored := true)
    catch
        rejected := true
    AssertSelfTest(rejected && state.Applied && state.Restored
        && BuffersEqual(before, FileRead(testPath, "RAW")),
        "注入关键应用异常：回滚已提交配置，并调用运行时恢复")
    try FileDelete(testPath ".bak")
}

SettingsSelfTestWriteFailure(oldIds, newIds, tempPath) {
    WriteSettingsWorkspaceOrder(oldIds, newIds, tempPath)
    throw Error("注入配置写入失败")
}

SettingsSelfTestApplyFailure(state) {
    state.Applied := true
    throw Error("注入关键运行时应用失败")
}

InjectWorkspacePersistenceConflict(path, suffix, tempPath) {
    WriteActiveWorkspaceState("text-a", "files-a", tempPath)
    FileAppend(suffix, path, "UTF-16")
}

RunInternalReorderDiagnosticSuite() {
    try {
        RunInternalReorderSelfTests()
        FileAppend("Ticket 02 排序逻辑与事务自测：PASS（通过）`n",
            "*", "UTF-8")
        ; Isolate the synchronous config cost from the GUI and scan/cache
        ; maintenance. These are native Windows filesystem samples, not
        ; pointer-to-paint measurements or PF-01 acceptance results.
        for count in [20, 500] {
            RunInternalReorderConfigTiming(count, 30)
            RunInternalReorderNativeViewTiming(count, 30)
        }
        FileAppend("Ticket 02 独立诊断：PASS（通过）`n"
            . "PF-01 原生拖拽与绘制：NOT EXECUTED（未执行）`n",
            "*", "UTF-8")
    } catch as err {
        FileAppend("Ticket 02 独立诊断：FAIL（不通过）- "
            . err.Message "`n错误位置：" err.File ":" err.Line
            . "`n调用栈：`n" err.Stack "`n", "*", "UTF-8")
        ExitApp(1)
    }
}

InternalReorderDiagnosticClock() {
    static frequency := 0
    if !frequency {
        if !DllCall("kernel32\QueryPerformanceFrequency",
            "int64*", &frequency, "int")
            throw Error("无法取得性能计数器频率")
    }
    ticks := 0
    if !DllCall("kernel32\QueryPerformanceCounter", "int64*", &ticks, "int")
        throw Error("无法取得性能计数器")
    return ticks * 1000.0 / frequency
}

InternalReorderDiagnosticSummary(label, samples) {
    if !samples.Length {
        FileAppend(label "：NOT EXECUTED（未执行）`n", "*", "UTF-8")
        return
    }
    sorted := []
    for sample in samples {
        at := sorted.Length + 1
        while at > 1 && sorted[at - 1] > sample
            at -= 1
        sorted.InsertAt(at, sample)
    }
    FileAppend(Format("{}：样本={}，P50={:.3f} ms，P95={:.3f} ms，最大={:.3f} ms`n",
        label, sorted.Length, sorted[Ceil(sorted.Length * 0.50)],
        sorted[Ceil(sorted.Length * 0.95)], sorted[sorted.Length]),
        "*", "UTF-8")
}

RunInternalReorderConfigTiming(count, repeats) {
    global ConfigPath, LoadedConfigStamp, CONFIG_VERSION
    previousPath := ConfigPath
    previousStamp := LoadedConfigStamp
    testPath := A_Temp "\PopDrop-reorder-timing-"
        . DllCall("kernel32\GetCurrentProcessId", "uint")
        . "-" A_TickCount "-" count ".ini"
    paths := []
    Loop count
        paths.Push("C:\PopDrop-Reorder-Diagnostic\项目-"
            . Format("{:04}", A_Index) ".txt")
    fixture := "; <PopDrop:area 1>`r`n[General]`r`nConfigVersion="
        . CONFIG_VERSION "`r`n; <PopDrop:area 2>`r`n"
        . "; <PopDrop:area 3>`r`n[Workspaces]`r`nOrder=files-a`r`n"
        . "[Workspace:files-a]`r`nName=排序诊断`r`nType=Files`r`n"
        . "[Sources]`r`nOrder=`r`n[WorkspacePinned:files-a]`r`n"
    for index, path in paths
        fixture .= "File" Format("{:03}", index) "=" path "`r`n"
    fixture .= "; <PopDrop:area 4>`r`n; <PopDrop:area 5>`r`n"
        . "; <PopDrop:area 6>`r`n"
    buildSamples := [], saveSamples := [], verifySamples := []
    failures := 0
    try {
        FileAppend(fixture, testPath, "UTF-16")
        ConfigPath := testPath
        LoadedConfigStamp := GetConfigFileStamp()
        FileAppend("固定项配置诊断：项目数=" count
            . "；计划样本=" repeats "；独立临时配置，无真实文件`n",
            "*", "UTF-8")
        Loop repeats {
            sampleIndex := A_Index
            try {
                ; Alternate a known last-to-first move and its inverse.
                ; The independent expected sequence uses an array rotation,
                ; not BuildReorderedPaths.
                expected := paths.Clone()
                if Mod(sampleIndex, 2) {
                    source := paths[paths.Length], target := paths[1]
                    after := false
                    expected.InsertAt(1, expected.Pop())
                } else {
                    source := paths[1], target := paths[paths.Length]
                    after := true
                    expected.Push(expected.RemoveAt(1))
                }
                started := InternalReorderDiagnosticClock()
                candidate := BuildReorderedPaths(paths, source, target, after)
                built := InternalReorderDiagnosticClock()
                AssertSelfTest(IsObject(candidate)
                    && PathArraysEqual(candidate, expected), "计时：候选顺序")
                saveStarted := InternalReorderDiagnosticClock()
                AtomicConfigEdit(WriteWorkspacePinnedOrderConfig.Bind(
                    "files-a", candidate))
                saved := InternalReorderDiagnosticClock()
                ; Reopen the actual durable config, compare all managed keys.
                ; Do not include verification work in the save timing.
                persisted := []
                for entry in OpenPopDropConfig(testPath).GetEntries(
                    "WorkspacePinned:files-a") {
                    if RegExMatch(entry.Key, "i)^File\d+$")
                        persisted.Push(entry.Value)
                }
                AssertSelfTest(persisted.Length = expected.Length,
                    "计时：保存条目数量")
                for index, path in expected
                    AssertSelfTest(persisted[index] == path,
                        "计时：保存条目顺序")
                verified := InternalReorderDiagnosticClock()
                buildSamples.Push(built - started)
                saveSamples.Push(saved - saveStarted)
                verifySamples.Push(verified - saved)
                paths := expected
                FileAppend(Format("项目={} 样本={} PASS（通过） 构建={:.3f} ms 保存={:.3f} ms 回读={:.3f} ms`n",
                    count, sampleIndex, built - started, saved - saveStarted,
                    verified - saved), "*", "UTF-8")
            } catch as err {
                failures += 1
                FileAppend("项目=" count " 样本=" sampleIndex
                    . " FAIL（不通过）：" err.Message "`n", "*", "UTF-8")
                ; A failed save makes the next sample's baseline uncertain.
                ; Stop rather than accidentally measuring an invalid fixture.
                break
            }
        }
        InternalReorderDiagnosticSummary("候选顺序构建", buildSamples)
        InternalReorderDiagnosticSummary("原子配置事务", saveSamples)
        InternalReorderDiagnosticSummary("配置回读验证", verifySamples)
        FileAppend("失败=" failures "；未执行="
            . (repeats - buildSamples.Length - failures) "`n", "*", "UTF-8")
        AssertSelfTest(!failures && buildSamples.Length = repeats,
            "配置诊断：完成全部样本")
    } finally {
        ConfigPath := previousPath
        LoadedConfigStamp := previousStamp
        try FileDelete(testPath)
    }
}

RunInternalReorderNativeViewTiming(count, repeats) {
    global FileView, ItemPaths, ItemLabels, ItemFolderPaths, ItemKinds, ItemOpenContexts
    global PinnedPaths, ActiveWorkspaceId, PanelRenderedWorkspaceId
    global PanelRenderSignature, PanelRenderedScanRevision, CurrentScanRevision
    global PanelRenderedScanComplete, CurrentScanComplete
    global ThumbnailEnhanceQueue, ThumbnailEnhanceGeneration, SelectedFilePaths
    ; This diagnostic runs only in the isolated self-test process. A real
    ; common-controls ListView is used, but no PopDrop main GUI or files.
    guiObj := Gui("+ToolWindow", "PopDrop 排序原生视图自测")
    imageList := 0
    samples := [], failures := 0
    previousCritical := A_IsCritical
    Critical("On")
    try {
        FileView := guiObj.AddListView("w600 h400 Report",
            ["文件", "修改时间"])
        FileView.ModifyCol(1, 320)
        FileView.ModifyCol(2, 180)
        hwnd := FileView.Hwnd
        imageList := IL_Create(2, 2, false)
        AssertSelfTest(imageList != 0, "原生视图：创建图标列表")
        AssertSelfTest(IL_Add(imageList, A_WinDir "\System32\shell32.dll", 1) > 0
            && IL_Add(imageList, A_WinDir "\System32\shell32.dll", 2) > 0,
            "原生视图：建立两种测试图标")
        FileView.SetImageList(imageList, 1)
        ItemPaths := Map(), ItemLabels := Map(), ItemFolderPaths := Map()
        ItemKinds := Map(), ItemOpenContexts := Map()
        ThumbnailEnhanceQueue := [], SelectedFilePaths := []
        ThumbnailEnhanceGeneration += 1
        ActiveWorkspaceId := "reorder-native-test"
        PanelRenderedWorkspaceId := ActiveWorkspaceId
        PinnedPaths := []
        DllCall("user32\SendMessageW", "ptr", hwnd,
            "uint", 0x109D, "ptr", 1, "ptr", 0, "ptr") ; enable groups
        InsertListGroup(1, "固定项")
        InsertListGroup(2, "无关来源", true)
        expectedByPath := Map()
        Loop count {
            path := "C:\PopDrop-Reorder-Diagnostic\项目-"
                . Format("{:04}", A_Index) ".txt"
            label := "项目-" Format("{:04}", A_Index)
            detail := "修改时间-" A_Index
            icon := Mod(A_Index, 2) + 1
            row := FileView.Add("Icon" icon, label, detail)
            SetListItemGroup(row, 1)
            ItemPaths[row] := path
            ItemLabels[row] := label
            ItemKinds[row] := "File"
            ItemOpenContexts[row] := {Area: "Pinned", GroupId: 1,
                WorkspaceId: ActiveWorkspaceId}
            PinnedPaths.Push(path)
            expectedByPath[path] := {Label: label, Detail: detail, Image: icon - 1}
        }
        otherRow := FileView.Add("Icon1", "无关来源项目", "保持不变")
        SetListItemGroup(otherRow, 2)
        ItemPaths[otherRow] := "C:\PopDrop-Reorder-Diagnostic\other.txt"
        ItemLabels[otherRow] := "无关来源项目"
        ItemKinds[otherRow] := "File"
        ItemFolderPaths[otherRow] := "C:\PopDrop-Reorder-Diagnostic"
        ItemOpenContexts[otherRow] := {Area: "Source", GroupId: 2,
            SourceId: "unrelated", FolderPinned: false,
            WorkspaceId: ActiveWorkspaceId}
        selectedPath := PinnedPaths[1]
        FileView.Modify(1, "Select Focus")
        ; Show without activation so native messages and paint can complete.
        ; The temporary window needs no interaction and closes automatically.
        guiObj.Show("NA w620 h420")
        DllCall("user32\UpdateWindow", "ptr", hwnd)
        AssertSelfTest(IsListGroupCollapsed(hwnd, 2),
            "原生视图：无关来源初始折叠")
        PanelRenderedScanRevision := CurrentScanRevision
        PanelRenderedScanComplete := CurrentScanComplete
        PanelRenderSignature := ComputePanelRenderSignature()
        FileAppend("原生 ListView 局部更新诊断：项目数=" count
            . "；计划样本=" repeats "；不含真实鼠标输入或磁盘保存`n",
            "*", "UTF-8")
        Loop repeats {
            sampleIndex := A_Index
            expected := PinnedPaths.Clone()
            if Mod(sampleIndex, 2)
                expected.Push(expected.RemoveAt(1))
            else
                expected.InsertAt(1, expected.Pop())
            try {
                topBefore := DllCall("user32\SendMessageW", "ptr", hwnd,
                    "uint", 0x1027, "ptr", 0, "ptr", 0, "int")
                PinnedPaths := expected
                started := InternalReorderDiagnosticClock()
                AssertSelfTest(ApplyInternalReorderLocalView("pinned", "", expected),
                    "原生视图：局部更新成功（不允许回退重建）")
                applied := InternalReorderDiagnosticClock()
                DllCall("user32\UpdateWindow", "ptr", hwnd)
                painted := InternalReorderDiagnosticClock()
                AssertSelfTest(FileView.Hwnd = hwnd && FileView.GetCount() = count + 1,
                    "原生视图：保留原控件与全部项目")
                topAfter := DllCall("user32\SendMessageW", "ptr", hwnd,
                    "uint", 0x1027, "ptr", 0, "ptr", 0, "int")
                AssertSelfTest(topBefore = topAfter,
                    "原生视图：保持原生列表顶部索引")
                AssertSelfTest(IsListGroupCollapsed(hwnd, 2)
                    && NativeListRowGroupId(hwnd, otherRow - 1) = 2
                    && FileView.GetText(otherRow, 1) = "无关来源项目"
                    && FileView.GetText(otherRow, 2) = "保持不变",
                    "原生视图：无关来源行、分组与折叠状态不变")
                for row, path in expected {
                    data := ReadInternalReorderRow(row)
                    wanted := expectedByPath[path]
                    AssertSelfTest(data.Path = path && data.Text1 = wanted.Label
                        && data.Text2 = wanted.Detail && data.Image = wanted.Image
                        && NativeListRowGroupId(hwnd, row - 1) = 1,
                        "原生视图：显示内容、图标、分组与行映射一致")
                }
                selectedRow := FileView.GetNext(0)
                focusedRow := FileView.GetNext(0, "F")
                AssertSelfTest(selectedRow && focusedRow
                    && ItemPaths[selectedRow] = selectedPath
                    && ItemPaths[focusedRow] = selectedPath
                    && !FileView.GetNext(selectedRow),
                    "原生视图：选择与焦点跟随项目身份")
                samples.Push(painted - started)
                FileAppend(Format("原生视图 项目={} 样本={} PASS（通过） 局部更新={:.3f} ms 绘制返回={:.3f} ms 总计={:.3f} ms`n",
                    count, sampleIndex, applied - started, painted - applied,
                    painted - started), "*", "UTF-8")
            } catch as err {
                failures += 1
                FileAppend("原生视图 项目=" count " 样本=" sampleIndex
                    . " FAIL（不通过）：" err.Message "`n", "*", "UTF-8")
                break
            }
        }
        InternalReorderDiagnosticSummary("原生局部更新与绘制返回", samples)
        FileAppend("失败=" failures "；未执行="
            . (repeats - samples.Length - failures) "`n", "*", "UTF-8")
        AssertSelfTest(!failures && samples.Length = repeats,
            "原生视图：全部样本验证通过")
    } finally {
        if imageList && IsObject(FileView)
            try FileView.SetImageList(0, 1)
        guiObj.Destroy()
        if imageList
            IL_Destroy(imageList)
        FileView := 0
        ItemPaths := Map(), ItemLabels := Map(), ItemFolderPaths := Map()
        ItemKinds := Map(), ItemOpenContexts := Map()
        PinnedPaths := []
        ActiveWorkspaceId := "", PanelRenderedWorkspaceId := ""
        PanelRenderSignature := "", SelectedFilePaths := []
        Critical(previousCritical)
    }
}

RunInternalReorderSelfTests() {
    a := "C:\sort\a.txt", b := "C:\sort\b.txt", c := "C:\sort\c.txt"
    original := [a, b, c]
    moved := BuildReorderedPaths(original, c, a, false)
    AssertSelfTest(IsObject(moved) && PathArraysEqual(moved, [c, a, b]),
        "排序：末项插入首项之前")
    moved := BuildReorderedPaths(original, a, c, true)
    AssertSelfTest(IsObject(moved) && PathArraysEqual(moved, [b, c, a]),
        "排序：首项插入末项之后")
    AssertSelfTest(!IsObject(BuildReorderedPaths(original, b, a, true)),
        "排序：相邻项等价位置不提交")
    AssertSelfTest(!IsObject(BuildReorderedPaths(original, b, b, false)),
        "排序：自身不提交")
    AssertSelfTest(!IsObject(BuildReorderedPaths(original, a,
        "C:\sort\missing.txt", true)), "排序：非法目标不提交")
    AssertSelfTest(PathArraysEqual(original, [a, b, c]),
        "排序：构建候选不修改已确认顺序")
    bounds := {Left: 10, Top: 20, Right: 110, Bottom: 60}
    AssertSelfTest(!ReorderPlaceAfter(bounds, 59, 59, true)
        && ReorderPlaceAfter(bounds, 60, 20, true),
        "排序：横轴中点与纵坐标无关")
    AssertSelfTest(!ReorderPlaceAfter(bounds, 109, 39, false)
        && ReorderPlaceAfter(bounds, 10, 40, false),
        "排序：纵轴中点与横坐标无关")
    plan := BuildInternalReorderRowPlan(
        [{Row: 2, Path: a}, {Row: 3, Path: b}, {Row: 4, Path: c}],
        [c, "C:\sort\hidden.txt", a, b])
    AssertSelfTest(IsObject(plan) && plan.Length = 3
        && plan[1].Row = 2 && plan[1].From = 4
        && plan[2].Row = 3 && plan[2].From = 2
        && plan[3].Row = 4 && plan[3].From = 3,
        "排序：仅重新映射同区可见行，隐藏项目保持持久化位置")
    plan := BuildInternalReorderRowPlan(
        [{Row: 2, Path: a}, {Row: 3, Path: b}, {Row: 4, Path: c}],
        [a, c, b])
    AssertSelfTest(IsObject(plan) && plan.Length = 2
        && plan[1].Row = 3 && plan[2].Row = 4,
        "排序：未变化的行不需要更新")
    AssertSelfTest(!IsObject(BuildInternalReorderRowPlan(
        [{Row: 2, Path: a}, {Row: 3, Path: b}], [a, c])),
        "排序：候选缺少可见项目时禁止局部更新")
    RunInternalReorderPersistenceSelfTests(a, b, c)
    RunInternalReorderWorkerSelfTests(a, b, c)
}

RunInternalReorderWorkerSelfTests(a, b, c) {
    global ConfigPath, LoadedConfigStamp, CONFIG_VERSION
    previousPath := ConfigPath, previousStamp := LoadedConfigStamp
    directory := A_Temp "\PopDrop-reorder-worker-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint") "-" A_TickCount
    testPath := directory "\config.ini"
    state := InternalReorderSaveState()
    previousCritical := A_IsCritical
    Critical("On")
    try {
        DirCreate(directory)
        ; The production editor requires an existing valid config document.
        ; Seed the isolated fixture before invoking the real transaction.
        FileAppend("; <PopDrop:area 1>`r`n[General]`r`nConfigVersion="
            . CONFIG_VERSION "`r`n; <PopDrop:area 2>`r`n"
            . "; <PopDrop:area 3>`r`n[Workspaces]`r`nOrder=files-a`r`n"
            . "[Workspace:files-a]`r`nName=文件`r`nType=Files`r`n"
            . "[Sources]`r`nOrder=`r`n"
            . "; <PopDrop:area 4>`r`n; <PopDrop:area 5>`r`n"
            . "; <PopDrop:area 6>`r`n", testPath, "UTF-16")
        ConfigPath := testPath
        LoadedConfigStamp := GetConfigFileStamp()
        OpenPopDropConfig(testPath).Validate()
        AtomicConfigEdit(WriteWorkspacePinnedOrderConfig.Bind(
            "files-a", [a, b, c]))
        AssertSelfTest(PathArraysEqual(LoadWorkspacePinnedPaths("files-a"),
            [a, b, c]), "排序：异步测试初始配置及顺序回读")
        FileAppend("排序异步测试初始配置：PASS（通过）`n", "*", "UTF-8")
        QueueInternalReorderSave("pinned", "files-a", "", [c, a, b])
        PollInternalReorderSave()
        AssertSelfTest(IsObject(state.Job),
            "排序：真实保存进程已启动；错误=" state.Error)
        ; Queue two later gestures while the first immutable request exists.
        ; The newest order in the same section wins; separate sections must
        ; survive coalescing.
        QueueInternalReorderSave("pinned", "files-a", "", [b, c, a])
        QueueInternalReorderSave("pinned", "files-a", "", [a, c, b])
        QueueInternalReorderSave("text", "text-source", "", [b, a, c])
        QueueInternalReorderSave("manual", "manual-source", "C:\sort", [c, b, a])
        flushed := FlushInternalReorderSaves()
        AssertSelfTest(flushed,
            "排序：等待真实异步事务完成；错误="
            . (state.Error != "" ? state.Error : "无具体错误（可能超时）"))
        AssertSelfTest(!InternalReorderSaveBusy()
            && PathArraysEqual(LoadWorkspacePinnedPaths("files-a"), [a, c, b]),
            "排序：连续异步提交保留最新顺序")
        doc := OpenPopDropConfig(testPath)
        AssertSelfTest(PathArraysEqual(ReadPinnedPathsFromDocument(
            doc, "TextSourcePinned:text-source"), [b, a, c]),
            "排序：跨区域队列保留 Text 来源顺序")
        AssertSelfTest(PathArraysEqual(LoadConfiguredSourcePaths(
            "SourceManualOrder:manual-source", "C:\sort"), [c, b, a]),
            "排序：跨区域队列保留手动来源顺序")
        QueueInternalReorderSave("pinned", "files-a", "", [c, b, a])
        ; An external edit after the enqueue and before worker dispatch is
        ; deterministic here because the self-test owns the Critical thread.
        FileAppend("; 异步排序外部修改测试`r`n", testPath, "UTF-16")
        AssertSelfTest(!FlushInternalReorderSaves()
            && InternalReorderSaveBusy() && state.Error != "",
            "排序：异步冲突保留未确认顺序，不误报成功")
        AssertSelfTest(PathArraysEqual(LoadWorkspacePinnedPaths("files-a"),
            [a, c, b]) && InStr(FileRead(testPath, "UTF-16"),
                "异步排序外部修改测试"),
            "排序：异步冲突保留磁盘顺序及外部编辑")
        ; Normal writers cannot race or silently discard that failed queue.
        rejected := false
        try AtomicConfigEdit(WriteWorkspacePinnedOrderConfig.Bind(
            "files-a", [b, a, c]))
        catch
            rejected := true
        AssertSelfTest(rejected && PathArraysEqual(
            LoadWorkspacePinnedPaths("files-a"), [a, c, b]),
            "排序：失败队列阻止其他配置写入覆盖顺序")
        FileAppend("排序异步事务与竞争自测：PASS（通过）`n", "*", "UTF-8")
    } finally {
        ; Reset only this isolated self-test's state. No production discard
        ; handler or user config is involved.
        if IsObject(state.Job) {
            DllCall("kernel32\WaitForSingleObject", "ptr", state.Job.Handle,
                "uint", 15000, "uint")
            CompleteInternalReorderSave(state)
        }
        if !IsObject(state.Job) {
            state.Pending := Map()
            state.Baseline := 0
            state.Error := ""
            SetTimer(PollInternalReorderSave, 0)
            try DirDelete(directory, true)
        }
        ConfigPath := previousPath
        LoadedConfigStamp := previousStamp
        Critical(previousCritical)
    }
}

RunInternalReorderPersistenceSelfTests(a, b, c) {
    global ConfigPath, LoadedConfigStamp, CONFIG_VERSION
    previousPath := ConfigPath
    previousStamp := LoadedConfigStamp
    testPath := A_Temp "\PopDrop-reorder-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint")
        . "-" A_TickCount ".ini"
    try {
        FileAppend("; <PopDrop:area 1>`r`n[General]`r`nConfigVersion="
            . CONFIG_VERSION "`r`n; <PopDrop:area 2>`r`n"
            . "; <PopDrop:area 3>`r`n[Workspaces]`r`nOrder=files-a`r`n"
            . "[Workspace:files-a]`r`nName=文件`r`nType=Files`r`n"
            . "[Sources]`r`nOrder=`r`n"
            . "[WorkspacePinned:files-a]`r`nFile001=" a "`r`nFile002=" b
            . "`r`nFile003=" c "`r`n"
            . "; <PopDrop:area 4>`r`n; <PopDrop:area 5>`r`n"
            . "; <PopDrop:area 6>`r`n", testPath, "UTF-16")
        ConfigPath := testPath
        LoadedConfigStamp := GetConfigFileStamp()
        AtomicConfigEdit(WriteWorkspacePinnedOrderConfig.Bind(
            "files-a", [c, a, b]))
        AssertSelfTest(PathArraysEqual(LoadWorkspacePinnedPaths("files-a"),
            [c, a, b]), "排序保存：重新读取固定项得到已提交顺序")
        AtomicConfigEdit(WriteWorkspacePinnedOrderConfig.Bind(
            "files-a", [b, c, a]))
        AssertSelfTest(PathArraysEqual(LoadWorkspacePinnedPaths("files-a"),
            [b, c, a]), "排序保存：第二次提交保留最终顺序")
        before := FileRead(testPath, "RAW")
        failed := false
        try AtomicConfigEdit(FailInternalReorderTransaction.Bind(
            "files-a", [a, b, c]))
        catch as err
            failed := InStr(err.Message, "注入排序写入失败") > 0
        AssertSelfTest(failed && BuffersEqual(before,
            FileRead(testPath, "RAW")),
            "排序保存：写入失败不改变最近已确认的配置")
        failed := false
        try AtomicConfigEdit(ConflictInternalReorderTransaction.Bind(
            testPath, "files-a", [a, b, c]))
        catch as err
            failed := InStr(err.Message, "其他程序修改") > 0
        AssertSelfTest(failed
            && PathArraysEqual(LoadWorkspacePinnedPaths("files-a"), [b, c, a])
            && InStr(FileRead(testPath, "UTF-16"), "外部排序冲突测试"),
            "排序保存：外部编辑冲突不覆盖已确认顺序或外部修改")
    } finally {
        ConfigPath := previousPath
        LoadedConfigStamp := previousStamp
        try FileDelete(testPath)
    }
}

FailInternalReorderTransaction(workspaceId, order, tempPath) {
    WriteWorkspacePinnedOrderConfig(workspaceId, order, tempPath)
    throw Error("注入排序写入失败")
}

ConflictInternalReorderTransaction(configPath, workspaceId, order, tempPath) {
    WriteWorkspacePinnedOrderConfig(workspaceId, order, tempPath)
    FileAppend("; 外部排序冲突测试`r`n", configPath, "UTF-16")
}

RunManualSortSelfTests() {
    files := [
        {Path: "C:\manual\10.txt", Name: "10.txt", Modified: "",
            IsDirectory: false, TimeKind: "File"},
        {Path: "C:\manual\2.txt", Name: "2.txt", Modified: "",
            IsDirectory: false, TimeKind: "File"},
        {Path: "C:\manual\A.txt", Name: "A.txt", Modified: "",
            IsDirectory: false, TimeKind: "File"}
    ]
    ApplyManualFileOrder(&files,
        ["C:\manual\A.txt", "C:\manual\10.txt"])
    AssertSelfTest(PathsEqual(files[1].Path, "C:\manual\A.txt"),
        "手动排序保留首项")
    AssertSelfTest(PathsEqual(files[2].Path, "C:\manual\10.txt"),
        "手动排序保留次项")
    AssertSelfTest(PathsEqual(files[3].Path, "C:\manual\2.txt"),
        "未排序新项目稳定追加")
}

RunWorkspaceSelfTests() {
    ids := ParseStableIdOrder(
        "workspace-a, workspace-b,WORKSPACE-A,broken id")
    AssertSelfTest(ids.Length = 2
        && ids[1] = "workspace-a" && ids[2] = "workspace-b",
        "工作区 ID 顺序去重并拒绝不安全值")
    AssertSelfTest(IsSafeWorkspaceName("设计项目")
        && !IsSafeWorkspaceName("")
        && !IsSafeWorkspaceName("错误,名称"),
        "工作区名称安全校验")
    AssertSelfTest(IsSafeStableId("workspace-123")
        && !IsSafeStableId("workspace:123"),
        "稳定工作区 ID 格式")
    workspaces := [
        {Id: "files-a", Type: "Files"},
        {Id: "text-a", Type: "Text"},
        {Id: "files-b", Type: "Files"}]
    AssertSelfTest(ResolveFileWorkspaceId(
        "files-b", workspaces, "text-a") = "files-b",
        "主快捷键优先返回最近文件工作区")
    AssertSelfTest(ResolveFileWorkspaceId(
        "missing", workspaces, "text-a") = "files-a",
        "最近文件工作区失效时回退到首个文件工作区")
    AssertSelfTest(MoveWorkspaceOrderItem(workspaces, 2, -1) = 1
        && workspaces[1].Id = "text-a"
        && workspaces[2].Id = "files-a",
        "工作区上移保持对象及相对顺序")
    AssertSelfTest(MoveWorkspaceOrderItem(workspaces, 1, -1) = 0
        && MoveWorkspaceOrderItem(workspaces, workspaces.Length, 1) = 0,
        "工作区排序拒绝越界移动")
    AssertSelfTest(MoveWorkspaceOrderItem(workspaces, 1, 1) = 2
        && workspaces[1].Id = "files-a"
        && workspaces[2].Id = "text-a",
        "工作区下移恢复原顺序")
}


RunMainHotkeySelfTests() {
    global LastFileWorkspaceId, MainHotkeyInput
    global PanelShowFinishGeneration, PanelVisible
    RunFullscreenHotkeySelfTests()
    ; Time is input evidence, not the completion time of a UI action.
    for interval in [100, 300, 400, 500, 599, 600, 601, 700] {
        input := MainHotkeyInputState()
        input.KeyDown(1000, true)
        first := input.Take()
        AssertSelfTest(IsObject(first) && first.Kind = "Single",
            "第一次按下立即产生单按动作")
        input.KeyUp()
        input.KeyDown(1000 + interval, true)
        next := input.Take()
        expected := interval <= 600 ? "Text" : "Single"
        AssertSelfTest(IsObject(next) && next.Kind = expected,
            "双按时间边界 " interval " ms")
        AssertSelfTest(input.IsCurrent(first) = (interval > 600),
            "双按只取消同一手势未完成的单按")
    }

    ; The first action has been taken but has not finished. Simulate delivery
    ; after a 300/500/800 ms blocking activation with the original edge ticks.
    for blockedMs in [300, 500, 800] {
        for interval in [100, 300, 599, 600, 601, 700] {
            input := MainHotkeyInputState()
            input.KeyDown(2000, true)
            first := input.Take()
            ; Deliberately do not use the simulated dispatch/completion tick
            ; as the event time; the native probe exercises that adapter.
            input.KeyUp()
            input.KeyDown(2000 + interval, true)
            next := input.Take()
            AssertSelfTest(IsObject(next)
                && next.Kind = (interval <= 600 ? "Text" : "Single")
                && input.IsCurrent(first) = (interval > 600),
                "慢激活 " blockedMs " ms；输入间隔 " interval " ms")
        }
    }
    input := MainHotkeyInputState()
    input.KeyDown(1000, true)
    first := input.Take()
    input.KeyDown(1100, true)
    input.KeyDown(1500, true)
    AssertSelfTest(!IsObject(input.Take()) && input.IsCurrent(first),
        "未释放时重复按下不产生第二动作")
    input.KeyUp()
    input.KeyDown(1599, true)
    text := input.Take()
    input.KeyUp()
    input.KeyDown(1600, true)
    third := input.Take()
    AssertSelfTest(IsObject(text) && text.Kind = "Text"
        && IsObject(third) && third.Kind = "Single"
        && input.IsCurrent(text) && !input.IsCurrent(first),
        "已消费双按后的第三次按下开始独立手势")

    input := MainHotkeyInputState()
    input.KeyDown(1000, false)
    first := input.Take()
    input.KeyUp()
    input.KeyDown(1500, false)
    AssertSelfTest(!IsObject(input.Take()) && input.IsCurrent(first),
        "关闭或无效默认文本区时双按只执行一次单按")
    input.KeyUp()
    input.KeyDown(1550, false)
    AssertSelfTest(input.Take().Kind = "Single",
        "无效默认文本区也消费第二边沿")

    input := MainHotkeyInputState()
    input.KeyDown(1000, true)
    first := input.Take()
    input.KeyUp()
    input.KeyDown(1200, true)
    input.Reset(1300)
    AssertSelfTest(!input.IsCurrent(first) && !IsObject(input.Take()),
        "取消清除已经排队的动作")
    input.KeyUp()
    input.KeyDown(1250, true)
    AssertSelfTest(!IsObject(input.Take()), "取消前的迟到输入不执行动作")
    input.KeyUp()
    input.KeyDown(1400, true)
    AssertSelfTest(input.Take().Kind = "Single", "取消后重新开始手势")

    input := MainHotkeyInputState()
    input.KeyDown(1000, true)
    input.KeyUp()
    input.KeyDown(1200, true)
    AssertSelfTest(input.Take().Kind = "Text" && !IsObject(input.Take()),
        "尚未执行的单按被同一手势的文本动作取代")
    input.KeyUp()
    input.KeyDown(1400, true)
    input.Reset(1500)
    input.KeyDown(1600, true)
    AssertSelfTest(!IsObject(input.Take()), "取消不虚构物理释放")
    input.KeyUp()
    input.SuspendDepth := 1
    input.KeyDown(1700, true)
    input.KeyUp()
    input.SuspendDepth := 0
    input.Reset(1800)
    AssertSelfTest(!IsObject(input.Take()), "设置重载期间的输入不遗留")
    input.KeyDown(1900, true)
    AssertSelfTest(input.Take().Kind = "Single", "设置重载后恢复单按")

    input := MainHotkeyInputState()
    input.KeyDown(0xFFFFFF00, true)
    first := input.Take()
    input.KeyUp()
    input.KeyDown(0x100000158, true)
    AssertSelfTest(input.Take().Kind = "Text"
        && !input.IsCurrent(first), "系统消息时间跨 32 位回绕")

    AssertSelfTest(MainHotkeyUnwrapMessageTick(0xFFFFFFF0, 0x100000010)
        = 0xFFFFFFF0 && MainHotkeyUnwrapMessageTick(0x10, 0xFFFFFFF0)
        = 0x100000010, "消息时钟跨回绕的最近 64 位时间")
    AssertSelfTest(MainHotkeyUnwrapMessageTick(1016, 1000) = 1016,
        "消息时钟略超前不能回退约 49.7 天")

    ; A hold has its own explicit threshold; repeats are never needed.
    for duration in [100, 300, 500, 599, 600, 601, 900, 1500] {
        input := MainHotkeyInputState()
        first := input.KeyDown(1000, true)
        AssertSelfTest(input.Take().Kind = "Single",
            "长按前仍立即提供单按反馈")
        AssertSelfTest(!IsObject(input.KeyDown(1050, true)),
            "长按重复按下不产生第二边沿")
        action := input.KeyUp(1000 + duration, true)
        if duration < MainHotkeyHoldThreshold() {
            AssertSelfTest(!IsObject(action) && input.IsCurrent(first),
                "短按释放 " duration " ms 不触发长按")
        } else {
            AssertSelfTest(IsObject(action) && action.Kind = "Text"
                && action.Source = "Hold" && !input.IsCurrent(first)
                && action.Tick = 1000 + MainHotkeyHoldThreshold(),
                "达到长按阈值后释放补偿 " duration " ms")
            AssertSelfTest(input.Take().Kind = "Text"
                && !IsObject(input.Take()), "长按只执行一次文本动作")
        }
    }
    ; The timer can promote a continuous press before release.
    input := MainHotkeyInputState()
    first := input.KeyDown(1000, true)
    input.Take()
    AssertSelfTest(!IsObject(input.HoldDue(first, 1599, true)),
        "长按阈值之前不触发")
    held := input.HoldDue(first, 1600, true)
    AssertSelfTest(IsObject(held) && held.Kind = "Text"
        && held.Source = "Hold" && !input.IsCurrent(first)
        && input.Take().Kind = "Text", "持续按满 600 ms 立即切到文本区")
    AssertSelfTest(!IsObject(input.HoldDue(first, 1700, true))
        && !IsObject(input.KeyDown(1800, true))
        && !IsObject(input.KeyUp(2000, true))
        && !IsObject(input.Take()), "长按触发后继续按住或释放不重复动作")
    input.KeyDown(2010, true)
    AssertSelfTest(input.Take().Kind = "Single",
        "长按消费第一边沿，释放后开始新手势")

    ; Test the entire middle region including explicit release durations.
    ; A stale timer from the first press cannot turn a released key into Hold.
    for interval in [100, 150, 200, 250, 300, 350, 400, 450,
        500, 550, 575, 599, 600, 601, 650, 700] {
        input := MainHotkeyInputState()
        first := input.KeyDown(1000, true)
        input.Take()
        input.KeyUp(1050, true)
        next := input.KeyDown(1000 + interval, true)
        AssertSelfTest(IsObject(next)
            && next.Kind = (interval <= 600 ? "Text" : "Single"),
            "真实释放后的连续双按区间 " interval " ms")
        AssertSelfTest(!IsObject(input.HoldDue(first, 1800, true)),
            "已释放的旧按下计时器不得触发")
        if interval <= 600 {
            AssertSelfTest(!IsObject(input.KeyUp(1800, true)),
                "双按第二下即使持续按住也不产生第三动作")
        }
    }
    input := MainHotkeyInputState()
    first := input.KeyDown(1000, false)
    input.Take()
    AssertSelfTest(!IsObject(input.HoldDue(first, 1600, false))
        && !IsObject(input.KeyUp(1800, false))
        && input.IsCurrent(first) && !IsObject(input.Take()),
        "默认文本区关闭或无效时长按仅保留一次单按")

    input := MainHotkeyInputState()
    first := input.KeyDown(1000, true)
    input.Take()
    input.Reset(1200)
    AssertSelfTest(!IsObject(input.HoldDue(first, 1600, true))
        && !IsObject(input.KeyUp(1800, true))
        && !IsObject(input.Take()), "手动取消后长按不得复活")
    input.KeyDown(2000, true)
    AssertSelfTest(input.Take().Kind = "Single", "取消后真实释放可开始新手势")

    input := MainHotkeyInputState()
    first := input.KeyDown(1000, true)
    input.Take()
    input.KeyUp(1100, true)
    AssertSelfTest(!IsObject(input.KeyDown(1050, true))
        && !input.Held && input.IsCurrent(first),
        "早于最近释放的过期时间不得变成隐藏动作")
    second := input.KeyDown(1300, true)
    AssertSelfTest(second.Kind = "Text" && !IsObject(input.KeyUp(1100, true))
        && input.Held, "过期释放不得提前结束新按下")
    input.KeyUp(1400, true)

    ; Background result ingestion must not get the UI thread while an
    ; accepted action is waiting, or while a second short press may arrive.
    input := MainHotkeyInputState()
    AssertSelfTest(!input.NeedsForegroundPriority(1000), "空闲允许后台轮询")
    first := input.KeyDown(1000, true)
    AssertSelfTest(input.NeedsForegroundPriority(1000)
        && input.NeedsForegroundPriority(1800), "未执行动作优先于后台轮询")
    input.Take()
    input.KeyUp(1050, true)
    AssertSelfTest(input.NeedsForegroundPriority(1599)
        && input.NeedsForegroundPriority(1600)
        && !input.NeedsForegroundPriority(1601),
        "双按窗口含600ms边界，结束后后台轮询恢复")
    second := input.KeyDown(1500, true)
    AssertSelfTest(second.Kind = "Text"
        && input.NeedsForegroundPriority(1500), "Text排队期间保持前台优先")
    input.Take()
    AssertSelfTest(!input.NeedsForegroundPriority(1501),
        "双按消费后不再固定延后轮询")
    input.KeyUp(1550, true)
    input.KeyDown(2000, true)
    input.Reset(2100)
    AssertSelfTest(!input.NeedsForegroundPriority(2100),
        "取消后立即恢复后台轮询")

    ; A stale show completion must not enter settings reload or erase a
    ; more recent gesture. Use the real guard, but never the real config.
    savedInput := MainHotkeyInput
    savedGeneration := PanelShowFinishGeneration
    savedVisible := PanelVisible
    try {
        MainHotkeyInput := MainHotkeyInputState()
        PanelShowFinishGeneration := 100
        PanelVisible := true
        first := MainHotkeyInput.KeyDown(1000, true)
        AssertSelfTest(!LoadSettingsGuarded(99)
            && MainHotkeyInput.IsCurrent(first)
            && MainHotkeyInput.Take().Kind = "Single",
            "旧的显示完成任务不能取消较新的快捷键手势")
        MainHotkeyInput.KeyUp(1050, true)
        AssertSelfTest(MainHotkeyInput.KeyDown(1400, true).Kind = "Text",
            "旧任务失效后，中速第二按仍属于原双按")
    } finally {
        MainHotkeyInput := savedInput
        PanelShowFinishGeneration := savedGeneration
        PanelVisible := savedVisible
    }

    ; External action plans are observable show/hide/target outcomes.
    workspaces := [
        {Id: "files-a", Type: "Files", Valid: true},
        {Id: "files-b", Type: "Files", Valid: true},
        {Id: "text-a", Type: "Text", Valid: true},
        {Id: "text-b", Type: "Text", Valid: true}]
    for visible in [false, true] {
        for mode in ["LastWorkspace", "DefaultWorkspace"] {
            plan := ResolveMainHotkeyAction("Single", visible,
                "files-b", "files-b", mode, "text-a", workspaces)
            AssertSelfTest(visible ? plan.Kind = "Hide"
                : plan.Kind = "Show" && plan.WorkspaceId =
                    (mode = "LastWorkspace" ? "files-b" : "files-a"),
                "文件工作区单按保留原隐藏和唤出模式")
            for active in ["text-a", "text-b"] {
                plan := ResolveMainHotkeyAction("Single", visible,
                    active, "files-b", mode, "text-a", workspaces)
                AssertSelfTest(visible ? plan.Kind = "Hide"
                    : plan.Kind = "Show" && plan.WorkspaceId = "files-b",
                    "可见文本区单按隐藏；隐藏文本区单按回到最近文件区")
            }
            for active in ["files-a", "files-b", "text-a", "text-b"] {
                plan := ResolveMainHotkeyAction("Text", visible,
                    active, "files-b", mode, "TEXT-A", workspaces)
                AssertSelfTest(plan.Kind = "Show"
                    && plan.WorkspaceId = "text-a",
                    "双按始终显示有效默认文本区（稳定 ID）")
            }
        }
    }
    LastFileWorkspaceId := "files-a"
    AssertSelfTest(!RememberSuccessfulFileWorkspace(workspaces[2], false)
        && LastFileWorkspaceId = "files-a",
        "失败激活不能覆盖最近成功的文件区")
    AssertSelfTest(RememberSuccessfulFileWorkspace(workspaces[2], true)
        && LastFileWorkspaceId = "files-b",
        "成功激活文件区更新记忆")
    AssertSelfTest(!RememberSuccessfulFileWorkspace(workspaces[3], true)
        && !RememberSuccessfulFileWorkspace(workspaces[4], true)
        && LastFileWorkspaceId = "files-b",
        "连续进入文本区不改变文件区记忆")
    ; The remembered Files target is not confused with names or order.
    reordered := [workspaces[3], workspaces[2], workspaces[1], workspaces[4]]
    plan := ResolveMainHotkeyAction("Single", false, "text-a",
        "FILES-A", "DefaultWorkspace", "text-b", reordered)
    AssertSelfTest(plan.WorkspaceId = "files-a", "改序后按稳定 ID 返回")
    plan := ResolveMainHotkeyAction("Single", false, "text-a",
        "deleted", "LastWorkspace", "text-b", reordered)
    AssertSelfTest(plan.WorkspaceId = "files-b",
        "最近 ID 删除且默认首项为文本区时选择首个有效文件区")
    workspaces[2].Type := "Text"
    plan := ResolveMainHotkeyAction("Single", false, "text-a",
        "files-b", "LastWorkspace", "text-a", workspaces)
    AssertSelfTest(plan.WorkspaceId = "files-a", "最近文件区改类型后回退")
    workspaces[1].Valid := false
    AssertSelfTest(!RememberSuccessfulFileWorkspace(workspaces[1], true)
        && LastFileWorkspaceId = "files-b",
        "无效文件区不覆盖最近成功记录")
    plan := ResolveMainHotkeyAction("Single", false, "text-a",
        "deleted", "LastWorkspace", "text-a", workspaces)
    AssertSelfTest(plan.Kind = "Notice", "没有有效文件区时只安全提示")
    plan := ResolveMainHotkeyAction("Single", true, "text-a",
        "deleted", "LastWorkspace", "", workspaces)
    AssertSelfTest(plan.Kind = "Hide",
        "即使没有有效文件区或默认文本区，可见面板仍可单按隐藏")
    AssertSelfTest(ResolveMainHotkeyTextId("", workspaces) = ""
        && ResolveMainHotkeyTextId("deleted", workspaces) = ""
        && ResolveMainHotkeyTextId("files-a", workspaces) = "",
        "关闭、删除或改类型的文本目标无效")
    workspaces[3].Valid := false
    AssertSelfTest(ResolveMainHotkeyTextId("text-a", workspaces) = "",
        "无效配置的文本目标不能跳转")
}

; Ticket 07: test the observable gesture actions, screen geometry and
; actual settings commit/apply against a temporary configuration.
RunFullscreenHotkeySelfTests() {
    global ConfigPath, LoadedConfigStamp, SuppressPanelInFullscreen, CONFIG_VERSION
    input := MainHotkeyInputState()
    AssertSelfTest(!input.KeyDown(1000, true, true)
        && !IsObject(input.Take()), "全屏：主快捷键单按不产生动作")
    AssertSelfTest(!input.KeyDown(1700, true, false)
        && !IsObject(input.KeyUp(1800, true)) && !IsObject(input.Take()),
        "全屏开始的长按和重复按键不补发动作，即使已退出全屏")
    input.KeyDown(1900, true, true)
    input.KeyUp(1950, true)
    input.KeyDown(2000, true, true)
    input.KeyUp(2050, true)
    AssertSelfTest(!IsObject(input.Take()), "全屏：双按不唤出文本区")
    input.KeyDown(2100, true)
    AssertSelfTest(input.Take().Kind = "Single", "退出全屏后下一按为正常单按")
    input.KeyUp(2150, true)
    input.KeyDown(2200, true, true)
    input.KeyUp(2250, true)
    input.KeyDown(2300, true)
    AssertSelfTest(input.Take().Kind = "Single", "被屏蔽的按键切断双按手势")

    ; MONITORINFO.rcMonitor is at offset 4; RECT uses signed physical pixels.
    monitor := Buffer(40, 0)
    NumPut("uint", 40, "int", -1920, "int", -120,
        "int", 0, "int", 960, monitor)
    frame := Buffer(16, 0)
    NumPut("int", -1920, "int", -120, "int", 0, "int", 960, frame)
    AssertSelfTest(FullscreenBoundsCoverMonitor(frame, monitor),
        "副屏负坐标：完整覆盖显示器")
    NumPut("int", 920, frame, 12)
    AssertSelfTest(!FullscreenBoundsCoverMonitor(frame, monitor),
        "最大化工作区仍留有任务栏：不是全屏")
    NumPut("int", 0, "int", 0, "int", 1920, "int", 1080, frame)
    AssertSelfTest(!FullscreenBoundsCoverMonitor(frame, monitor),
        "其他显示器的窗口不覆盖当前显示器")

    savedPath := ConfigPath
    savedStamp := LoadedConfigStamp
    savedSetting := SuppressPanelInFullscreen
    testPath := A_Temp "\PopDrop-fullscreen-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint") "-" A_TickCount ".ini"
    try {
        FileAppend("; <PopDrop:area 1>`r`n[General]`r`nConfigVersion="
            . CONFIG_VERSION "`r`nUnknown=keep`r`n"
            . "; <PopDrop:area 2>`r`n; <PopDrop:area 3>`r`n"
            . "; <PopDrop:area 4>`r`n; <PopDrop:area 5>`r`n"
            . "; <PopDrop:area 6>`r`n", testPath, "UTF-16")
        ConfigPath := testPath
        LoadedConfigStamp := GetConfigFileStamp()
        SuppressPanelInFullscreen := ReadSuppressPanelInFullscreen(testPath)
        AssertSelfTest(!SuppressPanelInFullscreen,
            "旧配置缺少全屏设置时默认关闭")
        draft := LoadSettingsIntoDraft()
        baseline := SettingsGeneralEntries(draft)
        draft.General.SuppressPanelInFullscreen := true
        delta := SettingsChangedEntries(baseline, SettingsGeneralEntries(draft))
        AssertSelfTest(delta.Count = 1 && delta.Has("SuppressPanelInFullscreen"),
            "只修改全屏设置产生一个普通标量差异")
        c := {BaselineGeneral: baseline}
        SettingsCommitTransaction(WriteSettingsGeneralChanges.Bind(delta),
            ApplySettingsScalarChanges.Bind(c, delta),
            ApplySettingsScalarChanges.Bind(c, delta))
        AssertSelfTest(SuppressPanelInFullscreen
            && ReadSuppressPanelInFullscreen(testPath)
            && LoadSettingsIntoDraft().General.SuppressPanelInFullscreen,
            "启用后立即应用且可从磁盘重新读取")
        AssertSelfTest(IniRead(testPath, "General", "Unknown") = "keep",
            "全屏设置保存不覆盖其他配置")
        c.BaselineGeneral := SettingsGeneralEntries(draft)
        draft.General.SuppressPanelInFullscreen := false
        delta := SettingsChangedEntries(c.BaselineGeneral, SettingsGeneralEntries(draft))
        SettingsCommitTransaction(WriteSettingsGeneralChanges.Bind(delta),
            ApplySettingsScalarChanges.Bind(c, delta),
            ApplySettingsScalarChanges.Bind(c, delta))
        AssertSelfTest(!SuppressPanelInFullscreen
            && !ReadSuppressPanelInFullscreen(testPath), "关闭后立即恢复且持久化")
        IniWrite("invalid", testPath, "General", "SuppressPanelInFullscreen")
        AssertSelfTest(!ReadSuppressPanelInFullscreen(testPath),
            "未知配置值按关闭处理，不意外屏蔽快捷键")
    } finally {
        ConfigPath := savedPath
        LoadedConfigStamp := savedStamp
        SuppressPanelInFullscreen := savedSetting
        try FileDelete(testPath)
        try FileDelete(testPath ".bak")
    }
    FileAppend("Ticket 07：全屏快捷键逻辑与设置往返 PASS（通过）`n", "*", "UTF-8")
}

RunCacheMaintenanceSelfTests() {
    AssertSelfTest(CacheMaintenanceNameKind(
        "request-00000000000000AA-00000001.ini", false) = "Transient",
        "主扫描请求属于受管临时缓存")
    AssertSelfTest(CacheMaintenanceNameKind(
        "inactive-00000000000000AA-00000001.ready", true) = "Transient",
        "非当前工作区结果目录属于受管临时缓存")
    AssertSelfTest(CacheMaintenanceNameKind(
        "preview-cache-v1", true) = "",
        "AHK 维护器不越权删除原生预览缓存目录")
    valid := Map("workspace-1234abcd.ini", true)
    AssertSelfTest(!CacheMaintenanceShouldDelete(
        "Transient", "request-x.ini", 899, false, valid)
        && CacheMaintenanceShouldDelete(
        "Transient", "request-x.ini", 900, false, valid),
        "扫描临时缓存保留十五分钟安全窗口")
    AssertSelfTest(!CacheMaintenanceShouldDelete(
        "Transient", "request-x.ini", 999999, true, valid),
        "正在使用的扫描缓存永不清理")
    AssertSelfTest(!CacheMaintenanceShouldDelete(
        "Workspace", "workspace-1234abcd.ini", 999999, false, valid)
        && CacheMaintenanceShouldDelete(
            "Workspace", "workspace-deadbeef.ini", 999999, false, valid),
        "只清理已删除工作区的孤立快照")
    AssertSelfTest(!CacheMaintenanceShouldDelete("Writing", "workspace-12345678.ini.writing", 10799, false, valid)
        && CacheMaintenanceShouldDelete("Writing", "workspace-12345678.ini.writing", 10800, false, valid),
        "运行缓存写入中间文件保留三小时")
    AssertSelfTest(CacheMaintenanceNameKind("workspace-12345678.ini.writing.writing", false) = "Writing"
        && CacheMaintenanceNameKind("user.part", false) = "",
        "只识别已知写入者的中间文件")
    AssertSelfTest(CacheMaintenancePreviewKind(RepeatCacheTestHex(64) ".png.writing", false) = "Writing"
        && CacheMaintenancePreviewKind("user.png.part", false) = "",
        "预览中间文件必须具有完整缓存键")
    RunCacheMaintenanceDiskSelfTests()
    AssertSelfTest(RegExMatch(CacheMaintenanceToday(), "^\d{8}$"),
        "每日维护日期使用本地自然日")
}

RepeatCacheTestHex(width) {
    return Format("{:0" width "X}", 1)
}

CacheMaintenanceTestFile(path, ageSeconds, bytes := 1) {
    file := FileOpen(path, "w", "UTF-8-RAW")
    file.Length := bytes
    file.Close()
    stamp := DateAdd(A_Now, -ageSeconds, "Seconds")
    FileSetTime(stamp, path, "M")
    FileSetTime(stamp, path, "A")
    return path
}

CacheMaintenanceTestDrain(round) {
    Loop 200 {
        if !CacheMaintenanceCategoryReady(round.Runtime) && !CacheMaintenanceCategoryReady(round.Preview)
            return
        CacheMaintenanceRunBatch(round, 10000)
        CacheMaintenanceSave(round)
    }
    throw Error("缓存维护测试超过批次数上限")
}

RunCacheMaintenanceDiskSelfTests() {
    global CacheDir, CacheWritable, Workspaces, PanelVisible, CacheMaintenanceYieldRequested
    global ActiveWorkspaceId, CurrentConfigFingerprint, PreviewCacheEnabled
    global PreviewCacheMaxMB, PreviewCacheMaxItems, PreviewCacheUnreferencedDays
    global RuntimeIndexAvailable, RuntimeIndexPath
    saved := {Root: CacheDir, Writable: CacheWritable, Workspaces: Workspaces,
        Visible: PanelVisible, Yield: CacheMaintenanceYieldRequested, Active: ActiveWorkspaceId,
        Fingerprint: CurrentConfigFingerprint, Enabled: PreviewCacheEnabled,
        MB: PreviewCacheMaxMB, Items: PreviewCacheMaxItems, Days: PreviewCacheUnreferencedDays,
        IndexAvailable: RuntimeIndexAvailable, IndexPath: RuntimeIndexPath}
    root := A_Temp "\PopDrop-T08-" DllCall("kernel32\GetCurrentProcessId", "uint") "-" A_TickCount
    AssertSelfTest(!FileExist(root), "测试必须使用全新隔离目录")
    DirCreate(root)
    locked := 0, guard := 0, round := 0
    try {
        CloseRuntimeIndex()
        CacheDir := root, CacheWritable := true, PanelVisible := false, CacheMaintenanceYieldRequested := false
        ActiveWorkspaceId := "test-live", CurrentConfigFingerprint := "test-fingerprint"
        Workspaces := [{Id: ActiveWorkspaceId, Sources: []}]
        PreviewCacheEnabled := false, PreviewCacheMaxMB := 256, PreviewCacheMaxItems := 1000, PreviewCacheUnreferencedDays := 7
        old := 9 * 86400
        Loop 280
            CacheMaintenanceTestFile(root "\unknown-" A_Index ".part", old)
        Loop 30
            CacheMaintenanceTestFile(root "\request-" Format("{:016X}-{:08X}", 1, A_Index) ".ini", old)
        lockedPath := CacheMaintenanceTestFile(root "\request-0000000000000002-00000001.ini", old)
        locked := DllCall("kernel32\CreateFileW", "wstr", lockedPath, "uint", 0x80000000,
            "uint", 0, "ptr", 0, "uint", 3, "uint", 0, "ptr", 0, "ptr")
        AssertSelfTest(locked != -1, "建立真实 Windows 文件占用")
        activePath := CacheMaintenanceTestFile(root "\request-0000000000000003-00000001.ini", old)
        guard := CacheMaintenanceWorkerGuard(activePath)
        AssertSelfTest(guard != 0, "建立扫描 worker 活动标记")
        young := CacheMaintenanceTestFile(root "\request-0000000000000004-00000001.ini", 60)
        writingOld := CacheMaintenanceTestFile(root "\workspace-11111111.ini.writing", 10900)
        writingYoung := CacheMaintenanceTestFile(root "\workspace-22222222.ini.writing", 10700)
        live := CacheMaintenanceTestFile(root "\workspace-" HashString(ActiveWorkspaceId) ".ini", old)
        stale := CacheMaintenanceTestFile(root "\workspace-deadbeef.ini", old)
        recent := CacheMaintenanceTestFile(root "\workspace-feedbeef.ini", 6 * 86400)
        legacy := CacheMaintenanceTestFile(root "\scan-cache-v3.ini", old)
        legacy4 := CacheMaintenanceTestFile(root "\scan-cache-v4.ini", old)
        ready := root "\ready-0000000000000005-00000001"
        DirCreate(ready)
        child := CacheMaintenanceTestFile(ready "\source-0001.ini", old)
        unknownChild := CacheMaintenanceTestFile(ready "\user.txt", old)
        FileSetTime(DateAdd(A_Now, -old, "Seconds"), ready, "M", "D")
        Loop 5 {
            stamp := DateAdd(A_Now, -A_Index, "Days")
            CacheMaintenanceTestFile(root "\index.db.corrupt-" stamp, old)
            CacheMaintenanceTestFile(root "\index.db.corrupt-" stamp "-wal", old)
        }
        preview := root "\preview-cache-v1"
        DirCreate(preview)
        expired := CacheMaintenanceTestFile(preview "\" Format("{:064X}", 10001) ".jpg", old)
        tempOld := CacheMaintenanceTestFile(preview "\" Format("{:064X}", 10002) ".jpg.writing", 90000)
        tempYoung := CacheMaintenanceTestFile(preview "\" Format("{:064X}", 10003) ".jpg.writing", 85000)
        unknownPreview := CacheMaintenanceTestFile(preview "\user.part", old)
        Loop 1002
            CacheMaintenanceTestFile(preview "\" Format("{:064X}", A_Index) ".png", 10000 - A_Index)
        ; Legacy false completion must not suppress today's round.
        IniWrite(CacheMaintenanceToday(), root "\cache-maintenance.ini", "Maintenance", "CompletedDate")
        IniWrite(1, root "\cache-maintenance.ini", "Maintenance", "LimitReached")
        round := CacheMaintenanceLoad(root)
        AssertSelfTest(round.CompletedDate = "", "旧版额度耗尽状态不能冒充完成")
        CacheMaintenanceRunBatch(round, 0)
        AssertSelfTest(round.Runtime.State = "Partial" && round.Runtime.LimitReached && round.CompletedDate = "", "时间额度只结束本批")
        round.Turn := "Runtime"
        CacheMaintenanceRunBatch(round, 10000)
        AssertSelfTest(round.Runtime.State = "Partial" && round.Runtime.CheckedItems >= 256 && round.CompletedDate = "", "超过256项后保留续作状态")
        CacheMaintenanceSave(round)
        checked := round.Runtime.CheckedItems
        round := 0
        ; Directory changes between discovery and restart must not invalidate
        ; the persisted checkpoint or prevent new names from being discovered.
        extra := CacheMaintenanceTestFile(root "\request-0000000000000006-00000001.ini", old)
        renamed := root "\request-0000000000000007-00000001.ini"
        FileMove(root "\request-0000000000000001-00000001.ini", renamed)
        FileDelete(root "\request-0000000000000001-00000002.ini")
        round := CacheMaintenanceLoad(root)
        AssertSelfTest(round.Runtime.CheckedItems = checked && round.CompletedDate = "", "重启恢复检查点")
        round.Turn := "Runtime"
        PanelVisible := true
        CacheMaintenanceRunBatch(round, 10000)
        AssertSelfTest(round.Runtime.State = "Yielded" && round.Runtime.CheckedItems = checked
            && round.CompletedDate = "", "面板显示时让出且不丢失进度")
        PanelVisible := false
        ; Drive to the first deletion-limited batch, then restore the
        ; processing cursor as well as the discovery checkpoint.
        Loop 20 {
            round.Turn := "Runtime"
            CacheMaintenanceRunBatch(round, 10000)
            if round.Runtime.Phase = "Process" && round.Runtime.RemovedItems >= 24
                break
        }
        AssertSelfTest(round.Runtime.Phase = "Process" && round.Runtime.LimitReached
            && round.CompletedDate = "", "删除额度耗尽不代表整轮完成")
        CacheMaintenanceSave(round)
        cursor := round.Runtime.Index
        round := 0
        round := CacheMaintenanceLoad(root)
        AssertSelfTest(round.Runtime.Index = cursor && round.CompletedDate = "", "恢复处理阶段游标")
        CacheMaintenanceTestDrain(round)
        AssertSelfTest(!FileExist(extra) && !FileExist(renamed), "重启后处理新增、重命名及已消失的项目")
        AssertSelfTest(round.Runtime.State = "RetryPending" && round.Preview.State = "Completed" && round.CompletedDate = "", "失败隔离且预览独立完成")
        Loop 30
            AssertSelfTest(!FileExist(root "\request-" Format("{:016X}-{:08X}", 1, A_Index) ".ini"), "多批删除全部过期请求")
        AssertSelfTest(FileExist(lockedPath) && FileExist(activePath) && FileExist(young)
            && FileExist(writingYoung) && !FileExist(writingOld) && FileExist(live) && !FileExist(stale)
            && FileExist(recent) && !FileExist(legacy) && FileExist(legacy4), "运行缓存期限、活动文件及迁移失败保护")
        AssertSelfTest(!FileExist(child) && FileExist(unknownChild) && FileExist(root "\unknown-280.part"), "结果目录不递归删除未知文件")
        AssertSelfTest(!FileExist(expired) && !FileExist(tempOld) && FileExist(tempYoung) && FileExist(unknownPreview), "关闭预览缓存仍清理过期文件")
        AssertSelfTest(!FileExist(preview "\" Format("{:064X}", 1) ".png")
            && !FileExist(preview "\" Format("{:064X}", 2) ".png")
            && FileExist(preview "\" Format("{:064X}", 3) ".png"), "1000项上限按最近使用顺序淘汰")
        groups := 0
        Loop Files, root "\index.db.corrupt-*", "F"
            groups += 1
        AssertSelfTest(groups = 6, "损坏数据库最多保留三组")
        DllCall("kernel32\CloseHandle", "ptr", locked), locked := 0
        DllCall("kernel32\CloseHandle", "ptr", guard), guard := 0
        ; Test migration through the current reader and SQLite age policy.
        FileDelete(legacy4), FileDelete(live)
        snapshot := {WorkspaceId: ActiveWorkspaceId, Fingerprint: CurrentConfigFingerprint,
            Folders: [], Recent: [{Path: "C:\T08-test.txt", Name: "T08-test.txt", Modified: "20260101000000"}]}
        WriteScanResultAtomic(snapshot, legacy4)
        IniWrite(4, legacy4, "Meta", "Version")
        AssertSelfTest(InitializeRuntimeIndex(), "初始化隔离 SQLite 数据库")
        for id in ["test-old", "test-young", "test-live"]
            AssertSelfTest(RuntimeIndexSaveSnapshot(snapshot, id, CurrentConfigFingerprint), "构造 SQLite 快照")
        RuntimeIndexExec("UPDATE workspace_snapshot SET updated_at='" DateAdd(A_Now, -8, "Days") "' WHERE workspace_id IN ('test-old','test-live');")
        ; Conflicting target must not be overwritten, and a verified target
        ; left by an interrupted migration must be reusable.
        CacheMaintenanceTestFile(live, 0)
        AssertSelfTest(!CacheMaintenanceMigrateV4(legacy4) && FileExist(legacy4), "迁移目标冲突时保留原文件")
        FileDelete(live)
        AssertSelfTest(CacheMaintenanceMigrateV4(legacy4) && FileExist(legacy4), "模拟目标已提交但尚未删除源文件的中断")
        ; The active SQLite snapshot has the same visible content as v4.
        round.Runtime.NextAt := A_Now
        CacheMaintenanceTestDrain(round)
        AssertSelfTest(round.CompletedDate = CacheMaintenanceToday() && !FileExist(legacy4)
            && IsObject(LoadWorkspaceSnapshot(ActiveWorkspaceId, CurrentConfigFingerprint)), "重试完成且 v4 通过当前读取路径验证后淘汰")
        AssertSelfTest(!IsObject(RuntimeIndexLoadSnapshot("test-old", CurrentConfigFingerprint))
            && IsObject(RuntimeIndexLoadSnapshot("test-young", CurrentConfigFingerprint))
            && IsObject(RuntimeIndexLoadSnapshot("test-live", CurrentConfigFingerprint)), "SQLite 只删除超过7天的已删除工作区")
        AssertSelfTest(!FileExist(lockedPath) && !FileExist(activePath), "释放占用后自动重试清理")
        ; Capacity test uses a smaller configured limit to avoid a large fixture.
        PreviewCacheMaxMB := 16, PreviewCacheMaxItems := 50000
        large := CacheMaintenanceTestFile(preview "\" Format("{:064X}", 20001) ".jpg", 20000, 17 * 1048576)
        round := CacheMaintenanceNewRound(root)
        CacheMaintenanceTestDrain(round)
        AssertSelfTest(!FileExist(large) && FileExist(unknownPreview), "容量超限按 LRU 淘汰，不删除未知文件")
        AssertSelfTest(FileExist(root "\index.db"), "当前数据库保留")
        ; WAL/SHM are never eligible for lifecycle deletion, regardless of age.
        AssertSelfTest(CacheMaintenanceNameKind("index.db-wal", false) = ""
            && CacheMaintenanceNameKind("index.db-shm", false) = ""
            && CacheMaintenanceNameKind("index.db", false) = "", "当前数据库及活动伴随文件不属于删除候选")
        FileAppend("broken", root "\cache-maintenance.ini", "UTF-8-RAW")
        round := CacheMaintenanceLoad(root)
        AssertSelfTest(round.CompletedDate = "" && FileExist(unknownPreview), "损坏检查点安全重建")
        FileAppend("Ticket 08：缓存维护隔离自测 PASS（通过）`n", "*", "UTF-8")
    } finally {
        if locked && locked != -1
            DllCall("kernel32\CloseHandle", "ptr", locked)
        if guard
            DllCall("kernel32\CloseHandle", "ptr", guard)
        round := 0
        CloseRuntimeIndex()
        CacheDir := saved.Root, CacheWritable := saved.Writable, Workspaces := saved.Workspaces
        PanelVisible := saved.Visible, CacheMaintenanceYieldRequested := saved.Yield
        ActiveWorkspaceId := saved.Active, CurrentConfigFingerprint := saved.Fingerprint
        PreviewCacheEnabled := saved.Enabled, PreviewCacheMaxMB := saved.MB
        PreviewCacheMaxItems := saved.Items, PreviewCacheUnreferencedDays := saved.Days
        RuntimeIndexPath := saved.IndexPath
        if saved.IndexAvailable
            InitializeRuntimeIndex()
        try DirDelete(root, true)
    }
}

RunCrossGroupDropSelfTests() {
    global FileView, ItemPaths, SelectedFilePaths, DropGroupHighlight
    global GroupDropTargets
    ; The handoff is tied to deliberate input, not the last-input clock.
    AssertSelfTest(CrossGroupDropShouldProtectAutoHide(false, true),
        "跨栏源拖拽未收尾时保护面板")
    AssertSelfTest(CrossGroupDropShouldProtectAutoHide(true, false),
        "无明确离开动作时保护跨栏焦点交接")
    AssertSelfTest(!CrossGroupDropShouldProtectAutoHide(true, true),
        "源拖拽收尾后明确离开恢复自动隐藏")
    AssertSelfTest(CrossGroupDropMouseIntent(0x200, 0, false) = ""
        && CrossGroupDropMouseIntent(0x202, 0, false) = "",
        "鼠标移动和松手不能解除跨栏保护")
    AssertSelfTest(CrossGroupDropMouseIntent(0x201, 0, false) = "outside-click"
        && CrossGroupDropMouseIntent(0x201, 0, true) = "inside-click",
        "仅真实鼠标按下区分面板内外操作")
    AssertSelfTest(CrossGroupDropMouseIntent(0x201, 1, false) = "",
        "注入鼠标输入不解除跨栏保护")
    AssertSelfTest(CrossGroupDropKeyboardIntent(0x104, 9, 0x20, true, false)
        = "app-switch", "真实 Alt+Tab 可解除跨栏保护")
    AssertSelfTest(CrossGroupDropKeyboardIntent(0x104, 9, 0x30, true, false)
        = "", "注入 Alt+Tab 不解除跨栏保护")
    AssertSelfTest(CrossGroupDropKeyboardIntent(0x100, 0x41, 0, true, false)
        = "" && CrossGroupDropKeyboardIntent(0x100, 0x41, 0, false, false)
        = "outside-key", "面板内正常按键与外部按键区分")
    AssertSelfTest(!CrossGroupDropMaySettleFocus(true, false, 100)
        && !CrossGroupDropMaySettleFocus(false, false, 900)
        && !CrossGroupDropMaySettleFocus(true, true, 900)
        && CrossGroupDropMaySettleFocus(true, false, 800),
        "仅确认前台稳定且无待刷新时正常结束保护")
    AssertSelfTest(!CrossGroupDropProtectsAutoHide(0),
        "没有跨栏投放时不影响自动隐藏")
    oldView := FileView
    oldPaths := ItemPaths
    oldSelected := SelectedFilePaths
    oldTargets := GroupDropTargets
    testGui := Gui()
    try {
        FileView := testGui.AddListView("w360 h220 Icon", ["Name"])
        DllCall("user32\SendMessageW", "ptr", FileView.Hwnd,
            "uint", 0x109D, "ptr", 1, "ptr", 0, "ptr")
        InsertListGroup(1, "来源")
        InsertListGroup(2, "目标")
        FileView.Add(, "a.txt")
        SetListItemGroup(1, 1)
        FileView.Add(, "b.txt")
        SetListItemGroup(2, 1)
        FileView.Add(, "c.txt")
        SetListItemGroup(3, 2)
        testGui.Show("NA x-20000 y-20000 w360 h220")
        ItemPaths := Map(1, "a.txt", 2, "b.txt", 3, "c.txt")
        SelectedFilePaths := ["a.txt"]
        FileView.Modify(1, "Select Focus")
        before := FileView.GetNext(0)
        AssertSelfTest(before = 1, "真实单选测试前置条件")
        target := {Type: "Files", Available: false, GroupId: 2}
        AssertSelfTest(DropFeedbackGroupId(target, 1) = 0,
            "不可用目标不显示跨栏提示")
        target.Available := true
        AssertSelfTest(DropFeedbackGroupId(target, 0) = 0,
            "无合法效果不显示跨栏提示")
        AssertSelfTest(DropFeedbackGroupId(target, 1) = 2,
            "合法效果使用目标组独立提示")
        SetDropGroupHighlight(2)
        AssertSelfTest(IsObject(DropGroupHighlight)
            && DropGroupHighlight.GroupId = 2,
            "合法组通过原生列表矩形生成独立提示")
        AssertSelfTest(FileView.GetNext(0) = before
            && FileView.GetNext(before) = 0
            && SelectedFilePaths.Length = 1,
            "提示存在期间不增加真实选择或选择缓存")
        SetDropGroupHighlight(0)
        AssertSelfTest(!IsObject(DropGroupHighlight),
            "目标提示已清理")
        AssertSelfTest(FileView.GetNext(0) = before
            && FileView.GetNext(before) = 0
            && FileView.GetNext(0, "F") = 1
            && SelectedFilePaths.Length = 1
            && SelectedFilePaths[1] = "a.txt",
            "目标提示及撤销不改变真实选择、焦点或缓存")
        FileView.Modify(2, "Select")
        SelectedFilePaths := ["a.txt", "b.txt"]
        SetDropGroupHighlight(2)
        AssertSelfTest(FileView.GetNext(0) = 1
            && FileView.GetNext(1) = 2 && FileView.GetNext(2) = 0
            && PathArraysEqual(SelectedFilePaths, ["a.txt", "b.txt"]),
            "真实多选在目标提示期间不被增加或覆盖")
        SetDropGroupHighlight(0)
        AssertSelfTest(FileView.GetNext(0) = 1
            && FileView.GetNext(1) = 2 && FileView.GetNext(2) = 0
            && PathArraysEqual(SelectedFilePaths, ["a.txt", "b.txt"]),
            "取消目标提示后真实多选不变")
    } finally {
        SetDropGroupHighlight(0)
        testGui.Destroy()
        FileView := oldView
        ItemPaths := oldPaths
        SelectedFilePaths := oldSelected
        GroupDropTargets := oldTargets
    }

    root := A_Temp "\PopDrop-T03-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint") "-" A_TickCount
    safeCleanup := true
    try {
        source := root "\源"
        target := root "\目标"
        DirCreate(source)
        DirCreate(target)
        copyPath := source "\复制.txt"
        movePath := source "\移动.txt"
        FileAppend("copy", copyPath, "UTF-8")
        FileAppend("move", movePath, "UTF-8")
        for operation, path in Map("copy", copyPath, "move", movePath) {
            directory := root "\" operation
            DirCreate(directory)
            WriteCrossGroupDropRequest(directory, operation, [path],
                target, "", [{Path: path, Area: "Source",
                    SourcePath: source, SourceId: "source"}])
            process := StartScanWorkerProcess(directory "\request.txt",
                directory, "--cross-group-drop-worker", true)
            try {
                wait := DllCall("kernel32\WaitForSingleObject",
                    "ptr", process.Handle, "uint", 30000, "uint")
                if wait != 0
                    safeCleanup := false
                AssertSelfTest(wait = 0, "跨栏文件操作子进程正常退出；诊断目录：" root)
                result := ReadCrossGroupDropResult(directory "\result.txt")
                AssertSelfTest(result.State.Success = 1
                    && result.State.Failed = 0 && result.State.Error = "",
                    "跨栏 " operation " 返回 Shell 确认结果")
                destination := target "\" GetFileName(path)
                AssertSelfTest(FileExist(destination)
                    && FileRead(destination, "UTF-8") = operation,
                    "跨栏 " operation " 目标文件内容正确")
                AssertSelfTest(!!FileExist(path) = (operation = "copy"),
                    "跨栏复制保留源，移动仅在成功后由 Shell 移除源")
            } finally DllCall("kernel32\CloseHandle", "ptr", process.Handle)
        }

        directory := root "\invalid"
        DirCreate(directory)
        WriteCrossGroupDropRequest(directory, "move", [copyPath],
            root "\不存在", "", [])
        process := StartScanWorkerProcess(directory "\request.txt",
            directory, "--cross-group-drop-worker", true)
        try {
            wait := DllCall("kernel32\WaitForSingleObject",
                "ptr", process.Handle, "uint", 30000, "uint")
            if wait != 0
                safeCleanup := false
            AssertSelfTest(wait = 0, "失败操作子进程正常退出；诊断目录：" root)
            result := ReadCrossGroupDropResult(directory "\result.txt")
            AssertSelfTest(result.State.Success = 0
                && result.State.Error != "" && FileExist(copyPath),
                "失效目标返回失败并保留源文件")
        } finally DllCall("kernel32\CloseHandle", "ptr", process.Handle)
    } finally {
        if safeCleanup
            try DirDelete(root, true)
    }
}

RunFolderDropSelfTests() {
    global DROP_ADAPTER_HDROP
    testRoot := A_Temp "\PopDrop-folder-drop-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint")
        . "-" A_TickCount
    try {
        firstFolder := testRoot "\文件夹一"
        secondFolder := testRoot "\文件夹二"
        filePath := testRoot "\普通文件.txt"
        missingPath := testRoot "\不存在"
        DirCreate(firstFolder)
        DirCreate(secondFolder)
        FileAppend("test", filePath, "UTF-8")
        AssertSelfTest(ClassifyDropPaths([]) = "Unknown",
            "拖拽载荷分类：空路径为 Unknown")
        AssertSelfTest(ClassifyDropPaths([filePath]) = "FilesOnly",
            "拖拽载荷分类：全文件")
        AssertSelfTest(ClassifyDropPaths(
            [firstFolder, secondFolder]) = "FoldersOnly",
            "拖拽载荷分类：全文件夹")
        AssertSelfTest(ClassifyDropPaths(
            [filePath, firstFolder]) = "Mixed",
            "拖拽载荷分类：文件和文件夹混合")
        AssertSelfTest(ClassifyDropPaths([missingPath]) = "Unknown"
            && !IsPersistableFileSystemFolder(missingPath),
            "不存在路径不能添加为来源")
        smartSession := CreateDropSessionState()
        smartSession.PathsCached := true
        smartSession.Paths := [firstFolder]
        smartSession.PayloadKind := "FoldersOnly"
        ; Explorer folder drags must remain external unless a live PopDrop
        ; outbound-drag context explicitly proves internal ownership.
        AssertSelfTest(ResolveSmartDropMode(smartSession) = "Folders",
            "外部纯文件夹显示顶部来源入口")
        smartSession.IsInternal := true
        AssertSelfTest(ResolveSmartDropMode(smartSession) = "",
            "内部文件夹不显示顶部来源入口")
        smartSession.Paths := [filePath]
        smartSession.PayloadKind := "FilesOnly"
        AssertSelfTest(ResolveSmartDropMode(smartSession, false) = "Files"
            && ResolveSmartDropMode(smartSession, true) = "",
            "内部纯文件仅在没有可命中固定项分组时显示顶部入口")
        smartSession.IsInternal := false
        AssertSelfTest(ResolveSmartDropMode(smartSession, false) = "Files"
            && ResolveSmartDropMode(smartSession, true) = "",
            "外部纯文件仅在没有可命中固定项分组时显示顶部入口")
        smartSession.PayloadKind := "Mixed"
        AssertSelfTest(ResolveSmartDropMode(smartSession) = "",
            "混合选择不显示顶部入口")

        stableDecision := {
            Adapter: DROP_ADAPTER_HDROP,
            HasExplicitUrl: false,
            HasVirtualFiles: false,
            HasImagePayload: false,
            HasShellIdList: false
        }
        AssertSelfTest(CanPreloadHDropForFolderFeedback(
            stableDecision, {Supported: true}, "Source"),
            "内部拖拽可以立即分类且不读取 IDataObject")
        internalSession := CreateDropSessionState()
        CacheDropSessionPaths(internalSession, [firstFolder], false)
        AssertSelfTest(internalSession.PayloadKind = "FoldersOnly"
            && internalSession.HDropReadCount = 0,
            "内部拖拽直接使用上下文路径分类")
        AssertSelfTest(!CanPreloadHDropForFolderFeedback(
            stableDecision, {Supported: true}, "External"),
            "未知外部异步 HDROP 不允许预读")
        explorerDecision := {
            Adapter: DROP_ADAPTER_HDROP,
            HasExplicitUrl: false,
            HasVirtualFiles: true,
            HasImagePayload: false,
            HasShellIdList: true
        }
        AssertSelfTest(CanPreloadHDropForFolderFeedback(
            explorerDecision, {Supported: true}, "External"),
            "Explorer Shell 文件夹即使异步并带辅助格式也允许预读")
        urlDecision := {
            Adapter: DROP_ADAPTER_HDROP,
            HasExplicitUrl: true,
            HasVirtualFiles: false,
            HasImagePayload: false,
            HasShellIdList: false
        }
        virtualDecision := {
            Adapter: DROP_ADAPTER_HDROP,
            HasExplicitUrl: false,
            HasVirtualFiles: true,
            HasImagePayload: false,
            HasShellIdList: false
        }
        imageDecision := {
            Adapter: DROP_ADAPTER_HDROP,
            HasExplicitUrl: false,
            HasVirtualFiles: false,
            HasImagePayload: true,
            HasShellIdList: false
        }
        AssertSelfTest(!CanPreloadHDropForFolderFeedback(
            urlDecision, {Supported: false}, "External")
            && !CanPreloadHDropForFolderFeedback(
                virtualDecision, {Supported: false}, "External")
            && !CanPreloadHDropForFolderFeedback(
                imageDecision, {Supported: false}, "External"),
            "URL、虚拟文件和图片载荷不允许预读")
        AssertSelfTest(CanPreloadHDropForFolderFeedback(
            stableDecision, {Supported: false}, "External"),
            "稳定本地 HDROP 允许一次预读")

        readState := {Count: 0, Paths: [firstFolder, secondFolder]}
        session := CreateDropSessionState()
        firstRead := GetDropSessionHDropPaths(session, 0,
            SelfTestHDropReader.Bind(readState))
        secondRead := GetDropSessionHDropPaths(session, 0,
            SelfTestHDropReader.Bind(readState))
        AssertSelfTest(readState.Count = 1
            && session.HDropReadCount = 1
            && firstRead.Length = 2 && secondRead.Length = 2,
            "稳定本地 HDROP 和 Drop 复用同一次读取")

        retryState := {Count: 0, Paths: [firstFolder]}
        retrySession := CreateDropSessionState()
        preloadRead := PreloadDropSessionHDropPaths(retrySession, 0,
            SelfTestDelayedHDropReader.Bind(retryState))
        dropRead := GetDropSessionHDropPaths(retrySession, 0,
            SelfTestDelayedHDropReader.Bind(retryState))
        AssertSelfTest(preloadRead.Length = 0
            && retryState.Count = 2
            && retrySession.HDropReadCount = 2
            && dropRead.Length = 1
            && PathsEqual(dropRead[1], firstFolder),
            "悬停阶段尚未就绪的 HDROP 在实际 Drop 时重试")

        addTarget := ResolveAddSourceDropTarget(
            "FoldersOnly", "测试", [firstFolder], [], false)
        mixedTarget := ResolveAddSourceDropTarget(
            "Mixed", "测试", [filePath, firstFolder], [], false)
        duplicateTarget := ResolveAddSourceDropTarget(
            "FoldersOnly", "测试", [firstFolder],
            [{Name: "已有", Path: firstFolder}], false)
        AssertSelfTest(addTarget.Available
            && !mixedTarget.Available
            && !duplicateTarget.Available,
            "AddSource 只接受纯文件夹并识别当前工作区重复路径")

        defaults := {
            DefaultDisplayScope: "FilesOnly",
            DefaultFolderTimeMode: "DirectoryModified",
            MaxFilesPerFolder: 8,
            DefaultFilter: {Mode: "All", Extensions: []}
        }
        idState := {Next: 0}
        singlePlan := PlanFolderSourceAdditions(
            [firstFolder], [], Map(), "workspace-test", defaults,
            BuildDropPathInfo([firstFolder]),
            SelfTestSourceIdFactory.Bind(idState))
        AssertSelfTest(singlePlan.Sources.Length = 1
            && singlePlan.Sources[1].Mode = "Files",
            "单个文件夹生成默认 Files 来源")
        plan := PlanFolderSourceAdditions(
            [firstFolder, secondFolder, missingPath],
            [], Map(), "workspace-test", defaults,
            BuildDropPathInfo([firstFolder, secondFolder, missingPath]),
            SelfTestSourceIdFactory.Bind(idState))
        AssertSelfTest(plan.Sources.Length = 2
            && PathsEqual(plan.Sources[1].Path, firstFolder)
            && PathsEqual(plan.Sources[2].Path, secondFolder)
            && plan.Failed = 1,
            "来源计划保持顺序并逐项记录无效候选")

        session.FolderDropUiShown := true
        MarkDropSessionFinished(session, "leave")
        AssertSelfTest(!session.FolderDropUiShown
            && session.Completed && !session.Paused,
            "拖拽结束状态恢复顶部工具栏")
    } finally {
        try DirDelete(testRoot, true)
    }
}

SelfTestHDropReader(state, dataObject) {
    state.Count += 1
    return state.Paths
}

SelfTestDelayedHDropReader(state, dataObject) {
    state.Count += 1
    return state.Count = 1 ? [] : state.Paths
}

SelfTestSourceIdFactory(state) {
    state.Next += 1
    return "source-self-test-" state.Next
}

RunFolderSourceConfigSelfTests() {
    global ConfigPath, ConfigReentrySelfTestRejected
    testRoot := A_Temp "\PopDrop-source-config-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint")
        . "-" A_TickCount
    testPath := testRoot "\config.ini"
    hadConfigPath := IsSet(ConfigPath)
    previousConfigPath := hadConfigPath ? ConfigPath : ""
    try {
        existingPath := testRoot "\existing"
        projectPath := testRoot "\项目"
        secondPath := testRoot "\第二"
        crossPath := testRoot "\跨区"
        missingPath := testRoot "\missing"
        for path in [existingPath, projectPath, secondPath, crossPath]
            DirCreate(path)
        testConfig := "; 保留的人工注释`n"
            . "; <PopDrop:area 1>`n"
            . "[General]`n"
            . "ConfigVersion=16`n"
            . "UnknownGeneral=保留`n`n"
            . "; <PopDrop:area 2>`n"
            . "[Folders]`n`n"
            . "; <PopDrop:area 3>`n"
            . "[Workspaces]`n"
            . "Order=workspace-a,workspace-b`n"
            . "Active=workspace-a`n"
            . "PinnedScopeVersion=1`n`n"
            . "[Workspace:workspace-a]`n"
            . "Name=测试工作区`n"
            . "SourceOrder=source-existing`n"
            . "UnknownWorkspace=保留`n`n"
            . "[Workspace:workspace-b]`n"
            . "Name=其他工作区`n"
            . "SourceOrder=source-cross`n`n"
            . "[WorkspacePinned:workspace-a]`n`n"
            . "[WorkspacePinned:workspace-b]`n`n"
            . "[Sources]`n"
            . "Order=`n`n"
            . "[Source:source-existing]`n"
            . "WorkspaceId=workspace-a`n"
            . "Name=项目`n"
            . "Path=" existingPath "`n"
            . "Mode=Files`n"
            . "UnknownSource=保留`n`n"
            . "[Source:source-cross]`n"
            . "WorkspaceId=workspace-b`n"
            . "Name=跨区`n"
            . "Path=" crossPath "`n"
            . "Mode=Files`n`n"
            . "; <PopDrop:area 4>`n"
            . "[OpenApps]`n"
            . "Order=`n`n"
            . "; <PopDrop:area 5>`n"
            . "[TransferFavorites]`n`n"
            . "[TransferFavoriteLabels]`n`n"
            . "[RecentTargets]`n`n"
            . "; <PopDrop:area 6>`n"
            . "[ExcludedFolderNames]`n"
        DirCreate(testRoot)
        FileAppend(testConfig, testPath, "UTF-16")
        ConfigPath := testPath
        defaults := {
            DefaultDisplayScope: "FilesOnly",
            DefaultFolderTimeMode: "DirectoryModified",
            MaxFilesPerFolder: 8,
            DefaultFilter: {Mode: "All", Extensions: []}
        }
        result := {
            WorkspaceName: "", Added: 0, Existing: 0, Failed: 0,
            FailedDetails: [], Sources: []
        }
        AtomicConfigEdit(WriteDroppedFolderSources.Bind(
            "workspace-a",
            [projectPath, secondPath, crossPath,
                existingPath, missingPath],
            defaults, result))
        AssertSelfTest(result.Added = 3
            && result.Existing = 1 && result.Failed = 1,
            "来源配置事务支持多项、去重、跨工作区路径和部分无效")
        doc := OpenPopDropConfig(testPath)
        sources := ReadWorkspaceSourcesFromDocument(doc, "workspace-a")
        AssertSelfTest(sources.Length = 4
            && PathsEqual(sources[1].Path, existingPath)
            && PathsEqual(sources[2].Path, projectPath)
            && PathsEqual(sources[3].Path, secondPath)
            && PathsEqual(sources[4].Path, crossPath),
            "新来源按原始拖拽顺序追加到 SourceOrder")
        AssertSelfTest(sources[2].Name = "项目 (2)",
            "同名不同路径生成唯一来源名称")
        otherSources := ReadWorkspaceSourcesFromDocument(
            doc, "workspace-b")
        AssertSelfTest(otherSources.Length = 1
            && PathsEqual(otherSources[1].Path, crossPath),
            "跨工作区允许保存相同来源路径")

        raw := FileRead(testPath, "RAW")
        text := FileRead(testPath, "UTF-16")
        AssertSelfTest(NumGet(raw, 0, "UShort") = 0xFEFF
            && InStr(text, "`r`n")
            && !RegExMatch(text, "(?<!\r)\n"),
            "添加来源保持 UTF-16LE BOM 和 CRLF")
        AssertSelfTest(InStr(text, "; 保留的人工注释")
            && InStr(text, "UnknownGeneral=保留")
            && InStr(text, "UnknownWorkspace=保留")
            && InStr(text, "UnknownSource=保留"),
            "添加来源保留注释和未知键")
        Loop 6
            AssertSelfTest(InStr(text,
                "; <PopDrop:area " A_Index ">"),
                "添加来源保留布局锚点 " A_Index)

        beforeFailure := FileRead(testPath, "RAW")
        failed := false
        try AtomicConfigEdit(FailFolderSourceTransaction)
        catch
            failed := true
        afterFailure := FileRead(testPath, "RAW")
        AssertSelfTest(failed
            && BuffersEqual(beforeFailure, afterFailure),
            "原子保存失败不留下部分来源")

        ConfigReentrySelfTestRejected := false
        AtomicConfigEdit(TestConfigTransactionReentry)
        AssertSelfTest(ConfigReentrySelfTestRejected
            && IniRead(testPath, "General", "ConfigReentryProbe", "") = "1",
            "配置事务拒绝同进程重入且外层写入仍可提交")
    } finally {
        ConfigPath := hadConfigPath ? previousConfigPath : ""
        try DirDelete(testRoot, true)
    }
}

TestConfigTransactionReentry(tempPath) {
    global ConfigReentrySelfTestRejected
    try AtomicConfigEdit(UnexpectedNestedConfigWrite)
    catch as err
        ConfigReentrySelfTestRejected := InStr(
            err.Message, "配置写入事务正在进行") > 0
    doc := OpenPopDropConfig(tempPath)
    doc.SetValue("General", "ConfigReentryProbe", "1", 1)
    doc.Save()
}

UnexpectedNestedConfigWrite(tempPath) {
    throw Error("嵌套配置写入不应被执行：" tempPath)
}

FailFolderSourceTransaction(tempPath) {
    doc := OpenPopDropConfig(tempPath)
    doc.SetValue("Workspace:workspace-a",
        "SourceOrder", "source-partial", 3)
    doc.Save()
    throw Error("self-test injected save failure")
}

RunSourceManagementSelfTests() {
    descriptors := Map(
        1, {Type: "Pinned", SourceId: "", Name: "固定项",
            Path: "", Mode: "", GroupId: 1, WorkspaceId: "workspace-a"},
        2, {Type: "Files", SourceId: "source-files", Name: "资料",
            Path: "C:\资料", Mode: "Files", GroupId: 2,
            WorkspaceId: "workspace-a"},
        3, {Type: "Launcher", SourceId: "source-launcher", Name: "工具",
            Path: "C:\工具", Mode: "Launcher", GroupId: 3,
            WorkspaceId: "workspace-a"})
    thumbnailRects := Map(
        1, {Left: 0, Top: 0, Right: 640, Bottom: 28},
        2, {Left: 0, Top: 84, Right: 640, Bottom: 116},
        3, {Left: 0, Top: 252, Right: 640, Bottom: 284})
    hit := FindSourceGroupHeaderInRects(
        20, 96, descriptors, thumbnailRects)
    AssertSelfTest(IsObject(hit)
        && hit.GroupId = 2 && hit.SourceId = "source-files",
        "缩略图视图按来源标题矩形命中 GroupId")

    listRects := Map(
        2, {Left: 0, Top: 10, Right: 900, Bottom: 36},
        3, {Left: 0, Top: 96, Right: 900, Bottom: 122})
    hit := FindSourceGroupHeaderInRects(
        450, 110, descriptors, listRects)
    AssertSelfTest(IsObject(hit)
        && hit.GroupId = 3 && hit.Type = "Launcher",
        "列表视图和滚动后命中正确来源标题")

    scaledRects := Map(
        2, {Left: 0, Top: 160, Right: 1440, Bottom: 224})
    hit := FindSourceGroupHeaderInRects(
        1200, 200, descriptors, scaledRects)
    AssertSelfTest(IsObject(hit) && hit.GroupId = 2,
        "DPI 缩放命中只使用系统返回矩形")
    AssertSelfTest(!IsObject(FindSourceGroupHeaderInRects(
        640, 100, descriptors, thumbnailRects)),
        "来源标题右边界外不误触")
    AssertSelfTest(!IsObject(FindSourceGroupHeaderInRects(
        10, 10, descriptors, thumbnailRects)),
        "固定项标题不解析为来源管理目标")
    pinnedHit := FindPinnedGroupHeaderInRects(
        10, 10, descriptors, thumbnailRects)
    AssertSelfTest(IsObject(pinnedHit)
        && pinnedHit.GroupId = 1 && pinnedHit.Type = "Pinned",
        "固定项标题解析为独立固定项菜单目标")
    AssertSelfTest(!IsObject(FindPinnedGroupHeaderInRects(
        20, 96, descriptors, thumbnailRects)),
        "来源标题不误解析为固定项菜单目标")
    AssertSelfTest(!IsObject(FindSourceGroupHeaderInRects(
        10, 10, Map(), Map())),
        "空工作区占位不解析为来源管理目标")
    missingPinnedPath := A_Temp "\PopDrop-missing-pinned-self-test"
        . A_TickCount
    partition := PartitionPinnedPathsByAvailability(
        [A_ScriptFullPath, missingPinnedPath])
    AssertSelfTest(partition.Remaining.Length = 1
        && partition.Invalid.Length = 1
        && PathsEqual(partition.Invalid[1], missingPinnedPath),
        "固定项清理只筛选失效路径")
    offline := {
        Type: "Files", SourceId: "source-offline", Name: "离线",
        Path: A_Temp "\PopDrop-offline-source-self-test", Mode: "Files",
        GroupId: 4, WorkspaceId: "workspace-a", Available: false}
    AssertSelfTest(IsSourceManagementDescriptor(offline)
        && !CanOpenSourceFolder(offline),
        "离线来源保留管理身份但不能打开文件夹")

    draft := {Workspaces: [
        {Id: "workspace-a", Name: "同名",
            Sources: [
                {SourceId: "source-a", Name: "资料",
                    Path: "C:\已修改路径"}]},
        {Id: "workspace-b", Name: "同名",
            Sources: [
                {SourceId: "source-b", Name: "资料",
                    Path: "C:\已修改路径"}]}
    ]}
    navigation := ResolveDraftSourceNavigation(
        draft, "workspace-b", "source-b")
    AssertSelfTest(navigation.WorkspaceIndex = 2
        && navigation.SourceIndex = 1,
        "设置导航只按 WorkspaceId 和 SourceId 定位")
    missing := ResolveDraftSourceNavigation(
        draft, "workspace-b", "source-missing")
    AssertSelfTest(missing.WorkspaceFound && !missing.SourceFound,
        "目标来源不存在时不选择同名或同路径来源")
    AssertSelfTest(ResolveSettingsConflictAction("Yes") = "Save"
        && ResolveSettingsConflictAction("No") = "Discard"
        && ResolveSettingsConflictAction("Cancel") = "Cancel",
        "设置导航复用保存、放弃、取消三路径保护")

    batches := Map(
        "active", {Completed: false,
            TargetSourceId: "source-files", TargetPath: "C:\资料"},
        "other", {Completed: false,
            TargetSourceId: "source-other", TargetPath: "C:\资料"},
        "done", {Completed: true,
            TargetSourceId: "source-files", TargetPath: "C:\资料"})
    AssertSelfTest(SourceRemovalTransferBlockReason(
        "source-files", "C:\资料", batches) != "",
        "活动外部传输按 TargetSourceId 阻止移除")
    safeBatches := Map(
        "other", {Completed: false,
            TargetSourceId: "source-other", TargetPath: "C:\资料"})
    AssertSelfTest(SourceRemovalTransferBlockReason(
        "source-files", "C:\资料", safeBatches) = "",
        "可靠的其他 SourceId 不因同路径误判")
    legacyBatches := Map(
        "legacy", {Completed: false,
            TargetSourceId: "", TargetPath: "C:\资料"})
    AssertSelfTest(SourceRemovalTransferBlockReason(
        "source-files", "C:\资料", legacyBatches) != "",
        "缺少稳定身份的同路径活动传输按安全策略阻止移除")

    removal := RemoveTextInsensitive(
        ["source-a", "SOURCE-B", "source-c"], "source-b")
    AssertSelfTest(removal.Removed
        && JoinArray(removal.Values, ",") = "source-a,source-c",
        "SourceOrder 按稳定 ID 删除且保持其余顺序")
    sections := SourceOwnedConfigSections("source-a")
    AssertSelfTest(sections.Length = 5
        && sections[1] = "Source:source-a"
        && sections[4] = "SourceAllow:source-a"
        && sections[5] = "TextSourcePinned:source-a",
        "来源专属配置清理范围完整")
}

RunSourceRemovalConfigSelfTests() {
    global ConfigPath
    testRoot := A_Temp "\PopDrop-source-removal-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint")
        . "-" A_TickCount
    testPath := testRoot "\config.ini"
    hadConfigPath := IsSet(ConfigPath)
    previousConfigPath := hadConfigPath ? ConfigPath : ""
    try {
        sharedPath := testRoot "\共享目录"
        DirCreate(sharedPath)
        testConfig := "; 来源管理保留注释`n"
            . "; <PopDrop:area 1>`n"
            . "[General]`n"
            . "ConfigVersion=16`n"
            . "UnknownGeneral=保留`n`n"
            . "; <PopDrop:area 2>`n"
            . "[Folders]`n"
            . "兼容快照=" sharedPath "`n`n"
            . "; <PopDrop:area 3>`n"
            . "[Workspaces]`n"
            . "Order=workspace-a,workspace-b`n"
            . "Active=workspace-a`n"
            . "PinnedScopeVersion=1`n`n"
            . "[Workspace:workspace-a]`n"
            . "Name=当前工作区`n"
            . "SourceOrder=source-files,source-launcher,source-offline`n"
            . "UnknownWorkspace=保留`n`n"
            . "[Workspace:workspace-b]`n"
            . "Name=其他工作区`n"
            . "SourceOrder=source-other`n`n"
            . "[WorkspacePinned:workspace-a]`n"
            . "Path001=" sharedPath "\固定.txt`n`n"
            . "[WorkspacePinned:workspace-b]`n`n"
            . "[Sources]`n"
            . "Order=`n`n"
            . "[Source:source-files]`n"
            . "WorkspaceId=workspace-a`n"
            . "Name=资料`n"
            . "Path=" sharedPath "`n"
            . "Mode=Files`n"
            . "UnknownSource=随来源删除`n`n"
            . "[SourceMetadata:source-files]`n"
            . "ProviderNote=随来源删除`n`n"
            . "[Source:source-launcher]`n"
            . "WorkspaceId=workspace-a`n"
            . "Name=启动器`n"
            . "Path=Z:\离线启动器`n"
            . "Mode=Launcher`n`n"
            . "[Source:source-offline]`n"
            . "WorkspaceId=workspace-a`n"
            . "Name=离线`n"
            . "Path=Z:\离线来源`n"
            . "Mode=Files`n`n"
            . "[Source:source-other]`n"
            . "WorkspaceId=workspace-b`n"
            . "Name=其他资料`n"
            . "Path=" sharedPath "`n"
            . "Mode=Files`n`n"
            . "; <PopDrop:area 4>`n"
            . "[OpenApps]`n"
            . "Order=`n`n"
            . "; <PopDrop:area 5>`n"
            . "[TransferFavorites]`n"
            . "Path001=" sharedPath "`n`n"
            . "[RecentTargets]`n"
            . "Path001=" sharedPath "`n`n"
            . "; <PopDrop:area 6>`n"
            . "[ExcludedFolderNames]`n"
            . "Name001=.git`n`n"
            . "[SourceIgnore:source-files]`n"
            . "PatternCount=1`n"
            . "Pattern001=*.tmp`n`n"
            . "[SourceExclude:source-files]`n"
            . "Path001=build`n`n"
            . "[SourceAllow:source-files]`n"
            . "Path001=.git`n`n"
            . "[TextSourcePinned:source-files]`n"
            . "File001=" sharedPath "\常用.md`n"
        DirCreate(testRoot)
        FileAppend(testConfig, testPath, "UTF-16")
        ConfigPath := testPath

        result := {Removed: false}
        AtomicConfigEdit(WriteSourceRemovalConfig.Bind(
            "workspace-a", "source-files", result))
        AssertSelfTest(result.Removed
            && result.SourceName = "资料"
            && PathsEqual(result.SourcePath, sharedPath),
            "原子移除普通 Files 来源")
        doc := OpenPopDropConfig(testPath)
        AssertSelfTest(doc.GetValue(
            "Workspace:workspace-a", "SourceOrder", "")
            = "source-launcher,source-offline",
            "移除后 SourceOrder 保持正确顺序")
        for section in SourceOwnedConfigSections("source-files")
            AssertSelfTest(!ValueInArray(
                section, doc.GetSectionNames()),
                "删除来源专属配置节 " section)
        AssertSelfTest(!ValueInArray(
            "SourceMetadata:source-files", doc.GetSectionNames()),
            "删除明确归属于 SourceId 的扩展配置节")
        AssertSelfTest(doc.GetValue(
            "Workspace:workspace-b", "SourceOrder", "")
            = "source-other"
            && doc.GetValue("Source:source-other", "Path", "")
                = sharedPath,
            "其他工作区同路径来源不受影响")
        AssertSelfTest(doc.GetValue(
            "WorkspacePinned:workspace-a", "Path001", "") != ""
            && doc.GetValue("RecentTargets", "Path001", "") = sharedPath
            && doc.GetValue("TransferFavorites", "Path001", "")
                = sharedPath,
            "固定项、最近记录和复制移动目标保持不变")
        AssertSelfTest(doc.GetValue(
            "Folders", "兼容快照", "") = sharedPath,
            "v0.8 兼容快照保持不变")

        beforeFailure := FileRead(testPath, "RAW")
        failed := false
        try AtomicConfigEdit(FailSourceRemovalTransaction)
        catch
            failed := true
        afterFailure := FileRead(testPath, "RAW")
        AssertSelfTest(failed
            && BuffersEqual(beforeFailure, afterFailure),
            "移除事务失败时活动配置字节级不变")

        launcherResult := {Removed: false}
        AtomicConfigEdit(WriteSourceRemovalConfig.Bind(
            "workspace-a", "source-launcher", launcherResult))
        offlineResult := {Removed: false}
        AtomicConfigEdit(WriteSourceRemovalConfig.Bind(
            "workspace-a", "source-offline", offlineResult))
        doc := OpenPopDropConfig(testPath)
        AssertSelfTest(launcherResult.Removed
            && offlineResult.Removed
            && doc.GetValue(
                "Workspace:workspace-a", "SourceOrder", "") = "",
            "Launcher、离线来源和最后一个来源均可安全移除")

        raw := FileRead(testPath, "RAW")
        text := FileRead(testPath, "UTF-16")
        AssertSelfTest(NumGet(raw, 0, "UShort") = 0xFEFF
            && InStr(text, "`r`n")
            && !RegExMatch(text, "(?<!\r)\n"),
            "移除来源保持 UTF-16LE BOM 和 CRLF")
        AssertSelfTest(InStr(text, "; 来源管理保留注释")
            && InStr(text, "UnknownGeneral=保留")
            && InStr(text, "UnknownWorkspace=保留"),
            "移除来源保留人工注释和无关未知键")
        Loop 6
            AssertSelfTest(InStr(text,
                "; <PopDrop:area " A_Index ">"),
                "移除来源保留布局锚点 " A_Index)
    } finally {
        ConfigPath := hadConfigPath ? previousConfigPath : ""
        try DirDelete(testRoot, true)
    }
}

FailSourceRemovalTransaction(tempPath) {
    doc := OpenPopDropConfig(tempPath)
    doc.SetValue("Workspace:workspace-a",
        "SourceOrder", "source-partial", 3)
    doc.DeleteSection("Source:source-launcher")
    doc.Save()
    throw Error("self-test injected source removal failure")
}

RunOpenAppActionSelfTests() {
    global ACTION_COMMAND_LINE_LIMIT
    testRoot := A_Temp "\PopDrop-action-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint")
        . "-" A_TickCount
    try {
        firstDir := testRoot "\空 格 & (一)"
        secondDir := testRoot "\第二处"
        DirCreate(firstDir)
        DirCreate(secondDir)
        first := firstDir "\右击项.TAR.GZ"
        second := firstDir "\另一个 资料.tar.gz"
        mismatch := firstDir "\不匹配.txt"
        cross := secondDir "\跨目录.tar.gz"
        folder := firstDir "\文件夹"
        executable := testRoot "\tool.exe"
        for path in [first, second, mismatch, cross, executable]
            FileAppend("test", path, "UTF-8")
        DirCreate(folder)
        action := {
            Id: "archive", Name: "压缩测试",
            Executable: executable,
            TargetTypes: "Files", ExecutionMode: "Batch",
            Extensions: [".tar.gz"], RequireCommonFolder: false,
            WorkingDirectoryMode: "ProgramDirectory",
            WorkingDirectory: "", Confirm: false, Enabled: true,
            Args: ["a", "{items}", "-o{folder}\{stem}"],
            Valid: true, ValidationError: ""
        }
        app := {
            Id: "tool", Path: executable, Name: "工具",
            Icon: executable, Extensions: [], Enabled: true,
            ShowInOpenMenu: false, Actions: [action]
        }
        AssertSelfTest(IsOpenAppActionApplicable(
            app, action, [first, second], first),
            "工具动作同目录多文件全部匹配")
        AssertSelfTest(!IsOpenAppActionApplicable(
            app, action, [first, mismatch], first),
            "工具动作任一文件扩展名不匹配即隐藏")
        action.RequireCommonFolder := true
        AssertSelfTest(!IsOpenAppActionApplicable(
            app, action, [first, cross], first),
            "工具动作跨目录共同文件夹限制")
        action.RequireCommonFolder := false
        action.TargetTypes := "Both"
        action.Extensions := []
        AssertSelfTest(IsOpenAppActionApplicable(
            app, action, [first, folder], first),
            "工具动作文件与文件夹混合选择")
        action.TargetTypes := "Files"
        action.Extensions := [".tar.gz"]
        rendered := RenderOpenAppAction(
            app, action, [first, second], first)
        AssertSelfTest(rendered.Valid && rendered.Args.Length = 4
            && rendered.Args[2] = first && rendered.Args[3] = second
            && rendered.Args[4] = "-o" firstDir "\右击项.TAR",
            "{items} 多参数展开和右击项标量变量")
        variables := BuildOpenAppActionVariables(
            first, 2, 5, "20260726153045")
        AssertSelfTest(variables.Folder = firstDir
            && variables.Parent = testRoot
            && variables.Ext = "gz"
            && variables.Date = "20260726"
            && variables.Time = "153045"
            && variables.DateTime = "20260726_153045"
            && variables.Index = 2 && variables.Count = 5
            && variables.Size != "",
            "folder、parent、日期时间、序号、总数和大小变量")
        action.ExecutionMode := "PerItem"
        action.Args := ["{item}", "{index}", "{count}",
            "{folder}", "{parent}", "{ext}"]
        rendered := RenderOpenAppAction(
            app, action, [first, cross], first)
        AssertSelfTest(rendered.Valid && rendered.Commands.Length = 2
            && rendered.Commands[1].Args[1] = first
            && rendered.Commands[2].Args[1] = cross
            && rendered.Commands[2].Args[2] = "2"
            && rendered.Commands[2].Args[3] = "2"
            && rendered.Commands[2].Args[4] = secondDir
            && rendered.Commands[2].Args[5] = testRoot,
            "逐个模式跨目录生成独立命令并使用当前项目变量")
        action.ExecutionMode := "Batch"
        action.Args := [RepeatText("长", ACTION_COMMAND_LINE_LIMIT)]
        rendered := RenderOpenAppAction(app, action, [first], first)
        AssertSelfTest(!rendered.Valid
            && InStr(rendered.Error, "命令行"),
            "工具动作超长命令行拒绝执行")
    } finally {
        try DirDelete(testRoot, true)
    }
}

RunNoiseFilterSelfTests() {
    global GlobalNoiseFilter
    global NOISE_FILTER_INHERIT, NOISE_FILTER_ENABLED, NOISE_FILTER_DISABLED
    global SCOPE_FILES_ONLY, SORT_NAME_ASC, FOLDER_TIME_MODIFIED
    compiled := CompileIgnorePatterns(["*.myapp-lock", "__temp__?",
        "*.MYAPP-LOCK", "file[1].*", ""], "self-test")
    AssertSelfTest(compiled.Texts.Length = 3, "忽略规则去空行和去重")
    AssertSelfTest(MatchesCompiledIgnorePattern("STATE.MYAPP-LOCK", compiled.Patterns),
        "星号规则大小写不敏感")
    AssertSelfTest(MatchesCompiledIgnorePattern("__temp__中", compiled.Patterns)
        && !MatchesCompiledIgnorePattern("__temp__两个", compiled.Patterns),
        "问号规则匹配一个 Unicode 字符")
    AssertSelfTest(MatchesCompiledIgnorePattern("file[1].txt", compiled.Patterns),
        "正则特殊字符先转义")
    AssertSelfTest(HasDangerousIgnorePattern(["*"])
        && HasDangerousIgnorePattern(["*.*"]), "过宽规则警告")

    noise := {Enabled: true, HideHidden: true, HideSystem: true,
        HideTemporary: true, HideIncompleteDownloads: true,
        CustomPatterns: [], SourceCustomPatterns: []}
    names := Map()
    for name in ["客户.accdb", "客户.laccdb", "孤立.laccdb",
        "旧库.mdb", "旧库.ldb", "设计图.dwg", "设计图.dwl",
        "设计图.dwl2", "孤立.dwl"]
        names[StrLower(name)] := true
    AssertSelfTest(!ShouldIncludeEntry("C:\x\~$报告.docx", "~$报告.docx",
        "A", noise, names).Include, "Office/WPS 锁定文件隐藏")
    AssertSelfTest(ShouldIncludeEntry("C:\x\~说明.txt", "~说明.txt",
        "A", noise, names).Include, "普通波浪号文件显示")
    AssertSelfTest(!ShouldIncludeEntry("C:\x\.~lock.报告.odt#",
        ".~lock.报告.odt#", "A", noise, names).Include,
        "LibreOffice 锁定文件隐藏")
    for metadata in ["desktop.ini", "Thumbs.db", "ehthumbs.db", ".DS_Store"]
        AssertSelfTest(!ShouldIncludeEntry("C:\x\" metadata, metadata,
            "A", noise, names).Include, "目录元数据隐藏：" metadata)
    AssertSelfTest(!ShouldIncludeEntry("C:\x\客户.laccdb", "客户.laccdb",
        "A", noise, names).Include, "Access 关联文件隐藏")
    AssertSelfTest(ShouldIncludeEntry("C:\x\孤立.laccdb", "孤立.laccdb",
        "A", noise, names).Include, "孤立 Access 文件显示")
    AssertSelfTest(!ShouldIncludeEntry("C:\x\旧库.ldb", "旧库.ldb",
        "A", noise, names).Include, "MDB 关联 LDB 隐藏")
    AssertSelfTest(!ShouldIncludeEntry("C:\x\设计图.dwl2", "设计图.dwl2",
        "A", noise, names).Include, "AutoCAD 关联文件隐藏")
    AssertSelfTest(ShouldIncludeEntry("C:\x\孤立.dwl", "孤立.dwl",
        "A", noise, names).Include, "孤立 AutoCAD 文件显示")
    for recovery in ["设计图.bak", "设计图.sv$", "设计图.ac$", "任意.tmp"]
        AssertSelfTest(ShouldIncludeEntry("C:\x\" recovery, recovery,
            "A", noise, names).Include, "恢复文件默认显示：" recovery)
    AssertSelfTest(!ShouldIncludeEntry("C:\x\隐藏.txt", "隐藏.txt",
        "HA", noise, names).Include, "Hidden 属性过滤")
    AssertSelfTest(!ShouldIncludeEntry("C:\x\系统.txt", "系统.txt",
        "SA", noise, names).Include, "System 属性过滤")
    AssertSelfTest(!ShouldIncludeEntry("C:\x\临时.txt", "临时.txt",
        "TA", noise, names).Include, "Temporary 属性默认隐藏")
    AssertSelfTest(ShouldIncludeEntry("C:\x\属性未知.txt", "属性未知.txt",
        "", noise, names).Include, "属性失败时显示")
    for download in ["a.crdownload", "a.part", "a.download",
        "a.opdownload", "a.partial", "a.aria2", "a.td", "a.td.cfg",
        "a.xltd", "a.bt", "a.bc!", "a.!ut", "a.!qB"]
        AssertSelfTest(!ShouldIncludeEntry("C:\x\" download, download,
            "A", noise, names).Include, "未完成下载默认隐藏：" download)
    AssertSelfTest(ShouldIncludeEntry("C:\x\正常.torrent", "正常.torrent",
        "A", noise, names).Include, "torrent 元数据不是未完成下载")
    pinned := BuildPathSet(["C:\x\~$固定.docx"])
    AssertSelfTest(ShouldIncludeEntry("C:\x\~$固定.docx", "~$固定.docx",
        "HS", noise, names, pinned).Include, "固定项目优先")

    GlobalNoiseFilter := {Enabled: true, HideHidden: true, HideSystem: true,
        HideTemporary: true, HideIncompleteDownloads: true,
        CustomPatterns: [], CustomPatternTexts: [], PatternErrors: []}
    AssertSelfTest(ResolveNoiseFilterForSource(NOISE_FILTER_INHERIT, []).Enabled,
        "全局开启加来源继承")
    GlobalNoiseFilter.Enabled := false
    AssertSelfTest(ResolveNoiseFilterForSource(NOISE_FILTER_ENABLED, []).Enabled,
        "全局关闭加来源启用")
    GlobalNoiseFilter.Enabled := true
    AssertSelfTest(!ResolveNoiseFilterForSource(NOISE_FILTER_DISABLED, []).Enabled,
        "全局开启加来源禁用")

    testDir := A_Temp "\PopDrop-noise-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint") . "-" A_TickCount
    try {
        DirCreate(testDir)
        for fileName in ["~$报告.docx", "报告.docx", ".~lock.报告.odt#",
            "desktop.ini", "Thumbs.db", ".DS_Store", "客户.accdb",
            "客户.laccdb", "孤立.laccdb", "设计图.dwg", "设计图.dwl",
            "设计图.dwl2", "孤立.dwl", "设计图.bak", "设计图.sv$"]
            FileAppend("test", testDir "\" fileName, "UTF-8")
        childDir := testDir "\子目录"
        DirCreate(childDir)
        normalPath := childDir "\正常.txt"
        noisePath := childDir "\~$较新.docx"
        FileAppend("normal", normalPath, "UTF-8")
        FileAppend("noise", noisePath, "UTF-8")
        FileSetTime("20240101000000", normalPath, "M")
        FileSetTime("20250101000000", noisePath, "M")
        latestDiag := {Count: 0, Items: [], Seen: Map()}
        latest := GetLatestDescendantFileTime(childDir,
            {Mode: "All", Extensions: []}, [], [], [], noise, Map(),
            "中文测试来源", latestDiag)
        AssertSelfTest(latest = FileGetTime(normalPath, "M"),
            "隐藏文件不参与文件夹最新内容时间")
        diagnostics := {Count: 0, Items: [], Seen: Map()}
        files := GetSortedItems(testDir, 0, SCOPE_FILES_ONLY, SORT_NAME_ASC,
            {Mode: "All", Extensions: []}, FOLDER_TIME_MODIFIED,
            [], [], [], noise, Map(), "中文测试来源", diagnostics)
        for hiddenName in ["~$报告.docx", ".~lock.报告.odt#", "desktop.ini",
            "Thumbs.db", ".DS_Store", "客户.laccdb", "设计图.dwl", "设计图.dwl2"]
            AssertSelfTest(!ScanResultHasName(files, hiddenName), "扫描隐藏：" hiddenName)
        for visibleName in ["报告.docx", "孤立.laccdb", "孤立.dwl",
            "设计图.bak", "设计图.sv$"]
            AssertSelfTest(ScanResultHasName(files, visibleName), "扫描保留：" visibleName)
        AssertSelfTest(diagnostics.Count = 8, "隐藏诊断计数")
    } finally {
        try DirDelete(testDir, true)
    }
}

ScanResultHasName(files, targetName) {
    for file in files {
        if StrLower(file.Name) = StrLower(targetName)
            return true
    }
    return false
}

RunConfigDocumentSelfTests() {
    testPath := A_Temp "\PopDrop-config-self-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint")
        . "-" A_TickCount ".ini"
    try FileDelete(testPath)
    testConfig :=
    (
    "; <PopDrop:area 1>`n"
    "[General]`n"
    "ConfigVersion=11`n"
    "; 人工注释必须保留`n"
    "CustomValue=a=b`n"
    "; <PopDrop:area 2>`n"
    "; [Folder:这里只是注释示例]`n"
    "; <PopDrop:area 3>`n"
    "[Sources]`n"
    "Order=`n"
    "; <PopDrop:area 4>`n"
    "[OpenApps]`n"
    "Order=`n"
    "; <PopDrop:area 5>`n"
    "[TransferFavorites]`n"
    "; <PopDrop:area 6>`n"
    "[ExcludedFolderNames]`n"
    "Name001=.git`n"
    "[PinnedFiles]`n"
    "File001=旧值`n"
    )
    FileAppend(testConfig, testPath, "UTF-16")
    try {
        doc := OpenPopDropConfig(testPath)
        AssertSelfTest(doc.Dirty, "错位配置节应触发布局修复")
        WritePinnedPathsToDocument(doc, "PinnedFiles", [
            "C:\Temp\$1=a.txt",
            "D:\中文\文件.txt"
        ], 2)
        doc.SetValue("NoiseFilter", "Enabled", "1", 1)
        doc.SetValue("NoiseFilter", "UnknownNoiseOption", "保留", 1)
        EnsureNoiseFilterConfigComments(doc)
        doc.ReplaceSection("SourceIgnore:test", [
            {Key: "PatternCount", Value: "1"},
            {Key: "Pattern001", Value: "*.lock-marker"}
        ], 6)
        doc.ReplaceKnownKeys("Workspaces", [
            {Key: "Order", Value: "workspace-test"},
            {Key: "Active", Value: "workspace-test"},
            {Key: "PinnedScopeVersion", Value: "1"}
        ], ["Order", "Active", "PinnedScopeVersion"], 3)
        doc.ReplaceKnownKeys("Workspace:workspace-test", [
            {Key: "Name", Value: "测试工作区"},
            {Key: "SourceOrder", Value: "source-test"}
        ], ["Name", "SourceOrder"], 3)
        WritePinnedPathsToDocument(doc,
            "WorkspacePinned:workspace-test",
            ["C:\Temp\固定.txt"], 3)
        doc.ReplaceKnownKeys("Source:source-test", [
            {Key: "WorkspaceId", Value: "workspace-test"},
            {Key: "Name", Value: "测试来源"},
            {Key: "Path", Value: "C:\Temp"}
        ], ["WorkspaceId", "Name", "Path"], 3)
        testAction := {
            Id: "extract", Name: "解压测试",
            Executable: "C:\Tools\7z.exe",
            TargetTypes: "Files", ExecutionMode: "PerItem",
            Extensions: [".tar.gz", ".zip"],
            RequireCommonFolder: true,
            WorkingDirectoryMode: "Folder",
            WorkingDirectory: "", Confirm: false, Enabled: true,
            Args: ["x", "{item}", "-o{folder}\{stem}"],
            Valid: true, ValidationError: ""
        }
        testApp := {
            Id: "7z", Path: "C:\Tools\7zFM.exe",
            Name: "7-Zip", Icon: "C:\Tools\7zFM.exe",
            Extensions: [".zip"], Enabled: true,
            ShowInOpenMenu: true, Actions: [testAction]
        }
        doc.SetValue("OpenAppAction:7z:extract",
            "UnknownActionOption", "保留", 4)
        WriteOpenAppsToDocument(doc, [testApp])
        doc.Save()

        raw := FileRead(testPath, "RAW")
        AssertSelfTest(NumGet(raw, 0, "UShort") = 0xFEFF
            && NumGet(raw, 2, "UShort") != 0xFEFF,
            "UTF-16LE 只能有一个 BOM")
        text := FileRead(testPath, "UTF-16")
        AssertSelfTest(InStr(text, "; 人工注释必须保留"),
            "保留人工注释")
        AssertSelfTest(InStr(text, "; [Folder:这里只是注释示例]"),
            "注释节头不能被当成真实配置节")
        AssertSelfTest(InStr(text, "File001=C:\Temp\$1=a.txt"),
            "配置值中的美元符号和等号必须原样保留")
        AssertSelfTest(InStr(text, "`r`n") && !RegExMatch(text, "(?<!\r)\n"),
            "写回统一使用 CRLF")
        area2 := InStr(text, "; <PopDrop:area 2>")
        pinned := InStr(text, "[PinnedFiles]")
        area3 := InStr(text, "; <PopDrop:area 3>")
        AssertSelfTest(area2 < pinned && pinned < area3,
            "错位节必须回到指定区域")
        area1 := InStr(text, "; <PopDrop:area 1>")
        noiseSection := InStr(text, "[NoiseFilter]")
        AssertSelfTest(area1 < noiseSection && noiseSection < area2,
            "NoiseFilter 配置节位于全局区域")
        area6 := InStr(text, "; <PopDrop:area 6>")
        sourceIgnore := InStr(text, "[SourceIgnore:test]")
        AssertSelfTest(area6 < sourceIgnore,
            "来源附加规则配置节位于扫描规则区域")
        workspaces := InStr(text, "[Workspaces]")
        workspace := InStr(text, "[Workspace:workspace-test]")
        workspacePinned := InStr(text,
            "[WorkspacePinned:workspace-test]")
        source := InStr(text, "[Source:source-test]")
        sources := InStr(text, "[Sources]")
        AssertSelfTest(area3 < workspaces && workspaces < workspace
            && workspace < workspacePinned
            && workspacePinned < sources && sources < source,
            "工作区、固定项和来源稳定 ID 节位于第三区并按固定顺序排列")
        AssertSelfTest(InStr(text, "PinnedScopeVersion=1")
            && InStr(text, "File001=C:\Temp\固定.txt",
                false, workspacePinned),
            "工作区固定项和迁移标记写入")
        AssertSelfTest(InStr(text, "UnknownNoiseOption=保留"),
            "噪音过滤节未知配置项保留")
        actionSection := InStr(text, "[OpenAppAction:7z:extract]")
        openAppSection := InStr(text, "[OpenApp:7z]")
        area4 := InStr(text, "; <PopDrop:area 4>")
        area5 := InStr(text, "; <PopDrop:area 5>")
        AssertSelfTest(area4 < openAppSection
            && openAppSection < actionSection && actionSection < area5,
            "应用动作位于第四区且排在所属应用之后")
        AssertSelfTest(InStr(text, "ArgCount=3", false, actionSection)
            && InStr(text, "Arg002={item}", false, actionSection)
            && InStr(text, "ExecutionMode=PerItem", false, actionSection)
            && InStr(text, "RequireCommonFolder=1", false, actionSection)
            && InStr(text, "WorkingDirectoryMode=Folder",
                false, actionSection)
            && !InStr(text, "SelectionMode=", false, actionSection)
            && !InStr(text, "RequireCommonParent=", false, actionSection),
            "动作参数按 ArgCount 与 ArgNNN 有序写入")
        AssertSelfTest(InStr(text, "UnknownActionOption=保留"),
            "动作节未知配置项保留")
        AssertSelfTest(InStr(text, "; HideHidden：是否排除具有 Hidden 属性的文件。")
            && InStr(text, "; CustomPatternCount：下方 CustomPatternNNN"),
            "噪音过滤配置项说明写入且可诊断")
    } finally {
        try FileDelete(testPath)
    }
}

RunForegroundFileSelfTests() {
    AssertSelfTest(ForegroundProcessIsWps("wpsoffice.exe")
        && ForegroundProcessIsWps("WPSOFFICE.EXE")
        && !ForegroundProcessIsWps("winword.exe"),
        "前台文件：WPS 365 集成宿主进程分类")
    wps365Specs := ForegroundOfficeSpecs("wpsoffice.exe")
    AssertSelfTest(wps365Specs.Length = 3
        && wps365Specs[1][1] = "KWPS.Application"
        && wps365Specs[2][1] = "KET.Application"
        && wps365Specs[3][1] = "KWPP.Application",
        "前台文件：WPS 365 依次查询文字、表格、演示对象模型")
    AssertSelfTest(ForegroundExtractTitleFileName(
        "● notes.md - project - Visual Studio Code") = "notes.md",
        "前台文件：VS Code 标题提取文件名")
    AssertSelfTest(ForegroundExtractTitleFileName(
        "report.docx [只读] - Word") = "report.docx",
        "前台文件：Word 只读标题提取文件名")
    AssertSelfTest(ForegroundExtractTitleFileName(
        "photo.psd @ 66.7% (RGB/8#)") = "photo.psd",
        "前台文件：Photoshop 缩放后缀")
    AssertSelfTest(ForegroundExtractTitleFileName(
        "AutoCAD 2024 - [drawing1.dwg]") = "drawing1.dwg",
        "前台文件：方括号包裹的文件名")
    AssertSelfTest(ForegroundExtractTitleFileName("Google Chrome") = "",
        "前台文件：无文件名标题")
    AssertSelfTest(!ForegroundSegmentLooksLikeFileName("Visual Studio Code"),
        "前台文件：普通标题段不是文件名")
    AssertSelfTest(ForegroundDecodeFileUrl(
        "file:///C:/Users/a/%E6%96%87%E6%A1%A3%201.txt")
        = "C:\Users\a\文档 1.txt",
        "前台文件：file URL 按 UTF-8 解码")
    AssertSelfTest(ForegroundDecodeFileUrl("file://server/share/x.pdf")
        = "\\server\share\x.pdf", "前台文件：UNC file URL")
    AssertSelfTest(ForegroundNormalizeCandidatePath("C:/dir/a.pdf")
        = "C:\dir\a.pdf", "前台文件：正斜杠路径规范化")
    AssertSelfTest(ForegroundStripExtendedPrefix(
        "\\?\UNC\server\share\a.txt") = "\\server\share\a.txt",
        "前台文件：去除 UNC 扩展前缀")
    AssertSelfTest(ForegroundQuoteArgument("C:\a b\") = '"C:\a b\\"',
        "前台文件：带尾部反斜杠的参数转义")
    AssertSelfTest(ForegroundQuoteArgument('say "hi"')
        = '"say \"hi\""', "前台文件：带引号的参数转义")
    record := ParseForegroundFileResult(SerializeForegroundFileResult(
        ForegroundFileResultRecord("ok", "C:\a=b.txt", "office-com",
            "winword.exe", "a=b.txt - Word", "", "office=hit")))
    AssertSelfTest(record.Path = "C:\a=b.txt" && record.Status = "ok"
        && record.Trace = "office=hit", "前台文件：结果记录往返")

    foregroundTestRoot := A_Temp "\PopDrop-fg-selftest-" A_TickCount
    foregroundTestPath := foregroundTestRoot "\WPS 路径 测试.docx"
    try {
        DirCreate(foregroundTestRoot)
        FileAppend("test", foregroundTestPath, "UTF-8-RAW")
        commandPaths := ForegroundFilePathsFromCommandLine(
            ForegroundQuoteArgument("C:\Program Files\WPS Office\wps.exe")
            . " " ForegroundQuoteArgument(foregroundTestPath))
        AssertSelfTest(commandPaths.Length = 1
            && commandPaths[1] = foregroundTestPath,
            "前台文件：WPS 命令行保留带空格中文路径")

        recentCandidates := []
        recentSeen := Map()
        recentSegments := ForegroundTitleSegments(
            "WPS 路径 测试.docx - WPS Office")
        ForegroundCollectWpsRecentValuePaths(
            "time=1;path=" foregroundTestPath ";pin=0",
            recentSegments, recentCandidates, recentSeen)
        AssertSelfTest(recentCandidates.Length = 1
            && recentCandidates[1] = foregroundTestPath,
            "前台文件：WPS MRU 装饰值提取完整路径")
    } finally {
        try DirDelete(foregroundTestRoot, 1)
    }
}

AssertSelfTest(condition, name) {
    if !condition
        throw Error("测试失败：" name)
}

; T05：行为接缝是指针释放后的默认打开请求，而非私有分支调用次数。
; 真实 Windows 消息的到达顺序及 Shell 关联启动仍须单独验收。
RunFileOpenSelfTests() {
    global FileView, RecentView, ItemPaths, RecentItemPaths, ItemOpenContexts
    global ItemKinds, ActiveWorkspaceId, GlobalOpenFileMode, LastValidFolderSettings
    global FilePointerGesture, FilePointerPreviousClick, FilePointerGestureSerial
    global Workspaces, PanelRenderInProgress
    global LastPointerActivationKey, LastPointerActivationTick
    old := {FileView: FileView, RecentView: RecentView, ItemPaths: ItemPaths,
        RecentItemPaths: RecentItemPaths, Contexts: ItemOpenContexts,
        Kinds: ItemKinds, Workspace: ActiveWorkspaceId, Mode: GlobalOpenFileMode,
        Sources: LastValidFolderSettings, Gesture: FilePointerGesture,
        Previous: FilePointerPreviousClick, Serial: FilePointerGestureSerial,
        Workspaces: Workspaces, Rendering: PanelRenderInProgress,
        ActivationKey: LastPointerActivationKey, ActivationTick: LastPointerActivationTick}
    guiObj := Gui("+ToolWindow", "PopDrop 文件打开自测")
    fixture := A_Temp "\PopDrop-T05-" DllCall("kernel32\GetCurrentProcessId", "uint")
        . "-" A_TickCount
    first := fixture "\普通 文件.md"
    second := fixture "\另一文件.txt"
    requests := []
    launch := (path) => requests.Push(path)
    previousCritical := A_IsCritical
    Critical("On")
    try {
        DirCreate(fixture)
        FileAppend("fixture", first, "UTF-8")
        FileAppend("fixture", second, "UTF-8")
        FileView := guiObj.AddListView("w300 h120 Report", ["文件"])
        RecentView := guiObj.AddListView("w300 h120 Report -Multi", ["文件"])
        FileView.Add("", "普通 文件.md")
        FileView.Add("", "另一文件.txt")
        RecentView.Add("", "另一文件.txt")
        ItemPaths := Map(1, first, 2, second)
        RecentItemPaths := Map(1, second)
        ItemOpenContexts := Map(1, {Area: "Pinned"},
            2, {Area: "Source", SourceId: "t05-source"})
        ItemKinds := Map(1, "File", 2, "File")
        ActiveWorkspaceId := "t05-files"
        Workspaces := [{Id: ActiveWorkspaceId, Type: "Files"}]
        PanelRenderInProgress := false
        GlobalOpenFileMode := "DoubleClick"
        LastValidFolderSettings := [{SourceId: "t05-source", OpenFileMode: "SingleClick"}]
        FilePointerGesture := 0
        FilePointerPreviousClick := 0
        LastPointerActivationKey := ""
        LastPointerActivationTick := 0

        ; 一次完整双击、重复释放、以及新的一次双击的正确路径及请求数。
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        AssertSelfTest(requests.Length = 0, "双击模式的首次释放不打开文件")
        FileOpenSelfTestPress(FileView, 1, true, 0, launch)
        AssertSelfTest(requests.Length = 1 && requests[1] = first,
            "合法双击恰好打开被点击的文件")
        ProcessFilePointerRelease(FileView, 1, 0, launch)
        AssertSelfTest(requests.Length = 1, "同一释放的重复通知不能再次提交")
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        FileOpenSelfTestPress(FileView, 1, true, 0, launch)
        AssertSelfTest(requests.Length = 2 && requests[2] = first,
            "下一次独立双击仍然可以打开同一文件")

        ; 来源覆盖全局，固定项和 Recent 使用全局。
        FileOpenSelfTestPress(FileView, 2, false, 0, launch)
        AssertSelfTest(requests.Length = 3 && requests[3] = second,
            "来源 SingleClick 覆盖全局 DoubleClick")
        FileOpenSelfTestPress(FileView, 2, true, 0, launch)
        AssertSelfTest(requests.Length = 3, "来源单击后的双击不重复打开")
        FileOpenSelfTestPress(RecentView, 1, false, 0, launch)
        FileOpenSelfTestPress(RecentView, 1, true, 0, launch)
        AssertSelfTest(requests.Length = 4 && requests[4] = second,
            "最近文件采用全局双击模式")
        GlobalOpenFileMode := "SingleClick"
        LastValidFolderSettings[1].OpenFileMode := "DoubleClick"
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        FileOpenSelfTestPress(FileView, 1, true, 0, launch)
        AssertSelfTest(requests.Length = 5 && requests[5] = first,
            "固定项采用全局单击模式且无重复")
        FileOpenSelfTestPress(FileView, 2, false, 0, launch)
        AssertSelfTest(requests.Length = 5, "来源 DoubleClick 覆盖全局 SingleClick")
        FileOpenSelfTestPress(FileView, 2, true, 0, launch)
        AssertSelfTest(requests.Length = 6 && requests[6] = second,
            "来源双击请求路径正确")
        FileOpenSelfTestPress(RecentView, 1, false, 0, launch)
        FileOpenSelfTestPress(RecentView, 1, true, 0, launch)
        AssertSelfTest(requests.Length = 7 && requests[7] = second,
            "最近文件采用全局单击模式且无重复")

        ; 过期身份、不合法修饰键、拖拽及取消都不得提交。
        GlobalOpenFileMode := "DoubleClick"
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        oldMap := ItemPaths
        ItemPaths := Map(1, second, 2, first)
        FileOpenSelfTestPress(FileView, 1, true, 0, launch)
        AssertSelfTest(requests.Length = 7, "重建后同一行号不能打开其他文件")
        ItemPaths := oldMap
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        FileOpenSelfTestPress(FileView, 2, true, 0, launch)
        AssertSelfTest(requests.Length = 7, "相邻不同行不能组合为文件双击")
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        FileOpenSelfTestPress(FileView, 1, true, 1, launch)
        AssertSelfTest(requests.Length = 7, "Ctrl 文件双击不提交")
        for mask in [2, 4, 8, 3] {
            FileOpenSelfTestPress(FileView, 1, false, mask, launch)
            FileOpenSelfTestPress(FileView, 1, true, mask, launch)
        }
        AssertSelfTest(requests.Length = 7, "Shift/Alt/Win 或组合修饰键不提交")
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        FileOpenSelfTestPress(FileView, 1, true, 0, launch, true)
        AssertSelfTest(requests.Length = 7, "跨越拖拽阈值的第二次按压不提交")
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        CancelFilePointerGesture()
        FileOpenSelfTestPress(FileView, 1, true, 0, launch)
        AssertSelfTest(requests.Length = 7, "被取消的首次点击不能组成双击")
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        FileOpenSelfTestPress(FileView, 1, true, 0, launch)
        AssertSelfTest(requests.Length = 8 && requests[8] = first,
            "取消或拖拽后新的合法双击正常")

        FileOpenSelfTestPress(RecentView, 1, false, 0, launch)
        ActiveWorkspaceId := "t05-other"
        FileOpenSelfTestPress(RecentView, 1, true, 0, launch)
        AssertSelfTest(requests.Length = 8, "共享 Recent HWND 的旧工作区输入不得激活")
        ActiveWorkspaceId := "t05-files"
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        target := CaptureFilePointerTarget(FileView, 1)
        FilePointerGesture := NewFilePointerGesture(target, ++FilePointerGestureSerial,
            0, 0, true, 0, [], MainHotkeyClock(), FilePointerPreviousClick)
        ItemPaths := Map(1, second, 2, first)
        ProcessFilePointerRelease(FileView, 1, 0, launch)
        AssertSelfTest(requests.Length = 8, "第二击按下后的重建不得打开替换行")
        ItemPaths := oldMap
        FileOpenSelfTestPress(FileView, 1, false, 0, launch)
        FileOpenSelfTestPress(FileView, 1, true, 0, launch)
        AssertSelfTest(requests.Length = 9 && requests[9] = first,
            "映射变化后可重新合法打开")
    } finally {
        SetTimer(UpdateSelectionStatus, 0)
        FileView := old.FileView
        RecentView := old.RecentView
        ItemPaths := old.ItemPaths
        RecentItemPaths := old.RecentItemPaths
        ItemOpenContexts := old.Contexts
        ItemKinds := old.Kinds
        ActiveWorkspaceId := old.Workspace
        Workspaces := old.Workspaces
        GlobalOpenFileMode := old.Mode
        LastValidFolderSettings := old.Sources
        FilePointerGesture := old.Gesture
        FilePointerPreviousClick := old.Previous
        FilePointerGestureSerial := old.Serial
        PanelRenderInProgress := old.Rendering
        LastPointerActivationKey := old.ActivationKey
        LastPointerActivationTick := old.ActivationTick
        try guiObj.Destroy()
        try DirDelete(fixture, true)
        Critical(previousCritical)
    }
}

FileOpenSelfTestPress(list, row, doubleClick, modifiers, launch, dragging := false) {
    global FilePointerGesture, FilePointerPreviousClick, FilePointerGestureSerial
    target := CaptureFilePointerTarget(list, row)
    AssertSelfTest(IsObject(target), "自测前置条件：目标行存在")
    FilePointerGesture := NewFilePointerGesture(target, ++FilePointerGestureSerial,
        0, 0, doubleClick, modifiers, [], MainHotkeyClock(), FilePointerPreviousClick)
    FilePointerPreviousClick := 0
    FilePointerGesture.Dragging := dragging
    ProcessFilePointerRelease(list, row, modifiers, launch)
}

; Ticket 06: the public layout operation returns a complete candidate
; (paths and boundaries); tests never rely on a particular group ID.
RunPinnedLayoutSelfTests() {
    a := "C:\pin\a.txt", b := "C:\pin\b.txt", c := "C:\pin\c.txt"
    d := "C:\pin\d.txt", e := "C:\pin\e.txt"
    paths := [a, b, c, d, e]
    breaks := ChangePinnedLayoutBreak(paths, [], b, true)
    AssertSelfTest(IsObject(breaks) && JoinArray(breaks, ",") = "2",
        "换行：在第二项之后插入")
    breaks := ChangePinnedLayoutBreak(paths, breaks, d, true)
    AssertSelfTest(IsObject(breaks) && JoinArray(breaks, ",") = "2,4",
        "换行：多处分隔保留")
    AssertSelfTest(!IsObject(ChangePinnedLayoutBreak(paths, breaks, b, true))
        && !IsObject(ChangePinnedLayoutBreak(paths, breaks, e, true)),
        "换行：重复、末项之后不创建空行")
    merged := ChangePinnedLayoutBreak(paths, breaks, b, false)
    AssertSelfTest(IsObject(merged) && JoinArray(merged, ",") = "4",
        "换行：只删除指定边界")
    moved := BuildPinnedLayoutMove(paths, breaks, e, a, false)
    AssertSelfTest(IsObject(moved) && PathArraysEqual(moved.Paths, [e,a,b,c,d])
        && JoinArray(moved.Breaks, ",") = "3",
        "换行：第三段移入第一段，清理空的第三段")
    moved := BuildPinnedLayoutMove(paths, breaks, b, c, true)
    AssertSelfTest(IsObject(moved) && PathArraysEqual(moved.Paths, [a,c,b,d,e])
        && JoinArray(moved.Breaks, ",") = "1,4",
        "换行：拖走段尾图标不携带分隔边界")
    moved := BuildPinnedLayoutMove(paths, breaks, c, b, true)
    AssertSelfTest(IsObject(moved) && PathArraysEqual(moved.Paths, paths)
        && JoinArray(moved.Breaks, ",") = "3,4",
        "换行：平面顺序相同但跨边界的投放仍有效")
    AssertSelfTest(!IsObject(BuildPinnedLayoutMove(paths, breaks, a, b, false))
        && !IsObject(BuildPinnedLayoutMove(paths, breaks, a, a, true)),
        "换行：同段等价排序和自身不提交")
    AssertSelfTest(JoinArray(ProjectPinnedBreaks(paths, breaks, [a,c,d,e]), ",")
        = "1,3", "换行：移除段尾仍保留其所在非空段")
    AssertSelfTest(JoinArray(ProjectPinnedBreaks(paths, breaks, [a,b,e]), ",")
        = "2", "换行：移除整段不会形成空行")
    AssertSelfTest(JoinArray(ProjectPinnedBreaks(paths, breaks,
        ["C:\pin\new.txt",a,b,c,d,e]), ",") = "3,5",
        "换行：已有前插固定项操作保留原分隔")
    AssertSelfTest(JoinArray(ParsePinnedBreaks("4,0,2,2,5,xxx,-1", 5), ",")
        = "2,4", "换行：损坏或重复边界不影响真实固定项")
    AssertSelfTest(!ProjectPinnedBreaks(paths, [], [b,a]).Length,
        "换行：旧配置不产生任何额外分隔")
    AssertSelfTest(PathArraysEqual(paths, [a,b,c,d,e])
        && JoinArray(breaks, ",") = "2,4",
        "换行：候选操作不修改输入")
    RunPinnedLayoutPersistenceSelfTests(a,b,c,d,e)
    FileAppend("Ticket 06 固定项换行逻辑与保存：PASS（通过）`n", "*", "UTF-8")
    RunPinnedLayoutNativeSelfTests()
    RunPinnedLayoutNativeReorderSelfTests()
    FileAppend("Ticket 06 原生布局自测：PASS（通过）`n", "*", "UTF-8")
}

RunPinnedLayoutPersistenceSelfTests(a,b,c,d,e) {
    global ConfigPath, LoadedConfigStamp, CONFIG_VERSION
    previousPath := ConfigPath, previousStamp := LoadedConfigStamp
    directory := A_Temp "\PopDrop-pinned-layout-test-"
        . DllCall("kernel32\GetCurrentProcessId", "uint") "-" A_TickCount
    testPath := directory "\config.ini"
    state := InternalReorderSaveState()
    previousCritical := A_IsCritical
    Critical("On")
    try {
        DirCreate(directory)
        FileAppend("; <PopDrop:area 1>`r`n[General]`r`nConfigVersion="
            . CONFIG_VERSION "`r`n; <PopDrop:area 2>`r`n"
            . "; <PopDrop:area 3>`r`n[Workspaces]`r`nOrder=files-a,files-b`r`n"
            . "[Workspace:files-a]`r`nName=A`r`nType=Files`r`n"
            . "[Workspace:files-b]`r`nName=B`r`nType=Files`r`n"
            . "[Sources]`r`nOrder=`r`n"
            . "; <PopDrop:area 4>`r`n; <PopDrop:area 5>`r`n"
            . "; <PopDrop:area 6>`r`n", testPath, "UTF-16")
        ConfigPath := testPath
        LoadedConfigStamp := GetConfigFileStamp()
        AtomicConfigEdit(WriteWorkspacePinnedOrderConfig.Bind("files-a", [a,b,c,d,e]))
        AtomicConfigEdit(WriteWorkspacePinnedOrderConfig.Bind("files-b", [a,b,c]))
        AssertSelfTest(!LoadWorkspacePinnedBreaks("files-a", 5).Length,
            "换行保存：旧配置默认无分隔")
        QueueInternalReorderSave("pinned", "files-a", "", [a,b,c,d,e], [2,4])
        PollInternalReorderSave()
        QueueInternalReorderSave("pinned", "files-a", "", [c,a,b,d,e], [1,4])
        QueueInternalReorderSave("pinned", "files-b", "", [a,b,c], [1])
        AssertSelfTest(FlushInternalReorderSaves(),
            "换行保存：真实异步事务完成；错误=" state.Error)
        AssertSelfTest(PathArraysEqual(LoadWorkspacePinnedPaths("files-a"), [c,a,b,d,e])
            && JoinArray(LoadWorkspacePinnedBreaks("files-a", 5), ",") = "1,4"
            && JoinArray(LoadWorkspacePinnedBreaks("files-b", 3), ",") = "1",
            "换行保存：最新顺序与分隔共同提交，工作区相互独立")
        AtomicConfigEdit(WriteWorkspacePinnedOrderConfig.Bind("files-a", [c,a,b,e]))
        AssertSelfTest(JoinArray(LoadWorkspacePinnedBreaks("files-a", 4), ",") = "1,3",
            "换行保存：普通移除操作保留其他分隔")
        QueueInternalReorderSave("pinned", "files-a", "", [a,c,b,e], [2])
        FileAppend("; 外部编辑竞争`r`n", testPath, "UTF-16")
        AssertSelfTest(!FlushInternalReorderSaves() && InternalReorderSaveBusy()
            && state.Error != "", "换行保存：外部冲突不得确认保存")
        AssertSelfTest(PathArraysEqual(LoadWorkspacePinnedPaths("files-a"), [c,a,b,e])
            && JoinArray(LoadWorkspacePinnedBreaks("files-a", 4), ",") = "1,3",
            "换行保存：失败时原顺序与分隔均不丢失")
    } finally {
        if IsObject(state.Job) {
            DllCall("kernel32\WaitForSingleObject", "ptr", state.Job.Handle,
                "uint", 15000, "uint")
            CompleteInternalReorderSave(state)
        }
        if !IsObject(state.Job) {
            state.Pending := Map()
            state.Baseline := 0
            state.Error := ""
            SetTimer(PollInternalReorderSave, 0)
            try DirDelete(directory, true)
        }
        ConfigPath := previousPath
        LoadedConfigStamp := previousStamp
        Critical(previousCritical)
    }
}


RunPinnedLayoutNativeSelfTests() {
    global FileView, ItemPaths, ItemOpenContexts, GroupDropTargets
    previousView := FileView, previousPaths := ItemPaths
    previousContexts := ItemOpenContexts, previousGroups := GroupDropTargets
    guiObj := Gui("+ToolWindow", "PopDrop 固定项换行自测")
    images := 0
    previousCritical := A_IsCritical
    Critical("On")
    try {
        FileView := guiObj.AddListView("w700 h440 Icon +0x100", ["文件"])
        hwnd := FileView.Hwnd
        images := IL_Create(1, 1, true)
        AssertSelfTest(images && IL_Add(images, A_WinDir "\System32\shell32.dll", 1),
            "换行原生视图：建立测试图标")
        FileView.SetImageList(images, 0)
        ItemPaths := Map(), ItemOpenContexts := Map()
        GroupDropTargets := Map(1, {Type: "Pinned", GroupId: 1})
        DllCall("user32\SendMessageW", "ptr", hwnd,
            "uint", 0x109D, "ptr", 1, "ptr", 0, "ptr")
        InsertListGroup(1, "固定项")
        InsertListGroup(2, "来源", true)
        Loop 5 {
            row := FileView.Add("Icon1", "项目" A_Index)
            SetListItemGroup(row, 1)
            ItemPaths[row] := "C:\pin\" A_Index ".txt"
            ItemOpenContexts[row] := {Area: "Pinned", GroupId: 1}
        }
        sourceRow := FileView.Add("Icon1", "来源")
        SetListItemGroup(sourceRow, 2)
        ItemOpenContexts[sourceRow] := {Area: "Source", GroupId: 2}
        DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x1035,
            "ptr", 0, "ptr", (85 << 16) | 85, "ptr")
        guiObj.Show("NA w720 h460")
        FileView.Modify(3, "Select Focus")
        DllCall("user32\UpdateWindow", "ptr", hwnd)
        wide := ReadPinnedLayoutNativeSample(hwnd, "初始宽视图")
        AssertSelfTest(PinnedLayoutSampleMatchesRows(wide, [5]),
            "换行原生视图：宽窗口无分隔时一行")
        ; Win32 icon spacing is in native pixels; GuiControl.Move dimensions
        ; are DPI-scaled by AHK. A fixed logical width of 150 therefore need
        ; not force a wrap. Establish a two-column natural layout on this
        ; actual HWND before testing the effect of a manual boundary.
        narrowWidth := FindPinnedLayoutNativeTwoColumnWidth(hwnd, wide)
        ResizePinnedLayoutNativeTestView(hwnd, wide.Width, wide.Height)
        restored := ReadPinnedLayoutNativeSample(hwnd, "标定后恢复宽视图")
        AssertSelfTest(PinnedLayoutSampleMatchesRows(restored, [5]),
            "换行原生视图：自然换行可随宽度恢复")
        AssertSelfTest(ApplyPinnedNativeLayout([2,4], 5),
            "换行原生视图：应用两个分隔")
        DllCall("user32\UpdateWindow", "ptr", hwnd)
        twoBreaks := ReadPinnedLayoutNativeSample(hwnd, "两处手动换行：宽视图")
        AssertSelfTest(PinnedLayoutSampleMatchesRows(twoBreaks, [2,2,1]),
            "换行原生视图：两个边界实际形成三行")
        marker := PinnedBreakMarkerRect(2)
        AssertSelfTest(IsObject(marker) && !IsObject(PinnedBreakMarkerRect(3))
            && HitTestPinnedBreakMarker(hwnd, marker.Left + 1, marker.Top + 1)
                = ItemPaths[2], "换行原生视图：标记绘制与命中一致")
        AssertSelfTest(FileView.GetCount() = 6 && FileView.GetNext() = 3
            && FileView.GetNext(0, "Focused") = 3
            && NativeListRowGroupId(hwnd, sourceRow - 1) = 2
            && IsListGroupCollapsed(hwnd, 2),
            "换行原生视图：无伪项目、选择与来源不变")
        AssertSelfTest(ApplyPinnedNativeLayout([3], 5),
            "换行原生视图：调整边界")
        DllCall("user32\UpdateWindow", "ptr", hwnd)
        manualWide := ReadPinnedLayoutNativeSample(hwnd, "第三项后换行：宽视图")
        AssertSelfTest(PinnedLayoutSampleMatchesRows(manualWide, [3,2])
            && IsObject(PinnedBreakMarkerRect(3)),
            "换行原生视图：缩窄前仅第三项后手动换行")

        ; Resize with the boundary already present. Do not reapply groups,
        ; change icon spacing, or explicitly arrange items after the resize:
        ; the native control must reflow them as it does in the application.
        ResizePinnedLayoutNativeTestView(hwnd, narrowWidth, wide.Height)
        manualNarrow := ReadPinnedLayoutNativeSample(hwnd, "第三项后换行：窄视图")
        AssertSelfTest(manualNarrow.Width = narrowWidth && manualNarrow.Valid
            && manualNarrow.Icons[1].Top = manualNarrow.Icons[2].Top
            && manualNarrow.Icons[1].Top < manualNarrow.Icons[3].Top
            && manualNarrow.Icons[3].Top < manualNarrow.Icons[4].Top
            && manualNarrow.Icons[4].Top <= manualNarrow.Icons[5].Top
            && !IsObject(PinnedBreakMarkerRect(2))
            && IsObject(PinnedBreakMarkerRect(3)),
            "换行原生视图：窄窗口自然换行与手动换行共存")

        ResizePinnedLayoutNativeTestView(hwnd, wide.Width, wide.Height)
        expanded := ReadPinnedLayoutNativeSample(hwnd, "第三项后换行：恢复宽视图")
        AssertSelfTest(PinnedLayoutSampleMatchesRows(expanded, [3,2])
            && !IsObject(PinnedBreakMarkerRect(2))
            && IsObject(PinnedBreakMarkerRect(3)),
            "换行原生视图：恢复宽度后自然换行消失而手动换行保留")
        AssertSelfTest(ApplyPinnedNativeLayout([], 5),
            "换行原生视图：删除最后一个边界")
        DllCall("user32\UpdateWindow", "ptr", hwnd)
        cleared := ReadPinnedLayoutNativeSample(hwnd, "删除最后边界：宽视图")
        AssertSelfTest(PinnedLayoutSampleMatchesRows(cleared, [5])
            && NativePinnedSegmentCount(hwnd) = 1 && !IsObject(PinnedBreakMarkerRect(3))
            && FileView.GetCount() = 6 && FileView.Hwnd = hwnd,
            "换行原生视图：恢复原布局且不重建控件")
    } finally {
        guiObj.Destroy()
        if images
            IL_Destroy(images)
        FileView := previousView, ItemPaths := previousPaths
        ItemOpenContexts := previousContexts, GroupDropTargets := previousGroups
        Critical(previousCritical)
    }
}


; Ticket 06 native test fixture only. Use a single Win32 coordinate space for
; the measured HWND dimensions and subsequent resizes, not AHK GUI units.
ResizePinnedLayoutNativeTestView(hwnd, width, height) {
    AssertSelfTest(DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0,
        "int", 0, "int", 0, "int", width, "int", height,
        "uint", 0x16, "int"), ; SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE
        "换行原生视图：调整测试控件实际尺寸")
    DllCall("user32\UpdateWindow", "ptr", hwnd)
}

ReadPinnedLayoutNativeSample(hwnd, phase, count := 5) {
    windowRect := Buffer(16, 0), clientRect := Buffer(16, 0)
    AssertSelfTest(DllCall("user32\GetWindowRect", "ptr", hwnd,
        "ptr", windowRect.Ptr, "int")
        && DllCall("user32\GetClientRect", "ptr", hwnd,
            "ptr", clientRect.Ptr, "int"),
        "换行原生视图：读取测试控件实际尺寸")
    width := NumGet(windowRect, 8, "int") - NumGet(windowRect, 0, "int")
    height := NumGet(windowRect, 12, "int") - NumGet(windowRect, 4, "int")
    clientWidth := NumGet(clientRect, 8, "int")
    clientHeight := NumGet(clientRect, 12, "int")
    dpi := DllCall("user32\GetDpiForWindow", "ptr", hwnd, "uint")
    spacing := DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x1033,
        "ptr", 0, "ptr", 0, "uptr") ; LVM_GETITEMSPACING (large icons)
    icons := [], positions := [], valid := true
    Loop count {
        icon := GetFileViewIconBounds(A_Index)
        icons.Push(icon)
        if IsObject(icon) {
            positions.Push(Format("{}=({},{})/g{}", A_Index,
                icon.Left, icon.Top, NativeListRowGroupId(hwnd, A_Index - 1)))
        } else {
            positions.Push(A_Index "=不可用")
            valid := false
        }
    }
    FileAppend(Format("换行布局诊断：{}；DPI={}；HWND={}x{}；client={}x{}；spacing={}x{}；{}`n",
        phase, dpi, width, height, clientWidth, clientHeight,
        spacing & 0xFFFF, (spacing >> 16) & 0xFFFF,
        JoinArray(positions, " ")), "*", "UTF-8")
    return {Width: width, Height: height, Icons: icons, Valid: valid}
}

; Observe native geometry, not the implementation's group assignment. The
; expected row sizes are literal test requirements, independent of group IDs.
PinnedLayoutSampleMatchesRows(sample, rowSizes) {
    if !sample.Valid
        return false
    index := 1
    previousTop := 0
    for size in rowSizes {
        if size < 1 || index + size - 1 > sample.Icons.Length
            return false
        top := sample.Icons[index].Top
        if index > 1 && top <= previousTop
            return false
        Loop size {
            at := index + A_Index - 1
            if sample.Icons[at].Top != top
                || (A_Index > 1 && sample.Icons[at].Left <= sample.Icons[at - 1].Left)
                return false
        }
        previousTop := top
        index += size
    }
    return index = sample.Icons.Length + 1
}

FindPinnedLayoutNativeTwoColumnWidth(hwnd, wide) {
    ; Measure actual column pitch in the already verified wide row. Search a
    ; bounded range around 2.5 columns to allow for native margins and
    ; scrollbars. If natural wrapping cannot be observed, fail, do not skip.
    pitch := wide.Icons[2].Left - wide.Icons[1].Left
    AssertSelfTest(pitch > 0, "换行原生视图：实测图标列间距有效")
    center := Round(pitch * 2.5)
    step := Max(1, Round(pitch / 8))
    Loop 17 {
        offset := A_Index = 1 ? 0
            : Ceil((A_Index - 1) / 2) * (Mod(A_Index, 2) ? 1 : -1)
        requested := center + offset * step
        if requested < 1 || requested >= wide.Width
            continue
        ResizePinnedLayoutNativeTestView(hwnd, requested, wide.Height)
        sample := ReadPinnedLayoutNativeSample(hwnd, "无手动换行：标定 " A_Index)
        if sample.Width = requested && PinnedLayoutSampleMatchesRows(sample, [2,2,1])
            && !IsObject(PinnedBreakMarkerRect(2))
            && !IsObject(PinnedBreakMarkerRect(3)) {
            FileAppend("换行布局诊断：两列自然换行标定宽度=" sample.Width
                . "；实测列间距=" pitch "`n", "*", "UTF-8")
            return sample.Width
        }
    }
    throw Error("测试失败：换行原生视图：未能在实测宽度范围内形成两列自然换行"
        . "（列间距=" pitch "；请检查上述 DPI、控件尺寸和原生坐标诊断）")
}


; R03: exercise the production placement and row-update seams on a genuine
; grouped HWND. No simulated result or filesystem/config write is used.
RunPinnedLayoutNativeReorderSelfTests() {
    global Panel, FileView, ItemPaths, ItemLabels, ItemKinds, ItemFolderPaths
    global ItemOpenContexts, GroupDropTargets, Workspaces, ActiveWorkspaceId
    global PinnedPaths, ViewMode, PanelRenderedWorkspaceId, PanelRenderSignature
    global PanelRenderedScanRevision, PanelRenderedScanComplete
    global ThumbnailEnhanceQueue, SelectedFilePaths, DragSourceHwnd
    global PinnedReorderActive, PinnedReorderPath, InternalReorderIndex
    previous := [Panel, FileView, ItemPaths, ItemLabels, ItemKinds, ItemFolderPaths,
        ItemOpenContexts, GroupDropTargets, Workspaces, ActiveWorkspaceId,
        PinnedPaths, ViewMode, PanelRenderedWorkspaceId, PanelRenderSignature,
        PanelRenderedScanRevision, PanelRenderedScanComplete,
        ThumbnailEnhanceQueue, SelectedFilePaths, DragSourceHwnd,
        PinnedReorderActive, PinnedReorderPath, InternalReorderIndex]
    guiObj := Gui("+ToolWindow", "PopDrop 固定项连续跨行排序自测")
    images := 0
    previousCritical := A_IsCritical
    Critical("On")
    try {
        Panel := guiObj
        FileView := guiObj.AddListView("w700 h440 Icon +0x100", ["文件", "时间"])
        hwnd := FileView.Hwnd
        images := IL_Create(1, 1, true)
        AssertSelfTest(images && IL_Add(images, A_WinDir "\System32\shell32.dll", 1),
            "连续排序：建立真实原生图标列表")
        FileView.SetImageList(images, 0)
        ItemPaths := Map(), ItemLabels := Map(), ItemKinds := Map()
        ItemFolderPaths := Map(), ItemOpenContexts := Map()
        ThumbnailEnhanceQueue := [], SelectedFilePaths := []
        ActiveWorkspaceId := "pinned-layout-r03"
        PanelRenderedWorkspaceId := ActiveWorkspaceId
        ViewMode := "Thumbnail"
        a := "C:\pin\a.txt", b := "C:\pin\b.txt", c := "C:\pin\c.txt"
        d := "C:\pin\d.txt", e := "C:\pin\e.txt", f := "C:\pin\f.txt"
        PinnedPaths := [a,b,c,d,e,f]
        workspace := {Id: ActiveWorkspaceId, Type: "Files",
            PinnedPaths: PinnedPaths, PinnedBreaks: [3,5]}
        Workspaces := [workspace]
        GroupDropTargets := Map(1, {Type: "Pinned", GroupId: 1,
            WorkspaceId: ActiveWorkspaceId})
        DllCall("user32\SendMessageW", "ptr", hwnd,
            "uint", 0x109D, "ptr", 1, "ptr", 0, "ptr")
        InsertListGroup(1, "固定项")
        InsertListGroup(2, "来源", true)
        for path in PinnedPaths {
            label := GetFileName(path)
            row := FileView.Add("Icon1", label, "固定")
            SetListItemGroup(row, 1)
            ItemPaths[row] := path, ItemLabels[row] := label, ItemKinds[row] := "File"
            ItemOpenContexts[row] := {Area: "Pinned", GroupId: 1,
                WorkspaceId: ActiveWorkspaceId}
        }
        sourceRow := FileView.Add("Icon1", "来源项目", "不变")
        SetListItemGroup(sourceRow, 2)
        ItemOpenContexts[sourceRow] := {Area: "Source", GroupId: 2,
            WorkspaceId: ActiveWorkspaceId}
        DllCall("user32\SendMessageW", "ptr", hwnd, "uint", 0x1035,
            "ptr", 0, "ptr", (85 << 16) | 85, "ptr")
        guiObj.Show("NA w720 h460")
        AssertSelfTest(ApplyPinnedNativeLayout(workspace.PinnedBreaks, 6),
            "连续排序：建立 3/2/1 布局")
        DllCall("user32\UpdateWindow", "ptr", hwnd)
        PanelRenderSignature := ComputePanelRenderSignature()
        AssertPinnedNativeReorderFrame(hwnd, [a,b,c,d,e,f], [3,2,1], [3,5], "初始")

        ; The reported gesture: move the second icon before the sole third-row
        ; icon. The middle row must remain D,E (not E,D).
        FileView.Modify(2, "Select Focus")
        ApplyPinnedNativeTestDrop(workspace, b, 6, false,
            [a,c,d,e,b,f], [2,4], "首行拖入第三行")
        AssertPinnedNativeReorderFrame(hwnd, [a,c,d,e,b,f], [2,2,2], [2,4],
            "首行拖入第三行")
        AssertSelfTest(FileView.GetNext(0) = 5 && FileView.GetNext(0,"F") = 5,
            "连续排序：选择与焦点跟随 B")

        ApplyPinnedNativeTestDrop(workspace, d, 4, true,
            [a,c,e,d,b,f], [2,4], "第二行交换")
        AssertPinnedNativeReorderFrame(hwnd, [a,c,e,d,b,f], [2,2,2], [2,4], "第二行交换")
        ApplyPinnedNativeTestDrop(workspace, f, 5, false,
            [a,c,e,d,f,b], [2,4], "第三行交换")
        AssertPinnedNativeReorderFrame(hwnd, [a,c,e,d,f,b], [2,2,2], [2,4], "第三行交换")
        ApplyPinnedNativeTestDrop(workspace, f, 1, false,
            [f,a,c,e,d,b], [3,5], "第三行拖回首行")
        AssertPinnedNativeReorderFrame(hwnd, [f,a,c,e,d,b], [3,2,1], [3,5], "第三行拖回首行")
        ; Flat order is identical, but the drop changes membership at a boundary.
        ApplyPinnedNativeTestDrop(workspace, e, 3, true,
            [f,a,c,e,d,b], [4,5], "仅边界变化")
        AssertPinnedNativeReorderFrame(hwnd, [f,a,c,e,d,b], [4,1,1], [4,5], "仅边界变化")
        ApplyPinnedNativeTestDrop(workspace, d, 6, false,
            [f,a,c,e,d,b], [4], "清理空中间段")
        AssertPinnedNativeReorderFrame(hwnd, [f,a,c,e,d,b], [4,2], [4], "清理空中间段")
        AssertSelfTest(FileView.GetCount() = 7 && FileView.Hwnd = hwnd
            && NativeListRowGroupId(hwnd, sourceRow - 1) = 2
            && FileView.GetText(sourceRow,1) = "来源项目"
            && IsListGroupCollapsed(hwnd,2),
            "连续排序：原控件、无关来源及折叠状态不变")
        FileAppend("Ticket 06 连续跨行及行内原生排序：PASS（通过）`n", "*", "UTF-8")
    } finally {
        ResetInternalReorderFeedback()
        guiObj.Destroy()
        if images
            IL_Destroy(images)
        Panel := previous[1], FileView := previous[2], ItemPaths := previous[3]
        ItemLabels := previous[4], ItemKinds := previous[5], ItemFolderPaths := previous[6]
        ItemOpenContexts := previous[7], GroupDropTargets := previous[8]
        Workspaces := previous[9], ActiveWorkspaceId := previous[10]
        PinnedPaths := previous[11], ViewMode := previous[12]
        PanelRenderedWorkspaceId := previous[13], PanelRenderSignature := previous[14]
        PanelRenderedScanRevision := previous[15], PanelRenderedScanComplete := previous[16]
        ThumbnailEnhanceQueue := previous[17], SelectedFilePaths := previous[18]
        DragSourceHwnd := previous[19], PinnedReorderActive := previous[20]
        PinnedReorderPath := previous[21], InternalReorderIndex := previous[22]
        Critical(previousCritical)
    }
}

ApplyPinnedNativeTestDrop(workspace, sourcePath, targetRow, after, expected, breaks, phase) {
    global FileView, ItemPaths, DragSourceHwnd, PinnedReorderActive, PinnedReorderPath
    global PinnedPaths, InternalReorderMark
    hwnd := FileView.Hwnd
    bounds := GetListItemBounds(hwnd, targetRow)
    AssertSelfTest(IsObject(bounds), phase "：目标矩形")
    x := after ? bounds.Right - 2 : bounds.Left + 2
    y := Floor((bounds.Top + bounds.Bottom) / 2)
    targetPath := ItemPaths[targetRow]
    DragSourceHwnd := hwnd, PinnedReorderActive := true, PinnedReorderPath := sourcePath
    try {
        ; Feedback and release use the same resolver. Verify both at an actual
        ; target coordinate, without moving the physical mouse or using OLE.
        UpdateInternalReorderFeedback(hwnd, x, y)
        target := ResolveInternalReorderPlacement(hwnd, x, y)
        AssertSelfTest(IsObject(InternalReorderMark) && IsObject(target)
            && PathsEqual(target.Path, targetPath) && target.After = after,
            phase "：插入线与释放落点一致")
        candidate := BuildPinnedLayoutMove(PinnedPaths, workspace.PinnedBreaks,
            sourcePath, target.Path, target.After)
        AssertSelfTest(IsObject(candidate) && PathArraysEqual(candidate.Paths, expected)
            && JoinArray(candidate.Breaks,",") = JoinArray(breaks,","),
            phase "：候选顺序和边界")
    } finally {
        PinnedReorderActive := false, PinnedReorderPath := ""
        ResetInternalReorderFeedback()
    }
    workspace.PinnedBreaks := candidate.Breaks
    RestoreActivePinnedPaths(candidate.Paths)
    AssertSelfTest(ApplyInternalReorderLocalView("pinned", "", candidate.Paths),
        phase "：局部原生更新成功，不允许整面板重建")
    DllCall("user32\UpdateWindow", "ptr", hwnd)
}

AssertPinnedNativeReorderFrame(hwnd, expected, rowSizes, breaks, phase) {
    global FileView, ItemPaths, ItemOpenContexts
    sample := ReadPinnedLayoutNativeSample(hwnd, phase, expected.Length)
    AssertSelfTest(PinnedLayoutSampleMatchesRows(sample, rowSizes),
        phase "：实际图标顺序及行尾位置")
    for row, path in expected {
        icon := sample.Icons[row]
        x := Floor((icon.Left + icon.Right) / 2)
        y := Floor((icon.Top + icon.Bottom) / 2)
        screen := ClientToScreenPoint(hwnd, x, y)
        drop := ResolveDropTarget(screen.X, screen.Y)
        AssertSelfTest(PathsEqual(ItemPaths[row], path)
            && FileView.GetText(row,1) = GetFileName(path)
            && ItemOpenContexts[row].GroupId = 1
            && NativeListRowGroupId(hwnd,row-1)
                = PinnedNativeGroupId(PinnedSegmentForIndex(row,breaks))
            && HitTestListRow(hwnd,x,y) = row
            && HitTestPinnedReorderRow(hwnd,x,y) = row
            && ShouldContinuePinnedReorder(drop) && drop.GroupId = 1,
            phase "：项目、原生位置及投放身份一致，行=" row)
        hasBreak := false
        for boundary in breaks {
            if boundary = row
                hasBreak := true
        }
        marker := PinnedBreakMarkerRect(row)
        AssertSelfTest(IsObject(marker) = hasBreak,
            phase "：仅在实际边界绘制标识，行=" row)
        if hasBreak
            AssertSelfTest(PathsEqual(HitTestPinnedBreakMarker(hwnd,
                marker.Left+1, marker.Top+1), path),
                phase "：换行标识命中正确项目，行=" row)
    }
}
