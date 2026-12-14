# Credits / 致谢

本插件能运行，依赖以下项目与作者的工作。模型、材质与音效**不在本仓库内**，仅以路径字符串引用。

## 本项目

- 代码：zcity_scan contributors
- 图标（`materials/entities/weapon_zscan.png`、`materials/entities/weapon_zscan_watch.png`）：本项目自制

## 运行环境

- **Z-City**（本体 / Homigrad 框架）
  - 作者：uzelezz123 及 Homigrad 原作者
  - 仓库：<https://github.com/uzelezz123/Z-City>
  - 本插件调用了其 `hg` 框架、`weapon_tpik1_base` 基类、医疗/近战/枪械判定字段、手型系统与 `radialOptions` 轮盘菜单。
- **Z-City content**（工坊物品 `3657897364` / `3257937532`）
  - 提供本插件引用的平板模型与对讲机模型、以及其它模型/材质。

## 外部资源（本仓库不包含、不重新分发）

| 资源 | 路径 | 作者 / 来源 |
|---|---|---|
| 平板模型 | `models/nirrti/tablet/tablet_sfm.mdl` | Nirrti，来自 Z-City content |
| 对讲机模型 | `models/sirgibs/ragdoll/css/terror_arctic_radio.mdl` | sirgibs，来自 Z-City content |
| 蓄力音效 | `npc/manhack/mh_blade_loop1.wav` | Half-Life 2（Valve），随 GMod 提供 |
| 扫描音效 | `npc/combine_gunship/engine_whine_loop1.wav` | Half-Life 2（Valve），随 GMod 提供 |

上述资源的版权归原作者所有，并适用其各自发布页的授权条款；本仓库仅以路径字符串引用，不打包、不再分发。

## 第三方代码

- 无。本插件未内置任何第三方 Lua 库或代码片段。

## 许可证

- 本插件代码：GNU Affero General Public License v3.0，见 [LICENSE](LICENSE)。
- Z-City 本体与 content 的授权条款以其各自发布页为准。

---

如果认为有遗漏的署名，欢迎开 issue 补充。
