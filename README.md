# PicoClaw WebView App

安卓壳 App,直接加载 F50 服务器上的 PicoClaw 完整 Web UI(`http://192.168.77.1:18800`)。
相比原来的纯聊天 App,这样能一次性获得 **聊天 + 配置 + 模型 + 通道 + 日志 + 技能 + 定时任务** 全部功能(18800 本身是完整移动端 Web UI)。

## 特点

- 默认地址 `http://192.168.77.1:18800`,可在 App 里点右上角设置图标修改并持久化
- 顶部进度条、刷新、返回键(WebView 内返回,到顶才退出)
- 连不上时显示友好错误页 + 重试 / 改地址
- 支持 http 局域网(已开 cleartext)和 https(如 CF tunnel 的 `muse.srzi.site`)

## 构建

本机(aarch64/OpenWrt)无法构建 Flutter APK(官方无 aarch64 工具链),用 GitHub Actions 云端出包:
推送到 `xiegui511/pico-chat` 的 `main` 分支即自动构建,下载 artifact `pico-webview-apk` 里的 `app-arm64-v8a-release.apk`。

## 权限

`AndroidManifest.xml` 必须有 `android.permission.INTERNET` + `android.permission.ACCESS_NETWORK_STATE` + `android:usesCleartextTraffic="true"`(CI 已自动注入)。
