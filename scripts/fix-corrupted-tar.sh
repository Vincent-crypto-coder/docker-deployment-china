#!/bin/bash
#
# fix-corrupted-tar.sh — 修复损坏的 docker save tar 包
#
# 用法:
#   bash fix-corrupted-tar.sh <image.tar> <output_image:tag>
#
# 当 docker load 报 "content digest not found" 时使用
#
set -euo pipefail

TAR_FILE="${1:?Usage: $0 <image.tar> <output_image:tag>}"
OUTPUT_IMAGE="${2:?Please specify output image name:tag}"
WORK_DIR="/tmp/docker-fix-$$"

echo "🔧 Fixing corrupted tar: $TAR_FILE"
echo "📦 Output image: $OUTPUT_IMAGE"
echo ""

mkdir -p "$WORK_DIR"
cd "$WORK_DIR"

# Step 1: 解压 tar
echo "📂 Extracting tar..."
tar xf "$TAR_FILE"

# Step 2: 检查 manifest
if [ ! -f manifest.json ]; then
    echo "❌ No manifest.json found — this might not be a valid docker save tar"
    exit 1
fi

# Step 3: 提取 layer 顺序
echo "📋 Reading manifest..."
LAYERS=$(python3 -c "
import json
with open('manifest.json') as f:
    m = json.load(f)
    for layer in m[0]['Layers']:
        print(layer)
")

echo "   Found $(echo "$LAYERS" | wc -l | tr -d ' ') layers"

# Step 4: 按顺序合并 layer
echo "🔗 Merging layers..."
mkdir -p merged
for layer in $LAYERS; do
    echo "   Extracting: $layer"
    tar xf "$layer" -C merged 2>/dev/null || true
done

# Step 5: 打包 rootfs
echo "📦 Creating rootfs.tar..."
tar -C merged -cf "$WORK_DIR/rootfs.tar" .

# Step 6: 提取镜像配置
echo "⚙️ Extracting image config..."
CONFIG_DIGEST=$(python3 -c "
import json
with open('manifest.json') as f:
    print(json.load(f)[0]['Config'])
")

python3 -c "
import json, sys
with open('$CONFIG_DIGEST') as f:
    cfg = json.load(f)
    ec = cfg.get('config', {})
    entrypoint = json.dumps(ec.get('Entrypoint', []))
    cmd = json.dumps(ec.get('Cmd', []))
    env = ec.get('Env', [])
    workdir = ec.get('WorkingDir', '')
    user = ec.get('User', '')

print(f'ENTRYPOINT: {entrypoint}')
print(f'CMD: {cmd}')
print(f'WORKDIR: {workdir}')
print(f'USER: {user}')
print('ENV:')
for e in env:
    print(f'  {e}')
"

# Step 7: 生成 Dockerfile
echo ""
echo "📝 Generated Dockerfile:"
cat > Dockerfile << EOF
FROM scratch
ADD rootfs.tar /
# Copy these from the output above:
$(python3 -c "
import json
with open('$CONFIG_DIGEST') as f:
    cfg = json.load(f)
    ec = cfg.get('config', {})
    ep = ec.get('Entrypoint')
    cmd = ec.get('Cmd')
    wd = ec.get('WorkingDir')
    user = ec.get('User')
    env = ec.get('Env', [])
lines = []
if ep: lines.append(f'ENTRYPOINT {json.dumps(ep)}')
if cmd: lines.append(f'CMD {json.dumps(cmd)}')
if wd: lines.append(f'WORKDIR {wd}')
if user: lines.append(f'USER {user}')
for e in env:
    k, v = e.split('=', 1) if '=' in e else (e, '')
    lines.append(f'ENV {k}={v}')
print('\n'.join(lines))
")
EOF

cat Dockerfile
echo ""

# Step 8: 构建
echo ""
echo "🔨 Building image: $OUTPUT_IMAGE"
docker build -t "$OUTPUT_IMAGE" .

# 清理
rm -rf "$WORK_DIR"

echo ""
echo "✅ Fixed! Image: $OUTPUT_IMAGE"
docker images --format "   {{.Repository}}:{{.Tag}} ({{.Size}})" | grep "$(echo "$OUTPUT_IMAGE" | cut -d: -f1)"
echo ""
echo "💡 Test with: docker run --rm $OUTPUT_IMAGE echo OK"
