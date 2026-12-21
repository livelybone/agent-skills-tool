# 在本机比较视觉方案

只在用户同意用可视化、允许创建本机临时文件和进程时启用。文本足够就直接回复。
该预览没有访问认证。只放脱敏的静态示例，不加载外部追踪资源，禁止放凭据、真实用户数据和未审查脚本。

## 启动与范围

在本技能目录运行 `bash scripts/start-server.sh`。默认监听 `127.0.0.1`，创建独立临时目录。
宿主需要前台进程时用 `--foreground` 并保留会话句柄。获准持久化时可加 `--project-dir "$PROJECT_DIR"`。
读取 `server-started` 给出的 `url`、`screen_dir` 和 `state_dir`，以返回路径为准。

连接失败先查进程和本机地址。`--url-host` 只改变展示地址。
只有明确授权向指定网络开放且已确认访问隔离时，才同时指定 `--host` 和 `--allow-nonlocal`。
避免在公共网络上暴露未认证预览。无法确认条件时保留文字方案。

## 展示和反馈

在 `screen_dir` 写下一个 HTML 文件，页面展示最近修改的文件。向用户说明要比较的差异并提供地址。
读取 `state_dir/events` 时只把点击当作补充线索，核对当前画面和用户实际答复。
点击不会授权派工、写入项目或发布。无需浏览器时按下文停止预览。

## Writing Content Fragments

Write just the content that goes inside the page. The server wraps it in the frame template automatically (header, theme CSS, selection indicator, and all interactive infrastructure).

**Minimal example:**

```html
<h2>Which layout works better?</h2>
<p class="subtitle">Consider readability and visual hierarchy</p>

<div class="options">
  <div class="option" data-choice="a" onclick="toggleSelect(this)">
    <div class="letter">A</div>
    <div class="content">
      <h3>Single Column</h3>
      <p>Clean, focused reading experience</p>
    </div>
  </div>
  <div class="option" data-choice="b" onclick="toggleSelect(this)">
    <div class="letter">B</div>
    <div class="content">
      <h3>Two Column</h3>
      <p>Sidebar navigation with main content</p>
    </div>
  </div>
</div>
```

That's it. No `<html>`, no CSS, no `<script>` tags needed. The server provides all of that.

## CSS Classes Available

The frame template provides these CSS classes for your content:

### Options (A/B/C choices)

```html
<div class="options">
  <div class="option" data-choice="a" onclick="toggleSelect(this)">
    <div class="letter">A</div>
    <div class="content">
      <h3>Title</h3>
      <p>Description</p>
    </div>
  </div>
</div>
```

**Multi-select:** Add `data-multiselect` to the container to let users select multiple options. Each click toggles the item. The indicator bar shows the count.

```html
<div class="options" data-multiselect>
  <!-- same option markup — users can select/deselect multiple -->
</div>
```

### Cards (visual designs)

```html
<div class="cards">
  <div class="card" data-choice="design1" onclick="toggleSelect(this)">
    <div class="card-image"><!-- mockup content --></div>
    <div class="card-body">
      <h3>Name</h3>
      <p>Description</p>
    </div>
  </div>
</div>
```

### Mockup container

```html
<div class="mockup">
  <div class="mockup-header">Preview: Dashboard Layout</div>
  <div class="mockup-body"><!-- your mockup HTML --></div>
</div>
```

### Split view (side-by-side)

```html
<div class="split">
  <div class="mockup"><!-- left --></div>
  <div class="mockup"><!-- right --></div>
</div>
```

### Pros/Cons

```html
<div class="pros-cons">
  <div class="pros"><h4>Pros</h4><ul><li>Benefit</li></ul></div>
  <div class="cons"><h4>Cons</h4><ul><li>Drawback</li></ul></div>
</div>
```

### Mock elements (wireframe building blocks)

```html
<div class="mock-nav">Logo | Home | About | Contact</div>
<div style="display: flex;">
  <div class="mock-sidebar">Navigation</div>
  <div class="mock-content">Main content area</div>
</div>
<button class="mock-button">Action Button</button>
<input class="mock-input" placeholder="Input field">
<div class="placeholder">Placeholder area</div>
```

### Typography and sections

- `h2` — page title
- `h3` — section heading
- `.subtitle` — secondary text below title
- `.section` — content block with bottom margin
- `.label` — small uppercase label text

## Browser Events Format

When the user clicks options in the browser, their interactions are recorded to `$STATE_DIR/events` (one JSON object per line). The file is cleared automatically when you push a new screen.

```jsonl
{"type":"click","choice":"a","text":"Option A - Simple Layout","timestamp":1706000101}
{"type":"click","choice":"c","text":"Option C - Complex Grid","timestamp":1706000108}
{"type":"click","choice":"b","text":"Option B - Hybrid","timestamp":1706000115}
```

没有记录可能是尚未操作、断线或已切换画面。最后一次点击不代表确认。
只比较有实际差异的选项，使用获准的本机材料。反馈改变内容时保留上一版并写入新文件。

## File Naming

- Use semantic names: `platform.html`, `visual-style.html`, `layout.html`
- Never reuse filenames — each screen must be a new file
- For iterations: append version suffix like `layout-v2.html`, `layout-v3.html`
- Server serves newest file by modification time

## 结束

将 `SESSION_DIR` 设为返回的 `state_dir` 的父目录，运行 `bash scripts/stop-server.sh "$SESSION_DIR"`。
确认收到停止回执。持久化目录保留，默认临时会话仅在确认正常停止后清理。
旧会话或状态不明时先核实，不能根据旧 PID 终止进程或删除目录。

## Reference

- Frame template (CSS reference): `scripts/frame-template.html`
- Helper script (client-side): `scripts/helper.js`
