--@ module = true
-- Animações das telas do mod (v0.15, ART-06). PURO: recebe o tempo em milissegundos e devolve o quadro.
-- O DF não anima criaturas nem construções (só os golpes do combate, que são dele); as animações do mod ficam
-- nas telas do mod, desenhadas pelo DFHack a cada quadro (só com gráficos — sem gráficos nada muda).
-- Quadros gerados por ferramentas/gerar_arte.py (mapa_arte.lua diz quantos há).

ESTANDARTE_MS = 140      -- duração de cada quadro da faixa tremulando
BRILHO_MS = 90           -- duração de cada quadro do brilho no brasão
BRILHO_CICLO_MS = 6000   -- um brilho a cada 6 s
MARCHA_MS = 450          -- flâmula do exército no mapa (2 quadros)
ROTA_MS = 220            -- ponto aceso que corre pela rota
ROTA_PASSO = 4           -- um ponto aceso a cada 4 pontos da rota

-- quadro 0..n-1 de uma animação que se repete
function ciclico(ms, n, dur)
    if not n or n < 1 then return 0 end
    return (math.floor(ms / dur)) % n
end

function quadro_estandarte(ms, n)
    return ciclico(ms, n, ESTANDARTE_MS)
end

-- 0 = parado; 1..n-1 = a faixa de luz cruzando o escudo (uma vez por ciclo)
function quadro_brilho(ms, n)
    if not n or n < 2 then return 0 end
    local q = math.floor((ms % BRILHO_CICLO_MS) / BRILHO_MS) + 1
    return q <= n - 1 and q or 0
end

-- 1 ou 2
function quadro_marcha(ms)
    return math.floor(ms / MARCHA_MS) % 2 + 1
end

-- o i-ésimo ponto (1 = perto da origem) está aceso agora? A luz anda da origem para o destino.
function rota_acesa(i, ms)
    return (i - 1) % ROTA_PASSO == math.floor(ms / ROTA_MS) % ROTA_PASSO
end
