// Läuft in allen Bereichen: Vibration, die iOS im Browser nicht kennt, geht an die App.
(() => {
  const melde = (m) => webkit.messageHandlers.vibrieren.postMessage(m);
  Object.defineProperty(Navigator.prototype, 'vibrate', { configurable: true, value: (m) => { melde([].concat(m ?? 0).slice(0, 12).map((x) => Math.max(0, Math.min(400, Number(x) || 0)))); return true; } });
  if (!location.pathname.startsWith('/games/')) return;
  // Wie in Venus: ohne Hub spielen. Schwebende Hub-Knöpfe lägen auf dem kleinen Bildschirm über den Knöpfen des Spiels.
  window.VENUS = true;
  const stil = document.createElement('style');
  stil.textContent = 'gamehub-player-tools{display:none!important}@media (max-height:480px){.gh-towlie{display:none!important}}';
  document.documentElement.append(stil);
})();
