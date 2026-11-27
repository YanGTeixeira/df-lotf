#!/usr/bin/env python3
"""Jogador falso para testar a sala multiplayer do mod sem um segundo Dwarf Fortress.

Conecta ao host, entra na sala, escolhe um reino, marca pronto e envia o relógio
a cada segundo, imprimindo tudo o que o servidor manda.

Exemplo (do WSL, com o host no Windows):
    python3 ferramentas/jogador_falso.py --host 172.30.128.1 --mundo "SEED:17x17" \
        --nome Bruno --reino gondor --pronto --dia-offset 0 --duracao 60

Comandos digitados no terminal enquanto roda (modo --interativo):
    reino <id> | pronto | nao_pronto | iniciar | msg <texto> | dias <n> | sair
"""
import argparse
import json
import select
import socket
import sys
import time

VERSAO_PROTOCOLO = 1
TICKS_POR_DIA = 1200


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--host', required=True)
    ap.add_argument('--porta', type=int, default=27016)
    ap.add_argument('--mundo', required=True, help='mundo_id do host (seed:LxA)')
    ap.add_argument('--versao-mod', default='0.3.0')
    ap.add_argument('--nome', default='Falso')
    ap.add_argument('--token')
    ap.add_argument('--reino')
    ap.add_argument('--pronto', action='store_true')
    ap.add_argument('--tick-base', type=int, help='tick absoluto inicial (padrão: o do host)')
    ap.add_argument('--dia-offset', type=float, default=0.0, help='dias à frente/atrás do tick base')
    ap.add_argument('--duracao', type=float, default=30.0)
    ap.add_argument('--interativo', action='store_true')
    a = ap.parse_args()

    s = socket.create_connection((a.host, a.porta), timeout=5)
    s.setblocking(False)
    buf = b''
    seq = 0
    estado = {'tick': None, 'dias': a.dia_offset}

    def enviar(tipo, dados):
        nonlocal seq
        seq += 1
        linha = json.dumps({'v': VERSAO_PROTOCOLO, 'tipo': tipo, 'seq': seq, 'dados': dados},
                           ensure_ascii=False) + '\n'
        s.sendall(linha.encode('utf-8'))
        print(f'>> {tipo} {json.dumps(dados, ensure_ascii=False)}', flush=True)

    ola = {'nome': a.nome, 'versao_mod': a.versao_mod, 'mundo_id': a.mundo,
           'fortaleza': {'site_id': -1, 'nome': 'Fortaleza falsa', 'raca': 'HUMAN'}}
    if a.token:
        ola['token'] = a.token
    enviar('ola', ola)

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
            while b'\n' in buf:
                linha, buf = buf.split(b'\n', 1)
                msg = json.loads(linha.decode('utf-8'))
                tipo, d = msg['tipo'], msg['dados']
                if tipo == 'sala':
                    js = [(j['nome'], j.get('reino'), 'on' if j['conectado'] else 'off',
                           'pronto' if j.get('pronto') else '') for j in d['jogadores']]
                    print(f'<< sala fase={d["fase"]} jogadores={js} ia={d.get("reinos_ia")}', flush=True)
                    if estado['tick'] is None and a.tick_base is None:
                        ticks = [j['tick'] for j in d['jogadores'] if j.get('tick') is not None]
                        if ticks:
                            estado['tick'] = min(ticks)
                elif tipo == 'sincronia':
                    if not getattr(main, '_ult_sinc', None) == d:
                        print(f'<< sincronia {d}', flush=True)
                        main._ult_sinc = d
                else:
                    print(f'<< {tipo} {json.dumps(d, ensure_ascii=False)}', flush=True)
                if tipo == 'bem_vindo':
                    print(f'   token={d["token"]}', flush=True)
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
            elif cmd[0] == 'dias':
                estado['dias'] = float(cmd[1])
            elif cmd[0] == 'sair':
                enviar('sair', {})
                return 0
        if a.pronto and reino_enviado and not pronto_enviado and time.time() - inicio > 1.5:
            enviar('pronto', {'valor': True})
            pronto_enviado = True
        if time.time() - ultimo_relogio >= 1.0:
            ultimo_relogio = time.time()
            base = a.tick_base if a.tick_base is not None else (estado['tick'] or 0)
            tick = int(base + estado['dias'] * TICKS_POR_DIA)
            s.sendall((json.dumps({'v': 1, 'tipo': 'relogio', 'seq': 0,
                                   'dados': {'tick': tick, 'pausado': False}}) + '\n').encode())
    print('fim do tempo', flush=True)
    return 0


if __name__ == '__main__':
    sys.exit(main())
