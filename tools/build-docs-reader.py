#!/usr/bin/env python3
"""Build an offline reader from checked-in Markdown and PNGs; no network at runtime."""
import argparse
import base64
import html
import json
import posixpath
import re
from pathlib import Path
from urllib.parse import urlsplit, unquote

from bs4 import BeautifulSoup
from markdown_it import MarkdownIt

ROOT = Path(__file__).resolve().parents[1]
GROUPS = {
    'Start': ['README.md', 'START-HERE.md', 'docs/INSTALLATION.md', 'docs/USER-GUIDE.md', 'docs/LANGUAGES.md', 'docs/SCREENSHOTS.md'],
    'Maintenance': ['docs/BUILDING.md', 'docs/DEPENDENCIES.md', 'docs/ARCHITECTURE.md', 'docs/INTERFACE.md', 'docs/COMPATIBILITY.md', 'docs/MAINTENANCE.md', 'CONTRIBUTING.md', 'branding/README.md'],
    'Privacy and security': ['PRIVACY.md', 'SECURITY.md', 'THIRD-PARTY-NOTICES.md', 'LICENSE', 'LICENSE.bootstrap'],
    'Release': ['RELEASE-NOTES.md', 'RELEASE-CHECKLIST.md', 'CHANGELOG.md', 'docs/HOST-VALIDATION-1.1.6.md', 'docs/HOST-VALIDATION-1.1.5.md', 'docs/HOST-VALIDATION-1.1.3.md', 'docs/HOST-VALIDATION-1.1.2.md', 'docs/HOST-VALIDATION-1.1.1.md', 'docs/HOST-VALIDATION-1.1.0.md', 'docs/HOST-VALIDATION-1.0.0.md', 'tests/DEVICE-TESTS.md'],
}
LABELS = {'README.md': 'Overview', 'START-HERE.md': 'Quick start', 'LICENSE': 'AGPL licence', 'LICENSE.bootstrap': 'Bootstrap licence'}

def slug(s):
    return re.sub(r'[^\w -]', '', s.lower()).replace(' ', '-')

def json_script(obj):
    return json.dumps(obj, ensure_ascii=True).replace('</', '<\\/')

def image_data(path):
    return 'data:image/png;base64,' + base64.b64encode((ROOT/path).read_bytes()).decode('ascii')

def resolve(doc, href):
    url = urlsplit(href)
    if url.scheme or url.netloc or href.startswith('//'):
        return None, None
    name = unquote(url.path)
    target = posixpath.normpath(posixpath.join(posixpath.dirname(doc), name)) if name else doc
    if target.startswith('../') or target.startswith('/'):
        return None, None
    return target, unquote(url.fragment)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    output = args.output.expanduser().resolve()
    if output.is_relative_to(ROOT):
        parser.error('Keep generated HTML outside the source repository.')
    groups = {k:list(v) for k,v in GROUPS.items()}
    found = {p.relative_to(ROOT).as_posix() for parent in (ROOT, ROOT/'docs', ROOT/'tests', ROOT/'branding') for p in parent.glob('*.md')}
    assigned = {p for paths in groups.values() for p in paths}
    extra = sorted(found-assigned)
    if extra: groups['Other documentation'] = extra
    paths = [p for ps in groups.values() for p in ps if (ROOT/p).is_file()]
    md = MarkdownIt('commonmark', {'html': True}).enable('table')
    docs, images = {}, {}
    for path in paths:
        raw = (ROOT/path).read_text(encoding='utf-8')
        rendered = '<pre>'+html.escape(raw)+'</pre>' if path.startswith('LICENSE') else md.render(raw)
        soup = BeautifulSoup(rendered, 'html.parser')
        # Only local, explicitly included PNGs and trusted static Markdown are supported.
        for img in soup.find_all('img'):
            target,_ = resolve(path, img.get('src',''))
            if target and target.endswith('.png') and (ROOT/target).is_file():
                if target not in images: images[target] = image_data(target)
                img['data-image'] = target
                del img['src']
            else:
                img.replace_with(soup.new_string(img.get('alt','Image unavailable offline')))
        toc, seen = [], set()
        for h in soup.find_all(re.compile('^h[1-6]$')):
            text=h.get_text(' ',strip=True); key=slug(text); base=key; i=1
            while key in seen: key=f'{base}-{i}'; i+=1
            seen.add(key);h['id']=key;toc.append([int(h.name[1]),text,key])
        for a in soup.find_all('a',href=True):
            href=a['href']; target,fragment=resolve(path,href)
            if target in paths: a['href']='#'+target+('::'+fragment if fragment else '')
            elif target in images or (target and target.endswith('.png') and (ROOT/target).is_file()):
                if target not in images: images[target]=image_data(target)
                a['href']='#';a['data-open-image']=target
            elif target:
                # Non-document repository paths are shown as text, not dead local links.
                a.replace_with(soup.new_string(a.get_text(' ',strip=True) or href))
            elif href.startswith(('https://','http://','mailto:')):
                a['rel']='noopener noreferrer'; a['target']='_blank'
            else:
                a.unwrap()
        title=LABELS.get(path) or (toc[0][1] if toc else Path(path).stem)
        docs[path]={'title':title,'html':str(soup),'raw':raw,'toc':toc}
    nav=''.join('<details open>'+'<summary>'+html.escape(group)+'</summary>'+''.join('<a href="#'+html.escape(p,quote=True)+'" data-doc="'+html.escape(p,quote=True)+'">'+html.escape(docs[p]['title'])+'</a>' for p in items if p in docs)+'</details>' for group,items in groups.items())
    template=(ROOT/'tools/docs-reader-template.html').read_text(encoding='utf-8')
    out=template.replace('@@LOGO@@',image_data('icons/128x128/harbour-deejayfish.png')).replace('@@NAV@@',nav).replace('@@COUNT@@',str(len(docs))).replace('@@IMAGES@@',json_script(images)).replace('@@DOCS@@',json_script(docs))
    output.parent.mkdir(parents=True,exist_ok=True)
    output.write_text(out,encoding='utf-8')
    print(f'{len(docs)} documents, {len(images)} images: {output}')

if __name__=='__main__': main()
