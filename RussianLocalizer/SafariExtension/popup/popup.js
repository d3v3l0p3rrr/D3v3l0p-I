/**
 * RussianLocalizer Popup Script
 * Handles popup UI interactions
 */

// DOM Elements
const elements = {
  mainToggle: document.getElementById('mainToggle'),
  statusText: document.getElementById('statusText'),
  pageInfo: document.getElementById('pageInfo'),
  translatedCount: document.getElementById('translatedCount'),
  pageLanguage: document.getElementById('pageLanguage'),
  targetLanguage: document.getElementById('targetLanguage'),
  translateBtn: document.getElementById('translateBtn'),
  revertBtn: document.getElementById('revertBtn'),
  excludeBtn: document.getElementById('excludeBtn'),
  excludeBtnText: document.getElementById('excludeBtnText'),
  languageSelect: document.getElementById('languageSelect'),
  optionsBtn: document.getElementById('optionsBtn')
};

// State
let currentTab = null;
let pageState = null;
let isExcluded = false;

// Initialize
document.addEventListener('DOMContentLoaded', async () => {
  await getCurrentTab();
  await loadState();
  setupEventListeners();
  updateUI();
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
      pageState = await browser.tabs.sendMessage(currentTab.id, { type: 'GET_PAGE_STATE' });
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
      autoTranslate: true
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
    
    updateUI();
  });
  
  // Translate button
  elements.translateBtn.addEventListener('click', async () => {
    if (!currentTab?.id) return;
    
    elements.translateBtn.disabled = true;
    elements.translateBtn.textContent = 'Перевод...';
    
    try {
      await browser.tabs.sendMessage(currentTab.id, { type: 'TRANSLATE_PAGE' });
      await loadState();
      updateUI();
    } catch (e) {
      console.error('Translate failed:', e);
    } finally {
      elements.translateBtn.disabled = false;
      elements.translateBtn.innerHTML = `
        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
          <path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/>
          <polyline points="14 2 14 8 20 8"/>
          <line x1="16" y1="13" x2="8" y2="13"/>
          <line x1="16" y1="17" x2="8" y2="17"/>
          <polyline points="10 9 9 9 8 9"/>
        </svg>
        Перевести страницу
      `;
    }
  });
  
  // Revert button
  elements.revertBtn.addEventListener('click', async () => {
    if (!currentTab?.id) return;
    
    elements.revertBtn.disabled = true;
    elements.revertBtn.textContent = 'Возврат...';
    
    try {
      await browser.tabs.sendMessage(currentTab.id, { type: 'REVERT_TRANSLATIONS' });
      await loadState();
      updateUI();
    } catch (e) {
      console.error('Revert failed:', e);
    } finally {
      elements.revertBtn.disabled = false;
      elements.revertBtn.innerHTML = `
        <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">
          <path d="M3 7v13a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V9"/>
          <path d="M7 7l5-5 5 5"/>
        </svg>
        Вернуть оригинал
      `;
    }
  });
  
  // Exclude/Include domain button
  elements.excludeBtn.addEventListener('click', async () => {
    if (!currentTab?.url) return;
    
    const url = new URL(currentTab.url);
    const domain = url.hostname.replace(/^www\./, '');
    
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
}

/**
 * Update UI based on current state
 */
function updateUI() {
  // Main toggle
  elements.mainToggle.checked = extensionState.isEnabled;
  elements.statusText.textContent = extensionState.isEnabled ? 'Активен' : 'Отключен';
  elements.statusText.className = 'toggle-subtext ' + (extensionState.isEnabled ? 'enabled' : 'disabled');
  
  // Page info
  if (pageState && currentTab?.url) {
    elements.pageInfo.style.display = 'block';
    elements.translatedCount.textContent = pageState.translated || 0;
    elements.pageLanguage.textContent = getLanguageName(pageState.pageLanguage) || 'Неизвестен';
    elements.targetLanguage.textContent = getLanguageName(extensionState.targetLanguage);
    
    // Buttons state
    const hasTranslations = (pageState.translated || 0) > 0;
    elements.translateBtn.disabled = !extensionState.isEnabled || isExcluded;
    elements.revertBtn.disabled = !hasTranslations || !extensionState.isEnabled;
    
    // Exclude button
    elements.excludeBtn.style.display = 'inline-flex';
    isExcluded = extensionState.excludedDomains.some(d => 
      currentTab.url.includes(d)
    );
    
    if (isExcluded) {
      elements.excludeBtn.classList.add('btn-secondary');
      elements.excludeBtn.classList.remove('btn-danger');
      elements.excludeBtnText.textContent = 'Разрешить сайт';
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
      elements.excludeBtnText.textContent = 'Исключить сайт';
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
    elements.translateBtn.disabled = true;
    elements.revertBtn.disabled = true;
    elements.excludeBtn.style.display = 'none';
  }
  
  // Language selector
  elements.languageSelect.value = extensionState.targetLanguage;
  
  // Disable everything if on restricted page
  if (currentTab?.url && (currentTab.url.startsWith('about:') || currentTab.url.startsWith('moz-extension:'))) {
    elements.mainToggle.disabled = true;
    elements.translateBtn.disabled = true;
    elements.revertBtn.disabled = true;
    elements.excludeBtn.disabled = true;
    elements.languageSelect.disabled = true;
    elements.statusText.textContent = 'Недоступно на этой странице';
  }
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

// Store extension state
let extensionState = {
  isEnabled: true,
  targetLanguage: 'ru',
  excludedDomains: [],
  autoTranslate: true
};

// Handle messages from background
browser.runtime.onMessage.addListener((message) => {
  if (message.type === 'TRANSLATION_COMPLETE' || message.type === 'TRANSLATION_REVERTED') {
    loadState().then(updateUI);
  }
});

console.log('[RussianLocalizer] Popup loaded');