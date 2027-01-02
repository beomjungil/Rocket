"""Check generated HTML, or compare the live site with the local build."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import json
import re
import sys
import subprocess
import xml.etree.ElementTree as ET

out = Path(__file__).resolve().parent / 'dist'
site = 'https://tryrocket.app/'
def check_file(name):
    data = (out / name).read_bytes()
    if '--live' in sys.argv:
        url = site + str(name).removesuffix('index.html')
        body = subprocess.check_output(['curl','-fsS','--retry','2','--max-time','16',url])
        assert body == data, url
    return data.decode()

urls = {el.text for el in ET.fromstring(check_file('sitemap.xml')).findall('.//{*}loc')}
assert len(urls) == 50
assert 'Allow: /' in check_file('robots.txt')

def check(url):
    folder = url.removeprefix(site)
    html = check_file(folder+'index.html')
    assert f'lang="{folder.strip("/") or "en"}"' in html
    assert f'rel="canonical" href="{url}"' in html
    links = re.findall(r'hreflang="([^"]+)" href="([^"]+)"', html)
    assert len(links) == len(urls)
    assert dict(links) == {u.removeprefix(site).strip('/') or 'x-default': u for u in urls}
    graph = json.loads(re.search(r'<script type="application/ld\+json">(.*?)</script>', html)[1])['@graph']
    types = [entry['@type'] for entry in graph]
    assert types == ['WebSite','SoftwareApplication','FAQPage','VideoObject','VideoObject']
    assert len(graph[2]['mainEntity']) == html.count('<details>') == 8
    assert html.count('href="'+graph[1]['downloadUrl']+'"') == 2
    assert 'undefined' not in html
    assert html.count('data-i18n="intro">') == 1

with ThreadPoolExecutor(max_workers=5) as pool:
    list(pool.map(check, sorted(urls)))
print(len(urls), 'pages verified')
