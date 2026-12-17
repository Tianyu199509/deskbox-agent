# 维护离线参考资料

主程序在运行时提供实际接口。本仓库的同步脚本只读指定的本机程序，更新 Skill 的离线参考资料。它不连接发布服务，不修改第三方客户端，不提交或推送 Git。

## 一次同步与自动跟踪

在仓库根目录用 PowerShell 7.2 或更新版本运行。仅使用可信的 Windows 构建。维护用的完整可执行文件应当能独立启动，商店包展开目录中的文件可能缺少应用身份。

```powershell
$exe = 'D:\Builds\DeskBox\DeskBox.exe'
.\scripts\Sync-DeskBoxAgent.ps1 -DeskBoxPath $exe
.\scripts\Sync-DeskBoxAgent.ps1 -DeskBoxPath $exe -Check
.\scripts\Sync-DeskBoxAgent.ps1 -DeskBoxPath $exe -Watch
```

`-Watch` 在当前终端运行，首次启动立即同步，然后监测指定 EXE 和同名 DLL。文件变化后会等待构建稳定，失败后重试。按 Ctrl+C 停止，不注册后台任务。`-Check` 仅检查差异，参考资料落后时以非零状态退出。

| 本机来源 | 自动生成的文件 |
| --- | --- |
| MCP 握手、分页工具目录和输入契约 | [tools.json](../skills/deskbox-widget/references/tools.json) |
| 当前工具和 1.6.2 兼容基线 | [TOOLS.md](../skills/deskbox-widget/references/TOOLS.md) |
| `widget schema` | [manifest.schema.json](../skills/deskbox-widget/references/manifest.schema.json) |
| `widget capabilities --full --lang en` | [API_REFERENCE.md](../skills/deskbox-widget/references/API_REFERENCE.md) |

同步前校验旧工具名、参数类型、枚举、必填项和行为标注，导出完成后再检查构建是否变化。仅替换有差异的生成文件。人工维护的入口、Skill、示例和排障指南保留。不要从个人数据、工坊上下文或账户信息生成文档。

## 基线与发布前复核

[1.6.2 工具基线](../skills/deskbox-widget/references/baseline-1.6.2.json) 独立保存，默认同步不会更新它。仅从可信的 1.6.2 构建复现基线。对待发布构建指定实际版本号，防止选错程序。

```powershell
$legacy = 'D:\Builds\1.6.2\DeskBox.exe'
.\scripts\Sync-DeskBoxAgent.ps1 -DeskBoxPath $exe -BaselineExe $legacy -ExpectedVersion 1.6.3 -Check
.\tests\Test-DeskBoxAgent.ps1 -DeskBoxPath $exe -BaselineExe $legacy
```

发行时从最终程序重新同步，核对工具差异、示例和用户文案，再执行检查。确认对应 DeskBox 版本已公开并获得发布授权后，另行同步本仓库到 GitHub。不要用开发版快照宣称线上已经具备相同能力。

## 跟随 DeskBox 正式发版

每次 DeskBox 发版都用已签名的最终程序和可信的 1.6.2 基线执行以下命令。将版本号和输出目录替换为本次版本及新的空目录。

```powershell
.\scripts\Prepare-DeskBoxAgentRelease.ps1 -Version 1.6.3 -DeskBoxPath $exe -BaselineExe $legacy -OutputDirectory "$env:TEMP\deskbox-agent-1.6.3"
```

命令会验证发布者、刷新接口资料、检查旧版兼容性，随后运行测试并生成 Skill 压缩包与 SHA-256。审核中英文指南、授权范围、使用示例和工具差异。确认主程序已正式发布后，再提交 Agent 更新，使用相同版本标签发布经过测试的压缩包。主程序暂缓发布时，Agent 也保持本地候选状态。
