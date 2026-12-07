-- 便携扫描终端（台式）— SWEP 配置
-- 共享核心（常量/布娃娃辅助/武器分类/阵营判定/网络字符串/客户端渲染）见 lua/autorun/sh_zscan_core.lua

SWEP.IsZScan = true
SWEP.Base = "weapon_tpik1_base"  -- 本体 TPIK 手持基类（Slot=1，和本体 Tablet 同款持握动作）
SWEP.PrintName = "Portable Scan Terminal"
SWEP.Author = "ZCity"
SWEP.Category = "Zcity Scan"
SWEP.Spawnable = true
SWEP.AdminOnly = false
SWEP.DrawAmmo = false
SWEP.DrawCrosshair = true

-- 外部引用资源 / External reference ONLY：本 mod 不内置/不分发任何模型或材质文件。
-- 下面只是路径字符串，实体 .mdl 由外部挂载的 ZCity content 工坊内容提供；
-- ZCity 采用 GNU AGPL-3.0，原作者署名与本 mod 创作声明见根目录 CREDITS.md。
-- 与本体 weapon_spawnmenu_pda 同款；与医疗 mod 无关。
SWEP.WorldModel = "models/nirrti/tablet/tablet_sfm.mdl"
SWEP.ViewModel = ""
SWEP.HoldType = "normal"

-- TPIK 手部绑定参数（与本体 weapon_spawnmenu_pda 一致）
SWEP.setrhik = true
SWEP.setlhik = true
SWEP.LHPos = Vector(0, -6.6, 0)
SWEP.LHAng = Angle(0, 0, 180)
SWEP.RHPosOffset = Vector(0, 0, -7.6)
SWEP.RHAngOffset = Angle(0, 15, -90)
SWEP.LHPosOffset = Vector(0, 0, -0.4)
SWEP.LHAngOffset = Angle(5, 0, 15)
SWEP.offsetVec = Vector(5, -7, -1)
SWEP.offsetAng = Angle(0, 90, 195)
SWEP.HeadPosOffset = Vector(15, 1.7, -5)
SWEP.HeadAngOffset = Angle(-90, 0, -90)
SWEP.BaseBone = "ValveBiped.Bip01_Head1"
SWEP.HoldLH = "normal"
SWEP.HoldRH = "normal"
SWEP.HoldClampMax = 35
SWEP.HoldClampMin = 35
SWEP.Skin = 1

-- 彻底禁止开火（高级终端仅靠 Think 读 IN_ATTACK 蓄力，PrimaryAttack 永不射击；客户端回退到 homigrad_base 基类亦不开火，此处双保险）
SWEP.Primary = { ClipSize = 0, DefaultClip = 0, Automatic = false, Ammo = "none" }
SWEP.Secondary = { ClipSize = 0, DefaultClip = 0, Automatic = false, Ammo = "none" }
function SWEP:PrimaryAttack() return false end
function SWEP:SecondaryAttack() return false end
function SWEP:Reload() return false end
function SWEP:CanPrimaryAttack() return false end
function SWEP:CanSecondaryAttack() return false end
