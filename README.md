# Antigravity Remote (iOS / iPadOS 原生端)

## 如何在 GitHub 上免费云端编译出 `.ipa`

1. 在 GitHub 上新建一个**私有仓库**（例如 `antigravity-remote-ios`）。
2. 把本目录（`E:\antigravity-mobile\ag-ios`）里的所有文件（包含 `.github/workflows/build-ipa.yml`）上传/推送到该仓库的 `main` 分支。
3. 打开 GitHub 仓库顶部的 **Actions** 页面，等待约 2~3 分钟编译完成。
4. 点进最新的构建记录，在最下方 **Artifacts** 区域下载 `AntigravityRemote-unsigned-ipa`（解压后得到 `AntigravityRemote-unsigned.ipa`）。
5. 用你的证书签名工具（如全能签、轻松签、爱思助手或你的桌面端 `IPA一键签名安装` 工具）签名并安装到 iPad / iPhone 上即可！
