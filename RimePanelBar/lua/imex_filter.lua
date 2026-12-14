--[[ imex_filter.lua — 相邻交换纠错

  原理：编辑距离里的 transposition —— 交换任意相邻两字符，
  得到变体去词表里查。

  ── 三个防误伤约束（都被实际误纠正逼出来的）──

  1. 最短长度 >= 4 个字母才纠。
     3 字母以内几乎任何交换都能撞到真实词。实测：zai（想打「在」）
     交换首两字符得 azi = 「阿紫」，权重 20350；而单字「在」不进索引，
     direct_w = 0，于是「阿紫」被无条件插到首位。用户选多少次都救不回来，
     因为用户词库权重是 1~10 量级，打不过 20350。

  2. 原串必须在索引里（有对照才纠）。没有对照等于盲猜。

  3. 变体权重必须超过原串 3 倍以上。
--]]

local M = {}

local dir = rime_api.get_user_data_dir()
local INDEX = {}
local TAB = string.char(9)

local function load_index()
    local f = io.open(dir .. "/lua/imex_data.txt", "r")
    if not f then return end
    local pat = "^([^" .. TAB .. "]+)" .. TAB .. "([^" .. TAB .. "]+)" .. TAB .. "(%d+)$"
    for line in f:lines() do
        local code, word, wt = line:match(pat)
        if code then INDEX[code] = { word = word, weight = tonumber(wt) } end
    end
    f:close()
end

function M.init(env)
    local config = env.engine.schema.config
    env.name_space = env.name_space:gsub("^*", "")
    M.enabled = config:get_bool(env.name_space .. "/enabled")
    if M.enabled == nil then M.enabled = true end
    M.min_length = config:get_int(env.name_space .. "/min_length") or 4
    M.min_ratio = config:get_double(env.name_space .. "/min_ratio") or 3.0
    M.min_abs_weight = config:get_int(env.name_space .. "/min_abs_weight") or 20000
    if next(INDEX) == nil then load_index() end
end

local function transpositions(s)
    local out = {}
    for i = 1, #s - 1 do
        local a, b = s:sub(i, i), s:sub(i + 1, i + 1)
        if a ~= b then
            out[#out + 1] = s:sub(1, i - 1) .. b .. a .. s:sub(i + 2)
        end
    end
    return out
end

function M.func(input, env)
    local yielded = {}

    if M.enabled and next(INDEX) then
        local code = env.engine.context.input:gsub("%s+", ""):gsub("'", "")
        if #code >= M.min_length and #code <= 24 and not code:find("[^a-z]") then
            local direct = INDEX[code]
            -- 分级门槛：
            --   原串在索引里（打对了一个词，只是顺序可能错）-> 用相对倍数，严格
            --   原串不在索引里（打的不是一个词）-> 用绝对阈值，防止擦边词上位
            local threshold
            if direct then
                yielded[direct.word] = true
                threshold = direct.weight * M.min_ratio
            else
                threshold = M.min_abs_weight
            end
            do
                local found = {}
                for _, v in ipairs(transpositions(code)) do
                    local hit = INDEX[v]
                    if hit and not yielded[hit.word] and hit.weight > threshold then
                        yielded[hit.word] = true
                        found[#found + 1] = hit
                    end
                end
                if #found > 0 then
                    table.sort(found, function(a, b) return a.weight > b.weight end)
                    local comp = env.engine.context.composition:back()
                    for _, hit in ipairs(found) do
                        local cand = Candidate("imex", comp.start, comp._end, hit.word, "纠错")
                        cand.quality = hit.weight
                        yield(cand)
                    end
                end
            end
        end
    end

    for cand in input:iter() do yield(cand) end
end

return M
