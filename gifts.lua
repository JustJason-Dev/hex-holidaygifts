-- Default gift presets. Saved admin presets take precedence.
GiftCombinations = {}
for i = 1, 12 do
    GiftCombinations[i] = { name = ('%02d'):format(i), weight = 10, items = { {'water', 3}, {'ammo-9', 10}, {'weapon_machinepistol', 1} } }
end
