-- Tradução das telas do DF (dfint): dicionário complementar do mod e tradução ligada/desligada (INT-07)
--@ module = true
--[====[
terra-media/traducao-df
=======================
As telas do próprio DF são traduzidas pelo dfint (programa à parte), não pelo mod. Esta tela/comando:

- instala o dicionário complementar do mod no dicionário do dfint (com cópia de segurança e registro do que
  mudou), ou remove — cada entrada volta ao que era;
- liga ou desliga a tradução do dfint (para o DF ficar em inglês quando o mod está em inglês).

O dfint lê o dicionário ao abrir o DF: as mudanças valem depois de reiniciar o jogo.

Uso::

    terra-media/traducao-df              -- abre a tela
    terra-media/traducao-df estado
    terra-media/traducao-df instalar
    terra-media/traducao-df remover
    terra-media/traducao-df ligar | desligar
]====]

local gui = require('gui')
local widgets = require('gui.widgets')
local adaptador = reqscript('internal/terra-media/df_adaptador')
local dfint = reqscript('internal/terra-media/dfint')
local texto = reqscript('internal/terra-media/texto')
local idioma = reqscript('internal/terra-media/idioma')
local tema = reqscript('internal/terra-media/tema')

local t = texto.t
local L, M, ler = idioma.L, idioma.M, idioma.ler
local A = adaptador.DFINT

local function arquivo_complemento()
    local raiz = tema.raiz_mod()
    return raiz and (raiz .. '/dfint/complemento_pt.csv')
end

-- soma simples do conteúdo (identifica a versão do complemento instalada)
local function assinatura(dados)
    local h = 0
    for i = 1, #dados, 7 do h = (h * 31 + dados:byte(i)) % 2147483647 end
    return ('%d-%d'):format(#dados, h)
end

-- complemento já na codificação do dfint
local function complemento()
    local c = arquivo_complemento()
    local dados = c and adaptador.ler_arquivo(c)
    if not dados then return nil end
    local cod = texto.detectar_codificacao()
    local out = {}
    for _, e in ipairs(dfint.ler_csv(dados)) do
        out[#out + 1] = {texto.converter(e[1], cod), texto.converter(e[2], cod)}
    end
    return out, assinatura(dados)
end

-- {dfint=, instalado=, atualizado=, traducao=, entradas=}
function estado()
    local e = {dfint = adaptador.dfint_presente()}
    if not e.dfint then return e end
    e.traducao = adaptador.dfint_traducao_ligada()
    local reg, info = dfint.ler_registro(adaptador.ler_arquivo(A.registro))
    e.instalado = reg ~= nil
    if reg then
        local _, ass = complemento()
        e.atualizado = info == ass
        e.entradas = #reg
    end
    return e
end

function remover()
    local reg = dfint.ler_registro(adaptador.ler_arquivo(A.registro))
    if not reg then return false, M('dfint.erro_nao_instalado') end
    local dic = adaptador.ler_arquivo(A.dicionario)
    if not dic then return false, M('dfint.erro_sem_dicionario') end
    local inst = adaptador.ler_arquivo(A.instalado)
    local novo = dfint.remover(dfint.ler_csv(dic), reg, inst and dfint.ler_csv(inst) or nil)
    if not adaptador.gravar_arquivo(A.dicionario, dfint.escrever_csv(novo)) then
        return false, M('dfint.erro_gravar')
    end
    os.remove(A.registro)
    os.remove(A.instalado)
    return true, M('dfint.removido')
end

function instalar()
    if not adaptador.dfint_presente() then return false, M('dfint.erro_sem_dfint') end
    local comp, ass = complemento()
    if not comp then return false, M('dfint.erro_sem_complemento') end
    -- versão antiga instalada: desfaz antes, para o registro valer para o dicionário original
    if adaptador.existe(A.registro) then
        local ok, err = remover()
        if not ok then return false, err end
    end
    local dados = adaptador.ler_arquivo(A.dicionario)
    if not dados then return false, M('dfint.erro_sem_dicionario') end
    if not adaptador.existe(A.copia) then adaptador.gravar_arquivo(A.copia, dados) end
    local entradas = dfint.ler_csv(dados)
    if #entradas == 0 then return false, M('dfint.erro_sem_dicionario') end
    local novo, desfazer, resumo = dfint.instalar(entradas, comp)
    -- o que o mod deixou em cada entrada mexida (para remover só o que ainda está assim)
    local mexidas, chaves = {}, {}
    for _, d in ipairs(desfazer) do chaves[d[1] .. '\0' .. (d[3] or 1)] = true end
    for _, e in ipairs(novo) do if chaves[e[1] .. '\0' .. (e[3] or 1)] then mexidas[#mexidas + 1] = e end end
    if not adaptador.gravar_arquivo(A.dicionario, dfint.escrever_csv(novo)) then
        return false, M('dfint.erro_gravar')
    end
    adaptador.gravar_arquivo(A.registro, dfint.escrever_registro(desfazer, ass))
    adaptador.gravar_arquivo(A.instalado, dfint.escrever_csv(mexidas, true))
    return true, M('dfint.instalado', {n = #desfazer, comp = resumo.complemento + resumo.novas,
        auto = #desfazer - resumo.complemento - resumo.novas})
end

function ligar(v)
    if not adaptador.dfint_presente() then return false, M('dfint.erro_sem_dfint') end
    if not adaptador.definir_traducao_dfint(v) then return false, M('dfint.erro_gravar') end
    return true, M(v and 'dfint.ligada' or 'dfint.desligada')
end

-------------------------------------------------------------------------------
-- Tela
-------------------------------------------------------------------------------

JanelaTraducao = defclass(JanelaTraducao, tema.Janela)
JanelaTraducao.ATTRS{frame = {w = 96, h = 26}}

function JanelaTraducao:init()
    self.frame_title = t(L('dfint.titulo'))
    local botoes = {
        tema.Botao{frame = {t = 0}, key = 'CUSTOM_I', label = L('dfint.botao_instalar'), cor = COLOR_YELLOW,
            enabled = function() local e = self.e return e.dfint and not (e.instalado and e.atualizado) end,
            motivo = function() return self.e.dfint and L('dfint.motivo_ja_instalado') or L('dfint.erro_sem_dfint') end,
            on_activate = function()
                tema.confirmar(L('dfint.titulo'), L('dfint.confirmar_instalar'), L('dfint.botao_instalar'),
                    function() self:resultado(instalar()) end)
            end},
        tema.Botao{frame = {t = 0}, key = 'CUSTOM_R', label = L('dfint.botao_remover'),
            enabled = function() return self.e.instalado == true end,
            motivo = function() return L('dfint.erro_nao_instalado') end,
            on_activate = function() self:resultado(remover()) end},
        tema.Botao{frame = {t = 0}, key = 'CUSTOM_T', label = function()
                return L(self.e.traducao == false and 'dfint.botao_ligar' or 'dfint.botao_desligar') end,
            rotulos = {L('dfint.botao_ligar'), L('dfint.botao_desligar')},
            enabled = function() return self.e.dfint and self.e.traducao ~= nil end,
            motivo = function() return L('dfint.erro_sem_dfint') end,
            on_activate = function() self:resultado(ligar(self.e.traducao == false)) end},
        tema.Botao{frame = {t = 0}, key = 'LEAVESCREEN', label = L('geral.fechar'),
            on_activate = function() self.parent_view:dismiss() end},
    }
    tema.enfileirar(botoes)
    self:addviews{
        widgets.WrappedLabel{frame = {t = 0, l = 0, r = 0}, text_pen = COLOR_GREY,
            text_to_wrap = t(L('dfint.explicacao'))},
        tema.Secao{frame = {t = 7, l = 0, r = 0}, texto = L('dfint.situacao')},
        widgets.Label{view_id = 'situacao', frame = {t = 8, l = 0, r = 0, h = 4}, auto_height = false, text = ''},
        widgets.WrappedLabel{view_id = 'dica', frame = {t = 12, l = 0, r = 0, h = 2}, text_pen = COLOR_LIGHTCYAN,
            text_to_wrap = function() return self.dica or '' end},
        widgets.WrappedLabel{view_id = 'aviso', frame = {t = 15, l = 0, r = 0, h = 5}, text_pen = COLOR_YELLOW,
            text_to_wrap = function() return self.aviso or '' end},
        widgets.Panel{frame = {b = 0, l = 0, r = 0, h = 1}, subviews = botoes},
    }
    self:atualizar()
end

function JanelaTraducao:resultado(ok, msg)
    self.aviso = t(ler(msg) .. (ok and (' ' .. L('dfint.reiniciar')) or ''))
    self:atualizar()
    if self.frame_parent_rect then self:updateLayout() end
end

function JanelaTraducao:atualizar()
    self.e = estado()
    local e, tk = self.e, {}
    local function linha(rotulo, valor, cor)
        tk[#tk + 1] = {text = t(L(rotulo)) .. ' ', pen = COLOR_GREY}
        tk[#tk + 1] = {text = t(valor), pen = cor}
        tk[#tk + 1] = NEWLINE
    end
    linha('dfint.rotulo_dfint', L(e.dfint and 'dfint.encontrado' or 'dfint.nao_encontrado'),
          e.dfint and COLOR_LIGHTGREEN or COLOR_YELLOW)
    if e.dfint then
        linha('dfint.rotulo_traducao', L(e.traducao == false and 'dfint.desligada_curto' or 'dfint.ligada_curto'),
              e.traducao == false and COLOR_YELLOW or COLOR_LIGHTGREEN)
        local comp = not e.instalado and L('dfint.comp_nao') or
            (e.atualizado and L('dfint.comp_sim', {n = e.entradas}) or L('dfint.comp_antigo'))
        linha('dfint.rotulo_complemento', comp, e.instalado and (e.atualizado and COLOR_LIGHTGREEN or COLOR_YELLOW)
              or COLOR_WHITE)
        linha('dfint.rotulo_mod', L('idioma.nome'), COLOR_WHITE)
    end
    self.dica = e.dfint and e.traducao ~= false and idioma.atual() ~= 'pt' and t(L('dfint.dica_ingles')) or nil
    self.subviews.situacao:setText(tk)
end

TelaTraducao = defclass(TelaTraducao, gui.ZScreen)
TelaTraducao.ATTRS{focus_path = 'terra-media/traducao-df'}
function TelaTraducao:init() self:addviews{JanelaTraducao{}} end

if dfhack_flags.module then return end

local cmd = ({...})[1]
local function mostrar(ok, msg) print((ok and '' or 'Erro: ') .. ler(msg)) end
if cmd == 'estado' then
    local e = estado()
    print(('dfint: %s, tradução: %s, complemento: %s (%s)'):format(tostring(e.dfint), tostring(e.traducao),
        tostring(e.instalado), e.atualizado and 'atual' or 'antigo/nenhum'))
elseif cmd == 'instalar' then mostrar(instalar())
elseif cmd == 'remover' then mostrar(remover())
elseif cmd == 'ligar' then mostrar(ligar(true))
elseif cmd == 'desligar' then mostrar(ligar(false))
else
    TelaTraducao{}:show()
end
