"""Trägt den eigenen PC, die Reserve und den Schlüssel des Büros in die gebaute App und ihre Erweiterungen ein:
python adresse.py VanillaSky.ipa ziel.ipa <PC-Name bei Tailscale> <Adresse der Reserve> <Schlüsseldatei>"""
import plistlib, re, sys, zipfile
quelle, ziel, pc, reserve, datei = sys.argv[1:]
schluessel = open(datei, encoding='ascii').read().strip()
assert '/' not in pc and '.' in pc and reserve.startswith('https://'), 'PC-Name ohne https, Reserve mit https.'
assert re.fullmatch(r'[A-Za-z0-9_-]{43}', schluessel), 'Das ist nicht der Schlüssel des Büros.'
gefunden = 0
with zipfile.ZipFile(quelle) as ein, zipfile.ZipFile(ziel, 'w', zipfile.ZIP_DEFLATED) as aus:
    for i in ein.infolist():  # ZipInfo weitergeben: sonst gehen die Ausführrechte verloren
        d = ein.read(i)
        if re.fullmatch(r'Payload/VanillaSky\.app/(PlugIns/\w+\.appex/)?Info\.plist', i.filename):
            p = plistlib.loads(d)
            gefunden += 1
            p['Buero'] = p['Buero'].replace('pc.invalid', pc)
            p['Schluessel'] = schluessel
            for bereich in p.get('Bereiche', []):
                assert '//pc.invalid:' in bereich['Adresse']
                bereich['Adresse'] = bereich['Adresse'].replace('pc.invalid', pc)
                if 'Reserve' in bereich:
                    bereich['Reserve'] = reserve
            d = plistlib.dumps(p)
        aus.writestr(i, d)
assert gefunden == 3, f'{gefunden} statt 3 Teile gefunden.'
