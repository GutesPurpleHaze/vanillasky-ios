// Legt Geteiltes in das Eingabefeld des Assistenten (text, bilder: JPEG als base64). Abgeschickt wird erst von Hand.
for (let i = 0; i < 60; i++) {
  const feld = document.getElementById('feld');
  const foto = document.getElementById('foto');
  if (feld?.offsetParent && foto) {
    if (location.hash.length > 2) { location.hash = '#/'; await new Promise((ok) => setTimeout(ok, 300)); }
    if (text) { feld.value = feld.value ? `${feld.value}\n${text}` : text; feld.dispatchEvent(new Event('input', { bubbles: true })); }
    if (bilder.length) {
      const d = new DataTransfer();
      bilder.forEach((b, n) => d.items.add(new File([Uint8Array.from(atob(b), (c) => c.charCodeAt(0))], `geteilt-${n + 1}.jpg`, { type: 'image/jpeg' })));
      foto.files = d.files;
      foto.dispatchEvent(new Event('change', { bubbles: true }));
    }
    return true;
  }
  await new Promise((ok) => setTimeout(ok, 500));
}
return false;
