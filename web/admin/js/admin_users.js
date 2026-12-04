let allAdminUsers = [];
let editingAdminUserId = null;
let allAdminRoles = [];
let adminMenuCatalog = [];
let editingRoleCode = null;

function getRoleMeta(code) {
  const upper = (code || '').toUpperCase();
  const found = allAdminRoles.find(r => (r.code || '').toUpperCase() === upper);
  if (found) return found;
  return { code: upper, name: upper, description: 'Petugas Operasional', allowed_menus: [] };
}

function getRoleAccent(code) {
  switch ((code || '').toUpperCase()) {
    case 'SUPER_ADMIN': return { bar: 'bg-purple-500', badge: 'bg-purple-100 text-purple-700 border-purple-200' };
    case 'CS': return { bar: 'bg-blue-500', badge: 'bg-blue-100 text-blue-700 border-blue-200' };
    case 'MARKETING': return { bar: 'bg-amber-500', badge: 'bg-amber-100 text-amber-800 border-amber-200' };
    case 'COMPLIANCE':
    case 'AUDITOR': return { bar: 'bg-emerald-500', badge: 'bg-emerald-100 text-emerald-800 border-emerald-200' };
    case 'AKUNTING': return { bar: 'bg-indigo-500', badge: 'bg-indigo-100 text-indigo-800 border-indigo-200' };
    default: return { bar: 'bg-cyan-600', badge: 'bg-cyan-50 text-cyan-800 border-cyan-200' };
  }
}

async function loadMasterRoles() {
  const grid = document.getElementById('masterRolesGrid');
  try {
    const { ok, json } = await safeFetch('/admin/roles', { headers: getAuthHeaders() });
    if (ok && json && json.data) {
      allAdminRoles = json.data.roles || [];
      adminMenuCatalog = json.data.menu_catalog || [];
      renderMasterRolesGrid();
      populateRoleSelects();
      if (allAdminUsers.length > 0) filterAdminUsersTable();
    } else if (grid) {
      grid.innerHTML = '<div class="col-span-full text-center py-4 text-xs text-rose-500">Gagal memuat daftar peran.</div>';
    }
  } catch (err) {
    if (grid) {
      grid.innerHTML = `<div class="col-span-full text-center py-4 text-xs text-rose-500">Error: ${esc(err.message)}</div>`;
    }
  }
}

function populateRoleSelects() {
  const filterEl = document.getElementById('adminUserRoleFilter');
  if (filterEl) {
    const prev = filterEl.value || 'ALL';
    filterEl.innerHTML = '<option value="ALL">Semua Peran</option>' +
      allAdminRoles.map(r => `<option value="${esc(r.code)}">${esc(r.name)} (${esc(r.code)})</option>`).join('');
    filterEl.value = [...filterEl.options].some(o => o.value === prev) ? prev : 'ALL';
  }

  ['newAdminRole', 'editAdminRole'].forEach((id) => {
    const sel = document.getElementById(id);
    if (!sel) return;
    const prev = sel.value;
    sel.innerHTML = allAdminRoles.map(r => `<option value="${esc(r.code)}">${esc(r.code)} - ${esc(r.name)}</option>`).join('');
    if (prev && [...sel.options].some(o => o.value === prev)) {
      sel.value = prev;
    }
  });
  updateRoleDescription();
}

function renderMasterRolesGrid() {
  const grid = document.getElementById('masterRolesGrid');
  if (!grid) return;
  if (!allAdminRoles.length) {
    grid.innerHTML = '<div class="col-span-full text-center py-6 text-xs text-slate-400">Belum ada peran terdaftar. Klik "Tambah Peran" untuk membuat.</div>';
    return;
  }

  const menuMap = {};
  adminMenuCatalog.forEach(m => { menuMap[m.key] = m.label; });

  grid.innerHTML = allAdminRoles.map((r) => {
    const accent = getRoleAccent(r.code);
    const menus = Array.isArray(r.allowed_menus) ? r.allowed_menus : [];
    const previewMenus = menus.slice(0, 3).map(k => `<span class="px-1.5 py-0.5 rounded bg-slate-100 text-slate-600 text-[10px] font-medium">${esc(menuMap[k] || k)}</span>`).join('');
    const moreCount = menus.length > 3 ? `<span class="px-1.5 py-0.5 rounded bg-slate-100 text-slate-500 text-[10px] font-semibold">+${menus.length - 3}</span>` : '';

    return `
      <div class="bg-slate-50/70 rounded-2xl p-4 border border-slate-200/80 relative overflow-hidden flex flex-col justify-between gap-3">
        <div class="w-1.5 h-full ${accent.bar} absolute left-0 top-0"></div>
        <div class="pl-2 space-y-1.5">
          <div class="flex items-start justify-between gap-2">
            <div>
              <h5 class="text-xs font-extrabold text-slate-800 leading-tight">${esc(r.name)}</h5>
              <span class="inline-block mt-1 px-2 py-0.5 rounded-md text-[10px] font-mono font-bold border ${accent.badge}">${esc(r.code)}</span>
            </div>
            <span class="px-2 py-0.5 rounded-full text-[10px] font-bold bg-white border border-slate-200 text-slate-600 shrink-0">${menus.length} menu</span>
          </div>
          <p class="text-[11px] text-slate-500 leading-relaxed line-clamp-2">${esc(r.description || '-')}</p>
          <div class="flex flex-wrap gap-1 pt-1">${previewMenus}${moreCount}</div>
        </div>
        <div class="pl-2 pt-2 border-t border-slate-200/70 flex items-center justify-end gap-1.5">
          <button type="button" data-click="openRoleMasterModal" data-click-args="[${jsArg(r.code)}]"
            class="px-2.5 py-1 rounded-lg bg-white border border-slate-200 text-[#033172] hover:bg-blue-50 text-[11px] font-bold transition flex items-center gap-1">
            <i data-lucide="sliders-horizontal" class="w-3 h-3"></i>
            <span>Atur Menu</span>
          </button>
          ${!r.is_system ? `
            <button type="button" data-click="deleteMasterRole" data-click-args="[${jsArg(r.code)}]" title="Hapus Peran"
              class="p-1.5 rounded-lg bg-white border border-rose-200 text-rose-600 hover:bg-rose-50 transition">
              <i data-lucide="trash-2" class="w-3 h-3"></i>
            </button>
          ` : ''}
        </div>
      </div>
    `;
  }).join('');

  if (window.lucide && typeof lucide.createIcons === 'function') lucide.createIcons();
}

async function loadAdminUsers() {
  const tbody = document.getElementById('adminUsersTableBody');
  if (!tbody) return;
  tbody.innerHTML = '<tr><td colspan="6" class="p-8 text-center text-xs text-slate-400">Memuat data petugas admin...</td></tr>';

  loadMasterRoles();

  try {
    const { ok, json } = await safeFetch('/admin/users', { headers: getAuthHeaders() });

    if (ok && json.data) {
      allAdminUsers = json.data;
      filterAdminUsersTable();
    } else {
      tbody.innerHTML = '<tr><td colspan="6" class="p-8 text-center text-xs text-rose-500">Gagal memuat data petugas admin.</td></tr>';
    }
  } catch (err) {
    tbody.innerHTML = `<tr><td colspan="6" class="p-8 text-center text-xs text-rose-500">Error: ${esc(err.message)}</td></tr>`;
  }
}

function filterAdminUsersTable() {
  const searchEl = document.getElementById('adminUserSearchInput');
  const roleEl = document.getElementById('adminUserRoleFilter');
  const q = (searchEl ? searchEl.value.trim().toLowerCase() : '');
  const roleFilter = (roleEl ? roleEl.value : 'ALL');

  const filtered = allAdminUsers.filter(u => {
    const matchRole = roleFilter === 'ALL' || (u.role || '').toUpperCase() === roleFilter;
    const matchQuery = !q ||
      (u.full_name || '').toLowerCase().includes(q) ||
      (u.username || '').toLowerCase().includes(q) ||
      (u.email || '').toLowerCase().includes(q);
    return matchRole && matchQuery;
  });

  renderAdminUsers(filtered);
}

function renderAdminUsers(users) {
  const tbody = document.getElementById('adminUsersTableBody');
  if (!tbody) return;
  if (!users || users.length === 0) {
    hideTablePagination('adminUsersTableBody');
    tbody.innerHTML = '<tr><td colspan="6" class="p-8 text-center text-xs text-slate-400">Tidak ada petugas admin yang sesuai dengan filter.</td></tr>';
    return;
  }

  const currentUserData = localStorage.getItem('dmb_admin_user');
  let currentAdminId = '';
  if (currentUserData) {
    try { currentAdminId = JSON.parse(currentUserData).id; } catch (_) {}
  }

  const nowTs = Date.now();

  paginateTableData('adminUsers', users, 'adminUsersTableBody', (pageRows) => pageRows.map((u) => {
    const meta = getRoleMeta(u.role);
    const accent = getRoleAccent(u.role);
    const menuCount = Array.isArray(meta.allowed_menus) ? meta.allowed_menus.length : 0;
    const roleBadge = `<span class="px-2.5 py-1 rounded-full text-[10px] font-bold border ${accent.badge} flex items-center gap-1 w-max">${esc(meta.name || u.role)} (${esc(u.role)})</span>`;
    const roleDesc = `${esc(meta.description || 'Petugas Operasional')}${menuCount > 0 ? ` · ${menuCount} menu` : ''}`;

    const isCurrent = u.id === currentAdminId;
    const isLocked = u.locked_until && new Date(u.locked_until).getTime() > nowTs;
    const failedCount = u.failed_login_attempts || 0;

    let statusBadge = u.is_active
      ? '<span class="px-2 py-0.5 rounded-full text-[10px] font-bold bg-emerald-50 text-emerald-700 border border-emerald-200 flex items-center gap-1 w-max"><span class="w-1.5 h-1.5 rounded-full bg-emerald-500"></span> Aktif</span>'
      : '<span class="px-2 py-0.5 rounded-full text-[10px] font-bold bg-rose-50 text-rose-700 border border-rose-200 flex items-center gap-1 w-max"><span class="w-1.5 h-1.5 rounded-full bg-rose-500"></span> Nonaktif</span>';

    let lockoutBadge = '';
    if (isLocked) {
      const lockTime = new Date(u.locked_until).toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit' });
      lockoutBadge = `<span class="mt-1 px-2 py-0.5 rounded-full text-[10px] font-bold bg-rose-100 text-rose-800 border border-rose-300 flex items-center gap-1 w-max"><i data-lucide="lock" class="w-3 h-3"></i> Terkunci s/d ${esc(lockTime)}</span>`;
    } else if (failedCount > 0) {
      lockoutBadge = `<span class="mt-1 px-2 py-0.5 rounded-full text-[10px] font-bold bg-amber-50 text-amber-800 border border-amber-200 flex items-center gap-1 w-max">Gagal Login: ${esc(failedCount)}x</span>`;
    }

    const initials = (u.full_name || u.username || 'AD').substring(0, 2).toUpperCase();
    const createdDate = u.created_at ? new Date(u.created_at).toLocaleDateString('id-ID', { day: 'numeric', month: 'short', year: 'numeric' }) : '-';

    return `
      <tr class="border-b border-slate-100 hover:bg-slate-50/70 transition align-top">
        <td class="p-4">
          <div class="flex items-center gap-3">
            <div class="w-9 h-9 rounded-xl bg-gradient-to-tr from-slate-800 to-slate-700 text-emerald-400 font-extrabold text-xs flex items-center justify-center shadow-sm">
              ${esc(initials)}
            </div>
            <div>
              <div class="font-bold text-xs text-slate-800 flex items-center gap-2">
                ${esc(u.full_name || u.username)}
                ${isCurrent ? '<span class="text-[9px] bg-[#EFF6FF] text-[#033172] px-1.5 py-0.5 rounded border border-blue-200 font-bold">Anda</span>' : ''}
              </div>
              <div class="text-[11px] text-slate-400">${esc(u.email || '-')}</div>
            </div>
          </div>
        </td>
        <td class="p-4 text-xs font-mono font-bold text-slate-600">@${esc(u.username)}</td>
        <td class="p-4">
          ${roleBadge}
          <div class="text-[10px] text-slate-400 mt-1">${roleDesc}</div>
        </td>
        <td class="p-4">
          ${statusBadge}
          ${lockoutBadge}
        </td>
        <td class="p-4 text-xs text-slate-500">${esc(createdDate)}</td>
        <td class="p-4 text-right">
          <div class="flex items-center justify-end gap-1.5 flex-wrap">
            <button type="button" data-click="openEditAdminModal" data-click-args="[${jsArg(u.id)}]" title="Edit Profil / Reset Kata Sandi Petugas"
              class="px-2.5 py-1.5 rounded-lg border border-slate-200 text-slate-700 hover:bg-slate-100 text-xs font-semibold transition flex items-center gap-1">
              <i data-lucide="key-round" class="w-3.5 h-3.5 text-[#033172]"></i>
              <span>Edit / Reset Sandi</span>
            </button>
            ${!isCurrent ? `
              <button type="button" data-click="resetAdminMFA" data-click-args="[${jsArg(u.id)}, ${jsArg(u.username)}]" title="Ajukan Reset MFA TOTP Petugas"
                class="px-2.5 py-1.5 rounded-lg border border-indigo-200 text-indigo-700 hover:bg-indigo-50 text-xs font-semibold transition flex items-center gap-1">
                <i data-lucide="shield-off" class="w-3.5 h-3.5"></i>
                <span class="hidden sm:inline">Reset MFA</span>
              </button>
              <button type="button" data-click="toggleAdminStatus" data-click-args="[${jsArg(u.id)}, ${!u.is_active}, ${jsArg(u.username)}]" title="${u.is_active ? 'Nonaktifkan Akun' : 'Aktifkan Akun & Buka Kunci'}"
                class="px-2.5 py-1.5 rounded-lg border text-xs font-semibold transition flex items-center gap-1 ${u.is_active ? 'border-amber-200 text-amber-700 hover:bg-amber-50' : 'border-emerald-200 text-emerald-700 hover:bg-emerald-50'}">
                <i data-lucide="${u.is_active ? 'user-x' : 'user-check'}" class="w-3.5 h-3.5"></i>
                <span class="hidden sm:inline">${u.is_active ? 'Nonaktifkan' : 'Aktifkan'}</span>
              </button>
              <button type="button" data-click="deleteAdminUser" data-click-args="[${jsArg(u.id)}, ${jsArg(u.username)}]" title="Hapus Petugas"
                class="p-1.5 rounded-lg border border-rose-200 text-rose-600 hover:bg-rose-50 transition">
                <i data-lucide="trash-2" class="w-3.5 h-3.5"></i>
              </button>
            ` : ''}
          </div>
        </td>
      </tr>
    `;
  }).join(''), { resetPage: true });
}

function openCreateAdminModal() {
  document.getElementById('createAdminModal').classList.remove('hidden');
  document.getElementById('createAdminForm').reset();
  const sel = document.getElementById('newAdminRole');
  if (sel && sel.options.length > 0) {
    sel.value = [...sel.options].some(o => o.value === 'CS') ? 'CS' : sel.options[0].value;
  }
  updateRoleDescription();
}

function closeCreateAdminModal() {
  document.getElementById('createAdminModal').classList.add('hidden');
}

function updateRoleDescription() {
  const sel = document.getElementById('newAdminRole');
  const descBox = document.getElementById('roleDescBox');
  if (!sel || !descBox) return;
  const meta = getRoleMeta(sel.value);
  const menus = Array.isArray(meta.allowed_menus) ? meta.allowed_menus : [];
  const menuLabels = menus.map(k => {
    const item = adminMenuCatalog.find(m => m.key === k);
    return item ? item.label : k;
  });
  descBox.innerHTML = `<span class="text-[#033172] font-semibold">&bull; ${esc(meta.name || sel.value)}:</span> ${esc(meta.description || 'Petugas Operasional')}` +
    (menuLabels.length ? `<div class="mt-1.5 text-[10px] text-slate-500"><strong>Akses Menu (${menuLabels.length}):</strong> ${esc(menuLabels.join(', '))}</div>` : '');
}

function openRoleMasterModal(roleCode) {
  const modal = document.getElementById('roleMasterModal');
  const titleEl = document.getElementById('roleMasterModalTitle');
  const codeEl = document.getElementById('roleMasterCode');
  const nameEl = document.getElementById('roleMasterName');
  const descEl = document.getElementById('roleMasterDesc');
  const grid = document.getElementById('roleMasterMenusGrid');
  if (!modal || !grid) return;

  editingRoleCode = roleCode || null;
  const existing = editingRoleCode ? getRoleMeta(editingRoleCode) : null;
  const isSuperAdmin = editingRoleCode && editingRoleCode.toUpperCase() === 'SUPER_ADMIN';

  if (titleEl) titleEl.textContent = existing ? `Atur Peran & Menu: ${existing.name}` : 'Tambah Peran Baru (Master Role)';
  if (codeEl) {
    codeEl.value = existing ? existing.code : '';
    codeEl.readOnly = Boolean(existing);
    codeEl.classList.toggle('bg-slate-100', Boolean(existing));
  }
  if (nameEl) nameEl.value = existing ? (existing.name || '') : '';
  if (descEl) descEl.value = existing ? (existing.description || '') : '';

  const selectedSet = new Set(existing && Array.isArray(existing.allowed_menus) ? existing.allowed_menus : ['dashboard']);

  grid.innerHTML = adminMenuCatalog.map((m) => {
    const checked = isSuperAdmin || selectedSet.has(m.key);
    return `
      <label class="flex items-start gap-2.5 p-2.5 rounded-xl bg-white border border-slate-200/80 hover:border-[#033172]/40 cursor-pointer transition">
        <input type="checkbox" name="roleMenuCheckbox" value="${esc(m.key)}" ${checked ? 'checked' : ''} ${isSuperAdmin ? 'disabled' : ''}
          class="mt-0.5 w-4 h-4 rounded text-[#033172] focus:ring-[#033172]">
        <div class="leading-tight">
          <div class="text-xs font-bold text-slate-800">${esc(m.label)}</div>
          <div class="text-[10px] text-slate-400">${esc(m.group || 'Menu')} · <span class="font-mono">${esc(m.key)}</span></div>
        </div>
      </label>
    `;
  }).join('');

  modal.classList.remove('hidden');
  if (window.lucide && typeof lucide.createIcons === 'function') lucide.createIcons();
}

function closeRoleMasterModal() {
  const modal = document.getElementById('roleMasterModal');
  if (modal) modal.classList.add('hidden');
  editingRoleCode = null;
}

function toggleAllRoleMenus(checked) {
  if (editingRoleCode && editingRoleCode.toUpperCase() === 'SUPER_ADMIN') return;
  document.querySelectorAll('input[name="roleMenuCheckbox"]').forEach((cb) => {
    cb.checked = Boolean(checked);
  });
}

async function handleRoleMasterSubmit(e) {
  e.preventDefault();
  const code = (document.getElementById('roleMasterCode').value || '').trim().toUpperCase().replace(/\s+/g, '_');
  const name = (document.getElementById('roleMasterName').value || '').trim();
  const description = (document.getElementById('roleMasterDesc').value || '').trim();
  const checkedMenus = [...document.querySelectorAll('input[name="roleMenuCheckbox"]:checked')].map(cb => cb.value);

  if (!code || !name) {
    showToast('Kode peran dan nama peran wajib diisi.', 'error');
    return;
  }
  if (checkedMenus.length === 0) {
    showToast('Pilih minimal satu menu yang dapat diakses peran ini.', 'error');
    return;
  }

  const btn = document.getElementById('submitRoleMasterBtn');
  if (btn) {
    btn.disabled = true;
    btn.textContent = 'Menyimpan...';
  }

  try {
    const { ok, json } = await safeFetch('/admin/roles', {
      method: 'POST',
      headers: getAuthHeaders(),
      body: JSON.stringify({ code, name, description, allowed_menus: checkedMenus })
    });
    if (ok && json && json.success) {
      showToast(json.message || 'Master peran berhasil disimpan!', 'success');
      closeRoleMasterModal();
      await loadMasterRoles();
      if (typeof loadMyPermissions === 'function') {
        await loadMyPermissions();
      }
    } else {
      showToast((json && json.message) || 'Gagal menyimpan peran', 'error');
    }
  } catch (err) {
    showToast('Error: ' + err.message, 'error');
  } finally {
    if (btn) {
      btn.disabled = false;
      btn.innerHTML = '<i data-lucide="save" class="w-4 h-4"></i><span>Simpan Peran &amp; Hak Akses</span>';
      if (window.lucide && typeof lucide.createIcons === 'function') lucide.createIcons();
    }
  }
}

async function deleteMasterRole(code) {
  const confirmed = await showConfirmModal({
    title: 'Hapus Peran (Master Role)',
    message: `Hapus peran "${code}"? Pastikan tidak ada petugas aktif yang menggunakan peran ini.`,
    confirmText: 'Ya, Hapus Peran',
    cancelText: 'Batal',
    variant: 'danger'
  });
  if (!confirmed) return;
  try {
    const { ok, json } = await safeFetch(`/admin/roles/${encodeURIComponent(code)}`, {
      method: 'DELETE',
      headers: getAuthHeaders()
    });
    if (ok && json && json.success) {
      showToast(json.message || 'Peran berhasil dihapus', 'success');
      await loadMasterRoles();
    } else {
      showToast((json && json.message) || 'Gagal menghapus peran', 'error');
    }
  } catch (err) {
    showToast('Error: ' + err.message, 'error');
  }
}

function validateOfficerPassword(pw) {
  if (!pw || pw.length < 12) {
    return 'Password petugas wajib minimal 12 karakter.';
  }
  if (!/[A-Za-z]/.test(pw) || !/[0-9]/.test(pw)) {
    return 'Password petugas wajib mengandung kombinasi huruf dan angka.';
  }
  return '';
}

async function handleCreateAdmin(e) {
  e.preventDefault();
  const password = document.getElementById('newAdminPassword').value.trim();
  const newRole = document.getElementById('newAdminRole').value;
  const checkerRole = newRole === 'SUPER_ADMIN' || newRole === 'COMPLIANCE';

  if (!checkerRole) {
    const pwErr = validateOfficerPassword(password);
    if (pwErr) {
      showToast(pwErr, 'error');
      return;
    }
  }

  const btn = document.getElementById('submitNewAdminBtn');
  btn.disabled = true;
  btn.innerText = 'Menyimpan...';

  const payload = {
    full_name: document.getElementById('newAdminFullName').value.trim(),
    username: document.getElementById('newAdminUsername').value.trim(),
    email: document.getElementById('newAdminEmail').value.trim(),
    password: checkerRole ? '' : password,
    role: newRole,
    is_active: document.getElementById('newAdminIsActive').checked
  };

  try {
    const { ok, json } = await safeFetch('/admin/users', {
      method: 'POST',
      headers: getAuthHeaders(),
      body: JSON.stringify(payload)
    });

    if (ok && json.success) {
      showToast(json.message || 'Petugas admin baru berhasil didaftarkan!', 'success');
      closeCreateAdminModal();
      loadAdminUsers();
    } else {
      showToast(json.message || 'Gagal menambahkan petugas', 'error');
    }
  } catch (err) {
    showToast('Error: ' + err.message, 'error');
  } finally {
    btn.disabled = false;
    btn.innerHTML = '<i data-lucide="check" class="w-4 h-4"></i><span>Daftarkan Petugas</span>';
    if (window.lucide && typeof lucide.createIcons === 'function') lucide.createIcons();
  }
}

function openEditAdminModal(id) {
  const user = allAdminUsers.find(u => u.id === id);
  if (!user) return;
  editingAdminUserId = id;
  document.getElementById('editAdminUsernameDisplay').textContent = '@' + user.username;
  document.getElementById('editAdminFullName').value = user.full_name || '';
  document.getElementById('editAdminEmail').value = user.email || '';
  document.getElementById('editAdminRole').value = user.role || 'CS';
  const resetBox = document.getElementById('editAdminResetPassword');
  if (resetBox) resetBox.checked = false;
  document.getElementById('editAdminModal').classList.remove('hidden');
  if (window.lucide && typeof lucide.createIcons === 'function') lucide.createIcons();
}

function closeEditAdminModal() {
  editingAdminUserId = null;
  document.getElementById('editAdminModal').classList.add('hidden');
}

async function handleEditAdminSubmit(e) {
  e.preventDefault();
  if (!editingAdminUserId) return;

  const fullName = document.getElementById('editAdminFullName').value.trim();
  const email = document.getElementById('editAdminEmail').value.trim();
  const role = document.getElementById('editAdminRole').value;
  const resetBox = document.getElementById('editAdminResetPassword');
  const resetPassword = Boolean(resetBox && resetBox.checked);

  const btn = document.getElementById('submitEditAdminBtn');
  btn.disabled = true;
  btn.textContent = 'Menyimpan...';

  const payload = {
    full_name: fullName,
    email: email,
    role: role
  };
  if (resetPassword) {
    payload.reset_password = true;
  }

  try {
    const { ok, json } = await safeFetch(`/admin/users/${encodeURIComponent(editingAdminUserId)}`, {
      method: 'PUT',
      headers: getAuthHeaders(),
      body: JSON.stringify(payload)
    });

    if (ok && json.success) {
      showToast(json.message || 'Data petugas berhasil diperbarui!', 'success');
      closeEditAdminModal();
      loadAdminUsers();
    } else {
      showToast(json.message || 'Gagal memperbarui data petugas', 'error');
    }
  } catch (err) {
    showToast('Error: ' + err.message, 'error');
  } finally {
    btn.disabled = false;
    btn.innerHTML = '<i data-lucide="check" class="w-4 h-4"></i><span>Simpan Perubahan</span>';
    if (window.lucide && typeof lucide.createIcons === 'function') lucide.createIcons();
  }
}

async function toggleAdminStatus(id, newStatus, username = '') {
  const actionText = newStatus ? 'mengaktifkan kembali' : 'menonaktifkan';
  const confirmed = await showConfirmModal({
    title: newStatus ? 'Aktifkan Akun Petugas' : 'Nonaktifkan Akun Petugas',
    message: newStatus
      ? `Apakah Anda yakin ingin ${actionText} akun petugas @${username}? Penguncian gagal login (lockout) juga akan dibuka.`
      : `Apakah Anda yakin ingin ${actionText} akun petugas @${username}? Petugas tidak akan dapat login ke konsol backoffice.`,
    confirmText: newStatus ? 'Ya, Aktifkan' : 'Ya, Nonaktifkan',
    cancelText: 'Batal',
    variant: newStatus ? 'primary' : 'warning'
  });
  if (!confirmed) return;

  try {
    const { ok, json } = await safeFetch(`/admin/users/${encodeURIComponent(id)}/status`, {
      method: 'PUT',
      headers: getAuthHeaders(),
      body: JSON.stringify({ is_active: newStatus })
    });

    if (ok && json.success) {
      showToast(json.message || 'Status petugas berhasil diperbarui', 'success');
      loadAdminUsers();
    } else {
      showToast(json.message || 'Gagal mengubah status', 'error');
    }
  } catch (err) {
    showToast('Error: ' + err.message, 'error');
  }
}

async function resetAdminMFA(id, username = '') {
  const confirmed = await showConfirmModal({
    title: 'Ajukan Reset MFA Petugas',
    message: `Ajukan reset autentikator (MFA TOTP) untuk akun @${username}? Permintaan akan masuk ke antrean Persetujuan (Maker-Checker) dan petugas wajib enroll ulang setelah disetujui.`,
    confirmText: 'Ya, Ajukan Reset MFA',
    cancelText: 'Batal',
    variant: 'warning'
  });
  if (!confirmed) return;

  try {
    const { ok, json } = await safeFetch(`/admin/users/${encodeURIComponent(id)}/reset-mfa`, {
      method: 'POST',
      headers: getAuthHeaders()
    });
    if (ok && json.success) {
      showToast(json.message || 'Permintaan reset MFA petugas diajukan', 'success');
      if (typeof loadApprovals === 'function') loadApprovals();
    } else {
      showToast(json.message || 'Gagal mengajukan reset MFA', 'error');
    }
  } catch (err) {
    showToast('Error: ' + err.message, 'error');
  }
}

async function deleteAdminUser(id, username) {
  const confirmed = await showConfirmModal({
    title: 'Nonaktifkan Akun Petugas',
    message: `Nonaktifkan akun petugas "@${username}"? Petugas tidak akan bisa login lagi, namun riwayat audit tetap tersimpan.`,
    confirmText: 'Ya, Nonaktifkan',
    cancelText: 'Batal',
    variant: 'danger'
  });
  if (!confirmed) return;

  try {
    const { ok, json } = await safeFetch(`/admin/users/${encodeURIComponent(id)}`, {
      method: 'DELETE',
      headers: getAuthHeaders()
    });

    if (ok && json.success) {
      showToast(json.message || `Petugas @${username} berhasil dinonaktifkan`, 'info');
      loadAdminUsers();
    } else {
      showToast(json.message || 'Gagal menonaktifkan petugas', 'error');
    }
  } catch (err) {
    showToast('Error: ' + err.message, 'error');
  }
}
