-- Armour bonuses (GDD 3.1, 7.3), for the server (CharacterService:GetStats) and the client (tooltips, stat sheet).
-- pieces = { { Def = Armor.Items[id], Quality = item.Quality, Enhance = item.Enhance } }. Each stat of each piece is
-- def.Stats[stat] x QualityMultiplier x (1 + EnhancePerLevel x Enhance), rounded, then summed. The result is the
-- `gear` table of Formulas.DerivedStats (Defense, Health, Stamina, Strength, Agility, Intelligence).
function Formulas.ArmorStats(pieces: { { Def: any, Quality: string?, Enhance: number? } }): { [string]: number }
	local total: { [string]: number } = {}
	for _, piece in pieces do
		local stats = if type(piece.Def) == "table" then piece.Def.Stats else nil
		if type(stats) == "table" then
			local quality = Balance.QualityMultiplier[piece.Quality or "Standard"] or 1
			local level = math.clamp(math.floor(tonumber(piece.Enhance) or 0), 0, Balance.Forge.EnhanceMax)
			local scale = quality * (1 + Balance.EnhancePerLevel * level)
			for stat, base in stats do
				if type(base) == "number" then
					total[stat] = (total[stat] or 0) + math.floor(base * scale + 0.5)
				end
			end
		end
	end
	return total
end
