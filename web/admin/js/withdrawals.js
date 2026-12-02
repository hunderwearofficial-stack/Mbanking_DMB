(function () {
  let cachedWithdrawals = [];
  const selectedIds = new Set();
  let bulkModalMode = false;

  function fmtRupiah(val) {
    const n = Number(val || 0);
    return 'Rp ' + n.toLocaleString('id-ID', { maximumFractionDigits: 0 });
  }

  function fmtDate(raw) {
    if (!raw) return '-';
    try {
      const d = new Date(raw);
      return d.toLocaleDateString('id-ID', {
        day: '2-digit',
        month: 'short',
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit'
      });
    } catch (_) {
      return String(raw);
    }
  }

  function statusBadge(st) {
    const s = String(st || 'PENDING').toUpperCase();
    if (s === 'PROCESSED') {
      return '<span class="px-2.5 py-1 rounded-full text-[11px] font-bold bg-emerald-50 text-emerald-700 border border-emerald-200">Diproses Akunting</span>';
    }
    if (s === 'REJECTED') {
      return '<span class="px-2.5 py-1 rounded-full text-[11px] font-bold bg-rose-50 text-rose-700 border border-rose-200">Ditolak</span>';
    }
    return '<span class="px-2.5 py-1 rounded-full text-[11px] font-bold bg-amber-50 text-amber-700 border border-amber-200">Menunggu Akunting</span>';
  }

  function syncSelectionUI() {
    const validIds = new Set(cachedWithdrawals.map((w) => w.id));
    for (const id of Array.from(selectedIds)) {
      if (!validIds.has(id)) selectedIds.delete(id);
    }

    const count = selectedIds.size;
    const selBadge = document.getElementById('wdSelectedBadge');
    if (selBadge) {
      selBadge.textContent = `${count} dipilih`;
      selBadge.classList.toggle('hidden', count === 0);
    }

    const bulkBtn = document.getElementById('wdBulkProcessBtn');
    if (bulkBtn) {
      const pendingSelected = cachedWithdrawals.filter(
        (w) => selectedIds.has(w.id) && w.status === 'PENDING'
      );
      bulkBtn.disabled = pendingSelected.length === 0;
    }

    const selectAllEl = document.getElementById('wdSelectAll');
    if (selectAllEl) {
      selectAllEl.checked =
        cachedWithdrawals.length > 0 && count === cachedWithdrawals.length;
      selectAllEl.indeterminate =
        count > 0 && count < cachedWithdrawals.length;
    }
  }

  function renderRows(list) {
    const tbody = document.getElementById('withdrawalsTableBody');
    const badge = document.getElementById('withdrawalsCountBadge');
    if (badge) badge.textContent = `${list.length} pengajuan`;
    if (!tbody) return;

    if (!list.length) {
      tbody.innerHTML = '<tr><td colspan="7" class="px-5 py-10 text-center text-slate-400">Belum ada pengajuan penarikan tabungan.</td></tr>';
      syncSelectionUI();
      return;
    }

    tbody.innerHTML = list.map((w) => {
      const esc = typeof escapeHtml === 'function' ? escapeHtml : (v) => String(v || '');
      const verifiedTag = w.name_verified
        ? '<span class="inline-flex items-center gap-1 px-1.5 py-0.5 rounded bg-emerald-50 text-emerald-700 text-[10px] font-bold border border-emerald-200">Nama Cocok</span>'
        : '<span class="inline-flex items-center gap-1 px-1.5 py-0.5 rounded bg-rose-50 text-rose-700 text-[10px] font-bold border border-rose-200">Perlu Cek</span>';

      const refLine = w.accounting_ref_no
        ? `<div class="text-[11px] text-emerald-700 font-semibold mt-1">Ref Akunting: ${esc(w.accounting_ref_no)}</div>`
        : '';
      const noteLine = w.accounting_notes
        ? `<div class="text-[11px] text-slate-500 mt-0.5">Catatan: ${esc(w.accounting_notes)}</div>`
        : '';

      const actionBtn = w.status === 'PENDING'
        ? `<button type="button" data-wd-process="${esc(w.id)}" class="px-3 py-1.5 rounded-xl bg-[#033172] hover:bg-[#022454] text-white text-[11px] font-bold transition">Proses Akunting</button>`
        : `<span class="text-[11px] text-slate-400 font-semibold">${esc(w.processed_by || '-')}</span>`;

      const checkedAttr = selectedIds.has(w.id) ? 'checked' : '';

      return `
        <tr class="hover:bg-slate-50/70 transition">
          <td class="px-4 py-3.5">
            <input type="checkbox" data-wd-select="${esc(w.id)}" ${checkedAttr} class="w-4 h-4 rounded border-slate-300 text-[#033172] cursor-pointer" />
          </td>
          <td class="px-5 py-3.5 text-slate-600 whitespace-nowrap">${esc(fmtDate(w.created_at))}</td>
          <td class="px-5 py-3.5">
            <div class="font-bold text-slate-800">${esc(w.customer_name)}</div>
            <div class="text-[11px] text-slate-500">Tabungan: <span class="font-mono font-semibold">${esc(w.source_account_no)}</span></div>
            <div class="text-[11px] text-slate-400">${esc(w.source_product_name || '-')}</div>
          </td>
          <td class="px-5 py-3.5">
            <div class="font-bold text-slate-800">${esc(w.dest_bank_name)} · <span class="font-mono">${esc(w.dest_account_no)}</span></div>
            <div class="text-[11px] text-slate-600 flex items-center gap-1.5 mt-0.5">
              <span>a.n. <strong>${esc(w.dest_account_holder)}</strong></span>
              ${verifiedTag}
            </div>
            ${w.customer_note ? `<div class="text-[11px] text-slate-400 mt-0.5">Ket: ${esc(w.customer_note)}</div>` : ''}
            ${refLine}${noteLine}
          </td>
          <td class="px-5 py-3.5 whitespace-nowrap">
            <div class="font-extrabold text-[#033172]">${esc(fmtRupiah(w.amount))}</div>
            <div class="text-[10.5px] text-slate-600 font-semibold">${esc(w.transfer_method || 'BI_FAST')} · Biaya ${esc(fmtRupiah(w.admin_fee || 0))}</div>
            <div class="text-[10px] text-slate-400">Total potong: ${esc(fmtRupiah(w.total_debit || w.amount))}</div>
          </td>
          <td class="px-5 py-3.5 whitespace-nowrap">${statusBadge(w.status)}</td>
          <td class="px-5 py-3.5 text-right whitespace-nowrap">${actionBtn}</td>
        </tr>
      `;
    }).join('');

    syncSelectionUI();
  }

  async function loadSavingsWithdrawals() {
    const filterEl = document.getElementById('withdrawalStatusFilter');
    const status = filterEl ? filterEl.value : 'ALL';
    try {
      const { ok, json } = await safeFetch(`/admin/withdrawals?status=${encodeURIComponent(status)}`);
      if (!ok || !json || !json.success) {
        if (typeof showToast === 'function') showToast((json && json.message) || 'Gagal memuat penarikan tabungan', 'error');
        return;
      }
      cachedWithdrawals = Array.isArray(json.data) ? json.data : [];
      renderRows(cachedWithdrawals);
    } catch (e) {
      console.error('loadSavingsWithdrawals error', e);
    }
  }

  function openProcessModal(id) {
    const item = cachedWithdrawals.find((x) => x.id === id);
    if (!item) return;

    bulkModalMode = false;
    document.getElementById('wdProcId').value = item.id;
    document.getElementById('wdProcSummary').innerHTML = `
      <div><strong>Nasabah:</strong> ${escapeHtml(item.customer_name)} (${escapeHtml(item.source_account_no)})</div>
      <div><strong>Tujuan:</strong> ${escapeHtml(item.dest_bank_name)} · ${escapeHtml(item.dest_account_no)} a.n. <strong>${escapeHtml(item.dest_account_holder)}</strong></div>
      <div><strong>Nominal Penarikan:</strong> <span class="text-[#033172] font-extrabold">${escapeHtml(fmtRupiah(item.amount))}</span></div>
    `;
    document.getElementById('wdProcStatus').value = 'PROCESSED';
    document.getElementById('wdProcRefNo').value = '';
    document.getElementById('wdProcNotes').value = '';
    toggleRefRequired();

    document.getElementById('withdrawalProcessModal').classList.remove('hidden');
  }

  function openBulkProcessModal() {
    const targets = cachedWithdrawals.filter(
      (w) => selectedIds.has(w.id) && w.status === 'PENDING'
    );
    if (!targets.length) {
      if (typeof showToast === 'function') showToast('Pilih minimal 1 pengajuan berstatus Menunggu Akunting.', 'warning');
      return;
    }

    bulkModalMode = true;
    const totalAmt = targets.reduce((sum, w) => sum + Number(w.amount || 0), 0);
    document.getElementById('wdProcId').value = targets.map((w) => w.id).join(',');
    document.getElementById('wdProcSummary').innerHTML = `
      <div><strong>Proses Massal Akunting</strong></div>
      <div><strong>Jumlah Dipilih:</strong> ${targets.length} pengajuan pending</div>
      <div><strong>Total Nominal:</strong> <span class="text-[#033172] font-extrabold">${escapeHtml(fmtRupiah(totalAmt))}</span></div>
    `;
    document.getElementById('wdProcStatus').value = 'PROCESSED';
    document.getElementById('wdProcRefNo').value = '';
    document.getElementById('wdProcNotes').value = '';
    toggleRefRequired();

    document.getElementById('withdrawalProcessModal').classList.remove('hidden');
  }

  function closeProcessModal() {
    const m = document.getElementById('withdrawalProcessModal');
    if (m) m.classList.add('hidden');
  }

  function toggleRefRequired() {
    const st = document.getElementById('wdProcStatus').value;
    const refGroup = document.getElementById('wdProcRefGroup');
    if (refGroup) {
      refGroup.classList.toggle('hidden', st !== 'PROCESSED');
    }
  }

  async function submitWithdrawalProcess(e) {
    e.preventDefault();
    const idRaw = document.getElementById('wdProcId').value;
    const status = document.getElementById('wdProcStatus').value;
    const refNo = document.getElementById('wdProcRefNo').value.trim();
    const notes = document.getElementById('wdProcNotes').value.trim();

    const btn = document.getElementById('wdProcSubmitBtn');
    if (btn) btn.disabled = true;

    try {
      if (bulkModalMode) {
        const ids = idRaw.split(',').map((s) => s.trim()).filter(Boolean);
        const items = ids.map((id) => ({
          id,
          status,
          accounting_ref_no: refNo,
          accounting_notes: notes
        }));
        const { ok, json } = await safeFetch('/admin/withdrawals/bulk-process', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ items })
        });
        if (!ok || !json || !json.success) {
          if (typeof showToast === 'function') showToast((json && json.message) || 'Gagal memproses massal', 'error');
          return;
        }
        const d = json.data || {};
        if (typeof showToast === 'function') {
          showToast(`Proses massal selesai: ${d.processed_count || 0} diproses, ${d.failed_count || 0} gagal.`, d.failed_count ? 'warning' : 'success');
        }
        selectedIds.clear();
      } else {
        const { ok, json } = await safeFetch(`/admin/withdrawals/${encodeURIComponent(idRaw)}/process`, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            status,
            accounting_ref_no: refNo,
            accounting_notes: notes
          })
        });
        if (!ok || !json || !json.success) {
          if (typeof showToast === 'function') showToast((json && json.message) || 'Gagal memproses penarikan', 'error');
          return;
        }
        if (typeof showToast === 'function') showToast('Penarikan tabungan berhasil diproses.', 'success');
      }

      closeProcessModal();
      loadSavingsWithdrawals();
      if (typeof pollAdminNotifications === 'function') pollAdminNotifications();
    } finally {
      if (btn) btn.disabled = false;
    }
  }

  function csvEscape(v) {
    const s = String(v == null ? '' : v);
    if (/[",\r\n]/.test(s)) {
      return '"' + s.replace(/"/g, '""') + '"';
    }
    return s;
  }

  function exportWithdrawalsExcel() {
    const rowsToExport = selectedIds.size > 0
      ? cachedWithdrawals.filter((w) => selectedIds.has(w.id))
      : cachedWithdrawals;

    if (!rowsToExport.length) {
      if (typeof showToast === 'function') showToast('Tidak ada data penarikan untuk diunduh.', 'warning');
      return;
    }

    const headers = [
      'id',
      'tanggal',
      'nasabah',
      'no_tabungan',
      'produk_tabungan',
      'bank_tujuan',
      'no_rekening_tujuan',
      'nama_rekening_tujuan',
      'nominal',
      'metode_transfer',
      'biaya_admin',
      'total_dipotong',
      'status',
      'accounting_ref_no',
      'accounting_notes'
    ];

    const lines = ['sep=,', headers.join(',')];
    for (const w of rowsToExport) {
      lines.push([
        csvEscape(w.id),
        csvEscape(w.created_at),
        csvEscape(w.customer_name),
        csvEscape(w.source_account_no),
        csvEscape(w.source_product_name || ''),
        csvEscape(w.dest_bank_name),
        csvEscape(w.dest_account_no),
        csvEscape(w.dest_account_holder),
        csvEscape(w.amount),
        csvEscape(w.transfer_method || 'BI_FAST'),
        csvEscape(w.admin_fee || 0),
        csvEscape(w.total_debit || w.amount),
        csvEscape(w.status),
        csvEscape(w.accounting_ref_no || ''),
        csvEscape(w.accounting_notes || '')
      ].join(','));
    }

    const blob = new Blob(['\uFEFF' + lines.join('\r\n')], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    const stamp = new Date().toISOString().slice(0, 10);
    a.href = url;
    a.download = `penarikan_tabungan_${stamp}.csv`;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
    URL.revokeObjectURL(url);
    if (typeof showToast === 'function') showToast(`${rowsToExport.length} baris berhasil diunduh ke Excel (.csv).`, 'success');
  }

  function parseCsvLine(line, delimiter) {
    const out = [];
    let cur = '';
    let inQuotes = false;
    for (let i = 0; i < line.length; i++) {
      const ch = line[i];
      if (ch === '"') {
        if (inQuotes && line[i + 1] === '"') {
          cur += '"';
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch === delimiter && !inQuotes) {
        out.push(cur);
        cur = '';
      } else {
        cur += ch;
      }
    }
    out.push(cur);
    return out.map((s) => s.trim());
  }

  async function handleImportCsvFile(file) {
    if (!file) return;
    try {
      let text = await file.text();
      text = text.replace(/^\uFEFF/, '');
      const rawLines = text.split(/\r?\n/).filter((l) => l.trim() !== '');
      if (rawLines.length && /^sep=./i.test(rawLines[0].trim())) {
        rawLines.shift();
      }
      if (rawLines.length < 2) {
        if (typeof showToast === 'function') showToast('File CSV kosong atau tidak memiliki data baris.', 'warning');
        return;
      }

      const headerLine = rawLines[0];
      const delimiter = (headerLine.split(';').length > headerLine.split(',').length) ? ';' : ',';
      const headers = parseCsvLine(headerLine, delimiter).map((h) => h.toLowerCase());

      const idxId = headers.indexOf('id');
      const idxStatus = headers.indexOf('status');
      const idxRef = headers.indexOf('accounting_ref_no');
      const idxNotes = headers.indexOf('accounting_notes');

      if (idxId < 0 || idxStatus < 0) {
        if (typeof showToast === 'function') showToast('Format CSV harus memiliki kolom id dan status (gunakan hasil Download Excel).', 'error');
        return;
      }

      const items = [];
      for (let i = 1; i < rawLines.length; i++) {
        const cols = parseCsvLine(rawLines[i], delimiter);
        const id = cols[idxId] || '';
        const status = (cols[idxStatus] || '').toUpperCase();
        if (!id || !status || status === 'PENDING') continue;
        items.push({
          id,
          status,
          accounting_ref_no: idxRef >= 0 ? (cols[idxRef] || '') : '',
          accounting_notes: idxNotes >= 0 ? (cols[idxNotes] || '') : ''
        });
      }

      if (!items.length) {
        if (typeof showToast === 'function') showToast('Tidak ada baris dengan status PROCESSED atau REJECTED di file yang diupload.', 'warning');
        return;
      }

      const { ok, json } = await safeFetch('/admin/withdrawals/bulk-process', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ items })
      });

      if (!ok || !json || !json.success) {
        if (typeof showToast === 'function') showToast((json && json.message) || 'Gagal mengupload proses Excel', 'error');
        return;
      }

      const d = json.data || {};
      const msg = `Upload selesai: ${d.processed_count || 0} diproses, ${d.failed_count || 0} gagal, ${d.skipped_count || 0} dilewati.`;
      if (typeof showToast === 'function') showToast(msg, d.failed_count ? 'warning' : 'success');
      if (Array.isArray(d.errors) && d.errors.length) {
        console.warn('Bulk import errors:', d.errors);
      }
      loadSavingsWithdrawals();
      if (typeof pollAdminNotifications === 'function') pollAdminNotifications();
    } catch (err) {
      console.error('handleImportCsvFile error', err);
      if (typeof showToast === 'function') showToast('Gagal membaca file Excel/CSV.', 'error');
    }
  }

  document.addEventListener('DOMContentLoaded', () => {
    const tbody = document.getElementById('withdrawalsTableBody');
    if (tbody) {
      tbody.addEventListener('click', (e) => {
        const btn = e.target.closest('[data-wd-process]');
        if (btn) {
          openProcessModal(btn.getAttribute('data-wd-process'));
        }
      });
      tbody.addEventListener('change', (e) => {
        const cb = e.target.closest('[data-wd-select]');
        if (cb) {
          const id = cb.getAttribute('data-wd-select');
          if (cb.checked) selectedIds.add(id);
          else selectedIds.delete(id);
          syncSelectionUI();
        }
      });
    }

    const selectAllEl = document.getElementById('wdSelectAll');
    if (selectAllEl) {
      selectAllEl.addEventListener('change', () => {
        if (selectAllEl.checked) {
          cachedWithdrawals.forEach((w) => selectedIds.add(w.id));
        } else {
          selectedIds.clear();
        }
        renderRows(cachedWithdrawals);
      });
    }

    const bulkBtn = document.getElementById('wdBulkProcessBtn');
    if (bulkBtn) bulkBtn.addEventListener('click', openBulkProcessModal);

    const exportBtn = document.getElementById('wdExportExcelBtn');
    if (exportBtn) exportBtn.addEventListener('click', exportWithdrawalsExcel);

    const importBtn = document.getElementById('wdImportExcelBtn');
    const importInput = document.getElementById('wdImportFileInput');
    if (importBtn && importInput) {
      importBtn.addEventListener('click', () => {
        importInput.value = '';
        importInput.click();
      });
      importInput.addEventListener('change', () => {
        const f = importInput.files && importInput.files[0];
        if (f) handleImportCsvFile(f);
      });
    }

    const statusSel = document.getElementById('wdProcStatus');
    if (statusSel) {
      statusSel.addEventListener('change', toggleRefRequired);
    }
    const form = document.getElementById('withdrawalProcessForm');
    if (form) {
      form.addEventListener('submit', submitWithdrawalProcess);
    }
    const closeBtn = document.getElementById('wdProcCloseBtn');
    if (closeBtn) closeBtn.addEventListener('click', closeProcessModal);
    const cancelBtn = document.getElementById('wdProcCancelBtn');
    if (cancelBtn) cancelBtn.addEventListener('click', closeProcessModal);

    const feeBtn = document.getElementById('wdFeeSettingsBtn');
    if (feeBtn) feeBtn.addEventListener('click', openFeeSettingsModal);
    const feeCloseBtn = document.getElementById('wdFeeCloseBtn');
    if (feeCloseBtn) feeCloseBtn.addEventListener('click', closeFeeSettingsModal);
    const feeCancelBtn = document.getElementById('wdFeeCancelBtn');
    if (feeCancelBtn) feeCancelBtn.addEventListener('click', closeFeeSettingsModal);
    const feeForm = document.getElementById('wdFeeSettingsForm');
    if (feeForm) feeForm.addEventListener('submit', saveFeeSettings);
  });

  async function openFeeSettingsModal() {
    const modal = document.getElementById('wdFeeSettingsModal');
    const listEl = document.getElementById('wdFeeSettingsList');
    if (!modal || !listEl) return;

    listEl.innerHTML = '<div class="text-xs text-slate-400 py-4 text-center">Memuat pengaturan biaya...</div>';
    modal.classList.remove('hidden');

    try {
      const { ok, json } = await safeFetch('/admin/withdrawals/fee-settings');
      if (!ok || !json || !json.success) {
        listEl.innerHTML = '<div class="text-xs text-rose-600 py-4 text-center">Gagal memuat pengaturan biaya.</div>';
        return;
      }
      const rows = Array.isArray(json.data) ? json.data : [];
      const esc = typeof escapeHtml === 'function' ? escapeHtml : (v) => String(v || '');
      listEl.innerHTML = rows.map((m) => `
        <div class="p-3 rounded-xl bg-slate-50 border border-slate-200 flex items-center justify-between gap-3" data-fee-row="${esc(m.code)}">
          <div class="flex items-center gap-2.5 min-w-0">
            <input type="checkbox" data-fee-enabled ${m.enabled ? 'checked' : ''} class="w-4 h-4 rounded border-slate-300 text-[#033172]" />
            <div class="min-w-0">
              <div class="text-xs font-extrabold text-slate-800">${esc(m.name)}</div>
              <div class="text-[10px] font-mono text-slate-400">${esc(m.code)}</div>
            </div>
          </div>
          <div class="flex items-center gap-1.5 shrink-0">
            <span class="text-xs font-bold text-slate-500">Rp</span>
            <input type="number" min="0" step="100" data-fee-amount value="${Math.round(Number(m.fee || 0))}"
              data-fee-name="${esc(m.name)}"
              class="w-28 px-2.5 py-1.5 rounded-lg border border-slate-200 bg-white text-xs font-bold text-slate-800 text-right outline-none focus:border-[#033172]" />
          </div>
        </div>
      `).join('');
    } catch (e) {
      console.error('openFeeSettingsModal error', e);
    }
  }

  function closeFeeSettingsModal() {
    const modal = document.getElementById('wdFeeSettingsModal');
    if (modal) modal.classList.add('hidden');
  }

  async function saveFeeSettings(e) {
    e.preventDefault();
    const listEl = document.getElementById('wdFeeSettingsList');
    const saveBtn = document.getElementById('wdFeeSaveBtn');
    if (!listEl) return;

    const rows = Array.from(listEl.querySelectorAll('[data-fee-row]'));
    const methods = rows.map((row) => {
      const code = row.getAttribute('data-fee-row') || '';
      const enabled = !!row.querySelector('[data-fee-enabled]')?.checked;
      const amtInp = row.querySelector('[data-fee-amount]');
      const name = amtInp?.getAttribute('data-fee-name') || code;
      const feeVal = Number(amtInp?.value || 0);
      return {
        code,
        name,
        fee: isNaN(feeVal) || feeVal < 0 ? 0 : Math.round(feeVal),
        enabled
      };
    });

    if (saveBtn) saveBtn.disabled = true;
    try {
      const { ok, json } = await safeFetch('/admin/withdrawals/fee-settings', {
        method: 'PUT',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ methods })
      });
      if (!ok || !json || !json.success) {
        if (typeof showToast === 'function') showToast((json && json.message) || 'Gagal menyimpan biaya admin', 'error');
        return;
      }
      if (typeof showToast === 'function') showToast('Pengaturan biaya admin transfer disimpan.', 'success');
      closeFeeSettingsModal();
    } finally {
      if (saveBtn) saveBtn.disabled = false;
    }
  }

  window.loadSavingsWithdrawals = loadSavingsWithdrawals;
})();
