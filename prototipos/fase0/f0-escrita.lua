-- Fase 0: eventos que o mod pode disparar + persistência no save
local args = {...}
local w, p = df.global.world, df.global.plotinfo
if args[1] == 'tipos' then
    local t = {} for i, n in ipairs(df.timed_event_type) do table.insert(t, i .. ':' .. n) end
    print(table.concat(t, ' ')) return
end
local function civ_de(raca)
    for _, e in ipairs(w.entities.all) do
        if e.type == df.historical_entity_type.Civilization and df.creature_raw.find(e.race).creature_id == raca then return e end
    end
end
if args[1] == 'disparar' then
    local hum, gob = civ_de('HUMAN'), civ_de('GOBLIN')
    local function ev(tipo, ent)
        df.global.timed_events:insert('#', {new=true, type=df.timed_event_type[tipo], season=df.global.cur_season,
            season_ticks=df.global.cur_season_tick, entity=ent, feature_ind=-1})
        print('evento', tipo, ent and ent.id)
    end
    ev('Caravan', hum); ev('Migrants', df.historical_entity.find(p.civ_id)); ev('CivAttack', gob)
    return
end
if args[1] == 'persistir' then
    dfhack.persistent.saveSiteData('lotr/estado', {reino='Erebor', jogador='teste', marcador=os.time()})
    print('salvo', dfhack.persistent.getSiteData('lotr/estado').marcador)
    dfhack.persistent.saveWorldData('lotr/sala', {id_mundo='teste', versao_mod=1})
    print('world', dfhack.persistent.getWorldData('lotr/sala').id_mundo)
    return
end
if args[1] == 'ler' then
    print('site', dfhack.persistent.getSiteData('lotr/estado') and dfhack.persistent.getSiteData('lotr/estado').marcador)
    print('world', dfhack.persistent.getWorldData('lotr/sala') and dfhack.persistent.getWorldData('lotr/sala').id_mundo)
    return
end
if args[1] == 'visitantes' then
    local cont = {}
    for _, u in ipairs(w.units.active) do
        if dfhack.units.isActive(u) and not dfhack.units.isDead(u) and not dfhack.units.isCitizen(u) then
            local k = df.creature_raw.find(u.race).creature_id .. (dfhack.units.isInvader(u) and '(invasor)' or '') .. (dfhack.units.isMerchant(u) and '(mercador)' or '')
            cont[k] = (cont[k] or 0) + 1
        end
    end
    for k, v in pairs(cont) do print(k, v) end
    print('pausado', df.global.pause_state, 'tick', df.global.cur_year_tick, 'eventos pendentes', #df.global.timed_events)
end
