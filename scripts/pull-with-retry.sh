#!/bin/bash
#
# pull-with-retry.sh — 国内环境下自动重试拉取 Docker 镜像
#
# 用法:
#   bash pull-with-retry.sh <image>:<tag> [mirror] [max_retries]
#
# 示例:
#   bash pull-with-retry.sh mysql:8.0
#   bash pull-with-retry.sh elasticsearch:8.11.3 docker.m.daocloud.io 15
#   bash pull-with-retry.sh infiniflow/ragflow:v0.25.6 registry.cn-hangzhou.aliyuncs.com
#
set -euo pipefail

IMAGE="${1:?Usage: $0 <image>:<tag> [mirror] [max_retries]}"
MIRROR="${2:-docker.m.daocloud.io}"
MAX_RETRIES="${3:-10}"

# 判断是否为官方库镜像（没有 / 的是官方库）
if [[ "$IMAGE" == *"/"* ]]; then
    FULL_IMAGE="${MIRROR}/${IMAGE}"
else
    FULL_IMAGE="${MIRROR}/library/${IMAGE}"
fi

echo "🐳 Pulling: $IMAGE"
echo "🪞 Mirror:  $MIRROR"
echo "🔄 Max retries: $MAX_RETRIES"
echo ""

for i in $(seq 1 "$MAX_RETRIES"); do
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "📡 Attempt $i/$MAX_RETRIES"
    echo "   Pulling: $FULL_IMAGE"
    echo ""

    if docker pull "$FULL_IMAGE" 2>&1; then
        # 重新打原始标签
        if [[ "$FULL_IMAGE" != "$IMAGE" ]]; then
            docker tag "$FULL_IMAGE" "$IMAGE" 2>/dev/null || true
        fi
        echo ""
        echo "✅ Success on attempt $i!"
        echo "   Image tagged as: $IMAGE"
        docker images --format "   {{.Repository}}:{{.Tag}} ({{.Size}})" | grep "$(echo "$IMAGE" | cut -d: -f1)"
        exit 0
    fi

    echo ""
    echo "❌ Attempt $i failed"
    if [ "$i" -lt "$MAX_RETRIES" ]; then
        echo "   Waiting 3s before retry..."
        sleep 3
    fi
done

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "❌ All $MAX_RETRIES attempts failed for: $IMAGE"
echo ""
echo "💡 建议尝试:"
echo "   1. 换一个镜像源: $0 $IMAGE registry.cn-hangzhou.aliyuncs.com"
echo "   2. 用代理: http_proxy=http://127.0.0.1:7890 docker pull $IMAGE"
echo "   3. 离线传输: docker save + gzip + scp + docker load"
exit 1
