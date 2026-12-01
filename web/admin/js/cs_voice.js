// Multi-operator WebRTC CS Voice Call + Mixed Audio Recorder + Call History
let csVoicePeer = null;
let csVoiceLocalStream = null;
let csVoiceActiveCallId = null;
let csVoiceLastEndedCallId = null;
let csVoiceNextCandIdx = 0;
let csVoiceMuted = false;
let csVoiceQueueTimer = null;
let csVoicePollTimer = null;
let csVoiceLastRingAt = 0;
let csVoiceAudioCtx = null;
const csVoiceNotifiedIds = new Set();
const csVoiceOrigTitle = document.title;

// Recording state
let csVoiceRecorder = null;
let csVoiceRecordedChunks = [];
let csVoiceMixCtx = null;

function getCsRingtone() {
  return localStorage.getItem('dmb_cs_ringtone') || 'classic';
}

function setCsRingtone(val) {
  localStorage.setItem('dmb_cs_ringtone', val || 'classic');
  if (val && val !== 'silent') playCsRingtoneOnce(true);
}

function syncCsRingtoneUi() {
  const sel = document.getElementById('csVoiceRingtoneSelect');
  if (sel) sel.value = getCsRingtone();
  const notifBtn = document.getElementById('csVoiceNotifBtn');
  if (notifBtn && typeof Notification !== 'undefined') {
    if (Notification.permission === 'granted') {
      notifBtn.textContent = 'Notifikasi Aktif ✓';
      notifBtn.className = 'px-2.5 py-1.5 rounded-xl border border-emerald-200 bg-emerald-50 text-xs font-bold text-emerald-700';
    } else if (Notification.permission === 'denied') {
      notifBtn.textContent = 'Notif Diblokir Browser';
      notifBtn.className = 'px-2.5 py-1.5 rounded-xl border border-rose-200 bg-rose-50 text-xs font-bold text-rose-700';
    }
  }
}

async function requestCsNotifPermission() {
  if (typeof Notification === 'undefined') {
    if (typeof showToast === 'function') showToast('Browser tidak mendukung notifikasi desktop', 'warning');
    return;
  }
  try {
    const perm = await Notification.requestPermission();
    syncCsRingtoneUi();
    if (perm === 'granted' && typeof showToast === 'function') {
      showToast('Notifikasi panggilan masuk CS diaktifkan', 'success');
    }
  } catch (_) {}
}

function notifyIncomingCsCall(call) {
  if (!call || !call.id || csVoiceNotifiedIds.has(call.id)) return;
  csVoiceNotifiedIds.add(call.id);
  const caller = call.customer_name || 'Nasabah Bank DMB';
  const cif = call.customer_cif || '-';
  if (typeof showToast === 'function') {
    showToast(`Panggilan masuk dari ${caller} (CIF: ${cif})`, 'info');
  }
  if (typeof Notification !== 'undefined' && Notification.permission === 'granted') {
    try {
      const n = new Notification('Panggilan Masuk CS Bank DMB', {
        body: `${caller} (CIF: ${cif}) sedang menelepon Customer Service.`,
        tag: `cs-call-${call.id}`,
        requireInteraction: true,
      });
      n.onclick = () => {
        window.focus();
        if (typeof switchTab === 'function') switchTab('cs-calls');
        n.close();
      };
    } catch (_) {}
  }
}

function _playTonePulse(ctx, freq, startOffset, dur, vol, type = 'triangle') {
  const osc = ctx.createOscillator();
  const gain = ctx.createGain();
  osc.type = type;
  osc.frequency.setValueAtTime(freq, ctx.currentTime + startOffset);
  gain.gain.setValueAtTime(0.001, ctx.currentTime + startOffset);
  gain.gain.linearRampToValueAtTime(vol, ctx.currentTime + startOffset + 0.02);
  gain.gain.setValueAtTime(vol, ctx.currentTime + startOffset + Math.max(0.03, dur - 0.04));
  gain.gain.exponentialRampToValueAtTime(0.001, ctx.currentTime + startOffset + dur);
  osc.connect(gain);
  gain.connect(ctx.destination);
  osc.start(ctx.currentTime + startOffset);
  osc.stop(ctx.currentTime + startOffset + dur + 0.02);
}

function playCsRingtoneOnce(force = false) {
  const style = getCsRingtone();
  if (style === 'silent') return;
  const now = Date.now();
  if (!force && now - csVoiceLastRingAt < 2500) return;
  csVoiceLastRingAt = now;
  try {
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return;
    if (!csVoiceAudioCtx || csVoiceAudioCtx.state === 'closed') {
      csVoiceAudioCtx = new AudioCtx();
    }
    if (csVoiceAudioCtx.state === 'suspended') {
      csVoiceAudioCtx.resume().catch(() => {});
    }
    const ctx = csVoiceAudioCtx;
    if (style === 'modern') {
      _playTonePulse(ctx, 587.33, 0.00, 0.16, 0.45, 'sine');
      _playTonePulse(ctx, 783.99, 0.15, 0.16, 0.48, 'sine');
      _playTonePulse(ctx, 987.77, 0.30, 0.22, 0.50, 'sine');
      _playTonePulse(ctx, 1174.66, 0.52, 0.34, 0.50, 'triangle');
    } else if (style === 'urgent') {
      _playTonePulse(ctx, 880, 0.00, 0.18, 0.55, 'sawtooth');
      _playTonePulse(ctx, 1108.73, 0.20, 0.18, 0.55, 'sawtooth');
      _playTonePulse(ctx, 880, 0.44, 0.18, 0.55, 'sawtooth');
      _playTonePulse(ctx, 1108.73, 0.64, 0.26, 0.55, 'sawtooth');
    } else {
      // Classic loud dual-tone telephone ring ("trrring-trrring")
      _playTonePulse(ctx, 440, 0.00, 0.34, 0.42, 'triangle');
      _playTonePulse(ctx, 480, 0.00, 0.34, 0.38, 'sine');
      _playTonePulse(ctx, 440, 0.44, 0.38, 0.42, 'triangle');
      _playTonePulse(ctx, 480, 0.44, 0.38, 0.38, 'sine');
    }
  } catch (_) {}
}

function startCsVoiceQueuePolling() {
  syncCsRingtoneUi();
  if (csVoiceQueueTimer) return;
  pollCsVoiceQueue();
  csVoiceQueueTimer = setInterval(pollCsVoiceQueue, 2500);
}

function updateCsFloatingPopup(calls, iceServers) {
  const box = document.getElementById('csVoiceFloatingPopup');
  const badgeEl = document.getElementById('csVoiceFloatBadge');
  const callerEl = document.getElementById('csVoiceFloatCaller');
  const metaEl = document.getElementById('csVoiceFloatMeta');
  const actionsEl = document.getElementById('csVoiceFloatActions');
  const navBadge = document.getElementById('navCsCallsBadge');
  const ringingCalls = calls.filter((c) => c.status === 'RINGING');

  if (navBadge) {
    if (ringingCalls.length > 0) {
      navBadge.textContent = String(ringingCalls.length);
      navBadge.classList.remove('hidden');
    } else {
      navBadge.classList.add('hidden');
    }
  }
  if (!box || !badgeEl || !callerEl || !metaEl || !actionsEl) return;

  if (csVoiceActiveCallId) {
    const activeCall = calls.find((c) => c.id === csVoiceActiveCallId);
    box.classList.remove('hidden');
    badgeEl.textContent = 'PANGGILAN AKTIF';
    badgeEl.className = 'inline-flex items-center px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-blue-100 text-blue-700';
    callerEl.textContent = activeCall ? (activeCall.customer_name || 'Nasabah Bank DMB') : 'Nasabah Bank DMB';
    metaEl.textContent = ringingCalls.length > 0 ? `Merekam • ${ringingCalls.length} antrian menunggu` : 'Terhubung & merekam audio';
    actionsEl.innerHTML = `
      <button type="button" data-click="switchTab" data-click-args="[&quot;cs-calls&quot;]" class="px-2.5 py-1.5 rounded-xl border border-slate-200 text-xs font-bold text-slate-700 hover:bg-slate-50">Buka</button>
      <button type="button" data-click="toggleCsVoiceMute" class="px-2.5 py-1.5 rounded-xl border border-slate-200 text-xs font-bold text-slate-700 hover:bg-slate-50">${csVoiceMuted ? 'Unmute' : 'Mute'}</button>
      <button type="button" data-click="endCsVoiceCall" class="flex-1 px-3 py-1.5 rounded-xl bg-rose-600 hover:bg-rose-700 text-white text-xs font-bold">Akhiri</button>
    `;
    return;
  }

  if (ringingCalls.length > 0) {
    const first = ringingCalls[0];
    document.title = `(${ringingCalls.length}) Panggilan Masuk CS • ${csVoiceOrigTitle}`;
    notifyIncomingCsCall(first);
    playCsRingtoneOnce();
    box.classList.remove('hidden');
    badgeEl.textContent = ringingCalls.length > 1 ? `PANGGILAN MASUK (${ringingCalls.length} ANTRIAN)` : 'PANGGILAN MASUK';
    badgeEl.className = 'inline-flex items-center px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-emerald-100 text-emerald-700 animate-pulse';
    callerEl.textContent = first.customer_name || 'Nasabah Bank DMB';
    metaEl.textContent = `CIF: ${first.customer_cif || '-'} • Antrian #1`;
    actionsEl.innerHTML = `
      <button type="button" data-click="acceptCsVoiceCall" data-click-args="[${jsArg(first.id)}, ${esc(JSON.stringify(iceServers))}]" class="flex-1 px-3 py-1.5 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold">Terima</button>
      <button type="button" data-click="rejectCsVoiceCall" data-click-args="[${jsArg(first.id)}]" class="px-3 py-1.5 rounded-xl bg-rose-100 hover:bg-rose-200 text-rose-700 text-xs font-bold">Tolak</button>
    `;
    return;
  }

  document.title = csVoiceOrigTitle;
  box.classList.add('hidden');
}

async function pollCsVoiceQueue() {
  if (!localStorage.getItem('dmb_admin_user')) return;
  try {
    const { ok, json } = await safeFetch('/admin/cs/calls', { headers: getAuthHeaders() });
    if (!ok || !json) return;
    const calls = Array.isArray(json.calls) ? json.calls : [];
    const iceServers = Array.isArray(json.ice_servers) ? json.ice_servers : [{ urls: ['stun:stun.l.google.com:19302'] }];
    updateCsFloatingPopup(calls, iceServers);

    const queueEl = document.getElementById('csVoiceQueue');
    if (!queueEl) return;
    if (calls.length === 0) {
      queueEl.innerHTML = '<div class="text-xs text-slate-400">Belum ada panggilan masuk saat ini.</div>';
      return;
    }

    let ringIndex = 0;
    queueEl.innerHTML = calls.map((c) => {
      const isMine = csVoiceActiveCallId === c.id;
      if (c.status === 'RINGING') ringIndex++;
      const queueLabel = c.status === 'RINGING' ? ` • Antrian #${ringIndex}` : '';
      const handlerLabel = c.status === 'ACTIVE' && c.answered_by_name ? ` • Ditangani: ${esc(c.answered_by_name)}` : '';
      return `
        <div class="flex items-center justify-between gap-3 p-3 rounded-xl border ${isMine ? 'border-emerald-300 bg-emerald-50/50' : 'border-slate-200 bg-slate-50'}">
          <div>
            <div class="text-xs font-extrabold text-slate-800">${esc(c.customer_name || 'Nasabah Bank DMB')}</div>
            <div class="text-[11px] text-slate-500">CIF: ${esc(c.customer_cif || '-')} • Status: <span class="font-bold">${esc(c.status)}</span>${queueLabel}${handlerLabel}</div>
          </div>
          <div class="flex items-center gap-2">
            ${c.status === 'RINGING' && !csVoiceActiveCallId ? `<button type="button" data-click="acceptCsVoiceCall" data-click-args="[${jsArg(c.id)}, ${esc(JSON.stringify(iceServers))}]" class="px-3.5 py-1.5 rounded-xl bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-bold">Terima</button>` : ''}
            ${c.status === 'RINGING' && !csVoiceActiveCallId ? `<button type="button" data-click="rejectCsVoiceCall" data-click-args="[${jsArg(c.id)}]" class="px-3 py-1.5 rounded-xl bg-rose-100 hover:bg-rose-200 text-rose-700 text-xs font-bold">Tolak</button>` : ''}
          </div>
        </div>
      `;
    }).join('');
  } catch (_) {}
}

function startMixedRecorder(localStream, remoteStream) {
  try {
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx || typeof MediaRecorder === 'undefined') return;
    csVoiceMixCtx = new AudioCtx();
    const dest = csVoiceMixCtx.createMediaStreamDestination();
    if (localStream && localStream.getAudioTracks().length > 0) {
      csVoiceMixCtx.createMediaStreamSource(localStream).connect(dest);
    }
    if (remoteStream && remoteStream.getAudioTracks().length > 0) {
      csVoiceMixCtx.createMediaStreamSource(remoteStream).connect(dest);
    }
    csVoiceRecordedChunks = [];
    const mime = MediaRecorder.isTypeSupported('audio/webm;codecs=opus') ? 'audio/webm;codecs=opus' : 'audio/webm';
    csVoiceRecorder = new MediaRecorder(dest.stream, { mimeType: mime });
    csVoiceRecorder.ondataavailable = (ev) => {
      if (ev.data && ev.data.size > 0) csVoiceRecordedChunks.push(ev.data);
    };
    csVoiceRecorder.start(1000);
    const recBadge = document.getElementById('csVoiceRecBadge');
    if (recBadge) recBadge.classList.remove('hidden');
  } catch (_) {}
}

async function stopAndUploadRecording(callId) {
  const recBadge = document.getElementById('csVoiceRecBadge');
  if (recBadge) recBadge.classList.add('hidden');
  if (!csVoiceRecorder || !callId) return;

  const recorder = csVoiceRecorder;
  csVoiceRecorder = null;

  await new Promise((resolve) => {
    recorder.onstop = resolve;
    try {
      if (recorder.state !== 'inactive') recorder.stop();
      else resolve();
    } catch (_) {
      resolve();
    }
  });

  if (csVoiceMixCtx) {
    try { await csVoiceMixCtx.close(); } catch (_) {}
    csVoiceMixCtx = null;
  }

  if (csVoiceRecordedChunks.length === 0) return;
  const blob = new Blob(csVoiceRecordedChunks, { type: 'audio/webm' });
  csVoiceRecordedChunks = [];

  try {
    const fd = new FormData();
    fd.append('recording', blob, `${callId}.webm`);
    await fetch(`${API_BASE}/admin/cs/calls/${encodeURIComponent(callId)}/recording`, {
      method: 'POST',
      credentials: 'same-origin',
      headers: getAuthHeaders(false),
      body: fd,
    });
    loadCsVoiceHistory();
  } catch (_) {}
}

async function acceptCsVoiceCall(callId, iceServers) {
  const statusEl = document.getElementById('csVoiceStatus');
  const muteBtn = document.getElementById('csVoiceMuteBtn');
  const endBtn = document.getElementById('csVoiceEndBtn');
  const noteBox = document.getElementById('csVoiceNoteBox');
  const noteInput = document.getElementById('csVoiceNoteInput');

  try {
    if (typeof switchTab === 'function') switchTab('cs-calls');
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      throw new Error('Browser memblokir akses mikrofon pada alamat HTTP. Buka lewat HTTPS atau tambahkan origin ini ke chrome://flags/#unsafely-treat-insecure-origin-as-secure');
    }
    if (statusEl) statusEl.textContent = 'Mengakses mikrofon & menghubungkan panggilan...';
    csVoiceLocalStream = await navigator.mediaDevices.getUserMedia({ audio: true, video: false });
    csVoiceActiveCallId = callId;
    csVoiceLastEndedCallId = callId;
    csVoiceNextCandIdx = 0;
    if (noteInput) noteInput.value = '';

    csVoicePeer = new RTCPeerConnection({ iceServers });
    csVoiceLocalStream.getTracks().forEach((t) => csVoicePeer.addTrack(t, csVoiceLocalStream));

    csVoicePeer.ontrack = (ev) => {
      const remoteStream = (ev.streams && ev.streams[0]) ? ev.streams[0] : new MediaStream([ev.track]);
      const audioEl = document.getElementById('csVoiceRemoteAudio');
      if (audioEl && remoteStream) {
        audioEl.srcObject = remoteStream;
        audioEl.volume = 1.0;
        audioEl.muted = false;
        audioEl.play().catch(() => {});
      }
      if (!csVoiceRecorder && remoteStream) {
        startMixedRecorder(csVoiceLocalStream, remoteStream);
      }
    };

    csVoicePeer.oniceconnectionstatechange = () => {
      if (!csVoicePeer || !statusEl) return;
      const st = csVoicePeer.iceConnectionState;
      if (st === 'connected' || st === 'completed') {
        statusEl.textContent = 'Terhubung (audio aktif & sedang direkam).';
      } else if (st === 'failed' || st === 'disconnected') {
        statusEl.textContent = 'Koneksi audio terputus/terblokir firewall NAT (cek TURN server jika beda jaringan).';
      }
    };

    csVoicePeer.onicecandidate = async (ev) => {
      if (ev.candidate && csVoiceActiveCallId) {
        await safeFetch(`/admin/cs/calls/${encodeURIComponent(csVoiceActiveCallId)}/candidate`, {
          method: 'POST',
          headers: { ...getAuthHeaders(), 'Content-Type': 'application/json' },
          body: JSON.stringify({
            candidate: ev.candidate.candidate,
            sdpMid: ev.candidate.sdpMid || '',
            sdpMLineIndex: ev.candidate.sdpMLineIndex || 0,
          }),
        });
      }
    };

    const pollInit = await safeFetch(`/admin/cs/calls/${encodeURIComponent(callId)}/poll?since=0`, { headers: getAuthHeaders() });
    if (!pollInit.ok || !pollInit.json || !pollInit.json.offer) {
      throw new Error('Offer panggilan tidak ditemukan');
    }

    await csVoicePeer.setRemoteDescription(new RTCSessionDescription(pollInit.json.offer));
    if (Array.isArray(pollInit.json.candidates)) {
      for (const cand of pollInit.json.candidates) {
        await csVoicePeer.addIceCandidate(new RTCIceCandidate(cand));
      }
      csVoiceNextCandIdx = pollInit.json.next_idx || 0;
    }

    const answer = await csVoicePeer.createAnswer();
    await csVoicePeer.setLocalDescription(answer);

    const ansRes = await safeFetch(`/admin/cs/calls/${encodeURIComponent(callId)}/answer`, {
      method: 'POST',
      headers: { ...getAuthHeaders(), 'Content-Type': 'application/json' },
      body: JSON.stringify({ answer: { type: answer.type, sdp: answer.sdp } }),
    });
    if (!ansRes.ok) {
      throw new Error((ansRes.json && ansRes.json.error) || 'Panggilan sudah diangkat operator lain');
    }

    if (statusEl) statusEl.textContent = 'Panggilan aktif & sedang direkam.';
    if (muteBtn) muteBtn.classList.remove('hidden');
    if (endBtn) endBtn.classList.remove('hidden');
    if (noteBox) noteBox.classList.remove('hidden');

    if (csVoicePollTimer) clearInterval(csVoicePollTimer);
    csVoicePollTimer = setInterval(pollActiveCsVoiceCall, 900);
  } catch (e) {
    if (statusEl) statusEl.textContent = `Gagal menghubungkan panggilan: ${e.message || e}`;
    await cleanupCsVoiceCall();
  }
}

async function pollActiveCsVoiceCall() {
  if (!csVoiceActiveCallId || !csVoicePeer) return;
  try {
    const { ok, json } = await safeFetch(
      `/admin/cs/calls/${encodeURIComponent(csVoiceActiveCallId)}/poll?since=${csVoiceNextCandIdx}`,
      { headers: getAuthHeaders() }
    );
    if (!ok || !json || json.status === 'ENDED') {
      const endedId = csVoiceActiveCallId;
      await cleanupCsVoiceCall();
      await stopAndUploadRecording(endedId);
      const statusEl = document.getElementById('csVoiceStatus');
      if (statusEl) statusEl.textContent = 'Panggilan ditutup oleh nasabah. Silakan lengkapi catatan jawaban lalu klik Simpan Catatan.';
      loadCsVoiceHistory();
      return;
    }
    if (Array.isArray(json.candidates)) {
      for (const cand of json.candidates) {
        await csVoicePeer.addIceCandidate(new RTCIceCandidate(cand));
      }
      csVoiceNextCandIdx = json.next_idx || csVoiceNextCandIdx;
    }
  } catch (_) {}
}

async function rejectCsVoiceCall(callId) {
  await safeFetch(`/admin/cs/calls/${encodeURIComponent(callId)}/end`, {
    method: 'POST',
    headers: { ...getAuthHeaders(), 'Content-Type': 'application/json' },
    body: JSON.stringify({ resolution_note: 'Ditolak oleh operator' }),
  });
  pollCsVoiceQueue();
  loadCsVoiceHistory();
}

async function endCsVoiceCall() {
  const id = csVoiceActiveCallId;
  const noteInput = document.getElementById('csVoiceNoteInput');
  const note = noteInput ? noteInput.value.trim() : '';

  await cleanupCsVoiceCall();
  if (id) {
    await safeFetch(`/admin/cs/calls/${encodeURIComponent(id)}/end`, {
      method: 'POST',
      headers: { ...getAuthHeaders(), 'Content-Type': 'application/json' },
      body: JSON.stringify({ resolution_note: note }),
    });
    await stopAndUploadRecording(id);
  }
  const statusEl = document.getElementById('csVoiceStatus');
  if (statusEl) statusEl.textContent = 'Panggilan diakhiri & rekaman tersimpan.';
  pollCsVoiceQueue();
  loadCsVoiceHistory();
}

async function saveCsResolutionNote() {
  const targetId = csVoiceActiveCallId || csVoiceLastEndedCallId;
  const noteInput = document.getElementById('csVoiceNoteInput');
  const note = noteInput ? noteInput.value.trim() : '';
  if (!targetId || !note) return;

  const { ok } = await safeFetch(`/admin/cs/calls/${encodeURIComponent(targetId)}/note`, {
    method: 'POST',
    headers: { ...getAuthHeaders(), 'Content-Type': 'application/json' },
    body: JSON.stringify({ resolution_note: note }),
  });
  if (ok) {
    const statusEl = document.getElementById('csVoiceStatus');
    if (statusEl) statusEl.textContent = 'Catatan penyelesaian berhasil disimpan.';
    loadCsVoiceHistory();
  }
}

function toggleCsVoiceMute() {
  if (!csVoiceLocalStream) return;
  csVoiceMuted = !csVoiceMuted;
  csVoiceLocalStream.getAudioTracks().forEach((t) => { t.enabled = !csVoiceMuted; });
  const muteBtn = document.getElementById('csVoiceMuteBtn');
  if (muteBtn) muteBtn.textContent = csVoiceMuted ? 'Unmute' : 'Mute';
}

async function cleanupCsVoiceCall() {
  if (csVoicePollTimer) { clearInterval(csVoicePollTimer); csVoicePollTimer = null; }
  if (csVoicePeer) { try { csVoicePeer.close(); } catch (_) {} csVoicePeer = null; }
  if (csVoiceLocalStream) {
    csVoiceLocalStream.getTracks().forEach((t) => t.stop());
    csVoiceLocalStream = null;
  }
  csVoiceActiveCallId = null;
  csVoiceMuted = false;
  const muteBtn = document.getElementById('csVoiceMuteBtn');
  const endBtn = document.getElementById('csVoiceEndBtn');
  if (muteBtn) { muteBtn.classList.add('hidden'); muteBtn.textContent = 'Mute'; }
  if (endBtn) endBtn.classList.add('hidden');
}

async function loadCsVoiceHistory() {
  const tbody = document.getElementById('csVoiceHistoryBody');
  if (!tbody || !localStorage.getItem('dmb_admin_user')) return;
  try {
    const { ok, json } = await safeFetch('/admin/cs/calls/history', { headers: getAuthHeaders() });
    if (!ok || !json) {
      tbody.innerHTML = '<tr><td colspan="6" class="px-4 py-8 text-center text-rose-500">Gagal memuat riwayat panggilan. Pastikan server sudah diperbarui.</td></tr>';
      return;
    }
    const list = Array.isArray(json.history) ? json.history : [];
    if (list.length === 0) {
      tbody.innerHTML = '<tr><td colspan="6" class="px-4 py-8 text-center text-slate-400">Belum ada riwayat panggilan.</td></tr>';
      return;
    }
    tbody.innerHTML = list.map((r) => {
      const dt = r.started_at ? new Date(r.started_at).toLocaleString('id-ID') : '-';
      const dur = `${r.duration_seconds || 0} dtk`;
      const recBtn = r.has_recording
        ? `<button type="button" data-click="playCsRecording" data-click-args="[${jsArg(r.id)}, ${jsArg(r.customer_name || 'Nasabah')}]" class="px-2.5 py-1 rounded-lg bg-[#033172] text-white text-[11px] font-bold">Putar</button>`
        : '<span class="text-slate-400 text-[11px]">Tidak ada</span>';
      return `
        <tr>
          <td class="px-4 py-3 text-slate-600"><div>${esc(dt)}</div><div class="text-[10.5px] text-slate-400">Durasi: ${esc(dur)}</div></td>
          <td class="px-4 py-3"><div class="font-bold text-slate-800">${esc(r.customer_name || '-')}</div><div class="text-[10.5px] text-slate-500">CIF: ${esc(r.customer_cif || '-')}</div></td>
          <td class="px-4 py-3 font-semibold text-slate-700">${esc(r.answered_by_name || '-')}</td>
          <td class="px-4 py-3 font-semibold text-slate-700">${esc(r.closed_by_name || '-')}</td>
          <td class="px-4 py-3 text-slate-600 max-w-xs">${esc(r.resolution_note || '-')}</td>
          <td class="px-4 py-3 text-right">${recBtn}</td>
        </tr>
      `;
    }).join('');
  } catch (_) {}
}

async function playCsRecording(callId, callerName) {
  const wrap = document.getElementById('csVoiceAudioPlayerWrap');
  const label = document.getElementById('csVoiceAudioLabel');
  const player = document.getElementById('csVoiceHistoryPlayer');
  if (!wrap || !player) return;

  try {
    const res = await fetch(`${API_BASE}/admin/cs/calls/${encodeURIComponent(callId)}/recording`, {
      credentials: 'same-origin',
      headers: getAuthHeaders(false),
    });
    if (!res.ok) return;
    const blob = await res.blob();
    const url = URL.createObjectURL(blob);
    wrap.classList.remove('hidden');
    if (label) label.textContent = `Rekaman: ${callerName}`;
    player.src = url;
    player.play();
  } catch (_) {}
}

document.addEventListener('DOMContentLoaded', () => {
  startCsVoiceQueuePolling();
});
