# Changelog

本项目遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/) 与 [语义化版本](https://semver.org/lang/zh-CN/)。

## [1.1.0] - 2026-12-01

### 修复

- 切枪 / 丢弃武器后 `SCAN CHARGE` 蓄力条永久卡住：`StopScan` 在“仅蓄力、未开始扫描”时也会复位蓄力状态并补发 `zscan_charge 0`。
- 侦测目标超过 255 个时 `net.WriteUInt(..., 8)` 越界导致扫描数据错位：协议计数改为 16 位（收发两端同步），并过滤已失效实体。
- 被标记的队友离开侦测范围或死亡后，共享视野不关闭，HUD 永久停在 `RECEIVING SHARED SCAN`：现在会立即关闭（保留友方标记，回到范围后自动恢复）。
- 透视标记在 `PostDrawTranslucentRenderables` 的深度预渲染 / 天空盒阶段被重复绘制，出现重影与半透明闪烁：只在正常渲染阶段绘制。
- 蓄力期间每帧发送 `zscan_charge`（约 66 条/秒）：限流到 10Hz，起始帧立即发送。
- 台式终端开始扫描时客户端蓄力进度可能残留（限流后最后一包小于 1）：收到 `zscan_state` 时清零，扫描期间不再绘制蓄力条。
- `weapon_zscan` 与 `weapon_zscan_watch` 移除时未回收 `ClientsideModel`：在 `OnRemove` 中回收。

### 其他

- 补齐开源仓库文件：README、LICENSE、CREDITS、CHANGELOG、CONTRIBUTING、addon.json、.gitignore 等。
- 对照 Z-City Release 1.4.2 复核了基类、`hg` 接口、轮盘回调、模型路径与判定字段。

## [1.0.0] - 2026-11-30

### 新增

- 台式扫描终端 `weapon_zscan`：111m 侦测、长按 8 秒蓄力、8 秒扫描、4 秒冷却、友方标记与共享视野。
- 腕表扫描终端 `weapon_zscan_watch`：100m 侦测、6 秒后台蓄力、2 秒扫描、3 秒冷却、行动轮盘入口。
- 共享核心 `lua/autorun/sh_zscan_core.lua`：三色分类、布娃娃映射、网络协议、HUD、冷却图标与透视渲染。
- 两枚自制图标与 `Zcity Scan` 生成菜单分类。
