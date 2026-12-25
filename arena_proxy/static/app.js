(() => {
  'use strict';

  const $ = (id) => document.getElementById(id);
  const state = {
    servers: [], current: null, settings: {}, browsers: [], logs: [], jobs: [],
    counts: { total: 0, working: 0 },
  };
  let selectedId = null;
  let currentView = 'home';
  let loading = false;
  let settingsDirty = false;
  let toastTimer = null;
  let firstSnapshot = true;
  const seenJobs = new Set();

  const esc = (value) => String(value ?? '').replace(/[&<>"']/g, (char) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  }[char]));
  const fa = (value) => Number(value || 0).toLocaleString('fa-IR');
  const statusFa = (status) => ({ working: 'سالم', failed: 'ناموفق', unchecked: 'تست نشده' }[status] || 'تست نشده');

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
    const remove = compact ? '' : `<button type="button" class="button danger" data-action="remove" data-id="${esc(server.id)}" title="حذف">حذف</button>`;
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

  function renderServers() {
    const recent = $('recent-list');
    const full = $('full-list');
    if (!state.servers.length) {
      recent.innerHTML = emptyState('هنوز سروری اضافه نشده', 'یک لینک اضافه کنید تا اولین اتصال را شروع کنیم.');
      full.innerHTML = emptyState('لیست شما خالی است', 'لینک خودتان یا یک لیست آماده را ایمپورت کنید.');
      return;
    }
    recent.innerHTML = state.servers.slice(0, 4).map((server) => serverCard(server, true)).join('');
    const query = ($('search-input').value || '').trim().toLowerCase();
    const filter = $('status-filter').value;
    const filtered = state.servers.filter((server) => {
      const matchesQuery = !query || `${server.name} ${server.address} ${server.protocol}`.toLowerCase().includes(query);
      const matchesStatus = filter === 'all' || server.status === filter || (filter === 'unchecked' && !['working', 'failed'].includes(server.status));
      return matchesQuery && matchesStatus;
    });
    full.innerHTML = filtered.length ? filtered.map((server) => serverCard(server)).join('') : emptyState('نتیجه‌ای پیدا نشد', 'عبارت جستجو یا فیلتر وضعیت را تغییر دهید.', false);
  }

  function setValue(id, value) {
    const element = $(id);
    if (element && element.value !== String(value ?? '')) element.value = value ?? '';
  }

  function renderSettings() {
    if (settingsDirty || !state.settings) return;
    const settings = state.settings;
    setValue('setting-target', settings.target_url);
    setValue('setting-test', settings.test_url);
    setValue('setting-timeout', settings.timeout);
    setValue('setting-workers', settings.workers);
    setValue('setting-xray', settings.xray_path);
    $('setting-auto').checked = Boolean(settings.auto_connect);
    $('setting-scan-v2ray').checked = Boolean(settings.scan_v2ray);
    $('setting-scan-classic').checked = Boolean(settings.scan_classic);
    const browser = $('setting-browser');
    const choices = ['auto', ...state.browsers];
    if (settings.browser && !choices.includes(settings.browser)) choices.push(settings.browser);
    browser.innerHTML = choices.map((name) => `<option value="${esc(name)}">${name === 'auto' ? 'تشخیص خودکار' : esc(name)}</option>`).join('');
    browser.value = settings.browser || 'auto';
  }

  function render() {
    const running = state.jobs.filter((job) => job.status === 'running');
    const busy = running.length > 0;
    const current = state.current;
    const selected = selectedServer();
    const header = $('header-status');
    header.className = `status-pill ${current ? 'online' : ''} ${busy ? 'busy' : ''}`;
    $('header-status-text').textContent = busy ? 'در حال انجام کار' : current ? 'متصل' : 'آماده';
    $('nav-count').textContent = fa(state.counts.total);
    $('working-count').textContent = fa(state.counts.working);

    if (selected) {
      $('selected-name').textContent = selected.name;
      $('selected-address').textContent = selected.address;
    } else {
      $('selected-name').textContent = 'هنوز سروری انتخاب نشده';
      $('selected-address').textContent = '—';
    }
    $('connect-main').disabled = busy || !selected;
    $('test-main').disabled = busy || !selected;
    $('connect-main').textContent = current && selected && current.id === selected.id ? 'باز کردن مرورگر' : 'اتصال و باز کردن مرورگر';
    $('test-all').disabled = busy || !state.servers.length;
    $('disconnect-button').disabled = !current || busy;
    $('open-browser-button').disabled = !current || busy;

    if (current) {
      $('active-badge').textContent = 'متصل';
      $('active-badge').className = 'badge working';
      $('active-title').textContent = 'اتصال فعال است';
      $('active-server').textContent = current.name;
      $('active-proxy').textContent = current.proxy_url;
      document.querySelector('.signal').classList.add('active');
    } else {
      $('active-badge').textContent = 'غیرفعال';
      $('active-badge').className = 'badge neutral';
      $('active-title').textContent = 'هنوز متصل نیستید';
      $('active-server').textContent = 'یک سرور انتخاب کنید تا شروع کنیم.';
      $('active-proxy').textContent = '—';
      document.querySelector('.signal').classList.remove('active');
    }
    const jobMessage = $('job-message');
    if (running.length) {
      jobMessage.hidden = false;
      jobMessage.textContent = running[running.length - 1].message || 'در حال انجام عملیات…';
    } else {
      jobMessage.hidden = true;
    }
    renderServers();
    renderSettings();
    $('log-output').textContent = state.logs.join('\n') || 'هنوز رویدادی ثبت نشده است.';
    if (currentView === 'logs') $('log-output').scrollTop = $('log-output').scrollHeight;
  }

  async function loadState() {
    if (loading) return;
    loading = true;
    try {
      const data = await api('/api/state');
      Object.assign(state, data);
      if (!selectedId && state.servers.length) selectedId = state.servers[0].id;
      if (selectedId && !state.servers.some((server) => server.id === selectedId)) selectedId = state.servers[0]?.id || null;
      if (firstSnapshot) {
        // Do not show a pile of old job notifications on the first page load.
        state.jobs.forEach((job) => seenJobs.add(job.id));
        firstSnapshot = false;
      } else {
        state.jobs.forEach((job) => {
          if (!seenJobs.has(job.id) && job.status !== 'running') {
            seenJobs.add(job.id);
            if (job.status === 'error') toast(job.message || 'عملیات ناموفق بود.', 'error');
            else if (job.status === 'done') toast(job.message || 'عملیات انجام شد.', 'success');
          }
        });
      }
      render();
    } catch (error) {
      $('header-status-text').textContent = 'خطای اتصال به برنامه';
      if (!firstSnapshot) toast(error.message, 'error');
    } finally {
      loading = false;
    }
  }

  function switchView(view) {
    currentView = view;
    document.querySelectorAll('.view').forEach((element) => { element.hidden = element.id !== `view-${view}`; });
    document.querySelectorAll('[data-view]').forEach((button) => {
      if (button.classList.contains('nav-button')) button.classList.toggle('active', button.dataset.view === view);
    });
    if (view === 'servers') renderServers();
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

  async function connectSelected(openBrowser = true) {
    if (!state.servers.length) { openAddDialog(); return; }
    if (!selectedServer()) selectedId = state.servers[0].id;
    const server = selectedServer();
    if (!server) return;
    if (state.current && state.current.id === server.id && openBrowser) {
      try { await api('/api/browser', { method: 'POST', body: '{}' }); toast('مرورگر با اتصال فعال باز شد.', 'success'); }
      catch (error) { toast(error.message, 'error'); }
      return;
    }
    await runJob('/api/connect', { id: server.id, open_browser: openBrowser }, 'در حال اتصال به سرور…');
  }

  async function testSelected(all = false) {
    if (!all && !selectedServer()) {
      if (!state.servers.length) { openAddDialog(); return; }
      selectedId = state.servers[0].id;
    }
    await runJob('/api/servers/test', all ? { all: true } : { id: selectedId }, all ? 'تست همهٔ سرورها شروع شد.' : 'تست سرور شروع شد.');
  }

  function openAddDialog() { $('add-dialog').showModal(); setTimeout(() => $('links-input').focus(), 50); }
  function openImportDialog() { $('import-dialog').showModal(); setTimeout(() => $('import-url').focus(), 50); }

  function bindEvents() {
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
        if (action === 'connect') { selectedId = id; await connectSelected(true); }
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

    $('connect-main').addEventListener('click', () => connectSelected(true));
    $('test-main').addEventListener('click', () => testSelected(false));
    $('test-all').addEventListener('click', () => testSelected(true));
    $('add-button').addEventListener('click', openAddDialog);
    $('import-button').addEventListener('click', openImportDialog);
    $('refresh-button').addEventListener('click', async () => { await loadState(); toast('وضعیت به‌روز شد.', 'success'); });
    $('disconnect-button').addEventListener('click', async () => {
      try { await api('/api/disconnect', { method: 'POST', body: '{}' }); await loadState(); toast('اتصال قطع شد.', 'success'); }
      catch (error) { toast(error.message, 'error'); }
    });
    $('open-browser-button').addEventListener('click', async () => {
      try { await api('/api/browser', { method: 'POST', body: '{}' }); toast('مرورگر با اتصال فعال باز شد.', 'success'); }
      catch (error) { toast(error.message, 'error'); }
    });
    $('search-input').addEventListener('input', renderServers);
    $('status-filter').addEventListener('change', renderServers);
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
        render();
        if (data.errors.length) toast(`${data.added} لینک اضافه شد؛ ${data.errors.length} لینک نامعتبر بود.`, 'error');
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
        timeout: Number($('setting-timeout').value), workers: Number($('setting-workers').value),
        browser: $('setting-browser').value, xray_path: $('setting-xray').value,
        auto_connect: $('setting-auto').checked, scan_v2ray: $('setting-scan-v2ray').checked,
        scan_classic: $('setting-scan-classic').checked,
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
    loadState();
    setInterval(loadState, 1200);
  });
})();
