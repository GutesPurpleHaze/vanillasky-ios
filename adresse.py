"""Trägt den eigenen PC und die Reserve in die gebaute App ein:
python adresse.py VanillaSky.ipa ziel.ipa <PC-Name bei Tailscale> <Adresse der Reserve>"""
import plistlib, sys, zipfile
quelle, ziel, pc, reserve = sys.argv[1:]
assert '/' not in pc and '.' in pc and reserve.startswith('https://'), 'PC-Name ohne https, Reserve mit https.'
plist = 'Payload/VanillaSky.app/Info.plist'
with zipfile.ZipFile(quelle) as ein, zipfile.ZipFile(ziel, 'w', zipfile.ZIP_DEFLATED) as aus:
    for i in ein.infolist():  # ZipInfo weitergeben: sonst gehen die Ausführrechte verloren
        d = ein.read(i)
        if i.filename == plist:
            p = plistlib.loads(d)
            for bereich in p['Bereiche']:
                assert '//pc.invalid:' in bereich['Adresse']
                bereich['Adresse'] = bereich['Adresse'].replace('pc.invalid', pc)
                if 'Reserve' in bereich:
                    bereich['Reserve'] = reserve
            d = plistlib.dumps(p)
        aus.writestr(i, d)
