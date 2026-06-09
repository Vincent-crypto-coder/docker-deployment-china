<p align="center">
  <img src="https://img.shields.io/badge/Docker-China%20Network-blue?style=for-the-badge&logo=docker" alt="Docker China">
  <img src="https://img.shields.io/badge/Platform-Linux%20%7C%20macOS-lightgrey?style=for-the-badge" alt="Platform">
  <img src="https://img.shields.io/github/stars/Vincent-crypto-coder/docker-deployment-china?style=for-the-badge&logo=github" alt="Stars">
  <img src="https://img.shields.io/github/license/Vincent-crypto-coder/docker-deployment-china?style=for-the-badge" alt="License">
</p>

<h1 align="center">🐳 Docker Deployment in China</h1>

<p align="center">
  <b>在被墙的网络环境下，把 Docker 用起来的完整指南</b><br>
  <sub>Pull images · Build images · Deploy apps · Solve every edge case</sub>
</p>

---

## 🤔 Why This Repo?

在中国大陆做开发，Docker 几乎处处碰壁：

| 问题 | 表现 |
|------|------|
| Docker Hub 被墙 | `docker pull` 超时 / TLS handshake timeout |
| 镜像源不稳定 | daocloud、阿里云经常 EOF / short read |
| Debian 仓库被墙 | `apt-get update` 在 Dockerfile 里必死 |
| 大镜像下载中断 | PyTorch 700MB、ES 1.2GB 下到一半断了 |
| `docker save/load` 损坏 | 同事传的 tar 包导入报 digest error |

这个仓库把**所有解决方案**整理成了一套可操作的流程，从最简单到最极端的情况都覆盖了。

## 📖 目录

| 文档 | 内容 |
|------|------|
| [Pulling Images](docs/pulling-images.md) | 国内拉取镜像的所有方法（镜像源、重试、代理、离线） |
| [Building Images](docs/building-images.md) | 在国内构建自定义镜像（wheel 预下载、跳过 apt、BuildKit） |
| [Common Issues](docs/common-issues.md) | 疑难杂症排查手册（损坏的 tar、端口冲突、OOM 等） |
| [Templates](templates/) | 可直接使用的 Dockerfile 和 docker-compose 模板 |

## 🚀 Quick Start

### 情况 1：只想拉个镜像

```bash
# 用 daocloud 镜像源，自动重试 10 次
bash scripts/pull-with-retry.sh mysql:8.0
```

### 情况 2：要构建自定义 Python 镜像

```bash
# 1. 预下载 Linux wheels（在本机执行）
bash scripts/download-wheels.sh requirements.txt ./wheels

# 2. 用模板 Dockerfile 构建
cp templates/Dockerfile.python ./Dockerfile
docker build -t my-app .
```

### 情况 3：镜像太大下载不了

```bash
# 找一台能访问 Docker Hub 的机器（海外/有代理的同学）
docker save <image>:<tag> -o image.tar && gzip image.tar

# 传到你的机器后
gunzip image.tar.gz
docker load -i image.tar
```

## 📋 镜像源速查表

| 镜像源 | 地址 | 适用场景 |
|--------|------|----------|
| DaoCloud | `docker.m.daocloud.io` | 官方库小镜像（<500MB） |
| 阿里云 | `registry.cn-hangzhou.aliyuncs.com` | 第三方镜像（有限速） |
| 华为云 | `swr.cn-north-4.myhuaweicloud.com` | 备选 |
| 百度云 | `hub.baidubce.com` | 备选 |

> **⚠️ 注意**：国内镜像源经常失效，本文档提供多种回退方案。没有银弹，但有组合拳。

## 🛠 Scripts

| 脚本 | 用途 |
|------|------|
| `scripts/pull-with-retry.sh` | 自动重试拉取镜像，支持自定义镜像源和次数 |
| `scripts/download-wheels.sh` | 批量预下载 Python wheels（支持 PyTorch CPU-only） |
| `scripts/fix-corrupted-tar.sh` | 修复损坏的 docker save tar 包 |

## 📦 Templates

| 模板 | 用途 |
|------|------|
| `templates/Dockerfile.python` | 纯 Python 应用（Streamlit / FastAPI） |
| `templates/Dockerfile.python-ml` | ML 应用（含 PyTorch + 模型文件） |
| `templates/docker-compose.yml` | 多服务编排模板（含国内镜像源配置） |

## 🌍 Real-World Case Study

[examples/ragflow-deployment/](examples/ragflow-deployment/) — RAGFlow 在国内环境的完整部署记录，包括：

- 1.2GB ES 镜像的分层重试下载
- MariaDB 替代 MySQL 的兼容性处理
- tiktoken 文件的离线挂载
- Apple Silicon 上的 platform 兼容配置

## 🤝 Contributing

欢迎提交 PR！特别是：

- 新的镜像源地址（如果发现能用的）
- 新的 edge case 和解决方案
- 其他云服务商的镜像仓库（腾讯云、UCloud 等）
- Windows / WSL 环境的适配

## ⭐ Star History

如果这个仓库帮到了你，给个 Star 吧 ⭐ —— 让更多被墙困扰的开发者看到。

## 📄 License

[MIT](LICENSE)

---

<p align="center">
  <sub>Made with 😤 (frustration from Docker timeouts in China) by <a href="https://github.com/Vincent-crypto-coder">Vincent</a></sub>
</p>
