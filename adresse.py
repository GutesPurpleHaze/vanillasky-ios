"""Trägt die eigene Büro-Adresse in die gebaute App ein: python adresse.py VanillaSky.ipa https://…/?app=1 ziel.ipa"""
import plistlib, sys, zipfile
quelle, adresse, ziel = sys.argv[1:]
assert adresse.startswith('https://'), 'Nur https-Adressen.'
plist = 'Payload/VanillaSky.app/Info.plist'
with zipfile.ZipFile(quelle) as ein, zipfile.ZipFile(ziel, 'w', zipfile.ZIP_DEFLATED) as aus:
    for i in ein.infolist():  # ZipInfo weitergeben: sonst gehen die Ausführrechte verloren
        d = ein.read(i)
        if i.filename == plist:
            d = plistlib.dumps(plistlib.loads(d) | {'BueroAdresse': adresse})
        aus.writestr(i, d)
with zipfile.ZipFile(ziel) as z:
    assert plistlib.loads(z.read(plist))['BueroAdresse'] == adresse
