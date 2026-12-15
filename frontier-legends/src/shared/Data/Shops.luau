--!strict
-- NPC shops (GDD 11.1). A map part tagged Shop with attribute ShopId opens the shop of that id.
-- Stock: what the shop sells and for how much Gold. Every shop buys any sellable item at Value * Balance.Shop.SellRatio.

local Shops = {
	general = {
		Name = "General Store",
		Stock = {
			{ Id = "potion_health_small", Price = 25 },
		},
	},
}

return Shops
