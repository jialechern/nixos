--- multicursor.lua
--- 多光标相关映射 (键位与描述见 lua/keys/multicursor.lua)

local map = require('utils.map').map
local keys = require('keys.multicursor')

-- 原生键参考(:h multicursor): Q / v_Q / zq{motion} / q= / CTRL-L / gQ / ]C / [C / g<C-A>
-- clear 直接清空 nvim.multicursor namespace, 保留现有 <C-l>(窗口右移)
local mcursor_ns = vim.api.nvim_create_namespace('nvim.multicursor')

map(keys.toggle, 'Q')
map(keys.clear, function()
    vim.api.nvim_buf_clear_namespace(0, mcursor_ns, 0, -1)
end)
map(keys.visual_lines, 'Q')
map(keys.place_by_motion, 'zq')
map(keys.toggle_follow, 'q=')
map(keys.next_cursor, ']C')
map(keys.prev_cursor, '[C')
map(keys.number, 'g<C-A>')
map(keys.restore, 'gQ')
