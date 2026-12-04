/**
 * RussianLocalizer Content Script - Production Version
 * Walks DOM, translates text nodes via native messaging, preserves layout
 * Handles SPA dynamic content with MutationObserver
 * Supports Shadow DOM, visual indicators, context menu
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
    'MATH', 'TEMPLATE', 'SLOT', 'BUTTON', 'METER', 'PROGRESS'
  ]),
  EXCLUDED_ATTRS: new Set([
    'data-rl-translated', 'data-rl-original', 'data-rl-pending',
    'data-rl-ignore', 'contenteditable', 'data-no-translate'
  ]),
  RTL_LANGUAGES: new Set(['ar', 'he', 'fa', 'ur', 'yi']),
  TARGET_LANGUAGE: 'ru',
  VISUAL_INDICATOR_CLASS: 'rl-translated-indicator',
  SHADOW_DOM_SELECTOR: ':host, ::slotted(*)'
};

// State
let nativePort = null;
let isTranslating = false;
let translationEnabled = true;
let excludedDomains = new Set();
let pendingTranslations = new Map(); // textNode/element -> { original, translation, element, wrapper }
let observer = null;
let translationQueue = [];
let isProcessingQueue = false;
let pageLanguage = null;
let currentBatchId = 0;
let styleInjected = false;
let contextMenuCreated = false;

// Initialize on load
(async function init() {
  await loadSettings();
  await detectPageLanguage();
  setupNativeMessaging();
  setupMessageListener();
  injectStyles();
  setupContextMenu();
  startTranslation();
  observeDOM();
  setupSPAHandling();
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
      'autoTranslate',
      'visualIndicator',
      'batchSize',
      'debounceMs'
    ]);
    translationEnabled = result.translationEnabled ?? true;
    excludedDomains = new Set(result.excludedDomains ?? []);
    CONFIG.TARGET_LANGUAGE = result.targetLanguage ?? 'ru';
    CONFIG.BATCH_SIZE = result.batchSize ?? 50;
    CONFIG.OBSERVER_DEBOUNCE_MS = result.debounceMs ?? 500;
    if (result.autoTranslate === false) {
      translationEnabled = false;
    }
    console.log('[RussianLocalizer] Settings loaded:', {
      translationEnabled,
      excludedDomains: Array.from(excludedDomains),
      targetLanguage: CONFIG.TARGET_LANGUAGE,
      batchSize: CONFIG.BATCH_SIZE,
      debounceMs: CONFIG.OBSERVER_DEBOUNCE_MS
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
 * Setup native messaging connection to Swift host with reconnection and heartbeat
 */
function setupNativeMessaging() {
  try {
    nativePort = browser.runtime.connectNative('com.russianlocalizer.nativehost');
    
    nativePort.onMessage.addListener(handleNativeResponse);
    
    nativePort.onDisconnect.addListener(() => {
      console.log('[RussianLocalizer] Native messaging disconnected');
      nativePort = null;
      // Attempt reconnect with exponential backoff
      scheduleReconnect();
    });
    
    // Start heartbeat
    startHeartbeat();
    
    console.log('[RussianLocalizer] Native messaging connected');
  } catch (e) {
    console.error('[RussianLocalizer] Native messaging connection failed:', e);
    scheduleReconnect();
  }
}

let reconnectAttempts = 0;
const MAX_RECONNECT_ATTEMPTS = 10;
const BASE_RECONNECT_DELAY = 1000;

function scheduleReconnect() {
  if (reconnectAttempts >= MAX_RECONNECT_ATTEMPTS) {
    console.error('[RussianLocalizer] Max reconnect attempts reached');
    return;
  }
  
  const delay = Math.min(BASE_RECONNECT_DELAY * Math.pow(2, reconnectAttempts), 30000);
  reconnectAttempts++;
  
  console.log(`[RussianLocalizer] Scheduling reconnect in ${delay}ms (attempt ${reconnectAttempts})`);
  setTimeout(() => {
    setupNativeMessaging();
  }, delay);
}

let heartbeatInterval = null;

function startHeartbeat() {
  if (heartbeatInterval) return;
  
  heartbeatInterval = setInterval(async () => {
    if (!nativePort) return;
    
    try {
      const response = await sendNativeMessage({ type: 'PING' }, 5000);
      if (!response || response.status !== 'ok') {
        throw new Error('Heartbeat failed');
      }
      reconnectAttempts = 0; // Reset on successful heartbeat
    } catch (e) {
      console.warn('[RussianLocalizer] Heartbeat failed:', e);
      nativePort = null;
      scheduleReconnect();
    }
  }, 30000); // Every 30 seconds
}

function stopHeartbeat() {
  if (heartbeatInterval) {
    clearInterval(heartbeatInterval);
    heartbeatInterval = null;
  }
}

/**
 * Send message to native host with timeout
 */
function sendNativeMessage(message, timeoutMs = 30000) {
  return new Promise((resolve, reject) => {
    if (!nativePort) {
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
        
      case 'TRANSLATE_SELECTION':
        translateSelection(message.text);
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
async function startTranslation(root = document.body) {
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
    const textNodes = collectTextNodes(root);
    console.log(`[RussianLocalizer] Found ${textNodes.length} text nodes`);
    
    if (textNodes.length > 0) {
      await processTextNodes(textNodes);
    }
    
    // Also process shadow DOMs
    await processShadowDOMs(root);
    
    // Notify background of completion
    browser.runtime.sendMessage({
      type: 'TRANSLATION_COMPLETE',
      count: pendingTranslations.size
    }).catch(() => {});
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
  
  // Skip if parent is excluded tag or has exclusion attributes
  let parent = textNode.parentElement;
  while (parent) {
    if (CONFIG.EXCLUDED_TAGS.has(parent.tagName)) {
      return false;
    }
    // Skip if parent has translation attributes
    if (parent.hasAttribute('data-rl-translated') ||
        parent.hasAttribute('data-rl-original') ||
        parent.hasAttribute('data-rl-ignore') ||
        parent.hasAttribute('data-no-translate')) {
      return false;
    }
    // Skip contenteditable
    if (parent.isContentEditable) {
      return false;
    }
    // Skip input-like elements
    if (parent.tagName === 'INPUT' || parent.tagName === 'TEXTAREA' || parent.tagName === 'SELECT') {
      return false;
    }
    parent = parent.parentElement;
  }
  
  // Skip if inside shadow DOM that we haven't processed
  const rootNode = textNode.getRootNode();
  if (rootNode instanceof ShadowRoot && !rootNode.host.hasAttribute('data-rl-processed')) {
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
 * Process text nodes in batches with configurable batch size and debounce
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
 * Apply translations to text nodes preserving formatting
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
    
    // Replace text content while preserving structure and formatting
    replaceTextContentPreservingFormatting(node, translation);
    
    // Add visual indicator if enabled
    addVisualIndicator(node);
    
    pending.translation = translation;
    pendingTranslations.set(node, pending);
  });
}

/**
 * Replace text content preserving inline formatting (bold, italic, links, colors)
 */
function replaceTextContentPreservingFormatting(textNode, newText) {
  const parent = textNode.parentElement;
  if (!parent) return;
  
  // If parent has only this text node, replace directly
  if (parent.childNodes.length === 1 && parent.firstChild === textNode) {
    textNode.textContent = newText;
    return;
  }
  
  // For mixed content, create a wrapper that preserves inline styles
  const wrapper = document.createElement('span');
  wrapper.className = 'rl-translated';
  wrapper.setAttribute('data-rl-original', textNode.getAttribute('data-rl-original'));
  wrapper.setAttribute('data-rl-lang', CONFIG.TARGET_LANGUAGE);
  wrapper.textContent = newText;
  
  // Copy relevant computed styles from parent to preserve formatting
  const parentStyle = window.getComputedStyle(parent);
  const inheritStyles = [
    'font-weight', 'font-style', 'text-decoration', 'color', 
    'font-size', 'font-family', 'line-height', 'letter-spacing',
    'text-transform', 'font-variant', 'opacity'
  ];
  
  inheritStyles.forEach(prop => {
    const value = parentStyle[prop];
    if (value && value !== 'normal' && value !== 'none' && value !== 'rgba(0, 0, 0, 0)' && value !== '0px') {
      wrapper.style[prop] = value;
    }
  });
  
  // Preserve link color if parent is a link
  if (parent.tagName === 'A') {
    wrapper.style.color = parentStyle.color;
    wrapper.style.textDecoration = parentStyle.textDecoration;
  }
  
  // Preserve strong/em/b/i styles
  if (parent.tagName === 'STRONG' || parent.tagName === 'B') {
    wrapper.style.fontWeight = 'bold';
  }
  if (parent.tagName === 'EM' || parent.tagName === 'I') {
    wrapper.style.fontStyle = 'italic';
  }
  if (parent.tagName === 'U') {
    wrapper.style.textDecoration = 'underline';
  }
  if (parent.tagName === 'S' || parent.tagName === 'STRIKE' || parent.tagName === 'DEL') {
    wrapper.style.textDecoration = 'line-through';
  }
  if (parent.tagName === 'CODE') {
    wrapper.style.fontFamily = 'monospace';
    wrapper.style.backgroundColor = parentStyle.backgroundColor;
    wrapper.style.padding = parentStyle.padding;
    wrapper.style.borderRadius = parentStyle.borderRadius;
  }
  if (parent.tagName === 'MARK') {
    wrapper.style.backgroundColor = parentStyle.backgroundColor;
  }
  
  parent.replaceChild(wrapper, textNode);
  
  // Update pending translations map to track the wrapper's text node
  const newTextNode = wrapper.firstChild;
  if (newTextNode) {
    pendingTranslations.set(newTextNode, {
      original: textNode.getAttribute('data-rl-original'),
      translation: newText,
      element: wrapper
    });
  }
}

/**
 * Add visual indicator for translated text (subtle dotted underline)
 */
function addVisualIndicator(node) {
  const indicatorClass = CONFIG.VISUAL_INDICATOR_CLASS;
  
  // For text nodes, we need to wrap in a span to add the indicator
  if (node.nodeType === Node.TEXT_NODE) {
    const parent = node.parentElement;
    if (!parent || parent.classList.contains(indicatorClass)) return;
    
    const wrapper = document.createElement('span');
    wrapper.className = indicatorClass;
    wrapper.setAttribute('data-rl-original', node.getAttribute('data-rl-original') || '');
    parent.replaceChild(wrapper, node);
    wrapper.appendChild(node);
  } else if (node.tagName === 'SPAN' && node.classList.contains('rl-translated')) {
    node.classList.add(indicatorClass);
  }
}

/**
 * Revert all translations on page
 */
function revertAllTranslations() {
  console.log('[RussianLocalizer] Reverting all translations');
  
  // Revert text nodes with data-rl-translated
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
    node.classList.remove('rl-translated', CONFIG.VISUAL_INDICATOR_CLASS);
  });
  
  // Revert wrapped spans with visual indicator
  document.querySelectorAll(`span.${CONFIG.VISUAL_INDICATOR_CLASS}`).forEach(span => {
    const original = span.getAttribute('data-rl-original');
    if (original) {
      const textNode = document.createTextNode(original);
      span.parentNode.replaceChild(textNode, span);
    }
  });
  
  // Revert rl-translated spans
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
  }).catch(() => {});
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
          // Also check for shadow DOM
          if (node.shadowRoot) {
            processShadowDOM(node);
          }
        } else if (node.nodeType === Node.TEXT_NODE && isTranslatableNode(node)) {
          newNodesBuffer.push(node);
        }
      });
      
      // Handle character data changes
      if (mutation.type === 'characterData' && mutation.target.nodeType === Node.TEXT_NODE) {
        const target = mutation.target;
        if (target.hasAttribute('data-rl-translated')) {
          // Re-translate if original content changed
          revertNodeTranslation(target);
        }
      }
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
    characterDataOldValue: false,
    attributes: true,
    attributeFilter: ['data-rl-translated', 'data-rl-original', 'data-rl-pending']
  });
  
  console.log('[RussianLocalizer] DOM observer started');
}

/**
 * Collect text nodes from a newly added element
 */
function collectNewTextNodes(element, buffer) {
  // Skip excluded elements
  if (CONFIG.EXCLUDED_TAGS.has(element.tagName)) return;
  if (element.hasAttribute('data-rl-translated') || element.hasAttribute('data-rl-original') || element.hasAttribute('data-rl-ignore')) return;
  if (element.isContentEditable) return;
  if (element.tagName === 'INPUT' || element.tagName === 'TEXTAREA' || element.tagName === 'SELECT') return;
  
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
 * Process Shadow DOM content
 */
async function processShadowDOMs(root) {
  const elementsWithShadow = root.querySelectorAll('*');
  for (const element of elementsWithShadow) {
    if (element.shadowRoot && !element.hasAttribute('data-rl-processed')) {
      await processShadowDOM(element);
      element.setAttribute('data-rl-processed', 'true');
    }
  }
}

async function processShadowDOM(hostElement) {
  const shadowRoot = hostElement.shadowRoot;
  if (!shadowRoot) return;
  
  // Check if it's open shadow DOM
  if (shadowRoot.mode === 'closed') {
    console.log('[RussianLocalizer] Closed shadow DOM, skipping');
    return;
  }
  
  console.log('[RussianLocalizer] Processing shadow DOM');
  await startTranslation(shadowRoot);
  
  // Observe shadow DOM for changes
  const shadowObserver = new MutationObserver((mutations) => {
    if (!translationEnabled || isDomainExcluded()) return;
    
    let newNodesBuffer = [];
    mutations.forEach(mutation => {
      mutation.addedNodes.forEach(node => {
        if (node.nodeType === Node.ELEMENT_NODE) {
          collectNewTextNodes(node, newNodesBuffer);
        } else if (node.nodeType === Node.TEXT_NODE && isTranslatableNode(node)) {
          newNodesBuffer.push(node);
        }
      });
    });
    
    if (newNodesBuffer.length > 0) {
      setTimeout(() => processTextNodes(newNodesBuffer), CONFIG.OBSERVER_DEBOUNCE_MS);
    }
  });
  
  shadowObserver.observe(shadowRoot, {
    childList: true,
    subtree: true,
    characterData: true
  });
}

/**
 * Revert translation for a specific node
 */
function revertNodeTranslation(textNode) {
  const original = textNode.getAttribute('data-rl-original');
  if (original) {
    textNode.textContent = original;
    textNode.removeAttribute('data-rl-translated');
    textNode.removeAttribute('data-rl-original');
    textNode.removeAttribute('data-rl-lang');
    textNode.classList.remove('rl-translated', CONFIG.VISUAL_INDICATOR_CLASS);
    pendingTranslations.delete(textNode);
  }
}

/**
 * Handle SPA navigation (pushState, replaceState, hashchange, popstate)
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
  
  // Also listen for navigation via link clicks that might be intercepted
  document.addEventListener('click', (e) => {
    const link = e.target.closest('a[href]');
    if (link && link.target !== '_blank' && !link.hasAttribute('download')) {
      // Might be SPA navigation, check after a delay
      setTimeout(handleSPANavigation, 100);
    }
  }, true);
}

function handleSPANavigation() {
  console.log('[RussianLocalizer] SPA navigation detected');
  // Revert existing translations
  revertAllTranslations();
  // Re-translate after a short delay for SPA to render
  setTimeout(async () => {
    await detectPageLanguage();
    await startTranslation();
  }, 500);
}

/**
 * Inject CSS styles for visual indicators
 */
function injectStyles() {
  if (styleInjected) return;
  
  const style = document.createElement('style');
  style.id = 'russianlocalizer-styles';
  style.textContent = `
    /* Visual indicator for translated text */
    .rl-translated-indicator {
      position: relative;
      border-bottom: 1px dotted #007aff;
      border-bottom-width: 1px;
    }
    
    .rl-translated-indicator::after {
      content: '';
      position: absolute;
      bottom: -2px;
      left: 0;
      right: 0;
      height: 1px;
      background: linear-gradient(90deg, transparent, #007aff, transparent);
      opacity: 0.5;
      pointer-events: none;
    }
    
    /* Hover tooltip showing original text */
    .rl-translated-indicator:hover::before {
      content: attr(data-rl-original);
      position: absolute;
      bottom: 100%;
      left: 50%;
      transform: translateX(-50%);
      background: rgba(0, 0, 0, 0.85);
      color: white;
      padding: 4px 8px;
      border-radius: 4px;
      font-size: 12px;
      white-space: nowrap;
      max-width: 300px;
      overflow: hidden;
      text-overflow: ellipsis;
      z-index: 10000;
      pointer-events: none;
      margin-bottom: 4px;
    }
    
    .rl-translated-indicator:hover::after {
      opacity: 1;
    }
    
    /* Translated wrapper styles */
    .rl-translated {
      display: inline;
    }
    
    /* Dark mode support */
    @media (prefers-color-scheme: dark) {
      .rl-translated-indicator {
        border-bottom-color: #4da6ff;
      }
      
      .rl-translated-indicator::after {
        background: linear-gradient(90deg, transparent, #4da6ff, transparent);
      }
      
      .rl-translated-indicator:hover::before {
        background: rgba(255, 255, 255, 0.95);
        color: #1a1a1a;
      }
    }
    
    /* High contrast mode */
    @media (prefers-contrast: high) {
      .rl-translated-indicator {
        border-bottom: 2px solid;
        border-bottom-color: CanvasText;
      }
      
      .rl-translated-indicator::after {
        display: none;
      }
    }
    
    /* Reduced motion */
    @media (prefers-reduced-motion: reduce) {
      .rl-translated-indicator:hover::before {
        transition: none;
      }
    }
  `;
  
  document.head.appendChild(style);
  styleInjected = true;
}

/**
 * Setup context menu integration
 */
function setupContextMenu() {
  if (contextMenuCreated) return;
  
  // Listen for context menu events
  document.addEventListener('contextmenu', (e) => {
    const selection = window.getSelection();
    const selectedText = selection.toString().trim();
    
    if (selectedText.length > 0 && selectedText.length < 5000) {
      // Store selected text for potential translation
      e.target.setAttribute('data-rl-context-text', selectedText);
    }
  }, true);
  
  // Handle messages from background for context menu actions
  browser.runtime.onMessage.addListener((message, sender, sendResponse) => {
    if (message.type === 'TRANSLATE_SELECTION') {
      translateSelection(message.text);
      sendResponse({ success: true });
    }
  });
  
  contextMenuCreated = true;
}

/**
 * Translate selected text via context menu
 */
async function translateSelection(text) {
  if (!text || text.length < CONFIG.MIN_TEXT_LENGTH) return;
  
  try {
    const response = await sendNativeMessage({
      type: 'TRANSLATE_BATCH',
      texts: [text],
      sourceLanguage: pageLanguage !== 'ru' && pageLanguage !== 'unknown' ? pageLanguage : null,
      targetLanguage: CONFIG.TARGET_LANGUAGE
    });
    
    if (response && response.translations && response.translations[0]) {
      // Show translation in a tooltip or notification
      showTranslationTooltip(text, response.translations[0]);
    }
  } catch (e) {
    console.error('[RussianLocalizer] Selection translation failed:', e);
  }
}

/**
 * Show translation tooltip for selected text
 */
function showTranslationTooltip(original, translation) {
  // Remove existing tooltip
  const existing = document.getElementById('rl-tooltip');
  if (existing) existing.remove();
  
  const tooltip = document.createElement('div');
  tooltip.id = 'rl-tooltip';
  tooltip.style.cssText = `
    position: fixed;
    bottom: 20px;
    right: 20px;
    background: #1a1a1a;
    color: white;
    padding: 12px 16px;
    border-radius: 8px;
    box-shadow: 0 4px 20px rgba(0,0,0,0.3);
    z-index: 2147483647;
    max-width: 400px;
    font-size: 14px;
    line-height: 1.5;
    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
  `;
  tooltip.innerHTML = `
    <div style="font-weight: 600; margin-bottom: 4px; color: #007aff;">Перевод:</div>
    <div>${escapeHtml(translation)}</div>
    <div style="margin-top: 8px; font-size: 11px; color: #888;">Оригинал: ${escapeHtml(original.substring(0, 100))}${original.length > 100 ? '...' : ''}</div>
  `;
  
  document.body.appendChild(tooltip);
  
  // Auto-remove after 5 seconds
  setTimeout(() => {
    tooltip.style.opacity = '0';
    tooltip.style.transition = 'opacity 0.3s';
    setTimeout(() => tooltip.remove(), 300);
  }, 5000);
  
  // Click to dismiss
  tooltip.addEventListener('click', () => tooltip.remove());
}

function escapeHtml(text) {
  const div = document.createElement('div');
  div.textContent = text;
  return div.innerHTML;
}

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
    replaceTextContentPreservingFormatting,
    revertAllTranslations,
    CONFIG
  };
}