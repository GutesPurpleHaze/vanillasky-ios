// Läuft nur auf der Seite des Assistenten: „Mit Face ID anmelden“ fragt den Schlüssel der App statt Safaris Passkeys.
(() => {
  const roh = (s) => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0)).buffer;
  const text = (x) => btoa(String.fromCharCode(...new Uint8Array(x.buffer ?? x, x.byteOffset ?? 0, x.byteLength))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  const get = async ({ publicKey }) => {
    const a = await webkit.messageHandlers.schluessel.postMessage(text(publicKey.challenge));
    return { id: a.id, response: { clientDataJSON: roh(a.daten), authenticatorData: roh(a.geraet), signature: roh(a.unterschrift) } };
  };
  const create = async () => { throw new DOMException('In der App richtest du Face ID über den QR-Code ein.', 'NotAllowedError'); };
  Object.defineProperty(navigator, 'credentials', { value: { get, create }, configurable: true });
  window.PublicKeyCredential ??= function PublicKeyCredential() {};

  // Die App ist schon mit Face ID entsperrt: den Knopf selbst drücken, höchstens dreimal je Sperre und nie nach „Abmelden“.
  let versuche = 0;
  let zuletzt = 0;
  document.addEventListener('click', (e) => { if (e.isTrusted && /abmelden/i.test(e.target.closest?.('button')?.textContent ?? '')) versuche = 3; }, true);
  window.vanillaskyEntsperrt = () => { versuche = 0; zuletzt = 0; };
  setInterval(() => {
    const k = document.getElementById('passkey');
    if (!k) return;
    if (!k.offsetParent) return;
    if (document.hidden || k.disabled || !/anmelden/i.test(k.textContent) || versuche >= 3 || Date.now() - zuletzt < 4000) return;
    versuche++;
    zuletzt = Date.now();
    k.click();
  }, 400);
})();
