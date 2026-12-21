---
name: figma-export
description: 从明确的 Figma 设计或节点导出图标和图片到本地，核对清单与 PNG 文件。只看样式、还原布局或提供链接不切图，默认不向压缩服务上传。
metadata:
  version: 1.0.0
---

# 导出指定的 Figma 资源

只处理用户指定的设计、节点、输出目录和格式。只询问间距、字号、颜色或实现布局时不要调用导出脚本。
访问设计、保存文件和向第三方上传是不同动作。默认导出本地 PNG，不启用 Tinify。
只要求清单或只读时，给出候选节点和缺口，不创建缓存、下载文件或启动脚本。

## 前置条件

- 使用已授权的 Figma 工具识别节点。已有可信清单时复核其来源、版本、根节点与本次范围。
- 脚本自行解析 `FIGMA_TOKEN`，依次查环境变量、可信项目根目录的 `.env` 和 `~/.config/figma/token`。
  不在对话、日志、命令行或提交中展示令牌，禁止读取并转贴密钥。缺少时说明需本地配置。
- 脚本支持 PNG 2 倍图。要求其他格式时先说明差异，不静默替换格式、改脚本或安装新工具。

## 流程

### Step 1: 解析 Figma URL

从用户提供的 Figma URL 中解析 `fileKey` 和 `nodeId`：

```
https://www.figma.com/design/<fileKey>/...?node-id=<nodeId>
```

### Step 2: 识别资源

**复用清单**。只有设计版本、节点和本次选择范围均吻合时才复用缓存。不能确认时重新核实节点，不沿用上次批量勾选。

典型场景：
- 上一次切图已经生成过同一节点的 `nodes-<fileKey>-<nodeId>.json`
- agent 在更早步骤已经完成节点识别并产出了结构化清单
- 用户明确指定“切头像、切这几个图标”，且现有 `nodes-<fileKey>-<nodeId>.json` 已能覆盖这些资源

**标准路径**：通过 Figma MCP 插件获取节点信息（有截图辅助 agent 识别）：

1. 调用 `get_design_context` — 获取截图 + 节点结构 + 样式信息
2. 调用 `get_metadata` — 获取完整节点树（id、name、type、尺寸）

Agent 结合截图和节点树识别需要导出的资源：
- 独立图片节点（Image、Ellipse with fill）
- icon 组件（小尺寸的 Frame/Group，含 Vector 子节点）
- logo/mascot（较大的复合节点）
- 复合 icon（如 Google logo 由多个 Vector 组成）：**选择父节点**而非子 Vector

阴影处理规则：
- 默认**不要导出阴影**；阴影应在代码里实现（如 CSS `box-shadow`、`filter: drop-shadow(...)`、Canvas 绘制逻辑）
- 选点时优先选择**不包含阴影效果**的主体节点，而不是带阴影的外层容器
- 如果主体和阴影在 Figma 中可分离，只导出主体；不要为了保留阴影扩大导出范围
- 如果阴影已经烘焙进位图、无法通过换节点排除，先明确告知用户当前资源无法无损去阴影，再决定是否继续导出

### Step 3: 生成 nodes 缓存

需要实际导出时，将候选节点写入允许的私有工作目录，保留供脚本回写状态的清单。不要覆盖用户原始清单，避免把设计标识和缓存提交到仓库。

建议命名：

```text
.figma-export/nodes-<fileKey>-<nodeId>.json
```

最小结构：

```json
{
  "schemaVersion": 1,
  "generatedAt": "2026-04-01T20:00:00+0800",
  "source": {
    "fileKey": "ocg7X11AMN1RP4VXjdfS1a",
    "rootNodeId": "859:3392",
    "version": "optional",
    "lastModified": "optional"
  },
  "analysis": {
    "tool": "figma-mcp",
    "status": "completed"
  },
  "nodes": [
    {
      "id": "859:3578",
      "name": "Frame",
      "type": "FRAME",
      "width": 18,
      "height": 18,
      "export": {
        "selected": true,
        "reason": "workspace icon",
        "fileName": "icon-workspace",
        "format": "png",
        "scale": 2,
        "status": "pending",
        "outputPath": "",
        "lastExportedAt": "",
        "error": ""
      }
    }
  ]
}
```

规则：
- `nodes` 只存**候选可导出节点**，不要缓存 Figma 原始整包响应
- `export.selected=true` 表示本次要切图
- `export.fileName` 必须是 kebab-case（仅小写字母、数字、连字符 `-`），脚本自动追加 `@2x.png`
- `export.format` 当前仅支持 `png`，`export.scale` 当前仅支持 `2`
- 导出节点不应仅为了保留阴影而选择外层容器；若阴影来自 Figma effect，应在代码层重建
- 补切或重切时重新确认 `selected` 集合、节点 ID 和文件名唯一性，避免同名覆盖

### Step 4 仅导出请求的资源

`SKILL_DIR` 指向受信的技能安装目录。将 `OUTPUT_DIR` 指向本次私有的空目录，`NODES_JSON` 指向
本次清单副本，`FILE_KEY` 来自已核对的设计。正常导出只传三个参数。

```bash
bash "$SKILL_DIR/scripts/export.sh" "$FILE_KEY" "$NODES_JSON" "$OUTPUT_DIR"
```

脚本请求 Figma 生成 2 倍 PNG，下载、核对签名并回写节点状态。旧数组清单兼容但不回写。
仅当用户允许把这些文件传给 Tinify 时，才可将受信的 tinify 技能目录作为第四个参数。
只允许访问原设计、数据不得离机或范围不清时禁止传第四个参数。已有密钥不代表许可。

### Step 5 逐项核对

将选中节点与返回的文件、失败项、格式、非零大小及实际图像逐项对应。缺图、错误格式、
同名冲突或 SVG 回退不能计作 PNG 成功。下载成功与压缩成功分开报告。
确认后仅把本次需要的文件交付到指定目录。默认按组件就近放置，覆盖已有文件须在授权范围内。
若保留清单，同步核对最终路径。失败时只重试缺项，不以脚本退出码或目录里的旧文件判断成功。

## 错误处理

| 步骤 | 失败场景 | 处理方式 |
|------|---------|---------|
| Step 1 | Figma URL 格式不合法 | 提示用户检查 URL |
| Step 2 | MCP `get_design_context` / `get_metadata` 失败 | 检查 Figma MCP 插件是否已连接，提示用户排查 |
| Step 2 | 未识别到可导出的资源节点 | 告知用户，请求手动指定 node ID |
| Step 4 | `FIGMA_TOKEN` 缺失 | 提示在本机安全配置，不在对话接收或回显 |
| Step 4 | `export.sh` 部分节点导出失败 | 脚本记录失败项（`failed` 字段），其余正常处理，agent 汇总报告 |
| Step 4 | `export.format` 不是 `png` 或 `export.scale` 不是 `2` | 报告支持范围和未完成项 |
| Step 4 | SVG 转 PNG 失败 | 保留 `.svg` 文件，报告给用户 |
| Step 4 | Tinify API Key 缺失 | 自动跳过压缩，保留未压缩文件 |
