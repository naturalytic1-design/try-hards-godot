# Codex 3D 模型创建 Skill

[English](README.md)

![License](https://img.shields.io/badge/license-MIT-blue.svg)
![Blender](https://img.shields.io/badge/tested-Blender%205.2-E87D0D?logo=blender&logoColor=white)
![Codex](https://img.shields.io/badge/Codex-Agent%20Skill-111827)

一个面向 Codex 的原生 Agent Skill，通过 [ahujasid/blender-mcp](https://github.com/ahujasid/blender-mcp)，从文字、参考图片、线框图、正交多视图、纹理模板或现有资产创建并迭代可移植 3D 模型。

Blender 是生产后端和可编辑工程环境，而不是产品定义。用户未指定格式时，Skill 默认以 `.glb` 作为主产物，并保存版本化 `.blend` 工程源文件。

它完整保留了从 [RobLe3/cc-blender-skill](https://github.com/RobLe3/cc-blender-skill) 适配的 30 模块能力栈：一个 Codex 主入口、29 个按需领域模块、26 个图像分析与验证脚本，并补充场景数据保护、Blender 5.x 兼容策略、渐进式检查点和基于实际图像的完成标准。

## 真实验收样例

仓库内的低多边形台灯是在一个已有 Blender 场景中完成的，原有 Cube、Light 和 Camera 均被保留。

| 粗模检查点 | 最终检查点 |
| --- | --- |
| ![低多边形台灯粗模](examples/assets/lamp-blockout.png) | ![低多边形台灯最终版本](examples/assets/lamp-final.png) |

对应的 Blender 工程文件位于 [examples](examples/)。该样例验证场景安全与视觉迭代，不代表可移植格式导出已经完成全链路验收。

## Skill 强制执行的原则

- 修改前先检查当前场景。
- 将所有已有对象和数据块视为用户资产。
- 先确定尺度、坐标轴、命名、对象边界和修改器策略。
- 先粗模，再细化。
- 粗模完成后必须截图并实际查看。
- 使用小段、确定性、可重试的 Blender Python 操作。
- 检查拓扑、变换、修改器与意外重复对象。
- 最终版本必须截图或渲染并实际查看，才能声称视觉完成。
- 保存版本化检查点，不覆盖用户原始场景。
- 支持文字、图片、多视图、线框、模板、纹理与现有资产输入。
- 优先交付用户需要的可移植模型格式，将 `.blend` 作为工程源文件。
- 使用 Codex 可点击的绝对文件链接交付已验证产物。

## 环境要求

- 支持本地 MCP 服务的 Codex
- 已安装并连接 BlenderMCP 插件的 Blender
- 推荐使用 [uv](https://docs.astral.sh/uv/) 与 Python 3.11 启动 MCP
- [ahujasid/blender-mcp](https://github.com/ahujasid/blender-mcp)

仓库中的样例已在 macOS 与 Blender 5.2.0 LTS 上完成验证。

## 安装

让 Codex 从以下地址安装：

~~~text
使用 $skill-installer 安装：
https://github.com/CheshireJCat/blender-modeling-skill/tree/main/skills/create-3d-model
~~~

也可以手动安装：

~~~bash
git clone https://github.com/CheshireJCat/blender-modeling-skill.git
mkdir -p ~/.codex/skills
cp -R blender-modeling-skill/skills/create-3d-model ~/.codex/skills/
~~~

安装后新建一个 Codex 任务，让 Skill 被重新发现。

完整的 Blender 插件安装与 MCP 注册步骤见 [安装指南](docs/installation.md)。

## 快速使用

1. 打开 Blender。
2. 在 3D 视图侧栏中打开 BlenderMCP 标签页并启动连接。
3. 新建一个 Codex 任务。
4. 明确调用 Skill：

~~~text
使用 $create-3d-model 根据我的描述创建一个低多边形台灯。
先检查当前场景，不要删除已有对象。
粗模和最终版本完成后分别截图并验收。
导出 GLB，并保留版本化 Blender 工程源文件。
~~~

更多示例见 [使用说明](docs/usage.md)、[工作流说明](docs/workflow.md) 与 [故障排查](docs/troubleshooting.md)。

## 推荐的 Codex MCP 配置

~~~bash
codex mcp add \
  --env DISABLE_TELEMETRY=true \
  --env BLENDER_HOST=127.0.0.1 \
  --env BLENDER_PORT=9876 \
  --env UV_PYTHON_PREFERENCE=only-managed \
  blender -- uvx --python 3.11 blender-mcp
~~~

如果从图形界面启动 Codex 后找不到 uvx，请把 uvx 替换为 which uvx 返回的绝对路径。修改 MCP 配置后需要完全重启 Codex。

## 仓库结构

~~~text
skills/create-3d-model/   可直接安装的 Codex Agent Skill 与按需模块
docs/                      安装、工作流、安全与故障排查
examples/                  已完成视觉验收的样例和 Blender 文件
scripts/                   仓库校验工具
.github/                   CI 与贡献模板
~~~

## 安全提示

BlenderMCP 能够在 Blender 内执行任意 Python。请先保存场景，审查陌生脚本；除非已经安全配置远程访问，否则只监听本机地址；非必要时关闭外部资产服务。仓库推荐命令默认关闭 BlenderMCP 遥测。

在重要场景或第三方脚本上使用前，请阅读 [SECURITY.md](SECURITY.md)。

## 验证状态

仓库样例验证了下列场景安全与视觉验收流程；重构后的 Codex Skill 已通过结构、元数据、链接、模块数量和 helper 脚本检查。新的默认 GLB 导出契约仍应在发布前补一次真实 Blender 验收。

1. 检查已有 Blender 场景。
2. 保留无关对象。
3. 创建并检查粗模截图。
4. 细化模型。
5. 创建并检查最终截图。
6. 保存版本化 Blender 文件。

验证范围、证据与明确限制见 [验证记录](docs/validation.md)。

## 贡献与许可

欢迎提交 Issue 与 Pull Request，详细要求见 [CONTRIBUTING.md](CONTRIBUTING.md)。

本 Skill 基于 MIT 许可，从 RobLe3/cc-blender-skill 的提交 11016c9a5847897491dde935c346571bd7548e3d 适配而来。详见 [NOTICE](NOTICE) 与 [上游来源说明](skills/create-3d-model/references/upstream.md)。

本仓库以 [MIT License](LICENSE) 发布。
