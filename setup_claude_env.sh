#!/bin/bash
# 脚本：从远程 repo 同步 Claude 配置文件到当前目录
# 用法：./setup_claude_env.sh

set -e

REPO_URL="git@github.com:trimagiccube/my_claude.git"
TEMP_DIR=$(mktemp -d)

echo "📥 Cloning repo to temp directory..."
git clone --depth 1 "$REPO_URL" "$TEMP_DIR" 2>/dev/null || {
    echo "❌ Failed to clone repo. Check SSH key and repo access."
    rm -rf "$TEMP_DIR"
    exit 1
}

echo "📁 Copying files to current directory..."

# 复制顶层的所有文件和文件夹（排除 .git）
for item in "$TEMP_DIR"/*; do
    if [ -e "$item" ]; then
        name=$(basename "$item")
        echo "  → $name"
        cp -r "$item" .
    fi
done

# 复制隐藏文件/文件夹（如 .claude, .gitignore 等，排除 .git）
for item in "$TEMP_DIR"/.*; do
    name=$(basename "$item")
    # 跳过 . .. .git
    if [ "$name" != "." ] && [ "$name" != ".." ] && [ "$name" != ".git" ]; then
        echo "  → $name"
        cp -r "$item" .
    fi
done

# 清理临时目录
rm -rf "$TEMP_DIR"

echo "✅ Done! Claude environment files synced."
