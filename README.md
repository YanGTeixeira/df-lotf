# Terra-média: Reinos

**Sua fortaleza é o seu reino.** Um mod de estratégia para Dwarf Fortress em que Erebor, Gondor, Lothlórien e
Mordor disputam a Terra-média. Cada reino é governado a partir de uma fortaleza de verdade do DF. Dá para jogar
sozinho contra a IA, na rede local ou pela internet, sem servidor pago e sem sair do jogo.

**[Baixar a versão mais recente](https://github.com/YanGTeixeira/df-lotf/releases/latest/download/terra-media.zip)** ·
[Site do mod](https://yangteixeira.github.io/df-lotf/) ·
[Como jogar](https://yangteixeira.github.io/df-lotf/como-jogar.html) ·
[English](README.en.md)

![Mapa estratégico do mod](site/img/mapa-pt.jpg)

## O que o mod acrescenta
- **Início direto:** você escolhe o reino e o mod gera o mundo, escolhe o local e embarca a expedição sozinho.
- **Quatro povos jogáveis**, cada um com regras próprias. Os anões precisam de bebida, os elfos sofrem ao
  desmatar, os homens prosperam no comércio e os orcs não comem e vivem da guerra.
- **Mapa estratégico** com 26 regiões, renda mensal em itens reais, ruínas, tesouros e lugares históricos.
- **Diplomacia e comércio:** alianças, passagem, trocas, acordos mensais, ultimatos, tributo e vassalagem.
  As caravanas levam itens reais.
- **Guerra:** os soldados saem da fortaleza e marcham pelo mapa. No ataque à capital de outro jogador, eles
  aparecem como invasores dentro do DF dele.
- **30 tecnologias**, eventos aleatórios e da Terceira Era, mithril, equipamentos por povo e seis artefatos
  lendários.
- **IA completa**, que segue as mesmas regras dos humanos, e **cinco condições de vitória**.
- Português e inglês.

## Instalar
Requisitos: **Dwarf Fortress 53** (Steam, itch.io ou clássico; testado na 53.10) e o **DFHack** da mesma versão
(testado na 53.10-r2), no Windows.

1. Instale o DFHack (na Steam ele é gratuito na loja; nas outras versões, extraia o
   [DFHack](https://github.com/DFHack/dfhack/releases) na pasta do jogo).
2. Baixe [terra-media.zip](https://github.com/YanGTeixeira/df-lotf/releases/latest/download/terra-media.zip) e
   copie a pasta `terra_media` para `%APPDATA%\Bay 12 Games\Dwarf Fortress\mods\`. No modo portátil, use a pasta
   `mods` dentro da pasta do jogo.
3. Abra o DF e clique em **Jogar: sozinho ou em rede** na tela de título.

O passo a passo completo, com atualização, desinstalação e tradução, está em
[Instalar](https://yangteixeira.github.io/df-lotf/instalar.html).

## Primeira partida
Título → **Jogar: sozinho ou em rede** → **Jogar sozinho (offline)** → regras → clique no brasão do reino →
**Iniciar partida**. O mod faz o resto. Guia completo em
[Como jogar](https://yangteixeira.github.io/df-lotf/como-jogar.html); para jogar com amigos, veja
[Multiplayer](https://yangteixeira.github.io/df-lotf/multiplayer.html).

## Problemas
Veja [Ajuda](https://yangteixeira.github.io/df-lotf/ajuda.html) e as limitações conhecidas. Para relatar um
problema, abra uma [issue](https://github.com/YanGTeixeira/df-lotf/issues) com as versões do DF, do DFHack e do
mod, e as mensagens do console do DFHack.

## Desenvolvimento
A documentação técnica (módulos, decisões, roadmap, testes) fica em [`docs/`](docs/README.md). Para montar o
pacote de lançamento, rode `ferramentas/empacotar.sh`. O site é gerado por `ferramentas/gerar_site.py` a partir de
`site/`.

## Licença e créditos
Código e arte do mod: [MIT](LICENSE), © 2026 Yan Guilherme Teixeira.

Projeto de fã, sem fins lucrativos. Não é afiliado à Tolkien Estate, à Middle-earth Enterprises nem à Bay 12
Games. Os nomes e lugares da obra de J.R.R. Tolkien pertencem aos seus donos. O mapa, os brasões e os sprites do
mod são originais, gerados por código, e o mod não usa nenhum mapa ou arte oficial. Dwarf Fortress é da Bay 12
Games / Kitfox Games, e o DFHack é da equipe do DFHack.
