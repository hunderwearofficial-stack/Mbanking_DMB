self.addEventListener('push', function (event) {
  let payload = {};
  try {
    payload = event.data ? event.data.json() : {};
  } catch (_) {}

  const notif = payload.notification || {};
  const data = payload.data || {};
  const title = notif.title || data.title || 'Notifikasi Bank DMB Backoffice';
  const options = {
    body: notif.body || data.body || 'Ada pengajuan nasabah baru menunggu tindak lanjut.',
    icon: 'images/mydmb_logo_light.png',
    badge: 'images/mydmb_logo_light.png',
    data: { tab: data.ref || 'product-applications' },
  };
  event.waitUntil(self.registration.showNotification(title, options));
});

self.addEventListener('notificationclick', function (event) {
  event.notification.close();
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then(function (clientList) {
      for (let i = 0; i < clientList.length; i++) {
        const client = clientList[i];
        if ('focus' in client) return client.focus();
      }
      if (clients.openWindow) return clients.openWindow('/admin/');
    })
  );
});
