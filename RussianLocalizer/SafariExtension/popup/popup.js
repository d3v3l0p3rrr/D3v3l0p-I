/**
 * RussianLocalizer Popup Script - Production Version
 * Handles popup UI interactions with all required features
 */

// DOM Elements
const elements = {
  mainToggle: document.getElementById('mainToggle'),
  statusText: document.getElementById('statusText'),
  statusIndicators: document.getElementById('statusIndicators'),
  nativeStatus: document.getElementById('nativeStatus'),
  queueStatus: document.getElementById('queueStatus'),
  pageInfo: document.getElementById('pageInfo'),
  translatedCount: document.getElementById('translatedCount'),
  pageLanguage: document.getElementById('pageLanguage'),
  targetLanguage: document.getElementById('targetLanguage'),
  charsTranslated: document.getElementById('charsTranslated'),
  translateBtn: document.getElementById('translateBtn'),
  revertBtn: document.getElementById('revertBtn'),
  excludeBtn: document.getElementById('excludeBtn'),
  excludeBtnText: document.getElementById('excludeBtnText'),
  translateSelectionBtn: document.getElementById('translateSelectionBtn'),
  languageSelect: document.getElementById('languageSelect'),
  optionsBtn: document.getElementById('optionsBtn'),
  statPages: document.getElementById('statPages'),
  statChars: document.getElementById('statChars'),
  statToday: document.getElementById('statToday'),
  statsSection: document.getElementById('statsSection')
};

// State
let currentTab = null;
let pageState = null;
let extensionState = null;
let isExcluded = false;
let updateInterval = null;

// Initialize
document.addEventListener('DOMContentLoaded', async () => {
  await getCurrentTab();
  await loadState();
  setupEventListeners();
  updateUI();
  startPeriodicUpdate();
});

// Cleanup on unload
window.addEventListener('beforeunload', () => {
  if (updateInterval) clearInterval(updateInterval);
});

/**
 * Get current active tab
 */
async function getCurrentTab() {
  const tabs = await browser.tabs.query({ active: true, currentWindow: true });
  currentTab = tabs[0];
}

/**
 * Load state from background
 */
async function loadState() {
  try {
    // Get extension state
    const response = await browser.runtime.sendMessage({ type: 'GET_STATE' });
    extensionState = response;
    
    // Get page-specific state
    if (currentTab?.id) {
      try {
        pageState = await browser.tabs.sendMessage(currentTab.id, { type: 'GET_PAGE_STATE' });
      } catch (e) {
        // Content script might not be loaded
        pageState = { translated: 0, enabled: true, pageLanguage: 'unknown' };
      }
      
      isExcluded = extensionState.excludedDomains.some(d => 
        currentTab.url.includes(d)
      );
    }
  } catch (e) {
    console.error('Failed to load state:', e);
    extensionState = {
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
  }
}

/**
 * Setup event listeners
 */
function setupEventListeners() {
  // Main toggle
  elements.mainToggle.addEventListener('change', async () => {
    const enabled = elements.mainToggle.checked;
    await browser.runtime.sendMessage({
      type: 'TOGGLE_TRANSLATION',
      enabled
    });
    
    if (currentTab?.id) {
      await browser.tabs.sendMessage(currentTab.id, {
        type: 'TOGGLE_TRANSLATION',
        enabled
      });
    }
    
    extensionState.isEnabled = enabled;
    updateUI();
  });
  
  // Translate button
  elements.translateBtn.addEventListener('click', async () => {
    if (!currentTab?.id) return;
    
    setButtonLoading(elements.translateBtn, true, 'Перевод...');
    
    try {
      await browser.tabs.sendMessage(currentTab.id, { type: 'TRANSLATE_PAGE' });
      // Wait a bit for translation to complete
      await sleep(500);
      await loadState();
      updateUI();
    } catch (e) {
      console.error('Translate failed:', e);
      showError('Не удалось перевести страницу');
    } finally {
      setButtonLoading(elements.translateBtn, false);
    }
  });
  
  // Revert button
  elements.revertBtn.addEventListener('click', async () => {
    if (!currentTab?.id) return;
    
    setButtonLoading(elements.revertBtn, true, 'Возврат...');
    
    try {
      await browser.tabs.sendMessage(currentTab.id, { type: 'REVERT_TRANSLATIONS' });
      await loadState();
      updateUI();
    } catch (e) {
      console.error('Revert failed:', e);
      showError('Не удалось вернуть оригинал');
    } finally {
      setButtonLoading(elements.revertBtn, false);
    }
  });
  
  // Exclude/Include domain button
  elements.excludeBtn.addEventListener('click', async () => {
    if (!currentTab?.url) return;
    
    const url = new URL(currentTab.url);
    const domain = url.hostname.replace(/^www\./, '');
    
    setButtonLoading(elements.excludeBtn, true, isExcluded ? 'Разрешение...' : 'Исключение...');
    
    try {
      if (isExcluded) {
        await browser.runtime.sendMessage({
          type: 'INCLUDE_DOMAIN',
          domain,
          reload: true
        });
      } else {
        await browser.runtime.sendMessage({
          type: 'EXCLUDE_DOMAIN',
          domain,
          reload: true
        });
      }
      window.close(); // Close popup, page will reload
    } catch (e) {
      console.error('Exclude/Include failed:', e);
      showError('Не удалось изменить настройки сайта');
    } finally {
      setButtonLoading(elements.excludeBtn, false);
    }
  });
  
  // Translate selection button
  elements.translateSelectionBtn.addEventListener('click', async () => {
    if (!currentTab?.id) return;
    
    try {
      // Get selected text from content script
      const response = await browser.tabs.sendMessage(currentTab.id, { 
        type: 'GET_SELECTION' 
      });
      
      if (response?.text) {
        await browser.runtime.sendMessage({
          type: 'TRANSLATE_SELECTION',
          text: response.text
        });
      } else {
        showError('Нет выделенного текста');
      }
    } catch (e) {
      console.error('Selection translate failed:', e);
      showError('Не удалось перевести выделенное');
    }
  });
  
  // Language selector
  elements.languageSelect.addEventListener('change', async () => {
    const newLanguage = elements.languageSelect.value;
    
    await browser.runtime.sendMessage({
      type: 'UPDATE_SETTINGS',
      settings: { targetLanguage: newLanguage }
    });
    
    if (currentTab?.id) {
      await browser.tabs.sendMessage(currentTab.id, { type: 'UPDATE_SETTINGS' });
    }
    
    extensionState.targetLanguage = newLanguage;
    updateUI();
  });
  
  // Options button
  elements.optionsBtn.addEventListener('click', () => {
    browser.runtime.openOptionsPage();
    window.close();
  });
  
  // Handle messages from background
  browser.runtime.onMessage.addListener((message) => {
    if (message.type === 'TRANSLATION_COMPLETE' || 
        message.type === 'TRANSLATION_REVERTED' ||
        message.type === 'TRANSLATION_STATUS') {
      loadState().then(updateUI);
    }
  });
}

/**
 * Update UI based on current state
 */
function updateUI() {
  if (!extensionState) return;
  
  // Main toggle
  elements.mainToggle.checked = extensionState.isEnabled;
  elements.statusText.textContent = extensionState.isEnabled ? 'Активен' : 'Отключен';
  elements.statusText.className = 'toggle-subtext ' + (extensionState.isEnabled ? 'enabled' : 'disabled');
  
  // Status indicators
  elements.statusIndicators.style.display = 'flex';
  elements.nativeStatus.className = 'indicator ' + (extensionState.nativeConnected ? 'active' : 'error');
  elements.nativeStatus.title = extensionState.nativeConnected 
    ? 'Нативный хост подключен' 
    : 'Нативный хост недоступен';
  
  const queueSize = extensionState.queueSize || 0;
  elements.queueStatus.className = 'indicator ' + (queueSize > 0 ? 'warning' : 'active');
  elements.queueStatus.title = queueSize > 0 
    ? `В очереди: ${queueSize} переводов` 
    : 'Очередь пуста';
  
  // Page info
  if (pageState && currentTab?.url) {
    elements.pageInfo.style.display = 'block';
    elements.statsSection.style.display = 'block';
    
    elements.translatedCount.textContent = pageState.translated || 0;
    elements.pageLanguage.textContent = getLanguageName(pageState.pageLanguage) || 'Неизвестен';
    elements.targetLanguage.textContent = getLanguageName(extensionState.targetLanguage);
    elements.charsTranslated.textContent = formatNumber(pageState.characters || 0);
    
    // Buttons state
    const hasTranslations = (pageState.translated || 0) > 0;
    const isRestrictedPage = isRestrictedUrl(currentTab.url);
    
    elements.translateBtn.disabled = !extensionState.isEnabled || isExcluded || isRestrictedPage;
    elements.revertBtn.disabled = !hasTranslations || !extensionState.isEnabled || isRestrictedPage;
    elements.translateSelectionBtn.disabled = isRestrictedPage;
    
    // Exclude button
    elements.excludeBtn.style.display = 'inline-flex';
    isExcluded = extensionState.excludedDomains.some(d => 
      currentTab.url.includes(d)
    );
    
    if (isExcluded) {
      elements.excludeBtn.classList.add('btn-secondary');
      elements.excludeBtn.classList.remove('btn-danger');
      elements.excludeBtn.innerHTML = `
        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
          <path d="M22 11.08V12a10 10 0 1 1-5.93-9.14"/>
          <polyline points="22 4 12 14.01 9 11.01"/>
        </svg>
        Разрешить сайт
      `;
    } else {
      elements.excludeBtn.classList.remove('btn-secondary');
      elements.excludeBtn.classList.add('btn-danger');
      elements.excludeBtn.innerHTML = `
        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
          <circle cx="12" cy="12" r="10"/>
          <line x1="15" y1="9" x2="9" y2="15"/>
          <line x1="9" y1="9" x2="15" y2="15"/>
        </svg>
        Исключить сайт
      `;
    }
  } else {
    elements.pageInfo.style.display = 'none';
    elements.statsSection.style.display = 'none';
    elements.translateBtn.disabled = true;
    elements.revertBtn.disabled = true;
    elements.translateSelectionBtn.disabled = true;
    elements.excludeBtn.style.display = 'none';
  }
  
  // Language selector
  elements.languageSelect.value = extensionState.targetLanguage;
  
  // Stats
  const stats = extensionState.translationStats || {};
  elements.statPages.textContent = formatNumber(stats.pagesTranslated || 0);
  elements.statChars.textContent = formatNumber(stats.totalCharacters || 0);
  elements.statToday.textContent = formatNumber(stats.dailyCount || 0);
  
  // Disable everything if on restricted page
  if (currentTab?.url && isRestrictedUrl(currentTab.url)) {
    elements.mainToggle.disabled = true;
    elements.translateBtn.disabled = true;
    elements.revertBtn.disabled = true;
    elements.excludeBtn.disabled = true;
    elements.translateSelectionBtn.disabled = true;
    elements.languageSelect.disabled = true;
    elements.statusText.textContent = 'Недоступно на этой странице';
    elements.statusText.className = 'toggle-subtext disabled';
  }
}

/**
 * Check if URL is restricted (browser internal pages)
 */
function isRestrictedUrl(url) {
  return url.startsWith('about:') || 
         url.startsWith('moz-extension:') || 
         url.startsWith('chrome-extension:') ||
         url.startsWith('safari-extension:') ||
         url.startsWith('edge-extension:') ||
         url.startsWith('https://addons.mozilla.org') ||
         url.startsWith('https://chrome.google.com/webstore');
}

/**
 * Start periodic UI update
 */
function startPeriodicUpdate() {
  updateInterval = setInterval(async () => {
    await loadState();
    updateUI();
  }, 2000);
}

/**
 * Set button loading state
 */
function setButtonLoading(button, loading, loadingText = '') {
  if (loading) {
    button.disabled = true;
    button.dataset.originalHtml = button.innerHTML;
    button.innerHTML = `
      <svg class="spinner" width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
        <circle cx="12" cy="12" r="10" stroke-opacity="0.25"/>
        <path d="M12 2a10 10 0 0 1 10 10" stroke-opacity="1">
          <animateTransform attributeName="transform" type="rotate" from="0 12 12" to="360 12 12" dur="1s" repeatCount="indefinite"/>
        </path>
      </svg>
      ${loadingText}
    `;
  } else {
    button.disabled = false;
    if (button.dataset.originalHtml) {
      button.innerHTML = button.dataset.originalHtml;
      delete button.dataset.originalHtml;
    }
  }
}

/**
 * Show error toast
 */
function showError(message) {
  // Remove existing toast
  const existing = document.getElementById('rl-toast');
  if (existing) existing.remove();
  
  const toast = document.createElement('div');
  toast.id = 'rl-toast';
  toast.style.cssText = `
    position: fixed;
    bottom: 12px;
    left: 50%;
    transform: translateX(-50%) translateY(100px);
    background: var(--danger-color);
    color: white;
    padding: 10px 16px;
    border-radius: var(--radius-sm);
    box-shadow: var(--shadow-md);
    z-index: 10000;
    font-size: 12px;
    font-weight: 500;
    opacity: 0;
    transition: all 0.3s ease;
  `;
  toast.textContent = message;
  
  document.body.appendChild(toast);
  
  // Animate in
  requestAnimationFrame(() => {
    toast.style.transform = 'translateX(-50%) translateY(0)';
    toast.style.opacity = '1';
  });
  
  // Auto-remove after 3 seconds
  setTimeout(() => {
    toast.style.transform = 'translateX(-50%) translateY(100px)';
    toast.style.opacity = '0';
    setTimeout(() => toast.remove(), 300);
  }, 3000);
}

/**
 * Get language display name from code
 */
function getLanguageName(code) {
  const names = {
    'ru': 'Русский',
    'en': 'English',
    'es': 'Español',
    'fr': 'Français',
    'de': 'Deutsch',
    'it': 'Italiano',
    'pt': 'Português',
    'zh': '中文',
    'ja': '日本語',
    'ko': '한국어',
    'auto': 'Авто',
    'unknown': 'Неизвестен'
  };
  return names[code] || code;
}

/**
 * Format number with spaces
 */
function formatNumber(num) {
  if (num >= 1000000) {
    return (num / 1000000).toFixed(1) + 'M';
  }
  if (num >= 1000) {
    return (num / 1000).toFixed(1) + 'K';
  }
  return String(num);
}

/**
 * Utility: sleep
 */
function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

console.log('[RussianLocalizer] Popup loaded');