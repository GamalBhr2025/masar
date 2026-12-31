import { setCorsHeaders } from '../utils/http.js';

const MANIFEST = JSON.stringify({
  name: 'مسار — إدارة الموظفين والدعم الفني',
  short_name: 'مسار',
  description: 'تطبيق مسار للعمل على iPhone وأجهزة Android القديمة بدون متجر تطبيقات',
  start_url: '/app',
  display: 'standalone',
  dir: 'rtl',
  lang: 'ar',
  background_color: '#0F172A',
  theme_color: '#0F766E',
  icons: [],
});

const SERVICE_WORKER = `
self.addEventListener('install', (e) => {
  e.waitUntil(caches.open('masar-pwa-v1').then((c) => c.addAll(['/app', '/manifest.webmanifest'])));
  self.skipWaiting();
});
self.addEventListener('fetch', (e) => {
  if (e.request.method !== 'GET' || e.request.url.includes('/api/')) return;
  e.respondWith(fetch(e.request).catch(() => caches.match('/app')));
});
`;

const PWA_HTML = `<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,viewport-fit=cover" />
<meta name="theme-color" content="#0F766E" />
<meta name="apple-mobile-web-app-capable" content="yes" />
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent" />
<meta name="apple-mobile-web-app-title" content="مسار" />
<link rel="manifest" href="/manifest.webmanifest" />
<title>مسار — تطبيق الويب (iPhone & Android)</title>
<style>
  :root { --p: #0f766e; --bg: #f1f5f9; --card: #ffffff; --txt: #0f172a; --mut: #475569; --bdr: #e2e8f0; }
  body.dark { --bg: #0f172a; --card: #1e293b; --txt: #f8fafc; --mut: #cbd5e1; --bdr: #334155; }
  body.blue { --p: #1d4ed8; }
  body.amber { --p: #b45309; }
  * { box-sizing: border-box; }
  body { margin: 0; font-family: system-ui, -apple-system, Tahoma, sans-serif; background: var(--bg); color: var(--txt); padding-bottom: 72px; }
  header { background: var(--p); color: #fff; padding: 14px 16px; display: flex; justify-content: space-between; align-items: center; position: sticky; top: 0; z-index: 10; }
  header b { font-size: 16px; }
  main { max-width: 680px; margin: 0 auto; padding: 14px; }
  .card { background: var(--card); border: 1px solid var(--bdr); border-radius: 14px; padding: 14px; margin-bottom: 12px; }
  input, select, textarea { width: 100%; padding: 10px 12px; border: 1px solid var(--bdr); border-radius: 10px; background: var(--bg); color: var(--txt); margin-bottom: 8px; font-size: 14px; }
  button { background: var(--p); color: #fff; border: 0; padding: 10px 14px; border-radius: 10px; font-weight: 700; font-size: 14px; cursor: pointer; }
  button.sec { background: transparent; color: var(--p); border: 1.5px solid var(--p); }
  .row { display: flex; gap: 8px; align-items: center; justify-content: space-between; flex-wrap: wrap; }
  .pill { font-size: 11px; font-weight: 700; padding: 3px 9px; border-radius: 999px; background: #ccfbf1; color: #0f766e; }
  nav { position: fixed; bottom: 0; left: 0; right: 0; background: var(--card); border-top: 1px solid var(--bdr); display: flex; justify-content: space-around; padding: 8px 4px; }
  nav button { background: transparent; color: var(--mut); padding: 6px 10px; font-size: 12px; }
  nav button.active { color: var(--p); }
  .hide { display: none !important; }
  .muted { font-size: 12px; color: var(--mut); }
  #toast { position: fixed; top: 68px; left: 50%; transform: translateX(-50%); background: #0f172a; color: #fff; padding: 10px 16px; border-radius: 999px; font-size: 13px; z-index: 99; display: none; }
</style>
</head>
<body>
<header>
  <div><b>مسار</b> <span style="font-size:11px;opacity:.85;">PWA v2.19</span></div>
  <div class="row">
    <select id="themeSel" style="width:auto;margin:0;padding:4px 8px;font-size:12px;" onchange="applyTheme(this.value)">
      <option value="teal">أخضر</option>
      <option value="blue">أزرق</option>
      <option value="dark">داكن</option>
      <option value="amber">عنبري</option>
    </select>
    <button id="logoutBtn" class="sec hide" style="color:#fff;border-color:#fff;padding:5px 10px;font-size:12px;" onclick="logout()">خروج</button>
  </div>
</header>
<div id="toast"></div>
<main>
  <section id="loginView" class="card">
    <h3 style="margin-top:0;">تسجيل الدخول — مسار</h3>
    <p class="muted">يعمل على iPhone (Safari ← مشاركة ← إضافة للشاشة الرئيسية) وعلى Android 5 فأعلى.</p>
    <input id="email" type="email" placeholder="البريد الإلكتروني" value="admin@masar.local" />
    <input id="password" type="password" placeholder="كلمة المرور" value="Masar@2026" />
    <button style="width:100%;" onclick="doLogin()">دخول</button>
  </section>

  <section id="appView" class="hide">
    <div id="tab-attendance">
      <div class="card">
        <h3 style="margin:0 0 8px;">الحضور والانصراف (GPS)</h3>
        <input id="outsideReason" placeholder="سبب الحضور خارج الشركة (اختياري)" />
        <div class="row">
          <button style="flex:1;" onclick="markAtt('check-in')">تسجيل حضور</button>
          <button class="sec" style="flex:1;" onclick="markAtt('check-out')">تسجيل انصراف</button>
        </div>
      </div>
      <div id="attList"></div>
    </div>

    <div id="tab-tickets" class="hide">
      <div id="ticketsList"></div>
    </div>

    <div id="tab-requests" class="hide">
      <div class="card">
        <h3 style="margin:0 0 8px;">طلب داخلي سريع</h3>
        <input id="reqTitle" placeholder="عنوان الطلب (مثلاً: قطعة غيار)" />
        <button style="width:100%;" onclick="sendReq()">إرسال الطلب</button>
      </div>
      <div id="reqList"></div>
    </div>

    <div id="tab-help" class="hide">
      <div class="card">
        <h3 style="margin:0 0 8px;">المساعد الذكي AI</h3>
        <input id="helpQ" placeholder="اسأل عن أي ميزة في مسار..." />
        <button style="width:100%;" onclick="askHelp()">ابحث واسأل AI</button>
      </div>
      <div id="helpOut"></div>
    </div>
  </section>
</main>

<nav id="navBar" class="hide">
  <button class="active" data-t="attendance" onclick="switchTab('attendance')">الحضور</button>
  <button data-t="tickets" onclick="switchTab('tickets')">المهام</button>
  <button data-t="requests" onclick="switchTab('requests')">الطلبات</button>
  <button data-t="help" onclick="switchTab('help')">المساعد AI</button>
</nav>

<script>
let TOKEN = localStorage.getItem('masar_pwa_token') || '';
const toast = (m) => { const el = document.getElementById('toast'); el.textContent = m; el.style.display = 'block'; setTimeout(() => el.style.display = 'none', 2800); };
const applyTheme = (t) => { document.body.className = t === 'teal' ? '' : t; localStorage.setItem('masar_pwa_theme', t); };
const savedTheme = localStorage.getItem('masar_pwa_theme') || 'teal';
document.getElementById('themeSel').value = savedTheme; applyTheme(savedTheme);

async function api(path, opts = {}) {
  const headers = { 'Content-Type': 'application/json', ...(opts.headers || {}) };
  if (TOKEN) headers.Authorization = 'Bearer ' + TOKEN;
  const r = await fetch(path, { ...opts, headers });
  const d = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(d.error || 'خطأ في الاتصال');
  return d;
}

async function doLogin() {
  try {
    const d = await api('/api/auth/login', {
      method: 'POST',
      body: JSON.stringify({ email: email.value.trim(), password: password.value }),
    });
    TOKEN = d.token;
    localStorage.setItem('masar_pwa_token', TOKEN);
    enterApp();
  } catch (e) { toast(e.message); }
}

function logout() {
  TOKEN = ''; localStorage.removeItem('masar_pwa_token');
  loginView.classList.remove('hide'); appView.classList.add('hide'); navBar.classList.add('hide'); logoutBtn.classList.add('hide');
}

function enterApp() {
  loginView.classList.add('hide'); appView.classList.remove('hide'); navBar.classList.remove('hide'); logoutBtn.classList.remove('hide');
  loadAtt(); loadTickets(); loadReqs();
}

function switchTab(t) {
  ['attendance','tickets','requests','help'].forEach((k) => document.getElementById('tab-' + k).classList.toggle('hide', k !== t));
  document.querySelectorAll('nav button').forEach((b) => b.classList.toggle('active', b.dataset.t === t));
}

function getPos() {
  return new Promise((res) => {
    if (!navigator.geolocation) return res({ lat: null, lng: null });
    navigator.geolocation.getCurrentPosition(
      (p) => res({ lat: p.coords.latitude, lng: p.coords.longitude }),
      () => res({ lat: null, lng: null }),
      { enableHighAccuracy: true, timeout: 6000 }
    );
  });
}

async function markAtt(kind) {
  try {
    const pos = await getPos();
    const d = await api('/api/attendance/' + kind, {
      method: 'POST',
      body: JSON.stringify({ ...pos, outside_reason: outsideReason.value.trim() }),
    });
    toast(d.message || 'تم التسجيل بنجاح'); loadAtt();
  } catch (e) { toast(e.message); }
}

async function loadAtt() {
  try {
    const d = await api('/api/attendance');
    const rows = d.records || d.attendance || [];
    attList.innerHTML = rows.slice(0, 15).map((r) => '<div class="card"><div class="row"><b>' + (r.employee_name || r.work_date) + '</b><span class="pill">' + (r.status || '') + '</span></div><div class="muted">' + (r.work_date || '') + ' — دخول: ' + (r.check_in || '—') + ' | خروج: ' + (r.check_out || '—') + '</div></div>').join('') || '<div class="card muted">لا توجد سجلات بعد</div>';
  } catch (e) {}
}

async function loadTickets() {
  try {
    const d = await api('/api/tickets');
    ticketsList.innerHTML = (d.tickets || []).slice(0, 20).map((t) => '<div class="card"><div class="row"><b>' + t.ticket_number + ' — ' + t.title + '</b><span class="pill">' + t.status + '</span></div><div class="muted">' + (t.requester_name || '') + ' • ' + (t.assignee_name || 'غير معين') + '</div><div class="row" style="margin-top:8px;"><a href="/api/tickets/' + t.id + '/receipt-html?width_mm=58" target="_blank" style="color:var(--p);font-size:12px;font-weight:700;">إيصال حراري 58mm</a><a href="/api/tickets/' + t.id + '/sticker-html" target="_blank" style="color:var(--p);font-size:12px;font-weight:700;">ملصق استيكر</a></div></div>').join('') || '<div class="card muted">لا توجد مهام حالياً</div>';
  } catch (e) {}
}

async function loadReqs() {
  try {
    const d = await api('/api/requests');
    reqList.innerHTML = (d.requests || []).slice(0, 15).map((r) => '<div class="card"><div class="row"><b>' + (r.title || r.request_number) + '</b><span class="pill">' + r.status + '</span></div><div class="muted">' + (r.to_department_name || '') + '</div></div>').join('') || '<div class="card muted">لا توجد طلبات</div>';
  } catch (e) {}
}

async function sendReq() {
  const title = reqTitle.value.trim();
  if (!title) return toast('اكتب عنوان الطلب');
  try {
    await api('/api/requests', { method: 'POST', body: JSON.stringify({ title, description: title }) });
    reqTitle.value = ''; toast('تم إرسال الطلب'); loadReqs();
  } catch (e) { toast(e.message); }
}

async function askHelp() {
  const question = helpQ.value.trim();
  if (!question) return;
  try {
    const d = await api('/api/help/ask', { method: 'POST', body: JSON.stringify({ question }) });
    const steps = ((d.topic && d.topic.steps) || []).map((s, i) => '<div>' + (i + 1) + '. ' + s + '</div>').join('');
    helpOut.innerHTML = '<div class="card"><b>' + d.answer + '</b><div class="muted" style="margin-top:6px;">' + steps + '</div></div>';
  } catch (e) { toast(e.message); }
}

if ('serviceWorker' in navigator) navigator.serviceWorker.register('/sw.js').catch(() => {});
if (TOKEN) enterApp();
</script>
</body>
</html>`;

export function registerPwaRoutes(router) {
  router.get('/manifest.webmanifest', (ctx) => {
    setCorsHeaders(ctx.res);
    ctx.res.writeHead(200, { 'Content-Type': 'application/manifest+json; charset=utf-8' });
    ctx.res.end(MANIFEST);
  });
  router.get('/sw.js', (ctx) => {
    setCorsHeaders(ctx.res);
    ctx.res.writeHead(200, { 'Content-Type': 'application/javascript; charset=utf-8' });
    ctx.res.end(SERVICE_WORKER);
  });
  router.get('/app', (ctx) => {
    setCorsHeaders(ctx.res);
    ctx.res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    ctx.res.end(PWA_HTML);
  });
}
