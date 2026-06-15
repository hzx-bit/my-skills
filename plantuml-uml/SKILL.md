---
name: plantuml-uml
description: 根据用户需求生成 PlantUML 标准 UML 图（.puml）并转换为单页 PDF。支持类图、序列图、状态图、活动图、用例图、组件图、部署图、对象图、ER 图等全部 PlantUML 原生支持的 UML 图类型。当用户要求画 UML 图或将 .puml 文件批量转为 PDF 时使用此技能。
---

# PlantUML UML 图生成与导出

根据用户描述的业务场景，生成对应的 PlantUML UML 图文件（`.puml`），通过 `plantuml.jar` 自动转换为**单页 PDF**。

## 前置要求：环境安装

使用本技能前，必须确保以下工具已安装：

### 1. Java（>= 8）

```bash
java -version   # 确认版本 >= 8
```

若未安装，使用系统包管理器安装：
```bash
# macOS
brew install openjdk

# Ubuntu/Debian
sudo apt install default-jre

# Windows
# 下载安装: https://adoptium.net
```

### 2. Python 3 + cairosvg（SVG 转 PDF）

```bash
pip install cairosvg
```

脚本首次运行时会自动检测并安装。cairosvg 用于将 PlantUML 生成的 SVG 转换为 PDF，确保中文字体正确嵌入。

### 3. plantuml.jar（自动下载）

**无需手动安装**。脚本 `puml2pdf.sh` 首次运行时，若检测到 `scripts/` 目录下没有 `plantuml.jar`，会自动下载（~28MB），**优先使用国内 Maven 镜像源**：

1. 阿里云 Maven 镜像（`maven.aliyun.com`）
2. 华为云 Maven 镜像（`mirrors.huaweicloud.com`）
3. GitHub Releases（`github.com`，兜底）

> 若所有镜像均下载失败（网络限制），可手动下载 `plantuml.jar` 放到 `{SKILL_DIR}/scripts/` 目录下。
>
> 手动下载地址:
> - 阿里云: `https://maven.aliyun.com/repository/central/net/sourceforge/plantuml/plantuml/`
> - GitHub: https://github.com/plantuml/plantuml/releases

### 3. curl 或 wget（用于首次下载）

macOS/Linux 通常自带。Windows Git Bash 自带 curl。

### 环境一键检查

```bash
java -version
```

---

## 支持的 UML 图类型

PlantUML **原生支持全部 UML 标准图**，可直接生成：

| 图表类型 | PlantUML 关键字 | 适用场景 |
|----------|----------------|----------|
| 类图 | `@startuml` + `class`/`interface`/`abstract` | 类继承、接口实现、关联/聚合/组合/依赖关系 |
| 序列图 | `@startuml` + `participant`/`actor`/`->` | 交互流程、API 调用链、微服务通信 |
| 状态图 | `@startuml` + `[*]`/`state`/`-->` | 状态机、审批流、订单流转 |
| 活动图 | `@startuml` + `start`/`if`/`while`/`fork` | 业务流程、工作流、算法步骤 |
| 用例图 | `@startuml` + `usecase`/`actor`/`-->` | 系统功能需求、角色权限 |
| 组件图 | `@startuml` + `component`/`interface`/`-->` | 系统架构、模块划分、接口定义 |
| 部署图 | `@startuml` + `node`/`component`/`-->` | 物理部署拓扑、服务器网络 |
| 对象图 | `@startuml` + `object`/`-->` | 运行时对象实例、快照 |
| 实体关系图 | `@startuml` + `entity`/`-->` | 数据库表结构、数据模型 |
| 包图 | `@startuml` + `package`/`-->` | 模块组织、命名空间 |
| 时序图 | `@startuml` + `concise`/`robust`/`@` | 时间线分析、项目排期 |

> PlantUML 还支持甘特图（`@startgantt`）、思维导图（`@startmindmap`）、WBS 工作分解结构（`@startwbs`）等非 UML 图表。这些**不属于标准 UML 图**，但本技能同样支持。

---

## 使用流程

### 第一步：明确需求

与用户确认：
1. **需要哪些 UML 图**（类型 + 业务场景描述）
2. **输出目录**（默认为当前工作目录下的 `diagrams/`）

### 第二步：生成 .puml 文件

在 `{输出目录}/puml/` 下创建 `.puml` 文件，每个图表一个文件。

**文件命名规范**：`{图表类型}-{业务描述}.puml`，如：
- `class-order-system.puml`
- `sequence-login-flow.puml`
- `state-order-lifecycle.puml`
- `component-microservice-arch.puml`
- `deployment-server-topology.puml`
- `usecase-user-permissions.puml`
- `er-ecommerce-schema.puml`

**编写规范**：
- 使用中文标注节点和连线标签，提升可读性
- **必须**在 `@startuml` 后添加中文字体声明：
  ```plantuml
  skinparam defaultFontName "Microsoft YaHei"
  ```
  支持的跨平台中文字体：
  | 平台 | 推荐字体 |
  |------|---------|
  | Windows | `Microsoft YaHei`（微软雅黑）、`SimSun`（宋体） |
  | macOS | `PingFang SC`（苹方）、`Heiti SC`（黑体） |
  | Linux | `Noto Sans CJK SC`、`WenQuanYi Micro Hei`（文泉驿微米黑） |
  > 脚本会自动检测系统可用的中文字体，也可通过 `PLANTUML_CN_FONT` 环境变量覆盖。
- 使用 `skinparam` 设置统一的字体和配色
- 类图使用 `+`/`-`/`#` 标注可见性
- ER 图使用 `<<PK>>`/`<<FK>>` 标注键字段
- 序列图使用 `-->` 同步调用 / `-->>` 异步调用 / `...>>` 返回消息
- 避免单个图表包含超过 30 个节点，过复杂时拆分为多个子图
- 使用 `note` 注释说明关键逻辑

### 第三步：转换为 PDF

运行本技能自带的转换脚本：

```bash
bash {SKILL_DIR}/scripts/puml2pdf.sh {输出目录}/puml/*.puml

# 或使用 -o 自定义 PDF 输出目录（不依赖 puml→pdf 同级推断）
bash {SKILL_DIR}/scripts/puml2pdf.sh -o /path/to/output {输出目录}/puml/*.puml
```

脚本会自动：
1. **首次运行**自动下载 `plantuml.jar`（约 10MB，仅一次）
2. 将生成的 PDF 保存到 `{输出目录}/pdf/` 目录
3. 使用 `-DPLANTUML_LIMIT_SIZE=8192` 确保单页输出
4. 输出每个文件的转换结果

也可单独转换指定文件：
```bash
bash {SKILL_DIR}/scripts/puml2pdf.sh path/to/specific.puml
```

### 第四步：输出总结

```
✅ UML 图生成完成

📁 输出目录: {输出目录}/
├── puml/         ← PlantUML 源文件
│   ├── class-xxx.puml
│   └── ...
└── pdf/          ← 导出的 PDF
    ├── class-xxx.pdf
    └── ...

📊 共生成 X 张图表，全部单页 PDF
```

---

## 转换脚本说明

脚本位于 `{SKILL_DIR}/scripts/puml2pdf.sh`，核心参数：

| 参数 | 作用 |
|------|------|
| `-o <dir>` / `--output <dir>` | 自定义 PDF 输出目录（优先级高于 puml→pdf 同级推断） |
| `-tsvg` | 输出 SVG 格式（避免 PDF 渲染器的 CJK bug） |
| `-charset UTF-8` | 支持 UTF-8 编码（中文等） |
| `-DPLANTUML_LIMIT_SIZE=8192` | 画布最大尺寸 8192px，防止自动分页 |
| `-Djava.awt.headless=true` | 无头模式渲染，避免字体测量异常 |
| `-output <dir>` | 指定 SVG 输出目录（绝对路径，由脚本内部使用） |

> PDF 通过 cairosvg 由 SVG 转换生成，而非 PlantUML 直接输出。这避免了 PlantUML PDF 渲染器对 CJK 文本的 `start=end` 崩溃 bug，同时确保中文字体正确嵌入。

脚本同目录下会缓存 `plantuml.jar`（首次自动下载）。

---

## 与 mermaid-uml 的对比

| 维度 | mermaid-uml | plantuml-uml |
|------|-------------|--------------|
| 渲染引擎 | mmdc + Puppeteer/Chromium | plantuml.jar + Java |
| 输入格式 | `.mmd` | `.puml` |
| UML 覆盖 | 类图、序列图、状态图、ER 图 | 全部 UML 标准图（含用例图、组件图、部署图、活动图等） |
| 单页保证 | 动态扩大 viewport 重试 | `-DPLANTUML_LIMIT_SIZE` + `-tpdf` |
| 环境依赖 | Node.js + Python3 + Chromium | Java 8+ |
| 外部依赖下载 | npm install（手动） | 首次运行自动下载 jar |
| 非 UML 图 | 甘特图、思维导图 | 甘特图、思维导图、WBS 等 |

---

## 重要约束

- **puml 与 pdf 分目录存放**：源文件和导出文件必须分开，保持目录整洁
- **单页保证**：所有 PDF 必须为单页，`-DPLANTUML_LIMIT_SIZE=8192` 确保足够大画布
- **不猜测业务**：图表内容必须基于用户提供的业务描述，不自行编造实体和关系
- **先确认再执行**：图表规划完成后等待用户确认，再生成文件
- **环境检查优先**：执行前先验证 Java 可用，不可用时引导用户安装
- **兼容性**：脚本兼容 macOS、Linux、Windows（Git Bash/WSL），自动选择 curl/wget 下载
