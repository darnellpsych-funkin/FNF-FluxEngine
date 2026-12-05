--!strict
-- Flux Engine: de luau-roblox (Scythe Technology, licencia MIT: ver LICENSE en esta carpeta).
-- Cambios: ValuesHash junta los valores en un texto sin pasarlo por md5 (Flux no trae el md5 de luau-roblox).

local helper = {};

function helper.DataTypeIsFn(meta: any): (value: any) -> boolean
    return function(value: any)
        return
            (type(value) == "table" or type(value) == "userdata") and
            getmetatable(value) == meta;
    end;
end;

function helper.ValuesHash(...): string
    local count = select("#", ...);
    local packed = table.create(count);
    for i = 1, count do
        packed[i] = tostring((select(i, ...)));
    end
    return table.concat(packed, ",");
end;

return helper;
