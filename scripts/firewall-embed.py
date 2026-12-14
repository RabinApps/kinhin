#!/usr/bin/env python3
# Regenerates Sources/KinhinKit/Runtimes/GuestFirewall/GuestFirewallSources.swift from firewall/.
# GuestFirewallTests fails when the two drift, so run this after any change there.
import os
import subprocess
root = 'firewall'
files = ['Dockerfile', 'go.mod', 'go.sum', 'main.go']
def ident(name):
    parts = name.replace('.', '_').split('_')
    return parts[0].lower() + ''.join(p[:1].upper() + p[1:] for p in parts[1:])
out = [
    '// Generated from firewall/ by scripts/firewall-embed.py. Do not edit by hand:',
    '// GuestFirewallTests fails when this file and the sources differ.',
    '',
    'enum GuestFirewallSources {',
    '    /// File text by its name under firewall/.',
    '    static let files: [String: String] = [',
]
out += [f'        "{name}": {ident(name)},' for name in files]
out += ['    ]', '']
for name in files:
    text = open(os.path.join(root, name)).read()
    if text.endswith('\n'):
        text = text[:-1]
    assert '"""#' not in text, name
    out += [f'    private static let {ident(name)} = #"""', text, '"""#', '']
out += ['}']
target = 'Sources/KinhinKit/Runtimes/GuestFirewall/GuestFirewallSources.swift'
open(target, 'w').write('\n'.join(out) + '\n')
# The repo lints with swift-format --strict, so the generated file is formatted the same way.
subprocess.run(['swift', 'format', 'format', '-i', target], check=True)
print(len(files), 'firewall sources embedded')
