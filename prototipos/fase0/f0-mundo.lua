-- Fase 0: na tela "Criar novo mundo", ativa o mod terra_media e mostra parâmetros
local s = dfhack.gui.getViewscreenByType(df.viewscreen_new_regionst, 0) or qerror('abra a tela Criar novo mundo')
local campos = {'id','numeric_version','earliest_compat_numeric_version','src_dir','name','displayed_version','mod_header'}
local function ativar(mod_id)
    for i, v in ipairs(s.available_id) do
        if v.value == mod_id then
            for _, c in ipairs(campos) do
                local de, para = s['available_' .. c], s['object_load_order_' .. c]
                local x = de[i]
                para:insert('#', type(x) == 'userdata' and x:new() or x)
            end
            for _, c in ipairs(campos) do s['available_' .. c]:erase(i) end
            return true
        end
    end
    for _, v in ipairs(s.object_load_order_id) do if v.value == mod_id then return true end end
    return false
end
print('ativado', ativar('terra_media'))
local t = {} for _, m in ipairs(s.object_load_order_id) do table.insert(t, m.value) end
print('ordem', table.concat(t, ' '))
for k, v in pairs(s) do
    local tv = tostring(v)
    if not tv:find('vector') and not tv:find('^<') then io.write(k, '=', tv:sub(1, 30), '  ') end
end
print()
