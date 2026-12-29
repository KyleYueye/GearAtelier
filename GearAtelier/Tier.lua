local _, NS = ...
local Tier, Loot = {}, NS.Loot
NS.Tier = Tier

-- ItemSetSpell and ChrSpecialization identify each class. ItemSparse confirms
-- all nine slot offsets from the helm in both seasons. Only five pieces have
-- ItemSet membership. Each boss drops four tokens in cloth-to-plate order.
local seasons = {
    [2] = {
        raid=1320, name="烈毒之渊",
        sets = {
            [1]  = {id=2067, armor=4, helm=271456},
            [2]  = {id=2062, armor=4, helm=271465},
            [3]  = {id=2059, armor=3, helm=271492},
            [4]  = {id=2064, armor=2, helm=271510},
            [5]  = {id=2063, armor=1, helm=271555},
            [6]  = {id=2055, armor=4, helm=271474},
            [7]  = {id=2065, armor=3, helm=271483},
            [8]  = {id=2060, armor=1, helm=271564},
            [9]  = {id=2066, armor=1, helm=271546},
            [10] = {id=2061, armor=2, helm=271519},
            [11] = {id=2057, armor=2, helm=271528},
            [12] = {id=2056, armor=2, helm=271537},
            [13] = {id=2058, armor=3, helm=271501},
        },
        drops = {
            [1]  = {boss=2887, token=270914, name="双子毒牙"},
            [3]  = {boss=2894, token=270922, name="迷失的探险者"},
            [5]  = {boss=2882, token=270926, name="万毒邪祟者瓦什尼克"},
            [10] = {boss=2874, token=270910, name="陵寝哨兵"},
            [7]  = {boss=2871, token=270918, name="斯索拉克"},
        },
    },
    [3] = {
        raid=1327, name="世界之核",
        sets = {
            [1]  = {id=2128, armor=4, helm=281757},
            [2]  = {id=2123, armor=4, helm=281766},
            [3]  = {id=2120, armor=3, helm=281793},
            [4]  = {id=2125, armor=2, helm=281811},
            [5]  = {id=2124, armor=1, helm=281856},
            [6]  = {id=2116, armor=4, helm=281775},
            [7]  = {id=2126, armor=3, helm=281784},
            [8]  = {id=2121, armor=1, helm=281865},
            [9]  = {id=2127, armor=1, helm=281847},
            [10] = {id=2122, armor=2, helm=281820},
            [11] = {id=2118, armor=2, helm=281829},
            [12] = {id=2117, armor=2, helm=281838},
            [13] = {id=2119, armor=3, helm=281802},
        },
        drops = {
            [1]  = {boss=2906, token=281875, name="神谕者"},
            [3]  = {boss=2903, token=281883, name="凯瑟雷扎尔，湮灭之握"},
            [5]  = {boss=2905, token=281887, name="维希拉斯"},
            [10] = {boss=2904, token=281871, name="熔炉守望者埃库图斯"},
            [7]  = {boss=2907, token=281879, name="至尊吉美尔鲁斯"},
        },
    },
}
local slots = {1,3,5,10,7,6,9,8,15}
local offsets = {[1]=0, [3]=-2, [5]=3, [10]=1, [7]=-1, [6]=-3, [9]=-4, [8]=2, [15]=-5}
Tier.owner={}
for _,season in pairs(seasons) do
    for class,set in pairs(season.sets) do
        for slot,offset in pairs(offsets) do
            set[slot]=set.helm+offset
            Tier.owner[set[slot]]=class
        end
    end
end

local function current()
    local sd = Loot.Season()
    local season
    if NS.Advisor.IsSeasonTwo(sd) then season = seasons[2]
    elseif NS.Advisor.IsSeasonThree(sd) then season = seasons[3]
    else return end
    local _, _, classID = UnitClass("player")
    if issecretvalue and issecretvalue(classID) then return nil, season end
    return season.sets[classID], season, sd
end

function Tier.Armor()
    local set=current()
    return set and set.armor
end

function Tier.IsSlot(slot)
    return offsets[slot] ~= nil
end

-- Use the IDs of the pieces in the plan, including imported or bag items.
-- The native tooltip counts what is actually worn, which can be different.
function Tier.Count(items)
    local set, season = current()
    local count = 0
    if set then
        for slot in pairs(season.drops) do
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

local function piece(set, slot, spec, track, rank, season, sd, ilvl, ctx)
    local id, drop = set[slot], season.drops[slot]
    local _, _, _, loc, icon, _, armor = C_Item.GetItemInfoInstant(id)
    local info = {C_Item.GetItemInfo(id)}
    if not loc or not info[1] then return nil, "loading" end
    -- Even plate, mail and leather classes use the cloth subclass for cloaks.
    local armorType = slot == 15 and 1 or set.armor
    if not Loot.Fits(loc, slot, spec) or (armor and armor ~= armorType)
        or (info[16] and info[16] ~= 0 and (not drop or info[16] ~= set.id)) then
        return nil, "mismatch"
    end
    local ok=NS.Equipment.Check({itemID=id},slot,spec,ctx)
    if not ok then return nil, ok==nil and "loading" or "unavailable" end
    local link, reason = Loot.Preview(id, loc, "tier", spec, track, rank)
    if not link then return nil, reason end
    local row = {
        itemID=id, name=info[1], icon=icon, equipLoc=loc, slot=slot, specID=spec,
        kind="tier", source="配套散件",
        link=link, track=track, rank=rank, ilvl=ilvl,
    }
    if drop then
        local names = sd and sd.raidEncounterCacheNames
        row.sourceID, row.source = drop.boss, (names and names[drop.boss]) or drop.name
        row.raidName = (sd and sd.instanceNames and sd.instanceNames[season.raid]) or season.name
        row.tokenID = drop.token + set.armor - 1
        row.tokenName = C_Item.GetItemInfo(row.tokenID)
        if not row.tokenName then Loot.Request(row.tokenID) end
    end
    return row
end

function Tier.List(spec, track, rank)
    local rows = {}
    local set, season, sd = current()
    if not season then return rows, "当前赛季暂无套装数据" end
    if not set then return rows, "等待职业数据" end
    local levels = Loot.Tracks()[track]
    if not levels or not levels[rank] or rank > 6 then
        return rows, "请选择英雄或神话等级"
    end
    local ctx=NS.Equipment.Context(spec)
    local loading, mismatch = false, false
    for _, slot in ipairs(slots) do
        local row, reason = piece(set, slot, spec, track, rank, season, sd, levels[rank], ctx)
        if row then
            rows[#rows+1] = row
        elseif reason == "loading" then
            Loot.Request(set[slot])
            loading = true
        elseif reason ~= "unavailable" then
            mismatch = true
        end
    end
    if loading then return rows, "正在读取职业套装…" end
    if mismatch then return rows, "已隐藏部位、套装或装等无法核实的装备" end
    return rows
end
