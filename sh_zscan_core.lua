-- zcity_scan 共享核心（autorun：先于武器加载，台式/腕表两把武器共用，防止逻辑漂移）
-- 常量 / 布娃娃辅助 / 武器分类 / 阵营判定 / 颜色判定 / 网络字符串 / 客户端渲染

-- ===== 扫描参数（hammer 单位，1 单位 ≈ 1cm） =====
SCAN_RADIUS         = 10000   -- 100m（便携/腕表：侦测 + 标记半径）
SCAN_RADIUS_DESKTOP = 11100   -- 111m（台式端：侦测 + 标记半径）
SCAN_HOLD      = 8       -- 台式：左键长按启动时间
SCAN_DURATION  = 8       -- 台式：扫描持续
SCAN_REFRESH   = 0.1     -- 台式：实时监测间隔
SCAN_COOLDOWN  = 4       -- 台式：一次扫描结束后的冷却（秒）

-- ===== 腕表参数 =====
ZWATCH_CHARGE   = 6      -- 腕表：自动蓄力时长（后台蓄力，可持其他武器/空手）
ZWATCH_DURATION = 2      -- 腕表：扫描持续
ZWATCH_REFRESH  = 0.5    -- 腕表：刷新间隔
ZWATCH_COOLDOWN = 3      -- 腕表：一次扫描结束后的冷却（秒）

-- 三色编码：0=红 1=黄 2=绿
COLOR_RED, COLOR_YELLOW, COLOR_GREEN = 0, 1, 2

if SERVER then
	util.AddNetworkString("zscan_data")
	util.AddNetworkString("zscan_state")   -- bool: 台式扫描者本人（HUD + 渲染）
	util.AddNetworkString("zscan_view")    -- bool: 台式被标记者接收共享视野
	util.AddNetworkString("zscan_charge")  -- float: 台式蓄力进度
	util.AddNetworkString("zscan_msg")     -- string: 英文提示（单人发送，不外泄）
	util.AddNetworkString("zscan_wcharge") -- bool: 腕表蓄力 开始/终止
	util.AddNetworkString("zscan_wstate")  -- bool+float: 腕表扫描开关 + 时长
	util.AddNetworkString("zscan_cooldown")  -- float: 台式冷却时长（秒，客户端本地推算结束时刻）
	util.AddNetworkString("zscan_wcooldown") -- float: 腕表冷却时长（秒）
end

-- ===== ZCity 环境绑定 =====
-- 本插件只是 ZCity 本体的附属扩展：单向引用本体基类 / hg 框架 / content 模型，
-- 自身不含任何模型或材质文件（见 addon.json 的资源与版权声明与 CREDITS.md）。
-- 未挂载 ZCity 本体时，两把终端的全部功能停用（含 HUD、透视、轮盘、武器图标）。
--
-- 判据是「ZCity 本体是否已挂载」，不是 gamemode 名：很多 ZCity 服把本体当 addon 挂载，
-- engine.ActiveGamemode() 仍是 sandbox / 派生名；早期用名字硬绑定会误伤，
-- 导致服务端功能全停、客户端 HUD/图标/轮盘全部消失。
-- 必须在函数内运行时求值：加载期缓存结果不可靠。
-- 应急开关：若下列自动判定在你的 ZCity 服仍不通过，把它改成 true 即可强制恢复全部功能（等同关闭绑定）。
ZSCAN_FORCE_ENABLE = false

function ZScanZCityReady()
	if ZSCAN_FORCE_ENABLE then return true end
	-- 主判据：本体 lua/autorun/loader.lua 第一行 `hg = hg or {}` 建立的全局 hg 框架表（服务端/客户端都有）
	if type(hg) == "table" then return true end
	-- 兜底 1：本体 TPIK 基类已注册
	if weapons.GetStored and weapons.GetStored("weapon_tpik1_base") then return true end
	-- 兜底 2：本体 content 模型已挂载（订阅了 ZCity content）
	if file.Exists("models/nirrti/tablet/tablet_sfm.mdl", "GAME") then return true end
	return false
end

-- 布娃娃（倒地）支持：玩家实体 ↔ 可见布娃娃实体 互相映射
function ScanEntityOf(ply)
	if IsValid(ply) and IsValid(ply.FakeRagdoll) then return ply.FakeRagdoll end
	return ply
end

function OwnerOf(ent)
	if IsValid(ent) and ent:IsRagdoll() and hg and hg.RagdollOwner then
		local p = hg.RagdollOwner(ent)
		if IsValid(p) then return p end
	end
	return ent
end

-- 是否可作为扫描目标：倒地布娃娃（otrub，Alive 仍为真）也计入；真死（FakeRagdoll 被移除且 Alive 假）不计
function PlayerScannable(ply)
	if not IsValid(ply) or not ply:IsPlayer() then return false end
	if ply:Alive() then return true end
	if IsValid(ply.FakeRagdoll) or (ply.IsRagdoll and ply:IsRagdoll()) then return true end
	return false
end

-- 按准星方向选取目标：取离瞄准射线最近（垂直偏差最小）且在范围内的单位
-- 不依赖射线命中碰撞，规避 ZCity 玩家不可被 MASK_SHOT 命中的问题
-- range 可选：缺省/SCAN_RADIUS 为常规（用于扫描按距离选取）；传极大值则不限距离（用于随时标记任意单位）
function FindAimTarget(owner, center, range)
	if not IsValid(owner) then return nil end
	local eye = owner:GetShootPos()
	local aim = owner:GetAimVector()
	local unlimited = range == nil or range >= 1e9
	local r2 = (range or SCAN_RADIUS) * (range or SCAN_RADIUS)

	local cand = {}
	for _, ply in ipairs(player.GetAll()) do
		if ply ~= owner and PlayerScannable(ply) then
			cand[#cand + 1] = ScanEntityOf(ply)
		end
	end
	if unlimited then
		-- 不限距离：遍历全图 NPC/NextBot（仅在标记右键时调用，开销可接受）
		for _, e in ipairs(ents.GetAll()) do
			if (e:IsNPC() or e:IsNextBot()) and e ~= owner and IsValid(e) then
				cand[#cand + 1] = e
			end
		end
	else
		for _, e in ipairs(ents.FindInSphere(center, range or SCAN_RADIUS)) do
			if (e:IsNPC() or e:IsNextBot()) and e ~= owner and IsValid(e) then
				cand[#cand + 1] = e
			end
		end
	end

	local best, bestPerp = nil, 60  -- 垂直偏差阈值（hammer 单位）
	for _, e in ipairs(cand) do
		local to = (e:GetPos() + Vector(0, 0, 30)) - eye
		local dist = to:LengthSqr()
		if unlimited or dist <= r2 then
			local perp = (to - aim * to:Dot(aim)):Length()
			if perp < bestPerp then
				bestPerp = perp
				best = e
			end
		end
	end
	return best
end

-- ===== 阵营关系（GMod team）配置 =====
-- ZCity 队伍：team.SetUp(0,"Players")/(1,"Players2")/(2,"Players3")
-- 默认规则：不同队伍 = 敌对（红）。仅在"真正有阵营对抗"的模式下，相同队伍才标绿；
--           玩家初始无阵营（全员队伍0）时按武器着色（枪红 / 冷兵器·药包·空手 黄）。
-- ENEMY_TEAMS = { [1] = true } 可强制指定敌对队伍；留空走自动判定。
ENEMY_TEAMS = {}

-- 武器分类表（按 ZCity 实际类名补充；主判定用 Category）
HOT_WEAPON_CLASSES = {
	["weapon_pistol"]  = true,
	["weapon_smg1"]    = true,
	["weapon_ar2"]     = true,
	["weapon_shotgun"] = true,
	["weapon_357"]     = true,
	["weapon_crossbow"]= true,
}
MELEE_WEAPON_CLASSES = {
	["weapon_crowbar"]    = true,
	["weapon_stunstick"]  = true,
	["weapon_physcannon"] = true,
}
MEDICAL_WEAPON_CLASSES = {
	["weapon_medkit"] = true,
}
BULLET_AMMO = {
	["Pistol"]                = true,
	["SMG1"]                  = true,
	["AR2"]                   = true,
	["Buckshot"]              = true,
	["357"]                   = true,
	["SniperPenetratedRound"] = true,
	["AlyxGun"]               = true,
}

-- 取武器分类（运行时 SWEP.Category；武器未挂在手上时退而从注册表取）
function WeaponCategory(wep)
	if not IsValid(wep) then return "" end
	local c = wep.Category
	if c and c ~= "" then return c end
	local t = weapons.Get(wep:GetClass())
	return (t and t.Category) or ""
end

-- 取武器字段：优先实体运行时值，退回注册表 SWEP 表（NPC 手持武器常只有注册表字段完整）
function WeaponField(wep, key)
	if not IsValid(wep) then return nil end
	local v = wep[key]
	if v ~= nil then return v end
	local t = weapons.Get(wep:GetClass())
	return t and t[key]
end

-- 医疗物品：Category "ZCity Medicine" / ScrappersSlot "Medicine" / 医疗基类或类名
function IsMedical(wep)
	if not IsValid(wep) then return false end
	local cat = (WeaponCategory(wep) or ""):lower()
	if cat:find("medicine") or cat:find("medical") or cat:find("medic") then return true end
	if WeaponField(wep, "ScrappersSlot") == "Medicine" then return true end
	local base = WeaponField(wep, "Base")
	if base == "weapon_bandage_sh" or base == "weapon_hg_medicine_base" then return true end
	local c = wep:GetClass():lower()
	if c:find("bandage") or c:find("medkit") or c:find("medicine") or c:find("morphine")
	   or c:find("naloxone") or c:find("bloodbag") or c:find("tourniquet")
	   or c:find("consumable") then return true end
	return MEDICAL_WEAPON_CLASSES[c] or false
end

-- 冷兵器（含空手）：ismelee / Base "weapon_melee" / Category "Weapons - Melee" / 类名
function IsMelee(wep)
	if not IsValid(wep) then return false end
	if WeaponField(wep, "ismelee") == true or WeaponField(wep, "ismelee2") == true then return true end
	if wep.IsMeleeWeapon == true then return true end
	local base = WeaponField(wep, "Base")
	if base == "weapon_melee" or base == "weapon_hands_sh" then return true end
	local cat = (WeaponCategory(wep) or ""):lower()
	if cat:find("melee") then return true end
	local c = wep:GetClass():lower()
	if c:find("knife") or c:find("axe") or c:find("machete") or c:find("crowbar")
	   or c:find("sledge") or c:find("spear") or c:find("tonfa") or c:find("tomahawk")
	   or c:find("hands") then return true end
	return MELEE_WEAPON_CLASSES[c] or false
end

-- 枪械：本体以 Primary.Ammo 是否为真实口径区分（近战 / 医疗 / 空手均为 "none"）
function IsHotWeapon(wep)
	if not IsValid(wep) then return false end           -- 空手
	if IsMedical(wep) or IsMelee(wep) then return false end
	local p = WeaponField(wep, "Primary")
	local ammo = p and p.Ammo or nil
	if ammo and ammo ~= "" and ammo ~= "none" then return true end
	if HOT_WEAPON_CLASSES[wep:GetClass()] or BULLET_AMMO[ammo] then return true end
	local cat = (WeaponCategory(wep) or ""):lower()
	if cat:find("pistol") or cat:find("machinegun") or cat:find("assault")
	   or cat:find("rifle") or cat:find("shotgun") or cat:find("sniper")
	   or cat:find("smg") or cat:find("launcher") then return true end
	local c = wep:GetClass():lower()
	if c:find("gun") or c:find("pistol") or c:find("smg") or c:find("rifle") or c:find("shotgun") then return true end
	return false
end

-- 阵营敌对判定：不同队伍 = 敌对；ENEMY_TEAMS 非空时改以该表为准
function IsHostileFaction(scanner, target)
	if not IsValid(scanner) or not IsValid(target) or scanner == target then return false end
	local ts, tt = scanner:Team(), target:Team()
	if ts == TEAM_SPECTATOR or tt == TEAM_SPECTATOR then return false end
	if next(ENEMY_TEAMS) then
		return ENEMY_TEAMS[tt] == true
	end
	return ts ~= tt
end

-- 是否处于"真正的阵营对抗"模式：存在 >=2 个非旁观队伍，或已手动配置 ENEMY_TEAMS
function HasFactionSystem()
	if next(ENEMY_TEAMS) then return true end
	local teams = {}
	for _, ply in player.Iterator() do
		if ply:Team() ~= TEAM_SPECTATOR then
			teams[ply:Team()] = true
		end
	end
	local n = 0
	for _ in pairs(teams) do n = n + 1 end
	return n >= 2
end

-- 颜色判定（新规则：只看友方标记 / 实体类型 / 手持武器，不再看队伍阵营与 NPC 敌意）
--  · NextBot                       → 红（一律，不受友方标记影响）
--  · 被扫描者标友的玩家 / NPC      → 绿
--  · 手持枪械的玩家 / NPC          → 红
--  · 空手 / 医疗 / 冷兵器的单位    → 黄
-- factionMode / scanner 参数保留仅为兼容既有调用点，判定中不再使用
function ClassifyTarget(ent, scanner, marks, factionMode)
	if not IsValid(ent) then return COLOR_YELLOW end

	-- 1. NextBot 一律红（优先于友方标记）
	if ent:IsNextBot() then return COLOR_RED end

	-- 2. 被扫描者标友的玩家 / NPC → 绿（NextBot 已在上面排除）
	if ent:IsPlayer() or ent:IsNPC() then
		if marks and marks[ent] then return COLOR_GREEN end

		-- 3. 按当前手持武器：枪械红；空手 / 医疗 / 冷兵器（含无法识别）黄
		if IsHotWeapon(ent:GetActiveWeapon()) then return COLOR_RED end
		return COLOR_YELLOW
	end

	return COLOR_YELLOW
end

if CLIENT then
	ZSCAN_CLIENT_RENDER = false  -- 腕表扫描时由腕表客户端置 true，放行共享渲染钩子
	ZSCAN_TARGET_COUNT = 0       -- 最近一次 zscan_data 的有效目标数（腕表 HUD 用）

	-- 生成菜单分类图标：必须是材质路径（同本体 cl_misc.lua 的写法），模型路径会渲染成 error
	list.Set("ContentCategoryIcons", "Zcity Scan", "entities/weapon_zscan.png")

	-- ===== 冷却表显（两端共用）：图标从满格到空格，比例与剩余冷却时间线性同步 =====
	ZSCAN_CD_DESKTOP = 0   -- 台式冷却结束时刻（客户端本地时钟）
	ZSCAN_CD_WATCH   = 0   -- 腕表冷却结束时刻

	net.Receive("zscan_cooldown", function()
		ZSCAN_CD_DESKTOP = CurTime() + net.ReadFloat()
	end)
	net.Receive("zscan_wcooldown", function()
		ZSCAN_CD_WATCH = CurTime() + net.ReadFloat()
	end)

	-- frac = 剩余冷却 / 总冷却（1→0）：整张图标为"满格"，按 frac 从满倒空（水位下降），0 为"空格"
	function ZScanDrawCooldownIcon(mat, x, y, size, alpha, frac)
		surface.SetDrawColor(10, 10, 10, 210)
		surface.DrawRect(x - 2, y - 2, size + 4, size + 4)
		frac = math.Clamp(frac or 0, 0, 1)
		if frac <= 0 or not mat or mat:IsError() then return end
		local h = size * frac
		surface.SetDrawColor(255, 255, 255, alpha)
		surface.SetMaterial(mat)
		surface.DrawTexturedRectUV(x, y + (size - h), size, h, 0, 1 - frac, 1, 1)
	end

	-- 冷却 HUD：图标从满格到空格，与剩余冷却时间线性同步（两端共用，各自传自己的图标/时刻）
	function ZScanDrawCooldownHUD(mat, endTime, duration, x, y)
		if not duration or duration <= 0 then return end
		local remain = (endTime or 0) - CurTime()
		if remain <= 0 then return end
		local size = 64
		ZScanDrawCooldownIcon(mat, x, y, size, 255, remain / duration)
		draw.SimpleText("COOLDOWN  " .. string.format("%.1f", remain) .. "s",
			"DermaDefault", x + size / 2, y + size + 4, Color(255, 200, 80), TEXT_ALIGN_CENTER)
	end

	local CooldownIconDesktop = Material("entities/weapon_zscan.png")

	local ScanData = {}     -- entIndex -> {ent, pos, col, marked}
	local Scanning = false   -- 台式扫描者（HUD + 渲染）
	local Receiving = false  -- 台式被标记者接收共享视野（仅渲染）
	local Charge   = 0
	local ScanEndClient = 0  -- 台式扫描结束时刻（本地估算）

	local COL = {
		[COLOR_RED]    = Color(255, 60, 60),
		[COLOR_YELLOW] = Color(255, 230, 60),
		[COLOR_GREEN]  = Color(60, 255, 80),
	}

	net.Receive("zscan_data", function()
		local scanner = net.ReadEntity()
		local n = net.ReadUInt(16)
		ScanData = {}
		local count = 0
		for i = 1, n do
			local e = net.ReadEntity()
			local pos = net.ReadVector()
			local name = net.ReadString()
			local col = net.ReadUInt(2)
			local marked = net.ReadBool()
			if IsValid(e) then
				ScanData[e:EntIndex()] = { ent = e, pos = pos, name = name, col = col, marked = marked }
				count = count + 1
			end
		end
		ZSCAN_TARGET_COUNT = count
	end)

	net.Receive("zscan_state", function()
		Scanning = net.ReadBool()
		if Scanning then
			ScanEndClient = CurTime() + SCAN_DURATION
			Charge = 0   -- 开始扫描时立刻隐藏蓄力条（限流后最后一包可能停在 <1 的进度）
		end
		if not Scanning and not Receiving then ScanData = {}; Charge = 0 end
	end)

	net.Receive("zscan_view", function()
		Receiving = net.ReadBool()
		if not Receiving and not Scanning then ScanData = {} end  -- 断开共享视野时清空
	end)

	net.Receive("zscan_charge", function()
		Charge = net.ReadFloat()
	end)

	net.Receive("zscan_msg", function()
		chat.AddText(Color(120, 200, 255), "[SCAN] ", Color(255, 255, 255), net.ReadString())
	end)

	-- ===== 死亡兜底（客户端自行复位）=====
	-- 服务端清理包可能因真死时武器被本体转移给尸体、SWEP Think 停跑而永远发不出；
	-- 若只依赖网络包，蓄力条 / 扫描 HUD / 透视图标会卡在最后一次画面，直到下次开始扫描才被覆盖。
	-- 因此客户端每帧检测本地玩家是否已死亡/昏迷，直接清空全部"扫描进程"状态（幂等）。
	local function ZScanClientDowned()
		local lp = LocalPlayer()
		-- 只针对真死；倒地/昏迷(otrub) 时 Alive() 仍为真，保持既有行为不变
		return IsValid(lp) and not lp:Alive()
	end

	hook.Add("Think", "zscan_client_dead_reset", function()
		if not ZScanClientDowned() then return end
		Scanning = false
		Receiving = false
		Charge = 0
		ScanData = {}
		ScanEndClient = 0
		ZSCAN_CLIENT_RENDER = false
		ZSCAN_TARGET_COUNT = 0
		if ZScanWatchClientReset then ZScanWatchClientReset() end
	end)

	-- HUD：台式蓄力进度条 + 扫描状态
	hook.Add("HUDPaint", "zscan_hud", function()
		if not ZScanZCityReady() then return end
		if Charge > 0 and Charge < 1 and not Scanning then
			local w, h = 320, 16
			local x, y = (ScrW() - w) / 2, ScrH() - 130
			surface.SetDrawColor(10, 10, 10, 210)
			surface.DrawRect(x - 2, y - 2, w + 4, h + 4)
			surface.SetDrawColor(120, 200, 255, 255)
			surface.DrawRect(x, y, w * Charge, h)
			draw.SimpleText("SCAN CHARGE  " .. math.floor(Charge * SCAN_HOLD) .. "s / " .. SCAN_HOLD .. "s",
				"DermaDefault", x, y - 18, Color(255, 255, 255), TEXT_ALIGN_LEFT)
		end

		if Scanning then
			local remain = math.max(0, ScanEndClient - CurTime())
			draw.SimpleText("SCAN ACTIVE — " .. table.Count(ScanData) .. " targets",
				"DermaDefault", ScrW() / 2, ScrH() - 150, Color(120, 255, 120), TEXT_ALIGN_CENTER)
			draw.SimpleText("DETECTION ENDS IN " .. string.format("%.1f", remain) .. "s",
				"DermaDefault", ScrW() / 2, ScrH() - 168, Color(255, 200, 80), TEXT_ALIGN_CENTER)
			draw.SimpleText("Right-click a unit to mark / unmark friendly",
				"DermaDefault", ScrW() / 2, ScrH() - 186, Color(200, 200, 200), TEXT_ALIGN_CENTER)
		elseif Receiving then
			draw.SimpleText("RECEIVING SHARED SCAN",
				"DermaDefault", ScrW() / 2, ScrH() - 150, Color(120, 200, 255), TEXT_ALIGN_CENTER)
		end

		-- 冷却表显：台式武器图标从满格到空格，与剩余冷却时间同步
		ZScanDrawCooldownHUD(CooldownIconDesktop, ZSCAN_CD_DESKTOP, SCAN_COOLDOWN,
			ScrW() / 2 - 74, ScrH() - 300)
	end)

	-- 透视标点渲染（无视遮挡；台式扫描者/被标记者/腕表扫描者共用）
	hook.Add("PostDrawTranslucentRenderables", "zscan_render", function(bDrawingDepth, bDrawingSkybox)
		-- 该钩子每帧会被调用多次（深度预渲染 + 正常渲染 + 天空盒）；只在正常渲染阶段画一次，
		-- 否则透视标记会被重复绘制，出现重影 / 半透明闪烁。
		if bDrawingDepth or bDrawingSkybox then return end
		if not ZScanZCityReady() then return end
		if not (Scanning or Receiving or ZSCAN_CLIENT_RENDER) then return end
		local lp = LocalPlayer()
		if not IsValid(lp) or not lp:Alive() then return end

		cam.IgnoreZ(true)
		local ang = lp:EyeAngles()
		ang:RotateAroundAxis(ang:Right(), 90)
		ang:RotateAroundAxis(ang:Up(), -90)

		for _, d in pairs(ScanData) do
			local ent = d.ent
			if IsValid(ent) then
				local pos = ent:GetPos()
				local col = COL[d.col] or COL[COLOR_YELLOW]

				-- 线框球（穿透墙体）
				render.DrawWireframeSphere(pos + Vector(0, 0, 30), 22, 8, 8, col, true)

				-- 朝向相机的文字标签
				cam.Start3D2D(pos + Vector(0, 0, 58), ang, 0.22)
					local name = d.name or (ent:IsPlayer() and ent:Nick() or ent:GetClass())
					local dist = math.Round(ScanEntityOf(lp):GetPos():Distance(pos))
					local label = name .. "  " .. dist .. "u" .. (d.marked and "  [FRIEND]" or "")
					draw.SimpleTextOutlined(label, "DermaDefault", 0, 0, col,
						TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, Color(0, 0, 0, 255))
				cam.End3D2D()
			end
		end

		cam.IgnoreZ(false)
	end)
end
