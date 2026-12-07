include("shared.lua")

-- 台式客户端：HUD / 网络 / 透视渲染均已移至 lua/autorun/sh_zscan_core.lua（与腕表共用）
-- 这里仅保留台式专属的 HUD 武器切换栏图标

-- HUD 武器切换栏图标（Q 菜单图标走 materials/entities/weapon_zscan.png）
local IconMat = Material("entities/weapon_zscan.png")

function SWEP:DrawWeaponSelection(x, y, wide, tall, alpha)
	if not ZScanZCityReady() then return end
	if not IconMat or IconMat:IsError() then return end
	local size = math.min(wide, tall) * 0.9
	local ix, iy = x + (wide - size) / 2, y + (tall - size) / 2

	-- 冷却中：图标从满格到空格，比例与剩余冷却时间同步
	local remain = (ZSCAN_CD_DESKTOP or 0) - CurTime()
	if remain > 0 then
		ZScanDrawCooldownIcon(IconMat, ix, iy, size, alpha, remain / SCAN_COOLDOWN)
		return
	end

	surface.SetDrawColor(255, 255, 255, alpha)
	surface.SetMaterial(IconMat)
	surface.DrawTexturedRect(ix, iy, size, size)
end
