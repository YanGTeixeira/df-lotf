--@ module = true
-- Guerra I (v0.9): exércitos, marcha, eventos de jornada, batalha estratégica, conquista, saque e volta. PURO.
--
-- Um exército sai da capital do dono com soldados de verdade (humano: unidades do DF que saíram do mapa; IA:
-- soldados do modelo), suprimentos e ORDENS dadas antes de partir (GUE-05): objetivo, postura e condição de recuo.
-- A cada dia estratégico ele anda pela rota (tempo por terreno e estação, GUE-03), come os suprimentos (ECO-10)
-- e pode sofrer eventos (GUE-04). Ao chegar, a batalha é resolvida aqui (GUE-06, estratégica: D-19) contra a
-- guarnição do defensor. O resultado vira ACONTECIMENTOS que a partida aplica: baixas reais nos dois lados,
-- saque (ECO-09), conquista (GUE-09), eliminação de reino (GUE-13). Sobreviventes e saque voltam pela marcha de
-- volta e o dono recebe o relatório (GUE-11).
--
-- Aleatoriedade controlada: cada exército tem a própria semente (mesmo resultado no host depois de um save).

local mapa = reqscript('internal/terra-media/mapa')
local diplo = reqscript('internal/terra-media/diplomacia')
local reinos = reqscript('internal/terra-media/reinos')
local censo = reqscript('internal/terra-media/censo')
local racas = reqscript('internal/terra-media/racas')
local idioma = reqscript('internal/terra-media/idioma')
local itens = reqscript('internal/terra-media/itens')
local batalha_df = reqscript('internal/terra-media/batalha_df')

local M = idioma.M
local function R(id) return '@reino.' .. tostring(id) end
local function G(id) return '@regiao.' .. tostring(id) end

OBJETIVOS = {'saquear', 'sitiar', 'conquistar', 'destruir', 'defender', 'expedicao'}   -- defender: reforço (GUE-12,
-- v0.11); expedicao: explorar uma estrutura do mapa (MUN-08, v0.13)
DIAS_REFORCO = 56                -- dias que um reforço fica guarnecendo a região do aliado
POSTURAS = {
    cautelosa = {ataque = 0.85, defesa = 1.25},
    equilibrada = {ataque = 1.0, defesa = 1.0},
    agressiva = {ataque = 1.2, defesa = 0.85},
}
ORDEM_POSTURAS = {'cautelosa', 'equilibrada', 'agressiva'}
RECUOS = {0.25, 0.5, 0.75}       -- recua ao perder esta fração dos soldados que chegaram à batalha

FORCA_BASE = 10                  -- soldado sem treino e sem equipamento
FORCA_CIVIL = 2                  -- adulto que não é soldado, defendendo a própria casa
DEFESA_TERRENO = {montanha = 1.4, colinas = 1.2, floresta = 1.2, pantano = 1.1, cinzas = 1.1}
FORTIFICACAO_CAPITAL = 1.5       -- a capital É a fortaleza
FRACAO_GUARNICAO_REGIAO = 0.25   -- região que não é a capital: só parte da guarnição a defende
QUEBRA_DEFENSOR = 0.7            -- defensor foge ao perder esta fração
RODADAS = 6
PERDA_RODADA = 0.3               -- forças iguais: cada lado perde ~30% por rodada
MORAL_FOME = 0.7

CHANCE_EVENTO = 0.04             -- por dia de marcha
MULT_EVENTO_TERRENO = {floresta = 1.3, montanha = 1.3, pantano = 1.5, cinzas = 1.3}
MULT_EVENTO_INIMIGO = 1.5        -- em território de quem está em guerra com o exército
EVENTOS = {                      -- peso de cada evento de jornada
    {id = 'emboscada', peso = 3}, {id = 'criaturas', peso = 3}, {id = 'perda_suprimentos', peso = 3},
    {id = 'desercao', peso = 2}, {id = 'atraso', peso = 4},
}
FATOR_INVERNO = 1.3              -- marcha mais lenta no inverno
DIAS_POR_ESTACAO = 84
ESTACAO_INVERNO = 3              -- 0 primavera, 1 verão, 2 outono, 3 inverno
DESERCAO_FOME = 0.05             -- fração que abandona o exército por dia sem comida

CAPACIDADE_SAQUE = 300           -- valor que cada soldado vivo consegue carregar
DIAS_CERCO = 28
DIAS_DEVASTADA = 84
MAX_TROPAS = 200
MAX_RELATORIOS = 30
REP_DESTRUIR = -10
REP_CAPITAL = -5

-- revoltas (DIP-10): região conquistada há pouco pode se rebelar, mais fácil se o conquistador tem má fama
MESES_REVOLTA = 3
CHANCE_REVOLTA = 0.05
REPUTACAO_ABANDONO = 20          -- abaixo disso os aliados abandonam
REVOLTA_POR_EXCESSO = 0.04       -- v0.17 (D-53): cada região além do limite do conquistador soma isto à chance, e a
                                 -- região conquistada continua arriscada enquanto ele estiver sobre-estendido

local function copiar(t)
    local c = {}
    for k, v in pairs(t or {}) do c[k] = v end
    return c
end

local function contem(lista, v)
    for _, x in ipairs(lista) do if x == v then return true end end
    return false
end

-------------------------------------------------------------------------------
-- Estado
-------------------------------------------------------------------------------

function nova()
    return {exercitos = {}, proximo_id = 1, relatorios = {}, derrotados = {}, devastadas = {}, conquistas = {}}
end

function normalizar(Gu)
    Gu = type(Gu) == 'table' and Gu or nova()
    local ex = {}
    for _, e in pairs(Gu.exercitos or {}) do if type(e) == 'table' and e.id then ex[e.id] = e end end
    Gu.exercitos = ex
    Gu.proximo_id = tonumber(Gu.proximo_id) or 1
    for _, k in ipairs({'relatorios', 'derrotados', 'devastadas', 'conquistas'}) do
        Gu[k] = type(Gu[k]) == 'table' and Gu[k] or {}
    end
    return Gu
end

-- gerador da semente de cada exército (LCG; números de 31 bits funcionam no Lua 5.3)
local function rnd(ex)
    ex.rng = (ex.rng * 1103515245 + 12345) % 2147483648
    return ex.rng / 2147483648
end

local function arredondar_sorte(ex, x)
    local base = math.floor(x)
    if rnd(ex) < x - base then base = base + 1 end
    return base
end

-------------------------------------------------------------------------------
-- Força
-------------------------------------------------------------------------------

-- força de um soldado humano a partir do que o adaptador lê no DF:
-- {habilidade = melhor nível de combate (0..20), arma = true/false, armadura = peças vestidas, ferido = bool}
function forca_soldado(d)
    d = d or {}
    local f = FORCA_BASE * (1 + math.min(20, math.max(0, tonumber(d.habilidade) or 0)) / 10)
    if d.arma then f = f * 1.3 end
    f = f * (1 + 0.05 * math.min(6, math.max(0, tonumber(d.armadura) or 0)))
    if d.ferido then f = f * 0.5 end
    -- v0.13 (ITE-06): o material e o tipo do equipamento pesam (mithril, ferro negro, armas élficas...)
    if type(d.kit) == 'table' then f = f * itens.fator_kit(d.kit) end
    return math.floor(f * 10 + 0.5) / 10
end

-- força média de um soldado do reino a partir de população e recursos (IA, e defesa de qualquer reino):
-- treino médio (nível 3) e a fração de soldados com arma/armadura do estoque
function forca_media(reino, pop, rec)
    local s = math.max(1, (pop or {}).soldados or 0)
    local fa = math.min(1, ((rec or {}).armas or 0) / s)
    local fr = math.min(1, ((rec or {}).armaduras or 0) / s)
    local f = FORCA_BASE * 1.3 * (1 + 0.3 * fa) * (1 + 0.3 * fr)
    return f * reinos.modificador(reinos.obter(reino), 'militar')
end

-- guarnição de um reino (resumo no formato do censo): soldados e civis adultos que defendem
function guarnicao(reino, resumo)
    resumo = resumo or {}
    local pop = resumo.populacao or {}
    local soldados = math.max(0, math.floor(pop.soldados or 0))
    local civis = math.max(0, math.floor((pop.total or 0) - soldados - (pop.criancas or 0)))
    local fs = forca_media(reino, pop, resumo.recursos)
    return {soldados = soldados, civis = civis, forca_soldado = fs}
end

-- defesa de uma região: quem defende, com que força média e multiplicadores
-- moral (opcional, v0.10): bem-estar do defensor (racas.fator_moral)
-- bonus (opcional, v0.11): tecnologias.bonus do defensor (defesa e força)
function defesa_da_regiao(reino, resumo, regiao_id, moral, bonus)
    local gu = guarnicao(reino, resumo)
    local capital = regiao_id == mapa.capital(reino)
    local frac = capital and 1 or FRACAO_GUARNICAO_REGIAO
    local soldados = math.floor(gu.soldados * frac + 0.5)
    local civis = capital and gu.civis or 0
    local n = soldados + civis
    local total = soldados * gu.forca_soldado + civis * FORCA_CIVIL
    local reg = mapa.regiao(regiao_id)
    local mult = (DEFESA_TERRENO[reg and reg.terreno] or 1) * (capital and FORTIFICACAO_CAPITAL or 1)
                 * racas.fator_moral(moral)
                 * (1 + (tonumber((bonus or {}).defesa) or 0)) * (1 + (tonumber((bonus or {}).forca) or 0))
    return {n = n, soldados = soldados, civis = civis, forca_media = n > 0 and total / n or 0, mult = mult,
            capital = capital}
end

function forca_exercito(ex)
    local t = 0
    for _, s in ipairs(ex.tropas) do t = t + (tonumber(s.forca) or FORCA_BASE) end
    return t
end

-------------------------------------------------------------------------------
-- Rota e tempo de marcha
-------------------------------------------------------------------------------

-- regiões que o exército de `reino` NÃO pode atravessar: de terceiros sem passagem/aliança (GUE-14, DIP-08).
-- Território de quem está em guerra com ele é atravessável (é guerra).
function proibidas(D, territorios, reino)
    local p = {}
    for regiao, dono in pairs(territorios or {}) do
        if dono ~= reino and not diplo.em_guerra(D, reino, dono) and not diplo.tem_passagem(D, reino, dono) then
            p[regiao] = true
        end
    end
    return p
end

function estacao(dia)
    return (math.floor((dia or 0) / DIAS_POR_ESTACAO)) % 4
end

-- dias de marcha de um caminho (lista de regiões), com estação e tamanho do exército
function dias_caminho(caminho, dia, n)
    local d = 0
    for i = 2, #caminho do d = d + mapa.custo_aresta(caminho[i - 1], caminho[i]) end
    if estacao(dia) == ESTACAO_INVERNO then d = d * FATOR_INVERNO end
    if (n or 0) > 20 then d = d * 1.1 end
    return math.max(1, math.ceil(d))
end

-- região em que o exército está agora (para o mapa)
function posicao(ex)
    local caminho = ex.fase == 'volta' and ex.rota_volta or ex.rota
    if ex.fase == 'cerco' or ex.fase == 'batalha' or ex.fase == 'guarnicao' or ex.fase == 'batalha_df' then
        return ex.destino
    end
    if ex.inicio_volta and ex.fase == 'volta' and #(caminho or {}) == 0 then return ex.inicio_volta end
    if not caminho or #caminho == 0 then return ex.origem end
    local total = ex.fase == 'volta' and ex.dias_volta or ex.dias_ida
    local f = total > 0 and math.min(1, ex.andado / total) or 1
    return caminho[math.max(1, math.min(#caminho, math.floor(f * (#caminho - 1) + 0.5) + 1))]
end

-------------------------------------------------------------------------------
-- Formar exército (GUE-01, GUE-05)
-------------------------------------------------------------------------------

-- equipamento e habilidade de um soldado humano (v0.12: ele aparece assim no DF do defensor). Vem da rede.
local function texto_curto(v, n) return type(v) == 'string' and v:sub(1, n or 60) or nil end
MODOS_KIT = {arma = true, veste = true, municao = true}
function limpar_kit(kit)
    if type(kit) ~= 'table' then return nil end
    local l = {}
    for _, it in ipairs(kit) do
        if #l >= 10 then break end
        if type(it) == 'table' and texto_curto(it.tipo) and texto_curto(it.mat) and MODOS_KIT[it.modo] then
            l[#l + 1] = {tipo = texto_curto(it.tipo), sub = texto_curto(it.sub), mat = texto_curto(it.mat), modo = it.modo,
                         pilha = math.max(1, math.min(100, math.floor(tonumber(it.pilha) or 1))),
                         qualidade = math.max(0, math.min(5, math.floor(tonumber(it.qualidade) or 0)))}
        end
    end
    return #l > 0 and l or nil
end
function limpar_hab(h)
    if type(h) ~= 'table' or not texto_curto(h.token, 30) then return nil end
    return {token = texto_curto(h.token, 30), nivel = math.max(0, math.min(20, math.floor(tonumber(h.nivel) or 0)))}
end

-- ctx = {diplo, territorios, dia, tick}
-- dados = {alvo, destino, objetivo, postura, recuo, tropas = {{uid?, forca, nome?}}, suprimentos = {alimentos, bebida}}
-- retorna o exército (já guardado) ou nil, erro (mensagem)
function formar(Gu, ctx, reino, dados, humano)
    dados = type(dados) == 'table' and dados or {}
    if Gu.derrotados[reino] then return nil, M('erro.guerra.derrotado') end
    local alvo, destino = dados.alvo, dados.destino
    local est_id
    if dados.objetivo == 'expedicao' then
        -- v0.13: expedição a uma estrutura do mapa; quem valida é a partida (ctx.estrutura)
        est_id = type(dados.estrutura) == 'string' and dados.estrutura or nil
        local regiao, err = nil, M('estrutura.motivo.desconhecida')
        if est_id and ctx.estrutura then regiao, err = ctx.estrutura(est_id, reino) end
        if not regiao then return nil, err end
        alvo, destino = nil, regiao
    elseif dados.objetivo == 'defender' then
        -- reforço: região própria (que não seja a capital) ou de um aliado (GUE-12)
        if not alvo or (alvo ~= reino and not diplo.aliados(ctx.diplo, reino, alvo)) then
            return nil, M('erro.guerra.nao_aliado', {reino = R(alvo)})
        end
        if Gu.derrotados[alvo] then return nil, M('erro.guerra.alvo_derrotado') end
        if not mapa.regiao(destino) or (ctx.territorios or {})[destino] ~= alvo
                or (alvo == reino and destino == mapa.capital(reino)) then
            return nil, M('erro.guerra.destino_invalido')
        end
    else
        if not alvo or alvo == reino then return nil, M('erro.reino_invalido') end
        if Gu.derrotados[alvo] then return nil, M('erro.guerra.alvo_derrotado') end
        if not diplo.em_guerra(ctx.diplo, reino, alvo) then return nil, M('erro.guerra.sem_guerra', {reino = R(alvo)}) end
        if not mapa.regiao(destino) or (ctx.territorios or {})[destino] ~= alvo then
            return nil, M('erro.guerra.destino_invalido')
        end
    end
    local objetivo = contem(OBJETIVOS, dados.objetivo) and dados.objetivo or nil
    if not objetivo then return nil, M('erro.guerra.objetivo_invalido') end
    local postura = POSTURAS[dados.postura] and dados.postura or 'equilibrada'
    local recuo = tonumber(dados.recuo)
    if not contem(RECUOS, recuo) then recuo = 0.5 end
    local tropas = {}
    for _, s in ipairs(type(dados.tropas) == 'table' and dados.tropas or {}) do
        if #tropas >= MAX_TROPAS then break end
        local f = tonumber(s.forca)
        if f and f > 0 then
            tropas[#tropas + 1] = {uid = tonumber(s.uid), forca = math.min(200, f),
                                   nome = type(s.nome) == 'string' and s.nome:sub(1, 60) or nil,
                                   tipo = type(s.tipo) == 'string' and s.tipo:sub(1, 40) or nil,
                                   kit = limpar_kit(s.kit), hab = limpar_hab(s.hab)}
        end
    end
    if #tropas == 0 then return nil, M('erro.guerra.sem_tropas') end
    batalha_df.numerar(tropas)
    local origem = mapa.capital(reino)
    local _, caminho = mapa.rota(origem, destino, proibidas(ctx.diplo, ctx.territorios, reino))
    if not caminho then return nil, M('erro.guerra.sem_rota') end
    local sup = type(dados.suprimentos) == 'table' and dados.suprimentos or {}
    local id = Gu.proximo_id
    Gu.proximo_id = id + 1
    local ex = {
        id = id, reino = reino, alvo = alvo, destino = destino, origem = origem, objetivo = objetivo, estrutura = est_id,
        postura = postura, recuo = recuo, tropas = tropas, n0 = #tropas, humano = humano and true or nil,
        suprimentos = {alimentos = math.max(0, tonumber(sup.alimentos) or 0), bebida = math.max(0, tonumber(sup.bebida) or 0)},
        rota = caminho, andado = 0, fase = 'marcha',
        dias_ida = math.max(1, math.ceil(dias_caminho(caminho, ctx.dia, #tropas) * (1 - math.min(0.5, tonumber(ctx.marcha) or 0)))),
        dia_partida = ctx.dia or 0, tick_partida = ctx.tick, fome = 0, dias_cerco = 0,
        eventos = {}, mortos = {}, saque = {}, saque_valor = 0, rng = (id * 7919 + (ctx.dia or 0) * 104729) % 2147483648,
    }
    Gu.exercitos[id] = ex
    return ex
end

-- dias de comida/bebida que um exército de n soldados precisa para ir e voltar até `destino`
function suprimentos_necessarios(reino, n, destino, D, territorios, dia)
    local _, caminho = mapa.rota(mapa.capital(reino), destino, proibidas(D, territorios, reino))
    if not caminho then return nil end
    local dias = dias_caminho(caminho, dia, n) * 2 + 4
    local c = consumo_diario(reino, n)
    return {alimentos = math.ceil(c.alimentos * dias), bebida = math.ceil(c.bebida * dias), dias = dias,
            ida = dias_caminho(caminho, dia, n), rota = caminho}
end

function consumo_diario(reino, n)
    local def = reinos.obter(reino) or {}
    if def.nao_come then return {alimentos = 0, bebida = 0} end
    return {alimentos = n * censo.CONSUMO_DIARIO.alimentos, bebida = n * censo.CONSUMO_DIARIO.bebida}
end

-------------------------------------------------------------------------------
-- Baixas
-------------------------------------------------------------------------------

-- tira `n` soldados (sorteados) do exército; guarda quem e por quê
local function perder(ex, n, motivo)
    n = math.min(n, #ex.tropas)
    for _ = 1, n do
        local i = math.floor(rnd(ex) * #ex.tropas) + 1
        local s = table.remove(ex.tropas, i)
        s.motivo = motivo
        ex.mortos[#ex.mortos + 1] = s
    end
    return n
end

local function registrar(ex, dia, msg)
    ex.eventos[#ex.eventos + 1] = {dia = dia, msg = msg}
end

-------------------------------------------------------------------------------
-- Batalha estratégica (GUE-06)
-------------------------------------------------------------------------------

-- defesa = defesa_da_regiao(...). Retorna {vitoria, perdas_a, perdas_d, rodadas, sem_defesa}
function batalha(ex, defesa)
    local pos = POSTURAS[ex.postura] or POSTURAS.equilibrada
    local na0, nd0 = #ex.tropas, defesa.n or 0
    if nd0 <= 0 or (defesa.forca_media or 0) <= 0 then
        return {vitoria = true, perdas_a = 0, perdas_d = 0, rodadas = 0, sem_defesa = true}
    end
    local fa = (na0 > 0 and forca_exercito(ex) / na0 or 0) * pos.ataque * (ex.fome > 0 and MORAL_FOME or 1)
               * racas.fator_moral(ex.moral) * (tonumber(ex.tec) or 1)
    local fd = defesa.forca_media * (defesa.mult or 1)
    local na, nd, pa, pd, rodadas = na0, nd0, 0, 0, 0
    local recuou, quebrou = false, false
    while rodadas < RODADAS and na > 0 and nd > 0 do
        rodadas = rodadas + 1
        local Fa, Fd = na * fa, nd * fd
        local frac_d = PERDA_RODADA * 2 * Fa / (Fa + Fd) * (0.8 + 0.4 * rnd(ex))
        local frac_a = PERDA_RODADA * 2 * Fd / (Fa + Fd) * (0.8 + 0.4 * rnd(ex)) / pos.defesa
        local kd = math.min(nd, arredondar_sorte(ex, nd * math.min(1, frac_d)))
        local ka = math.min(na, arredondar_sorte(ex, na * math.min(1, frac_a)))
        nd, na, pd, pa = nd - kd, na - ka, pd + kd, pa + ka
        if na0 > 0 and pa / na0 >= ex.recuo then recuou = true break end
        if pd / nd0 >= QUEBRA_DEFENSOR then quebrou = true break end
    end
    local vitoria
    if recuou or na <= 0 then vitoria = false
    elseif quebrou or nd <= 0 then vitoria = true
    else vitoria = na * fa > nd * fd end
    return {vitoria = vitoria, perdas_a = pa, perdas_d = pd, rodadas = rodadas}
end

-------------------------------------------------------------------------------
-- Saque (ECO-09)
-------------------------------------------------------------------------------

function capacidade_saque(ex)
    return #ex.tropas * CAPACIDADE_SAQUE * (ex.objetivo == 'destruir' and 0.25 or 1)
end

-- escolhe linhas de mercadoria do defensor ({chave, quantidade, valor (total ou unitário)}) até a capacidade,
-- as mais valiosas por unidade primeiro. Retorna {{chave, quantidade}}
function escolher_saque(grupos, capacidade)
    local lista = {}
    for _, g in ipairs(grupos or {}) do
        local q = tonumber(g.quantidade) or 0
        local vu = tonumber(g.valor_unit) or ((tonumber(g.valor) or 0) / math.max(1, q))
        if q > 0 and vu > 0 and g.chave then lista[#lista + 1] = {chave = g.chave, q = q, vu = vu} end
    end
    table.sort(lista, function(a, b) if a.vu ~= b.vu then return a.vu > b.vu end return a.chave < b.chave end)
    local res, resta = {}, capacidade
    for _, l in ipairs(lista) do
        if resta < l.vu then goto continue end
        local q = math.min(l.q, math.floor(resta / l.vu))
        if q > 0 then
            res[#res + 1] = {chave = l.chave, quantidade = q}
            resta = resta - q * l.vu
        end
        ::continue::
    end
    return res
end

function adicionar_saque(ex, itens)
    for _, it in ipairs(itens or {}) do
        ex.saque[#ex.saque + 1] = it
        ex.saque_valor = ex.saque_valor + (tonumber(it.valor) or 0)
    end
end

-------------------------------------------------------------------------------
-- Território: conquista, devastação, eliminação (GUE-09, GUE-13)
-------------------------------------------------------------------------------

function devastada(Gu, regiao, dia)
    local fim = Gu.devastadas[regiao]
    return fim ~= nil and (dia or 0) < fim
end

-- reino perde a capital: está derrotado e o conquistador fica com todas as regiões dele
local function eliminar(Gu, territorios, derrotado, por, dia)
    Gu.derrotados[derrotado] = {por = por, dia = dia}
    for regiao, dono in pairs(territorios) do
        if dono == derrotado then territorios[regiao] = por end
    end
end

-- reinos que ainda estão na partida
function vivos(Gu, participantes)
    local l = {}
    for _, r in ipairs(participantes or {}) do if not Gu.derrotados[r] then l[#l + 1] = r end end
    return l
end

-- conquista total (VIT-02): sobrou um só — vassalos de um reino vivo contam como submetidos (DIP-06).
-- suserano_de(reino) -> suserano ou nil (opcional)
function vencedor_por_conquista(Gu, participantes, suserano_de)
    local livres = {}
    for _, r in ipairs(vivos(Gu, participantes)) do
        local s = suserano_de and suserano_de(r)
        if not (s and not Gu.derrotados[s]) then livres[#livres + 1] = r end
    end
    if #livres == 1 and #participantes > 1 then return livres[1] end
end

-- poder militar de um reino (para a IA comparar forças em ultimatos, tratados e chamados)
function poder(reino, resumo, bonus)
    local gu = guarnicao(reino, resumo)
    return (gu.soldados * gu.forca_soldado + gu.civis * FORCA_CIVIL) * (1 + (tonumber((bonus or {}).forca) or 0))
end

-------------------------------------------------------------------------------
-- Dia de um exército
-------------------------------------------------------------------------------

-- ctx = {diplo, territorios, dia, defesa = function(reino, regiao) -> defesa_da_regiao(...)}
-- Retorna lista de acontecimentos para a partida aplicar:
--   {tipo = 'evento', ex, msg}                      (só aviso)
--   {tipo = 'batalha', ex, res, defensor, regiao}   (baixas_defensor = res.perdas_d)
--   {tipo = 'saquear', ex, defensor, capacidade}    (partida busca os itens do defensor)
--   {tipo = 'conquista', ex, regiao, de, capital}
--   {tipo = 'eliminado', reino, por}
--   {tipo = 'devastada', ex, regiao}
--   {tipo = 'voltou', ex}                           (fim: devolver vivos, mortos, saque e sobras)
local function evento_jornada(ex, dia, territorios, D)
    local regiao = posicao(ex)
    local reg = mapa.regiao(regiao)
    local chance = CHANCE_EVENTO * (MULT_EVENTO_TERRENO[reg and reg.terreno] or 1)
    local dono = (territorios or {})[regiao]
    if dono and dono ~= ex.reino and diplo.em_guerra(D, ex.reino, dono) then chance = chance * MULT_EVENTO_INIMIGO end
    if rnd(ex) >= chance then return nil end
    local total = 0
    for _, e in ipairs(EVENTOS) do total = total + e.peso end
    local x, tipo = rnd(ex) * total, EVENTOS[#EVENTOS].id
    for _, e in ipairs(EVENTOS) do
        if x < e.peso then tipo = e.id break end
        x = x - e.peso
    end
    local n = #ex.tropas
    local p = {regiao = G(regiao)}
    if tipo == 'emboscada' then
        p.n = perder(ex, math.max(1, arredondar_sorte(ex, n * (0.05 + 0.1 * rnd(ex)))), 'emboscada')
    elseif tipo == 'criaturas' then
        p.n = perder(ex, 1 + math.floor(rnd(ex) * 2), 'criaturas')
    elseif tipo == 'perda_suprimentos' then
        local f = 0.2 + 0.2 * rnd(ex)
        ex.suprimentos.alimentos = ex.suprimentos.alimentos * (1 - f)
        ex.suprimentos.bebida = ex.suprimentos.bebida * (1 - f)
        p.n = math.floor(f * 100)
    elseif tipo == 'desercao' then
        p.n = perder(ex, math.max(1, arredondar_sorte(ex, n * 0.05)), 'desercao')
    else
        local d = 1 + math.floor(rnd(ex) * 2)
        if ex.fase == 'volta' then ex.dias_volta = ex.dias_volta + d else ex.dias_ida = ex.dias_ida + d end
        p.n = d
    end
    local msg = M('guerra.evento.' .. tipo, p)
    registrar(ex, dia, msg)
    return msg
end

local function comer(ex, dia)
    local c = consumo_diario(ex.reino, #ex.tropas)
    local s = ex.suprimentos
    if s.alimentos >= c.alimentos and s.bebida >= c.bebida then
        s.alimentos, s.bebida = s.alimentos - c.alimentos, s.bebida - c.bebida
        ex.fome = 0
        return nil
    end
    s.alimentos, s.bebida = math.max(0, s.alimentos - c.alimentos), math.max(0, s.bebida - c.bebida)
    ex.fome = ex.fome + 1
    local n = perder(ex, arredondar_sorte(ex, #ex.tropas * DESERCAO_FOME), 'fome')
    if ex.fome == 1 or n > 0 then
        local msg = M('guerra.evento.fome', {n = n})
        registrar(ex, dia, msg)
        return msg
    end
end

local function iniciar_volta(ex, ctx, inicio)
    inicio = inicio or ex.destino
    ex.fase = 'volta'
    ex.andado = 0
    ex.inicio_volta = inicio
    local _, caminho = mapa.rota(inicio, ex.origem, proibidas(ctx.diplo, ctx.territorios, ex.reino))
    if not caminho then _, caminho = mapa.rota(inicio, ex.origem) end   -- sem saída "legal": volta como der
    ex.rota_volta = caminho or {inicio, ex.origem}
    ex.dias_volta = inicio == ex.origem and 1 or dias_caminho(ex.rota_volta, ctx.dia, #ex.tropas)
end

-- ordem de recuo (IA-05; também para humanos): o exército volta de onde está. Retorna true se mudou algo
function recuar(Gu, ex, ctx)
    if not ex or not (ex.fase == 'marcha' or ex.fase == 'cerco' or ex.fase == 'guarnicao') then return false end
    local onde = posicao(ex)
    registrar(ex, ctx.dia, M('guerra.evento.recuou', {regiao = G(onde)}))
    iniciar_volta(ex, ctx, onde)
    return true
end

-- exércitos que guarnecem a região como reforço (GUE-12)
function reforcos(Gu, regiao)
    local l = {}
    for _, ex in pairs(Gu.exercitos) do
        if ex.fase == 'guarnicao' and ex.destino == regiao and #ex.tropas > 0 then l[#l + 1] = ex end
    end
    table.sort(l, function(a, b) return a.id < b.id end)
    return l
end

-- baixas num exército de reforço (a defesa perdeu gente)
function baixas_exercito(ex, n, motivo)
    return perder(ex, math.max(0, math.floor(n or 0)), motivo or 'batalha')
end

-- conquista da região de destino (e eliminação, se for a capital)
local function conquistar(Gu, ex, ctx, saida)
    local T = ctx.territorios
    local de = T[ex.destino]
    if de ~= ex.alvo then return end           -- já mudou de dono (outro exército chegou antes)
    local capital = ex.destino == mapa.capital(ex.alvo)
    T[ex.destino] = ex.reino
    Gu.conquistas[ex.destino] = {de = de, por = ex.reino, dia = ctx.dia}
    local msg = M('guerra.noticia.conquista', {a = R(ex.reino), regiao = G(ex.destino), b = R(de)})
    registrar(ex, ctx.dia, msg)
    saida[#saida + 1] = {tipo = 'conquista', ex = ex, regiao = ex.destino, de = de, capital = capital, msg = msg}
    if capital then
        eliminar(Gu, T, de, ex.reino, ctx.dia)
        diplo.ajustar_reputacao(ctx.diplo, ex.reino, REP_CAPITAL)
        saida[#saida + 1] = {tipo = 'eliminado', reino = de, por = ex.reino,
                             msg = M('guerra.noticia.eliminado', {a = R(de), b = R(ex.reino)})}
    end
end

-- v0.13: a expedição chegou à estrutura: luta com os guardiões (se houver) e volta com o que achou
local function chegar_expedicao(Gu, ex, ctx, saida)
    local d = ctx.expedicao and ctx.expedicao(ex)
    if not d then
        registrar(ex, ctx.dia, M('guerra.evento.estrutura_perdida', {regiao = G(ex.destino)}))
        iniciar_volta(ex, ctx)
        return
    end
    local res = batalha(ex, d)
    perder(ex, res.perdas_a, 'guardioes')
    if #ex.tropas == 0 then res.vitoria = false end
    ex.batalha = {vitoria = res.vitoria, perdas_a = res.perdas_a, perdas_d = res.perdas_d, rodadas = res.rodadas,
                  defensores = d.n, regiao = ex.destino, dia = ctx.dia, guardioes = true}
    local msg = M(res.vitoria and 'guerra.noticia.expedicao_venceu' or 'guerra.noticia.expedicao_perdeu',
                  {a = R(ex.reino), regiao = G(ex.destino), pa = res.perdas_a, pd = res.perdas_d})
    registrar(ex, ctx.dia, msg)
    saida[#saida + 1] = {tipo = 'expedicao', ex = ex, res = res, defesa = d, msg = msg}
    iniciar_volta(ex, ctx)
end

local function chegar(Gu, ex, ctx, saida)
    if ex.objetivo == 'expedicao' then return chegar_expedicao(Gu, ex, ctx, saida) end
    local dono = ctx.territorios[ex.destino]
    if ex.objetivo == 'defender' then
        if dono == ex.alvo and (ex.alvo == ex.reino or diplo.aliados(ctx.diplo, ex.reino, ex.alvo)) then
            ex.fase, ex.dias_guarnicao = 'guarnicao', 0
            registrar(ex, ctx.dia, M('guerra.evento.guarnicao', {regiao = G(ex.destino), n = DIAS_REFORCO}))
        else
            registrar(ex, ctx.dia, M('guerra.evento.alvo_perdido', {regiao = G(ex.destino)}))
            iniciar_volta(ex, ctx)
        end
        return
    end
    if dono ~= ex.alvo or Gu.derrotados[ex.alvo] then
        -- o alvo mudou (região já tomada, reino derrotado ou paz feita): volta sem lutar
        registrar(ex, ctx.dia, M('guerra.evento.alvo_perdido', {regiao = G(ex.destino)}))
        iniciar_volta(ex, ctx)
        return
    end
    if not diplo.em_guerra(ctx.diplo, ex.reino, ex.alvo) then
        registrar(ex, ctx.dia, M('guerra.evento.paz_feita', {reino = R(ex.alvo)}))
        iniciar_volta(ex, ctx)
        return
    end
    if ctx.batalha_df and ctx.batalha_df(ex) then
        -- v0.12: a capital de um humano conectado — a batalha acontece dentro do DF dele (GUE-07)
        local rf = ctx.reforcos_df and ctx.reforcos_df(ex)
        if rf and (rf.n or 0) > 0 then
            -- aliados que guarnecem a capital enfrentam o inimigo diante dos muros (estratégico)
            local res = batalha(ex, rf)
            perder(ex, res.perdas_a, 'batalha')
            local msg = M(res.vitoria and 'guerra.noticia.reforcos_vencidos' or 'guerra.noticia.reforcos_venceram',
                          {a = R(ex.reino), b = R(ex.alvo), regiao = G(ex.destino), pa = res.perdas_a, pd = res.perdas_d})
            registrar(ex, ctx.dia, msg)
            saida[#saida + 1] = {tipo = 'batalha', ex = ex, res = res, defensor = ex.alvo, regiao = ex.destino,
                                 defesa = rf, msg = msg, previa = true}
            if not res.vitoria or #ex.tropas == 0 then
                iniciar_volta(ex, ctx)
                return
            end
        end
        ex.fase, ex.espera = 'batalha_df', 0
        registrar(ex, ctx.dia, M('guerra.evento.invasao_df', {regiao = G(ex.destino), reino = R(ex.alvo)}))
        saida[#saida + 1] = {tipo = 'invasao', ex = ex, defensor = ex.alvo, regiao = ex.destino}
        return
    end
    local defesa = ctx.defesa(ex.alvo, ex.destino, ex.reino)
    local res = batalha(ex, defesa)
    perder(ex, res.perdas_a, 'batalha')
    depois_da_batalha(Gu, ex, ctx, saida, res, defesa)
end

-- registra a batalha (estratégica ou no DF) e segue com o objetivo. no_df: o cerco já aconteceu no DF
function depois_da_batalha(Gu, ex, ctx, saida, res, defesa, no_df)
    ex.batalha = {vitoria = res.vitoria, perdas_a = res.perdas_a, perdas_d = res.perdas_d, rodadas = res.rodadas,
                  defensores = defesa.n, regiao = ex.destino, dia = ctx.dia, no_df = no_df or nil,
                  motivo = res.motivo}
    local msg = M(res.vitoria and (no_df and 'guerra.noticia.vitoria_df' or 'guerra.noticia.vitoria')
                              or (no_df and 'guerra.noticia.derrota_df' or 'guerra.noticia.derrota'),
                  {a = R(ex.reino), b = R(ex.alvo), regiao = G(ex.destino), pa = res.perdas_a, pd = res.perdas_d})
    registrar(ex, ctx.dia, msg)
    saida[#saida + 1] = {tipo = 'batalha', ex = ex, res = res, defensor = ex.alvo, regiao = ex.destino,
                         defesa = defesa, msg = msg, no_df = no_df}
    if not res.vitoria or #ex.tropas == 0 then
        iniciar_volta(ex, ctx)
        return
    end
    if ex.objetivo == 'sitiar' and not no_df then
        ex.fase = 'cerco'
        ex.dias_cerco = 0
        return
    end
    if ex.objetivo == 'sitiar' then
        -- o cerco resistiu até o fim dentro do DF: a capital cai
        saida[#saida + 1] = {tipo = 'saquear', ex = ex, defensor = ex.alvo, capacidade = capacidade_saque(ex)}
        conquistar(Gu, ex, ctx, saida)
        iniciar_volta(ex, ctx)
        return
    end
    if ex.objetivo == 'saquear' or ex.objetivo == 'destruir' or ex.objetivo == 'conquistar' then
        saida[#saida + 1] = {tipo = 'saquear', ex = ex, defensor = ex.alvo, capacidade = capacidade_saque(ex)}
    end
    if ex.objetivo == 'destruir' then
        Gu.devastadas[ex.destino] = ctx.dia + DIAS_DEVASTADA
        diplo.ajustar_reputacao(ctx.diplo, ex.reino, REP_DESTRUIR)
        local m = M('guerra.noticia.devastada', {a = R(ex.reino), regiao = G(ex.destino)})
        registrar(ex, ctx.dia, m)
        saida[#saida + 1] = {tipo = 'devastada', ex = ex, regiao = ex.destino, msg = m}
    elseif ex.objetivo == 'conquistar' then
        conquistar(Gu, ex, ctx, saida)
    end
    iniciar_volta(ex, ctx)
end

-- a batalha no DF não aconteceu (sem resultado no prazo, ou o DF do defensor não conseguiu criar os invasores):
-- resolve como batalha estratégica. Retorna a saída (acontecimentos)
function plano_b(Gu, ex, ctx, saida)
    saida = saida or {}
    if not (ex and ex.fase == 'batalha_df') then return saida end
    saida[#saida + 1] = {tipo = 'fim_invasao', ex = ex, defensor = ex.alvo}
    registrar(ex, ctx.dia, M('guerra.evento.sem_resultado_df', {regiao = G(ex.destino)}))
    local defesa = ctx.defesa(ex.alvo, ex.destino, ex.reino)
    local res = batalha(ex, defesa)
    perder(ex, res.perdas_a, 'batalha')
    depois_da_batalha(Gu, ex, ctx, saida, res, defesa)
    return saida
end

-- resultado da batalha dentro do DF (v0.12). r = batalha_df.validar_resultado(...).
-- Os soldados mortos (pela chave k) morrem de verdade; as baixas do defensor já aconteceram no DF.
-- Retorna a lista de acontecimentos (como passo_dia) ou nil se o exército não esperava resultado
function resultado_df(Gu, ex, ctx, r)
    if not (ex and ex.fase == 'batalha_df' and r) then return nil end
    local saida = {}
    local mortos = {}
    for _, k in ipairs(r.mortos or {}) do mortos[k] = true end
    local pa = 0
    for i = #ex.tropas, 1, -1 do
        if mortos[ex.tropas[i].k] then
            local s = table.remove(ex.tropas, i)
            s.motivo = 'batalha_df'
            ex.mortos[#ex.mortos + 1] = s
            pa = pa + 1
        end
    end
    local res = {vitoria = r.vitoria and #ex.tropas > 0, perdas_a = pa, perdas_d = r.perdas_d or 0,
                 rodadas = r.dias or 0, motivo = r.motivo}
    local defesa = {n = r.defensores or 0}
    depois_da_batalha(Gu, ex, ctx, saida, res, defesa, true)
    return saida
end

function passo_dia(Gu, ex, ctx)
    local saida = {}
    if ex.fase == 'fim' then return saida end
    if ex.fase == 'guarnicao' then
        -- reforço: o aliado alimenta a tropa; fica até o prazo, ou até a região mudar de dono / a aliança acabar
        ex.dias_guarnicao = (ex.dias_guarnicao or 0) + 1
        local dono = ctx.territorios[ex.destino]
        if #ex.tropas == 0 then
            ex.fase = 'fim'
            saida[#saida + 1] = {tipo = 'voltou', ex = ex}
        elseif ex.dias_guarnicao >= DIAS_REFORCO or dono ~= ex.alvo
                or (ex.alvo ~= ex.reino and not diplo.aliados(ctx.diplo, ex.reino, ex.alvo)) then
            iniciar_volta(ex, ctx)
        end
        return saida
    end
    local m = comer(ex, ctx.dia)
    if m then saida[#saida + 1] = {tipo = 'evento', ex = ex, msg = m} end
    if #ex.tropas == 0 then
        -- ninguém sobrou: o exército acabou
        ex.fase = 'fim'
        saida[#saida + 1] = {tipo = 'voltou', ex = ex}
        return saida
    end
    if ex.fase == 'batalha_df' then
        ex.espera = (ex.espera or 0) + 1
        if ctx.territorios[ex.destino] ~= ex.alvo or Gu.derrotados[ex.alvo] then
            saida[#saida + 1] = {tipo = 'fim_invasao', ex = ex, defensor = ex.alvo}
            registrar(ex, ctx.dia, M('guerra.evento.alvo_perdido', {regiao = G(ex.destino)}))
            iniciar_volta(ex, ctx)
        elseif not diplo.em_guerra(ctx.diplo, ex.reino, ex.alvo) then
            saida[#saida + 1] = {tipo = 'fim_invasao', ex = ex, defensor = ex.alvo}
            registrar(ex, ctx.dia, M('guerra.evento.paz_feita', {reino = R(ex.alvo)}))
            iniciar_volta(ex, ctx)
        elseif ex.espera >= batalha_df.espera_max(ex.objetivo) then
            -- o resultado não veio (defensor fora, DF fechado): plano B, batalha estratégica
            plano_b(Gu, ex, ctx, saida)
        end
        return saida
    end
    if ex.fase == 'cerco' then
        ex.dias_cerco = ex.dias_cerco + 1
        if ctx.territorios[ex.destino] ~= ex.alvo or not diplo.em_guerra(ctx.diplo, ex.reino, ex.alvo) then
            iniciar_volta(ex, ctx)
        elseif ex.dias_cerco >= DIAS_CERCO then
            saida[#saida + 1] = {tipo = 'saquear', ex = ex, defensor = ex.alvo, capacidade = capacidade_saque(ex)}
            conquistar(Gu, ex, ctx, saida)
            iniciar_volta(ex, ctx)
        end
        return saida
    end
    local ev = evento_jornada(ex, ctx.dia, ctx.territorios, ctx.diplo)
    if ev then saida[#saida + 1] = {tipo = 'evento', ex = ex, msg = ev} end
    ex.andado = ex.andado + 1
    if ex.fase == 'marcha' and ex.andado >= ex.dias_ida then
        chegar(Gu, ex, ctx, saida)
    elseif ex.fase == 'volta' and ex.andado >= ex.dias_volta then
        ex.fase = 'fim'
        saida[#saida + 1] = {tipo = 'voltou', ex = ex}
    end
    return saida
end

-- região sob cerco (a renda dela não chega ao dono enquanto durar)
function sitiada(Gu, regiao)
    for _, ex in pairs(Gu.exercitos) do
        if ex.fase == 'cerco' and ex.destino == regiao then return true end
    end
    return false
end

-------------------------------------------------------------------------------
-- Relatório (GUE-11)
-------------------------------------------------------------------------------

function relatorio(ex)
    local por_motivo = {}
    for _, s in ipairs(ex.mortos) do por_motivo[s.motivo or '?'] = (por_motivo[s.motivo or '?'] or 0) + 1 end
    return {exercito = ex.id, reino = ex.reino, alvo = ex.alvo, destino = ex.destino, objetivo = ex.objetivo,
            estrutura = ex.estrutura, achados = ex.achados, partiu = ex.n0, voltaram = #ex.tropas, perdas = por_motivo, batalha = ex.batalha,
            saque_valor = math.floor(ex.saque_valor), n_saque = #ex.saque, eventos = ex.eventos,
            dia_partida = ex.dia_partida}
end

function guardar_relatorio(Gu, reino, rel)
    Gu.relatorios[reino] = Gu.relatorios[reino] or {}
    local l = Gu.relatorios[reino]
    l[#l + 1] = rel
    while #l > MAX_RELATORIOS do table.remove(l, 1) end
end

-------------------------------------------------------------------------------
-- Política (DIP-10)
-------------------------------------------------------------------------------

-- uma vez por mês: revoltas em regiões conquistadas há pouco. sorte = função () -> [0,1)
-- excesso (opcional) = função (reino) -> regiões além do limite dele (sobre-extensão)
-- retorna lista de {regiao, de (conquistador), volta_para}
function revoltas(Gu, D, territorios, dia, sorte, excesso)
    local res = {}
    local ids = {}
    for regiao in pairs(Gu.conquistas) do ids[#ids + 1] = regiao end
    table.sort(ids)                  -- ordem fixa: o mesmo resultado no host depois de um save
    for _, regiao in ipairs(ids) do
        local c = Gu.conquistas[regiao]
        local dono = territorios[regiao]
        local ex = (excesso and dono == c.por) and math.max(0, excesso(c.por) or 0) or 0
        if dono ~= c.por or (dia - c.dia > MESES_REVOLTA * 28 and ex <= 0) or regiao == mapa.capital(dono) then
            Gu.conquistas[regiao] = nil
        else
            local rep = diplo.reputacao(D, c.por)
            local chance = CHANCE_REVOLTA + math.max(0, (50 - rep)) / 200 + REVOLTA_POR_EXCESSO * ex
            if sorte() < chance then
                local volta = (not Gu.derrotados[c.de]) and c.de or nil
                territorios[regiao] = volta
                Gu.conquistas[regiao] = nil
                res[#res + 1] = {regiao = regiao, de = c.por, volta_para = volta}
            end
        end
    end
    table.sort(res, function(a, b) return a.regiao < b.regiao end)
    return res
end

-------------------------------------------------------------------------------
-- Visão pública (mapa e telas)
-------------------------------------------------------------------------------

function publico(Gu)
    local l = {}
    for _, ex in pairs(Gu.exercitos) do
        if ex.fase ~= 'fim' then
            local total = ex.fase == 'volta' and ex.dias_volta or ex.dias_ida
            l[#l + 1] = {id = ex.id, reino = ex.reino, alvo = ex.alvo, destino = ex.destino, objetivo = ex.objetivo,
                         estrutura = ex.estrutura, fase = ex.fase, n = #ex.tropas, posicao = posicao(ex),
                         dias_restantes = ex.fase == 'cerco' and (DIAS_CERCO - ex.dias_cerco)
                             or ex.fase == 'guarnicao' and (DIAS_REFORCO - (ex.dias_guarnicao or 0))
                             or ex.fase == 'batalha_df' and math.max(0, batalha_df.limite(ex.objetivo) - (ex.espera or 0))
                             or math.max(0, total - ex.andado)}
        end
    end
    table.sort(l, function(a, b) return a.id < b.id end)
    local devast = {}
    for r, fim in pairs(Gu.devastadas) do devast[r] = fim end
    return {exercitos = l, derrotados = copiar(Gu.derrotados), devastadas = devast}
end

-- relatórios de um reino (para a tela dele)
function relatorios_de(Gu, reino)
    return Gu.relatorios[reino] or {}
end
