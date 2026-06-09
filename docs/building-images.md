# Building Docker Images in China

在国内构建自定义 Docker 镜像的完整方案。核心思路：**在本机预下载所有依赖，构建时完全离线**。

## 核心问题

Dockerfile 中的三座大山：

| 步骤 | 被墙的目标 | 表现 |
|------|-----------|------|
| `apt-get update` | `deb.debian.org` | 挂起 7 分钟后失败 |
| `pip install torch` | PyPI / pytorch.org | 700MB 下载中途断开 |
| `FROM python:3.11` | Docker Hub | 拉不到基础镜像 |

## 解决策略

```
┌─────────────────────────────────────────────────┐
│  本机（有网络/代理）                              │
│  1. pip download --platform linux_xxx wheels/    │
│  2. docker pull 基础镜像（通过镜像源）             │
└────────────────┬────────────────────────────────┘
                 │ COPY wheels/ .
                 ▼
┌─────────────────────────────────────────────────┐
│  Docker Build（可完全离线）                       │
│  1. FROM python:3.11-slim（本地已有）              │
│  2. pip install --find-links /tmp/wheels          │
│  3. 不需要 apt、不需要联网                        │
└─────────────────────────────────────────────────┘
```

---

## Step 1：获取基础镜像

```bash
# Python 基础镜像（通过镜像源）
docker pull docker.m.daocloud.io/library/python:3.11-slim

# 重新打标签
docker tag docker.m.daocloud.io/library/python:3.11-slim python:3.11-slim
```

---

## Step 2：预下载 Python Wheels

### PyTorch（CPU-only，~150MB vs 完整版 700MB+）

```bash
# macOS Apple Silicon → Docker 用 aarch64
pip download torch \
  --only-binary=:all: \
  --platform manylinux_2_28_aarch64 \
  --python-version 311 \
  --implementation cp --abi cp311 \
  --extra-index-url https://download.pytorch.org/whl/cpu \
  --dest ./wheels/

# Linux x86_64 服务器
pip download torch \
  --only-binary=:all: \
  --platform manylinux_2_28_x86_64 \
  --python-version 311 \
  --implementation cp --abi cp311 \
  --extra-index-url https://download.pytorch.org/whl/cpu \
  --dest ./wheels/
```

### 其他依赖

```bash
# 使用阿里云镜像源 + --no-deps（避免依赖递归下载）
pip download \
  -i https://mirrors.aliyun.com/pypi/simple/ \
  --dest ./wheels/ --no-deps \
  streamlit pymupdf sentence-transformers faiss-cpu \
  numpy requests openai fastapi uvicorn
```

### 使用脚本批量下载

```bash
# 从 requirements.txt 批量下载
bash scripts/download-wheels.sh requirements.txt ./wheels
```

---

## Step 3：Dockerfile 模板

### 纯 Python 应用

```dockerfile
FROM python:3.11-slim
WORKDIR /app

COPY wheels/ /tmp/wheels/
RUN pip install --no-cache-dir \
    --find-links /tmp/wheels \
    --index-url https://mirrors.aliyun.com/pypi/simple/ \
    --trusted-host mirrors.aliyun.com \
    streamlit fastapi uvicorn pymupdf \
    && rm -rf /tmp/wheels

COPY . /app/
EXPOSE 8501
CMD ["streamlit", "run", "app.py", "--server.port=8501", "--server.address=0.0.0.0"]
```

### ML 应用（含模型文件）

```dockerfile
FROM python:3.11-slim
WORKDIR /app

COPY wheels/ /tmp/wheels/
RUN pip install --no-cache-dir \
    --find-links /tmp/wheels \
    --index-url https://mirrors.aliyun.com/pypi/simple/ \
    --trusted-host mirrors.aliyun.com \
    torch sentence-transformers faiss-cpu \
    && rm -rf /tmp/wheels

# 模型文件单独 COPY（利用 Docker 缓存）
COPY models/ /app/models/
COPY data/ /app/data/
COPY app/ /app/

EXPOSE 8501
CMD ["streamlit", "run", "app/main.py", "--server.port=8501", "--server.address=0.0.0.0"]
```

---

## Step 4：构建

```bash
# 使用 BuildKit 加速（缓存 pip 下载层）
DOCKER_BUILDKIT=1 docker build --progress=plain -t my-app:latest .

# 完全离线构建（不访问网络）
docker build --no-network -t my-app:latest .
```

---

## 常见问题

### `apt-get update` 挂起

**不要用 apt**。Python 官方镜像 `python:3.11-slim` 已经包含了 pip 和基础工具。绝大多数 Python 包都有预编译 wheel，不需要 `build-essential`。

### `pip --platform` 报错 "must set --no-deps"

`--platform` 和依赖解析冲突，加 `--no-deps` 即可。实际安装时 `--find-links` 会正确解析依赖。

### macOS wheel ≠ Linux wheel

`pip download` 默认下载当前平台的 wheel。构建 Docker 镜像必须用 `--platform manylinux_2_28_aarch64`（Apple Silicon）或 `manylinux_2_28_x86_64`（Intel）。

### 构建后镜像太大

```bash
# 多阶段构建：构建阶段和运行阶段分离
FROM python:3.11-slim AS builder
COPY wheels/ /tmp/wheels/
RUN pip install --no-cache-dir --find-links /tmp/wheels -r /tmp/requirements.txt

FROM python:3.11-slim
COPY --from=builder /usr/local/lib/python3.11/site-packages /usr/local/lib/python3.11/site-packages
COPY app/ /app/
```
