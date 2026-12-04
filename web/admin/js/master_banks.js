(function () {
  let cachedFees = [];
  let cachedBanks = [];

  function fmtRupiah(val) {
    return 'Rp ' + Number(val || 0).toLocaleString('id-ID', { maximumFractionDigits: 0 });
  }

  function renderFeeRows() {
    const tbody = document.getElementById('mbFeeTableBody');
    if (!tbody) return;
    const esc = typeof escapeHtml === 'function' ? escapeHtml : (v) => String(v || '');

    if (!cachedFees.length) {
      tbody.innerHTML = '<tr><td colspan="5" class="px-5 py-6 text-center text-slate-400">Belum ada klasifikasi biaya.</td></tr>';
      return;
    }

    tbody.innerHTML = cachedFees.map((f) => {
      const badge = f.enabled
        ? '<span class="px-2 py-0.5 rounded-full text-[10px] font-bold bg-emerald-50 text-emerald-700 border border-emerald-200">Aktif</span>'
        : '<span class="px-2 py-0.5 rounded-full text-[10px] font-bold bg-slate-100 text-slate-500">Nonaktif</span>';
      return `
        <tr class="hover:bg-slate-50/70">
          <td class="px-5 py-3 font-mono font-bold text-[#033172]">${esc(f.code)}</td>
          <td class="px-5 py-3 font-semibold text-slate-800">${esc(f.name)}</td>
          <td class="px-5 py-3 font-bold text-slate-800">${esc(fmtRupiah(f.fee))}</td>
          <td class="px-5 py-3">${badge}</td>
          <td class="px-5 py-3 text-right space-x-1.5 whitespace-nowrap">
            <button type="button" data-mb-fee-edit="${esc(f.code)}" class="px-2.5 py-1 rounded-lg bg-slate-100 hover:bg-slate-200 text-slate-700 text-[11px] font-bold">Edit</button>
            <button type="button" data-mb-fee-del="${esc(f.code)}" class="px-2.5 py-1 rounded-lg bg-rose-50 hover:bg-rose-100 text-rose-700 text-[11px] font-bold">Hapus</button>
          </td>
        </tr>
      `;
    }).join('');
  }

  function renderBankRows() {
    const tbody = document.getElementById('mbBankTableBody');
    if (!tbody) return;
    const esc = typeof escapeHtml === 'function' ? escapeHtml : (v) => String(v || '');

    if (!cachedBanks.length) {
      tbody.innerHTML = '<tr><td colspan="6" class="px-5 py-8 text-center text-slate-400">Belum ada data bank di master.</td></tr>';
      return;
    }

    tbody.innerHTML = cachedBanks.map((b) => {
      const badge = b.enabled
        ? '<span class="px-2 py-0.5 rounded-full text-[10px] font-bold bg-emerald-50 text-emerald-700 border border-emerald-200">Aktif</span>'
        : '<span class="px-2 py-0.5 rounded-full text-[10px] font-bold bg-slate-100 text-slate-500">Nonaktif</span>';
      const feeNote = b.custom_fee != null
        ? `${esc(fmtRupiah(b.effective_fee))} <span class="text-[10px] text-amber-700 font-semibold">(Khusus)</span>`
        : `${esc(fmtRupiah(b.effective_fee))} <span class="text-[10px] text-slate-400">(Ikut klasifikasi)</span>`;
      return `
        <tr class="hover:bg-slate-50/70">
          <td class="px-5 py-3 font-mono font-bold text-[#033172]">${esc(b.code)}</td>
          <td class="px-5 py-3 font-bold text-slate-800">${esc(b.name)}</td>
          <td class="px-5 py-3"><span class="px-2 py-0.5 rounded bg-blue-50 text-[#033172] text-[10.5px] font-bold">${esc(b.classification_name || b.classification)}</span></td>
          <td class="px-5 py-3 font-semibold text-slate-800">${feeNote}</td>
          <td class="px-5 py-3">${badge}</td>
          <td class="px-5 py-3 text-right space-x-1.5 whitespace-nowrap">
            <button type="button" data-mb-bank-edit="${esc(b.code)}" class="px-2.5 py-1 rounded-lg bg-slate-100 hover:bg-slate-200 text-slate-700 text-[11px] font-bold">Edit</button>
            <button type="button" data-mb-bank-del="${esc(b.code)}" class="px-2.5 py-1 rounded-lg bg-rose-50 hover:bg-rose-100 text-rose-700 text-[11px] font-bold">Hapus</button>
          </td>
        </tr>
      `;
    }).join('');
  }

  async function loadMasterBanksTab() {
    try {
      const [feeRes, bankRes] = await Promise.all([
        safeFetch('/admin/withdrawals/fee-settings'),
        safeFetch('/admin/withdrawals/banks')
      ]);
      if (feeRes.ok && feeRes.json && feeRes.json.success) {
        cachedFees = Array.isArray(feeRes.json.data) ? feeRes.json.data : [];
      }
      if (bankRes.ok && bankRes.json && bankRes.json.success) {
        cachedBanks = Array.isArray(bankRes.json.data) ? bankRes.json.data : [];
      }
      renderFeeRows();
      renderBankRows();
    } catch (e) {
      console.error('loadMasterBanksTab error', e);
    }
  }

  function openFeeModal(code) {
    const f = code ? cachedFees.find((x) => x.code === code) : null;
    const codeEl = document.getElementById('mbFeeCode');
    codeEl.value = f ? f.code : '';
    codeEl.readOnly = !!f;
    document.getElementById('mbFeeName').value = f ? f.name : '';
    document.getElementById('mbFeeAmount').value = f ? Math.round(Number(f.fee || 0)) : 2500;
    document.getElementById('mbFeeOrder').value = f ? (f.sort_order || 10) : (cachedFees.length + 1);
    document.getElementById('mbFeeEnabled').checked = f ? !!f.enabled : true;
    document.getElementById('mbFeeModal').classList.remove('hidden');
  }

  function closeFeeModal() {
    document.getElementById('mbFeeModal').classList.add('hidden');
  }

  async function saveFeeForm(e) {
    e.preventDefault();
    const payload = {
      code: document.getElementById('mbFeeCode').value.trim().toUpperCase(),
      name: document.getElementById('mbFeeName').value.trim(),
      fee: Math.max(0, Math.round(Number(document.getElementById('mbFeeAmount').value || 0))),
      sort_order: Number(document.getElementById('mbFeeOrder').value || 0),
      enabled: !!document.getElementById('mbFeeEnabled').checked
    };
    const { ok, json } = await safeFetch('/admin/withdrawals/fee-settings', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload)
    });
    if (!ok || !json || !json.success) {
      if (typeof showToast === 'function') showToast((json && json.message) || 'Gagal menyimpan klasifikasi', 'error');
      return;
    }
    if (typeof showToast === 'function') showToast('Klasifikasi biaya disimpan.', 'success');
    closeFeeModal();
    loadMasterBanksTab();
  }

  async function deleteFee(code) {
    const confirmed = await showConfirmModal({
      title: 'Hapus Klasifikasi Biaya',
      message: `Hapus klasifikasi biaya "${code}" dari sistem?`,
      confirmText: 'Ya, Hapus',
      cancelText: 'Batal',
      variant: 'danger'
    });
    if (!confirmed) return;
    const { ok, json } = await safeFetch(`/admin/withdrawals/fee-settings/${encodeURIComponent(code)}`, {
      method: 'DELETE'
    });
    if (!ok || !json || !json.success) {
      if (typeof showToast === 'function') showToast((json && json.message) || 'Gagal menghapus klasifikasi', 'error');
      return;
    }
    if (typeof showToast === 'function') showToast('Klasifikasi dihapus.', 'success');
    loadMasterBanksTab();
  }

  function openBankModal(code) {
    const b = code ? cachedBanks.find((x) => x.code === code) : null;
    const clsSel = document.getElementById('mbBankClass');
    const esc = typeof escapeHtml === 'function' ? escapeHtml : (v) => String(v || '');
    clsSel.innerHTML = cachedFees.map((f) => `<option value="${esc(f.code)}">${esc(f.name)} (${esc(fmtRupiah(f.fee))})</option>`).join('');

    const codeEl = document.getElementById('mbBankCode');
    codeEl.value = b ? b.code : '';
    codeEl.readOnly = !!b;
    document.getElementById('mbBankName').value = b ? b.name : '';
    if (b && b.classification) clsSel.value = b.classification;
    document.getElementById('mbBankCustomFee').value = (b && b.custom_fee != null) ? Math.round(Number(b.custom_fee)) : '';
    document.getElementById('mbBankOrder').value = b ? (b.sort_order || 10) : (cachedBanks.length + 1);
    document.getElementById('mbBankEnabled').checked = b ? !!b.enabled : true;
    document.getElementById('mbBankModal').classList.remove('hidden');
  }

  function closeBankModal() {
    document.getElementById('mbBankModal').classList.add('hidden');
  }

  async function saveBankForm(e) {
    e.preventDefault();
    const customRaw = document.getElementById('mbBankCustomFee').value.trim();
    const payload = {
      code: document.getElementById('mbBankCode').value.trim().toUpperCase(),
      name: document.getElementById('mbBankName').value.trim(),
      classification: document.getElementById('mbBankClass').value,
      custom_fee: customRaw === '' ? null : Math.max(0, Math.round(Number(customRaw))),
      sort_order: Number(document.getElementById('mbBankOrder').value || 0),
      enabled: !!document.getElementById('mbBankEnabled').checked
    };
    const { ok, json } = await safeFetch('/admin/withdrawals/banks', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(payload)
    });
    if (!ok || !json || !json.success) {
      if (typeof showToast === 'function') showToast((json && json.message) || 'Gagal menyimpan bank', 'error');
      return;
    }
    if (typeof showToast === 'function') showToast('Data master bank disimpan.', 'success');
    closeBankModal();
    loadMasterBanksTab();
  }

  async function deleteBank(code) {
    const confirmed = await showConfirmModal({
      title: 'Hapus Bank dari Master',
      message: `Hapus bank "${code}" dari daftar Master Bank?`,
      confirmText: 'Ya, Hapus',
      cancelText: 'Batal',
      variant: 'danger'
    });
    if (!confirmed) return;
    const { ok, json } = await safeFetch(`/admin/withdrawals/banks/${encodeURIComponent(code)}`, {
      method: 'DELETE'
    });
    if (!ok || !json || !json.success) {
      if (typeof showToast === 'function') showToast((json && json.message) || 'Gagal menghapus bank', 'error');
      return;
    }
    if (typeof showToast === 'function') showToast('Bank dihapus dari master.', 'success');
    loadMasterBanksTab();
  }

  document.addEventListener('DOMContentLoaded', () => {
    document.getElementById('mbAddFeeBtn')?.addEventListener('click', () => openFeeModal(null));
    document.getElementById('mbFeeCloseBtn')?.addEventListener('click', closeFeeModal);
    document.getElementById('mbFeeCancelBtn')?.addEventListener('click', closeFeeModal);
    document.getElementById('mbFeeForm')?.addEventListener('submit', saveFeeForm);

    document.getElementById('mbAddBankBtn')?.addEventListener('click', () => openBankModal(null));
    document.getElementById('mbReloadBtn')?.addEventListener('click', loadMasterBanksTab);
    document.getElementById('mbBankCloseBtn')?.addEventListener('click', closeBankModal);
    document.getElementById('mbBankCancelBtn')?.addEventListener('click', closeBankModal);
    document.getElementById('mbBankForm')?.addEventListener('submit', saveBankForm);

    document.getElementById('mbFeeTableBody')?.addEventListener('click', (e) => {
      const editBtn = e.target.closest('[data-mb-fee-edit]');
      if (editBtn) openFeeModal(editBtn.getAttribute('data-mb-fee-edit'));
      const delBtn = e.target.closest('[data-mb-fee-del]');
      if (delBtn) deleteFee(delBtn.getAttribute('data-mb-fee-del'));
    });

    document.getElementById('mbBankTableBody')?.addEventListener('click', (e) => {
      const editBtn = e.target.closest('[data-mb-bank-edit]');
      if (editBtn) openBankModal(editBtn.getAttribute('data-mb-bank-edit'));
      const delBtn = e.target.closest('[data-mb-bank-del]');
      if (delBtn) deleteBank(delBtn.getAttribute('data-mb-bank-del'));
    });
  });

  window.loadMasterBanksTab = loadMasterBanksTab;
})();
