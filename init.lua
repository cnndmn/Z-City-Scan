if SERVER then AddCSLuaFile("shared.lua") AddCSLuaFile("cl_init.lua") end
include("shared.lua")

-- 两个音效都是 HL2 的 _loop 文件，EmitSound 后不会自然停；所有终止路径都要显式 StopSound
local function StopSounds(ply)
	if not IsValid(ply) then return end
	ply:StopSound(ZSCAN_CHARGE_SOUND)
	ply:StopSound(ZSCAN_SCAN_SOUND)
end

-- 炮艇待机音是 _loop 文件：先掐掉上一次残留，播一次短暂提示后自动停，不会一轮扫描里老响
local function PlayScanSound(ply)
	if not IsValid(ply) then return end
	ply:StopSound(ZSCAN_SCAN_SOUND)
	ply:EmitSound(ZSCAN_SCAN_SOUND, 75, ZSCAN_SCAN_PITCH)
	timer.Simple(1.5, function()
		if IsValid(ply) then ply:StopSound(ZSCAN_SCAN_SOUND) end
	end)
end

SWEP.Primary.ClipSize        = -1
SWEP.Primary.DefaultClip     = -1
SWEP.Primary.Automatic       = true
SWEP.Secondary.ClipSize      = -1
SWEP.Secondary.DefaultClip   = -1
SWEP.Secondary.Automatic     = false

function SWEP:Initialize()
	self.Charging    = false
	self.ChargeStart = 0
	self.LastSec    = -1
	self.Scanning   = false
	self.ScanEnd    = 0
	self.Marks      = {}   -- ent -> true（友方标记）
	self.ScanTargets = {}  -- 扫描开始时锁定的目标快照
	self.ScanTimer  = nil
	self.CooldownEnd = 0   -- 冷却结束时刻（服务端）
	self:SetHoldType("normal")
end

function SWEP:SetupDataTables() end
function SWEP:Reload() return false end
function SWEP:PrimaryAttack() return false end  -- 蓄力走 Think，不在这里开火

function SWEP:SendMsg(ply, text)
	if not IsValid(ply) then return end
	net.Start("zscan_msg")
	net.WriteString(text)
	net.Send(ply)
end

function SWEP:Think()
	-- 先保留 tpik 基类的持握逻辑，再跑我们的蓄力/扫描
	if self.HoldType and self.GetHoldType and self:GetHoldType() ~= self.HoldType then
		self:SetHoldType(self.HoldType)
	end
	if self.AddThink then self:AddThink() end

	if not SERVER then return end
	if not ZScanZCityReady() then return end
	local owner = self:GetOwner()
	if not IsValid(owner) then return end

	if self.Scanning then return end   -- 快照扫描由 StartScan 的 5 秒定时器负责

	-- 冷却中：不响应左键蓄力，避免冷却被长按绕过
	if CurTime() < (self.CooldownEnd or 0) then
		if self.Charging then
			self.Charging = false
			self.LastSec = -1
			StopSounds(owner)
			net.Start("zscan_charge")
			net.WriteFloat(0)
			net.Send(owner)
		end
		return
	end

	-- 左键长按蓄力
	local holding = owner:KeyDown(IN_ATTACK)
	if holding then
		if not self.Charging then
			self.Charging = true
			self.ChargeStart = CurTime()
			self.LastSec = -1
			self.NextChargeSend = 0   -- 起始帧立即发包，进度条不延迟
			if IsValid(owner) then owner:EmitSound(ZSCAN_CHARGE_SOUND, 75, ZSCAN_CHARGE_PITCH) end
		end

		local t = CurTime() - self.ChargeStart

		-- 限流：旧版每帧发包（约 66 条/秒），蓄力 8 秒会向单人灌 500+ 条网络消息；10Hz 足够 HUD 平滑
		if CurTime() >= (self.NextChargeSend or 0) then
			self.NextChargeSend = CurTime() + 0.1
			net.Start("zscan_charge")
			net.WriteFloat(math.min(t / SCAN_HOLD, 1))
			net.Send(owner)
		end

		if t >= SCAN_HOLD then
			self.Charging = false
			StopSounds(owner)   -- 蓄满立刻停蓄力音，随后开扫音接管
			self:StartScan()
		end
	else
		if self.Charging then
			self.Charging = false
			self.LastSec = -1
			StopSounds(owner)   -- 中途松开左键也立刻停
			net.Start("zscan_charge")
			net.WriteFloat(0)
			net.Send(owner)
		end
	end
end

function SWEP:StartScan()
	if not ZScanZCityReady() then return end
	local owner = self:GetOwner()
	if not IsValid(owner) then return end
	if CurTime() < (self.CooldownEnd or 0) then return end

	self.Scanning   = true
	self.ScanEnd    = CurTime() + SCAN_DURATION
	self.LastScan   = 0
	self.ScanTargets = {}   -- 动态侦测：扫描期间持续纳入 / 剔除范围内目标（台式 111m）
	self.FactionMode = HasFactionSystem()  -- 缓存阵营模式（扫描期间复用，省去每次遍历全服玩家）

	local center = ScanEntityOf(owner):GetPos()
	local r2 = SCAN_RADIUS_DESKTOP * SCAN_RADIUS_DESKTOP

	-- 锁定扫描开始瞬间在范围内的目标（玩家/NPC/NextBot，含布娃娃）
	for _, ply in ipairs(player.GetAll()) do
		if ply ~= owner and PlayerScannable(ply) and ScanEntityOf(ply):GetPos():DistToSqr(center) <= r2 then
			self.ScanTargets[ply] = true
		end
	end
	for _, ent in ipairs(ents.FindInSphere(center, SCAN_RADIUS_DESKTOP)) do
		if (ent:IsNPC() or ent:IsNextBot()) and ent ~= owner and IsValid(ent)
			and ent:GetPos():DistToSqr(center) <= r2 then
			self.ScanTargets[ent] = true
		end
	end

	net.Start("zscan_state"); net.WriteBool(true); net.Send(owner)

	self:DoScan()
	PlayScanSound(owner)

	timer.Simple(SCAN_REPEAT, function()
		if not IsValid(self) or not self.Scanning then return end
		self:DoScan()
		local o = self:GetOwner()
		PlayScanSound(o)   -- 第二次快照：再播一次，仍只响 1.5 秒
		self:FinishScan()
	end)
end

function SWEP:FinishScan()
	if not self.Scanning then return end
	self.Scanning = false
	self.ScanEnd = 0
	self.CooldownEnd = CurTime() + SCAN_COOLDOWN
	local owner = self:GetOwner()
	if IsValid(owner) then
		-- 扫描音由 PlayScanSound 的 1.5 秒定时器收尾；这里只停可能残留的蓄力音
		owner:StopSound(ZSCAN_CHARGE_SOUND)
		net.Start("zscan_state"); net.WriteBool(false); net.Send(owner)
		net.Start("zscan_charge"); net.WriteFloat(0); net.Send(owner)
		net.Start("zscan_cooldown"); net.WriteFloat(SCAN_COOLDOWN); net.Send(owner)
	end
end

function SWEP:StopScan(natural)
	local owner = self:GetOwner()
	local activeScan = self.Scanning or self.ScanTimer ~= nil

	-- 仅蓄力、尚未开始扫描：只复位客户端蓄力条。
	-- 旧版在此直接 return，切枪/丢弃武器后 Think 停跑，客户端 SCAN CHARGE 进度条会永久卡在最后数值。
	if not activeScan then
		if self.Charging then
			self.Charging = false
			self.LastSec  = -1
			StopSounds(owner)
			if IsValid(owner) then
				net.Start("zscan_charge"); net.WriteFloat(0); net.Send(owner)
			end
		end
		return
	end

	self.Charging = false
	self.LastSec  = -1
	self.Scanning = false
	StopSounds(owner)   -- 切枪/丢枪/死亡中断：蓄力音与扫描音都立刻停

	if self.ScanTimer then timer.Remove(self.ScanTimer) end
	self.ScanTimer = nil

	-- 通知所有曾被标记的单位
	for m, _ in pairs(self.Marks) do
		if IsValid(m) and m:IsPlayer() then
			if natural then
				self:SendMsg(m, "Scanner ended. Shared vision closed.")
			else
				self:SendMsg(m, "Scanner terminated. Your friendly mark cleared.")
			end
		end
	end

	-- 切断所有被标记者的共享视野（清空数据 + 关闭接收）— 无论自然结束还是死亡，都须在清标记前执行
	for m, _ in pairs(self.Marks) do
		if IsValid(m) and m:IsPlayer() then
			self:SendScanData(m, {}, owner)
			net.Start("zscan_view"); net.WriteBool(false); net.Send(m)
		end
	end

	if not natural then
		self.Marks = {}
	end

	-- 一次扫描结束 → 进入冷却（4s）；中止/切枪同样计入，避免绕过
	self.CooldownEnd = CurTime() + SCAN_COOLDOWN
	if IsValid(owner) then
		net.Start("zscan_state"); net.WriteBool(false); net.Send(owner)
		net.Start("zscan_charge"); net.WriteFloat(0); net.Send(owner)
		net.Start("zscan_cooldown"); net.WriteFloat(SCAN_COOLDOWN); net.Send(owner)
	end
end

function SWEP:DoScan()
	local owner = self:GetOwner()
	if not IsValid(owner) then return end
	local center = ScanEntityOf(owner):GetPos()
	local r2 = SCAN_RADIUS_DESKTOP * SCAN_RADIUS_DESKTOP
	local fm = self.FactionMode  -- 复用扫描开始时缓存的阵营模式

	-- 1) 清理：已死亡 / 失效 / 离开范围的目标（脱离侦测范围即剔除，不再侦测）
	local notify = false
	for e, _ in pairs(self.ScanTargets) do
		local invalid = not IsValid(e)
		local dead =
			invalid or
			(e:IsPlayer() and not e:Alive()) or
			((e:IsNPC() or e:IsNextBot()) and e:Health() <= 0)
		local out = not invalid and e:GetPos():DistToSqr(center) > r2
		if dead then
			self.ScanTargets[e] = nil
			if self.Marks[e] then
				self.Marks[e] = nil
				-- 被标记者死亡：立刻关闭共享视野，否则其客户端 HUD 会一直停在 RECEIVING
				if not invalid and e:IsPlayer() then
					self:SendScanData(e, {}, owner)
					net.Start("zscan_view"); net.WriteBool(false); net.Send(e)
				end
			end
			notify = true
		elseif out then
			self.ScanTargets[e] = nil
			-- 暂时离开侦测范围：暂停共享视野，但保留友方标记；回到范围后 DoScan 会自动恢复
			if self.Marks[e] and e:IsPlayer() then
				self:SendScanData(e, {}, owner)
				net.Start("zscan_view"); net.WriteBool(false); net.Send(e)
			end
		end
	end
	if notify then self:SendMsg(owner, "Marked target down.") end

	-- 2) 动态纳入：范围内（含重新回来 / 新进入）的玩家 / NPC / NextBot 一律侦测，直到侦测时间耗尽
	for _, ply in ipairs(player.GetAll()) do
		if ply ~= owner and PlayerScannable(ply) and ScanEntityOf(ply):GetPos():DistToSqr(center) <= r2 then
			self.ScanTargets[ply] = true
		end
	end
	for _, ent in ipairs(ents.FindInSphere(center, SCAN_RADIUS_DESKTOP)) do
		if (ent:IsNPC() or ent:IsNextBot()) and ent ~= owner and IsValid(ent)
			and ent:GetPos():DistToSqr(center) <= r2 then
			self.ScanTargets[ent] = true
		end
	end

	-- 3) 构建下发列表（当前在侦测范围内的目标）
	local list = {}
	for e, _ in pairs(self.ScanTargets) do
		if IsValid(e) then
			local vis = (e:IsPlayer() and ScanEntityOf(e)) or e
			list[#list + 1] = {
				ent    = vis,
				pos    = vis:GetPos(),
				name   = e:IsPlayer() and e:Nick() or e:GetClass(),
				col    = ClassifyTarget(e, owner, self.Marks, fm),
				marked = self.Marks[e] == true,
			}
		end
	end

	self:SendScanData(owner, list, owner)

	-- 共享视野：把扫描者侦测到的全部目标 + 扫描者本人 + 其他被标记者（绿）下发给每位被标记队友
	for m, _ in pairs(self.Marks) do
		if IsValid(m) and m:IsPlayer() and self.ScanTargets[m] then
			local share = {}
			-- 扫描者侦测到的目标（敌人红 / 中性黄 / 友方绿）
			for e, _ in pairs(self.ScanTargets) do
				if IsValid(e) then
					local vis = (e:IsPlayer() and ScanEntityOf(e)) or e
					share[#share + 1] = {
						ent    = vis,
						pos    = vis:GetPos(),
						name   = e:IsPlayer() and e:Nick() or e:GetClass(),
						col    = ClassifyTarget(e, owner, self.Marks, fm),
						marked = self.Marks[e] == true,
					}
				end
			end
			-- 扫描者本人（绿）
			share[#share + 1] = {
				ent    = ScanEntityOf(owner),
				name   = owner:Nick(),
				col    = COLOR_GREEN,
				marked = false,
			}
			-- 其他被标记的队友（绿，互看，避免误伤）
			for m2, _ in pairs(self.Marks) do
				if m2 ~= m and IsValid(m2) and m2:IsPlayer() then
					share[#share + 1] = {
						ent    = ScanEntityOf(m2),
						name   = m2:Nick(),
						col    = COLOR_GREEN,
						marked = true,
					}
				end
			end
			self:SendScanData(m, share, owner)
			net.Start("zscan_view"); net.WriteBool(true); net.Send(m)
		end
	end
end

function SWEP:SendScanData(recipient, list, scanner)
	if not IsValid(recipient) then return end

	-- 只发包内有效实体；计数用 16 位（原 8 位上限 255，111m 内目标一多就会触发 WriteUInt 越界报错）
	local send = {}
	for i = 1, #list do
		local d = list[i]
		if IsValid(d.ent) then
			send[#send + 1] = d
			if #send >= 65535 then break end
		end
	end

	net.Start("zscan_data")
	net.WriteEntity(IsValid(scanner) and scanner or NULL)
	net.WriteUInt(#send, 16)
	for i = 1, #send do
		local d = send[i]
		net.WriteEntity(d.ent)
		net.WriteVector(d.pos or d.ent:GetPos())
		net.WriteString(d.name or "")
		net.WriteUInt(d.col, 2)
		net.WriteBool(d.marked)
	end
	net.Send(recipient)
end

function SWEP:SecondaryAttack()
	if not SERVER then return end
	if not ZScanZCityReady() then return end
	self:SetNextSecondaryFire(CurTime() + 0.4)

	local owner = self:GetOwner()
	if not IsValid(owner) then return end

	-- 标记随时可用；仅扫描者死亡 / 昏迷(otrub) / 布娃娃(倒地)时不可用
	local org = owner.organism or {}
	if not owner:Alive() or org.otrub or IsValid(owner.FakeRagdoll) then
		self:SendMsg(owner, "Cannot mark right now.")
		return
	end

	local center = ScanEntityOf(owner):GetPos()
	-- 主：按准星方向选最近目标（限制 111m；不依赖射线命中，规避 ZCity 玩家不可被 MASK_SHOT 命中的问题）
	local ent = OwnerOf(FindAimTarget(owner, center, SCAN_RADIUS_DESKTOP))  -- 倒地玩家返回的是布娃娃，映射回玩家本体

	-- 兜底：射线命中（瞄准锥偶尔选不到时）
	if not IsValid(ent) then
		local tr = util.TraceLine({
			start = owner:GetShootPos(),
			endpos = owner:GetShootPos() + owner:GetAimVector() * SCAN_RADIUS_DESKTOP,
			filter = owner,
			mask = MASK_SHOT,
		})
		ent = OwnerOf(tr.Entity)
	end

	-- 瞄准布娃娃时映射回玩家本体
	if not IsValid(ent) or not (ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot()) then
		self:SendMsg(owner, "Marking the air isn't any fun :(")  -- 右键空气彩蛋（仅扫描者本人可见）
		return
	end

	if self.Marks[ent] then
		self.Marks[ent] = nil
		self:SendMsg(owner, "Friendly mark removed.")
		if ent:IsPlayer() then
			self:SendMsg(ent, "Friendly mark removed by scanner.")
			-- 立即关闭该队友的共享视野
			self:SendScanData(ent, {}, owner)
			net.Start("zscan_view"); net.WriteBool(false); net.Send(ent)
		end
	else
		self.Marks[ent] = true
		self:SendMsg(owner, "Friendly mark set.")
		if ent:IsPlayer() then
			self:SendMsg(ent, "You were marked friendly. Shared vision active.")
		end
	end
	-- 快照模式：标记只记录颜色，不再触发重新扫描/跟踪
end

function SWEP:OnRemove()
	self:StopScan(false)
	-- tpik1 基类在客户端用 ClientsideModel 画手持平板；武器移除时回收，避免残留模型泄漏
	if IsValid(self.model) then
		self.model:Remove()
		self.model = nil
	end
end

-- 切换/收起武器：立即取消侦测，避免客户端残留透视与 HUD（切枪卡时间 bug）
function SWEP:Holster(weapon)
	self:StopScan(false)
	if self.BaseClass and self.BaseClass.Holster then
		return self.BaseClass.Holster(self, weapon)
	end
	return true
end

-- 装备时重置所有状态，确保无残留
function SWEP:Deploy()
	self.Charging    = false
	self.Scanning    = false
	self.ScanTargets = {}
	local o = self:GetOwner()
	if IsValid(o) then
		net.Start("zscan_state"); net.WriteBool(false); net.Send(o)
		net.Start("zscan_charge"); net.WriteFloat(0); net.Send(o)
	end
	if self.BaseClass and self.BaseClass.Deploy then
		return self.BaseClass.Deploy(self)
	end
	return true
end

if SERVER then
	hook.Add("PlayerDeath", "zscan_owner_death", function(victim)
		if not ZScanZCityReady() then return end
		for _, wep in ipairs(victim:GetWeapons()) do
			if wep.IsZScan then wep:StopScan(false) end
		end
		-- 真死时本体可能已把武器转移给尸体：GetWeapons() 为空、StopScan 从未触发；
		-- 且 StopScan 在"仅蓄力未扫描"时会提前 return 不发复位包。
		-- 因此无条件补发一次状态复位（幂等），保证客户端扫描/蓄力 HUD 立即清掉。
		if IsValid(victim) then
			StopSounds(victim)   -- 武器被转移时 StopScan 走不到，声音必须在这里兜底停掉
			net.Start("zscan_state"); net.WriteBool(false); net.Send(victim)
			net.Start("zscan_charge"); net.WriteFloat(0); net.Send(victim)
		end
	end)
end
