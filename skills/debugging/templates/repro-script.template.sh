#!/usr/bin/env bash
# bug-id: <bug-id>          # required, 与 .debug/<bug-id>/ 目录名一致
# 现象: <一句话>
# 触发样本: <input fixture / 命令 / API call>
# 期望:
#   修复前: 退出码非零 (或 stderr 含 <pattern>)
#   修复后: 退出码 0
# 记录实际耗时和命中次数。核对目标断言，环境失败不能算作复现。

set -euo pipefail

# 切到 repo root,使脚本不依赖调用方 cwd
cd "$(dirname "$0")/../.."

# --- (可选) 准备阶段 ---
# 复制 fixture / 启动一次性容器 / 设置最小环境变量
# 不要从 .debug/<bug-id>/ 之外读取临时文件;依赖 fixture 时把 fixture 也放进 .debug/<bug-id>/

# --- repro 命令 ---
# 用断言正确行为的命令替换以下两行。直接保留命令退出码，不要把失败反转成成功。
printf '%s\n' "Replace this placeholder with a regression check" >&2
exit 2
