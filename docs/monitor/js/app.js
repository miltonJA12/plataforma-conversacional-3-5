'use strict';

// Solo endpoints PUBLICOS de consulta. Nunca incluyas LAB_API_KEY ni
// credenciales AWS/MySQL/OpenAI en este archivo o en el navegador.
const API_BASE = 'https://j0nqu5gix5.execute-api.us-east-1.amazonaws.com';
const ROUTES = {
  summary: `${API_BASE}/monitor/resumen`,
  topics: `${API_BASE}/monitor/temas`,
  history: `${API_BASE}/monitor/conversaciones?limit=10&offset=0`,
};

const $ = (id) => document.getElementById(id);
const num = (value) => Number.isFinite(Number(value)) ? Number(value).toLocaleString('es-MX') : '—';

function setStatus(message, state) {
  $('statusText').textContent = message;
  $('statusDot').className = `status-dot ${state || ''}`;
}

function setService(id, label, state) {
  $(id).textContent = label;
  $(id).className = `service-status ${state || ''}`;
}

async function getJSON(url) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 12000);
  try {
    const response = await fetch(url, { method: 'GET', cache: 'no-store', signal: controller.signal });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const body = await response.json();
    if (!body || body.ok !== true) throw new Error('La API no confirmó la consulta');
    return body;
  } finally { clearTimeout(timeout); }
}

function renderSummary(payload) {
  const data = Array.isArray(payload.datos) ? payload.datos[0] : payload.datos;
  if (!data || typeof data !== 'object') throw new Error('Resumen inválido');
  $('kpiConversations').textContent = num(data.total_conversaciones);
  $('kpiMessages').textContent = num(data.total_mensajes);
  $('kpiTopics').textContent = num(data.total_temas);
  $('kpiActivity').textContent = num(data.actividad_24h);
}

function renderTopics(payload) {
  if (!Array.isArray(payload.datos)) throw new Error('Listado de temas inválido');
  const entries = payload.datos.map(item => ({
    name: String(item.tema || item.nombre || item.clave || 'Tema'),
    total: Math.max(0, Number(item.total_conversaciones) || 0),
  }));
  const root = $('topicsChart');
  root.replaceChildren();
  if (!entries.length) {
    const message = document.createElement('p');
    message.className = 'empty-state';
    message.textContent = 'No hay temas disponibles.';
    root.appendChild(message);
    return;
  }
  const maximum = Math.max(...entries.map(item => item.total), 1);
  for (const item of entries) {
    const row = document.createElement('div'); row.className = 'bar-row';
    const name = document.createElement('span'); name.className = 'bar-label'; name.textContent = item.name; name.title = item.name;
    const track = document.createElement('div'); track.className = 'bar-track';
    track.setAttribute('role', 'img'); track.setAttribute('aria-label', `${item.name}: ${item.total} conversaciones`);
    const bar = document.createElement('div'); bar.className = 'bar-fill'; bar.style.width = `${(item.total / maximum) * 100}%`;
    const value = document.createElement('span'); value.className = 'bar-number'; value.textContent = num(item.total);
    track.appendChild(bar); row.append(name, track, value); root.appendChild(row);
  }
}

/* =============================================
   PC35 - HISTORICO DE CONVERSACIONES
   ============================================= */

function historyDate(value) {
  if (!value) return '—';
  return String(value).replace('T', ' ').slice(0, 19);
}

function renderHistory(payload) {
  if (!Array.isArray(payload.datos)) {
    throw new Error('Histórico inválido');
  }

  const root = $('historyContent');
  const records = payload.datos.slice(0, 10);
  root.replaceChildren();

  $('historyTag').textContent =
    `${records.length} registro${records.length === 1 ? '' : 's'}`;

  $('historyTag').className = 'panel-tag';

  if (records.length === 0) {
    const empty = document.createElement('p');
    empty.className = 'empty-state';
    empty.textContent = 'Todavía no hay conversaciones registradas.';
    root.appendChild(empty);
    return;
  }

  const scroll = document.createElement('div');
  scroll.className = 'pc35-history-scroll';

  const table = document.createElement('table');
  table.className = 'pc35-history-table';
  table.setAttribute(
    'aria-label',
    'Últimas diez conversaciones registradas'
  );

  const thead = document.createElement('thead');
  const headerRow = document.createElement('tr');

  for (const title of [
    'Tema',
    'Estado',
    'Fecha de creación',
    'Última actualización',
    'Mensajes'
  ]) {
    const th = document.createElement('th');
    th.scope = 'col';
    th.textContent = title;
    headerRow.appendChild(th);
  }

  thead.appendChild(headerRow);

  const tbody = document.createElement('tbody');

  for (const record of records) {
    const tr = document.createElement('tr');

    const values = [
      record.tema ?? '—',
      record.estado ?? '—',
      historyDate(record.creada_en),
      historyDate(record.actualizada_en),
      num(record.total_mensajes)
    ];

    values.forEach((value, index) => {
      const td = document.createElement('td');

      if (index === 1) {
        const badge = document.createElement('span');
        badge.className =
          String(value).toLowerCase() === 'activa'
            ? 'pc35-history-state active'
            : 'pc35-history-state';

        badge.textContent = String(value);
        td.appendChild(badge);
      } else {
        td.textContent = String(value);
      }

      if (index === 4) {
        td.className = 'pc35-history-number';
      }

      tr.appendChild(td);
    });

    tbody.appendChild(tr);
  }

  table.append(thead, tbody);
  scroll.appendChild(table);
  root.appendChild(scroll);
}

let historyBusy = false;

async function refreshHistory() {
  if (historyBusy) return;

  historyBusy = true;

  const root = $('historyContent');
  const tag = $('historyTag');

  tag.textContent = 'Consultando';

  try {
    const payload = await getJSON(ROUTES.history);
    renderHistory(payload);
  } catch (error) {
    console.error('GET /monitor/conversaciones:', error);

    tag.textContent = 'Sin conexión';
    tag.className = 'panel-tag subdued';

    root.replaceChildren();

    const message = document.createElement('p');
    message.className = 'empty-state';
    message.textContent =
      'No se pudo cargar el histórico. Revisa la conexión con AWS.';

    root.appendChild(message);
  } finally {
    historyBusy = false;
  }
}

let loading = false;
async function refresh() {
  if (loading) return;
  loading = true;
  $('refreshBtn').disabled = true;
  setStatus('Consultando estadísticas de AWS…');
  const settled = await Promise.allSettled([getJSON(ROUTES.summary), getJSON(ROUTES.topics)]);
  let okCount = 0;
  try { if (settled[0].status === 'fulfilled') { renderSummary(settled[0].value); okCount++; } }
  catch (error) { console.error('Error de resumen', error); }
  try { if (settled[1].status === 'fulfilled') { renderTopics(settled[1].value); okCount++; } }
  catch (error) { console.error('Error de temas', error); }
  setService('apiStatus', okCount === 2 ? 'Conectado' : okCount ? 'Parcial' : 'Sin conexión', okCount === 2 ? 'ok' : 'error');
  setService('dbStatus', okCount === 2 ? 'Datos recibidos' : okCount ? 'Parcial' : 'Sin confirmar', okCount === 2 ? 'ok' : 'error');
  if (okCount === 2) setStatus('Estadísticas verificadas desde AWS / MySQL.', 'ok');
  else if (okCount === 1) setStatus('Solo una de las dos consultas respondió correctamente.', 'error');
  else setStatus('No se pudieron consultar los datos. Revisa CORS, conexión y la consola del navegador.', 'error');
  const date = new Date();
  $('lastUpdated').textContent = `Última consulta: ${date.toLocaleTimeString('es-MX', { hour: '2-digit', minute: '2-digit', second: '2-digit' })}`;
  if (settled[0].status === 'rejected') console.error('GET /monitor/resumen:', settled[0].reason);
  if (settled[1].status === 'rejected') console.error('GET /monitor/temas:', settled[1].reason);
  loading = false;
  $('refreshBtn').disabled = false;
}

$('refreshBtn').addEventListener('click', refresh);
refresh();


$('refreshBtn').addEventListener('click', refreshHistory);
refreshHistory();

// PC35_WEBSOCKET_AUTO_V1
// Monitor WebSocket + actualizacion REST automatica.
// No se utilizan credenciales privadas en el navegador.

(() => {
  'use strict';

  const WS_URL =
    'wss://fsttdp184a.execute-api.us-east-1.amazonaws.com/production/';

  const wsRow = [...document.querySelectorAll('.service-row')]
    .find(row =>
      row.querySelector('strong')?.textContent.trim() === 'WebSockets'
    );

  const wsStatus = wsRow?.querySelector('.service-status');
  const wsDescription = wsRow?.querySelector('small');
  const wsNote = document.querySelector('.side-panel .info-note');

  if (wsDescription) {
    wsDescription.textContent = 'Notificaciones en tiempo real desde AWS';
  }

  if (wsNote) {
    wsNote.textContent =
      'El Monitor recibe eventos por WebSocket y actualiza ' +
      'estadisticas e historico consultando datos reales en MySQL.';
  }

  let socket = null;
  let reconnectTimer = null;
  let refreshTimer = null;
  let retries = 0;
  let stopping = false;

  function setWsStatus(message, state = 'pending') {
    if (!wsStatus) return;
    wsStatus.textContent = message;
    wsStatus.className = `service-status ${state}`;
  }

  function scheduleDataRefresh(delay = 500) {
    window.clearTimeout(refreshTimer);

    refreshTimer = window.setTimeout(() => {
      refreshTimer = null;

      // Evitar perder avisos mientras hay consultas en curso.
      if (loading || historyBusy) {
        scheduleDataRefresh(1000);
        return;
      }

      Promise.allSettled([
        refresh(),
        refreshHistory()
      ]);
    }, delay);
  }

  function reconnect() {
    if (stopping || reconnectTimer !== null) return;

    setWsStatus('Reconectando', 'pending');

    const delay = Math.min(
      30000,
      1000 * (2 ** Math.min(retries, 5))
    );

    retries += 1;

    reconnectTimer = window.setTimeout(() => {
      reconnectTimer = null;
      connect();
    }, delay);
  }

  function connect() {
    if (stopping) return;

    if (
      socket &&
      (
        socket.readyState === WebSocket.OPEN ||
        socket.readyState === WebSocket.CONNECTING
      )
    ) {
      return;
    }

    setWsStatus('Conectando', 'pending');

    try {
      socket = new WebSocket(WS_URL);
    } catch (error) {
      console.error('[PC35] Error creando WebSocket:', error);
      reconnect();
      return;
    }

    socket.addEventListener('open', () => {
      retries = 0;
      setWsStatus('En vivo', 'ok');
      console.info('[PC35] WebSocket conectado');

      // Sincronizar datos REST al conectar.
      scheduleDataRefresh();
    });

    socket.addEventListener('message', (event) => {
      let message;

      try {
        message = JSON.parse(event.data);
      } catch {
        console.warn('[PC35] Mensaje WebSocket no JSON');
        return;
      }

      if (['pc35.refresh', 'message.created', 'message.completed', 'conversation.created'].includes(message?.type)) {
        console.info('[PC35] Evento recibido:', message.type);
        scheduleDataRefresh();
      }
    });

    socket.addEventListener('error', () => {
      console.warn('[PC35] Error de WebSocket');
    });

    socket.addEventListener('close', (event) => {
      socket = null;

      if (stopping) return;

      console.warn('[PC35] WebSocket cerrado:', event.code);
      reconnect();
    });
  }

  window.addEventListener('online', () => {
    if (reconnectTimer !== null) {
      window.clearTimeout(reconnectTimer);
      reconnectTimer = null;
    }

    connect();
  });

  window.addEventListener('pagehide', () => {
    stopping = true;

    window.clearTimeout(reconnectTimer);
    window.clearTimeout(refreshTimer);

    if (socket) {
      socket.close(1000, 'Pagina cerrada');
    }
  });

  connect();
})();
