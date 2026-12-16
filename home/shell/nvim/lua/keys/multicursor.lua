--- multicursor.lua
--- 多光标相关按键 (multicursor_leader 命名空间)
--- 原生多光标快捷键会和现有键位冲突, 统一挂到 <C-]> 前缀下, 原生键保持不动。
--- <C-]> 内置含义: Normal/Visual 是 tag 跳转, Insert/Command 是 abbreviation 展开;
--- 本配置只在 Normal/Visual 注册前缀映射, 这两类模式下裸按 <C-]> 会等 timeoutlen 后回落。

local multicursor_leader = '<C-]>'

---@class Keys.Multicursor
---@field multicursor_leader string  -- 命名空间前缀
---@field toggle KeySpec             -- 切换当前位置多光标
---@field clear KeySpec              -- 清除当前缓冲区多光标
---@field visual_lines KeySpec       -- Visual 选中每行放置多光标
---@field place_by_motion KeySpec    -- 按 motion 放置多光标
---@field toggle_follow KeySpec      -- 开关 follow 模式
---@field next_cursor KeySpec        -- 下一个多光标
---@field prev_cursor KeySpec        -- 上一个多光标
---@field number KeySpec             -- 插入递增编号
---@field restore KeySpec            -- 恢复上一次多光标

---@type Keys.Multicursor
local module = {
    multicursor_leader = multicursor_leader,

    toggle = { lhs = multicursor_leader .. 'c', desc = '在当前位置切换多光标' },
    clear = { lhs = multicursor_leader .. 'C', desc = '清除当前缓冲区的所有多光标' },
    visual_lines = {
        lhs = multicursor_leader .. 'v',
        desc = '在选中区域的每一行放置多光标',
        modes = { 'x' },
    },
    place_by_motion = {
        lhs = multicursor_leader .. 'z',
        desc = '按 motion 放置多光标(zq{motion})',
        modes = { 'n', 'x' },
    },
    toggle_follow = { lhs = multicursor_leader .. 'f', desc = '开/关多光标跟随模式' },
    next_cursor = { lhs = multicursor_leader .. 'j', desc = '跳转到下一个多光标' },
    prev_cursor = { lhs = multicursor_leader .. 'k', desc = '跳转到上一个多光标' },
    number = { lhs = multicursor_leader .. 'a', desc = '在多光标处插入递增编号' },
    restore = { lhs = multicursor_leader .. 'r', desc = '恢复上一次多光标及主光标位置' },
}

return module
