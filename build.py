"""Build exact-host DNS sinkhole entries from AdAway."""
import re
import sys
from pathlib import Path

LABEL = re.compile(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?')
CREDIT = """AdAway default blocklist, Kicelo, Dominik Schuermann and contributors
https://github.com/AdAway/adaway.github.io/commits/master
https://creativecommons.org/licenses/by/3.0/
Changes: normalized, filtered, deduplicated, extended, mapped to IPv4 and IPv6 sink addresses."""
PROTECTED = {'github.com', 'githubusercontent.com', 'adaway.org', 'example.org', 'lan', 'local', 'home.arpa'}

def domain(s):
    s = s.lower().removesuffix('.')
    parts = s.split('.')
    if len(s)>253 or len(parts)<2 or parts[-1].isdigit() or not all(map(LABEL.fullmatch, parts)):
        raise ValueError(f'Invalid hostname {s[:80]!r}')
    return s

def lines(data):
    for line in data.splitlines():
        line = line.partition('#')[0].strip()
        if line:
            yield line

def compile_names(data, allow='', deny=''):
    names = set()
    for line in lines(data):
        ip, *hosts = line.split()
        if ip not in ('127.0.0.1','0.0.0.0','::1','::') or not hosts:
            raise ValueError('Unexpected hosts format')
        names.update(domain(h) for h in hosts if h.lower() != 'localhost')
    names.update(map(domain, lines(deny)))
    safe = PROTECTED.union(map(domain, lines(allow)))
    return sorted(n for n in names if not any(n == d or n.endswith('.'+d) for d in safe))

def render(names):
    return ''.join(f'0.0.0.0 {n}\n:: {n}\n' for n in names)

if __name__ == '__main__':
    src = Path(sys.argv[1])
    if not 10000 <= src.stat().st_size <= 3000000:
        raise ValueError('Source size outside limits')
    names = compile_names(src.read_text(encoding='utf-8-sig'), Path('allow.txt').read_text(), Path('deny.txt').read_text())
    if not 1000 <= len(names) <= 20000:
        raise ValueError(f'Unexpected domain count {len(names)}')
    body = render(names)
    if len(body)>2000000:
        raise ValueError('Output too large')
    Path('ads.hosts').write_text(body)
    Path('NOTICE.txt').write_text(CREDIT + f'\n{len(names)} hosts\n')
    print(len(names), 'hosts,', len(body), 'bytes')
