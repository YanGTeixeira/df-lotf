--@ module = true
-- Protocolo de rede: uma mensagem JSON por linha.
-- {"v":1,"tipo":"...","seq":n,"dados":{...}}

local json = require('json')

VERSAO = 1             -- versão do protocolo
VERSAO_MOD = '1.0.0'     -- versão do mod; jogadores da mesma sala precisam ter a mesma
PORTA_PADRAO = 27016
MAX_JOGADORES = 4
MIN_JOGADORES = 2
DIAS_SINCRONIA = 15                    -- máximo de dias à frente do jogador mais lento
TICKS_POR_DIA = 1200
TIMEOUT_SEGUNDOS = 15                  -- sem mensagens por esse tempo = conexão caída

-- Tipos de mensagem
-- cliente -> servidor: ola, escolher_reino, pronto, iniciar, relogio, conversa, sair, ... , estoque (v0.16)
-- servidor -> cliente: bem_vindo, erro, sala, sincronia, conversa, aviso, ... , copia_sala (v0.16)
-- v0.16: ações que mudam a partida levam dados.acao (número crescente por jogador, MP-09); o ola leva a geração
-- da sala que o cliente conhece (migração de host, MP-07)

function codificar(tipo, dados, seq)
    return json.encode({v = VERSAO, tipo = tipo, seq = seq or 0, dados = dados or {}}, {pretty = false}) .. '\n'
end

-- retorna msg ou nil, erro
function decodificar(linha)
    local ok, msg = pcall(json.decode, linha)
    if not ok then return nil, 'json invalido' end
    if type(msg) ~= 'table' or type(msg.tipo) ~= 'string' then return nil, 'mensagem sem tipo' end
    if msg.v ~= VERSAO then return nil, 'versao de protocolo incompativel' end
    if type(msg.dados) ~= 'table' then msg.dados = {} end
    return msg
end
