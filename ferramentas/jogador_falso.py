#!/usr/bin/env python3
"""Jogador falso para testar a sala multiplayer do mod sem um segundo Dwarf Fortress.

Conecta ao host, entra na sala, escolhe um reino, marca pronto e envia o relógio
a cada segundo, imprimindo tudo o que o servidor manda.

Exemplo (do WSL, com o host no Windows):
    python3 ferramentas/jogador_falso.py --host 172.30.128.1 --mundo "SEED:17x17" \
        --nome Bruno --reino gondor --pronto --dia-offset 0 --duracao 60

Baixar o mundo da sala (testa a transferência): --baixar-mundo /tmp/pasta
Simular um jogador ainda na tela de título (sem data): --sem-tick
Jogar de verdade (a data anda sozinha, como um DF despausado): --ticks-por-segundo 100
Diplomacia/comércio: --roteiro "5:propor:{\"para\":\"erebor\",\"tipo\":\"paz\"};20:dias:-30"
    (segundos:tipo:json; o tipo especial "dias" muda o deslocamento da data), --aceitar-propostas
    (aceita tudo que chegar; numa troca, fabrica a carga pedida) e --mercado (publica mercadorias falsas).
    Eventos (caravanas) recebidos são confirmados automaticamente.

Pela internet (v0.16): --codigo TM-XXXX-XXXX-X no lugar de --host/--porta (decodifica o convite); --geracao N
    (geração da sala que este jogador conhece; migração de host). Ações que mudam a partida levam o número
    crescente "acao" sozinhas (--acao-inicial para continuar a numeração depois de reconectar).

Comandos digitados no terminal enquanto roda (modo --interativo):
    reino <id> | pronto | nao_pronto | iniciar | msg <texto> | dias <n> | embarcar | sair
"""
import argparse
import hashlib
import json
import os
import select
import socket
import sys
import time

VERSAO_PROTOCOLO = 1
TICKS_POR_DIA = 1200
# v0.16: mesmo alfabeto e conferência de convite.lua
ALFA = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'
TUNEIS = ['bore.pub']
ACOES_UNICAS = {'propor', 'responder_proposta', 'cancelar_proposta', 'enviar_caravana', 'declarar_guerra',
                'romper_tratado', 'cancelar_acordo', 'formar_exercito', 'pesquisar', 'especializar', 'ocupar',
                'recuar_exercito', 'reconstruir', 'saque_entregue', 'acordo_falhou'}


def decodificar_convite(codigo):
    c = ''.join(ch for ch in codigo.upper() if ch not in ' -_')
    if c.startswith('TM'):
        c = c[2:]
    simbolos = [ALFA.index(ch) for ch in c]
    conf = simbolos.pop()
    if sum((i + 1) * (v + 1) for i, v in enumerate(simbolos)) % len(ALFA) != conf:
        raise ValueError('conferência do código não bate')
    n = 0
    for v in simbolos:
        n = n * len(ALFA) + v
    if n % 2 == 1:
        n //= 2
        return TUNEIS[n // 65536 - 1], n % 65536
    n //= 2
    porta, n = n % 65536, n // 65536
    return '.'.join(str((n >> s) & 255) for s in (24, 16, 8, 0)), porta


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--host')
    ap.add_argument('--codigo', help='código de convite (v0.16) no lugar de --host/--porta')
    ap.add_argument('--geracao', type=int, help='geração da sala que este jogador conhece (migração)')
    ap.add_argument('--acao-inicial', type=int, default=0)
    ap.add_argument('--porta', type=int, default=27016)
    ap.add_argument('--mundo', help='mundo_id da fortaleza (seed:LxA); vazio = ainda na tela de título')
    ap.add_argument('--baixar-mundo', metavar='PASTA', help='baixa o mundo da sala para esta pasta')
    ap.add_argument('--sem-tick', action='store_true', help='não envia data (como quem ainda não embarcou)')
    ap.add_argument('--embarcar-apos', type=float, help='com --sem-tick: começa a enviar a data após N segundos')
    ap.add_argument('--roteiro', default='', help='ações: "seg:tipo:json;seg:tipo:json"')
    ap.add_argument('--aceitar-propostas', action='store_true')
    ap.add_argument('--mercado', action='store_true')
    ap.add_argument('--janela', type=int, default=4, help='pedidos de trechos em voo')
    ap.add_argument('--versao-mod', default='0.16.0')
    ap.add_argument('--nome', default='Falso')
    ap.add_argument('--token')
    ap.add_argument('--reino')
    ap.add_argument('--pronto', action='store_true')
    ap.add_argument('--tick-base', type=int, help='tick absoluto inicial (padrão: o do host)')
    ap.add_argument('--dia-offset', type=float, default=0.0, help='dias à frente/atrás do tick base')
    ap.add_argument('--ticks-por-segundo', type=float, default=0.0,
                    help='avança a própria data sozinho (o DF roda ~100 ticks/s); 0 = data parada')
    ap.add_argument('--duracao', type=float, default=30.0)
    ap.add_argument('--interativo', action='store_true')
    a = ap.parse_args()

    if a.codigo:
        a.host, a.porta = decodificar_convite(a.codigo)
        print(f'** convite {a.codigo} -> {a.host}:{a.porta}', flush=True)
    if not a.host:
        ap.error('--host ou --codigo')
    s = socket.create_connection((a.host, a.porta), timeout=5)
    s.setblocking(False)
    buf = b''
    seq = 0
    estado = {'tick': None, 'dias': a.dia_offset, 'com_tick': not a.sem_tick}
    dl = {'versao': None, 'm': None, 'fila': [], 'voo': [], 'parte': None, 'blob_falta': None,
          'recebidos': 0, 'inicio': None, 'pronto': False}

    acao = {'n': a.acao_inicial}

    def enviar(tipo, dados):
        nonlocal seq
        seq += 1
        if tipo in ACOES_UNICAS and isinstance(dados, dict) and 'acao' not in dados:
            acao['n'] += 1
            dados = dict(dados, acao=acao['n'])
        linha = json.dumps({'v': VERSAO_PROTOCOLO, 'tipo': tipo, 'seq': seq, 'dados': dados},
                           ensure_ascii=False) + '\n'
        s.sendall(linha.encode('utf-8'))
        if tipo != 'pedir_parte':
            print(f'>> {tipo} {json.dumps(dados, ensure_ascii=False)}', flush=True)

    def pedir_partes():
        while dl['fila'] and len(dl['voo']) < a.janela:
            p = dl['fila'].pop(0)
            dl['voo'].append(p)
            enviar('pedir_parte', {'arquivo': p[0], 'offset': p[1], 'versao': dl['versao']})

    def tratar_blob(bytes_):
        d = dl['parte']
        dl['parte'] = None
        esperado = dl['voo'].pop(0)
        assert (d['arquivo'], d['offset']) == esperado, f'fora de ordem: {d} {esperado}'
        arq = dl['m']['arquivos'][d['arquivo'] - 1]
        caminho = os.path.join(a.baixar_mundo, dl['m']['pasta'], arq['nome'])
        with open(caminho, 'wb' if d['offset'] == 0 else 'ab') as f:
            f.write(bytes_)
        dl['recebidos'] += len(bytes_)
        if not dl['fila'] and not dl['voo']:
            seg = time.time() - dl['inicio']
            print(f'** mundo baixado: {dl["recebidos"]} bytes em {seg:.1f} s '
                  f'({dl["recebidos"] / 1048576 / max(seg, 0.001):.2f} MB/s)', flush=True)
            h = hashlib.md5()
            for arq in dl['m']['arquivos']:
                with open(os.path.join(a.baixar_mundo, dl['m']['pasta'], arq['nome']), 'rb') as f:
                    h.update(arq['nome'].encode() + f.read())
            print(f'** md5 do mundo: {h.hexdigest()}', flush=True)
            enviar('estado_mundo', {'estado': 'ok', 'progresso': 1})
            dl['pronto'] = True
        else:
            pedir_partes()

    ola = {'nome': a.nome, 'versao_mod': a.versao_mod}
    if a.mundo:
        ola['mundo_id'] = a.mundo
        ola['fortaleza'] = {'site_id': -1, 'nome': 'Fortaleza falsa', 'raca': 'HUMAN'}
    if a.token:
        ola['token'] = a.token
    if a.geracao is not None:
        ola['geracao'] = a.geracao
    enviar('ola', ola)

    roteiro = []
    for passo in filter(None, a.roteiro.split(';')):
        seg, tipo, dados = passo.split(':', 2)
        roteiro.append((float(seg), tipo, json.loads(dados)))
    respondidas = set()
    meu = {'reino': a.reino}

    def item_falso(chave):
        tipo, subtipo, material = chave.split(':', 2)
        return {'chave': chave, 'tipo': tipo, 'subtipo': subtipo or None, 'material': material, 'pilha': 1,
                'qualidade': 0, 'valor': 10, 'nome': 'item falso ' + chave}

    inicio = time.time()
    ultimo_relogio = 0.0
    reino_enviado = pronto_enviado = False
    while time.time() - inicio < a.duracao:
        leitura = [s] + ([sys.stdin] if a.interativo else [])
        prontos, _, _ = select.select(leitura, [], [], 0.2)
        if s in prontos:
            dados = s.recv(65536)
            if not dados:
                print('!! conexão encerrada pelo servidor', flush=True)
                return 1
            buf += dados
            while True:
                if dl['blob_falta'] is not None:
                    if len(buf) < dl['blob_falta']:
                        break
                    blob, buf = buf[:dl['blob_falta']], buf[dl['blob_falta']:]
                    dl['blob_falta'] = None
                    tratar_blob(blob)
                    continue
                if b'\n' not in buf:
                    break
                linha, buf = buf.split(b'\n', 1)
                if linha.startswith(b'#BIN '):
                    dl['blob_falta'] = int(linha[5:])
                    continue
                msg = json.loads(linha.decode('utf-8'))
                tipo, d = msg['tipo'], msg['dados']
                if tipo == 'sala':
                    js = [(j['nome'], j.get('reino'), 'on' if j['conectado'] else 'off',
                           'pronto' if j.get('pronto') else '', j.get('mundo_estado')) for j in d['jogadores']]
                    print(f'<< sala fase={d["fase"]} jogadores={js} ia={d.get("reinos_ia")} '
                          f'mundo={d.get("mundo")}', flush=True)
                    dip = d.get('diplomacia') or {}
                    if a.aceitar_propostas:
                        for p in dip.get('propostas', []):
                            if p['para'] == meu['reino'] and p['id'] not in respondidas:
                                respondidas.add(p['id'])
                                carga = None
                                if p['tipo'] == 'troca':
                                    carga = [item_falso(l['chave']) for l in p['pedido'] for _ in range(l['quantidade'])]
                                enviar('responder_proposta', {'id': p['id'], 'aceitar': True, 'itens': carga})
                    m = d.get('mundo')
                    if a.baixar_mundo and m and m['versao'] != dl['versao']:
                        dl['versao'] = m['versao']
                        enviar('pedir_manifesto', {})
                    if a.tick_base is None:
                        # data base = a do jogador mais lento entre os outros (vale até começar a enviar a própria)
                        ticks = [j['tick'] for j in d['jogadores']
                                 if j.get('tick') is not None and j['nome'] != a.nome]
                        if ticks and (estado['tick'] is None or not estado.get('base_fixa')):
                            estado['tick'] = min(ticks)
                elif tipo == 'sincronia':
                    if not getattr(main, '_ult_sinc', None) == d:
                        print(f'<< sincronia {d}', flush=True)
                        main._ult_sinc = d
                elif tipo == 'eventos':
                    for ev in d['lista']:
                        print(f'** evento {ev["id"]} {ev["tipo"]} de {ev.get("de")}: {len(ev.get("itens", []))} itens '
                              f'{sorted(set(i["chave"] for i in ev.get("itens", [])))}', flush=True)
                        enviar('evento_ok', {'id': ev['id']})
                elif tipo == 'manifesto':
                    print(f'<< manifesto {d["pasta"]}: {len(d["arquivos"])} arquivos, {d["total"]} bytes', flush=True)
                    dl['m'] = d
                    os.makedirs(os.path.join(a.baixar_mundo, d['pasta']), exist_ok=True)
                    dl['fila'] = []
                    for i, arq in enumerate(d['arquivos'], 1):
                        off = 0
                        while True:
                            dl['fila'].append((i, off))
                            off += 32 * 1024
                            if off >= arq['tamanho']:
                                break
                    dl['inicio'] = time.time()
                    enviar('estado_mundo', {'estado': 'baixando', 'progresso': 0})
                    pedir_partes()
                elif tipo == 'mundo_parte':
                    dl['parte'] = d
                elif tipo == 'copia_sala':
                    print(f'<< copia_sala geracao={d.get("geracao")} fase={d.get("fase")} '
                          f'{len(json.dumps(d))} bytes; tokens no texto: {"token" in json.dumps([j.get("token") for j in d.get("jogadores", [])])}',
                          flush=True)
                else:
                    print(f'<< {tipo} {json.dumps(d, ensure_ascii=False)}', flush=True)
                if tipo == 'bem_vindo':
                    print(f'   token={d["token"]} geracao={d["sala"].get("geracao")} ultima_acao={d.get("ultima_acao")}', flush=True)
                    acao['n'] = max(acao['n'], d.get('ultima_acao') or 0)
                    if a.reino and not reino_enviado:
                        enviar('escolher_reino', {'reino': a.reino})
                        reino_enviado = True
        if a.interativo and sys.stdin in prontos:
            cmd = sys.stdin.readline().strip().split(' ', 1)
            if cmd[0] == 'reino':
                enviar('escolher_reino', {'reino': cmd[1]})
            elif cmd[0] == 'pronto':
                enviar('pronto', {'valor': True})
            elif cmd[0] == 'nao_pronto':
                enviar('pronto', {'valor': False})
            elif cmd[0] == 'iniciar':
                enviar('iniciar', {})
            elif cmd[0] == 'msg':
                enviar('conversa', {'texto': cmd[1]})
            elif cmd[0] == 'embarcar':
                estado['com_tick'] = True
            elif cmd[0] == 'dias':
                estado['dias'] = float(cmd[1])
            elif cmd[0] == 'sair':
                enviar('sair', {})
                return 0
        if a.pronto and reino_enviado and not pronto_enviado and time.time() - inicio > 1.5:
            enviar('pronto', {'valor': True})
            pronto_enviado = True
        while roteiro and time.time() - inicio >= roteiro[0][0]:
            _, tipo_r, dados_r = roteiro.pop(0)
            if tipo_r == 'dias':
                estado['dias'] = float(dados_r)
                print(f'** dias = {dados_r}', flush=True)
            else:
                enviar(tipo_r, dados_r)
        if a.mercado and not estado.get('mercado_enviado') and estado['com_tick'] and time.time() - inicio > 2:
            estado['mercado_enviado'] = True
            enviar('mercado', {'grupos': [
                {'chave': 'BAR::INORGANIC:IRON', 'nome': 'barra de ferro', 'quantidade': 20, 'valor': 200},
                {'chave': 'WOOD::PLANT:OAK:WOOD', 'nome': 'tora de carvalho', 'quantidade': 30, 'valor': 60}]})
        if a.embarcar_apos is not None and not estado['com_tick'] and time.time() - inicio > a.embarcar_apos:
            estado['com_tick'] = True
            print('** embarcou (enviando data)', flush=True)
        if estado['com_tick'] and time.time() - estado.get('ultimo_censo', 0) >= 10.0:
            # censo falso (a sala usa para o placar e o histórico): 7 anões, estoque e riqueza de um embarque
            estado['ultimo_censo'] = time.time()
            enviar('censo', {'populacao': {'total': 7, 'trabalhadores': 3, 'mineiros': 2, 'metalurgicos': 1,
                                           'artesaos': 1, 'soldados': 0},
                             'recursos': {'alimentos': 60, 'bebida': 80, 'madeira': 20, 'ferro': 20},
                             'indices': {'militar': 3, 'economia': 30}, 'riqueza': 7000,
                             'abastecimento_dias': 60})
        if time.time() - ultimo_relogio >= 1.0:
            ultimo_relogio = time.time()
            base = a.tick_base if a.tick_base is not None else (estado['tick'] or 0)
            rel = {'pausado': False}
            if estado['com_tick']:
                estado['base_fixa'] = True
                if 'inicio_tick' not in estado:
                    estado['inicio_tick'] = time.time()
                andou = (time.time() - estado['inicio_tick']) * a.ticks_por_segundo
                rel['tick'] = int(base + estado['dias'] * TICKS_POR_DIA + andou)
                if a.mundo:
                    rel['mundo_id'] = a.mundo
            s.sendall((json.dumps({'v': 1, 'tipo': 'relogio', 'seq': 0, 'dados': rel}) + '\n').encode())
            if dl['m'] and not dl['pronto']:
                enviar('estado_mundo', {'estado': 'baixando', 'progresso': dl['recebidos'] / max(1, dl['m']['total'])})
    print('fim do tempo', flush=True)
    return 0


if __name__ == '__main__':
    sys.exit(main())
