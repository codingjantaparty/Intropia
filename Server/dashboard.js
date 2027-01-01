"use strict";
const http = require("http");
const crypto = require("crypto");
const os = require("os");
const { performance } = require("perf_hooks");

function createDashboard(ctx) {
  const DASH_PORT = Number(process.env.DASH_PORT || 8788);
  const DASH_USER = process.env.DASH_USER || "stwanubhav";
  const DASH_PASS_SALT = process.env.DASH_PASS_SALT || "";
  const DASH_PASS_HASH = process.env.DASH_PASS_HASH || "";

  if (!DASH_PASS_SALT || !DASH_PASS_HASH) {
    console.warn("[DASH] DASH_PASS_SALT / DASH_PASS_HASH not set — dashboard login disabled until configured.");
  }

  const sessions = new Map(); // token -> expiresAt
  const loginAttempts = new Map(); // ip -> { count, resetAt }
  const SESSION_MS = 12 * 60 * 60 * 1000;

  // Event-loop lag & CPU sampling
  let lastCpu = process.cpuUsage();
  let lastCpuTime = Date.now();
  let procCpuPct = 0;
  let loopLagMs = 0;
  let lastTickCheck = performance.now();
  const history = []; // last 60 samples

  setInterval(() => {
    const nowPerf = performance.now();
    const expected = 1000;
    loopLagMs = Math.max(0, Math.round((nowPerf - lastTickCheck - expected) * 10) / 10);
    lastTickCheck = nowPerf;

    const now = Date.now();
    const elapsedUs = Math.max(1000, (now - lastCpuTime) * 1000);
    const diff = process.cpuUsage(lastCpu);
    lastCpu = process.cpuUsage();
    lastCpuTime = now;
    const onlineCores = Math.max(1, os.cpus().length);
    procCpuPct = Math.min(100, Math.round(((diff.user + diff.system) / elapsedUs / onlineCores) * 1000) / 10);

    const stats = ctx.getSnapshot();
    const mem = process.memoryUsage();
    const sysTotal = os.totalmem();
    const sysUsed = sysTotal - os.freemem();
    history.push({
      t: now,
      cpu: procCpuPct,
      ramPct: Math.round((sysUsed / sysTotal) * 1000) / 10,
      rssMb: Math.round((mem.rss / 1048576) * 10) / 10,
      players: stats.players,
      rooms: stats.rooms.length,
      lag: loopLagMs,
      rxBps: stats.rxBps,
      txBps: stats.txBps,
    });
    if (history.length > 60) history.shift();
  }, 1000);

  function verifyPassword(pass) {
    if (!DASH_PASS_SALT || !DASH_PASS_HASH) return false;
    try {
      const derived = crypto.scryptSync(String(pass || ""), DASH_PASS_SALT, 64);
      const expected = Buffer.from(DASH_PASS_HASH, "hex");
      if (derived.length !== expected.length) return false;
      return crypto.timingSafeEqual(derived, expected);
    } catch {
      return false;
    }
  }

  function parseCookies(req) {
    const out = {};
    const header = req.headers.cookie || "";
    for (const part of header.split(";")) {
      const idx = part.indexOf("=");
      if (idx > 0) out[part.slice(0, idx).trim()] = decodeURIComponent(part.slice(idx + 1).trim());
    }
    return out;
  }

  function isAuthed(req) {
    const cookies = parseCookies(req);
    const token = cookies.intropia_dash || "";
    if (!token) return false;
    const exp = sessions.get(token);
    if (!exp || Date.now() > exp) {
      sessions.delete(token);
      return false;
    }
    return true;
  }

  function readBody(req) {
    return new Promise((resolve) => {
      let data = "";
      req.on("data", (c) => {
        data += c;
        if (data.length > 16384) req.destroy();
      });
      req.on("end", () => {
        try { resolve(JSON.parse(data || "{}")); } catch { resolve({}); }
      });
    });
  }

  function json(res, code, obj, extraHeaders = {}) {
    res.writeHead(code, {
      "Content-Type": "application/json",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff",
      "X-Frame-Options": "DENY",
      ...extraHeaders,
    });
    res.end(JSON.stringify(obj));
  }

  const LOGIN_HTML = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>INTROPIASERVER · Login</title>
<style>
*{box-sizing:border-box;font-family:Inter,system-ui,-apple-system,Segoe UI,sans-serif}
body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:radial-gradient(circle at 20% 20%,#262144,#10121f 65%);color:#fff6e5}
.card{width:min(410px,92vw);background:#181b2ce8;border:1px solid #2e3450;border-radius:16px;padding:34px;box-shadow:0 24px 64px rgba(0,0,0,.45)}
.badge{color:#58efdb;font-size:12px;font-weight:700;letter-spacing:.16em;text-transform:uppercase}
h1{margin:8px 0 4px;font-size:28px;color:#ffcd58;letter-spacing:.03em}
p{margin:0 0 24px;color:#9ea9c2;font-size:14px}
label{display:block;font-size:13px;font-weight:600;color:#cfd6e6;margin:14px 0 6px}
input{width:100%;padding:12px 14px;border-radius:10px;border:1px solid #353c59;background:#22263b;color:#fff6e5;font-size:15px;outline:none}
input:focus{border-color:#58efdb}
button{width:100%;margin-top:22px;padding:13px;border:none;border-radius:10px;background:#58efdb;color:#111523;font-weight:800;font-size:15px;cursor:pointer}
button:hover{filter:brightness(1.07)}
.err{margin-top:12px;min-height:20px;color:#fa487d;font-size:13px;font-weight:600}
</style></head><body>
<form class="card" id="f">
  <div class="badge">Dedicated Server Console</div>
  <h1>INTROPIASERVER</h1>
  <p>Sign in to monitor load, scale capacity, and manage live rooms.</p>
  <label for="u">Username</label>
  <input id="u" autocomplete="username" required autofocus>
  <label for="p">Password</label>
  <input id="p" type="password" autocomplete="current-password" required>
  <button type="submit">Sign In</button>
  <div class="err" id="e"></div>
</form>
<script>
document.getElementById('f').addEventListener('submit',async ev=>{
  ev.preventDefault();
  const e=document.getElementById('e');e.textContent='';
  const r=await fetch('/api/login',{method:'POST',headers:{'Content-Type':'application/json'},
    body:JSON.stringify({username:u.value.trim(),password:p.value})});
  const d=await r.json();
  if(r.ok&&d.ok){location.reload();}else{e.textContent=d.error||'Invalid credentials';}
});
</script></body></html>`;

  const DASH_HTML = `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>INTROPIASERVER · Dashboard</title>
<style>
*{box-sizing:border-box;font-family:Inter,system-ui,-apple-system,Segoe UI,sans-serif}
body{margin:0;background:#10121f;color:#fff6e5;padding:22px}
.wrap{max-width:1280px;margin:0 auto}
header{display:flex;flex-wrap:wrap;gap:12px;align-items:center;justify-content:space-between;margin-bottom:20px}
.brand h1{margin:0;font-size:26px;color:#ffcd58;letter-spacing:.03em}
.brand span{color:#58efdb;font-size:12px;font-weight:700;letter-spacing:.14em;text-transform:uppercase}
.actions{display:flex;gap:8px;flex-wrap:wrap}
button{border:none;border-radius:8px;padding:9px 14px;font-weight:700;cursor:pointer;font-size:13px;background:#262c44;color:#fff6e5}
button:hover{filter:brightness(1.12)}
.mint{background:#58efdb;color:#111523}.gold{background:#ffcd58;color:#111523}.pink{background:#fa487d;color:#fff}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:14px;margin-bottom:18px}
.card{background:#181b2c;border:1px solid #2b314c;border-radius:12px;padding:16px}
.k{color:#9ea9c2;font-size:12px;font-weight:700;text-transform:uppercase;letter-spacing:.08em}
.v{font-size:28px;font-weight:800;margin:6px 0 4px;color:#fff6e5}
.sub{color:#58efdb;font-size:12px}
.bar{height:6px;background:#2a304a;border-radius:99px;overflow:hidden;margin-top:8px}
.bar i{display:block;height:100%;background:linear-gradient(90deg,#58efdb,#ffcd58)}
.charts{display:grid;grid-template-columns:repeat(auto-fit,minmax(320px,1fr));gap:14px;margin-bottom:18px}
svg{width:100%;height:110px;background:#131624;border-radius:8px;margin-top:8px}
.two{display:grid;grid-template-columns:repeat(auto-fit,minmax(360px,1fr));gap:14px;margin-bottom:18px}
table{width:100%;border-collapse:collapse;font-size:13px;margin-top:10px}
th,td{text-align:left;padding:8px 6px;border-bottom:1px solid #252b44}
th{color:#9ea9c2;font-size:11px;text-transform:uppercase;letter-spacing:.06em}
.row{display:flex;gap:10px;align-items:center;margin-top:10px;flex-wrap:wrap}
input,select{padding:8px 10px;border-radius:8px;border:1px solid #353c59;background:#22263b;color:#fff6e5;font-size:14px}
input[type=number]{width:92px}
pre{background:#121422;padding:12px;border-radius:8px;font-size:12px;max-height:190px;overflow:auto;color:#cfd6e6;margin:10px 0 0}
.pill{display:inline-block;padding:2px 8px;border-radius:99px;font-size:11px;font-weight:700;background:#273842;color:#58efdb}
.toast{position:fixed;right:20px;bottom:20px;background:#181b2c;border:1px solid #58efdb;color:#58efdb;padding:10px 16px;border-radius:10px;font-size:13px;display:none}
</style></head><body><div class="wrap">
<header>
  <div class="brand"><span>Admin Control Console</span><h1>INTROPIASERVER</h1></div>
  <div class="actions">
    <button onclick="act('/api/prune')">Prune Empty Rooms</button>
    <button class="gold" onclick="if(confirm('Restart Intropia game server?'))act('/api/restart')">Restart Server</button>
    <button onclick="logout()">Sign Out</button>
  </div>
</header>

<div class="grid">
  <div class="card"><div class="k">Players Online</div><div class="v" id="players">0 / 0</div><div class="sub" id="roomsMeta">0 rooms</div><div class="bar"><i id="pBar" style="width:0%"></i></div></div>
  <div class="card"><div class="k">CPU Load</div><div class="v" id="cpu">0%</div><div class="sub" id="loadAvg">load 0.00 / 0.00</div><div class="bar"><i id="cBar" style="width:0%"></i></div></div>
  <div class="card"><div class="k">Memory (RAM)</div><div class="v" id="ram">0 MB</div><div class="sub" id="sysRam">sys 0%</div><div class="bar"><i id="rBar" style="width:0%"></i></div></div>
  <div class="card"><div class="k">Event-Loop Lag</div><div class="v" id="lag">0 ms</div><div class="sub" id="uptime">uptime 0s</div></div>
  <div class="card"><div class="k">Throughput</div><div class="v" id="bw">0 KB/s</div><div class="sub" id="pps">0 pkt/s</div></div>
</div>

<div class="charts">
  <div class="card"><div class="k">CPU % (last 60s)</div><svg id="cpuSvg" viewBox="0 0 300 90"></svg></div>
  <div class="card"><div class="k">Process RSS MB (last 60s)</div><svg id="ramSvg" viewBox="0 0 300 90"></svg></div>
  <div class="card"><div class="k">Active Players (last 60s)</div><svg id="plSvg" viewBox="0 0 300 90"></svg></div>
</div>

<div class="two">
  <div class="card">
    <div class="k">Capacity & Server Tuning</div>
    <div class="row">
      <label>Players / Room <input type="number" id="maxPerRoom" min="2" max="150"></label>
      <label>Max Rooms <input type="number" id="maxRooms" min="1" max="100"></label>
      <label>Tick Rate
        <select id="tickMs">
          <option value="33">30 Hz (33 ms)</option>
          <option value="50">20 Hz (50 ms)</option>
          <option value="66">15 Hz (66 ms)</option>
          <option value="100">10 Hz (100 ms)</option>
        </select>
      </label>
    </div>
    <div class="row">
      <label><input type="checkbox" id="locked"> Lock New Joins (Maintenance)</label>
      <button class="mint" onclick="saveCfg()">Apply Settings</button>
    </div>
    <div class="row">
      <input id="announceTxt" placeholder="Broadcast announcement to all rooms..." style="flex:1;min-width:200px">
      <button class="gold" onclick="announce()">Send</button>
    </div>
  </div>

  <div class="card">
    <div class="k">Moderation Reports (<span id="repCount">0</span>)</div>
    <table><thead><tr><th>Time</th><th>Room</th><th>Target</th><th>Reason</th></tr></thead><tbody id="repBody"></tbody></table>
    <div class="row"><button class="pink" onclick="act('/api/reports/clear')">Clear Reports</button></div>
  </div>
</div>

<div class="two">
  <div class="card">
    <div class="k">Live Rooms</div>
    <table><thead><tr><th>Room</th><th>Players</th><th>Groups</th><th>Action</th></tr></thead><tbody id="roomBody"></tbody></table>
  </div>
  <div class="card">
    <div class="k">Connected Players</div>
    <table><thead><tr><th>Name</th><th>Room</th><th>Ping</th><th>Char</th><th>Action</th></tr></thead><tbody id="playerBody"></tbody></table>
  </div>
</div>

<div class="card">
  <div class="k">Recent Server Events</div>
  <pre id="logs">(no events yet)</pre>
</div>
</div>
<div class="toast" id="toast"></div>
<script>
const $=id=>document.getElementById(id);
let cfgLoaded=false;
function toast(msg){const t=$('toast');t.textContent=msg;t.style.display='block';setTimeout(()=>t.style.display='none',2600);}
function spark(svgId,vals,color,maxFixed){
  const el=$(svgId);if(!vals.length)return;
  const max=Math.max(maxFixed||1,...vals);
  const pts=vals.map((v,i)=>{
    const x=(i/Math.max(1,vals.length-1))*296+2;
    const y=86-(v/max)*80;
    return x.toFixed(1)+','+y.toFixed(1);
  }).join(' ');
  el.innerHTML='<polyline fill="none" stroke="'+color+'" stroke-width="2.5" points="'+pts+'"/>';
}
async function act(url,body){
  const r=await fetch(url,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body||{})});
  if(r.status===401)return location.reload();
  const d=await r.json();
  toast(d.message||'Done');
  refresh();
}
async function saveCfg(){
  await act('/api/config',{
    maxPlayersPerRoom:Number($('maxPerRoom').value),
    maxRooms:Number($('maxRooms').value),
    tickMs:Number($('tickMs').value),
    locked:$('locked').checked
  });
}
async function announce(){
  const txt=$('announceTxt').value.trim();if(!txt)return;
  await act('/api/announce',{text:txt});$('announceTxt').value='';
}
async function logout(){await fetch('/api/logout',{method:'POST'});location.reload();}
function fmtUp(s){const h=Math.floor(s/3600),m=Math.floor((s%3600)/60);return h+'h '+m+'m '+(s%60)+'s';}
async function refresh(){
  const r=await fetch('/api/stats');
  if(r.status===401)return location.reload();
  const d=await r.json();
  const cap=d.config.maxRooms*d.config.maxPlayersPerRoom;
  $('players').textContent=d.players+' / '+cap;
  $('roomsMeta').textContent=d.rooms.length+' / '+d.config.maxRooms+' rooms · '+Math.round(1000/d.config.tickMs)+' Hz';
  $('pBar').style.width=Math.min(100,(d.players/Math.max(1,cap))*100)+'%';
  $('cpu').textContent=d.procCpuPct.toFixed(1)+'%';
  $('loadAvg').textContent='load '+d.loadAvg.map(x=>x.toFixed(2)).join(' / ')+' ('+d.cores+' cores)';
  $('cBar').style.width=Math.min(100,d.procCpuPct)+'%';
  $('ram').textContent=d.memory.rssMb.toFixed(1)+' MB';
  $('sysRam').textContent='heap '+d.memory.heapMb.toFixed(1)+' MB · sys '+d.memory.sysPct.toFixed(0)+'%';
  $('rBar').style.width=Math.min(100,d.memory.sysPct)+'%';
  $('lag').textContent=d.loopLagMs.toFixed(1)+' ms';
  $('uptime').textContent='uptime '+fmtUp(d.uptimeS)+(d.config.locked?' · LOCKED':'');
  $('bw').textContent=((d.rxBps+d.txBps)/1024).toFixed(1)+' KB/s';
  $('pps').textContent=d.rxPps+' in / '+d.txPps+' out pkt/s';
  if(!cfgLoaded){
    cfgLoaded=true;
    $('maxPerRoom').value=d.config.maxPlayersPerRoom;
    $('maxRooms').value=d.config.maxRooms;
    $('tickMs').value=String(d.config.tickMs);
    $('locked').checked=d.config.locked;
  }
  spark('cpuSvg',d.history.map(h=>h.cpu),'#58efdb',10);
  spark('ramSvg',d.history.map(h=>h.rssMb),'#ffcd58',64);
  spark('plSvg',d.history.map(h=>h.players),'#fa487d',4);
  $('roomBody').innerHTML=d.rooms.length?d.rooms.map(rm=>
    '<tr><td>'+esc(rm.title)+'</td><td><span class="pill">'+rm.players+' / '+d.config.maxPlayersPerRoom+'</span></td><td>'+rm.groups+'</td><td><button class="pink" data-act="/api/room/close" data-key="'+esc(rm.key)+'">Close</button></td></tr>'
  ).join(''):'<tr><td colspan="4" style="color:#8892ab">No active rooms</td></tr>';
  const allP=[];d.rooms.forEach(rm=>rm.list.forEach(p=>allP.push({...p,room:rm.title,rkey:rm.key})));
  $('playerBody').innerHTML=allP.length?allP.map(p=>
    '<tr><td>'+esc(p.nick)+'</td><td>'+esc(p.room)+'</td><td>'+p.ping+' ms</td><td>'+(p.character===2?'Zoya':p.character===1?'Female':'Male')+'</td><td><button class="pink" data-act="/api/kick" data-key="'+esc(p.rkey)+'" data-id="'+p.id+'">Kick</button></td></tr>'
  ).join(''):'<tr><td colspan="5" style="color:#8892ab">No players connected</td></tr>';
  $('repCount').textContent=d.reports.length;
  $('repBody').innerHTML=d.reports.length?d.reports.slice(0,15).map(rep=>
    '<tr><td>'+esc((rep.time||'').slice(11,19))+'</td><td>'+esc(rep.room)+'</td><td>'+esc(rep.target)+'</td><td>'+esc(rep.reason)+'</td></tr>'
  ).join(''):'<tr><td colspan="4" style="color:#8892ab">No reports</td></tr>';
  $('logs').textContent=d.logs.join('\\n')||'(no events yet)';
}
document.addEventListener('click',ev=>{
  const b=ev.target.closest('button[data-act]');if(!b)return;
  const body={key:b.dataset.key};if(b.dataset.id)body.id=Number(b.dataset.id);
  act(b.dataset.act,body);
});
function esc(s){return String(s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));}
refresh();setInterval(refresh,2000);
</script></body></html>`;

  const server = http.createServer(async (req, res) => {
    const url = (req.url || "/").split("?")[0];

    if (req.method === "GET" && url === "/") {
      res.writeHead(200, { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" });
      res.end(isAuthed(req) ? DASH_HTML : LOGIN_HTML);
      return;
    }

    if (req.method === "POST" && url === "/api/login") {
      const ip = String(req.headers["x-forwarded-for"] || req.socket.remoteAddress || "x").split(",")[0].trim();
      const rec = loginAttempts.get(ip) || { count: 0, resetAt: Date.now() + 60000 };
      if (Date.now() > rec.resetAt) { rec.count = 0; rec.resetAt = Date.now() + 60000; }
      if (rec.count >= 8) return json(res, 429, { error: "Too many login attempts. Wait 1 minute." });
      const body = await readBody(req);
      const okUser = String(body.username || "") === DASH_USER;
      if (okUser && verifyPassword(body.password)) {
        loginAttempts.delete(ip);
        const token = crypto.randomBytes(32).toString("hex");
        sessions.set(token, Date.now() + SESSION_MS);
        const secure = req.headers["x-forwarded-proto"] === "https" ? "; Secure" : "";
        return json(res, 200, { ok: true }, {
          "Set-Cookie": `intropia_dash=${token}; HttpOnly; SameSite=Lax; Path=/; Max-Age=${Math.floor(SESSION_MS / 1000)}${secure}`,
        });
      }
      rec.count += 1;
      loginAttempts.set(ip, rec);
      return json(res, 401, { error: "Invalid username or password." });
    }

    if (req.method === "POST" && url === "/api/logout") {
      const token = parseCookies(req).intropia_dash;
      if (token) sessions.delete(token);
      return json(res, 200, { ok: true }, { "Set-Cookie": "intropia_dash=; HttpOnly; Path=/; Max-Age=0" });
    }

    if (!isAuthed(req)) return json(res, 401, { error: "Unauthorized" });

    if (req.method === "GET" && url === "/api/stats") {
      const snap = ctx.getSnapshot();
      const mem = process.memoryUsage();
      const sysTotal = os.totalmem();
      const sysUsed = sysTotal - os.freemem();
      return json(res, 200, {
        ...snap,
        uptimeS: Math.floor(process.uptime()),
        procCpuPct,
        loopLagMs,
        loadAvg: os.loadavg(),
        cores: os.cpus().length,
        memory: {
          rssMb: mem.rss / 1048576,
          heapMb: mem.heapUsed / 1048576,
          sysPct: (sysUsed / sysTotal) * 100,
        },
        history,
      });
    }

    if (req.method === "POST" && url === "/api/config") {
      const body = await readBody(req);
      const updated = ctx.updateConfig(body);
      return json(res, 200, { ok: true, config: updated, message: "Capacity & tuning updated" });
    }

    if (req.method === "POST" && url === "/api/kick") {
      const body = await readBody(req);
      const ok = ctx.kickPlayer(String(body.key || ""), Number(body.id || 0));
      return json(res, 200, { ok, message: ok ? "Player kicked" : "Player not found" });
    }

    if (req.method === "POST" && url === "/api/room/close") {
      const body = await readBody(req);
      const ok = ctx.closeRoom(String(body.key || ""));
      return json(res, 200, { ok, message: ok ? "Room closed" : "Room not found" });
    }

    if (req.method === "POST" && url === "/api/announce") {
      const body = await readBody(req);
      const count = ctx.announce(String(body.text || ""));
      return json(res, 200, { ok: true, message: `Sent announcement to ${count} player(s)` });
    }

    if (req.method === "POST" && url === "/api/prune") {
      const n = ctx.pruneRooms();
      return json(res, 200, { ok: true, message: `Pruned ${n} empty room(s)` });
    }

    if (req.method === "POST" && url === "/api/reports/clear") {
      ctx.clearReports();
      return json(res, 200, { ok: true, message: "Reports cleared" });
    }

    if (req.method === "POST" && url === "/api/restart") {
      json(res, 200, { ok: true, message: "Restarting server in 1s..." });
      setTimeout(() => process.exit(0), 600);
      return;
    }

    json(res, 404, { error: "Not found" });
  });

  server.listen(DASH_PORT, "0.0.0.0", () => {
    console.log(`INTROPIASERVER Dashboard listening on :${DASH_PORT}`);
  });
}

module.exports = { createDashboard };
