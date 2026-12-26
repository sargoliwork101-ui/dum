(() => {
  'use strict';

  const $ = (id) => document.getElementById(id);
  const state = {
    servers: [], current: null, settings: {}, browsers: [], logs: [], jobs: [], traffic: null,
    counts: { total: 0, working: 0, last_ping: null },
    engine: { ready: false, status: 'on-demand' },
  };
  let selectedId = null;
  let connectionServerId = null;
  let currentView = 'home';
  let loading = false;
  let reloadRequested = false;
  let settingsDirty = false;
  let modeSaving = false;
  let toastTimer = null;
  let firstSnapshot = true;
  const seenJobs = new Set();
  // Polling often returns identical server markup.  Cache the last HTML we
  // wrote so an unchanged poll does not rebuild rows and lose DOM state.
  const htmlCache = new WeakMap();

  function makeSessionId() {
    if (window.crypto && typeof window.crypto.randomUUID === 'function') return window.crypto.randomUUID();
    return `${Date.now()}-${Math.random().toString(16).slice(2)}-${Math.random().toString(16).slice(2)}`;
  }
  let sessionId = makeSessionId();
  let sessionCloseSent = false;

  const esc = (value) => String(value ?? '').replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  }[char]));
  const fa = (value) => Number(value || 0).toLocaleString('fa-IR');
  const statusFa = (status) => ({ working: 'سالم', failed: 'ناموفق', unchecked: 'تست نشده' }[status] || 'تست نشده');
  const testStageFa = (stage) => ({
    connecting: 'در حال آماده‌سازی تونل و اتصال…',
    requesting: 'در حال ارسال درخواست تست…',
    retrying: 'در حال تلاش با آدرس جایگزین…',
    checking: 'در حال بررسی پاسخ…',
    queued: 'در صف تست…',
    done: 'تست انجام شد',
    error: 'تست ناموفق بود',
  }[stage] || 'در حال تست…');
  const runningJobText = (job) => {
    if (job.kind === 'test') {
      const active = Array.isArray(job.active_tests) ? job.active_tests : [];
      const current = active.length
        ? active[active.length - 1]
        : (job.current_server ? { name: job.current_server, stage: job.current_action } : null);
      const total = Number(job.total);
      const completed = Number(job.completed) || 0;
      const remaining = job.remaining != null
        ? Number(job.remaining)
        : Math.max(0, (Number.isFinite(total) ? total : completed) - completed);
      if (current && current.name) {
        const subject = active.length > 1 ? `${fa(active.length)} سرور به‌صورت هم‌زمان` : current.name;
        return `در حال تست ${subject} · ${testStageFa(current.stage)}`;
      }
      if (Number.isFinite(total) && total > 0) {
        return `تست سرورها: ${fa(completed)} انجام شد · ${fa(remaining)} مانده`;
      }
      return 'در حال تست سرور…';
    }
    const base = {
      connect: 'در حال برقراری اتصال…',
      import: 'در حال دریافت و بررسی لیست…',
      discover: 'در حال جستجوی خودکار سرورها…',
    }[job.kind] || job.message || 'در حال انجام عملیات…';
    const total = Number(job.total);
    const completed = Number(job.completed);
    if (job.kind === 'discover' && Number.isFinite(total) && total > 0 && Number.isFinite(completed)) {
      return `جستجوی خودکار: ${fa(completed)} از ${fa(total)} لیست`;
    }
    return base;
  };
  const doneJobText = (job) => ({
    connect: 'اتصال با موفقیت برقرار شد.',
    test: 'تست اتصال انجام شد.',
    import: 'دریافت و ایمپورت لیست انجام شد.',
    discover: 'جستجوی خودکار سرورها انجام شد.',
  }[job.kind] || 'عملیات با موفقیت انجام شد.');

  async function api(path, options = {}) {
    const response = await fetch(path, {
      ...options,
      headers: { 'Content-Type': 'application/json', ...(options.headers || {}) },
    });
    let data = {};
    try { data = await response.json(); } catch (_) { /* non-JSON error */ }
    if (!response.ok) throw new Error(data.error || `خطای سرور (${response.status})`);
    return data;
  }

  let sessionOpen = false;
  let heartbeatInFlight = false;
  let heartbeatTimer = null;
  let stateTimer = null;

  async function openBrowserSession(showError = true) {
    const requestedSession = sessionId;
    try {
      const data = await api('/api/session/open', {
        method: 'POST', body: JSON.stringify({ session_id: requestedSession }),
      });
      // The page may have unloaded while this request was in flight.  Do not
      // let a late response revive a session that is already closing.
      if (sessionCloseSent || requestedSession !== sessionId) {
        if (sessionCloseSent && requestedSession === sessionId) sendSessionClose(requestedSession);
        return null;
      }
      sessionOpen = true;
      sessionCloseSent = false;
      return data;
    } catch (error) {
      if (requestedSession === sessionId) sessionOpen = false;
      if (showError && requestedSession === sessionId) toast(error.message, 'error');
      return null;
    }
  }

  function sendSessionClose(identifier) {
    // graceful lets a reload open its replacement page before the server
    // commits shutdown.  If this notification is lost, heartbeat expiry is
    // the server-side fallback; it is not the only lifecycle mechanism.
    const payload = JSON.stringify({ session_id: identifier, graceful: true });
    let sent = false;
    try {
      if (navigator.sendBeacon) {
        const body = typeof Blob === 'undefined' ? payload : new Blob([payload], { type: 'application/json' });
        sent = navigator.sendBeacon('/api/session/close', body);
      }
    } catch (_) { sent = false; }
    if (!sent) {
      fetch('/api/session/close', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: payload,
        keepalive: true,
      }).catch(() => { /* heartbeat expiry still closes the session */ });
    }
  }

  function closeBrowserSession() {
    if (sessionCloseSent) return;
    sessionCloseSent = true;
    sessionOpen = false;
    sendSessionClose(sessionId);
  }

  async function heartbeatBrowserSession() {
    if (sessionCloseSent || heartbeatInFlight) return;
    const requestedSession = sessionId;
    heartbeatInFlight = true;
    try {
      if (!sessionOpen) {
        const opened = await openBrowserSession(false);
        if (!opened || sessionCloseSent || requestedSession !== sessionId) return;
      }
      const data = await api('/api/session/heartbeat', {
        method: 'POST', body: JSON.stringify({ session_id: requestedSession }),
      });
      if (sessionCloseSent || requestedSession !== sessionId) return;
      if (!data.active) {
        sessionOpen = false;
        await openBrowserSession(false);
      }
    } catch (_) {
      // A missed heartbeat is not proof that the page closed.  The server
      // expires the session after its timeout if it really went away.
    } finally {
      heartbeatInFlight = false;
    }
  }

  async function startBrowserSession() {
    await openBrowserSession();
    if (sessionCloseSent) return;
    loadState();
    if (stateTimer === null) stateTimer = setInterval(loadState, 1200);
    if (heartbeatTimer === null) heartbeatTimer = setInterval(heartbeatBrowserSession, 2000);
  }

  function toast(message, type = '') {
    const element = $('toast');
    element.textContent = message;
    element.className = `toast ${type}`;
    element.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { element.hidden = true; }, 4200);
  }

  function selectedServer() {
    return state.servers.find((server) => server.id === selectedId) || null;
  }

  function serverCard(server, compact = false) {
    const status = ['working', 'failed', 'unchecked'].includes(server.status) ? server.status : 'unchecked';
    const classes = ['server-row', status, server.id === selectedId ? 'selected' : ''].join(' ');
    const ping = server.ping == null ? '—' : `${fa(server.ping)} ms`;
    const remove = compact ? '' : `<button type="button" class="button danger advanced-only" data-action="remove" data-id="${esc(server.id)}" title="حذف">حذف</button>`;
    const active = state.current && state.current.id === server.id ? '<span class="badge working">متصل</span>' : '';
    return `<article class="${classes}" data-server-id="${esc(server.id)}">
      <div class="server-main"><span class="server-name">${esc(server.name)}</span><span class="server-address ltr">${esc(server.address)}</span></div>
      <div class="server-meta"><span class="badge protocol-badge">${esc(server.protocol)}</span><span class="badge ${status}">${statusFa(status)}</span>${active}${server.own ? '<span class="badge neutral">شخصی</span>' : ''}</div>
      <span class="ping ltr">${ping}</span>
      <div class="row-actions">
        <button type="button" class="button primary" data-action="connect" data-id="${esc(server.id)}">اتصال</button>
        <button type="button" class="button secondary" data-action="test" data-id="${esc(server.id)}">تست</button>${remove}
      </div>
    </article>`;
  }

  function emptyState(title, copy, showAdd = true) {
    return `<div class="empty-state"><strong>${esc(title)}</strong><p>${esc(copy)}</p>${showAdd ? '<button type="button" class="button primary" data-action="add">افزودن اولین سرور</button>' : ''}</div>`;
  }

  function setHtml(element, html) {
    if (htmlCache.get(element) !== html) {
      element.innerHTML = html;
      htmlCache.set(element, html);
    }
  }

  function sortServersByPing() {
    // ``null`` means that a server has not been tested.  Number(null) is 0,
    // so it must be checked explicitly or untested rows appear fastest.
    const ping = (server) => (server.ping == null ? null : Number(server.ping));
    const working = (server) => {
      const value = ping(server);
      return value !== null && Number.isFinite(value) && value < 99999;
    };
    state.servers.sort((a, b) => {
      const aWorking = working(a);
      const bWorking = working(b);
      if (aWorking !== bWorking) return aWorking ? -1 : 1;
      if (aWorking && ping(a) !== ping(b)) return ping(a) - ping(b);
      return String(a.id).localeCompare(String(b.id));
    });
  }

  function renderServers() {
    // Ranking is automatic after every snapshot and test result; the button
    // below remains as an explicit re-sort for the current view.
    sortServersByPing();
    const recent = $('recent-list');
    const full = $('full-list');
    if (!state.servers.length) {
      setHtml(recent, emptyState('هنوز سروری اضافه نشده', 'یک لینک اضافه کنید تا اولین اتصال را شروع کنیم.'));
      setHtml(full, emptyState('لیست شما خالی است', 'لینک خودتان یا یک لیست آماده را ایمپورت کنید.'));
      return;
    }
    setHtml(recent, state.servers.slice(0, 4).map((server) => serverCard(server, true)).join(''));
    // Simple mode has no visible filter controls; never leave its list
    // unexpectedly filtered by a query used in advanced mode.
    const simpleMode = selectedUiMode() === 'simple';
    const query = simpleMode ? '' : ($('search-input').value || '').trim().toLowerCase();
    const filter = simpleMode ? 'all' : $('status-filter').value;
    const filtered = state.servers.filter((server) => {
      const matchesQuery = !query || `${server.name} ${server.address} ${server.protocol}`.toLowerCase().includes(query);
      const matchesStatus = filter === 'all' || server.status === filter || (filter === 'unchecked' && !['working', 'failed'].includes(server.status));
      return matchesQuery && matchesStatus;
    });
    setHtml(full, filtered.length ? filtered.map((server) => serverCard(server)).join('') : emptyState('نتیجه‌ای پیدا نشد', 'عبارت جستجو یا فیلتر وضعیت را تغییر دهید.', false));
  }

  function setValue(id, value) {
    const element = $(id);
    if (element && element.value !== String(value ?? '')) element.value = value ?? '';
  }

  function selectedUiMode() {
    return state.settings && state.settings.ui_mode === 'advanced' ? 'advanced' : 'simple';
  }

  function renderModeSwitch() {
    const mode = selectedUiMode();
    document.body.dataset.uiMode = mode;
    document.querySelectorAll('[data-mode]').forEach((button) => {
      const active = button.dataset.mode === mode;
      button.classList.toggle('active', active);
      button.setAttribute('aria-pressed', String(active));
      button.disabled = modeSaving;
    });
  }

  function applyUiMode() {
    renderModeSwitch();
    if (selectedUiMode() === 'simple') {
      if (currentView === 'settings' || currentView === 'logs') switchView('home');
      const importDialog = $('import-dialog');
      if (importDialog && importDialog.open) importDialog.close();
    }
  }

  async function changeUiMode(mode) {
    if (modeSaving || !['simple', 'advanced'].includes(mode) || mode === selectedUiMode()) return;
    modeSaving = true;
    renderModeSwitch();
    try {
      const data = await api('/api/settings', {
        method: 'POST', body: JSON.stringify({ ui_mode: mode }),
      });
      Object.assign(state, data.state);
      render();
      toast(mode === 'simple' ? 'حالت ساده فعال شد.' : 'حالت پیشرفته فعال شد.', 'success');
    } catch (error) {
      toast(error.message, 'error');
    } finally {
      modeSaving = false;
      renderModeSwitch();
    }
  }

  function renderSettings() {
    if (settingsDirty || !state.settings) return;
    const settings = state.settings;
    setValue('setting-target', settings.target_url);
    setValue('setting-test', settings.test_url);
    setValue('setting-fallback-test', settings.fallback_test_urls || '');
    setValue('setting-timeout', settings.timeout);
    setValue('setting-workers', settings.workers);
    setValue('setting-xray', settings.xray_path);
    $('setting-auto').checked = Boolean(settings.auto_connect);
    $('setting-discover').checked = Boolean(settings.auto_discover);
    $('setting-scan-v2ray').checked = Boolean(settings.scan_v2ray);
    $('setting-scan-classic').checked = Boolean(settings.scan_classic);
    const browser = $('setting-browser');
    const choices = ['auto', ...state.browsers];
    if (settings.browser && !choices.includes(settings.browser)) choices.push(settings.browser);
    setHtml(browser, choices.map((name) => `<option value="${esc(name)}">${name === 'auto' ? 'تشخیص خودکار' : esc(name)}</option>`).join(''));
    browser.value = settings.browser || 'auto';
  }

  function renderJobProgress(running) {
    const panel = $('job-progress');
    const jobMessage = $('job-message');
    const counts = $('job-progress-counts');
    const activePanel = $('job-active-tests');
    if (!running.length) {
      panel.hidden = true;
      jobMessage.hidden = true;
      counts.hidden = true;
      activePanel.hidden = true;
      return;
    }

    const job = running[running.length - 1];
    const track = $('job-progress-track');
    const fill = $('job-progress-fill');
    const value = $('job-progress-value');
    panel.hidden = false;
    jobMessage.hidden = false;
    jobMessage.textContent = runningJobText(job);

    const isTest = job.kind === 'test';
    const total = Number(job.total);
    const completed = Number(job.completed) || 0;
    const hasTotal = Number.isFinite(total) && total > 0;
    const remaining = job.remaining != null
      ? Number(job.remaining)
      : Math.max(0, (hasTotal ? total : completed) - completed);
    if (isTest && hasTotal) {
      counts.hidden = false;
      counts.textContent = `${fa(completed)} از ${fa(total)} انجام شد · ${fa(remaining)} مانده`;
    } else {
      counts.hidden = true;
      counts.textContent = '';
    }

    const activeTests = isTest && Array.isArray(job.active_tests) ? job.active_tests : [];
    if (activeTests.length) {
      activePanel.hidden = false;
      setHtml(activePanel, activeTests.map((test) => (
        `<div class="job-active-test"><strong>${esc(test.name)}</strong><span>${esc(testStageFa(test.stage))}</span></div>`
      )).join(''));
    } else {
      activePanel.hidden = true;
      setHtml(activePanel, '');
    }

    let rawPercent = job.progress;
    // Also understand snapshots from before progress metadata was added.
    if ((rawPercent === null || rawPercent === undefined) && Number(job.total) > 0 && job.completed != null) {
      rawPercent = Number(job.completed) * 100 / Number(job.total);
    }
    const hasPercent = rawPercent !== null && rawPercent !== undefined && rawPercent !== '' && Number.isFinite(Number(rawPercent));
    if (hasPercent) {
      const percent = Math.round(Math.max(0, Math.min(100, Number(rawPercent))));
      track.classList.remove('indeterminate');
      track.setAttribute('aria-valuenow', String(percent));
      track.setAttribute('aria-valuetext', `${fa(percent)} درصد`);
      fill.style.width = `${percent}%`;
      fill.style.transform = '';
      value.textContent = `${fa(percent)}٪`;
    } else {
      track.classList.add('indeterminate');
      track.removeAttribute('aria-valuenow');
      track.setAttribute('aria-valuetext', 'در حال انجام عملیات');
      fill.style.width = '';
      fill.style.transform = '';
      value.textContent = 'در حال انجام';
    }
  }

  const trafficStatusFa = (status) => ({
    connecting: 'در حال اتصال', active: 'فعال', done: 'پایان', error: 'خطا', closed: 'بسته',
  }[status] || 'ثبت');

  function formatBytes(value) {
    let number = Math.max(0, Number(value) || 0);
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    let unit = 0;
    while (number >= 1024 && unit < units.length - 1) {
      number /= 1024;
      unit += 1;
    }
    const digits = unit === 0 || number >= 10 ? 0 : 1;
    return `${fa(number.toFixed(digits))} ${units[unit]}`;
  }

  function formatTrafficTime(value) {
    if (!value) return '—';
    const date = new Date(Number(value) * 1000);
    if (Number.isNaN(date.getTime())) return '—';
    return date.toLocaleTimeString('fa-IR', { hour: '2-digit', minute: '2-digit', second: '2-digit' });
  }

  function renderTrafficChart(events) {
    const container = $('traffic-chart');
    if (!events.length) {
      setHtml(container, emptyState(
        'نموداری برای نمایش نیست',
        'پس از برقراری اتصال و عبور ترافیک، نمودار اینجا ظاهر می‌شود.',
        false,
      ));
      return;
    }
    const number = (value) => {
      const parsed = Number(value);
      return Number.isFinite(parsed) ? Math.max(0, parsed) : 0;
    };
    const rows = events.slice(0, 6).map((event) => ({
      label: event.id === 'xray-in0' ? 'Xray inbound (تجمعی)' : (event.destination || '—'),
      uplink: number(event.uplink),
      downlink: number(event.downlink),
    }));
    const maximum = rows.reduce((current, row) => Math.max(current, row.uplink, row.downlink), 1);
    const width = (value) => value > 0 ? Math.max(2, Math.min(100, value / maximum * 100)) : 0;
    const chartRows = rows.map((row) => {
      const label = esc(row.label);
      return `<div class="traffic-chart-row">
        <div class="traffic-chart-label" title="${label}">${label}</div>
        <div class="traffic-chart-series">
          <div class="traffic-chart-line">
            <span class="traffic-chart-series-name">ارسال</span>
            <div class="traffic-chart-track"><div class="traffic-chart-bar uplink" style="width:${width(row.uplink).toFixed(2)}%"></div></div>
            <strong>${formatBytes(row.uplink)}</strong>
          </div>
          <div class="traffic-chart-line">
            <span class="traffic-chart-series-name">دریافت</span>
            <div class="traffic-chart-track"><div class="traffic-chart-bar downlink" style="width:${width(row.downlink).toFixed(2)}%"></div></div>
            <strong>${formatBytes(row.downlink)}</strong>
          </div>
        </div>
      </div>`;
    }).join('');
    setHtml(container, chartRows);
  }

  function renderTraffic() {
    const traffic = state.traffic || {};
    const active = Boolean(traffic.active);
    const uplink = Number(traffic.uplink) || 0;
    const downlink = Number(traffic.downlink) || 0;
    $('traffic-downlink').textContent = formatBytes(downlink);
    $('traffic-uplink').textContent = formatBytes(uplink);
    $('traffic-total').textContent = formatBytes(uplink + downlink);
    $('traffic-downlink-rate').textContent = `${formatBytes(traffic.downlink_rate)}/s`;
    $('traffic-uplink-rate').textContent = `${formatBytes(traffic.uplink_rate)}/s`;
    $('traffic-connections').textContent = `${fa(Number(traffic.connections) || 0)} اتصال`;
    $('traffic-active').textContent = fa(Number(traffic.active_connections) || 0);
    const source = traffic.source === 'xray' ? 'Xray' : 'Classic';
    $('traffic-context').textContent = traffic.server ? `${traffic.server} · ${source}` : 'اتصالی فعال نیست';
    $('traffic-status').textContent = active ? 'زنده' : 'غیرفعال';
    $('traffic-status').className = `badge ${active ? 'working' : 'neutral'}`;

    const note = $('traffic-note');
    if (traffic.source === 'xray' && !traffic.metrics_available) {
      note.hidden = false;
      note.textContent = traffic.metrics_seen
        ? 'آمار لحظه‌ای Xray در دسترس نیست؛ آخرین مقادیر نمایش داده می‌شود.'
        : 'آمار لحظه‌ای Xray هنوز در دسترس نیست؛ چند لحظه صبر کنید.';
    } else {
      note.hidden = true;
    }

    const events = Array.isArray(traffic.events) ? traffic.events : [];
    renderTrafficChart(events);
    if (!events.length) {
      setHtml($('traffic-events'), emptyState(
        'هنوز ترافیکی ثبت نشده است',
        active ? 'اتصال را برقرار کنید و مرور کنید؛ رویدادها اینجا ظاهر می‌شوند.' : 'برای شروع، یک سرور را تست یا متصل کنید.',
        false,
      ));
      return;
    }
    const rows = events.map((event) => {
      const status = trafficStatusFa(event.status);
      const badgeClass = event.status === 'active' ? 'working' : event.status === 'error' ? 'failed' : 'neutral';
      const destination = event.id === 'xray-in0' ? 'Xray inbound (تجمعی)' : (event.destination || '—');
      const up = event.uplink == null ? '—' : formatBytes(event.uplink);
      const down = event.downlink == null ? '—' : formatBytes(event.downlink);
      return `<article class="traffic-event">
        <div class="traffic-event-heading"><strong class="ltr">${esc(destination)}</strong><span class="badge ${badgeClass}">${status}</span></div>
        <div class="traffic-event-meta"><span>${formatTrafficTime(event.started_at)}</span><span>دریافت: ${down}</span><span>ارسال: ${up}</span></div>
      </article>`;
    }).join('');
    setHtml($('traffic-events'), rows);
  }

  function render() {
    applyUiMode();
    const running = state.jobs.filter((job) => job.status === 'running');
    const discovering = running.some((job) => job.kind === 'discover');
    // Discovery is a background refresh; it must not lock the connection UI.
    const busy = running.some((job) => job.kind !== 'discover');
    const current = state.current;
    const proxyWarning = Boolean(current && current.system_proxy_error);
    const selected = selectedServer();
    const header = $('header-status');
    header.className = `status-pill ${current && !proxyWarning ? 'online' : ''} ${running.length ? 'busy' : ''}`;
    $('header-status-text').textContent = busy ? 'در حال انجام کار' : discovering ? 'در حال جستجوی سرورها' : current ? (proxyWarning ? 'تونل محلی' : 'متصل') : 'آماده';
    $('nav-count').textContent = fa(state.counts.total);
    $('working-count').textContent = fa(state.counts.working);
    $('last-ping').textContent = state.counts.last_ping == null ? '—' : `${fa(state.counts.last_ping)} ms`;
    $('engine-status').textContent = state.engine && state.engine.ready ? 'آماده' : 'درخواست هنگام نیاز';

    if (selected) {
      $('selected-name').textContent = selected.name;
      $('selected-address').textContent = selected.address;
    } else {
      $('selected-name').textContent = 'هنوز سروری انتخاب نشده';
      $('selected-address').textContent = '—';
    }
    const sameCurrent = Boolean(current && selected && current.id === selected.id);
    $('connect-main').disabled = busy || !selected;
    $('test-main').disabled = busy || !selected;
    $('connect-main').textContent = sameCurrent ? 'باز کردن مرورگر' : 'اتصال';
    $('test-all').disabled = busy || !state.servers.length;
    document.querySelectorAll('[data-action="discover"], #discover-button').forEach((button) => {
      button.disabled = busy || discovering;
    });
    $('disconnect-button').disabled = !current || busy;
    $('open-browser-button').disabled = !current || busy;

    if (current) {
      $('active-badge').textContent = proxyWarning ? 'تونل محلی' : 'متصل';
      $('active-badge').className = `badge ${proxyWarning ? 'warning' : 'working'}`;
      $('active-title').textContent = proxyWarning ? 'پراکسی سیستم در دسترس نیست' : 'اتصال فعال است';
      $('active-server').textContent = proxyWarning ? `${current.name} · مرورگر مستقیم باز نشد` : current.name;
      $('active-proxy').textContent = current.proxy_url;
      const targetLabels = { browser: 'فقط مرورگر', system: 'ویندوز / سیستم', both: 'مرورگر و ویندوز / سیستم' };
      $('active-target').textContent = targetLabels[current.target] || '—';
      document.querySelector('.signal').classList.add('active');
    } else {
      $('active-badge').textContent = 'غیرفعال';
      $('active-badge').className = 'badge neutral';
      $('active-title').textContent = 'هنوز متصل نیستید';
      $('active-server').textContent = 'یک سرور انتخاب کنید تا شروع کنیم.';
      $('active-proxy').textContent = '—';
      $('active-target').textContent = '—';
      document.querySelector('.signal').classList.remove('active');
    }
    renderJobProgress(running);
    renderServers();
    renderSettings();
    renderTraffic();
    const logsText = state.logs.join('\n') || 'هنوز رویدادی ثبت نشده است.';
    if ($('log-output').textContent !== logsText) $('log-output').textContent = logsText;
    if (currentView === 'logs') $('log-output').scrollTop = $('log-output').scrollHeight;
  }

  async function loadState() {
    if (loading) { reloadRequested = true; return; }
    loading = true;
    try {
      const data = await api('/api/state');
      Object.assign(state, data);
      if (!selectedId && state.servers.length) selectedId = state.servers[0].id;
      if (selectedId && !state.servers.some((server) => server.id === selectedId)) selectedId = state.servers[0]?.id || null;
      if (firstSnapshot) {
        // Do not show old finished jobs, but keep running jobs observable so
        // an automatic startup discovery still reports its final result.
        state.jobs.forEach((job) => {
          if (job.status !== 'running') seenJobs.add(job.id);
        });
        firstSnapshot = false;
      } else {
        state.jobs.forEach((job) => {
          if (!seenJobs.has(job.id) && job.status !== 'running') {
            seenJobs.add(job.id);
            if (job.status === 'error') toast(job.error || job.message || 'عملیات ناموفق بود.', 'error');
            else if (job.status === 'done') {
              const warning = job.warning ? ` ${job.warning}` : '';
              toast(doneJobText(job) + warning, job.warning ? 'warning' : 'success');
            }
          }
        });
      }
      render();
    } catch (error) {
      $('header-status-text').textContent = 'خطای اتصال به برنامه';
      if (!firstSnapshot) toast(error.message, 'error');
    } finally {
      loading = false;
      if (reloadRequested) {
        reloadRequested = false;
        loadState();
      }
    }
  }

  function switchView(view) {
    if (selectedUiMode() === 'simple' && ['settings', 'logs'].includes(view)) view = 'home';
    currentView = view;
    document.querySelectorAll('.view').forEach((element) => { element.hidden = element.id !== `view-${view}`; });
    document.querySelectorAll('[data-view]').forEach((button) => {
      if (button.classList.contains('nav-button')) button.classList.toggle('active', button.dataset.view === view);
    });
    if (view === 'servers') renderServers();
    if (view === 'traffic') renderTraffic();
    if (view === 'settings') renderSettings();
    if (view === 'logs') $('log-output').scrollTop = $('log-output').scrollHeight;
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  async function runJob(path, payload, message) {
    try {
      await api(path, { method: 'POST', body: JSON.stringify(payload) });
      toast(message || 'عملیات شروع شد.', 'success');
      await loadState();
    } catch (error) {
      toast(error.message, 'error');
    }
  }

  function fillBrowserPicker(select) {
    const names = [...new Set(state.browsers || [])];
    select.innerHTML = '<option value="">انتخاب مرورگر…</option>' + names.map((name) =>
      `<option value="${esc(name)}">${esc(name)}</option>`).join('');
    select.value = '';
  }

  function updateConnectionBrowserField() {
    const target = $('connection-target').value;
    const autoOpen = target === 'system' && Boolean(state.settings && state.settings.auto_connect);
    const needed = ['browser', 'both'].includes(target) || autoOpen;
    $('connection-browser-field').hidden = !needed;
    $('connection-browser-note').hidden = !needed;
    $('connection-browser-note').textContent = autoOpen
      ? 'باز شدن خودکار مرورگر فعال است؛ برای ادامه، مرورگر را انتخاب کنید.'
      : 'برای حالت مرورگر یا هر دو، انتخاب مرورگر لازم است.';
    $('connection-browser').required = needed;
  }

  function openConnectionDialog(serverId) {
    connectionServerId = serverId;
    $('connection-target').value = '';
    fillBrowserPicker($('connection-browser'));
    updateConnectionBrowserField();
    if (!$('connection-dialog').open) $('connection-dialog').showModal();
    setTimeout(() => $('connection-target').focus(), 50);
  }

  function openBrowserPicker() {
    if (!state.current) { toast('ابتدا یک اتصال فعال بسازید.', 'error'); return; }
    fillBrowserPicker($('browser-choice'));
    if (!$('browser-dialog').open) $('browser-dialog').showModal();
    setTimeout(() => $('browser-choice').focus(), 50);
  }

  async function connectSelected() {
    if (!state.servers.length) { openAddDialog(); return; }
    if (!selectedServer()) selectedId = state.servers[0].id;
    const server = selectedServer();
    if (!server) return;
    if (state.current && state.current.id !== server.id &&
        !window.confirm('اتصال فعلی قطع و سرور جدید استفاده شود؟')) return;
    if (state.current && state.current.id === server.id) {
      // Pressing Connect on the active server still asks for a browser; it
      // never silently chooses the saved or first discovered browser.
      openBrowserPicker();
      return;
    }
    openConnectionDialog(server.id);
  }

  async function discoverServers() {
    if (state.jobs.some((job) => job.status === 'running' && job.kind !== 'discover')) {
      toast('عملیات دیگری در حال اجرا است؛ صبر کنید.', 'error');
      return;
    }
    if (state.jobs.some((job) => job.kind === 'discover' && job.status === 'running')) {
      toast('جستجوی سرورها در حال اجرا است؛ صبر کنید.', 'error');
      return;
    }
    await runJob('/api/servers/discover', {}, 'جستجوی خودکار سرورها شروع شد.');
  }

  async function testSelected(all = false) {
    if (!all && !selectedServer()) {
      if (!state.servers.length) { openAddDialog(); return; }
      selectedId = state.servers[0].id;
    }
    await runJob('/api/servers/test', all ? { all: true } : { id: selectedId }, all ? 'تست همهٔ سرورها شروع شد.' : 'تست سرور شروع شد.');
  }

  function openAddDialog() {
    if (!$('add-dialog').open) $('add-dialog').showModal();
    setTimeout(() => $('links-input').focus(), 50);
  }
  function openImportDialog() {
    if (selectedUiMode() === 'simple') {
      toast('ایمپورت از URL در حالت پیشرفته در دسترس است.', 'error');
      return;
    }
    if (!$('import-dialog').open) $('import-dialog').showModal();
    setTimeout(() => $('import-url').focus(), 50);
  }

  function bindEvents() {
    document.querySelectorAll('[data-mode]').forEach((button) => {
      button.addEventListener('click', () => changeUiMode(button.dataset.mode));
    });
    document.addEventListener('click', async (event) => {
      const viewButton = event.target.closest('[data-view]');
      if (viewButton) { switchView(viewButton.dataset.view); return; }
      const closeButton = event.target.closest('[data-close]');
      if (closeButton) { $(closeButton.dataset.close).close(); return; }
      const actionButton = event.target.closest('[data-action]');
      if (actionButton) {
        const action = actionButton.dataset.action;
        const id = actionButton.dataset.id;
        if (action === 'add') openAddDialog();
        if (action === 'import') openImportDialog();
        if (action === 'discover') await discoverServers();
        if (action === 'connect') { selectedId = id; await connectSelected(); }
        if (action === 'test') { selectedId = id; await testSelected(false); }
        if (action === 'remove' && id) {
          if (!window.confirm('این سرور از لیست حذف شود؟')) return;
          try { await api('/api/servers/remove', { method: 'POST', body: JSON.stringify({ id }) }); selectedId = null; await loadState(); toast('سرور حذف شد.', 'success'); }
          catch (error) { toast(error.message, 'error'); }
        }
        return;
      }
      const row = event.target.closest('[data-server-id]');
      if (row) { selectedId = row.dataset.serverId; render(); }
    });

    $('connect-main').addEventListener('click', () => connectSelected());
    $('test-main').addEventListener('click', () => testSelected(false));
    $('test-all').addEventListener('click', () => testSelected(true));
    $('add-button').addEventListener('click', openAddDialog);
    $('import-button').addEventListener('click', openImportDialog);
    $('discover-button').addEventListener('click', discoverServers);
    $('sort-servers').addEventListener('click', () => {
      sortServersByPing();
      renderServers();
      toast('سرورهای سالم بر اساس پینگ مرتب شدند.', 'success');
    });
    $('refresh-button').addEventListener('click', async () => {
      try {
        const data = await api('/api/servers/refresh', { method: 'POST', body: '{}' });
        Object.assign(state, data.state);
        if (!selectedId || !state.servers.some((server) => server.id === selectedId)) selectedId = state.servers[0]?.id || null;
        render();
        toast('لیست سرورها و تنظیمات از دیسک به‌روز شد.', 'success');
      } catch (error) { toast(error.message, 'error'); }
    });
    $('traffic-refresh').addEventListener('click', async () => {
      await loadState();
    });
    $('data-folder-button').addEventListener('click', async () => {
      try {
        const data = await api('/api/data-folder', { method: 'POST', body: '{}' });
        toast(`پوشهٔ داده باز شد: ${data.path}`, 'success');
      } catch (error) { toast(error.message, 'error'); }
    });
    $('check-xray').addEventListener('click', async () => {
      const path = $('setting-xray').value.trim();
      if (!path) { toast('ابتدا مسیر executable را وارد کنید.', 'error'); return; }
      try {
        await api('/api/xray/check', { method: 'POST', body: JSON.stringify({ path }) });
        toast('مسیر Xray معتبر است.', 'success');
      } catch (error) { toast(error.message, 'error'); }
    });
    $('disconnect-button').addEventListener('click', async () => {
      try { await api('/api/disconnect', { method: 'POST', body: '{}' }); await loadState(); toast('اتصال قطع شد.', 'success'); }
      catch (error) { toast(error.message, 'error'); }
    });
    $('open-browser-button').addEventListener('click', () => openBrowserPicker());
    $('connection-target').addEventListener('change', updateConnectionBrowserField);
    $('connection-form').addEventListener('submit', async (event) => {
      event.preventDefault();
      const target = $('connection-target').value;
      const browserName = $('connection-browser').value;
      if (!target) { toast('ابتدا مقصد اتصال را انتخاب کنید.', 'error'); return; }
      const autoOpen = target === 'system' && Boolean(state.settings && state.settings.auto_connect);
      if ((['browser', 'both'].includes(target) || autoOpen) && !browserName) {
        toast('برای باز کردن مرورگر، یکی از مرورگرها را انتخاب کنید.', 'error');
        return;
      }
      const id = connectionServerId;
      $('connection-dialog').close();
      const payload = { id, target, session_id: sessionId };
      if (browserName) payload.browser_name = browserName;
      if (target !== 'system') payload.open_browser = true;
      await runJob('/api/connect', payload, 'در حال اتصال به سرور…');
    });
    $('browser-form').addEventListener('submit', async (event) => {
      event.preventDefault();
      const browserName = $('browser-choice').value;
      if (!browserName) { toast('ابتدا یک مرورگر انتخاب کنید.', 'error'); return; }
      $('browser-dialog').close();
      try {
        await api('/api/browser', { method: 'POST', body: JSON.stringify({ browser_name: browserName }) });
        toast('مرورگر با اتصال فعال باز شد.', 'success');
      } catch (error) { toast(error.message, 'error'); }
    });
    $('links-file').addEventListener('change', async (event) => {
      const file = event.target.files && event.target.files[0];
      if (!file) return;
      try {
        if (file.size > 5 * 1024 * 1024) throw new Error('حجم فایل نباید بیشتر از ۵ مگابایت باشد.');
        const text = await file.text();
        $('links-input').value = text;
        toast(`فایل ${file.name} خوانده شد؛ اکنون می‌توانید لینک‌ها را اضافه کنید.`, 'success');
      } catch (error) { toast(error.message || 'خواندن فایل ممکن نشد.', 'error'); }
    });
    $('search-input').addEventListener('input', renderServers);
    $('status-filter').addEventListener('change', renderServers);
    $('save-log').addEventListener('click', async () => {
      try {
        const response = await fetch('/api/logs/export');
        if (!response.ok) throw new Error(`خطای دریافت گزارش (${response.status})`);
        const blob = await response.blob();
        const url = URL.createObjectURL(blob);
        const link = document.createElement('a');
        link.href = url;
        link.download = 'arena-proxy.log';
        document.body.appendChild(link);
        link.click();
        link.remove();
        setTimeout(() => URL.revokeObjectURL(url), 1000);
        toast('گزارش دانلود شد.', 'success');
      } catch (error) { toast(error.message, 'error'); }
    });
    $('clear-log').addEventListener('click', async () => {
      try { await api('/api/logs/clear', { method: 'POST', body: '{}' }); await loadState(); }
      catch (error) { toast(error.message, 'error'); }
    });
    $('legacy-button').addEventListener('click', async () => {
      try { await api('/api/legacy', { method: 'POST', body: '{}' }); toast('نسخهٔ قدیمی باز شد.', 'success'); }
      catch (error) { toast(error.message, 'error'); }
    });

    $('add-form').addEventListener('submit', async (event) => {
      event.preventDefault();
      const button = event.target.querySelector('[type="submit"]');
      button.disabled = true;
      try {
        const data = await api('/api/servers/add', { method: 'POST', body: JSON.stringify({ text: $('links-input').value, own: $('own-config').checked }) });
        $('add-dialog').close();
        $('add-form').reset();
        Object.assign(state, data.state);
        const addedIds = Array.isArray(data.ids) ? data.ids : [];
        if (addedIds.length) selectedId = addedIds[0];
        if (selectedId && !state.servers.some((server) => server.id === selectedId)) selectedId = state.servers[0]?.id || null;
        if (!state.servers.length) selectedId = null;
        render();
        if (data.errors.length) toast(`${data.added} لینک اضافه شد؛ ${data.errors.length} لینک نامعتبر بود. ${data.errors[0]}`, 'error');
        else if (!data.added) toast('لینک معتبر یا پشتیبانی‌شده پیدا نشد.', 'error');
        else toast(`${data.added} سرور با موفقیت اضافه شد.`, 'success');
      } catch (error) { toast(error.message, 'error'); }
      finally { button.disabled = false; }
    });
    $('import-form').addEventListener('submit', async (event) => {
      event.preventDefault();
      const button = event.target.querySelector('[type="submit"]');
      button.disabled = true;
      try {
        await api('/api/servers/import', { method: 'POST', body: JSON.stringify({ url: $('import-url').value }) });
        $('import-dialog').close();
        $('import-form').reset();
        toast('دریافت لیست شروع شد؛ نتیجه در گزارش دیده می‌شود.', 'success');
        await loadState();
      } catch (error) { toast(error.message, 'error'); }
      finally { button.disabled = false; }
    });
    $('settings-form').addEventListener('submit', async (event) => {
      event.preventDefault();
      const payload = {
        target_url: $('setting-target').value, test_url: $('setting-test').value,
        fallback_test_urls: $('setting-fallback-test').value,
        timeout: Number($('setting-timeout').value), workers: Number($('setting-workers').value),
        browser: $('setting-browser').value, xray_path: $('setting-xray').value,
        auto_connect: $('setting-auto').checked, auto_discover: $('setting-discover').checked,
        scan_v2ray: $('setting-scan-v2ray').checked, scan_classic: $('setting-scan-classic').checked,
      };
      try {
        const data = await api('/api/settings', { method: 'POST', body: JSON.stringify(payload) });
        settingsDirty = false;
        Object.assign(state, data.state);
        render();
        toast('تنظیمات ذخیره شد.', 'success');
      } catch (error) { toast(error.message, 'error'); }
    });
    $('settings-form').addEventListener('input', () => { settingsDirty = true; });
    $('settings-form').addEventListener('change', () => { settingsDirty = true; });

    document.querySelectorAll('dialog').forEach((dialog) => {
      dialog.addEventListener('click', (event) => { if (event.target === dialog) dialog.close(); });
    });
  }

  document.addEventListener('DOMContentLoaded', () => {
    bindEvents();
    startBrowserSession();
    window.addEventListener('pagehide', () => {
      // Notify for normal unload and BFCache as well.  A replacement page or
      // pageshow can cancel the short grace period; skipping this event for
      // BFCache leaves the proxy active until the long heartbeat timeout.
      closeBrowserSession();
    });
    window.addEventListener('pageshow', (event) => {
      if (event.persisted) {
        // Reuse the BFCache document's ID.  Opening it resets the heartbeat
        // and avoids leaving a second, stale session alive in the server.
        sessionCloseSent = false;
        sessionOpen = false;
        startBrowserSession();
      }
    });
    document.addEventListener('visibilitychange', () => {
      if (!document.hidden) heartbeatBrowserSession();
    });
  });
})();
