// PC35 · Chat de demostración. NO guardar claves ni tokens en el navegador.
const DEFAULT_URL = 'https://miltonaustria.app.n8n.cloud/webhook-test/pc35-chat-rds';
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
    url: sessionStorage.getItem('pc35.webhook') || DEFAULT_URL,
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
  if (!url.includes('/webhook-test/')) {
    setStatus('Esta versión está configurada solo para Webhooks de prueba. Revisa la URL.', 'error');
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
  if (parsed.protocol !== 'https:' || !parsed.pathname.startsWith('/webhook-test/')) {
    $('webhookUrl').setCustomValidity('Utiliza una URL de n8n que incluya /webhook-test/');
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
  setStatus('Conexión de prueba configurada. Pulsa Execute en n8n antes de enviar.');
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
