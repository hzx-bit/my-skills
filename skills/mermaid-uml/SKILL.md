---
name: mermaid-uml
description: 根据用户需求生成 Mermaid 支持的标准 UML 图（.mmd）并转换为单页 PDF。仅支持类图、序列图、状态图、实体关系图等 Mermaid 原生支持的 UML 图类型，不支持的 UML 图类型（如组件图、部署图、用例图）不予生成。当用户要求画 UML 图或将 .mmd 文件批量转为 PDF 时使用此技能。
---

# Mermaid UML 图生成与导出

根据用户描述的业务场景，生成对应的 Mermaid UML 图文件（`.mmd`），并通过 `mmdc` 命令行工具自动转换为**单页 PDF**。

## 前置要求：环境安装

使用本技能前，必须确保以下工具已安装：

### 1. Node.js（>= 18）

```bash
node -v   # 确认版本 >= 18
```

若未安装，推荐使用 nvm：
```bash
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.7/install.sh | bash
nvm install 22
```

### 2. mermaid-cli（mmdc）

```bash
npm install -g @mermaid-js/mermaid-cli
mmdc --version   # 确认安装成功
```

### 3. Python3（用于 PDF 页数检测）

macOS 自带，Linux 通常预装。验证：
```bash
python3 --version
```

> ⚠️ **无需安装 poppler/pdfinfo**，脚本使用纯 Python 正则解析 PDF 二进制检测页数。

### 环境一键检查

```bash
node -v && mmdc --version && python3 --version
```

三条命令均有正常输出即表示环境就绪。

---

## 支持的 UML 图类型

仅生成 Mermaid **原生支持的标准 UML 图**，以下类型可直接使用对应关键字：

| 图表类型 | Mermaid 关键字 | 适用场景 |
|----------|---------------|----------|
| 类图 | `classDiagram` | 类继承、接口实现、关联关系 |
| 序列图 | `sequenceDiagram` | 交互流程、API 调用链 |
| 状态图 | `stateDiagram-v2` | 状态机、审批流、订单流转 |
| 实体关系图 | `erDiagram` | 数据库表结构、数据模型 |

> ⚠️ **不支持的 UML 图类型**：组件图（Component Diagram）、部署图（Deployment Diagram）、用例图（Use Case Diagram）在 Mermaid 中没有原生关键字支持，使用 `graph` 替代产出的不是标准 UML 图，**本技能不予生成**。若用户要求绘制这三类图，应明确告知 Mermaid 不支持，并建议用户使用 PlantUML 等专业 UML 工具。
>
> 甘特图（`gantt`）、思维导图（`mindmap`）、时序图（`timeline`）等属于 Mermaid 支持的图表，但**不属于标准 UML 图**，不在本技能范围内。

---

## 使用流程

### 第一步：明确需求

与用户确认：
1. **需要哪些 UML 图**（类型 + 业务场景描述）
2. **输出目录**（默认为当前工作目录下的 `diagrams/`）

### 第二步：生成 .mmd 文件

在 `{输出目录}/mmd/` 下创建 `.mmd` 文件，每个图表一个文件。

**文件命名规范**：`{图表类型}-{业务描述}.mmd`，如：
- `class-order-system.mmd`
- `sequence-login-flow.mmd`
- `state-order-lifecycle.mmd`
- `er-ecommerce-schema.mmd`
- `graph-microservice-arch.mmd`

**编写规范**：
- 使用中文标注节点和连线标签，提升可读性
- 脚本会自动注入中文字体配置（`themeVariables.fontFamily`），无需在 .mmd 中手动声明
- 复杂图表添加 `note` 注释说明关键逻辑
- 类图包含属性、方法、可见性修饰符（`+`/`-`/`#`）
- ER 图包含字段类型、PK/FK 标注
- 避免单个图表节点超过 30 个，过复杂时拆分为多个子图
- **类图连线关系必须严格遵循 UML 标准**（详见下方规范）

### 类图连线关系 UML 标准

| 关系类型 | Mermaid 语法 | 线条样式 | 核心语义 | 标注动词 |
|---------|-------------|---------|---------|---------|
| 泛化继承 | `A --\|> B` | 实线 + 空心三角指向父类 | is-a（是一种） | 不标注 |
| 实现接口 | `A ..\|> B` | 虚线 + 空心三角指向接口 | 实现规范 | 不标注 |
| 普通关联 | `A --> B` | 实线（可选箭头）| has-a（长期持有） | 持有、绑定、关联 |
| 聚合 | `A o-- B` | 实线 + 空心菱形（整体在A侧） | 弱包含，可分离 | 包含 |
| 组合 | `A *-- B` | 实线 + 实心菱形（整体在A侧） | 强包含，同生灭 | 组成 |
| 依赖 | `A ..> B` | 虚线箭头指向被调用方 | 临时调用、单次交互 | 调用、请求、更新、读取、创建、执行 |

> **注意**：泛化继承和实现接口关系**不应标动词**，仅标注结构关系名称或不标注。聚合/组合关系用 `包含`/`组成` 等动词。临时性的单次调用、API请求等使用依赖（`..>`）而非关联（`-->`）。

### 类图节点筛选规则

- **不纳入纯 UI 组件**：仅用于数据绑定或展示的 UI 组件（如设置页Tab、消息提示组件）不应出现在类图中，它们不贡献架构层面的信息
- **不纳入游离节点**：仅剩一条连线的节点（尤其是该连线仅为简单的"调用"或"读取"关系时）应考虑合并或移除
- **不纳入完全孤立节点**：与其余节点无任何关系的类定义必须移除
- **每个节点必须有明确的存在理由**：节点要么是核心业务类（被多个组件依赖），要么是重要的数据结构（参与组合/聚合关系），要么是关键的抽象基类（至少有两个子类继承）

### 第三步：转换为 PDF

运行本技能自带的转换脚本：

```bash
bash {SKILL_DIR}/scripts/mmd2pdf.sh {输出目录}/mmd/*.mmd

# 或使用 -o 自定义 PDF 输出目录（不依赖 mmd→pdf 同级推断）
bash {SKILL_DIR}/scripts/mmd2pdf.sh -o /path/to/output {输出目录}/mmd/*.mmd
```

脚本会自动：
1. 将生成的 PDF 保存到 `{输出目录}/pdf/` 目录
2. 使用 `--pdfFit` 参数确保**单页输出**
3. 若内容过多导致分页，自动扩大视口重试（上限 8192px）
4. 输出每个文件的转换结果

也可单独转换指定文件：
```bash
bash {SKILL_DIR}/scripts/mmd2pdf.sh path/to/specific.mmd
```

### 第四步：输出总结

```
✅ UML 图生成完成

📁 输出目录: {输出目录}/
├── mmd/          ← Mermaid 源文件
│   ├── class-xxx.mmd
│   └── ...
└── pdf/          ← 导出的 PDF
    ├── class-xxx.pdf
    └── ...

📊 共生成 X 张图表，全部单页 PDF
```

---

## 转换脚本说明

脚本位于 `{SKILL_DIR}/scripts/mmd2pdf.sh`，核心参数：

| 参数 | 作用 |
|------|------|
| `-o <dir>` / `--output <dir>` | 自定义 PDF 输出目录（优先级高于 mmd→pdf 同级推断） |
| `--pdfFit` | PDF 自动适配图表尺寸，避免分页 |
| `--scale 2` | 2x 渲染分辨率，保证清晰度 |
| `-p puppeteer-config.json` | 自定义 Puppeteer 视口配置 |
| `-c mermaid-config.json` | Mermaid 主题配置（含中文字体） |

### 中文字体支持

脚本会自动检测系统可用的中文字体并通过 Mermaid 配置注入。支持的跨平台字体：

| 平台 | 推荐字体 |
|------|---------|
| Windows | `Microsoft YaHei`（微软雅黑）、`SimSun`（宋体） |
| macOS | `PingFang SC`（苹方）、`Heiti SC`（黑体） |
| Linux | `Noto Sans CJK SC`、`WenQuanYi Micro Hei`（文泉驿微米黑） |

> 也可通过 `MERMAID_CN_FONT` 环境变量手动指定字体。

脚本同目录下需存在 `puppeteer-config.json`，内容为：
```json
{
  "viewport": { "width": 4096, "height": 4096 },
  "args": ["--disable-gpu"]
}
```

---

## 重要约束

- **mmd 与 pdf 分目录存放**：源文件和导出文件必须分开，保持目录整洁
- **单页保证**：所有 PDF 必须为单页，多页视为转换失败需重试
- **不猜测业务**：图表内容必须基于用户提供的业务描述，不自行编造实体和关系
- **先确认再执行**：图表规划完成后等待用户确认，再生成文件
- **环境检查优先**：执行前先验证 `mmdc` 可用，不可用时引导用户安装
