// Nur für den Bau: unterschreibt mit einem Wegwerfschlüssel, damit sich das Format ohne iPhone prüfen lässt.
import CryptoKit
import Foundation

let s = P256.Signing.PrivateKey()
let host = "pc.example.ts.net", herkunft = URL(string: "https://pc.example.ts.net:8444/assistent")!.herkunft
let neu = Passkey.browserdaten("create", frage: "ZnJhZ2UtZWlucw", herkunft: herkunft)
let an = Passkey.browserdaten("get", frage: "ZnJhZ2UtendlaQ", herkunft: herkunft)
let geraet = Passkey.geraetedaten(host: host)
let u = try s.signature(for: Passkey.nachricht(geraet, an)).derRepresentation
let aus: [String: [String: String]] = [
  "neu": ["id": "a2V5", "daten": neu.b64url, "schluessel": Passkey.spki(s.publicKey.x963Representation).b64url],
  "an": ["id": "a2V5", "daten": an.b64url, "geraet": geraet.b64url, "unterschrift": u.b64url],
]
print(String(data: try JSONSerialization.data(withJSONObject: aus), encoding: .utf8)!)
