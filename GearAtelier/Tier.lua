local _, NS = ...
local Tier, Loot = {}, NS.Loot
NS.Tier = Tier

-- XPTR 12.2.0.71601, ItemSet / ItemSetSpell / ChrSpecialization / Item.
-- Class -> set, armor subclass (1 cloth ... 4 plate), actual equippable pieces.
-- Key by inventory slot, since neither DB2 nor the journal promises slot order.
local sets = {
    [1]  = {id=2128, armor=4, [1]=281757, [3]=281755, [5]=281760, [10]=281758, [7]=281756},
    [2]  = {id=2123, armor=4, [1]=281766, [3]=281764, [5]=281769, [10]=281767, [7]=281765},
    [3]  = {id=2120, armor=3, [1]=281793, [3]=281791, [5]=281796, [10]=281794, [7]=281792},
    [4]  = {id=2125, armor=2, [1]=281811, [3]=281809, [5]=281814, [10]=281812, [7]=281810},
    [5]  = {id=2124, armor=1, [1]=281856, [3]=281854, [5]=281859, [10]=281857, [7]=281855},
    [6]  = {id=2116, armor=4, [1]=281775, [3]=281773, [5]=281778, [10]=281776, [7]=281774},
    [7]  = {id=2126, armor=3, [1]=281784, [3]=281782, [5]=281787, [10]=281785, [7]=281783},
    [8]  = {id=2121, armor=1, [1]=281865, [3]=281863, [5]=281868, [10]=281866, [7]=281864},
    [9]  = {id=2127, armor=1, [1]=281847, [3]=281845, [5]=281850, [10]=281848, [7]=281846},
    [10] = {id=2122, armor=2, [1]=281820, [3]=281818, [5]=281823, [10]=281821, [7]=281819},
    [11] = {id=2118, armor=2, [1]=281829, [3]=281827, [5]=281832, [10]=281830, [7]=281828},
    [12] = {id=2117, armor=2, [1]=281838, [3]=281836, [5]=281841, [10]=281839, [7]=281837},
    [13] = {id=2119, armor=3, [1]=281802, [3]=281800, [5]=281805, [10]=281803, [7]=281801},
}
local slots = {1,3,5,10,7,6,9,8,15}
-- ItemSparse 71601: four matching class pieces have no ItemSet ID. The
-- offsets from the helm are identical for all 13 classes in this build.
local extras = {[6]=-3, [9]=-4, [8]=2, [15]=-5}
for _,set in pairs(sets) do
    for slot,offset in pairs(extras) do set[slot]=set[1]+offset end
end
-- The Worldcore. Each boss has four consecutive tokens in armor subclass order.
local drops = {
    [1]  = {boss=2906, token=281875, name="神谕者"},
    [3]  = {boss=2903, token=281883, name="凯瑟雷扎尔，湮灭之握"},
    [5]  = {boss=2905, token=281887, name="维希拉斯"},
    [10] = {boss=2904, token=281871, name="熔炉守望者埃库图斯"},
    [7]  = {boss=2907, token=281879, name="至尊吉美尔鲁斯"},
}

local function current()
    local _, _, classID = UnitClass("player")
    if issecretvalue and issecretvalue(classID) then return end
    return sets[classID]
end

function Tier.Armor()
    local set=current()
    return set and set.armor
end

function Tier.IsSlot(slot)
    return drops[slot] ~= nil or extras[slot] ~= nil
end

-- Use the IDs of the pieces in the plan, including imported or bag items.
-- The native tooltip counts what is actually worn, which can be different.
function Tier.Count(items)
    local set, count = current(), 0
    if set then
        for slot in pairs(drops) do
            local piece = items[slot]
            if piece and piece.itemID == set[slot] then count = count + 1 end
        end
    end
    return count
end

function Tier.Name()
    local set = current()
    local name = set and C_Item.GetItemSetInfo and C_Item.GetItemSetInfo(set.id)
    if name and name ~= "" then return name end
    return (UnitClass("player") or "").."职业套装"
end

local function piece(set, slot, spec, track, rank, sd)
    local id, drop = set[slot], drops[slot]
    local _, _, _, loc, icon, _, armor = C_Item.GetItemInfoInstant(id)
    local info = {C_Item.GetItemInfo(id)}
    if not loc or not info[1] then return nil, "loading" end
    -- Even plate, mail and leather classes use the cloth subclass for cloaks.
    local armorType = slot == 15 and 1 or set.armor
    if not Loot.Fits(loc, slot, spec) or (armor and armor ~= armorType)
        or (info[16] and info[16] ~= 0 and (not drop or info[16] ~= set.id)) then
        return nil, "mismatch"
    end
    local link, reason = Loot.Preview(id, loc, "tier", spec, track, rank)
    if not link then return nil, reason end
    local row = {
        itemID=id, name=info[1], icon=icon, equipLoc=loc, slot=slot, specID=spec,
        kind="tier", source="配套散件",
        link=link, track=track, rank=rank, ilvl=Loot.Tracks()[track][rank],
    }
    if drop then
        local names = sd and sd.raidEncounterCacheNames
        row.sourceID, row.source = drop.boss, (names and names[drop.boss]) or drop.name
        row.raidName = (sd and sd.instanceNames[1327]) or "世界之核"
        row.tokenID = drop.token + set.armor - 1
        row.tokenName = C_Item.GetItemInfo(row.tokenID)
        if not row.tokenName then Loot.Request(row.tokenID) end
    end
    return row
end

function Tier.List(spec, track, rank)
    local set, rows = current(), {}
    if not set then return rows, "等待职业数据" end
    if not Loot.Tracks()[track] or not Loot.Tracks()[track][rank] then
        return rows, "请选择英雄或神话等级"
    end
    local sd = Loot.Season()
    if not NS.Advisor.IsSeasonThree(sd) then return rows, "套装表仅适用于 12.2 第 3 赛季" end
    local loading, mismatch = false, false
    for _, slot in ipairs(slots) do
        local row, reason = piece(set, slot, spec, track, rank, sd)
        if row then
            rows[#rows+1] = row
        elseif reason == "loading" then
            Loot.Request(set[slot])
            loading = true
        else
            mismatch = true
        end
    end
    if loading then return rows, "正在读取职业套装…" end
    if mismatch then return rows, "已隐藏部位、套装或装等无法核实的装备" end
    return rows
end
