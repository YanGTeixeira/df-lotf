--@ module = true
-- GERADO por ferramentas/gerar_arte.py — não edite à mão.
-- Metadados da arte do mapa (PURO): tamanhos, posições e máscara de regiões por célula.

CELULA_PX = {w = 20, h = 32}
TAMANHOS = {
    grande = {w = 96, h = 54, mx = 3, my = 2, arquivos = {pt = 'mapa_grande_pt-3e193025.png', en = 'mapa_grande_en-12bf9040.png'}},
    pequeno = {w = 64, h = 36, mx = 2, my = 1, arquivos = {pt = 'mapa_pequeno_pt-5582a0c9.png', en = 'mapa_pequeno_en-5ebf376d.png'}},
}
-- ordem das letras da máscara (A = primeira região)
ORDEM_REGIOES = {'condado', 'bri', 'valfenda', 'montanhas_sombrias', 'moria', 'isengard', 'lothlorien', 'fangorn', 'rohan', 'vales_anduin', 'floresta_trevas', 'dol_guldur', 'valle', 'erebor', 'colinas_ferro', 'emyn_muil', 'pantanos_mortos', 'minas_tirith', 'osgiliath', 'ithilien', 'dol_amroth', 'minas_morgul', 'morannon', 'gorgoroth', 'harad', 'rhun'}
MASCARAS = {
    grande = {
        '................................................................................................',
        '................................................................................................',
        '................................................................................................',
        '................................................................................................',
        '................................................................................................',
        '................................................................................................',
        '................................................................................................',
        '................................................................NNNNNNNN...OOOOOOOO.............',
        '.............................................................NNNNNNNNNNNNOOOOOOOOOOOO...........',
        '............................................................NNNNNNNNNNNNNOOOOOOOOOOOOOO.........',
        '..........................................................MNNNNNNNNNNNNNNOOOOOOOOOOOOOOO........',
        '.........................................................MMMMNNNNNNNNNNNNOOOOOOOOOOOOOOO........',
        '................................CCCCCCCC................MMMMMMMNNNNNNNNNNOOOOOOOOOOOOOOOO.......',
        '..........AAAAAAAAAAABBBBBBBB.CCCCCCCCCCCCC..........KKKKMMMMMMMMNNNNNNNNOOOOOOOOOOOOOOOO.......',
        '........AAAAAAAAAAAAABBBBBBBBCCCCCCCCCCCCCCC.......KKKKKKKMMMMMMMMNNNNNNNOOOOOOOOOOOOOOOO.......',
        '........AAAAAAAAAAAAABBBBBBBBBCCCCCCCCCCCCCCDDDD..KKKKKKKKKMMMMMMMMMNNNNNOOOOOOOOOOOOOOO........',
        '........AAAAAAAAAAAABBBBBBBBBBCCCCCCCCCCCCCDDDDDDJJKKKKKKKKKKMMMMM.MMMNNNOOOOOOOOOOOOOOO........',
        '........AAAAAAAAAAAABBBBBBBBBBCCCCCCCCCCCCDDDDDDJJJJKKKKKKKKKKMMMM.MMMMMNOOOOOOOOOOOOOO.........',
        '........AAAAAAAAAAAABBBBBBBBBBCCCCCCCCCCCDDDDDDDJJJJJKKKKKKKKKKKMMMMMMMMMOOOOOOOOOOOO...........',
        '.......AAAAAAAAAAAAABBBBBBBBBBBCCCCCCCCCDDDDDDDDJJJJJJKKKKKKKKKKKMMMMMMMM..OOOOOOOO.............',
        '.......AAAAAAAAAAAAABBBBBBBBBBBCCCCCCCCDDDDDDDDJJJJJJJJKKKKKKKKKKKKMMMMM........................',
        '.......AAAAAAAAAAAAABBBBBBBBBBBCCCCCCCDDDDDDDDDJJJJJJJJJKKKKKKKKKKKKM...................ZZ......',
        '.......AAAAAAAAAAAAABBBBBBBBBBBCCCCCCDDDDDDDDDDJJJJJJJJJJLKKKKKKKKKK........Z..........ZZZZZ....',
        '........AAAAAAAAAAABBBBBBBBBBBBCCCCEEEDDDDDDDDDJJJJJJJLLLLLLLLLKKK.........ZZ.........ZZZZZZZ...',
        '..........AAAAAAAAABBBBBBBBBBBB.EEEEEEEEEEEEEEGGGJJJLLLLLLLLLLLLL.........ZZZZZZZZZZZZZZZZZZZZ..',
        '.....................BBBBBBBB..EEEEEEEEEEEEEEGGGGGGLLLLLLLLLLLLLLL........ZZZZZZZZZZZZZZZZZZZZ..',
        '...............................EEEEEEEEEEEEEEGGGGGGGLLLLLLLLLLLLL.........ZZZZZZZZZZZZZZZZZZZZ..',
        '...............................EEEEEEEEEEEEEEGGGGGGGLLLLLLLLLLLLL.........ZZZZZZZZZZZZZZZZZZZZ..',
        '...............................FFFFEEEEEEEEEGGGGGGGGGLLLLLLLLPPQQQQ.......ZZZZZZZZZZZZZZZZZZZZ..',
        '..............................FFFFFFFFFFEHHHHHGGGGGGGPPPPPPPPPQQQQQWWWWW..ZZZZZZZZZZZZZZZZZZZZ..',
        '.............................FFFFFFFFFFFFHHHHHHHHGGGPPPPPPPPPPQQQQWWWWWWWW.ZZZZZZZZZZZZZZZZZZ...',
        '.............................FFFFFFFFFFFFHHHHHHHHHHPPPPPPPPPPQQQQWWWWWWWWWW.ZZZZZZZZZZZZZZZZ....',
        '.............................FFFFFFFFFFFFFHHHHHHHHHPPPP.PPPPQQQQQWWWWWWWWWWW..ZZZZZZZZZZZZ......',
        '.............................FFFFFFFFFFFFFHHHIIIIIIPPPPPPPPQQQQQWWWWWWWWWWWW....................',
        '.............................FFFFFFFFFFFFFIIIIIIIIIIPPPPPPQQQQQQWWWWWWWWWWXXXXX.................',
        '..............................FFFFFFFFFFFIIIIIIIIIIIIPPPPQQQQQQWWWWWWWWWXXXXXXXX................',
        '...............................FFFFFFFFFIIIIIIIIIIIIIRPTTTTTTTTWWWWWWWWXXXXXXXXXXX..............',
        '................................FFFFFFFIIIIIIIIIIIIIRRRTTTTTTTTTTWWWWXXXXXXXXXXXXX..............',
        '...................................FFFIIIIIIIIIIIIRRRRRSSTTTTTTTTVVXXXXXXXXXXXXXXXX.............',
        '.....................................UUUUIIIIIIIRRRRRRRRSSSTTTTVVVVXXXXXXXXXXXXXXXX.............',
        '...................................UUUUUUUUUUUURRRRRRRRRSSSSSVVVVVVVXXXXXXXXXXXXXXX.............',
        '..................................UUUUUUUUUUUUUURRRRRRRRSSSSVVVVVVVVXXXXXXXXXXXXXX..............',
        '....................................UUUUUUUUUUUUURRRRRRRRSSSVVVVVVVVVXXXXXXX....................',
        '.......................................UUUUUUUUUUURRRRRRRSSSVVVVVVVVVXXXXXX.....................',
        '.........................................UUUUUUUUURRRRRRRSSSVVVVVVVVYYXXXXXXXX..................',
        '..........................................UUUUUUUUURRRRRRRSVVYYYYYYYYYYYYYXX....................',
        '..............................................UUUUUURRRRRRYYYYYYYYYYYYYYYYYY....................',
        '....................................................U...YYYYYYYYYYYYYYYYYYYY....................',
        '........................................................YYYYYYYYYYYYYYYYYYYY....................',
        '..........................................................YYYYYYYYYYYYYYYYYY....................',
        '..........................................................YYYYYYYYYYYYYYYYYY....................',
        '..........................................................YYYYYYYYYYYYYYYYYY....................',
        '..........................................................YYYYYYYYYYYYYYYYY.....................',
        '................................................................................................',
    },
    pequeno = {
        '................................................................',
        '................................................................',
        '...........................................NNNNN..OOOOO.........',
        '.......................................NNNNNNNNNNOOOOOOOOO......',
        '.....................................NNNNNNNNNNNNOOOOOOOOOOO....',
        '....................................MNNNNNNNNNNNNOOOOOOOOOOOO...',
        '.......AAAAAAA.BBB.CCCCCCCCCC......MMMNNNNNNNNNNNOOOOOOOOOOOOO..',
        '....AAAAAAAAAABBBBBCCCCCCCCCCCC..KKKMMMMNNNNNNNNNOOOOOOOOOOOOOO.',
        '.....AAAAAAAAABBBBBCCCCCCCCCCCCDKKKKKMMMMMNNNNNNNOOOOOOOOOOOOOO.',
        '.....AAAAAAAAABBBBBBCCCCCCCCCCDDDKKKKKKMMMMMNNNNNOOOOOOOOOOOOOO.',
        '.....AAAAAAAAABBBBBBCCCCCCCCCDDDJKKKKKKKMMMMMMNNNOOOOOOOOOOOOO..',
        '.....AAAAAAAAABBBBBBCCCCCCCCDDDDJJJKKKKKKMMM.MMMNOOOOOOOOOOOOO..',
        '.....AAAAAAAABBBBBBBCCCCCCCDDDDDJJJJKKKKKKKMMMMMMOOOOOOOOOOOZZ..',
        '.....AAAAAAAABBBBBBBBCCCCCDDDDDDJJJJJKKKKKKKMMMMMOOOO....ZZZZZZ.',
        '.....AAAAAAAABBBBBBBBCCCCDDDDDDJJJJJJJKKKKKKKKMMMZZ.......ZZZZZ.',
        '.....AAAAAAAABBBBBBBBCCCDDDDDDDJJJJJLLLLLKKKKKKZZZZ.......ZZZZZ.',
        '......AAAAAAABBBBBBBBEEEEEEEEEEGGJLLLLLLLLLLLLKZZZZZZZZZZZZZZZZ.',
        '.......AAAAAABBBBBBBEEEEEEEEEEGGGGLLLLLLLLLLLLZZZZZZZZZZZZZZZZZ.',
        '........AAAAABBBBBFFEEEEEEEEEEGGGGGLLLLLLLLLQWWZZZZZZZZZZZZZZZZ.',
        '................FFFFFFFFFFEEHHGGGGGGPPPPPPQQQWWWWZZZZZZZZZZZZZZ.',
        '................FFFFFFFFFFFHHHHHHGPPPPPPPQQQWWWWWWZZZZZZZZZZZZZ.',
        '................FFFFFFFFFFFFHHHHHHPPPPPPQQQWWWWWWWWZZZZZZZZZZZZ.',
        '................FFFFFFFFFFFFHHIIIIPPPPPQQQQWWWWWWWWXXZZZZZZZZZZ.',
        '................FFFFFFFFFFFFIIIIIIIPPPQQQQWWWWWWWXXXXXXXZZZZZZ..',
        '.................FFFFFFFFFFIIIIIIIIITTTTTTWWWWWXXXXXXXXXXX......',
        '..................FFFFFFFIIIIIIIIIRRRSTTTTTTWXXXXXXXXXXXXX......',
        '...................FFFFUUUUIIIIIRRRRRSSSTTVVVXXXXXXXXXXXXXX.....',
        '......................UUUUUUUUUURRRRRSSSVVVVVXXXXXXXXXXXXX......',
        '........................UUUUUUUURRRRRRSSVVVVVVXXXXX....XXX......',
        '...........................UUUUUURRRRRSSVVVVVVXXXX.....XX.......',
        '............................UUUUUURRRRRSVYYYYYYYYXXXXXXX........',
        '................................UUURRRYYYYYYYYYYYYYYYXX.........',
        '.....................................YYYYYYYYYYYYYYYYY..........',
        '.......................................YYYYYYYYYYYYYYY..........',
        '.......................................YYYYYYYYYYYYYYY..........',
        '................................................................',
    },
}
MARCADORES = {'escudo_erebor', 'escudo_gondor', 'escudo_lothlorien', 'escudo_mordor', 'escudo_neutro', 'rota', 'caravana', 'selecao', 'capital', 'tinta_erebor', 'tinta_gondor', 'tinta_lothlorien', 'tinta_mordor', 'tinta_destaque', 'borda_erebor_1', 'borda_erebor_2', 'borda_erebor_3', 'borda_erebor_4', 'borda_erebor_5', 'borda_erebor_6', 'borda_erebor_7', 'borda_erebor_8', 'borda_erebor_9', 'borda_erebor_10', 'borda_erebor_11', 'borda_erebor_12', 'borda_erebor_13', 'borda_erebor_14', 'borda_erebor_15', 'borda_gondor_1', 'borda_gondor_2', 'borda_gondor_3', 'borda_gondor_4', 'borda_gondor_5', 'borda_gondor_6', 'borda_gondor_7', 'borda_gondor_8', 'borda_gondor_9', 'borda_gondor_10', 'borda_gondor_11', 'borda_gondor_12', 'borda_gondor_13', 'borda_gondor_14', 'borda_gondor_15', 'borda_lothlorien_1', 'borda_lothlorien_2', 'borda_lothlorien_3', 'borda_lothlorien_4', 'borda_lothlorien_5', 'borda_lothlorien_6', 'borda_lothlorien_7', 'borda_lothlorien_8', 'borda_lothlorien_9', 'borda_lothlorien_10', 'borda_lothlorien_11', 'borda_lothlorien_12', 'borda_lothlorien_13', 'borda_lothlorien_14', 'borda_lothlorien_15', 'borda_mordor_1', 'borda_mordor_2', 'borda_mordor_3', 'borda_mordor_4', 'borda_mordor_5', 'borda_mordor_6', 'borda_mordor_7', 'borda_mordor_8', 'borda_mordor_9', 'borda_mordor_10', 'borda_mordor_11', 'borda_mordor_12', 'borda_mordor_13', 'borda_mordor_14', 'borda_mordor_15', 'local', 'escudo_erebor+tinta_erebor', 'escudo_erebor+tinta_gondor', 'escudo_erebor+tinta_lothlorien', 'escudo_erebor+tinta_mordor', 'escudo_erebor+tinta_destaque', 'escudo_gondor+tinta_erebor', 'escudo_gondor+tinta_gondor', 'escudo_gondor+tinta_lothlorien', 'escudo_gondor+tinta_mordor', 'escudo_gondor+tinta_destaque', 'escudo_lothlorien+tinta_erebor', 'escudo_lothlorien+tinta_gondor', 'escudo_lothlorien+tinta_lothlorien', 'escudo_lothlorien+tinta_mordor', 'escudo_lothlorien+tinta_destaque', 'escudo_mordor+tinta_erebor', 'escudo_mordor+tinta_gondor', 'escudo_mordor+tinta_lothlorien', 'escudo_mordor+tinta_mordor', 'escudo_mordor+tinta_destaque', 'escudo_neutro+tinta_erebor', 'escudo_neutro+tinta_gondor', 'escudo_neutro+tinta_lothlorien', 'escudo_neutro+tinta_mordor', 'escudo_neutro+tinta_destaque', 'rota+tinta_erebor', 'rota+tinta_gondor', 'rota+tinta_lothlorien', 'rota+tinta_mordor', 'rota+tinta_destaque', 'caravana+tinta_erebor', 'caravana+tinta_gondor', 'caravana+tinta_lothlorien', 'caravana+tinta_mordor', 'caravana+tinta_destaque', 'local+tinta_erebor', 'local+tinta_gondor', 'local+tinta_lothlorien', 'local+tinta_mordor', 'local+tinta_destaque'}
ARQUIVO_MARCADORES = 'marcadores-a91ffcc7.png'
BRASOES = {'erebor', 'gondor', 'lothlorien', 'mordor', 'neutro'}
ARQUIVO_BRASOES = 'brasoes-e4e66b64.png'
BRASAO_CELULAS = {w = 6, h = 4}
ESTANDARTE = {arquivos = {pt = 'estandarte_pt-1d4b31be.png', en = 'estandarte_en-b49ffc13.png'}, w = 40, h = 3}
ARQUIVO_MOLDURA = 'moldura-4e393ddc.png'

-- célula (0-based, dentro do desenho) de uma coordenada do quadro 0..100
function celula(tam, x, y)
    local t = TAMANHOS[tam]
    return math.floor(t.mx + x / 100 * (t.w - 2 * t.mx)), math.floor(t.my + y / 100 * (t.h - 2 * t.my))
end

-- id da região dona da célula (ou nil no mar/fora do alcance)
function regiao_da_celula(tam, cx, cy)
    local linha = MASCARAS[tam][cy + 1]
    if not linha then return nil end
    local c = linha:sub(cx + 1, cx + 1)
    if c == '' or c == '.' then return nil end
    return ORDEM_REGIOES[c:byte() - 64]
end

-- maior tamanho que cabe na área disponível (em células)
function escolher_tamanho(w, h)
    for _, nome in ipairs({'grande', 'pequeno'}) do
        local t = TAMANHOS[nome]
        if t.w <= w and t.h <= h then return nome end
    end
    return 'pequeno'
end
