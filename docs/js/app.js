// PC35 · Chat de demostración. NO guardar claves ni tokens en el navegador.
const DEFAULT_URL = 'https://miltonaustria.app.n8n.cloud/webhook/0810b4fd-d2a3-48af-bc93-11762192d243';
const DEFAULT_CONVERSATION = 'c67c4850-4016-4a60-bcff-8aac53d9b863';
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

const $ = (id) => document.getElementById(id);
const messages = $('messages');
const question = $('question');
const sendButton = $('sendButton');
const status = $('status');
const settingsDialog = $('settingsDialog');
const settingsForm = $('settingsForm');
let busy = false;

function getConfig() {
  return {
    url: (sessionStorage.getItem('pc35.webhook') || DEFAULT_URL).replace('/webhook-test/', '/webhook/'),
    conversationId: sessionStorage.getItem('pc35.conversation') || DEFAULT_CONVERSATION,
  };
}

function setStatus(message, type = '') {
  status.className = `status-line ${type}`.trim();
  status.innerHTML = '<span class="status-dot" aria-hidden="true"></span>';
  status.append(document.createTextNode(message));
}

function addMessage(role, content, meta = '') {
  const row = document.createElement('div');
  row.className = `chat-row ${role}`;
  const avatar = document.createElement('span');
  avatar.className = `avatar ${role === 'assistant' ? 'assistant-avatar' : 'user-avatar'}`;
  avatar.setAttribute('aria-hidden', 'true');
  avatar.textContent = role === 'assistant' ? '✦' : '●';
  const wrapper = document.createElement('div');
  wrapper.className = 'message-content';
  const author = document.createElement('span');
  author.className = 'message-author';
  author.textContent = role === 'assistant' ? 'Asistente TIC' : 'Tú';
  const bubble = document.createElement('div');
  bubble.className = 'bubble';
  bubble.textContent = content; // textContent evita la inyección de HTML desde la IA.
  wrapper.append(author, bubble);
  if (meta) {
    const tag = document.createElement('div');
    tag.className = 'message-meta';
    tag.textContent = meta;
    wrapper.append(tag);
  }
  row.append(avatar, wrapper);
  messages.append(row);
  messages.scrollTop = messages.scrollHeight;
  return row;
}

function explainError(error) {
  if (error?.name === 'AbortError') return 'Se agotó el tiempo de espera. Revisa la ejecución en n8n antes de reintentar.';
  if (error instanceof TypeError) return 'No se pudo conectar. Comprueba la URL, la escucha del Webhook y la configuración CORS del navegador.';
  return error?.message || 'Ocurrió un error de conexión.';
}

async function sendQuestion(event) {
  event.preventDefault();
  if (busy) return;
  const text = question.value.trim();
  if (!text || text.length > 4000) return;
  const { url, conversationId } = getConfig();
  if (!UUID_RE.test(conversationId)) {
    setStatus('El identificador de conversación no es válido. Abre configuración.', 'error');
    settingsDialog.showModal();
    return;
  }
  if (!url.includes('/webhook/')) {
    setStatus('Configura la URL de produccion de n8n.', 'error');
    settingsDialog.showModal();
    return;
  }
  if (!globalThis.crypto?.randomUUID) {
    setStatus('Este navegador necesita HTTPS o localhost para generar UUID seguros.', 'error');
    return;
  }

  const requestId = crypto.randomUUID();
  const payload = { conversation_id: conversationId, request_id: requestId, pregunta: text };
  addMessage('user', text);
  question.value = '';
  busy = true;
  sendButton.disabled = true;
  question.disabled = true;
  setStatus('Consultando n8n, OpenAI y AWS...', 'working');
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 90000);
  try {
    const response = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload),
      signal: controller.signal,
    });
    const responseText = await response.text();
    let result;
    try { result = JSON.parse(responseText); } catch { result = null; }
    if (!response.ok) {
      const reason = result?.message || result?.mensaje || responseText.slice(0, 160) || 'Respuesta sin detalles';
      throw new Error(`HTTP ${response.status}: ${reason}`);
    }
    if (!result || result.ok !== true || result.estado !== 'completado' || typeof result.respuesta !== 'string' || !result.respuesta.trim()) {
      throw new Error('La respuesta de n8n no contiene una respuesta completada. Revisa el flujo.');
    }
    addMessage('assistant', result.respuesta, `Guardado en MySQL · Mensaje #${result.message_assistant_id ?? '—'}`);
    setStatus('Respuesta entregada y registrada en MySQL.');
  } catch (error) {
    addMessage('assistant', `No se pudo confirmar la respuesta. ${explainError(error)}\n\nID de solicitud: ${requestId}\nRevisa n8n/MySQL antes de volver a enviar.`, 'Error de conexión');
    setStatus('La solicitud no terminó de forma confirmada.', 'error');
  } finally {
    clearTimeout(timeout);
    busy = false;
    sendButton.disabled = false;
    question.disabled = false;
    question.focus();
  }
}

// =============================================
// PC35_NUEVA_CONVERSACION_V1
// El Chat solo llama al Webhook publico de n8n.
// Nunca envia X-Lab-Key desde el navegador.
// =============================================
const newConversationDialog = $('newConversationDialog');
const newConversationForm = $('newConversationForm');
const newConversationButton = $('newConversationBtn');
const newConversationSubmit = $('newConversationSubmit');
let creatingConversation = false;

function applyConversationLabel(title, theme) {
  const sidebarTitle = document.querySelector('.conversation-card strong');
  const introTitle = document.querySelector('.intro-band h2');
  const topicChip = document.querySelector('.intro-band .topic-pill');
  const topicDetail = document.querySelector('.details-card .detail-item strong');
  if (sidebarTitle) sidebarTitle.textContent = title;
  if (introTitle) introTitle.textContent = title;
  if (topicChip) topicChip.textContent = theme;
  if (topicDetail) topicDetail.textContent = theme;
}

async function createNewConversation(event) {
  event.preventDefault();
  if (busy || creatingConversation) return;

  const title = $('newConversationTitle').value.trim();
  const themeId = Number($('newConversationTopic').value);
  const themeName = $('newConversationTopic').selectedOptions[0]?.textContent.trim() || 'Tema';
  if (!title || title.length < 2 || title.length > 180 || ![1, 2, 3, 4, 5].includes(themeId)) {
    setStatus('Selecciona un tema y escribe un título válido.', 'error');
    return;
  }

  const { url } = getConfig();
  if (!url.includes('/webhook/')) {
    setStatus('Configura primero el Webhook de producción de n8n.', 'error');
    return;
  }

  creatingConversation = true;
  newConversationButton.disabled = true;
  newConversationSubmit.disabled = true;
  sendButton.disabled = true;
  question.disabled = true;
  setStatus('Creando conversación mediante n8n y AWS Lambda...', 'working');

  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 30000);
  try {
    const response = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ accion: 'crear_conversacion', tema_id: themeId, titulo: title }),
      signal: controller.signal,
    });
    const raw = await response.text();
    let result;
    try { result = JSON.parse(raw); } catch { throw new Error('n8n no devolvió JSON de creación. Revisa la rama crear_conversacion.'); }

    if (!response.ok || result?.ok === false) {
      throw new Error(result?.mensaje || result?.message || result?.error?.message || `No se pudo crear la conversación (HTTP ${response.status}).`);
    }

    const id = result?.datos?.id || result?.datos?.conversation_id || result?.conversation_id || result?.id || result?.data?.id;
    if (typeof id !== 'string' || !UUID_RE.test(id)) {
      throw new Error('n8n no devolvió el UUID de la nueva conversación. La operación puede haberse realizado en MySQL: compruébalo antes de intentar otra vez.');
    }

    // Cambiamos la conversación activa solo después de verificar el UUID real de MySQL.
    sessionStorage.setItem('pc35.conversation', id);
    sessionStorage.setItem('pc35.conversationTitle', title);
    sessionStorage.setItem('pc35.conversationTheme', themeName);
    applyConversationLabel(title, themeName);
    messages.replaceChildren();
    addMessage('assistant', `¡Conversación "${title}" creada! Ya puedes hacer tu primera pregunta sobre ${themeName}.`);
    newConversationDialog.close();
    setStatus('Nueva conversación creada y seleccionada. El Monitor se actualizará al recibir el evento de n8n.');
    question.focus();
  } catch (error) {
    console.error('[PC35] Nueva conversación:', error);
    setStatus(`No se confirmó la creación: ${explainError(error)}`, 'error');
  } finally {
    clearTimeout(timeout);
    creatingConversation = false;
    newConversationButton.disabled = false;
    newConversationSubmit.disabled = false;
    sendButton.disabled = false;
    question.disabled = false;
  }
}

newConversationButton.addEventListener('click', () => {
  if (busy || creatingConversation) return;
  newConversationDialog.showModal();
});
$('newConversationCancel').addEventListener('click', () => newConversationDialog.close());
newConversationForm.addEventListener('submit', createNewConversation);

const savedConversationTitle = sessionStorage.getItem('pc35.conversationTitle');
const savedConversationTheme = sessionStorage.getItem('pc35.conversationTheme');
if (savedConversationTitle && savedConversationTheme) {
  applyConversationLabel(savedConversationTitle, savedConversationTheme);
}
function openSettings() {
  const config = getConfig();
  $('webhookUrl').value = config.url;
  $('conversationId').value = config.conversationId;
  settingsDialog.showModal();
}
function closeSettings() { settingsDialog.close(); }

$('openSettings').addEventListener('click', openSettings);
$('closeSettings').addEventListener('click', closeSettings);
$('cancelSettings').addEventListener('click', closeSettings);
settingsForm.addEventListener('submit', (event) => {
  event.preventDefault();
  const url = $('webhookUrl').value.trim();
  const conversationId = $('conversationId').value.trim();
  let parsed;
  try { parsed = new URL(url); } catch { $('webhookUrl').setCustomValidity('URL no válida'); $('webhookUrl').reportValidity(); return; }
  $('webhookUrl').setCustomValidity('');
  if (parsed.protocol !== 'https:' || !parsed.pathname.startsWith('/webhook/')) {
    $('webhookUrl').setCustomValidity('Utiliza una URL de n8n que incluya /webhook/');
    $('webhookUrl').reportValidity(); return;
  }
  if (!UUID_RE.test(conversationId)) {
    $('conversationId').setCustomValidity('Introduce un UUID de conversación válido');
    $('conversationId').reportValidity(); return;
  }
  $('conversationId').setCustomValidity('');
  sessionStorage.setItem('pc35.webhook', url);
  sessionStorage.setItem('pc35.conversation', conversationId);
  closeSettings();
  setStatus('Conexion de produccion configurada. Puedes enviar preguntas.');
});
$('webhookUrl').addEventListener('input', () => $('webhookUrl').setCustomValidity(''));
$('conversationId').addEventListener('input', () => $('conversationId').setCustomValidity(''));
$('clearScreen').addEventListener('click', () => {
  if (busy) return;
  messages.replaceChildren();
  addMessage('assistant', 'Pantalla limpia. Puedes seguir preguntando en la misma conversación. Los mensajes anteriores permanecen en MySQL.');
  setStatus('Pantalla limpia. No se modificaron datos de MySQL.');
});
$('chatForm').addEventListener('submit', sendQuestion);
question.addEventListener('keydown', (event) => {
  if (event.key === 'Enter' && !event.shiftKey && !event.isComposing) {
    event.preventDefault();
    $('chatForm').requestSubmit();
  }
});

