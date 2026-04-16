# Engineering Workflow

## 1. 描述

本项目用于将一组面向软件工程工作流的 skills 重建为可供 Codex 使用的本地 plugin，并保留原始素材、重建脚本和生成结果，便于后续迭代、校验和发布。

生成后的 plugin 名称为 `engineering-workflow`，当前输出按两类划分：

- [output/skills](./output/skills)：给 Codex 使用的 skills
- [output/plugin/engineering-workflow](./output/plugin/engineering-workflow)：给 Codex 使用的 plugin

### 1.1 Skills 来源

本项目中的 skills 原始来源为：

- https://github.com/addyosmani/agent-skills

当前仓库中的 [raw](./raw) 目录保存了导入后的原始素材；[output](./output) 目录保存重建后的 skills 与生成的 Codex plugin。

## 2. 目录结构

```text
.
├── .agents/
│   └── plugins/
│       └── marketplace.json         # repo-local marketplace 配置
├── output/
│   ├── plugin/
│   │   └── engineering-workflow/    # 生成的 Codex plugin
│   │       ├── .codex-plugin/
│   │       │   └── plugin.json      # plugin manifest
│   │       ├── hooks.json           # plugin hooks 配置
│   │       ├── scripts/             # 跨平台 hook 与自检脚本
│   │       ├── skills/              # plugin 内打包的 skills 副本
│   │       └── skill-manifest.json  # skill companion files 索引
│   ├── skills/                      # 给 Codex 使用的 skills
│   └── skill-manifest.json          # 中间结果 manifest
├── raw/
│   ├── _meta/                       # 重建/插件开发过程说明
│   ├── agents/                      # 原始 agents 素材
│   ├── commands/                    # 原始 commands 素材
│   ├── docs/                        # 原始文档素材
│   ├── hooks/                       # 原始 hooks 素材
│   ├── references/                  # 原始 references 素材
│   └── skills/                      # 原始 skills 素材
└── scripts/
    ├── rebuild-skills.ps1           # skills 重建脚本
    └── test-rebuild-skills.ps1      # 重建结果验证脚本
```

## 3. 使用方法

### 3.1 重建 skills

在仓库根目录运行：

```powershell
pwsh -File .\scripts\rebuild-skills.ps1
```

该命令会基于 [raw](./raw) 目录中的素材重新生成 [output/skills](./output/skills)。

### 3.2 验证重建结果

```powershell
pwsh -File .\scripts\test-rebuild-skills.ps1
```

该脚本会校验：

- skills 名称是否保持不变
- 关键 companion files 是否已复制
- 重建后的 `SKILL.md` 是否包含预期的 companion section

### 3.3 使用生成的 Codex plugin

当前生成的 plugin 位于：

- [output/plugin/engineering-workflow](./output/plugin/engineering-workflow)

plugin manifest 位于：

- [output/plugin/engineering-workflow/.codex-plugin/plugin.json](./output/plugin/engineering-workflow/.codex-plugin/plugin.json)

repo-local marketplace 模板位于：

- [.agents/plugins/marketplace.json](./.agents/plugins/marketplace.json)

当前 marketplace 已将 plugin 路径指向：

- `../../output/plugin/engineering-workflow`

### 3.4 校验 plugin hooks

plugin 使用 `node` 实现跨平台 hooks，可在 macOS / Linux / Windows 上复用。运行以下命令进行自检：

```bash
node output/plugin/engineering-workflow/scripts/test-plugin-hooks.mjs
```

该脚本会校验：

- `hooks.json` 格式是否合法
- `SessionStart` 与 `PostToolUse` 是否正确注册
- 对应 hook 脚本是否存在且可执行

### 3.5 重要说明

- `raw/skills` 中的 skill 名称和核心内容是源材料。
- `output/plugin/engineering-workflow/skills` 是 plugin 打包后的 skills 副本。
- plugin 层的 manifest、hooks、scripts 可以继续调整，但如果你要严格保持 skill 内容不变，应避免直接改动 `skills/*/SKILL.md`。
