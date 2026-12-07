# ZCity Scan Terminals

[![License: AGPL-3.0](https://img.shields.io/badge/License-AGPL--3.0-blue.svg)](LICENSE)

为 **Z-City**（Homigrad 框架）服务器制作的两件扫描终端：**便携台式扫描终端**（`weapon_zscan`）与 **腕表扫描终端**（`weapon_zscan_watch`）。
在 100m / 111m 范围内侦测玩家、NPC 与 NextBot，用红/黄/绿三色标注目标，支持右键标记友方与共享视野。

| 台式 | 腕表 |
|:---:|:---:|
| ![weapon_zscan](materials/entities/weapon_zscan.png) | ![weapon_zscan_watch](materials/entities/weapon_zscan_watch.png) |

## 功能

- **范围侦测**：台式 111m、腕表 100m；玩家（含倒地布娃娃）、NPC、NextBot 全部纳入，实时刷新位置。
- **三色分类**
  - 红：NextBot，或手持枪械的单位
  - 黄：空手 / 医疗物品 / 冷兵器
  - 绿：被扫描者标记为友方的单位
- **友方标记**：右键准星目标即可标记/取消；台式扫描期间，被标记者会同步收到扫描者视野（HUD 显示 `RECEIVING SHARED SCAN`）。
- **透视标点**：线框球 + 名字/距离标签，穿墙显示，不依赖射线命中（规避 ZCity 玩家不可被 `MASK_SHOT` 命中的问题）。
- **状态兜底**：死亡、切枪、丢枪、昏迷都会中止扫描并复位 HUD；台式支持冷却图标（按剩余冷却从满格倒空）。
- **腕表后台蓄力**：蓄力挂在玩家状态上，蓄力期间可以切枪、空手、做别的事；行动轮盘（`radialOptions`）里也有入口。

## 依赖

| 依赖 | 说明 |
|---|---|
| Garry's Mod | 建议最新正式版 |
| [Z-City](https://github.com/uzelezz123/Z-City) 本体 | Release 1.4.2+（提供 `hg` 框架、`weapon_tpik1_base` 基类、医疗/近战判定字段、轮盘菜单） |
| Z-City content | 工坊 `3657897364`（main）/ `3257937532`（distac），提供平板与对讲机模型 |

> 本仓库**不包含**任何 Z-City 的模型、材质或音效；只包含两枚自制图标（`materials/entities/*.png`）。
> 未挂载 Z-City 本体时，两把终端的全部功能（HUD、透视、轮盘、图标）会自动停用。

## 安装

**工坊 / 整套安装（推荐）**：订阅工坊物品，或把本仓库放进 `garrysmod/addons/zcity_scan/`，服务端与客户端都安装。

**手动生成测试**：

```lua
lua_run Entity(1):Give("weapon_zscan")
lua_run Entity(1):Give("weapon_zscan_watch")
```

也可在生成菜单的 **Zcity Scan** 分类下找到。

## 使用

| 操作 | 台式 `weapon_zscan` | 腕表 `weapon_zscan_watch` |
|---|---|---|
| 启动 | 长按左键 8 秒 | 左键点一下 → 6 秒后台蓄力；蓄满后再点左键 → 立即扫描 |
| 侦测 | 8 秒，111m，0.1s 刷新 | 2 秒，100m，0.5s 刷新 |
| 标记 | 右键准星目标 | 右键准星目标 |
| 共享视野 | 有（被标记者同步看到扫描结果） | 无（标记只影响颜色） |
| 冷却 | 4 秒 | 3 秒 |
| 中断 | 切枪 / 丢枪 / 死亡立即停止并复位 | 死亡 / 昏迷终止后台进程，切枪不影响 |

按住左键期间会显示蓄力条；冷却期间武器图标会按剩余时间从满格倒空。

## 配置

编辑 `lua/autorun/sh_zscan_core.lua` 顶部的常量（服务端/客户端共用）：

| 常量 | 默认 | 说明 |
|---|---|---|
| `SCAN_RADIUS` | `10000` | 腕表侦测/标记半径（hammer 单位，约 100m） |
| `SCAN_RADIUS_DESKTOP` | `11100` | 台式侦测/标记半径（约 111m） |
| `SCAN_HOLD` | `8` | 台式蓄力时长（秒） |
| `SCAN_DURATION` | `8` | 台式扫描时长（秒） |
| `SCAN_REFRESH` | `0.1` | 台式刷新间隔（秒） |
| `SCAN_COOLDOWN` | `4` | 台式冷却（秒） |
| `ZWATCH_CHARGE` | `6` | 腕表蓄力时长（秒） |
| `ZWATCH_DURATION` | `2` | 腕表扫描时长（秒） |
| `ZWATCH_REFRESH` | `0.5` | 腕表刷新间隔（秒） |
| `ZWATCH_COOLDOWN` | `3` | 腕表冷却（秒） |
| `ZSCAN_FORCE_ENABLE` | `false` | 自动判定 Z-City 失败时强制启用全部功能 |

着色规则在 `ClassifyTarget()` 中；`ENEMY_TEAMS` 为旧版阵营接口，当前判定已不再使用。

## 兼容性与已知限制

- 台式终端基于本体的 `weapon_tpik1_base`。在 Z-City 1.4.2 中该基类已无其他物品使用（现役手持设备统一走 `weapon_tpik_base`），目前接口仍然存在；如果未来版本删除该基类，台式终端会失效。
- 111m 内目标很多时（swarm / defense 模式），`ents.FindInSphere` 与逐目标 3D2D 文本有明显开销。
- 侦测计数为 16 位（单包最多 65535 个目标）。
- 未做“仅服务端安装”的自动下发（见下）。

## 部署注意

`lua/autorun/sh_zscan_core.lua` 与两枚图标**没有**调用 `AddCSLuaFile()` / `resource.AddFile()`：

- 工坊或双端安装：无影响。
- 只在服务器放文件：客户端拿不到核心文件，HUD、图标、网络回调会全部失效。

单边部署时，可在 `sh_zscan_core.lua` 顶部补：

```lua
if SERVER then
    AddCSLuaFile()
    resource.AddFile("materials/entities/weapon_zscan.png")
    resource.AddFile("materials/entities/weapon_zscan_watch.png")
end
```

## 目录结构

```
lua/autorun/sh_zscan_core.lua      共享核心：常量、判定、网络、HUD、透视渲染
lua/weapons/weapon_zscan/          台式扫描终端（SWEP）
lua/weapons/weapon_zscan_watch/    腕表扫描终端（SWEP）
materials/entities/                两枚武器/分类图标
```

## 开发 / 打包

- 语法检查（Lua 5.1）：`luac -p` 逐个文件检查；PowerShell 下可遍历 `lua/` 目录。
  仓库代码保持 Lua 5.1 语法，便于用 `luac` 做基础校验。
- 打包：仓库根目录带 `addon.json`，用 [gmpublisher](https://github.com/WilliamVenner/gmpublisher) 直接打开即可；`ignore` 已排除文档与 `.github`，这些文件不会进 GMA。
  如果 gmpublisher 仍在白名单校验里提示根目录的 `.md`，可先把 `lua/`、`materials/`、`addon.json` 复制到临时目录再发布。
- 发布前请把 `CREDITS.md` 里的作者信息、`addon.json` 的 `title` / `tags` 换成你自己的。

## 许可证

[GNU AGPL-3.0](LICENSE)。本插件以 Z-City（AGPL-3.0）为运行环境并调用其 API，因此采用同一许可证。
Z-City content 的模型/材质版权归原作者所有，本仓库不包含、不重新分发，详见 [CREDITS.md](CREDITS.md)。

## English

Two scanner terminals for **Z-City** (a Homigrad-based Garry's Mod gamemode):

- `weapon_zscan` — desktop terminal: 111 m radius, hold LMB for 8 s to charge, 8 s scan, 4 s cooldown, marked allies receive shared vision.
- `weapon_zscan_watch` — wrist terminal: 100 m radius, one click starts a 6 s background charge, a second click scans for 2 s, 3 s cooldown.

Targets are color-coded: red = NextBot or armed, yellow = unarmed / medical / melee, green = marked friendly.
Downed players (ragdolls) are detected as well; death, weapon switch and dropping the weapon reset all HUD state.

Requires Garry's Mod, [Z-City](https://github.com/uzelezz123/Z-City) (Release 1.4.2+) and its content addon (`3657897364`, `3257937532`).
No models or materials from Z-City are redistributed in this repository; only two self-made icons are included.

Licensed under the [GNU AGPL-3.0](LICENSE).
