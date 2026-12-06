# Pico Chat

一个用 Flutter 写的、连接 PicoClaw Pico WebSocket 通道的聊天 App。

## 连接协议

- 端点：`ws://<host>:<port>/pico/ws?session_id=<会话ID>`
- 鉴权：WebSocket subprotocol `token.<你的token>`（token 在服务端 `~/.picoclaw/.security.yml` 的 `pico.settings.token`）
- 发送：`{"type":"message.send","id":"...","session_id":"...","payload":{"content":"..."}}`
- 接收：`message.create` / `message.update`（`payload.content`，`kind=thought|tool_calls`）

## 构建 APK（无需本地装 Flutter）

项目带 GitHub Actions 工作流，push 到 GitHub 自动构建：

1. 在 GitHub 新建一个空仓库（例如 `pico-chat`）
2. 把本目录内容推送上去：
   ```sh
   cd pico_app
   git init
   git remote add origin https://github.com/<你的用户名>/pico-chat.git
   git add .
   git commit -m "initial"
   git branch -M main
   git push -u origin main
   ```
3. 打开仓库的 **Actions** 标签，等 `Build Pico Chat APK` 跑完（绿色对勾）
4. 点进那次运行，页面底部 **Artifacts** → 下载 `pico-chat-apk`（zip）
5. 解压得到 `pico-chat.apk`，传到手机安装

也可以手动触发：Actions → 选工作流 → **Run workflow**。

## 本地构建（如果你有 Flutter 环境）

```sh
flutter create . --org com.picochat --platforms android
flutter pub get
flutter build apk --release
```

## 使用

1. 打开 App，填写：
   - 服务器地址：`192.168.77.1`（局域网）或你的域名
   - 端口：`18790`
   - token：服务端 `.security.yml` 里的 pico token
   - 会话 ID：留空自动生成；想续聊就填同一个
2. 点「连接并聊天」
3. 右上角圆点显示连接状态（绿=已连接）
