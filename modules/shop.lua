-- Purchases through Playgama Bridge: catalogue, purchase, restore.
-- Order matters: grant -> save. Permanent products are never consumed: the portal keeps
-- them, and restore() gives them back on a new device.
local platform = require("modules.platform")
local progress = require("modules.progress")
local shop_db = require("data.shop_db")

local M = {}

M.catalog = {}  -- [product id] = "79 YAN"
local busy = false

function M.supported() return platform.is("payments", "is_supported") end

--- Price text, or nil when the portal does not sell this product.
function M.price(id) return M.catalog[id] end
function M.is_busy() return busy end

function M.has_any() return next(M.catalog) ~= nil end

local function price_text(item)
    if type(item.price) == "string" and item.price:find("%d") then return item.price end
    if item.priceValue ~= nil then return tostring(item.priceValue) .. " " .. tostring(item.priceCurrencyCode or "") end
    return nil
end

function M.load(done)
    done = platform.once(done)
    if not M.supported() then done(false) return end
    local ok = platform.call("payments", "get_catalog", function(_, list)
        M.catalog = {}
        for _, item in ipairs(type(list) == "table" and list or {}) do
            local price = price_text(item)
            if item.id and price and shop_db.get(item.id) then M.catalog[item.id] = price end
        end
        done(true)
    end, function() done(false) end)
    if not ok then done(false) end
end

--- done("ok" | "cancel" | "unavailable")
function M.buy(id, done)
    if busy or not shop_db.get(id) or not M.price(id) or progress.owns_product(id) then done("unavailable") return end
    busy = true
    local finish = platform.once(function(status)
        busy = false
        done(status)
    end)
    local ok = platform.call("payments", "purchase", id, {}, function()
        progress.grant_product(id)
        finish("ok")
    end, function() finish("cancel") end)
    if not ok then finish("unavailable") end
end

--- Gives back everything bought earlier. done(number of products that were missing here)
function M.restore(done)
    done = platform.once(done)
    if not M.supported() then done(0) return end
    local ok = platform.call("payments", "get_purchases", function(_, list)
        local n = 0
        for _, item in ipairs(type(list) == "table" and list or {}) do
            local id = item.id or item.productId or item.productID
            if id and shop_db.get(id) and progress.grant_product(id) then n = n + 1 end
        end
        done(n)
    end, function() done(0) end)
    if not ok then done(0) end
end

return M
