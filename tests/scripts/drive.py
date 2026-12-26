#!/usr/bin/env python3
"""Roda um script interativo num pseudo-terminal e responde às perguntas.

Uso: drive.py [--timeout segundos] <transcrição> <script> ['texto esperado=>teclas' ...]

As teclas aceitam escapes: \\r (Enter), \\x1b[A (cima), \\x1b[B (baixo).
Devolve o código de saída do script, 124 se uma espera estourou o tempo e
125 se o script saiu com 0 sem fazer todas as perguntas.
Sem argumentos, confere a si mesmo contra um script de brinquedo.
"""
import argparse
import os
import pty
import re
import select
import signal
import sys
import tempfile
import time

ANSI = re.compile(r'\x1b(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07]*\x07|[()][A-Z0-9]|[=>])')


def clean(raw):
    """Tira cor e deixa de cada linha só o último quadro do spinner."""
    lines = ANSI.sub('', raw.decode('utf-8', 'replace')).split('\n')
    return '\n'.join(line.rstrip('\r').split('\r')[-1] for line in lines)


def drive(script, steps, timeout):
    """Devolve (código de saída, transcrição limpa, motivo da falha ou '')."""
    pid, terminal = pty.fork()
    if pid == 0:
        os.execvp('bash', ['bash', script])

    raw = b''
    position = 0
    waiting = list(steps)
    deadline = time.monotonic() + timeout

    while True:
        ready, _, _ = select.select([terminal], [], [], max(0, deadline - time.monotonic()))
        if not ready:
            os.kill(pid, signal.SIGKILL)
            os.waitpid(pid, 0)
            target = waiting[0][0] if waiting else 'fim do script'
            return 124, clean(raw), f'{timeout}s sem chegar em: {target}'

        # No Linux o fim do pseudo-terminal chega como erro de leitura, não como vazio.
        try:
            chunk = os.read(terminal, 65536)
        except OSError:
            chunk = b''
        if not chunk:
            break
        raw += chunk

        while waiting:
            expected, keys = waiting[0]
            found = raw.find(expected.encode(), position)
            if found < 0:
                break
            position = found + len(expected.encode())
            waiting.pop(0)
            deadline = time.monotonic() + timeout
            try:
                os.write(terminal, keys)
            except OSError:
                break

    code = os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1])
    if waiting:
        return code or 125, clean(raw), f'o script saiu com {code} sem chegar em: {waiting[0][0]}'
    return code, clean(raw), ''


def parse_step(text):
    expected, separator, keys = text.partition('=>')
    if not separator or not expected:
        raise argparse.ArgumentTypeError(f'esperava "texto=>teclas", veio: {text}')
    return expected, keys.encode('latin-1', 'backslashreplace').decode('unicode_escape').encode('latin-1')


def self_check():
    toy = r'''
read -rsn1 key </dev/tty; read -rsn1 -t 1 a </dev/tty; read -rsn1 -t 1 b </dev/tty
[[ "$key$a$b" == $'\x1b[B' ]] && echo "› Dois"
read -rp "Nome: " name </dev/tty
printf 'girando\r\033[2K\033[0;32mola %s\033[0m\n' "$name"
exit 3
'''
    with tempfile.NamedTemporaryFile('w', suffix='.sh') as script:
        script.write('echo "› Um"\n' + toy)
        script.flush()
        steps = [parse_step(step) for step in (r'› Um=>\x1b[B', '› Dois=>', r'Nome: =>ana\r')]
        code, transcript, problem = drive(script.name, steps, 10)
        assert (code, problem) == (3, ''), (code, problem, transcript)
        assert '\nola ana\n' in transcript, transcript

        code, _, problem = drive(script.name, steps[:1], 2)
        assert code == 124, (code, problem)

        code, _, problem = drive(script.name, steps + [parse_step('nunca=>')], 10)
        assert code == 3 and 'nunca' in problem, (code, problem)
    print('drive.py: ok')


def main():
    if len(sys.argv) == 1:
        self_check()
        return 0

    parser = argparse.ArgumentParser()
    parser.add_argument('--timeout', type=int, default=1200)
    parser.add_argument('transcript')
    parser.add_argument('script')
    parser.add_argument('steps', nargs='*', type=parse_step)
    arguments = parser.parse_args()

    code, transcript, problem = drive(arguments.script, arguments.steps, arguments.timeout)
    with open(arguments.transcript, 'w', encoding='utf-8') as output:
        output.write(transcript)
    if problem:
        print(f'driver: {problem}')
    print(f'driver: código de saída {code}')
    return code


if __name__ == '__main__':
    sys.exit(main())
