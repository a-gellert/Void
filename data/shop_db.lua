-- Products for real money. Ids are the same in the portal console and here; prices come from
-- the portal catalogue, so the game never shows a price it does not know.
-- All products are permanent: bought once, restored on every start (modules/shop.lua).
-- Everything sold here is paint: no product makes a ship stronger.
local M = {}

M.PRODUCTS = {
    { id = "skin_prism", skin = 25 },
    { id = "skin_magma", skin = 26 },
    { id = "skin_aurora", skin = 27 },
    { id = "skin_gold", skin = 28 },
    { id = "trail_rainbow", trail = 13 },
    { id = "trail_inferno", trail = 14 },
    { id = "trail_pulse", trail = 15 },
    { id = "style_pack", skins = { 25, 26, 27, 28 }, trails = { 13, 14, 15 } },
}

local by_id, by_skin, by_trail = {}, {}, {}
for _, p in ipairs(M.PRODUCTS) do
    by_id[p.id] = p
    if p.skin then by_skin[p.skin] = p end
    if p.trail then by_trail[p.trail] = p end
end

function M.get(id) return by_id[id] end
function M.for_skin(id) return by_skin[id] end
function M.for_trail(id) return by_trail[id] end

return M
