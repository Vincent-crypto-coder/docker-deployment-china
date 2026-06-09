# Pulling Docker Images in China

在国内拉取 Docker 镜像的完整指南，从最简单到最极端的方案。

## 方案优先级

```
1. 镜像源直拉（小镜像 <500MB）
   ↓ 失败
2. 镜像源 + 自动重试（中等镜像 500MB-2GB）
   ↓ 失败
3. 代理拉取
   ↓ 失败
4. 离线传输（docker save/load）
   ↓ 失败
5. 国内云 registry 找替代镜像
```

---

## 方案 1：DaoCloud 镜像源

最简单的方式，适合官方库的小镜像。

### 临时使用

```bash
docker pull docker.m.daocloud.io/library/mysql:8.0
docker pull docker.m.daocloud.io/library/redis:7
docker pull docker.m.daocloud.io/library/nginx:latest
```

格式：`docker.m.daocloud.io/library/<镜像名>:<标签>`

### 永久配置

编辑 `~/.docker/daemon.json`：

```json
{
  "registry-mirrors": ["https://docker.m.daocloud.io"]
}
```

然后重启 Docker Desktop。

### 局限性

- ❌ 只支持官方库镜像（mysql, redis, nginx 等）
- ❌ 不支持第三方镜像（infiniflow/ragflow, grafana/grafana 等）
- ❌ 大镜像（>500MB）容易 EOF / short read

---

## 方案 2：自动重试拉取

大镜像的核心技巧：**每次重试会缓存已完成的 layer**，多试几次就全下完了。

```bash
# 使用脚本
bash scripts/pull-with-retry.sh docker.m.daocloud.io/library/elasticsearch:8.11.3

# 或手动
for i in $(seq 1 10); do
  echo "=== Attempt $i ==="
  docker pull docker.m.daocloud.io/library/elasticsearch:8.11.3 && break
  sleep 3
done
```

**原理**：Docker pull 是分层的。第一轮下载了 layer A、B、C，D 下载失败；第二轮 A、B、C 显示 `Already exists`，只下载 D。每轮多缓存一点，最终全部完成。

---

## 方案 3：国内云 Registry

第三方镜像只能用国内云 registry：

```bash
# 阿里云（有限速，每次等 10 分钟）
docker pull registry.cn-hangzhou.aliyuncs.com/infiniflow/ragflow:v0.25.6

# 华为云
docker pull swr.cn-north-4.myhuaweicloud.com/infiniflow/ragflow:v0.25.6

# 百度云
docker pull hub.baidubce.com/infiniflow/ragflow:v0.25.6
```

**注意**：阿里云有 IP 级限速，失败后等 10 分钟再试。

---

## 方案 4：代理拉取

如果你有代理（Clash / V2Ray / UniClash）：

```bash
# 临时环境变量
export http_proxy=http://127.0.0.1:7890
export https_proxy=http://127.0.0.1:7890
docker pull <image>:<tag>

# 或者在 daemon.json 中配置
{
  "proxies": {
    "http-proxy": "http://127.0.0.1:7890",
    "https-proxy": "http://127.0.0.1:7890"
  }
}
```

---

## 方案 5：离线传输（docker save/load）

当所有在线方案都失败时：

### 导出（在能访问 Docker Hub 的机器上）

```bash
docker save <image>:<tag> -o image.tar
gzip image.tar  # 通常能压缩 30-50%
```

### 导入（在你的机器上）

```bash
gunzip image.tar.gz
docker load -i image.tar
```

### ⚠️ 验证

导入后务必验证：

```bash
# 检查镜像是否存在
docker images | grep <image>

# 尝试运行
docker run --rm <image>:<tag> echo "OK"
```

如果 `docker load` 报 `content digest ... not found`，说明 tar 包损坏，参考 [Common Issues](common-issues.md)。

---

## 配置 pip 镜像源

Docker 构建时 pip 下载也需要镜像源：

```dockerfile
RUN pip install --no-cache-dir \
    -i https://mirrors.aliyun.com/pypi/simple/ \
    --trusted-host mirrors.aliyun.com \
    -r requirements.txt
```

常用 pip 镜像源：

| 源 | 地址 |
|----|------|
| 阿里云 | `https://mirrors.aliyun.com/pypi/simple/` |
| 清华 | `https://pypi.tuna.tsinghua.edu.cn/simple/` |
| 豆瓣 | `https://pypi.douban.com/simple/` |
| 中科大 | `https://pypi.mirrors.ustc.edu.cn/simple/` |

---

## 常见错误速查

| 错误 | 原因 | 解决 |
|------|------|------|
| `TLS handshake timeout` | Docker Hub 被墙 | 用镜像源 |
| `unexpected EOF` | 大文件传输中断 | 重试（方案 2） |
| `short read: expected N bytes` | 镜像源超时 | 重试 |
| `403 Forbidden` | 阿里云限速 | 等 10 分钟重试 |
| `manifest unknown` | 镜像源没有这个镜像 | 换源或离线 |
| `connection refused` | 镜像源挂了 | 换源 |
