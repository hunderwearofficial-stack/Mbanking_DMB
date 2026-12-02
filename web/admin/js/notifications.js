(function () {
  let adminNotifTimer = null;
  let adminNotifInitialized = false;
  const adminNotifSeenIds = new Set();

  function getEl(id) {
    return document.getElementById(id);
  }

  function formatRelativeTime(iso) {
    if (!iso) return '';
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return '';
    const diffSec = Math.max(0, Math.floor((Date.now() - d.getTime()) / 1000));
    if (diffSec < 60) return 'Baru saja';
    if (diffSec < 3600) return `${Math.floor(diffSec / 60)} mnt lalu`;
    if (diffSec < 86400) return `${Math.floor(diffSec / 3600)} jam lalu`;
    return d.toLocaleDateString('id-ID', { day: '2-digit', month: 'short', hour: '2-digit', minute: '2-digit' });
  }

  function playNotifChime() {
    try {
      const AudioCtx = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtx) return;
      const ctx = new AudioCtx();
      const now = ctx.currentTime;
      [880, 1174.66].forEach((freq, i) => {
        const osc = ctx.createOscillator();
        const gain = ctx.createGain();
        osc.type = 'sine';
        osc.frequency.setValueAtTime(freq, now + i * 0.12);
        gain.gain.setValueAtTime(0.18, now + i * 0.12);
        gain.gain.exponentialRampToValueAtTime(0.001, now + i * 0.12 + 0.24);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(now + i * 0.12);
        osc.stop(now + i * 0.12 + 0.25);
      });
    } catch (_) {}
  }

  function showDesktopNotif(item) {
    if (typeof Notification === 'undefined' || Notification.permission !== 'granted') return;
    try {
      const n = new Notification(item.title || 'Pengajuan Baru Bank DMB', {
        body: item.subtitle || 'Ada pengajuan baru menunggu tindak lanjut di Backoffice.',
        tag: `dmb-admin-${item.id}`,
      });
      n.onclick = () => {
        window.focus();
        if (item.tab && typeof switchTab === 'function') switchTab(item.tab);
        n.close();
      };
    } catch (_) {}
  }

  function updatePermButton() {
    const btn = getEl('adminNotifPermBtn');
    if (!btn || typeof Notification === 'undefined') return;
    if (Notification.permission === 'granted') {
      btn.textContent = 'Notif Browser Aktif ✓';
      btn.className = 'px-2 py-1 rounded-lg text-[10px] font-bold bg-emerald-50 text-emerald-700 border border-emerald-200';
    } else if (Notification.permission === 'denied') {
      btn.textContent = 'Notif Diblokir Browser';
      btn.className = 'px-2 py-1 rounded-lg text-[10px] font-bold bg-rose-50 text-rose-700 border border-rose-200';
    } else {
      btn.textContent = 'Aktifkan Notif Browser';
      btn.className = 'px-2 py-1 rounded-lg text-[10px] font-bold bg-blue-50 text-[#033172] border border-blue-200 hover:bg-blue-100';
    }
  }

  function badgeColor(kind) {
    if (kind === 'withdrawal') return 'bg-emerald-100 text-emerald-800';
    if (kind === 'disbursement') return 'bg-amber-100 text-amber-800';
    if (kind === 'ekyc') return 'bg-cyan-100 text-cyan-800';
    if (kind === 'helpdesk') return 'bg-indigo-100 text-indigo-800';
    if (kind === 'approval') return 'bg-purple-100 text-purple-800';
    return 'bg-blue-100 text-blue-800';
  }

  function renderFeed(data) {
    const badge = getEl('adminNotifBadge');
    const summaryEl = getEl('adminNotifSummary');
    const listEl = getEl('adminNotifList');

    const total = Number(data.total_pending || 0);
    if (badge) {
      if (total > 0) {
        badge.textContent = total > 99 ? '99+' : String(total);
        badge.classList.remove('hidden');
      } else {
        badge.classList.add('hidden');
      }
    }

    const c = data.counts || {};
    if (summaryEl) {
      const pills = [
        { label: 'Penarikan', count: c.withdrawals || 0, tab: 'withdrawals' },
        { label: 'Pengajuan', count: c.product_applications || 0, tab: 'product-applications' },
        { label: 'Pencairan', count: c.deposit_disbursements || 0, tab: 'deposit-disbursements' },
        { label: 'e-KYC', count: c.ekyc || 0, tab: 'ekyc' },
        { label: 'Helpdesk', count: c.helpdesk || 0, tab: 'helpdesk' },
        { label: 'Approval', count: c.approvals || 0, tab: 'approvals' },
      ];
      summaryEl.innerHTML = pills.map((p) => (
        `<button type="button" data-notif-tab="${esc(p.tab)}" class="px-2 py-1 rounded-lg text-[10px] font-bold border ${p.count > 0 ? 'bg-blue-50 border-blue-200 text-[#033172]' : 'bg-slate-50 border-slate-200 text-slate-500'} hover:bg-blue-100 transition">${esc(p.label)}: ${p.count}</button>`
      )).join('');
    }

    const items = Array.isArray(data.items) ? data.items : [];
    if (listEl) {
      if (items.length === 0) {
        listEl.innerHTML = '<div class="py-8 text-center text-xs text-slate-400">Tidak ada pengajuan atau antrean pending saat ini.</div>';
      } else {
        listEl.innerHTML = items.map((it) => `
          <button type="button" data-notif-tab="${esc(it.tab)}"
            class="w-full text-left px-3.5 py-2.5 hover:bg-slate-50 border-b border-slate-100 last:border-b-0 transition flex items-start gap-2.5">
            <span class="px-1.5 py-0.5 rounded-md text-[9.5px] font-extrabold shrink-0 mt-0.5 ${badgeColor(it.kind)}">${esc(it.badge || 'Info')}</span>
            <div class="min-w-0 flex-1">
              <div class="text-xs font-bold text-slate-800 truncate">${esc(it.title)}</div>
              <div class="text-[11px] text-slate-500 truncate">${esc(it.subtitle)}</div>
              <div class="text-[10px] text-slate-400 mt-0.5">${esc(formatRelativeTime(it.created_at))}</div>
            </div>
          </button>
        `).join('');
      }
    }

    if (!adminNotifInitialized) {
      items.forEach((it) => adminNotifSeenIds.add(it.id));
      adminNotifInitialized = true;
      return;
    }

    const fresh = items.filter((it) => !adminNotifSeenIds.has(it.id));
    if (fresh.length > 0) {
      fresh.forEach((it) => adminNotifSeenIds.add(it.id));
      playNotifChime();
      const first = fresh[0];
      if (typeof showToast === 'function') {
        showToast(`${first.title}: ${first.subtitle}`, 'info');
      }
      showDesktopNotif(first);
    }
  }

  async function pollAdminNotifications() {
    if (!localStorage.getItem('dmb_admin_user')) return;
    try {
      const { ok, json } = await safeFetch('/admin/notifications/feed', { headers: getAuthHeaders() });
      if (!ok || !json) return;
      const data = json.data || json;
      renderFeed(data);
    } catch (_) {}
  }

  async function registerAdminFcmToken(token) {
    if (!token || !localStorage.getItem('dmb_admin_user')) return false;
    try {
      const { ok } = await safeFetch('/admin/notifications/fcm-token', {
        method: 'POST',
        headers: { ...getAuthHeaders(), 'Content-Type': 'application/json' },
        body: JSON.stringify({ token }),
      });
      return ok;
    } catch (_) {
      return false;
    }
  }

  async function initFirebaseWebPushIfConfigured() {
    try {
      const raw = localStorage.getItem('dmb_admin_fcm_web_cfg');
      if (!raw || typeof firebase === 'undefined' || !firebase.messaging) return;
      const cfg = JSON.parse(raw);
      if (!cfg || !cfg.apiKey || !cfg.projectId || !cfg.messagingSenderId || !cfg.appId || !cfg.vapidKey) return;
      if (!firebase.apps.length) {
        firebase.initializeApp(cfg);
      }
      const messaging = firebase.messaging();
      let swReg;
      if ('serviceWorker' in navigator) {
        swReg = await navigator.serviceWorker.register('firebase-messaging-sw.js');
      }
      const token = await messaging.getToken({
        vapidKey: cfg.vapidKey,
        serviceWorkerRegistration: swReg,
      });
      if (token) {
        await registerAdminFcmToken(token);
      }
      messaging.onMessage((payload) => {
        const n = (payload && payload.notification) || {};
        playNotifChime();
        if (typeof showToast === 'function') {
          showToast(`${n.title || 'Notifikasi Baru'}: ${n.body || ''}`, 'info');
        }
        pollAdminNotifications();
      });
    } catch (_) {}
  }

  function setupListeners() {
    const bellBtn = getEl('adminNotifBellBtn');
    const dropdown = getEl('adminNotifDropdown');
    const refreshBtn = getEl('adminNotifRefreshBtn');
    const permBtn = getEl('adminNotifPermBtn');

    if (bellBtn && dropdown) {
      bellBtn.addEventListener('click', (e) => {
        e.stopPropagation();
        dropdown.classList.toggle('hidden');
        if (!dropdown.classList.contains('hidden')) {
          updatePermButton();
          pollAdminNotifications();
        }
      });
      dropdown.addEventListener('click', (e) => {
        const target = e.target.closest('[data-notif-tab]');
        if (target) {
          const tab = target.getAttribute('data-notif-tab');
          dropdown.classList.add('hidden');
          if (tab && typeof switchTab === 'function') switchTab(tab);
        }
      });
      document.addEventListener('click', (e) => {
        if (!dropdown.classList.contains('hidden') && !dropdown.contains(e.target) && !bellBtn.contains(e.target)) {
          dropdown.classList.add('hidden');
        }
      });
    }

    if (refreshBtn) {
      refreshBtn.addEventListener('click', (e) => {
        e.stopPropagation();
        pollAdminNotifications();
      });
    }

    if (permBtn) {
      permBtn.addEventListener('click', async (e) => {
        e.stopPropagation();
        if (typeof Notification === 'undefined') return;
        const perm = await Notification.requestPermission();
        updatePermButton();
        if (perm === 'granted') {
          initFirebaseWebPushIfConfigured();
          if (typeof showToast === 'function') showToast('Notifikasi browser diaktifkan', 'success');
        }
      });
    }
  }

  window.pollAdminNotifications = pollAdminNotifications;
  window.registerAdminFcmToken = registerAdminFcmToken;

  document.addEventListener('DOMContentLoaded', () => {
    setupListeners();
    updatePermButton();
    pollAdminNotifications();
    initFirebaseWebPushIfConfigured();
    if (!adminNotifTimer) {
      adminNotifTimer = setInterval(pollAdminNotifications, 10000);
    }
  });
})();
