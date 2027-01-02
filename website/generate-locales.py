"""Build the static website catalog from the site copy and Rocket's app labels."""
import csv
from html import escape
import shutil
import json
import re
from pathlib import Path

root = Path(__file__).resolve().parent
with (root / 'copy.txt').open(encoding='utf-8') as src:
    rows = list(csv.DictReader(src, delimiter='|'))
copy = {row.pop('locale'): row for row in rows}
if len(copy) != len(rows) or any(None in row or not all(row.values()) for row in rows):
    raise ValueError('Invalid locale, missing field, or duplicate in copy.txt')

terms = {
    "automatic": "Automatically download and install updates",
    "check": "Automatically check for updates",
    "trackpad": "Trackpad → More Gestures",
    "pinchSetting": "Open with a pinch",
    'full': 'Full Screen', 'compact': 'Compact', 'settings': 'Settings',
    'general': 'General', 'view': 'View Mode', 'updates': 'Check for Updates…',
}
regions = {}
for file in sorted((root.parent / 'Localizations').glob('*.lproj/Localizable.strings')):
    code = file.parent.stem.replace('_', '-')
    strings = dict(re.findall(r'^"([^"]+)" = "(.*)";', file.read_text(), re.M))
    base = {'zh-HK': 'zh-TW', 'es-MX': 'es-419', 'es-US': 'es-419'}.get(code, code)
    if base not in copy:
        base = code.split('-')[0]
    if base not in copy:
        raise ValueError(f'Missing translations for {code}')
    regions[code] = dict(base=base, **{key: strings[src].rstrip('…') for key, src in terms.items()})

if not regions or set(copy) - {v['base'] for v in regions.values()}:
    raise ValueError('Locale coverage does not match the app')

with (root / 'search.txt').open(encoding='utf-8') as src:
    search = {row.pop('locale'): row for row in csv.DictReader(src, delimiter='|')}
search['es-419'] = search['es']
assert set(search) == set(copy)
site = 'https://tryrocket.app/'
out = root / 'dist'
if out.exists():
    shutil.rmtree(out)
shutil.copytree(root / 'public', out)
template = (out / 'index.html').read_text()
download, version = re.search(r'href="(https://github.com/beomjungil/Rocket/releases/download/v([\d.]+)/[^"]+\.dmg)"', template).groups()
assert template.count(download) == 2 and f'releases/tag/v{version}' in template
urls = {code: site + code + '/' for code in regions}
urls['x-default'] = site
alternates = '\n'.join(f'    <link rel="alternate" hreflang="{k}" href="{u}" />' for k,u in urls.items())
(out / 'sitemap.xml').write_text('<?xml version="1.0" encoding="UTF-8"?>\n'
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n' +
    ''.join(f'  <url><loc>{u}</loc></url>\n' for u in urls.values()) + '</urlset>\n')
(out / 'locales.js').write_text('const codes = ' + json.dumps(list(regions)) + ';\n')

def render(code, url):
    region = regions[code]
    base = region['base']
    t = {**copy[base], **search[base], **region}
    rtl = code in ('he','ar')
    arrow = ' ← ' if rtl else ' → '
    settings = arrow.join([t['settings'], 'Rocket'])
    t['requirements'] = 'macOS 26 이상 · Apple silicon' if code == 'ko' else 'macOS 26+ · Apple silicon'
    t['report'] += ' ↗'
    title = 'Rocket — ' + t['title']
    description = t['intro'] + ' ' + t['requirements']
    faq = [
        (t['about'], t['intro']),
        (t['price'], t['free']),
        (t['compat'], 'macOS Tahoe 26+ · Apple silicon'),
        (t['install'], t['dmg']),
        (t['gesture'], t['pinch'] + ' ' + t['pinchSetting'] + ' · ' + t['trackpad']),
        (t['view'], t['full'] + ' / ' + t['compact'] + ' · ' +
         arrow.join(['⁦⌘,⁩', t['settings'], t['general'], t['view']])),
        (t['updates'], settings + arrow + t['updates']),
        (t['autoUpdate'], settings + arrow + t['check'] + ' · ' + t['automatic']),
    ]
    if base == 'ko':
        faq[2] = (t['compat'], 'macOS Tahoe 26 이상을 사용하는 Apple silicon Mac에서 실행됩니다. Intel Mac은 지원하지 않습니다.')
        faq[4] = (t['gesture'], f"Rocket에서 ‘{t['pinchSetting']}’를 켜고 엄지와 세 손가락을 모으세요. macOS의 앱 화면도 열린다면 시스템 설정 → 트랙패드 → 추가 제스처에서 ‘앱’을 끄세요.")
        faq[5] = ('전체 화면과 컴팩트 모드는 어떻게 다른가요?', '전체 화면에서는 모든 앱을 페이지별로 볼 수 있습니다. 컴팩트 모드는 Dock 위에 작은 검색 패널을 엽니다. ⌘,를 눌러 설정 → 일반에서 전환하세요.')
        faq[7] = (t['autoUpdate'], '네. 설정 → Rocket에서 업데이트 자동 확인과 자동 설치를 켤 수 있습니다.')
    if base == 'en':
        faq[2] = (t['compat'], 'Rocket requires a Mac with Apple silicon running macOS Tahoe 26 or later. Intel Macs are unsupported.')
        faq[4] = (t['gesture'], 'Enable Open with a pinch in Rocket and pinch with your thumb and three fingers. If macOS also opens Apps, turn off Apps in System Settings → Trackpad → More Gestures.')
        faq[5] = ('How do I switch between Full Screen and Compact?', 'Full Screen shows a grid of apps. Compact opens a search panel above the Dock. Press ⌘, in Rocket and choose a view in General.')
        faq[7] = (t['autoUpdate'], 'Yes. In Settings → Rocket, turn on automatic checks and automatic installation.')
    guide = '\n'.join(f'<details><summary>{escape(q)}</summary><p>{escape(a)}</p></details>' for q,a in faq)
    graph = [
        dict({'@type':'WebSite','@id':site+'#website'}, name='Rocket', url=site, inLanguage=list(regions)),
        dict({'@type':'SoftwareApplication','@id':site+'#app'}, name='Rocket', url=site,
             operatingSystem='macOS 26+', processorRequirements='Apple silicon',
             applicationCategory='UtilitiesApplication', softwareVersion=version,
             downloadUrl=download, image=site+'rocket.png', description=t['intro'],
             sameAs='https://github.com/beomjungil/Rocket',
             offers={'@type':'Offer','price':0,'priceCurrency':'USD'}),
        {'@type':'FAQPage','@id':url+'#guide','inLanguage':code,'about':{'@id':site+'#app'},
         'mainEntity':[{'@type':'Question','name':q,'acceptedAnswer':{'@type':'Answer','text':a}} for q,a in faq]}
    ]
    for mode, text, duration in [('full','grid','PT4.967S'),('compact','panel','PT6.867S')]:
        video = site+'demo-'+mode
        graph.append({'@type':'VideoObject','name':'Rocket — '+t[mode], 'description':t[text],
                      'thumbnailUrl':video+'.jpg','contentUrl':video+'.mp4','duration':duration,
                      'uploadDate':'2027-01-02T20:22:20+09:00','about':{'@id':site+'#app'}})
    schema = json.dumps({'@context':'https://schema.org','@graph':graph},ensure_ascii=False).replace('<',r'\u003c')
    head = f'''<title>{escape(title)}</title>
    <meta name="description" content="{escape(description)}" />
    <link rel="canonical" href="{url}" />
{alternates}
    <meta property="og:type" content="website" />
    <meta property="og:site_name" content="Rocket" />
    <meta property="og:title" content="{escape(title)}" />
    <meta property="og:description" content="{escape(description)}" />
    <meta property="og:url" content="{url}" />
    <meta property="og:image" content="{site}share.jpg" />
    <meta property="og:image:width" content="1200" />
    <meta property="og:image:height" content="630" />
    <meta property="og:image:alt" content="{escape(title)}" />
    <meta name="twitter:card" content="summary_large_image" />
    <script type="application/ld+json">{schema}</script>'''
    html = template.replace('<!-- search -->',head).replace('<!-- guide -->',guide)
    html = html.replace('<html lang="en"',f'<html lang="{code}" dir="{"rtl" if rtl else "ltr"}"')
    html = html.replace('class="guide"', 'id="guide" class="guide"')
    html = re.sub(r'(data-i18n="(\w+)">)[^<]*',lambda m:m[1]+escape(t[m[2]]),html)
    html = html.replace('>EN</span>', '>'+code.split('-')[0].upper()+'</span>')
    html = html.replace('aria-label="Language"',f'aria-label="{escape(t["language"])}" data-auto="{escape(t["auto"])}"')
    for label,key in [('Demo','demo'),('Compact','compact'),('Full Screen','full')]:
        html = html.replace(f'aria-label="{label}"',f'aria-label="{escape(t[key])}"')
    return html

for locale, url in urls.items():
    dest = out / url[len(site):] / 'index.html'
    dest.parent.mkdir(exist_ok=True)
    dest.write_text(render('en' if locale=='x-default' else locale,url))
print(len(urls), 'pages')
