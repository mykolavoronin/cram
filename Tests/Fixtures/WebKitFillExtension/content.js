// Fills the page as it loads (data-filled), and again when the popup asks (data-popup).
const root = document.documentElement;
chrome.runtime.sendMessage('login').then((a) => { root.dataset.filled = `${a.user},${a.tab},${a.window}`; },
  (e) => { root.dataset.filled = `error ${e}`; });
chrome.runtime.onMessage.addListener((message) => { root.dataset.popup = message; });
