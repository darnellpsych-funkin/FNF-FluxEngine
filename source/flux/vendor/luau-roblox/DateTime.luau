--!strict
-- Flux Engine: basado en el DateTime de luau-roblox (src/polyfill/impl/luau/datetime.luau; Scythe Technology,
-- licencia MIT: ver LICENSE en esta carpeta).
-- Cambios: se completaron con os.date y os.time las partes que tiraban "Not implemented" (ToUniversalTime,
-- ToLocalTime, FormatUniversalTime, FormatLocalTime, ToIsoDate, fromUniversalTime, fromLocalTime y fromIsoDate)
-- y toUniversalTime pasó a llamarse ToUniversalTime, como en Roblox. Format* entiende los códigos más usados
-- de Roblox (YYYY, MM, DD, HH, mm, ss...) y los nombres de meses y días van en inglés.

type TimeDictionary = {
    Year: number,
    Month: number,
    Day: number,
    Hour: number,
    Minute: number,
    Second: number,
    Millisecond: number,
}

local start_time = os.time()
local start_clock = os.clock()

local DateTime = {
    UnixTimestamp = (nil :: any) :: number,
    UnixTimestampMillis = (nil :: any) :: number,
}

DateTime.__type = "DateTime"
DateTime.__index = function(self: RobloxDateTime, key: string): any
    if (key == "UnixTimestamp") then
        return self.UnixTimestampMillis // 1000;
    end
    return DateTime[key];
end
DateTime.__newindex = function(self: RobloxDateTime, key: string, value: any): ()
    error(`DateTime is read-only`);
end
DateTime.__tostring = function(self: RobloxDateTime): string
    return tostring(self.UnixTimestampMillis);
end

DateTime.__eq = function(left: RobloxDateTime, right: RobloxDateTime): boolean
    return left.UnixTimestampMillis == right.UnixTimestampMillis;
end

-- os.time con una tabla toma la fecha como hora universal (así lo hace Luau)
local function localOffset(seconds: number): number
    local here = os.date("*t", seconds) :: any;
    if (here == nil) then
        return 0;
    end
    here.isdst = false;
    return os.time(here) - seconds;
end

local function split(self: RobloxDateTime): (number, number)
    local millis = self.UnixTimestampMillis;
    local seconds = millis // 1000;
    return seconds, millis - seconds * 1000;
end

local function dictionary(t: any, millisecond: number): TimeDictionary
    return {
        Year = t.year,
        Month = t.month,
        Day = t.day,
        Hour = t.hour,
        Minute = t.min,
        Second = t.sec,
        Millisecond = millisecond,
    };
end

local function timeOf(self: RobloxDateTime, utc: boolean): TimeDictionary
    local seconds, millisecond = split(self);
    local t = os.date(if (utc) then "!*t" else "*t", seconds) :: any;
    if (t == nil) then
        -- antes de 1970 algunos sistemas no dan la hora local
        t = os.date("!*t", seconds) :: any;
    end
    return dictionary(t, millisecond);
end

function DateTime.ToUniversalTime(self: RobloxDateTime): TimeDictionary
    return timeOf(self, true);
end

function DateTime.ToLocalTime(self: RobloxDateTime): TimeDictionary
    return timeOf(self, false);
end

local MONTHS = {"January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"};
local DAYS = {"Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"};

local function pad(value: number, width: number): string
    return string.format(`%0{width}d`, value);
end

local function hour12(hour: number): number
    local h = hour % 12;
    return if (h == 0) then 12 else h;
end

-- de mayor a menor largo, así "MMMM" no se lee como "MM" dos veces
local TOKENS = {"YYYY", "MMMM", "dddd", "SSS", "MMM", "ddd", "YY", "MM", "DD", "HH", "hh", "mm", "ss", "M", "D", "H", "h", "m", "s", "A", "a"};

local function format(self: RobloxDateTime, utc: boolean, formatString: string?): string
    local t = timeOf(self, utc);
    local seconds = split(self);
    local weekday = (os.date(if (utc) then "!*t" else "*t", seconds) :: any or os.date("!*t", seconds) :: any).wday;
    local values = {
        YYYY = pad(t.Year, 4),
        YY = pad(t.Year % 100, 2),
        MMMM = MONTHS[t.Month],
        MMM = string.sub(MONTHS[t.Month], 1, 3),
        MM = pad(t.Month, 2),
        M = tostring(t.Month),
        DD = pad(t.Day, 2),
        D = tostring(t.Day),
        dddd = DAYS[weekday],
        ddd = string.sub(DAYS[weekday], 1, 3),
        HH = pad(t.Hour, 2),
        H = tostring(t.Hour),
        hh = pad(hour12(t.Hour), 2),
        h = tostring(hour12(t.Hour)),
        mm = pad(t.Minute, 2),
        m = tostring(t.Minute),
        ss = pad(t.Second, 2),
        s = tostring(t.Second),
        SSS = pad(t.Millisecond, 3),
        A = if (t.Hour < 12) then "AM" else "PM",
        a = if (t.Hour < 12) then "am" else "pm",
    };
    local text = formatString or "YYYY-MM-DD HH:mm:ss";
    local out = {};
    local i = 1;
    while (i <= #text) do
        if (string.sub(text, i, i) == "[") then
            -- lo que va entre [ ] sale tal cual
            local close = string.find(text, "]", i + 1, true);
            if (close) then
                table.insert(out, string.sub(text, i + 1, close - 1));
                i = close + 1;
                continue;
            end
        end
        local found = false;
        for _, token in TOKENS do
            if (string.sub(text, i, i + #token - 1) == token) then
                table.insert(out, values[token]);
                i += #token;
                found = true;
                break;
            end
        end
        if (not found) then
            table.insert(out, string.sub(text, i, i));
            i += 1;
        end
    end
    return table.concat(out);
end

function DateTime.FormatLocalTime(self: RobloxDateTime, formatString: string?, locale: string?): string
    return format(self, false, formatString);
end

function DateTime.FormatUniversalTime(self: RobloxDateTime, formatString: string?, locale: string?): string
    return format(self, true, formatString);
end

function DateTime.ToIsoDate(self: RobloxDateTime): string
    local seconds, millisecond = split(self);
    local date = os.date("!%Y-%m-%dT%H:%M:%S", seconds) :: string;
    if (millisecond ~= 0) then
        return `{date}.{pad(millisecond, 3)}Z`;
    end
    return `{date}Z`;
end

type RobloxDateTime = typeof(DateTime);

local function newDateTime(timestampMillis: number): RobloxDateTime
    return setmetatable({
        UnixTimestampMillis = timestampMillis,
    }, DateTime) :: any
end

local function fromUniversal(year: number?, month: number?, day: number?, hour: number?, minute: number?, second: number?, millisecond: number?): number
    local seconds = os.time({
        year = year or 1970,
        month = month or 1,
        day = day or 1,
        hour = hour or 0,
        min = minute or 0,
        sec = second or 0,
    }) or -1; -- os.time da nil justo en 1969-12-31 23:59:59
    return seconds * 1000 + ((millisecond or 0) // 1);
end

return {
    now = function(): RobloxDateTime
        return newDateTime(((start_time + (os.clock() - start_clock)) * 1000)// 1)
    end,
    fromUnixTimestamp = function(unixTimestamp: number): RobloxDateTime
        return newDateTime((unixTimestamp // 1) * 1000);
    end,
    fromUnixTimestampMillis = function(unixTimestampMillis: number): RobloxDateTime
        return newDateTime(unixTimestampMillis // 1);
    end,
    fromUniversalTime = function(
        year: number?,
        month: number?,
        day: number?,
        hour: number?,
        minute: number?,
        second: number?,
        millisecond: number?
    ): RobloxDateTime
        return newDateTime(fromUniversal(year, month, day, hour, minute, second, millisecond));
    end,
    fromLocalTime = function(
        year: number?,
        month: number?,
        day: number?,
        hour: number?,
        minute: number?,
        second: number?,
        millisecond: number?
    ): RobloxDateTime
        local millis = fromUniversal(year, month, day, hour, minute, second, millisecond);
        return newDateTime(millis - localOffset(millis // 1000) * 1000);
    end,
    fromIsoDate = function(isoDate: string): RobloxDateTime?
        local year, month, day, hour, minute, second, rest = string.match(isoDate, "^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)(.*)$");
        if (year == nil) then
            return nil;
        end
        local millis = fromUniversal(tonumber(year), tonumber(month), tonumber(day), tonumber(hour), tonumber(minute), tonumber(second), 0);
        local fraction = string.match(rest :: string, "^%.(%d+)");
        if (fraction) then
            millis += (tonumber(string.sub(fraction .. "00", 1, 3)) :: number);
            rest = string.sub(rest :: string, #fraction + 2);
        end
        -- Z o sin zona: hora universal; +hh:mm / -hh:mm: se resta la diferencia
        local sign, offsetHour, offsetMinute = string.match(rest :: string, "^([%+%-])(%d%d):?(%d%d)$");
        if (sign) then
            local offset = ((tonumber(offsetHour) :: number) * 60 + (tonumber(offsetMinute) :: number)) * 60000;
            millis -= if (sign == "+") then offset else -offset;
        end
        return newDateTime(millis);
    end,
};
