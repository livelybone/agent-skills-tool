# 生成节点清单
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
