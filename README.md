# GlassCode Crack

[GlassCode](https://glasscode.app/) macOS 原生 Claude Code 客户端 license 绕过工具。

## GlassCode 是什么？

GlassCode 是一个 macOS 原生的 Claude Code GUI 客户端（$29 买断），把 Claude Code CLI 包装成漂亮的原生 App：

- macOS 原生 UI，毛玻璃效果
- 多会话并行，同时开多个 Claude Code agent
- Token 用量统计可视化
- Skills 管理器
- 直连你自己的 Claude 账号，隐私友好

## 使用方法

### 前置要求

- macOS Tahoe (26.0+)
- **SIP 已关闭**（恢复模式终端执行 `csrutil disable`）
- Xcode Command Line Tools（`xcode-select --install`）

### 步骤

1. 从 [官网](https://glasscode.app/) 下载安装 GlassCode 原版
2. 克隆本仓库：
```bash
git clone https://github.com/TIANQIAN1238/glasscode-crack.git
cd glasscode-crack
```
3. 运行启动脚本：
```bash
chmod +x start.sh
bash start.sh
```

首次运行会自动 patch 签名验证 + 编译 hook + 启动。之后每次 `bash start.sh` 即可。

## 原理

三层绕过：

1. **API 拦截** — `DYLD_INSERT_LIBRARIES` 注入 hook dylib，通过 `NSURLProtocol` 拦截 license API（`/api/activate-license`），返回伪造的 `SignedActivateResponseEnvelope`
2. **签名验证 bypass** — 直接 patch 二进制中 `CryptoKit.Curve25519.Signing.PublicKey.isValidSignature` 调用点：
   - arm64: `BL` → `MOV W0, #1`
   - x86_64: `CALL` → `MOV EAX, 1`
3. **精确 Codable 匹配** — 伪造的 payload 精确包含 `SignedActivatePayload` 的 6 个字段（通过反编译 `__swift5_fieldmd` 确认）

## 文件说明

| 文件 | 说明 |
|------|------|
| `start.sh` | 一键启动脚本（首次自动 patch + 编译） |
| `hook.m` | Hook dylib 源码（NSURLProtocol 拦截器） |
| `GlassCodeHook.dylib` | 预编译的 Universal dylib (arm64 + x86_64) |

## 逆向过程

整个破解过程全程 AI 辅助（Claude Code + Codex），大约两小时：

1. `strings` 静态分析 → 定位 `LicenseManager`、API 端点、`testingBypassEnabled` 调试开关
2. `DYLD_INSERT` + `NSUserDefaults` hook → 发现 App 会重置 bypass 开关
3. `NSURLProtocol` 网络拦截 → 成功拦截 license API
4. 签名验证绕过 → `objdump` 定位 `isValidSignature` 调用点 → binary patch
5. Codable 结构逆向 → Codex 反编译 Swift metadata 找到精确的 6 字段 payload 结构

最坑的是第 5 步 —— 一开始根据 `strings` 猜的字段包含 `activations`、`status`、`plan` 等，反复报 Codable 解码错误。最终通过解析 `__swift5_reflstr` 段的 field names 才确认 `SignedActivatePayload` 只有 `licenseId, email, licenseKey, deviceId, requestNonce, issuedAtUnixSeconds` 六个字段。

## 免责声明

本项目仅供学习逆向工程技术交流，请勿用于商业用途。GlassCode 是优秀的产品（$29 买断很良心），有条件请支持正版。
