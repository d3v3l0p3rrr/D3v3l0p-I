/**
 * RussianLocalizer Background Service Worker
 * Handles extension lifecycle, settings sync, native messaging coordination
 */

// Extension state
let extensionState = {
  isEnabled: true,
  targetLanguage: 'ru',
  excludedDomains: new Set(),
  autoTranslate: true,
  translationStats: {
    pagesTranslated: 0,
    totalCharacters: 0,
    lastTranslation: null
  }
};

// Initialize on install/update
browser.runtime.onInstalled.addListener(async (details) => {
  console.log('[RussianLocalizer] Extension installed/updated:', details.reason);
  
  // Load saved settings
  await loadSettings();
  
  // Set default settings on first install
  if (details.reason === 'install') {
    await setDefaultSettings();
  }
  
  // Register content scripts for existing tabs
  if (details.reason === 'update') {
    await reRegisterContentScripts();
  }
});

// Load settings from storage
async function loadSettings() {
  try {
    const result = await browser.storage.sync.get([
      'isEnabled',
      'targetLanguage',
      'excludedDomains',
      'autoTranslate',
      'translationStats'
    ]);
    
    extensionState.isEnabled = result.isEnabled ?? true;
    extensionState.targetLanguage = result.targetLanguage ?? 'ru';
    extensionState.excludedDomains = new Set(result.excludedDomains ?? []);
    extensionState.autoTranslate = result.autoTranslate ?? true;
    extensionState.translationStats = result.translationStats ?? {
      pagesTranslated: 0,
      totalCharacters: 0,
      lastTranslation: null
    };
    
    console.log('[RussianLocalizer] Settings loaded:', extensionState);
  } catch (e) {
    console.error('[RussianLocalizer] Failed to load settings:', e);
  }
}

// Set default settings
async function setDefaultSettings() {
  const defaults = {
    isEnabled: true,
    targetLanguage: 'ru',
    excludedDomains: [],
    autoTranslate: true,
    translationStats: {
      pagesTranslated: 0,
      totalCharacters: 0,
      lastTranslation: null
    }
  };
  
  await browser.storage.sync.set(defaults);
  Object.assign(extensionState, defaults);
  extensionState.excludedDomains = new Set(defaults.excludedDomains);
  
  console.log('[RussianLocalizer] Default settings applied');
}

// Re-register content scripts for all tabs
async function reRegisterContentScripts() {
  try {
    const tabs = await browser.tabs.query({});
    for (const tab of tabs) {
      if (tab.id && !tab.url.startsWith('about:') && !tab.url.startsWith('moz-extension:')) {
        try {
          await browser.scripting.executeScript({
            target: { tabId: tab.id },
            files: ['content.js']
          });
        } catch (e) {
          // Ignore errors for restricted pages
        }
      }
    }
  } catch (e) {
    console.error('[RussianLocalizer] Content script re-registration failed:', e);
  }
}

// Handle messages from content scripts and popup
browser.runtime.onMessage.addListener((message, sender, sendResponse) => {
  console.log('[RussianLocalizer] Background received:', message.type);
  
  switch (message.type) {
    case 'GET_STATE':
      sendResponse({
        ...extensionState,
        excludedDomains: Array.from(extensionState.excludedDomains)
      });
      break;
      
    case 'TOGGLE_TRANSLATION':
      extensionState.isEnabled = message.enabled;
      saveSettings().then(() => {
        broadcastToContentScripts({ type: 'TOGGLE_TRANSLATION', enabled: message.enabled });
        sendResponse({ success: true });
      });
      return true;
      
    case 'UPDATE_SETTINGS':
      Object.assign(extensionState, message.settings);
      if (message.settings.excludedDomains) {
        extensionState.excludedDomains = new Set(message.settings.excludedDomains);
      }
      saveSettings().then(() => {
        broadcastToContentScripts({ type: 'UPDATE_SETTINGS' });
        sendResponse({ success: true });
      });
      return true;
      
    case 'EXCLUDE_DOMAIN':
      extensionState.excludedDomains.add(message.domain);
      saveSettings().then(() => {
        if (message.reload && sender.tab) {
          browser.tabs.reload(sender.tab.id);
        }
        sendResponse({ success: true });
      });
      return true;
      
    case 'INCLUDE_DOMAIN':
      extensionState.excludedDomains.delete(message.domain);
      saveSettings().then(() => {
        if (message.reload && sender.tab) {
          browser.tabs.reload(sender.tab.id);
        }
        sendResponse({ success: true });
      });
      return true;
      
    case 'TRANSLATION_COMPLETE':
      extensionState.translationStats.pagesTranslated++;
      extensionState.translationStats.lastTranslation = Date.now();
      saveSettings();
      updateBadge(message.count);
      sendResponse({ success: true });
      break;
      
    case 'TRANSLATION_REVERTED':
      updateBadge(0);
      sendResponse({ success: true });
      break;
      
    case 'TRANSLATION_STATUS':
      updateBadge(message.translatedCount || 0);
      sendResponse({ success: true });
      break;
      
    case 'GET_PAGE_INFO':
      if (sender.tab) {
        getPageInfo(sender.tab.id).then(sendResponse);
      }
      return true;
      
    case 'OPEN_OPTIONS':
      browser.runtime.openOptionsPage();
      sendResponse({ success: true });
      break;
  }
  
  return true;
});

// Save settings to storage
async function saveSettings() {
  try {
    await browser.storage.sync.set({
      isEnabled: extensionState.isEnabled,
      targetLanguage: extensionState.targetLanguage,
      excludedDomains: Array.from(extensionState.excludedDomains),
      autoTranslate: extensionState.autoTranslate,
      translationStats: extensionState.translationStats
    });
  } catch (e) {
    console.error('[RussianLocalizer] Failed to save settings:', e);
  }
}

// Broadcast message to all content scripts
async function broadcastToContentScripts(message) {
  try {
    const tabs = await browser.tabs.query({});
    for (const tab of tabs) {
      if (tab.id) {
        try {
          await browser.tabs.sendMessage(tab.id, message);
        } catch (e) {
          // Ignore tabs without content script
        }
      }
    }
  } catch (e) {
    console.error('[RussianLocalizer] Broadcast failed:', e);
  }
}

// Update extension badge
function updateBadge(count) {
  if (count > 0) {
    browser.action.setBadgeText({ text: count > 99 ? '99+' : String(count) });
    browser.action.setBadgeBackgroundColor({ color: '#007AFF' });
    browser.action.setBadgeTextColor({ color: '#FFFFFF' });
  } else {
    browser.action.setBadgeText({ text: '' });
  }
}

// Get page info for current tab
async function getPageInfo(tabId) {
  try {
    const tab = await browser.tabs.get(tabId);
    const hostname = new URL(tab.url).hostname;
    
    // Check if we have translation info for this tab
    const response = await browser.tabs.sendMessage(tabId, { type: 'GET_PAGE_STATE' });
    
    return {
      url: tab.url,
      title: tab.title,
      hostname,
      isExcluded: extensionState.excludedDomains.has(hostname.replace(/^www\./, '')),
      ...response
    };
  } catch (e) {
    return { error: e.message };
  }
}

// Handle tab updates (navigation)
browser.tabs.onUpdated.addListener(async (tabId, changeInfo, tab) => {
  if (changeInfo.status === 'complete' && tab.url && !tab.url.startsWith('about:')) {
    const hostname = new URL(tab.url).hostname.replace(/^www\./, '');
    
    // Check if domain is excluded
    if (extensionState.excludedDomains.has(hostname)) {
      updateBadge(0);
      return;
    }
    
    // Auto-translate on page load if enabled
    if (extensionState.isEnabled && extensionState.autoTranslate) {
      try {
        await browser.tabs.sendMessage(tabId, { type: 'TRANSLATE_PAGE' });
      } catch (e) {
        // Content script might not be ready yet
        setTimeout(async () => {
          try {
            await browser.tabs.sendMessage(tabId, { type: 'TRANSLATE_PAGE' });
          } catch (e2) {
            // Ignore
          }
        }, 1000);
      }
    }
  }
});

// Handle tab activation
browser.tabs.onActivated.addListener(async (activeInfo) => {
  try {
    const tab = await browser.tabs.get(activeInfo.tabId);
    if (tab.url) {
      const response = await browser.tabs.sendMessage(tab.id, { type: 'GET_PAGE_STATE' });
      updateBadge(response?.translated || 0);
    }
  } catch (e) {
    updateBadge(0);
  }
});

// Handle extension icon click (if no popup)
browser.action.onClicked.addListener(async (tab) => {
  if (!tab.url || tab.url.startsWith('about:') || tab.url.startsWith('moz-extension:')) {
    return;
  }
  
  // Toggle translation for current tab
  try {
    const response = await browser.tabs.sendMessage(tab.id, { type: 'GET_PAGE_STATE' });
    const newState = !(response?.enabled ?? true);
    await browser.tabs.sendMessage(tab.id, { type: 'TOGGLE_TRANSLATION', enabled: newState });
    updateBadge(newState ? (response?.translated || 0) : 0);
  } catch (e) {
    console.error('[RussianLocalizer] Toggle failed:', e);
  }
});

// Handle storage changes (sync across devices)
browser.storage.onChanged.addListener((changes, area) => {
  if (area === 'sync') {
    console.log('[RussianLocalizer] Storage changed:', Object.keys(changes));
    loadSettings().then(() => {
      broadcastToContentScripts({ type: 'UPDATE_SETTINGS' });
    });
  }
});

// Handle native messaging host connection (for debugging)
browser.runtime.onConnectNative.addListener((port) => {
  console.log('[RussianLocalizer] Native host connected:', port.name);
  
  port.onDisconnect.addListener(() => {
    console.log('[RussianLocalizer] Native host disconnected');
  });
});

// Periodic stats cleanup (keep last 30 days)
setInterval(async () => {
  const thirtyDaysAgo = Date.now() - 30 * 24 * 60 * 60 * 1000;
  if (extensionState.translationStats.lastTranslation && 
      extensionState.translationStats.lastTranslation < thirtyDaysAgo) {
    extensionState.translationStats.pagesTranslated = 0;
    extensionState.translationStats.totalCharacters = 0;
    await saveSettings();
  }
}, 24 * 60 * 60 * 1000); // Daily

console.log('[RussianLocalizer] Background service worker started');