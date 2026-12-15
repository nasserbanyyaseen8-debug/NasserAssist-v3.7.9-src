#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
parse_metadata.py — 解析 gameplay_metadata.txt (ObjC runtime dump) 并生成偏移头文件/摘要。

用法:
    python3 parse_metadata.py gameplay_metadata.txt -o offsets.h -j meta.json

说明:
    dump 中的 ivar 偏移带 class-dump 风格高位标记(0x8000003f8 / 0x400000460 ...)。
    真实偏移 = value & 0x0FFFFFFF。
"""
import argparse
import json
import re

MASK = 0x0FFFFFFF
RE_CLASS = re.compile(r'^=====\s+(\S+)\s+super=(\S+)\s+addr=(0x[0-9a-f]+)\s+=====')
RE_IVAR = re.compile(r'^(0x[0-9a-fA-F]+)\s+(\S+)\s*:\s*(.*)$')
RE_METHOD = re.compile(r'^(0x[0-9a-fA-F]+)\s+(.+)$')


def parse(path):
    classes, cur, mode = {}, None, None
    with open(path, 'r', encoding='utf-8', errors='replace') as fh:
        for raw in fh:
            line = raw.rstrip('\r\n')
            m = RE_CLASS.match(line.strip())
            if m:
                cur = m.group(1)
                classes[cur] = {
                    'super': m.group(2),
                    'address': m.group(3),
                    'ivars': [],
                    'methods': [],
                }
                mode = 'ivars'
                continue
            if cur is None:
                continue
            s = line.strip()
            if s == 'IVARS':
                mode = 'ivars'
                continue
            if s == 'METHODS':
                mode = 'methods'
                continue
            if not s:
                continue
            if mode == 'ivars':
                iv = RE_IVAR.match(s)
                if iv:
                    classes[cur]['ivars'].append({
                        'raw_offset': iv.group(1),
                        'offset': int(iv.group(1), 16) & MASK,
                        'name': iv.group(2),
                        'type': iv.group(3),
                    })
            else:
                mt = RE_METHOD.match(s)
                if mt:
                    body = mt.group(2)
                    classes[cur]['methods'].append({
                        'address': mt.group(1),
                        'selector': body.split(' ')[0],
                        'encoding': body[len(body.split(' ')[0]) + 1:],
                    })
    return classes


def emit_header(classes, out):
    lines = [
        '// 自动生成: parse_metadata.py  (offset = raw & 0x0FFFFFFF)',
        '#ifndef GAMEPLAY_OFFSETS_H',
        '#define GAMEPLAY_OFFSETS_H',
        '',
        '// 只导出本项目需要的热点 ivar;完整表见 meta.json',
    ]
    wanted = {
        'GameManager': ['mTable', 'mVisualCue', 'mVisualCueBallControl', 'mStateManager',
                        'mGameHUD', 'mStartAim', 'mAimEventQueue', 'mGameMode',
                        'mHideGuidelinesMode', '_aimAngleBackup', 'mPlayer', 'mOpponent'],
        'Table': ['mBalls', 'mBallsPotted', '_tablePockets', '_tableCushions',
                  'mVisualTableOrigin', 'mTableCollisionBounds', 'mTableProperties',
                  'mBallProperties', '_frictionProperties'],
        'Ball': ['_physicsProperties', 'classification', 'state', 'number', 'visualBall'],
        'VisualCue': ['mTable', 'mVisualGuide', 'mPower', 'mControlMode',
                      '_aimEnabled', 'mPowerSliderVisible'],
        'VisualCueBallControl': ['mTable', 'mBall', 'mEnabled', 'mInputActive'],
        'TablePocket': ['_cushionIndexVector'],
        'TableCushion': ['_cushionSide', '_cushionLines', '_cushionActive'],
    }
    for cls, names in wanted.items():
        if cls not in classes:
            continue
        lines.append('')
        lines.append('// ---- %s : %s ----' % (cls, classes[cls]['super']))
        for iv in classes[cls]['ivars']:
            if iv['name'] in names:
                lines.append('#define %s_%s 0x%03XULL  // %s'
                             % (cls, iv['name'].lstrip('_'), iv['offset'], iv['type'][:60]))
    lines += ['', '#endif', '']
    with open(out, 'w', encoding='utf-8') as fh:
        fh.write('\n'.join(lines))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('input')
    ap.add_argument('-o', '--header', default='offsets.h')
    ap.add_argument('-j', '--json', default='meta.json')
    args = ap.parse_args()
    classes = parse(args.input)
    with open(args.json, 'w', encoding='utf-8') as fh:
        json.dump(classes, fh, indent=1, ensure_ascii=False)
    emit_header(classes, args.header)
    print('类数量: %d' % len(classes))
    for name, c in sorted(classes.items(), key=lambda kv: -len(kv[1]['methods'])):
        print('  %-22s super=%-12s ivars=%3d methods=%3d'
              % (name, c['super'], len(c['ivars']), len(c['methods'])))


if __name__ == '__main__':
    main()
