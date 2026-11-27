-- Fase 0: o que conseguimos ler da fortaleza e do mundo
local w, p = df.global.world, df.global.plotinfo
local function nome(n) return dfhack.translation.translateName(n, true) end
print('== data ==', 'ano', df.global.cur_year, 'tick', df.global.cur_year_tick, 'pausado', df.global.pause_state)
local site = df.world_site.find(p.site_id)
local civ = df.historical_entity.find(p.civ_id)
local gov = df.historical_entity.find(p.group_id)
print('== fortaleza ==', 'site', p.site_id, site and nome(site.name), 'pos', site and (site.pos.x .. ',' .. site.pos.y))
print('civ', p.civ_id, civ and nome(civ.name), 'raça', civ and df.creature_raw.find(civ.race).creature_id, 'governo', gov and nome(gov.name))
-- população por função
local cid, total, mil, crianca = 0, 0, 0, 0
for _, u in ipairs(dfhack.units.getCitizens(true)) do
    total = total + 1
    if u.military.squad_id ~= -1 then mil = mil + 1 end
    if dfhack.units.isChild(u) or dfhack.units.isBaby(u) then crianca = crianca + 1 end
end
print('== população ==', 'cidadãos', total, 'militares', mil, 'crianças', crianca, 'esquadrões', #p.main.fortress_entity.squads)
-- estoques por tipo de item
local cont = {}
for _, it in ipairs(w.items.other.IN_PLAY) do
    local t = df.item_type[it:getType()]
    cont[t] = (cont[t] or 0) + it:getStackSize()
end
local linhas = {}
for _, t in ipairs({'FOOD','MEAT','FISH','PLANT','DRINK','WOOD','BOULDER','BAR','WEAPON','ARMOR','COIN','GEM','ROUGH','CLOTH'}) do
    table.insert(linhas, t .. '=' .. (cont[t] or 0))
end
print('== itens ==', table.concat(linhas, ' '))
print('riqueza criada', p.tasks.wealth.total, 'importada', p.tasks.wealth.imported, 'exportada', p.tasks.wealth.exported)
-- mundo
print('== mundo ==', nome(w.world_data.name), 'tamanho', w.world_data.world_width .. 'x' .. w.world_data.world_height, 'seed', w.worldgen.worldgen_parms.seed)
local civs = {}
for _, e in ipairs(w.entities.all) do
    if e.type == df.historical_entity_type.Civilization then
        local r = df.creature_raw.find(e.race)
        civs[r and r.creature_id or '?'] = (civs[r and r.creature_id or '?'] or 0) + 1
    end
end
local cl = {} for k, v in pairs(civs) do table.insert(cl, k .. '=' .. v) end
print('civilizações por raça', table.concat(cl, ' '))
print('sites', #w.world_data.sites, 'figuras históricas', #w.history.figures, 'exércitos', #w.armies.all)
-- relações diplomáticas da nossa civ
local rel = {}
for _, d in ipairs(civ.relations.diplomacy.state) do
    local o = df.historical_entity.find(d.group_id)
    if o and o.type == df.historical_entity_type.Civilization then
        table.insert(rel, df.creature_raw.find(o.race).creature_id .. ':' .. tostring(d.relation))
    end
end
print('diplomacia', #rel, table.concat(rel, ' ', 1, math.min(#rel, 12)))
