# RAGFlow 国内部署实战记录

一个真实案例：在中国网络环境下部署 RAGFlow（1.2GB+ 多容器应用）。

## 背景

RAGFlow 是一个开源 RAG（检索增强生成）系统，依赖：
- RAGFlow 主应用（~1.2GB）
- Elasticsearch（~1.2GB）
- MySQL 8.0（~1GB）
- Redis（~100MB）
- MinIO（~200MB）

总镜像大小 ~3.5GB，在国内网络环境下几乎不可能一次性拉完。

## 部署过程

### Step 1：拉取基础服务（小镜像）

```bash
# Redis、MinIO 通过 daocloud 重试可以拉下来
bash scripts/pull-with-retry.sh redis:7
bash scripts/pull-with-retry.sh minio/minio:latest
```

### Step 2：MySQL → MariaDB

MySQL 8.0 镜像 1GB+，多次重试仍然 EOF。改用 MariaDB：

```bash
docker pull docker.m.daocloud.io/library/mariadb:10.11
docker tag docker.m.daocloud.io/library/mariadb:10.11 mariadb:10.11
```

修改 docker-compose.yml：

```yaml
# 原始
# image: mysql:8.0
# 改为
image: mariadb:10.11
```

**注意**：RAGFlow 的初始化脚本基本兼容 MariaDB，但 `mysql_migration.py` 可能需要从源码挂载。

### Step 3：Elasticsearch（大镜像分层重试）

```bash
# daocloud 重试 15 次
bash scripts/pull-with-retry.sh elasticsearch:8.11.3 docker.m.daocloud.io 15
```

如果还是不行，找一台能访问 Docker Hub 的机器：

```bash
# 在海外机器/有代理的机器上
docker save elasticsearch:8.11.3 -o es.tar && gzip es.tar

# 传输到目标机器
scp es.tar.gz user@target:/tmp/

# 在目标机器上
gunzip es.tar.gz && docker load -i es.tar
```

### Step 4：RAGFlow 主应用

通过阿里云 registry：

```bash
docker pull registry.cn-hangzhou.aliyuncs.com/infiniflow/ragflow:v0.25.0
```

如果被限速（403），等 10 分钟再试。

### Step 5：配置修改

```yaml
# docker-compose.yml 关键配置
services:
  ragflow:
    pull_policy: never              # 防止重新拉取
    platform: linux/amd64           # Apple Silicon 必须
    dns:
      - 223.5.5.5
      - 114.114.114.114

  elasticsearch:
    environment:
      - "ES_JAVA_OPTS=-Xms512m -Xmx512m"  # 防 OOM
    pull_policy: never

  mysql:
    image: mariadb:10.11            # 替代 MySQL
    pull_policy: never
```

```bash
# .env 端口映射（避免冲突）
SVR_WEB_HTTP_PORT=8080
REDIS_PORT=16379
MINIO_PORT=9005
ES_PORT=19200
```

### Step 6：解决 tiktoken 下载问题

RAGFlow 启动时会下载 `cl100k_base.tiktoken`，在国内 DNS 解析不通：

```bash
# 预下载
curl -o cl100k_base.tiktoken \
  https://openaipublic.blob.core.windows.net/encodings/cl100k_base.tiktoken

# 挂载到容器
# docker-compose.yml
volumes:
  - ./cl100k_base.tiktoken:/ragflow/cl100k_base.tiktoken:ro
```

## 最终结果

- ✅ 所有 5 个容器正常运行
- ✅ Web UI 可访问（localhost:8080）
- ✅ 文档问答功能正常
- 镜像总大小：~3.5GB
- 部署耗时：~2 小时（含排查问题时间）

## 教训

1. **不要死磕一个方案**：daocloud 不行就试阿里云，阿里云不行就离线传输
2. **MariaDB 是好替代**：MySQL 镜像太大，MariaDB 兼容且小
3. **ES 内存一定要限制**：默认配置会吃掉所有内存
4. **DNS 问题容易被忽略**：容器内 DNS 不通会导致各种奇怪的启动失败
5. **pull_policy: never 是保命配置**：防止 compose 自作主张去拉镜像
