// Answers the content script with the login, and which tab and window it asked from.
chrome.runtime.onMessage.addListener((message, sender, reply) => {
  if (message !== 'login') return;
  chrome.windows.get(sender.tab.windowId).then((w) => {
    reply({ user: 'fixture', tab: sender.tab.active === true, window: w.type });
  }, (e) => reply({ user: 'fixture', tab: false, window: String(e) }));
  return true;
});
// A welcome page, as a password manager opens once installed.
chrome.runtime.onInstalled.addListener(() => chrome.tabs.create({ url: 'http://localhost/welcome' }));
