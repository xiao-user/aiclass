"""Import the app's licensed Central subset as a Flutter icon font.

Usage: python import_central_icons.py --license-file /path/to/local.env
Install tools/icons/requirements.txt in a separate virtual environment first.
Credentials are only sent to Central's official license validation endpoint.
"""
import argparse
import base64
import hashlib
import html
import io
import json
import os
from pathlib import Path
import re
import tarfile
import urllib.error
import urllib.request

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import SVGPath
from picosvg.svg import SVG

ROOT = Path(__file__).resolve().parents[2]
PACKAGE = '@central-icons-react/round-outlined-radius-3-stroke-2'
FILLED_PACKAGE = '@central-icons-react/round-filled-radius-3-stroke-2'
FILLED_KEYS = frozenset('learn mistakes review me camera gallery handwrite done success hint alert info help trophy ai timer knowledge textbook diagnosis play playCircle thinking practice challenge route growth award family calendar bookmark rest gateway settings shuffle verified box search edit pin log questionBank'.split())
VERSION = '1.2.13'
FAMILY = 'CentralIcons'
UPM = 1024


def request_json(url, **kwargs):
    return json.load(urllib.request.urlopen(urllib.request.Request(url, **kwargs), timeout=30))


def read_key(path):
    if path:
        for line in Path(path).read_text().splitlines():
            if line.strip().startswith('CENTRAL_LICENSE_KEY='):
                return line.split('=', 1)[1].strip().strip('\"\'')
    return os.environ.get('CENTRAL_LICENSE_KEY', '')


def svg_from_module(module, symbol, package):
    marker = f'maskId:"{package.split("/")[1]}-{symbol}"'
    if marker not in module:
        raise ValueError(f'Unknown official module format: {symbol}')
    geometry = module.split(marker, 1)[1]
    if 'renderShapes:' in geometry or 'clipPath:' in geometry:
        raise ValueError(f'Unsupported clip geometry: {symbol}')
    attr_names = {'strokeWidth':'stroke-width', 'strokeLinecap':'stroke-linecap',
                  'strokeLinejoin':'stroke-linejoin', 'fillRule':'fill-rule',
                  'clipRule':'clip-rule', 'strokeDasharray':'stroke-dasharray',
                  'strokeDashoffset':'stroke-dashoffset'}
    shapes = []
    for kind, attributes in re.findall(r'createElement\("(path|circle|rect|line|polyline|polygon|ellipse)",\{([^{}]*)\}\)', geometry):
        pairs = re.findall(r'(\w+):"([^"\\]*)"', attributes)
        if not pairs:
            raise ValueError(f'Unsupported geometry: {symbol}')
        # Ignore React reconciliation keys; preserve every SVG geometry attribute.
        attrs = ' '.join(f'{attr_names.get(k,k)}="{html.escape(v.replace("currentColor","#000"),quote=True)}"'
                         for k,v in pairs if k != 'key')
        shapes.append(f'<{kind} {attrs}/>')
    if not shapes:
        raise ValueError(f'No geometry: {symbol}')
    return '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none">' + ''.join(shapes) + '</svg>'


def generate(archive, metadata, mapping, filled_archive, filled_metadata):
    glyphs, metrics, cmap, provenance = {}, {}, {}, {}
    order = ['.notdef']
    glyphs['.notdef'] = TTGlyphPen(None).glyph()
    metrics['.notdef'] = (UPM, 0)
    unique = sorted(set(mapping.values()))
    codes = {symbol:0xE000+i for i,symbol in enumerate(unique)}
    with tarfile.open(fileobj=io.BytesIO(archive), mode='r:gz') as tar:
        for symbol in unique:
            module = tar.extractfile(f'package/{symbol}/index.mjs').read()
            svg = svg_from_module(module.decode(), symbol, PACKAGE)
            # Expand official strokes and resolve overlaps/holes before converting curves.
            normalized = SVG.fromstring(svg).topicosvg().tostring()
            pen = TTGlyphPen(None)
            quadratic = Cu2QuPen(pen, max_err=0.5, reverse_direction=True)
            transform = TransformPen(quadratic, (UPM/24,0,0,-UPM/24,0,UPM))
            SVGPath.fromstring(normalized).draw(transform)
            glyph = pen.glyph()
            if glyph.numberOfContours == 0:
                raise ValueError(f'Empty glyph: {symbol}')
            glyphs[symbol] = glyph
            glyph.recalcBounds(glyphs)
            metrics[symbol] = (UPM, glyph.xMin)
            cmap[codes[symbol]] = symbol
            order.append(symbol)
            provenance[symbol] = hashlib.sha256(module).hexdigest()
        license_text = tar.extractfile('package/LICENSE.md').read().decode()
    filled_mapping = {name:symbol for name,symbol in mapping.items() if name in FILLED_KEYS}
    filled_symbols = sorted(set(filled_mapping.values()))
    filled_codes = {symbol:0xE000+len(unique)+i for i,symbol in enumerate(filled_symbols)}
    with tarfile.open(fileobj=io.BytesIO(filled_archive), mode='r:gz') as tar:
        for symbol in filled_symbols:
            module = tar.extractfile(f'package/{symbol}/index.mjs').read()
            svg = svg_from_module(module.decode(), symbol, FILLED_PACKAGE)
            normalized = SVG.fromstring(svg).topicosvg().tostring()
            pen = TTGlyphPen(None)
            transform = TransformPen(Cu2QuPen(pen, max_err=0.5, reverse_direction=True),
                                     (UPM/24,0,0,-UPM/24,0,UPM))
            SVGPath.fromstring(normalized).draw(transform)
            glyph = pen.glyph()
            if glyph.numberOfContours == 0:
                raise ValueError(f'Empty filled glyph: {symbol}')
            glyph_name = 'Filled'+symbol
            glyphs[glyph_name] = glyph
            glyph.recalcBounds(glyphs)
            metrics[glyph_name] = (UPM,glyph.xMin)
            cmap[filled_codes[symbol]] = glyph_name
            order.append(glyph_name)
            provenance[glyph_name] = hashlib.sha256(module).hexdigest()
    font = FontBuilder(UPM, isTTF=True)
    font.setupGlyphOrder(order)
    font.setupCharacterMap(cmap)
    font.setupGlyf(glyphs)
    font.setupHorizontalMetrics(metrics)
    font.setupHorizontalHeader(ascent=UPM, descent=0)
    font.setupNameTable({'familyName':FAMILY, 'styleName':'Regular',
                        'uniqueFontIdentifier':FAMILY+'-'+VERSION,
                        'fullName':FAMILY, 'psName':FAMILY,
                        'version':'Version '+VERSION,
                        'copyright':'Central icon system by iconists; licensed subset.'})
    font.setupOS2(sTypoAscender=UPM, sTypoDescender=0, usWinAscent=UPM, usWinDescent=0)
    font.setupPost()
    font.setupMaxp()
    font.font.recalcTimestamp = False
    font.font['head'].created = font.font['head'].modified = 2082844800
    assets = ROOT/'apps/pad/assets/icons'
    assets.mkdir(exist_ok=True)
    font.save(assets/'central_icons.ttf')
    (assets/'LICENSE.md').write_text(license_text)
    (assets/'manifest.json').write_text(json.dumps({
        'packages':{'outlined':{'name':PACKAGE, 'version':VERSION, 'integrity':metadata['dist']['integrity']},
                    'filled':{'name':FILLED_PACKAGE, 'version':VERSION, 'integrity':filled_metadata['dist']['integrity']}},
        'fontFamily':FAMILY, 'semanticIcons':mapping, 'filledSemanticIcons':filled_mapping,
        'glyphs':{**{s:{'codePoint':codes[s], 'sourceSha256':provenance[s], 'variant':'outlined'} for s in unique},
                  **{'Filled'+s:{'codePoint':filled_codes[s], 'sourceSha256':provenance['Filled'+s], 'variant':'filled'} for s in filled_symbols}}}, indent=2)+'\n')
    lines = ["// Generated by tools/icons/import_central_icons.py. Do not edit glyph codes.",
        "import 'package:flutter/widgets.dart';", '',
        '/// The app semantic icon inventory. All glyphs use Central with radius 3 and stroke 2.',
        'abstract final class AppIcons {']
    for name,symbol in mapping.items():
        lines += [f'  /// Central {symbol}.',
                  f"  static const IconData {name} = IconData(0x{codes[symbol]:x}, fontFamily: '{FAMILY}');", '']
    lines += ['  /// Official Central filled variants for hub functional icons.',
              "  static IconData filled(IconData icon) => icon.fontFamily == 'CentralIcons' ? _filled[icon.codePoint] ?? icon : icon;", '',
              '  static const Map<int, IconData> _filled = {']
    lines += [f"    0x{codes[symbol]:x}: IconData(0x{filled_codes[symbol]:x}, fontFamily: '{FAMILY}')," for symbol in filled_symbols]
    lines += ['  };', '', '  /// Complete inventory for font and rendering verification.',
              '  static const Map<String, IconData> catalog = {']
    lines += [f"    '{name}': {name}," for name in mapping]
    lines += ['  };', '}','']
    (ROOT/'apps/pad/lib/design_system/tokens/icons.dart').write_text('\n'.join(lines))
    print(f'Imported {len(mapping)} semantic icons / {len(unique)} outlined + {len(filled_symbols)} filled official glyphs.')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--license-file')
    parser.add_argument('--cache-dir', default='/tmp/aiclass-central-icons')
    args = parser.parse_args()
    key = read_key(args.license_file)
    if not key:
        raise SystemExit('Configure CENTRAL_LICENSE_KEY in a local file or environment.')
    try:
        validation = request_json('https://centralicons.com/license/check',
            data=json.dumps({'package':PACKAGE.lstrip('@'), 'version':VERSION}).encode(),
            headers={'Authorization':'Bearer '+key, 'Content-Type':'application/json'}, method='POST')
        if not validation.get('data',{}).get('isValid'):
            raise SystemExit('Official license validation failed; assets unchanged.')
        metadata = request_json('https://registry.npmjs.org/'+PACKAGE+'/'+VERSION)
        cache = Path(args.cache_dir)
        cache.mkdir(parents=True,exist_ok=True)
        path = cache/'icons.tgz'
        archive = path.read_bytes() if path.exists() else b''
        expected = metadata['dist']['integrity'].split('-',1)[1]
        if base64.b64encode(hashlib.sha512(archive).digest()).decode() != expected:
            archive = urllib.request.urlopen(metadata['dist']['tarball'],timeout=30).read()
        if base64.b64encode(hashlib.sha512(archive).digest()).decode() != expected:
            raise SystemExit('Official distribution checksum mismatch; assets unchanged.')
        filled_validation = request_json('https://centralicons.com/license/check',
            data=json.dumps({'package':FILLED_PACKAGE.lstrip('@'), 'version':VERSION}).encode(),
            headers={'Authorization':'Bearer '+key, 'Content-Type':'application/json'}, method='POST')
        if not filled_validation.get('data',{}).get('isValid'):
            raise SystemExit('Official filled license validation failed; assets unchanged.')
        filled_metadata = request_json('https://registry.npmjs.org/'+FILLED_PACKAGE+'/'+VERSION)
        filled_path = cache/'filled-radius-3-stroke-2.tgz'
        filled_archive = filled_path.read_bytes() if filled_path.exists() else b''
        filled_expected = filled_metadata['dist']['integrity'].split('-',1)[1]
        if base64.b64encode(hashlib.sha512(filled_archive).digest()).decode() != filled_expected:
            filled_archive = urllib.request.urlopen(filled_metadata['dist']['tarball'],timeout=30).read()
        if base64.b64encode(hashlib.sha512(filled_archive).digest()).decode() != filled_expected:
            raise SystemExit('Filled distribution checksum mismatch; assets unchanged.')
        path.write_bytes(archive)
        filled_path.write_bytes(filled_archive)
        mapping = json.loads((ROOT/'tools/icons/central_mapping.json').read_text())
        generate(archive, metadata, mapping, filled_archive, filled_metadata)
    except (urllib.error.HTTPError, urllib.error.URLError):
        raise SystemExit('Official license service or distribution unavailable; no credentials logged.') from None


if __name__ == '__main__':
    main()
