"""Create a signed, single-release Sparkle feed beside a finished disk image."""
from html import escape
from pathlib import Path
import os
import plistlib
import re
import subprocess
import sys
from urllib.parse import quote
import xml.etree.ElementTree as ET

SPARKLE = 'http://www.andymatuschak.org/xml-namespaces/sparkle'
TOOLS = Path(__file__).resolve().parents[1] / '.dependencies/sparkle/bin'


def release_notes(changelog, version):
    sections = re.split(r'^## ([^\n]+)$', changelog, flags=re.MULTILINE)
    notes = {heading.split()[0]: body.strip() for heading, body in zip(sections[1::2], sections[2::2])}
    body = notes.get('Unreleased') or notes.get(version)
    if not body:
        raise SystemExit(f'No release notes for {version} or Unreleased.')
    items = []
    for entry in re.split(r'^- ', body, flags=re.MULTILINE):
        if entry.strip():
            text = re.sub(r'\*\*(.+?)\*\*', r'<strong>\1</strong>', escape(entry.strip()))
            items.append(f'<li>{text}</li>')
    return '<ul>' + ''.join(items) + '</ul>'


def publish(app, image):
    info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
    version = info['CFBundleShortVersionString']
    build = info['CFBundleVersion']
    tag = os.environ.get('FARCAST_RELEASE_TAG') or version
    base = info['SUFeedURL'].removesuffix('/latest/download/appcast.xml')
    url = f'{base}/download/{quote(tag, safe="")}/{quote(image.name)}'
    account = ['--account', info['CFBundleIdentifier']]
    public = subprocess.check_output([TOOLS / 'generate_keys', *account, '-p'], text=True).strip()
    if public != info['SUPublicEDKey']:
        raise SystemExit('The Sparkle signing key does not match this app.')
    sign = [TOOLS / 'sign_update', *account]
    signature = subprocess.check_output([*sign, '-p', image], text=True).strip()
    subprocess.run([*sign, '--verify', image, signature], check=True)

    ET.register_namespace('sparkle', SPARKLE)
    rss = ET.Element('rss', version='2.0')
    channel = ET.SubElement(rss, 'channel')
    ET.SubElement(channel, 'title').text = 'Farcast'
    item = ET.SubElement(channel, 'item')
    ET.SubElement(item, 'title').text = f'Farcast {version} (build {build})'
    for field, value in [('version', build), ('shortVersionString', version),
                         ('minimumSystemVersion', info['LSMinimumSystemVersion'])]:
        ET.SubElement(item, f'{{{SPARKLE}}}{field}').text = value
    ET.SubElement(item, 'description').text = release_notes(Path('CHANGELOG.md').read_text(), version)
    ET.SubElement(item, 'enclosure', {
        'url': url, 'length': str(image.stat().st_size), 'type': 'application/octet-stream',
        f'{{{SPARKLE}}}edSignature': signature,
    })
    feed = image.with_name('appcast.xml')
    ET.indent(rss)
    ET.ElementTree(rss).write(feed, encoding='utf-8', xml_declaration=True)
    subprocess.run([*sign, feed], check=True)
    subprocess.run([*sign, '--verify', feed], check=True)
    print(f'GitHub release tag {tag} • {url}')


if __name__ == '__main__':
    publish(Path(sys.argv[1]), Path(sys.argv[2]))
