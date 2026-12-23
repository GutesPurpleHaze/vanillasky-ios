"""Trägt die eigenen Adressen in die gebaute App ein:
python adresse.py VanillaSky.ipa ziel.ipa <buero> <assistent> <spiele> <pc-spiele>"""
import plistlib, sys, zipfile
quelle, ziel, *adressen = sys.argv[1:]
assert len(adressen) == 4 and all(a.startswith('https://') for a in adressen), 'Vier https-Adressen angeben.'
plist = 'Payload/VanillaSky.app/Info.plist'
with zipfile.ZipFile(quelle) as ein, zipfile.ZipFile(ziel, 'w', zipfile.ZIP_DEFLATED) as aus:
    for i in ein.infolist():  # ZipInfo weitergeben: sonst gehen die Ausführrechte verloren
        d = ein.read(i)
        if i.filename == plist:
            p = plistlib.loads(d)
            for bereich, adresse in zip(p['Bereiche'], adressen, strict=True):
                bereich['Adresse'] = adresse
            d = plistlib.dumps(p)
        aus.writestr(i, d)
