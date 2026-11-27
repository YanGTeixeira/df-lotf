--@ module = true
-- Condutor das telas do DF no início direto (MUN-02..05). PURO: recebe a tela atual (descrita por
-- df_adaptador.ler_tela) e devolve a próxima ação. Quem executa é o script terra-media/inicio.
--
-- Objetivo (o):
--   modo      'jogar' = do título até a fortaleza rodando; 'gerar' = só gerar o mundo e voltar ao título
--   pasta     pasta do mundo a usar (nil = gerar um mundo novo com o mod)
--   civ       código da entidade do reino (ex.: 'TM_EREBOR')
--   quadrado  {x, y} quadrado de região escolhido para a fortaleza (embarque.lua)
--   parametros {tamanho, historia} do gerador (índices dos botões da tela simples)
--   necessarias lista de entidades que o mundo gerado deve ter (avisa se faltar)
--
-- Ação: {chave = 'id único', acoes = {{tipo = 'clicar', x, y} | {tipo = 'fechar_aviso'} | ...}, etapa = 'chave'}
-- tipos: clicar, fechar_aviso, ativar_mod, parametros, menu_principal, ir_quadrado, retangulo, esperar, fim, erro
--
-- Posições dos botões medidas no DF 53.10 (janela 256x67 células). Os botões do DF ficam presos aos cantos ou
-- ao centro da tela, então guardamos a distância até a âncora; cada clique é conferido pela tela seguinte e,
-- se nada mudar depois de LIMITE tentativas, o condutor desiste (plano B: o jogador termina com um clique).

LIMITE = 6
MAX_MUNDOS = 3                    -- mundos gerados no máximo até ter todos os reinos
TAMANHO_EMBARQUE = 4              -- 4x4 quadrados locais (padrão do DF)
-- onde tentar o retângulo dentro do quadrado de região (16x16 locais): centro, depois os cantos
DESLOCAMENTOS = {{6, 6}, {1, 1}, {11, 1}, {1, 11}, {11, 11}}
CONFIRMAR_Y = {2, 24}             -- faixa onde procurar o "Confirmar" dos avisos (depende de quantos avisos)

-- Mundo da Terra-média: procedural (gerador do DF), mas com o terreno de cada reino GARANTIDO por mínimos —
-- se o mundo não cumpre, o próprio gerador descarta e tenta outro (sem perguntar nada).
-- tamanho 65x65 ("região pequena"): espaço para os 4 reinos e vizinhos; 50 anos de história (rápido e com
-- poucos povos extintos). Mínimos em quadrados de região e número de regiões.
PARAMETROS_PADRAO = {
    dim = 65, anos = 50, civilizacoes = 24,
    minimos = {Mountains = {20, 1}, Forest = {20, 1}, Grassland = {20, 1}},   -- Erebor, Lothlórien, Gondor
    maligno = {20, 1},                                                         -- Mordor
}

-- posições (âncora + distância) -------------------------------------------------------------
POS = {
    menu = function(t, i) return t.dimx // 2 - 1, t.dimy // 2 + 1 + 3 * i end,          -- linha i do menu
    mundo = function(t, i) return t.dimx // 2 - 2, t.dimy // 2 + 1 + 3 * i end,         -- linha i da lista
    criar_mundo = function(t) return t.dimx - 64, t.dimy - 4 end,
    modo_detalhado = function(t) return t.dimx - 46, t.dimy - 4 end,
    menu_principal = function(t) return t.dimx - 17, t.dimy - 4 end,
    jogar_agora_mundo = function() return 8, 22 end,
    manter_mundo = function() return 35, 22 end,
    permitir_rejeicao = function() return 20, 18 end,      -- "Permita esse tipo de rejeição e continue"
    tipo_jogo = function(t, i) return t.dimx // 2 - 1, 23 + 3 * i end,
    botao_civ = function(t) return t.dimx - 14, t.dimy - 3 end,
    civ = function(t, i) return t.dimx - 26, 4 + 3 * i end,
    embarcar = function(t) return t.dimx - 46, t.dimy - 3 end,
    mapa = function(t) return t.dimx // 2 + 12, t.dimy // 2 end,
    confirmar = function(_, y) return 7, y end,
    jogar_agora = function() return 11, 17 end,
}

local function indice(lista, valor)
    for i, v in ipairs(lista or {}) do if v == valor then return i - 1 end end
end

local function clique(nome, t, ...)
    local x, y = POS[nome](t, ...)
    return {tipo = 'clicar', x = x, y = y}
end

local function A(chave, etapa, ...)
    return {chave = chave, etapa = etapa, acoes = {...}}
end
local function ESPERAR(etapa) return {chave = 'esperar', etapa = etapa, acoes = {{tipo = 'esperar'}}} end
local function ERRO(motivo, etapa) return {chave = 'erro', etapa = etapa, acoes = {{tipo = 'erro', motivo = motivo}}} end

function novo(o)
    return {o = o, tentativas = {}, tela = nil, recarregar = false, recarregou = false, criou = false,
            gerado = nil, faltando = {}, ret_i = 1, ret_clicado = false, conf_y = CONFIRMAR_Y[1],
            sem_civ = false, concluido = false, mundos = 0, descartar = {}}
end

-- pasta que o condutor quer carregar (a escolhida ou a que acabou de gerar)
local function pasta_alvo(c) return c.o.pasta or c.gerado end

-- cada tela -----------------------------------------------------------------------------------
local TELA = {}

function TELA.titulo(c, t)
    local o = c.o
    if #c.descartar > 0 then
        return A('titulo:apagar', 'gerando', {tipo = 'apagar_mundo', pasta = table.remove(c.descartar)})
    end
    if o.modo == 'gerar' and c.gerado then
        return A('fim', 'pronto', {tipo = 'fim', pasta = c.gerado})
    end
    if c.voltando then
        -- chegamos de volta ao título pela tela "Criar novo mundo": a lista de mundos foi remontada
        c.voltando, c.recarregar, c.recarregou = false, false, true
    end
    if t.modo == 0 then
        local precisa_gerar = not pasta_alvo(c) or c.recarregar
        if precisa_gerar then
            local i = indice(t.menu, 'NewWorld')
            if not i then return ERRO('inicio.erro.menu', 'titulo') end
            return A('titulo:novo', c.recarregar and 'recarregando' or 'gerando', clique('menu', t, i))
        end
        local i = indice(t.menu, 'Start')
        if not i then
            -- nenhum mundo livre na lista: talvez o mundo tenha chegado depois que o DF abriu
            if c.recarregou then return ERRO('inicio.erro.mundo_nao_encontrado', 'titulo') end
            c.recarregar = true
            return TELA.titulo(c, t)
        end
        return A('titulo:iniciar', 'carregando_mundo', clique('menu', t, i))
    end
    -- lista de mundos
    local alvo = pasta_alvo(c)
    local i = alvo and indice(t.mundos, alvo)
    if i then return A('titulo:mundo', 'carregando_mundo', clique('mundo', t, i)) end
    if not alvo then return A('titulo:voltar', 'gerando', {tipo = 'menu_principal'}) end
    if c.recarregou then return ERRO('inicio.erro.mundo_nao_encontrado', 'titulo') end
    -- a lista só é montada quando a tela de título é criada: passamos pela tela "Criar novo mundo" e voltamos
    c.recarregar = true
    return A('titulo:voltar', 'recarregando', {tipo = 'menu_principal'})
end

function TELA.novo_mundo(c, t)
    local o = c.o
    if c.recarregar then
        -- repete o clique até o título aparecer (o DF ignora cliques nos primeiros quadros da tela)
        if t.carregando then return ESPERAR('recarregando') end
        c.voltando = true
        return A('novo:voltar', 'recarregando', clique('menu_principal', t))
    end
    -- O estado do gerador sobra da última geração (até de outro mundo): só vale depois que clicamos em
    -- "Criar" e vimos o gerador trabalhar (estado diferente de "pronto").
    if c.criou and not t.carregando and (t.estado_geracao or 10) ~= 10 then c.viu_gerar = true end
    if not (c.criou and c.viu_gerar) then
        t = {carregando = t.carregando, mod_ativo = t.mod_ativo, mod_disponivel = t.mod_disponivel,
             detalhado = t.detalhado, dimx = t.dimx, dimy = t.dimy, rejeicao = t.rejeicao}
    end
    if t.rejeicao then
        -- rede de segurança: se o gerador ainda reclamar de algum reino (ex.: BAD_FARMER), aceitamos o mundo
        return A('novo:rejeicao', 'gerando', clique('permitir_rejeicao', t))
    end
    if t.pronto then
        c.gerado = t.pasta
        c.faltando = {}
        for _, cod in ipairs(o.necessarias or {}) do
            if not (t.civs or {})[cod] then c.faltando[#c.faltando + 1] = cod end
        end
        c.mundos = c.mundos + 1
        if #c.faltando > 0 and c.mundos < MAX_MUNDOS then
            -- faltou reino: guarda e volta ao título (único caminho conhecido), apaga a pasta e gera outro
            c.descartar[#c.descartar + 1] = t.pasta
            c.gerado, c.criou, c.restaurou, c.viu_gerar = nil, false, false, false
            return A('novo:descartar:' .. c.mundos, 'gerando', clique('manter_mundo', t))
        end
        if o.modo == 'gerar' then return A('novo:manter', 'salvando_mundo', clique('manter_mundo', t)) end
        return A('novo:jogar', 'carregando_mundo', clique('jogar_agora_mundo', t))
    end
    -- geração em andamento (estado do gerador > 0) ou RAWs carregando: só esperar
    local p = o.parametros or PARAMETROS_PADRAO
    if t.dim_gerando then
        -- geração em andamento: o preset já foi copiado; devolvemos o original e conferimos o tamanho
        local acoes = {}
        if not c.restaurou then
            c.restaurou = true
            acoes[#acoes + 1] = {tipo = 'restaurar_preset'}
            if t.dim_gerando ~= p.dim then return ERRO('inicio.erro.parametros', 'gerando') end
        end
        acoes[#acoes + 1] = {tipo = 'esperar'}
        return {chave = 'esperar', etapa = 'gerando', acoes = acoes}
    end
    if t.carregando or c.criou then return ESPERAR('gerando') end
    if not t.mod_ativo then
        if not t.mod_disponivel then return ERRO('inicio.erro.mod_ausente', 'gerando') end
        return A('novo:mod', 'gerando', {tipo = 'ativar_mod'})
    end
    if not t.detalhado then return A('novo:detalhado', 'gerando', clique('modo_detalhado', t)) end
    c.criou = true
    return A('novo:criar', 'gerando', {tipo = 'parametros', parametros = p}, clique('criar_mundo', t))
end

function TELA.tipo_jogo(c, t)
    local i = indice(t.tipos, 'DWARF_MAIN') or 0
    return A('tipo:fortaleza', 'carregando_mundo', clique('tipo_jogo', t, i))
end

-- retângulo de embarque (coordenadas absolutas) do deslocamento i dentro do quadrado
function retangulo(quadrado, i)
    local d = DESLOCAMENTOS[i]
    if not d or not quadrado then return nil end
    local x1, y1 = quadrado.x * 16 + d[1], quadrado.y * 16 + d[2]
    return {x1 = x1, y1 = y1, x2 = x1 + TAMANHO_EMBARQUE - 1, y2 = y1 + TAMANHO_EMBARQUE - 1}
end

TELA['local'] = function(c, t)
    local o = c.o
    -- 1) civilização do reino
    local quero, iq
    for i, civ in ipairs(t.civs or {}) do
        if civ.codigo == o.civ then quero, iq = civ.id, i - 1 end
    end
    if not quero then c.sem_civ = true end
    if quero and t.civ_atual ~= quero then
        if not t.escolhendo_civ then return A('local:abrir_civ', 'civilizacao', clique('botao_civ', t)) end
        return A('local:civ', 'civilizacao', clique('civ', t, iq))
    end
    if t.escolhendo_civ then return A('local:fechar_civ', 'civilizacao', clique('botao_civ', t)) end
    -- 2) quadrado de região e botão "Embarcar"
    if not o.quadrado then return ERRO('inicio.erro.sem_local', 'local') end
    if not t.escolhendo_embarque then
        c.ret_clicado = false
        return A('local:embarcar', 'local',
                 {tipo = 'ir_quadrado', x = o.quadrado.x, y = o.quadrado.y}, clique('embarcar', t))
    end
    -- 3) retângulo exato + clique no mapa (o clique só confirma o que está gravado)
    if not c.ret_clicado then
        local r = retangulo(o.quadrado, c.ret_i)
        if not r then return ERRO('inicio.erro.local_invalido', 'local') end
        c.ret_clicado, c.conf_y = true, CONFIRMAR_Y[1]
        return A('local:retangulo:' .. c.ret_i, 'local', {tipo = 'retangulo', r = r}, clique('mapa', t))
    end
    -- 4) avisos do DF: o "Confirmar" sobe ou desce conforme o número de avisos; descemos linha a linha
    --    (a coluna só tem texto e esse botão). Se não achar, o DF recusou o local: tenta outro retângulo
    if c.conf_y > CONFIRMAR_Y[2] then
        c.ret_i, c.ret_clicado = c.ret_i + 1, false
        return TELA['local'](c, t)
    end
    local y = c.conf_y
    c.conf_y = y + 1
    return A('local:confirmar:' .. c.ret_i .. ':' .. y, 'local', clique('confirmar', t, y))
end

function TELA.preparacao(c, t)
    return A('preparacao:jogar', 'embarcando', clique('jogar_agora', t))
end

function TELA.carregando(c, t) return ESPERAR('carregando_mundo') end
function TELA.outra(c, t) return ESPERAR('carregando_mundo') end

function TELA.fortaleza(c, t)
    if c.o.modo == 'gerar' then return ERRO('inicio.erro.fortaleza_aberta', 'titulo') end
    c.concluido = true
    return A('fim', 'pronto', {tipo = 'fim', civ = t.civ, pasta = t.pasta})
end

-- decide a próxima ação e conta as repetições: a mesma ação na mesma tela sem efeito vira erro
function decidir(c, t)
    if t.aviso then return A('aviso', c.etapa or 'carregando_mundo', {tipo = 'fechar_aviso'}) end
    local f = TELA[t.tipo] or TELA.outra
    if c.tela ~= t.tipo then c.tela, c.tentativas = t.tipo, {} end
    local a = f(c, t)
    c.etapa = a.etapa or c.etapa
    if a.chave ~= 'esperar' and a.chave ~= 'erro' and a.chave ~= 'fim' then
        local n = (c.tentativas[a.chave] or 0) + 1
        c.tentativas[a.chave] = n
        if n > LIMITE then return ERRO('inicio.erro.travou', c.etapa) end
    end
    return a
end

-- etapas mostradas ao jogador, em ordem (chaves inicio.etapa.<id>)
ETAPAS = {'gerando', 'salvando_mundo', 'recarregando', 'carregando_mundo', 'civilizacao', 'local', 'embarcando', 'pronto'}
