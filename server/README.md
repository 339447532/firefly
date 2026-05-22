# Firefly Gateway

一个基于 Node.js 的轻量终端网关，用浏览器页面连接本机终端会话，并通过 WebSocket 转发终端输入输出。

它适合下面这类场景：

- 在浏览器中访问本机终端
- 将现有 `tmux` session 或 Windows PTY 会话暴露成网页终端
- 在移动端 WebView 或嵌入式页面中承载终端
- 通过单个可执行文件部署一个终端网关

## 功能概览

- 提供 HTTP 页面入口：`/terminal?token=...`
- 提供 WebSocket 终端连接
- macOS/Linux 自动连接现有 `tmux` session，Windows 使用持久 `node-pty` PowerShell/CMD 会话
- 支持 pane 列表、分屏、切换、关闭、滚动
- 支持恢复当前屏幕内容，减少重连后的空白期
- 支持将 base64 文件内容写入服务端临时目录，并把文件路径回填到终端
- 支持识别部分 TUI 提示并回传给上层容器
- 支持远程屏幕实况和鼠标键盘控制（macOS、Linux X11、Windows 桌面）
- 支持通过 `pkg` 打包为 macOS 和 Windows 可执行文件

## 项目结构

- `server.js`：服务端入口，负责 HTTP、WebSocket、PTY、tmux/Windows PTY、屏幕实况、打包兼容
- `lib/tmux-manager.js`：tmux pane 和滚动控制（Windows 下为兼容空实现）
- `lib/tui-parser.js`：终端输出中的简单 TUI 提示识别
- `public/index.html`：终端页面
- `public/terminal-client.js`：浏览器端 xterm.js 客户端
- `test-pty.js`：`node-pty` 本地调试脚本
- `dist/`：`pkg` 构建输出目录

## 运行要求

- macOS、Linux 或 Windows 10/11
- Node.js 18+
- macOS/Linux 需要安装 `tmux`
- 屏幕实况需要安装 `ffmpeg`；Linux 鼠标键盘控制还需要 `xdotool`

默认 `tmux` 路径是：

```text
/opt/homebrew/bin/tmux
```

如果你的环境不同，请通过 `TMUX_PATH` 覆盖。Windows 不需要 `tmux`，默认启动 `powershell.exe -NoLogo`，可用 `WINDOWS_SHELL` 和 `WINDOWS_SHELL_ARGS` 覆盖。

## 安装依赖

```bash
cd /Users/zhanqi/Desktop/firefly/server
npm install
```

## 本地启动

```bash
cd /Users/zhanqi/Desktop/firefly/server
npm start
```

Windows 可以直接双击或在 PowerShell/CMD 中运行：

```bat
scripts\start-windows.bat
```

该脚本会通过 `winget` 自动安装 Node.js LTS 和 FFmpeg，确认 FFmpeg 支持 `gdigrab`，安装 server 的 npm 依赖，然后启动网关。

启动后默认监听：

```text
http://127.0.0.1:8080
```

终端页面地址：

```text
http://127.0.0.1:8080/terminal?token=你的WS_TOKEN
```

健康检查地址：

```text
http://127.0.0.1:8080/health
```

## 启动行为

服务启动时会执行以下逻辑：

1. 创建运行时上传目录
2. macOS/Linux 检查当前配置的 `tmux` session 是否存在
3. 若不存在，则尝试复用第一个已存在的 `tmux` session
4. 若仍不存在，则创建一个新的默认 session
5. Windows 创建或复用同名持久 PTY 会话
6. macOS/Linux 对目标 session 设置 4 行空白 `status` 区，给终端内容留出空间

每个 WebSocket 连接都会创建一个新的 PTY，并执行：

```bash
tmux attach -t <session-name>
```

Windows 下不会执行 `tmux attach`。服务端会为每个命名控制台维护一个共享 PTY 进程，多个客户端连接同一控制台时会复用同一个后端 shell。

## 环境变量

- `PORT`：监听端口，默认 `8080`
- `WS_TOKEN`：页面访问和 WebSocket 鉴权 token
- `TMUX_PATH`：`tmux` 可执行文件路径，默认 `/opt/homebrew/bin/tmux`
- `TMUX_SESSION_PATH`：创建新 session 时的工作目录，默认当前用户家目录
- `TMUX_SESSION`：默认连接的 session 名称，默认 `mobile-dev`
- `WINDOWS_SHELL`：Windows 后端 shell，默认 `powershell.exe` 或 `ComSpec`
- `WINDOWS_SHELL_ARGS`：Windows shell 参数，默认 PowerShell/Pwsh 使用 `-NoLogo`
- `NODE_PTY_SPAWN_HELPER`：通常由程序自动设置，无需手动指定
- `FFMPEG_PATH`：`ffmpeg` 可执行文件路径，默认 `ffmpeg`
- `SCREEN_STREAM_FPS`：屏幕 MPEG-TS 推流帧率，默认 `24`，会对齐到 `24/25/30`
- `SCREEN_STREAM_WIDTH`：推流宽度，默认 `1024`，设为 `0` 保留原始宽度
- `SCREEN_STREAM_QUALITY`：MPEG1 VBR 质量，默认 `2`，数值越小画质越高、体积越大
- `SCREEN_STREAM_QMAX`：复杂画面允许的最低质量，默认 `6`
- `SCREEN_STREAM_BITRATE`：VBR 峰值码率上限，默认 `2200k`
- `SCREEN_STREAM_BUFFER_SIZE`：编码缓冲大小，默认 `800k`，越小通常延迟越低
- `SCREEN_STREAM_GOP`：关键帧间隔，默认 `12`
- `SCREEN_STREAM_MUXDELAY`：MPEG-TS 封装延迟，默认 `0`
- `SCREEN_STREAM_DROP_DUPLICATE_FRAMES`：启用静止画面去重，默认 `false`；设为 `true` 后重复帧会被丢弃以节省带宽
- `SCREEN_STREAM_DEDUP_FILTER`：去重滤镜参数，默认 `mpdecimate=hi=768:lo=320:frac=0.33`
- `SCREEN_STREAM_MAX_BUFFERED_BYTES`：WebSocket 待发送队列超过该值时丢弃旧流数据，默认 `524288`

Windows 屏幕实况使用 FFmpeg `gdigrab`，默认 `SCREEN_STREAM_INPUT=desktop`。如果 `ffmpeg` 不在 PATH 中，请配置 `FFMPEG_PATH=C:\path\to\ffmpeg.exe`。

建议至少显式配置：

```bash
PORT=8080
WS_TOKEN=replace-with-your-token
TMUX_PATH=/opt/homebrew/bin/tmux
TMUX_SESSION=mobile-dev
TMUX_SESSION_PATH=/Users/your-name
SCREEN_STREAM_WIDTH=1024
SCREEN_STREAM_QUALITY=2
SCREEN_STREAM_QMAX=6
SCREEN_STREAM_BITRATE=2200k
SCREEN_STREAM_BUFFER_SIZE=800k
SCREEN_STREAM_GOP=12
SCREEN_STREAM_DROP_DUPLICATE_FRAMES=true
```

## 页面与连接方式

### HTTP 页面

- `GET /terminal?token=...`：返回终端页面
- `GET /health`：返回健康状态和当前 tmux session
- `GET /assets/terminal-client.js`：前端终端脚本

当访问 `/terminal` 时，query 中的 `token` 必须等于 `WS_TOKEN`，否则返回 `401 Unauthorized`。

### WebSocket

浏览器端通过当前 host 直接建立 WebSocket 连接：

```text
ws://127.0.0.1:8080/?token=你的WS_TOKEN
```

连接建立后，服务端会先发送：

```json
{ "type": "connected", "sessionId": "...", "tmux": "mobile-dev", "terminalBackend": "tmux" }
```

## 消息协议

服务端支持的典型消息如下。

### 终端基础控制

- `input`：发送字符串到 PTY
- `resize`：同步终端尺寸
- 二进制消息：按原始终端输入写入 PTY
- `ping`：返回 `pong`
- `recover_screen`：macOS/Linux 补发当前 tmux pane 已有内容；Windows 下当前为确认恢复完成

示例：

```json
{ "type": "resize", "cols": 120, "rows": 35 }
```

```json
{ "type": "ping" }
```

### 文件上传

前端可发送：

```json
{
  "type": "upload_file",
  "ext": "txt",
  "content": "base64-encoded-content"
}
```

服务端会把文件写入运行时 `uploads/` 目录，并把生成后的文件绝对路径直接写入当前终端输入流。

### tmux 控制

`tmux_ctrl` 支持以下动作：

- `list`：获取 pane 列表
- `split`：分屏，`dir` 为 `h` 或 `v`
- `switch`：切换 pane
- `close`：关闭 pane
- `new_session`：新建 session 并自动切换当前连接

示例：

```json
{ "type": "tmux_ctrl", "action": "list" }
```

```json
{ "type": "tmux_ctrl", "action": "split", "dir": "h" }
```

### tmux 滚动

`tmux_scroll` 支持：

- `page_up`
- `page_down`
- `to_top`
- `to_bottom`

### 辅助能力

- `get_cwd`：返回当前 pane 工作目录
- `list_directory`：列出指定目录
- `tui_action`：把上层选择的快捷键写回 PTY
- `claude_action`：把预定义按键映射写回 PTY
- `new_session`：直接创建并切换到新 session

## 前端说明

前端基于 `xterm.js`，主要行为包括：

- 自动根据窗口变化调整终端尺寸
- 连接建立后立即请求 `recover_screen`
- WebSocket 断开后自动重连，最多重试 12 次
- 支持把结构化消息通过 `postMessage` 回传给宿主环境

如果页面运行在 React Native WebView 中，会优先调用：

```js
window.ReactNativeWebView.postMessage(...)
```

否则会尝试发送给：

```js
window.parent.postMessage(...)
```

## 打包为二进制

项目已配置 `pkg`：

```bash
cd /Users/zhanqi/Desktop/firefly/server
npm run build:bin
```

也可以直接执行：

```bash
npx pkg .
```

当前构建目标：

```text
node18-macos-arm64
```

默认输出文件：

```text
dist/firefly-gateway
```

## 二进制运行时行为

打包后程序会额外处理以下事项：

- 运行目录改为可执行文件所在目录
- `.env` 优先从 `dist/.env` 读取
- 如果 `dist/.env` 不存在，会从包内复制一份出来
- 上传目录写入 `dist/uploads/`
- `node-pty` 的 `spawn-helper` 会复制到 `dist/node-pty-bin/`
- 自动设置 `NODE_PTY_SPAWN_HELPER`，兼容打包后的 PTY 启动

运行方式：

```bash
cd /Users/zhanqi/Desktop/firefly/server
./dist/firefly-gateway
```

临时改端口：

```bash
PORT=18080 ./dist/firefly-gateway
```

## 常用命令

```bash
# 安装依赖
npm install

# 本地启动
npm start

# 构建二进制
npm run build:bin

# 运行二进制
./dist/firefly-gateway
```

## 常见问题

### 1. 页面返回 401

检查访问 URL 中的 `token` 是否与服务端 `WS_TOKEN` 一致。

### 2. 无法连接 tmux

检查以下内容：

- `tmux` 已正确安装
- `TMUX_PATH` 配置正确
- 当前用户有权限访问目标 session

### 3. 打包后二进制启动 PTY 失败

项目已经在 `server.js` 中处理了 `spawn-helper` 的复制与注入逻辑。如果你重新安装过依赖，建议重点确认 `node-pty` 相关资源仍被 `pkg` 正确打包。
