# my-skills

Claude Code 自定义技能集合。

## 包含的技能

- **mermaid-uml** — 基于 Mermaid 生成类图、序列图、状态图、ER 图，并导出为单页 PDF
- **plantuml-uml** — 基于 PlantUML 生成全部 UML 标准图（类图、序列图、用例图、组件图、部署图等），并导出为单页 PDF

## 安装

在 Claude Code 对话中输入：

```
/install https://github.com/hzx-bit/my-skills.git
```

加 `--global` 可安装到用户级目录（`~/.claude/skills/`），不加则安装到当前项目的 `.claude/skills/`。

## 使用

在 Claude Code 对话中直接描述需求即可，技能会自动匹配触发。例如：

- "帮我画一个订单系统的类图"
- "画一个用户登录的序列图"
