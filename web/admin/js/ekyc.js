/**
 * Assisted e-KYC Review Queue (e-KTP & Selfie Liveness) with Automatic Image Purge
 */

let currentEkycReviewId = null;

async function loadEkycSubmissions() {
  const tbody = document.getElementById('ekycTableBody');
  const badge = document.getElementById('ekycPendingBadge');
  const filter = document.getElementById('ekycStatusFilter')?.value || 'ALL';
  if (!tbody) return;

  tbody.innerHTML = '<tr><td colspan="6" class="py-8 text-center text-slate-400">Memuat antrean e-KYC...</td></tr>';

  try {
    const { ok, json } = await safeFetch(`/admin/ekyc?status=${encodeURIComponent(filter)}&limit=100`, {
      headers: getAuthHeaders()
    });
    if (!ok || !json.success) {
      tbody.innerHTML = `<tr><td colspan="6" class="py-8 text-center text-rose-500">${esc(json.message || 'Gagal memuat antrean e-KYC')}</td></tr>`;
      return;
    }

    const rows = Array.isArray(json.data) ? json.data : [];
    const pendingCount = rows.filter(r => (r.status || '').toUpperCase() === 'PENDING').length;
    if (badge) {
      badge.textContent = pendingCount > 0 ? `${pendingCount} Menunggu` : String(rows.length);
    }

    if (rows.length === 0) {
      tbody.innerHTML = '<tr><td colspan="6" class="py-8 text-center text-slate-400">Belum ada pengajuan verifikasi e-KYC.</td></tr>';
      return;
    }

    const role = getCustomerAdminRole();
    const isReadOnly = role === 'COMPLIANCE' || role === 'AUDITOR';

    tbody.innerHTML = rows.map(r => {
      const dt = r.created_at ? new Date(r.created_at).toLocaleString('id-ID', { dateStyle: 'medium', timeStyle: 'short' }) : '-';
      const st = (r.status || 'PENDING').toUpperCase();
      let statusBadge = '<span class="px-2.5 py-0.5 rounded-full text-[10px] font-bold bg-amber-100 text-amber-800">MENUNGGU</span>';
      if (st === 'APPROVED') {
        statusBadge = '<span class="px-2.5 py-0.5 rounded-full text-[10px] font-bold bg-emerald-100 text-emerald-800">DISETUJUI</span>';
      } else if (st === 'REJECTED') {
        statusBadge = '<span class="px-2.5 py-0.5 rounded-full text-[10px] font-bold bg-rose-100 text-rose-800">DITOLAK</span>';
      }

      const retentionInfo = r.has_images
        ? '<div class="text-[10px] text-amber-700 mt-1">Foto terenkripsi tersedia sementara</div>'
        : '<div class="text-[10px] text-slate-400 mt-1">Foto sudah dihapus permanen</div>';

      const livenessBadge = r.liveness_passed
        ? '<span class="px-2 py-0.5 rounded text-[10px] font-bold bg-emerald-50 text-emerald-700 border border-emerald-200">Lolos Liveness</span>'
        : '<span class="px-2 py-0.5 rounded text-[10px] font-bold bg-slate-100 text-slate-600">Belum Liveness</span>';

      const actionHtml = isReadOnly
        ? '<span class="text-[10px] text-slate-400 italic">Read-Only</span>'
        : (st === 'PENDING' && r.has_images)
          ? `<button type="button" data-click="openEkycModal" data-click-args="[${jsArg(r.id)}, ${jsArg(r.full_name)}, ${jsArg(r.nik_masked || '-')}]"
               class="px-3 py-1.5 rounded-xl bg-[#033172] hover:bg-[#022454] text-white text-[11px] font-bold transition">
               Tinjau Foto
             </button>`
          : '<span class="text-[10px] text-slate-400 font-semibold">Selesai</span>';

      const isNewAccount = (r.submission_type || 'ACTIVATION').toUpperCase() === 'NEW_ACCOUNT';
      const typeBadge = isNewAccount
        ? `<span class="px-2 py-0.5 rounded text-[10px] font-extrabold bg-[#EFF6FF] text-[#033172] border border-blue-200">BUKA REKENING BARU</span>`
        : `<span class="px-2 py-0.5 rounded text-[10px] font-extrabold bg-slate-100 text-slate-600">AKTIVASI</span>`;

      const bookingInfo = isNewAccount
        ? `<div class="text-[11px] font-bold text-[#033172] mt-1">Booking: ${esc(r.booking_code || '-')} &bull; ${esc(r.product_name || '-')}</div>
           <div class="text-[10px] text-slate-600 mt-0.5">Kunjungan: <strong>${esc(r.branch_name || '-')}</strong> (${esc(r.visit_date || '-')} &bull; ${esc(r.visit_slot || '-')})</div>
           <div class="text-[10px] text-slate-500 mt-0.5">${esc(r.kyc_job || '-')} &bull; ${esc(r.kyc_income || '-')} &bull; ${esc(r.kyc_source || '-')}</div>`
        : '';

      return `
        <tr class="hover:bg-slate-50/80 transition align-top">
          <td class="py-3 px-4 font-mono text-[11px] text-slate-500 whitespace-nowrap">${esc(dt)}<div class="mt-1">${typeBadge}</div></td>
          <td class="py-3 px-4">
            <div class="font-bold text-slate-900">${esc(r.full_name || '-')}</div>
            <div class="text-[11px] font-mono text-slate-500">${isNewAccount ? `HP: ${esc(r.phone_number || '-')}` : `CIF: ${esc(r.cif || '-')} &bull; HP: ${esc(r.phone_number || '-')}`}</div>
            ${bookingInfo}
          </td>
          <td class="py-3 px-4">
            <div class="font-bold text-slate-800">${esc(r.ocr_name || '-')}</div>
            <div class="text-[11px] font-mono text-slate-500">NIK: ${esc(r.nik_masked || '-')}</div>
          </td>
          <td class="py-3 px-4">
            ${livenessBadge}
            ${r.liveness_prompt ? `<div class="text-[10px] text-slate-400 mt-1">${esc(r.liveness_prompt)}</div>` : ''}
          </td>
          <td class="py-3 px-4">
            ${statusBadge}
            ${retentionInfo}
            ${r.review_notes ? `<div class="text-[10px] text-slate-500 mt-1 italic">"${esc(r.review_notes)}"</div>` : ''}
          </td>
          <td class="py-3 px-4 text-center">${actionHtml}</td>
        </tr>
      `;
    }).join('');
  } catch (e) {
    tbody.innerHTML = `<tr><td colspan="6" class="py-8 text-center text-rose-500">Error: ${esc(e.message)}</td></tr>`;
  }
}

async function openEkycModal(id, fullName, nikMasked) {
  currentEkycReviewId = id;
  document.getElementById('ekycModalTitle').textContent = `Tinjau e-KYC: ${fullName} (NIK ${nikMasked})`;
  document.getElementById('ekycReviewNotes').value = '';
  const ktpImg = document.getElementById('ekycModalKtpImg');
  const selfieImg = document.getElementById('ekycModalSelfieImg');
  const ktpLoading = document.getElementById('ekycModalKtpLoading');
  const selfieLoading = document.getElementById('ekycModalSelfieLoading');

  ktpImg.classList.add('hidden');
  selfieImg.classList.add('hidden');
  ktpLoading.classList.remove('hidden');
  selfieLoading.classList.remove('hidden');
  ktpLoading.textContent = 'Memuat & mendekripsi...';
  selfieLoading.textContent = 'Memuat & mendekripsi...';

  document.getElementById('ekycReviewModal').classList.remove('hidden');

  try {
    const { ok, json } = await safeFetch(`/admin/ekyc/${encodeURIComponent(id)}/images`, {
      headers: getAuthHeaders()
    });
    if (!ok || !json.success) {
      ktpLoading.textContent = json.message || 'Foto tidak tersedia';
      selfieLoading.textContent = json.message || 'Foto tidak tersedia';
      return;
    }
    ktpImg.src = json.data.ktp_image;
    selfieImg.src = json.data.selfie_image;
    ktpImg.classList.remove('hidden');
    selfieImg.classList.remove('hidden');
    ktpLoading.classList.add('hidden');
    selfieLoading.classList.add('hidden');
  } catch (e) {
    ktpLoading.textContent = 'Gagal memuat foto';
    selfieLoading.textContent = 'Gagal memuat foto';
  }
}

function closeEkycModal() {
  currentEkycReviewId = null;
  document.getElementById('ekycModalKtpImg').src = '';
  document.getElementById('ekycModalSelfieImg').src = '';
  document.getElementById('ekycReviewModal').classList.add('hidden');
}

async function submitEkycDecision(status) {
  if (!currentEkycReviewId) return;
  const notes = document.getElementById('ekycReviewNotes').value.trim();
  try {
    const { ok, json } = await safeFetch(`/admin/ekyc/${encodeURIComponent(currentEkycReviewId)}/review`, {
      method: 'PUT',
      headers: getAuthHeaders(),
      body: JSON.stringify({ status, review_notes: notes })
    });
    if (ok && json.success) {
      showToast(json.message || 'Keputusan e-KYC disimpan & foto telah dihapus permanen.', 'success');
      closeEkycModal();
      loadEkycSubmissions();
    } else {
      showToast(json.message || 'Gagal memproses e-KYC', 'error');
    }
  } catch (e) {
    showToast('Error: ' + e.message, 'error');
  }
}
