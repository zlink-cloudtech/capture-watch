# CaptureWatch

macOS 菜单栏小工具：任何进程开始使用麦克风、摄像头、屏幕录制、截屏或系统音频捕获时弹出通知，并在菜单栏显示红点。

## 检测方式

| 类型 | 机制 | 进程信息 |
| --- | --- | --- |
| 麦克风 | CoreAudio `kAudioProcessPropertyIsRunningInput` | 有（PID、bundle id） |
| 摄像头 | CoreMediaIO `kCMIODevicePropertyDeviceIsRunningSomewhere` | 只有设备名 |
| 屏幕录制 / 截屏 | `log stream` 订阅 replayd（ScreenCaptureKit 守护进程）日志 | 有（客户端 PID） |
| 系统音频捕获 | CoreAudio `kAudioHardwarePropertyTapList` | 只有 tap 编号 |

## 安装

```bash
./scripts/install.sh     # 构建、安装到 ~/Applications、开机自启
./scripts/uninstall.sh   # 卸载（保留事件日志）
```

首次运行会请求通知权限，请允许。

## 配置

`~/Library/Application Support/CaptureWatch/config.json`：

```json
{ "allowlist": ["us.zoom.xos", "corespeechd"], "sound": true, "notifyOnStop": true }
```

白名单里的 bundle id 或进程名只写日志，不弹通知。修改后从菜单退出再由 launchd 拉起（或重新运行 install.sh）。

事件日志：`~/Library/Logs/CaptureWatch/events.jsonl`。

## 已知局限

- 不使用 ScreenCaptureKit 的旧式截屏 API（`CGWindowListCreateImage` 等已废弃的接口）可能不经过 replayd，检测不到。
- replayd 的日志格式是私有的，系统升级后若屏幕检测失效，更新 `ReplaydLogParser.swift` 的匹配串。
- 摄像头无法得知是哪个进程在用。
- 只做提醒，不阻止；拥有 root 或内核权限的恶意程序可以绕过用户态检测。

## License

[MIT](LICENSE)
