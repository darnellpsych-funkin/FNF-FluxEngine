--!strict
-- Flux Engine: require("@roblox") devuelve todos los tipos de Roblox juntos (los mismos que hay como globales).
local NAMES = {
    "Color3", "BrickColor", "Vector2", "Vector3", "UDim", "UDim2", "CFrame", "Ray", "Rect",
    "NumberRange", "NumberSequence", "NumberSequenceKeypoint", "ColorSequence", "ColorSequenceKeypoint",
    "DateTime", "Enum",
};

local types = {};
for _, name in NAMES do
    types[name] = (_G :: any)[name];
end
return types;
