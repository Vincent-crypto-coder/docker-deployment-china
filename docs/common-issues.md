# Common Issues & Troubleshooting

Docker 在国内环境下的各种疑难杂症及解决方案。

---

## 1. docker load 报 "content digest not found"

**症状**：
```
Error processing tar file(exit status 1): content digest sha256:xxx: not found
```

**原因**：`docker save` 的 tar 包缺少某个 blob layer（传输中断或压缩损坏）。

**解决方案 A：layer 合并重建**

```bash
mkdir -p /tmp/merge && cd /tmp/merge
tar xf ~/Desktop/image.tar

# 读取 manifest 获取 layer 顺序
python3 -c "
import json
with open('manifest.json') as f:
    for l in json.load(f)[0]['Layers']: print(l)
"

# 按顺序解压并合并 layer
mkdir merged
for layer in $(python3 -c "
import json
with open('manifest.json') as f:
    for l in json.load(f)[0]['Layers']: print(l)
"); do
    tar xf \"$layer\" -C merged 2>/dev/null || true
done

# 打包为 rootfs
tar -C merged -cf /tmp/rootfs.tar .

# 提取原始镜像的 ENTRYPOINT/CMD/ENV
python3 -c "
import json
with open('manifest.json') as f:
    m = json.load(f)
    config_digest = m[0]['Config']
with open(config_digest) as f:
    cfg = json.load(f)
    ec = cfg.get('config', {})
    print('ENTRYPOINT:', json.dumps(ec.get('Entrypoint')))
    print('CMD:', json.dumps(ec.get('Cmd')))
    print('ENV:', json.dumps(ec.get('Env')))
    print('WORKDIR:', ec.get('WorkingDir', ''))
"

# 用 Dockerfile 重建（保留元数据）
cat > Dockerfile << 'EOF'
FROM scratch
ADD rootfs.tar /
# 把上面输出的 ENTRYPOINT/CMD/ENV 填在这里
ENTRYPOINT ["..."]
CMD ["..."]
EOF

docker build -t <image>:<tag> .
```

**解决方案 B：用 docker import（快速但丢失元数据）**

```bash
# 快速导入，但丢失 ENTRYPOINT/CMD/ENV
docker import image.tar <image>:<tag>

# 需要手动指定启动命令
docker run --entrypoint /bin/bash <image>:<tag>
```

> ⚠️ `docker import` 会丢失 ENTRYPOINT、CMD、ENV、WORKDIR。方案 A 更可靠。

---

## 2. Elasticsearch OOM Kill（exit code 137）

**症状**：ES 容器反复重启，日志显示 `Killed` 或直接消失。

**原因**：Docker Desktop 内存限制 + ES 默认 JVM 堆太大。

**解决方案**：

```yaml
# docker-compose.yml
services:
  elasticsearch:
    environment:
      - "ES_JAVA_OPTS=-Xms512m -Xmx512m"  # 限制 JVM 堆
    mem_limit: 2g                            # 容器内存上限
```

```bash
# Docker Desktop → Settings → Resources → Memory 调到 8GB+
```

---

## 3. 端口冲突

**症状**：`docker compose up` 报端口已被占用。

**解决方案**：修改 `.env` 中的端口映射：

```bash
# 常见冲突端口和替代方案
WEB_HTTP_PORT=8080        # 代替 80
WEB_HTTPS_PORT=8443       # 代替 443
REDIS_PORT=16379          # 代替 6379
MINIO_PORT=9005           # 代替 9000
MINIO_CONSOLE_PORT=9006   # 代替 9001
ES_PORT=19200             # 代替 9200
MYSQL_PORT=13306          # 代替 3306
```

```bash
# 查看端口占用
lsof -i :3306
netstat -an | grep 3306
```

---

## 4. 容器内下载文件失败（DNS 问题）

**症状**：容器启动时尝试下载 tiktoken 等文件，连接超时。

**原因**：Docker 容器的 DNS 解析不通。

**解决方案 A：修改 Docker DNS**

```json
// ~/.docker/daemon.json
{
  "dns": ["223.5.5.5", "114.114.114.114"]
}
```

**解决方案 B：预下载并挂载**

```bash
# 在本机下载
curl -o cl100k_base.tiktoken \
  https://openaipublic.blob.core.windows.net/encodings/cl100k_base.tiktoken

# 挂载到容器
# docker-compose.yml
volumes:
  - ./cl100k_base.tiktoken:/app/cl100k_base.tiktoken:ro
```

---

## 5. Apple Silicon 平台不兼容

**症状**：`docker compose up` 报 `image with reference ... not found` 或平台不匹配。

**原因**：某些镜像只有 `linux/amd64`，没有 `linux/arm64`。

**解决方案**：

```yaml
# docker-compose.yml
services:
  my-service:
    image: some/amd64-only-image:latest
    platform: linux/amd64  # 强制指定平台
```

> ⚠️ `platform: linux/amd64` 会导致 QEMU 模拟，性能下降约 50-80%。如果性能敏感，考虑用云服务器部署。

---

## 6. docker compose 自动重新拉取

**症状**：本地已有镜像，但 `docker compose up` 还是去远程拉。

**解决方案**：

```yaml
# docker-compose.yml — 每个 service 都加
services:
  my-service:
    image: my-image:latest
    pull_policy: never  # 禁止自动拉取
```

---

## 7. MariaDB 替代 MySQL

MySQL 官方镜像 1GB+，经常拉不下来。MariaDB 兼容且更小：

```yaml
# docker-compose.yml
services:
  db:
    image: mariadb:10.11  # 436MB，通过 daocloud 可拉
    # image: mysql:8.0    # 1GB+，经常拉不下来
```

**注意**：部分 MySQL 特有语法在 MariaDB 上可能不兼容（如 JSON 函数、窗口函数的边界情况）。大部分场景没问题。

---

## 8. Pull 脚本模板

```bash
#!/bin/bash
# pull-with-retry.sh — 自动重试拉取镜像

IMAGE=${1:?Usage: $0 <image>:<tag>}
MIRROR=${2:-docker.m.daocloud.io}
MAX_RETRIES=${3:-10}

FULL_IMAGE="${MIRROR}/library/${IMAGE}"

for i in $(seq 1 $MAX_RETRIES); do
    echo "=== Attempt $i/$MAX_RETRIES: $FULL_IMAGE ==="
    if docker pull "$FULL_IMAGE"; then
        docker tag "$FULL_IMAGE" "$IMAGE"
        echo "✅ Success on attempt $i"
        exit 0
    fi
    echo "❌ Failed, retrying in 3s..."
    sleep 3
done

echo "❌ All $MAX_RETRIES attempts failed"
exit 1
```

---

## 9. 阿里云 Registry 限速

**症状**：连续 pull 多个镜像后，阿里云返回 `403 Forbidden` 或 `toomanyrequests`。

**解决方案**：等 10-15 分钟后重试。或轮换多个 registry：

```bash
# 轮换尝试
for registry in \
  "registry.cn-hangzhou.aliyuncs.com" \
  "registry.cn-shanghai.aliyuncs.com" \
  "swr.cn-north-4.myhuaweicloud.com" \
  "hub.baidubce.com"; do
  echo "Trying $registry..."
  docker pull "$registry/$IMAGE" && break
  sleep 5
done
```
