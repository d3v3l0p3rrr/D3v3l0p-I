/**
 * RussianLocalizer Background Service Worker - Production Version
 * Handles extension lifecycle, settings sync, native messaging coordination
 * Message queue for offline translation, App Groups storage sync
 */

// Extension state
let extensionState = {
  isEnabled: true,
  targetLanguage: 'ru',
  excludedDomains: new Set(),
  autoTranslate: true,
  visualIndicator: true,
  batchSize: 50,
  debounceMs: 500,
  translationStats: {
    pagesTranslated: 0,
    totalCharacters: 0,
    lastTranslation: null,
    dailyCount: 0,
    dailyReset: Date.now()
  }
};

// Message queue for offline translation
let messageQueue = [];
const MAX_QUEUE_SIZE = 1000;
let isProcessingQueue = false;

// Native messaging connection
let nativePort = null;
let nativePortReconnectAttempts = 0;
const MAX_NATIVE_RECONNECT = 10;
let nativeHeartbeatInterval = null;

// App Groups identifier (configured in Xcode)
const APP_GROUP_ID = 'group.com.russianlocalizer';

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
  
  // Initialize native messaging
  setupNativeMessaging();
});

// Load settings from storage (sync + local + App Groups)
async function loadSettings() {
  try {
    // Try App Groups first (for iOS/macOS shared container)
    let appGroupData = null;
    try {
      // Note: In Safari Web Extension, App Groups access is via native messaging host
      // This is a placeholder for when native host provides shared data
    } catch (e) {
      // Ignore, fall back to browser storage
    }
    
    const result = await browser.storage.sync.get([
      'isEnabled',
      'targetLanguage',
      'excludedDomains',
      'autoTranslate',
      'visualIndicator',
      'batchSize',
      'debounceMs',
      'translationStats'
    ]);
    
    extensionState.isEnabled = result.isEnabled ?? true;
    extensionState.targetLanguage = result.targetLanguage ?? 'ru';
    extensionState.excludedDomains = new Set(result.excludedDomains ?? []);
    extensionState.autoTranslate = result.autoTranslate ?? true;
    extensionState.visualIndicator = result.visualIndicator ?? true;
    extensionState.batchSize = result.batchSize ?? 50;
    extensionState.debounceMs = result.debounceMs ?? 500;
    extensionState.translationStats = result.translationStats ?? {
      pagesTranslated: 0,
      totalCharacters: 0,
      lastTranslation: null,
      dailyCount: 0,
      dailyReset: Date.now()
    };
    
    // Check daily reset
    const now = Date.now();
    const DAY_MS = 24 * 60 * 60 * 1000;
    if (now - extensionState.translationStats.dailyReset > DAY_MS) {
      extensionState.translationStats.dailyCount = 0;
      extensionState.translationStats.dailyReset = now;
    }
    
    console.log('[RussianLocalizer] Settings loaded:', {
      ...extensionState,
      excludedDomains: Array.from(extensionState.excludedDomains)
    });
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
    visualIndicator: true,
    batchSize: 50,
    debounceMs: 500,
    translationStats: {
      pagesTranslated: 0,
      totalCharacters: 0,
      lastTranslation: null,
      dailyCount: 0,
      dailyReset: Date.now()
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

// Setup native messaging connection with reconnection and heartbeat
function setupNativeMessaging() {
  try {
    nativePort = browser.runtime.connectNative('com.russianlocalizer.nativehost');
    
    nativePort.onMessage.addListener(handleNativeMessage);
    
    nativePort.onDisconnect.addListener(() => {
      console.log('[RussianLocalizer] Native messaging disconnected');
      nativePort = null;
      stopNativeHeartbeat();
      scheduleNativeReconnect();
    });
    
    // Start heartbeat
    startNativeHeartbeat();
    
    console.log('[RussianLocalizer] Native messaging connected');
    nativePortReconnectAttempts = 0;
    
    // Process queued messages
    processMessageQueue();
  } catch (e) {
    console.error('[RussianLocalizer] Native messaging connection failed:', e);
    scheduleNativeReconnect();
  }
}

function scheduleNativeReconnect() {
  if (nativePortReconnectAttempts >= MAX_NATIVE_RECONNECT) {
    console.error('[RussianLocalizer] Max native reconnect attempts reached');
    // Notify UI that native host is unavailable
    broadcastToContentScripts({ type: 'NATIVE_HOST_UNAVAILABLE' });
    return;
  }
  
  const delay = Math.min(1000 * Math.pow(2, nativePortReconnectAttempts), 30000);
  nativePortReconnectAttempts++;
  
  console.log(`[RussianLocalizer] Scheduling native reconnect in ${delay}ms (attempt ${nativePortReconnectAttempts})`);
  setTimeout(() => {
    setupNativeMessaging();
  }, delay);
}

function startNativeHeartbeat() {
  if (nativeHeartbeatInterval) return;
  
  nativeHeartbeatInterval = setInterval(async () => {
    if (!nativePort) return;
    
    try {
      const response = await sendNativeMessage({ type: 'PING' }, 5000);
      if (!response || response.status !== 'ok') {
        throw new Error('Heartbeat failed');
      }
    } catch (e) {
      console.warn('[RussianLocalizer] Native heartbeat failed:', e);
      nativePort = null;
      stopNativeHeartbeat();
      scheduleNativeReconnect();
    }
  }, 30000);
}

function stopNativeHeartbeat() {
  if (nativeHeartbeatInterval) {
    clearInterval(nativeHeartbeatInterval);
    nativeHeartbeatInterval = null;
  }
}

function sendNativeMessage(message, timeoutMs = 30000) {
  return new Promise((resolve, reject) => {
    if (!nativePort) {
      // Queue message for later
      queueMessage(message);
      reject(new Error('Native port not connected'));
      return;
    }
    
    const messageId = Date.now() + Math.random();
    const timeout = setTimeout(() => {
      reject(new Error('Native messaging timeout'));
    }, timeoutMs);
    
    const handler = (response) => {
      if (response.id === messageId) {
        nativePort.onMessage.removeListener(handler);
        clearTimeout(timeout);
        if (response.error) {
          reject(new Error(response.error));
        } else {
          resolve(response.data);
        }
      }
    };
    
    nativePort.onMessage.addListener(handler);
    nativePort.postMessage({ ...message, id: messageId });
  });
}

function handleNativeMessage(response) {
  // Handled by promise resolvers in sendNativeMessage
  // Also handle async notifications from native host
  if (response.method === 'translationProgress') {
    broadcastToContentScripts({
      type: 'TRANSLATION_PROGRESS',
      progress: response.params
    });
  }
}

// Message queue for offline translation
function queueMessage(message) {
  if (messageQueue.length >= MAX_QUEUE_SIZE) {
    messageQueue.shift(); // Remove oldest
  }
  messageQueue.push({
    message,
    timestamp: Date.now(),
    retries: 0
  });
  console.log('[RussianLocalizer] Message queued, queue size:', messageQueue.length);
}

async function processMessageQueue() {
  if (isProcessingQueue || !nativePort || messageQueue.length === 0) return;
  
  isProcessingQueue = true;
  console.log('[RussianLocalizer] Processing message queue, size:', messageQueue.length);
  
  while (messageQueue.length > 0 && nativePort) {
    const queued = messageQueue.shift();
    try {
      await sendNativeMessage(queued.message);
    } catch (e) {
      console.warn('[RussianLocalizer] Queued message failed:', e);
      // Re-queue with retry count
      if (queued.retries < 3) {
        messageQueue.unshift({ ...queued, retries: queued.retries + 1 });
      }
      break; // Stop processing on failure
    }
  }
  
  isProcessingQueue = false;
}

// Handle messages from content scripts and popup
browser.runtime.onMessage.addListener((message, sender, sendResponse) => {
  console.log('[RussianLocalizer] Background received:', message.type);
  
  switch (message.type) {
    case 'GET_STATE':
      sendResponse({
        ...extensionState,
        excludedDomains: Array.from(extensionState.excludedDomains),
        queueSize: messageQueue.length,
        nativeConnected: !!nativePort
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
      extensionState.translationStats.dailyCount++;
      extensionState.translationStats.lastTranslation = Date.now();
      extensionState.translationStats.totalCharacters += message.characters || 0;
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
      
    case 'QUEUE_TRANSLATION':
      // Queue translation request for offline processing
      queueMessage(message.payload);
      sendResponse({ success: true, queued: true });
      return true;
      
    case 'FLUSH_QUEUE':
      processMessageQueue();
      sendResponse({ success: true });
      return true;
      
    case 'GET_QUEUE_STATUS':
      sendResponse({ 
        queueSize: messageQueue.length, 
        nativeConnected: !!nativePort 
      });
      break;
      
    case 'SYNC_APP_GROUPS':
      // Request sync with main app via native messaging
      syncWithAppGroups().then(result => sendResponse(result));
      return true;
  }
  
  return true;
});

// Save settings to storage (sync + local)
async function saveSettings() {
  try {
    await browser.storage.sync.set({
      isEnabled: extensionState.isEnabled,
      targetLanguage: extensionState.targetLanguage,
      excludedDomains: Array.from(extensionState.excludedDomains),
      autoTranslate: extensionState.autoTranslate,
      visualIndicator: extensionState.visualIndicator,
      batchSize: extensionState.batchSize,
      debounceMs: extensionState.debounceMs,
      translationStats: extensionState.translationStats
    });
    
    // Also save to local storage for immediate access
    await browser.storage.local.set({
      lastSync: Date.now()
    });
  } catch (e) {
    console.error('[RussianLocalizer] Failed to save settings:', e);
  }
}

// Sync with main app via App Groups (through native messaging host)
async function syncWithAppGroups() {
  try {
    if (!nativePort) {
      return { success: false, error: 'Native host not connected' };
    }
    
    const response = await sendNativeMessage({
      type: 'SYNC_APP_GROUPS',
      data: {
        settings: {
          isEnabled: extensionState.isEnabled,
          targetLanguage: extensionState.targetLanguage,
          excludedDomains: Array.from(extensionState.excludedDomains),
          autoTranslate: extensionState.autoTranslate,
          visualIndicator: extensionState.visualIndicator,
          batchSize: extensionState.batchSize,
          debounceMs: extensionState.debounceMs
        },
        stats: extensionState.translationStats
      }
    });
    
    return { success: true, data: response };
  } catch (e) {
    console.error('[RussianLocalizer] App Groups sync failed:', e);
    return { success: false, error: e.message };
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

// Periodic queue processing
setInterval(() => {
  if (nativePort && messageQueue.length > 0) {
    processMessageQueue();
  }
}, 10000); // Every 10 seconds

console.log('[RussianLocalizer] Background service worker started');