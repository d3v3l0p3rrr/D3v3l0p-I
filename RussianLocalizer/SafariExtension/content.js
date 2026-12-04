/**
 * RussianLocalizer Content Script
 * Walks DOM, translates text nodes via native messaging, preserves layout
 * Handles SPA dynamic content with MutationObserver
 */

// Configuration constants
const CONFIG = {
  BATCH_SIZE: 50,
  BATCH_DELAY_MS: 100,
  MIN_TEXT_LENGTH: 2,
  MAX_TEXT_LENGTH: 5000,
  TRANSLATION_DELAY_MS: 300,
  OBSERVER_DEBOUNCE_MS: 500,
  EXCLUDED_TAGS: new Set([
    'SCRIPT', 'STYLE', 'NOSCRIPT', 'TEXTAREA', 'INPUT', 'SELECT',
    'OPTION', 'CODE', 'PRE', 'SVG', 'CANVAS', 'IFRAME', 'OBJECT',
    'EMBED', 'VIDEO', 'AUDIO', 'SOURCE', 'TRACK', 'MAP', 'AREA',
    'MATH', 'TEMPLATE', 'SLOT'
  ]),
  EXCLUDED_ATTRS: new Set(['data-rl-translated', 'data-rl-original', 'data-rl-pending']),
  RTL_LANGUAGES: new Set(['ar', 'he', 'fa', 'ur', 'yi']),
  TARGET_LANGUAGE: 'ru'
};

// State
let nativePort = null;
let isTranslating = false;
let translationEnabled = true;
let excludedDomains = new Set();
let pendingTranslations = new Map(); // textNode -> { original, translation, element }
let observer = null;
let translationQueue = [];
let isProcessingQueue = false;
let pageLanguage = null;
let currentBatchId = 0;

// Initialize on load
(async function init() {
  await loadSettings();
  await detectPageLanguage();
  setupNativeMessaging();
  setupMessageListener();
  startTranslation();
  observeDOM();
})();

/**
 * Load settings from storage
 */
async function loadSettings() {
  try {
    const result = await browser.storage.sync.get([
      'translationEnabled',
      'excludedDomains',
      'targetLanguage',
      'autoTranslate'
    ]);
    translationEnabled = result.translationEnabled ?? true;
    excludedDomains = new Set(result.excludedDomains ?? []);
    CONFIG.TARGET_LANGUAGE = result.targetLanguage ?? 'ru';
    if (result.autoTranslate === false) {
      translationEnabled = false;
    }
    console.log('[RussianLocalizer] Settings loaded:', {
      translationEnabled,
      excludedDomains: Array.from(excludedDomains),
      targetLanguage: CONFIG.TARGET_LANGUAGE
    });
  } catch (e) {
    console.error('[RussianLocalizer] Failed to load settings:', e);
  }
}

/**
 * Detect page language from html lang attribute or meta tags
 */
async function detectPageLanguage() {
  const htmlLang = document.documentElement.lang || document.documentElement.getAttribute('lang');
  if (htmlLang) {
    pageLanguage = htmlLang.split('-')[0].toLowerCase();
    return;
  }
  
  const metaLang = document.querySelector('meta[http-equiv="content-language"], meta[name="language"]');
  if (metaLang) {
    pageLanguage = metaLang.getAttribute('content')?.split('-')[0]?.toLowerCase();
    return;
  }
  
  // Fallback: analyze text content
  pageLanguage = await detectLanguageFromContent();
}

async function detectLanguageFromContent() {
  // Sample text from page for language detection
  const walker = document.createTreeWalker(
    document.body,
    NodeFilter.SHOW_TEXT,
    {
      acceptNode: (node) => {
        const text = node.textContent.trim();
        return text.length > 20 ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT;
      }
    }
  );
  
  let sampleText = '';
  let node;
  while ((node = walker.nextNode()) && sampleText.length < 1000) {
    sampleText += node.textContent + ' ';
  }
  
  if (sampleText.length > 100) {
    try {
      const response = await sendNativeMessage({
        type: 'DETECT_LANGUAGE',
        text: sampleText.substring(0, 1000)
      });
      return response?.language ?? 'unknown';
    } catch (e) {
      console.warn('[RussianLocalizer] Language detection failed:', e);
    }
  }
  return 'unknown';
}

/**
 * Setup native messaging connection to Swift host
 */
function setupNativeMessaging() {
  try {
    nativePort = browser.runtime.connectNative('com.russianlocalizer.nativehost');
    
    nativePort.onMessage.addListener(handleNativeResponse);
    
    nativePort.onDisconnect.addListener(() => {
      console.log('[RussianLocalizer] Native messaging disconnected');
      nativePort = null;
      // Attempt reconnect after delay
      setTimeout(setupNativeMessaging, 5000);
    });
    
    console.log('[RussianLocalizer] Native messaging connected');
  } catch (e) {
    console.error('[RussianLocalizer] Native messaging connection failed:', e);
    // Retry after delay
    setTimeout(setupNativeMessaging, 5000);
  }
}

/**
 * Send message to native host
 */
function sendNativeMessage(message) {
  return new Promise((resolve, reject) => {
    if (!nativePort) {
      reject(new Error('Native port not connected'));
      return;
    }
    
    const messageId = Date.now() + Math.random();
    const timeout = setTimeout(() => {
      reject(new Error('Native messaging timeout'));
    }, 30000);
    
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

/**
 * Handle responses from native host
 */
function handleNativeResponse(response) {
  // Handled by promise resolvers in sendNativeMessage
}

/**
 * Setup listener for messages from popup/background
 */
function setupMessageListener() {
  browser.runtime.onMessage.addListener((message, sender, sendResponse) => {
    switch (message.type) {
      case 'TOGGLE_TRANSLATION':
        translationEnabled = message.enabled;
        if (translationEnabled) {
          startTranslation();
        } else {
          revertAllTranslations();
        }
        sendResponse({ success: true });
        break;
        
      case 'TRANSLATE_PAGE':
        startTranslation();
        sendResponse({ success: true });
        break;
        
      case 'REVERT_TRANSLATIONS':
        revertAllTranslations();
        sendResponse({ success: true });
        break;
        
      case 'UPDATE_SETTINGS':
        loadSettings().then(() => sendResponse({ success: true }));
        return true; // async
        
      case 'GET_PAGE_STATE':
        sendResponse({
          translated: pendingTranslations.size,
          enabled: translationEnabled,
          pageLanguage
        });
        break;
        
      case 'EXCLUDE_DOMAIN':
        excludedDomains.add(message.domain);
        saveExcludedDomains();
        if (message.reload) location.reload();
        sendResponse({ success: true });
        break;
        
      case 'INCLUDE_DOMAIN':
        excludedDomains.delete(message.domain);
        saveExcludedDomains();
        if (message.reload) location.reload();
        sendResponse({ success: true });
        break;
    }
    return true;
  });
}

/**
 * Save excluded domains to storage
 */
async function saveExcludedDomains() {
  await browser.storage.sync.set({ excludedDomains: Array.from(excludedDomains) });
}

/**
 * Check if current domain is excluded
 */
function isDomainExcluded() {
  const hostname = window.location.hostname.replace(/^www\./, '');
  return excludedDomains.has(hostname) || 
         Array.from(excludedDomains).some(d => hostname.endsWith('.' + d));
}

/**
 * Main translation entry point
 */
async function startTranslation() {
  if (!translationEnabled || isDomainExcluded()) {
    console.log('[RussianLocalizer] Translation disabled or domain excluded');
    return;
  }
  
  if (isTranslating) {
    console.log('[RussianLocalizer] Translation already in progress');
    return;
  }
  
  isTranslating = true;
  console.log('[RussianLocalizer] Starting translation...');
  
  try {
    const textNodes = collectTextNodes(document.body);
    console.log(`[RussianLocalizer] Found ${textNodes.length} text nodes`);
    
    if (textNodes.length > 0) {
      await processTextNodes(textNodes);
    }
    
    // Notify background of completion
    browser.runtime.sendMessage({
      type: 'TRANSLATION_COMPLETE',
      count: pendingTranslations.size
    });
  } catch (e) {
    console.error('[RussianLocalizer] Translation failed:', e);
  } finally {
    isTranslating = false;
  }
}

/**
 * Collect all translatable text nodes in the document
 */
function collectTextNodes(root) {
  const textNodes = [];
  const walker = document.createTreeWalker(
    root,
    NodeFilter.SHOW_TEXT,
    {
      acceptNode: (node) => isTranslatableNode(node) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT
    }
  );
  
  let node;
  while ((node = walker.nextNode())) {
    textNodes.push(node);
  }
  
  return textNodes;
}

/**
 * Check if a text node should be translated
 */
function isTranslatableNode(textNode) {
  // Skip empty or whitespace-only
  const text = textNode.textContent.trim();
  if (text.length < CONFIG.MIN_TEXT_LENGTH || text.length > CONFIG.MAX_TEXT_LENGTH) {
    return false;
  }
  
  // Skip if already translated or pending
  if (textNode.hasAttribute('data-rl-translated') || 
      textNode.hasAttribute('data-rl-pending')) {
    return false;
  }
  
  // Skip if parent is excluded tag
  let parent = textNode.parentElement;
  while (parent) {
    if (CONFIG.EXCLUDED_TAGS.has(parent.tagName)) {
      return false;
    }
    // Skip if parent has translation attributes
    if (parent.hasAttribute('data-rl-translated') ||
        parent.hasAttribute('data-rl-original')) {
      return false;
    }
    // Skip contenteditable
    if (parent.isContentEditable) {
      return false;
    }
    parent = parent.parentElement;
  }
  
  // Skip if inside shadow DOM (unless we're in it)
  if (textNode.getRootNode() instanceof ShadowRoot) {
    return false;
  }
  
  // Skip numbers, URLs, emails, code-like text
  if (isNonTranslatableText(text)) {
    return false;
  }
  
  // Skip if mostly non-Latin/Cyrillic (already Russian)
  if (isLikelyRussian(text)) {
    return false;
  }
  
  return true;
}

/**
 * Check if text is non-translatable (numbers, URLs, code, etc.)
 */
function isNonTranslatableText(text) {
  // Pure numbers, dates, times
  if (/^[\d\s\.,:\/\-\+\(\)%$€£¥₽#@]*$/.test(text)) return true;
  
  // URLs
  if (/^https?:\/\//.test(text)) return true;
  if (/^[a-zA-Z0-9.-]+\.[a-z]{2,}(\/.*)?$/.test(text)) return true;
  
  // Emails
  if (/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(text)) return true;
  
  // Version numbers
  if (/^v?\d+(\.\d+)+(-.*)?$/.test(text)) return true;
  
  // Hashes/IDs
  if (/^[a-fA-F0-9]{8,}$/.test(text)) return true;
  if (/^[A-Za-z0-9+/=]{20,}$/.test(text)) return true; // Base64-like
  
  // CSS/JS-like
  if (/^[a-zA-Z-]+:\s*[^;]+;?$/.test(text)) return true;
  if (/^[\{\}\[\]\(\)\.,;:]+$/.test(text)) return true;
  
  // Single words that are likely UI elements
  if (/^(OK|Cancel|Save|Delete|Edit|View|Close|Open|Next|Prev|Back|Forward|Menu|Search|Settings|Profile|Login|Logout|Register|Submit|Reset|Apply|Confirm|Yes|No|Maybe|Loading|Error|Success|Warning|Info)$/i.test(text)) {
    return true;
  }
  
  return false;
}

/**
 * Check if text is likely already Russian
 */
function isLikelyRussian(text) {
  const cyrillicChars = (text.match(/[а-яё]/gi) || []).length;
  const latinChars = (text.match(/[a-z]/gi) || []).length;
  const totalLetters = cyrillicChars + latinChars;
  
  if (totalLetters === 0) return false;
  return (cyrillicChars / totalLetters) > 0.7;
}

/**
 * Process text nodes in batches
 */
async function processTextNodes(textNodes) {
  const batches = [];
  for (let i = 0; i < textNodes.length; i += CONFIG.BATCH_SIZE) {
    batches.push(textNodes.slice(i, i + CONFIG.BATCH_SIZE));
  }
  
  for (const batch of batches) {
    await translateBatch(batch);
    await sleep(CONFIG.BATCH_DELAY_MS);
  }
}

/**
 * Translate a batch of text nodes
 */
async function translateBatch(textNodes) {
  const texts = textNodes.map(node => node.textContent.trim());
  const validTexts = texts.filter(t => t.length >= CONFIG.MIN_TEXT_LENGTH);
  
  if (validTexts.length === 0) return;
  
  // Mark nodes as pending
  textNodes.forEach(node => {
    node.setAttribute('data-rl-pending', 'true');
    pendingTranslations.set(node, {
      original: node.textContent,
      element: node.parentElement
    });
  });
  
  try {
    const response = await sendNativeMessage({
      type: 'TRANSLATE_BATCH',
      texts: validTexts,
      sourceLanguage: pageLanguage !== 'ru' && pageLanguage !== 'unknown' ? pageLanguage : null,
      targetLanguage: CONFIG.TARGET_LANGUAGE
    });
    
    if (response && response.translations) {
      applyTranslations(textNodes, response.translations);
    }
  } catch (e) {
    console.error('[RussianLocalizer] Batch translation failed:', e);
    // Revert pending marks on failure
    textNodes.forEach(node => {
      node.removeAttribute('data-rl-pending');
      pendingTranslations.delete(node);
    });
  }
}

/**
 * Apply translations to text nodes
 */
function applyTranslations(textNodes, translations) {
  let translationIndex = 0;
  
  textNodes.forEach(node => {
    node.removeAttribute('data-rl-pending');
    
    const pending = pendingTranslations.get(node);
    if (!pending) return;
    
    const translation = translations[translationIndex++];
    if (!translation || translation === pending.original) {
      pendingTranslations.delete(node);
      return;
    }
    
    // Store original for revert
    node.setAttribute('data-rl-original', pending.original);
    node.setAttribute('data-rl-translated', 'true');
    node.setAttribute('data-rl-lang', CONFIG.TARGET_LANGUAGE);
    
    // Replace text content while preserving structure
    replaceTextContent(node, translation);
    
    pending.translation = translation;
    pendingTranslations.set(node, pending);
  });
}

/**
 * Replace text content preserving inline formatting
 */
function replaceTextContent(textNode, newText) {
  const parent = textNode.parentElement;
  if (!parent) return;
  
  // If parent has only this text node, replace directly
  if (parent.childNodes.length === 1 && parent.firstChild === textNode) {
    textNode.textContent = newText;
    return;
  }
  
  // For mixed content, we need to be more careful
  // Create a wrapper to preserve inline styles
  const wrapper = document.createElement('span');
  wrapper.className = 'rl-translated';
  wrapper.setAttribute('data-rl-original', textNode.getAttribute('data-rl-original'));
  wrapper.textContent = newText;
  
  // Copy relevant styles from parent
  const parentStyle = window.getComputedStyle(parent);
  const inheritStyles = ['font-weight', 'font-style', 'text-decoration', 'color', 'font-size'];
  inheritStyles.forEach(prop => {
    if (parentStyle[prop] !== 'normal' && parentStyle[prop] !== 'none' && parentStyle[prop] !== 'rgba(0, 0, 0, 0)') {
      wrapper.style[prop] = parentStyle[prop];
    }
  });
  
  parent.replaceChild(wrapper, textNode);
  pendingTranslations.set(wrapper.firstChild, {
    original: textNode.getAttribute('data-rl-original'),
    translation: newText,
    element: wrapper
  });
}

/**
 * Revert all translations on page
 */
function revertAllTranslations() {
  console.log('[RussianLocalizer] Reverting all translations');
  
  // Revert text nodes
  document.querySelectorAll('[data-rl-translated="true"]').forEach(node => {
    const original = node.getAttribute('data-rl-original');
    if (original) {
      if (node.nodeType === Node.TEXT_NODE) {
        node.textContent = original;
      } else if (node.tagName === 'SPAN' && node.classList.contains('rl-translated')) {
        const textNode = document.createTextNode(original);
        node.parentNode.replaceChild(textNode, node);
      }
    }
    node.removeAttribute('data-rl-translated');
    node.removeAttribute('data-rl-original');
    node.removeAttribute('data-rl-lang');
    node.classList.remove('rl-translated');
  });
  
  // Revert wrapped spans
  document.querySelectorAll('span.rl-translated').forEach(span => {
    const original = span.getAttribute('data-rl-original');
    if (original) {
      const textNode = document.createTextNode(original);
      span.parentNode.replaceChild(textNode, span);
    }
  });
  
  pendingTranslations.clear();
  
  browser.runtime.sendMessage({
    type: 'TRANSLATION_REVERTED',
    count: 0
  });
}

/**
 * Observe DOM for dynamic content (SPA support)
 */
function observeDOM() {
  if (observer) return;
  
  let debounceTimer = null;
  let newNodesBuffer = [];
  
  observer = new MutationObserver((mutations) => {
    if (!translationEnabled || isDomainExcluded()) return;
    
    mutations.forEach(mutation => {
      mutation.addedNodes.forEach(node => {
        if (node.nodeType === Node.ELEMENT_NODE) {
          collectNewTextNodes(node, newNodesBuffer);
        } else if (node.nodeType === Node.TEXT_NODE && isTranslatableNode(node)) {
          newNodesBuffer.push(node);
        }
      });
    });
    
    // Debounce processing
    clearTimeout(debounceTimer);
    debounceTimer = setTimeout(() => {
      if (newNodesBuffer.length > 0) {
        const nodesToTranslate = [...newNodesBuffer];
        newNodesBuffer = [];
        processTextNodes(nodesToTranslate);
      }
    }, CONFIG.OBSERVER_DEBOUNCE_MS);
  });
  
  observer.observe(document.body, {
    childList: true,
    subtree: true,
    characterData: true,
    characterDataOldValue: false
  });
  
  console.log('[RussianLocalizer] DOM observer started');
}

/**
 * Collect text nodes from a newly added element
 */
function collectNewTextNodes(element, buffer) {
  // Skip excluded elements
  if (CONFIG.EXCLUDED_TAGS.has(element.tagName)) return;
  if (element.hasAttribute('data-rl-translated') || element.hasAttribute('data-rl-original')) return;
  if (element.isContentEditable) return;
  
  const walker = document.createTreeWalker(
    element,
    NodeFilter.SHOW_TEXT,
    {
      acceptNode: (node) => isTranslatableNode(node) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_REJECT
    }
  );
  
  let node;
  while ((node = walker.nextNode())) {
    buffer.push(node);
  }
}

/**
 * Handle SPA navigation (pushState, replaceState, hashchange)
 */
function setupSPAHandling() {
  // Wrap history methods
  const originalPushState = history.pushState;
  const originalReplaceState = history.replaceState;
  
  history.pushState = function(...args) {
    originalPushState.apply(this, args);
    handleSPANavigation();
  };
  
  history.replaceState = function(...args) {
    originalReplaceState.apply(this, args);
    handleSPANavigation();
  };
  
  window.addEventListener('popstate', handleSPANavigation);
  window.addEventListener('hashchange', handleSPANavigation);
}

function handleSPANavigation() {
  console.log('[RussianLocalizer] SPA navigation detected');
  // Revert existing translations
  revertAllTranslations();
  // Re-translate after a short delay for SPA to render
  setTimeout(() => {
    detectPageLanguage().then(() => startTranslation());
  }, 500);
}

// Initialize SPA handling
setupSPAHandling();

/**
 * Utility: sleep
 */
function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}

/**
 * Notify background of translation status
 */
function notifyTranslationStatus(status, data = {}) {
  browser.runtime.sendMessage({
    type: 'TRANSLATION_STATUS',
    status,
    ...data
  }).catch(() => {}); // Ignore if background not listening
}

// Export for testing
if (typeof module !== 'undefined') {
  module.exports = {
    collectTextNodes,
    isTranslatableNode,
    isNonTranslatableText,
    isLikelyRussian,
    replaceTextContent,
    revertAllTranslations,
    CONFIG
  };
}