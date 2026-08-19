# Gemini in Chrome 一键恢复

Chrome 里的 Gemini 入口又没了？这个 Windows 小工具会把相关的三个本地字段恢复成 `true / us / us`。

[中文](README.md) · [English](README_EN.md) · [下载 v1.0.0](https://github.com/laoshiaikeshui/gemini-in-chrome-recovery/releases/tag/v1.0.0)

![Gemini in Chrome 一键恢复概览](docs/assets/gemini-chrome-recovery-overview.png)

> **使用前说明：**请先连接到能够正常访问 Google 服务的网络。本工具主要适用于原本可以使用 Gemini in Chrome、但在 Chrome 更新后入口消失的情况。对于从未启用过该功能的账号或设备，能否通过本工具首次开启尚未验证，不保证有效。账号资格、地区支持、服务端灰度和组织策略仍由 Google 决定。

它只会修改：

- `is_glic_eligible`
- `variations_country`
- `variations_permanent_consistency_country`

## 直接用

1. 保存手头内容，彻底退出 Chrome。
2. 双击 `Gemini-Chrome-Recovery.cmd`。
3. 选择 **1** 开始恢复。

以后 Chrome 再把字段改回去，重新运行一次就行。

## 想撤回

- 选择 **2**：只按备份恢复这三个字段。
- 选择 **3**：从 `Local State.bak` 完整恢复，必须输入 `RESTORE` 确认。

## 安全处理

- Chrome 还在运行时拒绝写入。
- 修改前后都会检查 JSON 和三个目标字段。
- `Local State.bak` 只创建一次，已有备份绝不覆盖。
- 使用临时文件、原子替换和自动回滚。
- 不需要管理员权限，不联网，也不安装依赖。

Chrome 或 Google 以后可能再次调整这些内部字段；如果字段结构发生变化，本工具会停止，而不是猜测修改。

需要检查工具本身时，可以运行内置模拟自测：

```powershell
.\Gemini-Chrome-Recovery.cmd -Action SelfTest
```

## 许可证

[MIT](LICENSE)
