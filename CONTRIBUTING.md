# 贡献指南

感谢愿意改进这个插件。提交前请先开 issue 描述问题或想法，避免重复劳动。

## 开发环境

- Garry's Mod（最新正式版）
- [Z-City](https://github.com/uzelezz123/Z-City) 本体 `Release 1.4.2+`
- Z-City content（工坊 `3657897364` / `3257937532`）

## 代码风格

- 保持 **Lua 5.1 语法**，方便用 `luac -p` 做基础校验；GLua 扩展（`!=`、`&&`、`continue` 等）可以使用，但不要引入 Lua 5.2+ 语法（如 `goto`）。
- 缩进使用 Tab（与现有文件一致），注释保持中文，便于社区维护。
- 共享逻辑放 `lua/autorun/sh_zscan_core.lua`，武器专属逻辑放各自目录；不要在两把武器里复制同一段逻辑。
- 修改网络协议（`zscan_*`）时必须同时修改发送端与接收端，并在 `CHANGELOG.md` 中注明；旧客户端不再兼容时请提升次版本号。
- 不要提交任何模型、材质、音效或 Z-City 本体的文件。

## 测试清单

提交 PR 前请至少完成：

- [ ] 生成 `weapon_zscan` 与 `weapon_zscan_watch`，能正常切换、无报错
- [ ] 台式：长按蓄力 → 扫描 → 冷却图标倒空
- [ ] 台式：右键标记 / 取消标记；被标记玩家能收到共享视野
- [ ] 蓄力过程中切枪、丢枪：蓄力条消失，HUD 复位
- [ ] 扫描过程中切枪：透视与 HUD 立即消失
- [ ] 死亡 / 昏迷：HUD、透视、冷却状态复位
- [ ] 腕表：切枪后后台蓄力仍能完成；轮盘入口可用
- [ ] 生成菜单 / Q 菜单图标正常

## 提交

1. Fork 仓库并从 `main` 拉分支。
2. 一个 PR 只做一件事；说明“现象 / 复现步骤 / 改动”。
3. 在 PR 描述里附上测试环境（GMod 版本、Z-City 版本、是否单机）。
4. 语法检查：

```powershell
Get-ChildItem -Recurse lua -Filter *.lua | ForEach-Object { luac -p $_.FullName }
```

## 许可证

提交的代码默认以 GNU AGPL-3.0 授权（见 `LICENSE`）。
