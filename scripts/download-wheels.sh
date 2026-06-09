#!/bin/bash
#
# download-wheels.sh — 预下载 Python wheels 用于离线 Docker 构建
#
# 用法:
#   bash download-wheels.sh <requirements.txt> <output_dir> [platform]
#
# 示例:
#   bash download-wheels.sh requirements.txt ./wheels
#   bash download-wheels.sh requirements.txt ./wheels manylinux_2_28_x86_64
#
set -euo pipefail

REQ_FILE="${1:?Usage: $0 <requirements.txt> <output_dir> [platform]}"
OUTPUT_DIR="${2:?Please specify output directory}"
PLATFORM="${3:-}"  # 自动检测如果未指定

# 自动检测平台
if [ -z "$PLATFORM" ]; then
    ARCH=$(uname -m)
    if [ "$ARCH" = "arm64" ]; then
        PLATFORM="manylinux_2_28_aarch64"
    else
        PLATFORM="manylinux_2_28_x86_64"
    fi
fi

echo "📦 Requirements: $REQ_FILE"
echo "📂 Output dir:   $OUTPUT_DIR"
echo "🖥️  Platform:     $PLATFORM"
echo ""

mkdir -p "$OUTPUT_DIR"

# Step 1: 下载 PyTorch CPU-only（如果 requirements 中有 torch）
if grep -qE "^torch|^pytorch" "$REQ_FILE" 2>/dev/null; then
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "🔥 Downloading PyTorch CPU-only (~150MB)..."
    pip download torch \
        --only-binary=:all: \
        --platform "$PLATFORM" \
        --python-version 311 \
        --implementation cp --abi cp311 \
        --extra-index-url https://download.pytorch.org/whl/cpu \
        --dest "$OUTPUT_DIR" \
        2>&1 || echo "⚠️ PyTorch download failed, try manually"
    echo ""
fi

# Step 2: 下载其他依赖
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "📥 Downloading other packages..."
pip download \
    -r "$REQ_FILE" \
    -i https://mirrors.aliyun.com/pypi/simple/ \
    --trusted-host mirrors.aliyun.com \
    --dest "$OUTPUT_DIR" \
    --no-deps \
    2>&1 || {
        echo "⚠️ Some packages failed. Trying without --no-deps..."
        pip download \
            -r "$REQ_FILE" \
            -i https://mirrors.aliyun.com/pypi/simple/ \
            --trusted-host mirrors.aliyun.com \
            --dest "$OUTPUT_DIR" \
            2>&1 || echo "⚠️ Some packages may have failed"
    }

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "✅ Download complete!"
echo ""
echo "📊 Downloaded files:"
ls -lh "$OUTPUT_DIR"/*.whl "$OUTPUT_DIR"/*.tar.gz 2>/dev/null | awk '{print "   " $NF " (" $5 ")"}'
echo ""
echo "📁 Total size: $(du -sh "$OUTPUT_DIR" | cut -f1)"
echo ""
echo "💡 Next steps:"
echo "   1. Copy wheels/ into your Docker build context"
echo "   2. Use --find-links /tmp/wheels in your Dockerfile"
echo "   3. Build with: docker build --no-network -t my-app ."
