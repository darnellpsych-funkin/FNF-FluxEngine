--!strict
-- Flux Engine: basado en Enums de luau-roblox (Scythe Technology, licencia MIT: ver LICENSE en esta carpeta).
-- Cambios: luau-roblox arma los Enum con la base de datos de Roblox, que es muy grande para meterla en el
-- juego; acá están solo los que sirven en Flux (EasingStyle y EasingDirection), con los mismos valores que en Roblox.
local Helper = require("@roblox/Helper");
local Enum = require("@roblox/Enum");
local EnumItem = require("@roblox/EnumItem");

local Enums = {};
Enums.__type = "Enums";

local isFn = Helper.DataTypeIsFn(Enums);

Enums.__newindex = function()
    error("Cannot change");
end

-- nombre del Enum -> sus valores, en el orden de Roblox (el primero vale 0)
local LIST: {[string]: {string}} = {
    EasingStyle = {"Linear", "Sine", "Back", "Quad", "Quart", "Quint", "Bounce", "Elastic", "Exponential", "Circular", "Cubic"},
    EasingDirection = {"In", "Out", "InOut"},
};

function Enums.new(): Enums
    local items = {};
    for name, values in LIST do
        local enum = Enum.DataType.new(name);
        for i, item in values do
            table.insert(enum["@items"], EnumItem.DataType.new(item, i - 1, enum));
        end
        items[name] = enum;
    end
    return setmetatable({
        ["@items"] = items,
    }, Enums);
end

local function GetEnums(self: Enums)
    local array = {};
    for _, enum in self["@items"]::any do
        table.insert(array, enum);
    end
    return array;
end

Enums.__index = function(self: Enums, index: any): any
    if (index == "GetEnums") then
        return GetEnums;
    end
    return self["@items"][index];
end

Enums.__tostring = function(): string
    return "Enums";
end

export type Enums = typeof(Enums.new()) & {
    [string]: any,
};

return {
    DataType = Enums.new(),
    Is = isFn,
};
