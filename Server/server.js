"use strict";
const http = require("http");
const { WebSocketServer } = require("ws");
const { createDashboard } = require("./dashboard");

const PORT = Number(process.env.PORT || 8787);
const VERSION = 7;
const KEY_STRIDE = 256; // fixed stride so live maxPlayersPerRoom changes never collide
const STATE_WIDTH = 17;
const MAP_LIMIT = 320.0;
const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

// Exact mirror of Game/island/layout.gd KAMRAZ_SPAWNS (20 shared cars)
const KAMRAZ_SPAWNS = [
  [-16.48, 40.80, 1.1868],
  [20.66, -38.85, -2.0595],
  [5.40, -134.16, 0.0000],
  [5.40, -226.96, 0.0000],
  [5.40, 94.84, 0.0000],
  [5.40, 152.56, 0.0000],
  [-5.40, 219.16, -3.1416],
  [-123.53, -20.51, 1.4277],
  [-219.35, -24.21, -1.7139],
  [123.53, -20.51, 1.7139],
  [219.35, -24.21, -1.4277],
  [-78.49, 70.42, 2.3444],
  [-123.00, 161.00, -3.1416],
  [-113.00, 227.00, 0.0000],
  [78.49, 70.42, 0.7972],
  [123.00, 161.00, 0.0000],
  [113.00, 230.00, -3.1416],
  [-169.84, 103.40, 1.5708],
  [-239.50, 112.60, -1.5708],
  [186.04, 112.60, -1.5708],
];

function createVehicles() {
  return KAMRAZ_SPAWNS.map(([x, z, yaw]) => ({ x, z, yaw, driver: 0 }));
}

function driverCarId(room, peerId) {
  for (let i = 0; i < room.vehicles.length; i++) {
    if (room.vehicles[i].driver === peerId) return i;
  }
  return -1;
}

function releaseVehicle(room, carId, x, z, yaw) {
  if (carId < 0 || carId >= room.vehicles.length) return;
  const cx = Math.max(-MAP_LIMIT, Math.min(MAP_LIMIT, Number(x) || 0));
  const cz = Math.max(-MAP_LIMIT, Math.min(MAP_LIMIT, Number(z) || 0));
  const cy = wrapAngle(Number(yaw) || 0);
  room.vehicles[carId] = { x: cx, z: cz, yaw: cy, driver: 0 };
  broadcastJson(room, { type: "car_state", car_id: carId, ...room.vehicles[carId] });
}

function releaseDriverVehicles(room, peerId) {
  for (let i = 0; i < room.vehicles.length; i++) {
    if (room.vehicles[i].driver === peerId) {
      releaseVehicle(room, i, room.vehicles[i].x, room.vehicles[i].z, room.vehicles[i].yaw);
    }
  }
}

const config = {
  maxPlayersPerRoom: Math.max(2, Math.min(150, Number(process.env.MAX_PLAYERS_PER_ROOM || 50))),
  maxRooms: Math.max(1, Math.min(100, Number(process.env.MAX_ROOMS || 25))),
  tickMs: [33, 50, 66, 100].includes(Number(process.env.TICK_MS)) ? Number(process.env.TICK_MS) : 50,
  locked: false,
};

const allReports = [];
const eventLogs = [];
function logEvent(msg) {
  const line = `[${new Date().toISOString().slice(11, 19)}] ${msg}`;
  eventLogs.push(line);
  if (eventLogs.length > 120) eventLogs.shift();
  console.log(line);
}

let rxBytes = 0, txBytes = 0, rxPkts = 0, txPkts = 0;
let rxBps = 0, txBps = 0, rxPps = 0, txPps = 0;
setInterval(() => {
  rxBps = rxBytes; txBps = txBytes; rxPps = rxPkts; txPps = txPkts;
  rxBytes = 0; txBytes = 0; rxPkts = 0; txPkts = 0;
}, 1000);

function wsSend(ws, data, opts) {
  if (!ws || ws.readyState !== 1) return;
  txBytes += typeof data === "string" ? Buffer.byteLength(data, "utf8") : (data.byteLength || data.length || 0);
  txPkts += 1;
  ws.send(data, opts);
}

const EMOTES = ["Wave", "Namaste", "Dance", "Clap", "Laugh", "Sit"];
const EMOTE_MS = [2550, 2800, 7100, 3250, 2600, 0];
const PAIRS = ["Handshake", "Hug", "High-five", "Fist bump"];
const PAIR_SPACING = [0.94, 0.43, 0.82, 1.07];
const PAIR_MS = [2350, 2900, 1780, 1600];
const REACH = 3.2;
const BOARD_SPEED = 1.0;

// Privacy filters matching Game/net/safety.gd
const RX_EMAIL = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/g;
const RX_IPV4 = /\b(?:\d{1,3}\.){3}\d{1,3}\b/g;
const RX_PHONE = /(?<!\d)\+?\d[\d\s\-()]{6,}\d(?!\d)/g;

const REPORT_REASONS = [
  "Harassment / Abuse",
  "Spam / Scams",
  "Inappropriate Voice / Chat",
  "Privacy / Personal Info",
];

function clean(value, limit) {
  const s = String(value || "");
  let out = "";
  for (let i = 0; i < Math.min(s.length, limit * 3); i++) {
    const u = s.charCodeAt(i);
    if (u >= 32 && u !== 127 && !(u >= 0x200b && u <= 0x206f) && u !== 0xfeff) {
      out += s[i];
    }
    if (out.length === limit) break;
  }
  return out.trim();
}

function sanitizePrivacy(text) {
  return String(text || "")
    .replace(RX_EMAIL, "[hidden]")
    .replace(RX_IPV4, "[hidden]")
    .replace(RX_PHONE, "[hidden]");
}

function hasPrivateInfo(text) {
  const s = String(text || "");
  RX_EMAIL.lastIndex = 0;
  RX_IPV4.lastIndex = 0;
  RX_PHONE.lastIndex = 0;
  return RX_EMAIL.test(s) || RX_IPV4.test(s) || RX_PHONE.test(s);
}

function validLook(look) {
  return Array.isArray(look) && look.length === 3 &&
    look[0] >= 0 && look[0] < 4 && Number.isInteger(look[0]) &&
    look[1] >= 0 && look[1] < 3 && Number.isInteger(look[1]) &&
    look[2] >= 0 && look[2] < 5 && Number.isInteger(look[2]);
}

function wrapAngle(a) {
  let r = (a + Math.PI) % (Math.PI * 2);
  if (r < 0) r += Math.PI * 2;
  return r - Math.PI;
}

function initialSample(slot, key) {
  const ang = wrapAngle(slot * (Math.PI * 2) / 20.0 + Math.PI * 0.5);
  const px = Math.cos(ang) * 32.5;
  const pz = Math.sin(ang) * 32.5;
  const yaw = wrapAngle(Math.atan2(px, pz));
  return [key, 0, px, 0, pz, yaw, 0, 0.22, -1, 1, 0, 0, px, pz, yaw, 0, 0];
}

function dist3(a, b) {
  const dx = a[2] - b[2], dy = a[3] - b[3], dz = a[4] - b[4];
  return Math.sqrt(dx * dx + dy * dy + dz * dz);
}

const rooms = new Map(); // roomKey -> Room
let globalPeerId = 2; // reserve 1 conceptually for host-authority checks if needed

function getOrCreateRoom(rawTitle) {
  const cleanTitle = sanitizePrivacy(clean(rawTitle, 26)) || "Dublin";
  const key = cleanTitle.toLowerCase().replace(/[^a-z0-9_-]/g, "").slice(0, 24) || "dublin";
  let r = rooms.get(key);
  if (!r) {
    r = {
      key,
      title: cleanTitle === "[hidden]" ? "Dublin" : cleanTitle,
      hostId: 0,
      running: true, // online rooms stay open for instant drop-in play
      serial: 0,
      ticket: 0,
      nextGroupId: 1,
      peers: new Map(),      // id -> { ws, nick, slot, look, character, key, sample, ping, lastChat, lastCmd, lastInvite, lastReport, born }
      actions: new Map(),    // id -> action dict
      revisions: new Map(),  // id -> int
      invitations: new Map(),// id -> pair invite
      groups: new Map(),     // gid -> { id, name, code, owner, members: [], muted: {} }
      memberGroup: new Map(),// id -> gid
      peerStates: new Map(), // id -> { opted, muted, speaking }
      voiceInvites: new Map(),
      vehicles: createVehicles(),
      radarTick: 0,
      reports: [],
    };
    rooms.set(key, r);
  }
  return r;
}

function sendJson(ws, obj) {
  if (ws && ws.readyState === 1) {
    wsSend(ws, JSON.stringify(obj));
  }
}

function broadcastJson(room, obj, skipId = 0) {
  const raw = JSON.stringify(obj);
  for (const [id, p] of room.peers) {
    if (id !== skipId && p.ws.readyState === 1) {
      wsSend(p.ws, raw);
    }
  }
}

function membersPayload(room) {
  const out = {};
  for (const [id, p] of room.peers) {
    out[id] = { nick: p.nick, slot: p.slot, look: p.look, character: p.character, hairstyle: p.hairstyle, key: p.key };
  }
  return out;
}

function pingsPayload(room) {
  const out = {};
  for (const [id, p] of room.peers) out[id] = p.ping;
  return out;
}

function broadcastRoster(room) {
  broadcastJson(room, {
    type: "roster",
    title: room.title,
    host_id: room.hostId,
    running: room.running,
    members: membersPayload(room),
  });
}

function makeCode(room) {
  const used = new Set();
  for (const g of room.groups.values()) used.add(g.code);
  for (let i = 0; i < 40; i++) {
    let code = "";
    for (let j = 0; j < 6; j++) code += CODE_CHARS[Math.floor(Math.random() * CODE_CHARS.length)];
    if (!used.has(code)) return code;
  }
  return "P" + String(room.nextGroupId % 100000).padStart(5, "0");
}

function serializeGroups(room) {
  const gObj = {};
  for (const [gid, g] of room.groups) {
    gObj[gid] = { id: g.id, name: g.name, code: g.code, owner: g.owner, members: g.members, muted: g.muted };
  }
  const mObj = {};
  for (const [pid, gid] of room.memberGroup) mObj[pid] = gid;
  return { groups: gObj, member_group: mObj };
}

function broadcastGroups(room) {
  const payload = serializeGroups(room);
  broadcastJson(room, { type: "voice_groups", ...payload });
}

function pinSample(s, pos, yaw) {
  s[2] = pos[0]; s[3] = pos[1]; s[4] = pos[2];
  s[5] = yaw; s[6] = 0; s[8] = -1; s[10] = 0; s[11] = 0;
}

function commitAction(room, id, action, pos, yaw) {
  const p = room.peers.get(id);
  if (!p) return;
  pinSample(p.sample, pos, yaw);
  if (!action || Object.keys(action).length === 0) room.actions.delete(id);
  else room.actions.set(id, action);
  const rev = (room.revisions.get(id) || 0) + 1;
  room.revisions.set(id, rev);
  broadcastJson(room, { type: "social_change", id, action: action || {}, pos, yaw, revision: rev });
}

function releaseAction(room, id, forced = false) {
  const a = room.actions.get(id);
  if (!a) return;
  if (a.kind === "pair" && room.peers.has(a.partner)) {
    const other = room.actions.get(a.partner);
    if (other) commitAction(room, a.partner, {}, other.pos, other.yaw);
  }
  let pos = a.exit || a.pos;
  let yaw = a.yaw;
  if (a.kind === "ride") {
    const d = room.peers.get(a.driver);
    if (d) {
      if (!forced && Math.abs(d.sample[15]) > BOARD_SPEED) {
        const rider = room.peers.get(id);
        if (rider) sendJson(rider.ws, { type: "social_hint", text: "Wait for the car to stop" });
        return;
      }
      const side = a.index % 2 === 1 ? 1.85 : -1.85;
      const sin = Math.sin(d.sample[14]), cos = Math.cos(d.sample[14]);
      pos = [d.sample[12] + cos * side, 0, d.sample[13] - sin * side];
      yaw = d.sample[14];
    }
  }
  commitAction(room, id, {}, pos, a.from_yaw ?? yaw);
}

function unloadRiders(room, driverId) {
  for (const [id, a] of Array.from(room.actions.entries())) {
    if (a.kind === "ride" && a.driver === driverId) releaseAction(room, id, true);
  }
}

function leaveGroup(room, id, broadcast = true) {
  const gid = room.memberGroup.get(id);
  if (!gid) return;
  room.memberGroup.delete(id);
  const g = room.groups.get(gid);
  if (g) {
    g.members = g.members.filter((m) => m !== id);
    delete g.muted[id];
    if (g.members.length === 0) room.groups.delete(gid);
    else if (g.owner === id) {
      g.owner = g.members[0];
      const next = room.peers.get(g.owner);
      if (next) sendJson(next.ws, { type: "voice_hint", text: `You are now the host of ${g.name}` });
    }
  }
  if (broadcast) broadcastGroups(room);
}

function removePeer(room, id) {
  const leaving = room.peers.get(id);
  if (!leaving) return;
  unloadRiders(room, id);
  releaseDriverVehicles(room, id);
  if (room.actions.has(id)) releaseAction(room, id, true);
  const inv = room.invitations.get(id);
  if (inv) {
    for (const pid of [inv.sender, inv.target]) {
      room.invitations.delete(pid);
      const pp = room.peers.get(pid);
      if (pp) sendJson(pp.ws, { type: "social_prompt", info: {} });
    }
  }
  leaveGroup(room, id, true);
  room.peerStates.delete(id);
  room.voiceInvites.delete(id);
  room.revisions.delete(id);
  room.peers.delete(id);
  logEvent(`Leave: ${leaving.nick} from ${room.title} (${room.peers.size} left)`);
  if (room.hostId === id) {
    const first = room.peers.keys().next();
    room.hostId = first.done ? 0 : first.value;
  }
  if (room.peers.size === 0) {
    rooms.delete(room.key);
  } else {
    broadcastRoster(room);
  }
}

const AOI_DIST_SQ = 110 * 110;
const WS_BACKPRESSURE_MAX = 8192;
const TX_FLOATS = new Float32Array(150 * STATE_WIDTH);
const TMP_SAMPLE = new Float32Array(STATE_WIDTH);

// Match the local host limits at Club Nova, including a jump on its upper terraces.
function inClub(x, z) {
  return x >= 147.5 && x < 197.5 && z >= 3.5 && z < 68.5;
}

function validateSample(buf) {
  if (buf.byteLength !== (STATE_WIDTH + 1) * 4) return null;
  for (let i = 0; i < STATE_WIDTH; i++) {
    const v = buf.readFloatLE(i * 4);
    if (!Number.isFinite(v)) return null;
    TMP_SAMPLE[i] = v;
  }
  const rev = buf.readInt32LE(STATE_WIDTH * 4);
  if (Math.abs(TMP_SAMPLE[2]) > MAP_LIMIT || Math.abs(TMP_SAMPLE[4]) > MAP_LIMIT) return null;
  if (Math.abs(TMP_SAMPLE[12]) > MAP_LIMIT || Math.abs(TMP_SAMPLE[13]) > MAP_LIMIT) return null;
  const maxHeight = inClub(TMP_SAMPLE[2], TMP_SAMPLE[4]) ? 8.0 : 6.0;
  if (TMP_SAMPLE[3] < -0.5 || TMP_SAMPLE[3] > maxHeight || Math.abs(TMP_SAMPLE[15]) > 35.0) return null;
  return { arr: TMP_SAMPLE, rev };
}

function handleVoiceState(room, id, msg) {
  const gid = room.memberGroup.get(id);
  const g = gid ? room.groups.get(gid) : null;
  const forcedMute = Boolean(g && g.muted[id]);
  const opted = Boolean(msg.opted);
  const muted = Boolean(msg.muted) || forcedMute;
  const speaking = opted && Boolean(msg.speaking) && !muted;
  room.peerStates.set(id, { opted, muted, speaking });
  broadcastJson(room, { type: "voice_state", id, opted, muted, speaking });
}

function handleVoiceCmd(room, id, msg) {
  const p = room.peers.get(id);
  if (!p) return;
  const cmd = String(msg.cmd || "");
  const arg = String(msg.arg || "");
  const target = Number(msg.target || 0);
  if (cmd === "create") {
    leaveGroup(room, id, false);
    const title = sanitizePrivacy(clean(arg, 24)) || `${p.nick}'s Party`;
    const gid = room.nextGroupId++;
    const code = makeCode(room);
    room.groups.set(gid, { id: gid, name: title, code, owner: id, members: [id], muted: {} });
    room.memberGroup.set(id, gid);
    broadcastGroups(room);
    sendJson(p.ws, { type: "voice_hint", text: `Created ${title} · Code ${code}` });
  } else if (cmd === "join") {
    const code = arg.trim().toUpperCase().replace("INTROPIA://PARTY/", "");
    let found = 0;
    for (const [gid, g] of room.groups) if (g.code === code) { found = gid; break; }
    if (!found) return sendJson(p.ws, { type: "voice_hint", text: "No party found for that code" });
    leaveGroup(room, id, false);
    room.groups.get(found).members.push(id);
    room.memberGroup.set(id, found);
    broadcastGroups(room);
    sendJson(p.ws, { type: "voice_hint", text: `Joined ${room.groups.get(found).name}` });
  } else if (cmd === "rename") {
    const gid = room.memberGroup.get(id);
    const g = gid ? room.groups.get(gid) : null;
    if (!g || g.owner !== id) return sendJson(p.ws, { type: "voice_hint", text: "Only the party host can rename" });
    const title = sanitizePrivacy(clean(arg, 24));
    if (!title) return;
    g.name = title;
    broadcastGroups(room);
  } else if (cmd === "regen") {
    const gid = room.memberGroup.get(id);
    const g = gid ? room.groups.get(gid) : null;
    if (!g || g.owner !== id) return sendJson(p.ws, { type: "voice_hint", text: "Only the party host can change the code" });
    g.code = makeCode(room);
    broadcastGroups(room);
    sendJson(p.ws, { type: "voice_hint", text: `New invite code: ${g.code}` });
  } else if (cmd === "invite") {
    const gid = room.memberGroup.get(id);
    const g = gid ? room.groups.get(gid) : null;
    const tp = room.peers.get(target);
    if (!g || !tp || target === id) return;
    const info = { group_id: gid, name: g.name, from: p.nick, expires: Date.now() + 15000 };
    room.voiceInvites.set(target, info);
    sendJson(tp.ws, { type: "voice_invite", info });
    sendJson(p.ws, { type: "voice_hint", text: `Invited ${tp.nick}` });
  } else if (cmd === "accept") {
    const info = room.voiceInvites.get(id);
    if (!info) return;
    room.voiceInvites.delete(id);
    const g = room.groups.get(info.group_id);
    if (!g || info.group_id !== Number(arg)) return;
    leaveGroup(room, id, false);
    g.members.push(id);
    room.memberGroup.set(id, g.id);
    broadcastGroups(room);
  } else if (cmd === "decline") {
    room.voiceInvites.delete(id);
  } else if (cmd === "mute") {
    const gid = room.memberGroup.get(id);
    const g = gid ? room.groups.get(gid) : null;
    if (!g || g.owner !== id || !g.members.includes(target) || target === id) return;
    const muted = arg === "1";
    if (muted) g.muted[target] = true; else delete g.muted[target];
    const ps = room.peerStates.get(target) || { opted: false, muted: false, speaking: false };
    handleVoiceState(room, target, { opted: ps.opted, muted: muted || ps.muted, speaking: muted ? false : ps.speaking });
    broadcastGroups(room);
  } else if (cmd === "mute_all") {
    const gid = room.memberGroup.get(id);
    const g = gid ? room.groups.get(gid) : null;
    if (!g || g.owner !== id) return;
    const muted = arg === "1";
    for (const mid of g.members) {
      if (mid === id) continue;
      if (muted) g.muted[mid] = true; else delete g.muted[mid];
      const ps = room.peerStates.get(mid) || { opted: false, muted: false, speaking: false };
      handleVoiceState(room, mid, { opted: ps.opted, muted: muted || ps.muted, speaking: muted ? false : ps.speaking });
    }
    broadcastGroups(room);
  } else if (cmd === "kick") {
    const gid = room.memberGroup.get(id);
    const g = gid ? room.groups.get(gid) : null;
    if (!g || g.owner !== id || !g.members.includes(target) || target === id) return;
    leaveGroup(room, target, true);
    const tp = room.peers.get(target);
    if (tp) sendJson(tp.ws, { type: "voice_hint", text: `Removed from ${g.name}` });
  } else if (cmd === "leave") {
    leaveGroup(room, id, true);
  }
}

function handleSocialCmd(room, id, msg) {
  const p = room.peers.get(id);
  if (!p) return;
  const now = Date.now();
  const cmd = String(msg.cmd || "");
  const index = Number(msg.index || 0);
  const target = Number(msg.target || 0);
  // Match the Godot rest timeline, keeping the seat reserved until standing.
  if (cmd === "lie" || cmd === "rise") {
    const a = room.actions.get(id);
    if (!a || a.end || !(a.kind === "seat" || (a.kind === "emote" && a.index === 5))) return;
    const next = { ...a };
    if (cmd === "lie") {
      if (a.kind !== "emote" || a.lie) return;
      next.lie = Math.max(now, a.start + 1250);
    } else {
      const roll = a.lie ? Math.max(0, Math.min(1100, now - a.lie)) : 0;
      next.end = now + Math.max(1, Math.min(now - a.start, a.kind === "seat" ? 1400 : 1250 + roll));
    }
    commitAction(room, id, next, a.pos, a.yaw);
    return;
  }
  if (cmd === "stop") {
    if (room.actions.has(id)) releaseAction(room, id);
    return;
  }
  if (cmd === "yes" || cmd === "no") {
    const inv = room.invitations.get(id);
    if (!inv || inv.ticket !== index) return;
    if (cmd === "no" || id !== inv.target) {
      for (const pid of [inv.sender, inv.target]) {
        room.invitations.delete(pid);
        const pp = room.peers.get(pid);
        if (pp) sendJson(pp.ws, { type: "social_prompt", info: {} });
      }
      return;
    }
    const sp = room.peers.get(inv.sender);
    if (!sp || room.actions.has(inv.sender) || room.actions.has(id)) return;
    const mid = [2, 3, 4].map(i => (sp.sample[i] + p.sample[i]) * 0.5);
    const dx = p.sample[2] - sp.sample[2], dz = p.sample[4] - sp.sample[4];
    const len = Math.hypot(dx, dz) || 1;
    const dir = [dx / len, dz / len];
    const half = PAIR_SPACING[inv.index] * 0.5;
    const start = now;
    const end = start + PAIR_MS[inv.index];
    for (const pid of [inv.sender, id]) {
      room.invitations.delete(pid);
      const pp = room.peers.get(pid);
      if (pp) sendJson(pp.ws, { type: "social_prompt", info: {} });
    }
    const posA = [mid[0] - dir[0] * half, mid[1], mid[2] - dir[1] * half];
    const posB = [mid[0] + dir[0] * half, mid[1], mid[2] + dir[1] * half];
    const yawA = Math.atan2(-dir[0], -dir[1]);
    const yawB = Math.atan2(dir[0], dir[1]);
    commitAction(room, inv.sender, { kind: "pair", index: inv.index, partner: id, lead: true, start, end, pos: posA, yaw: yawA }, posA, yawA);
    commitAction(room, id, { kind: "pair", index: inv.index, partner: inv.sender, lead: false, start, end, pos: posB, yaw: yawB }, posB, yawB);
    return;
  }
  if (now - p.lastCmd < 85 || room.actions.has(id)) return;
  p.lastCmd = now;
  const pos = [p.sample[2], p.sample[3], p.sample[4]];
  const yaw = p.sample[5];
  if (cmd === "emote" && index >= 0 && index < EMOTES.length) {
    const end = EMOTE_MS[index] ? now + EMOTE_MS[index] : 0;
    commitAction(room, id, { kind: "emote", index, start: now, end, pos, yaw }, pos, yaw);
  } else if (cmd === "seat" && Array.isArray(msg.pos) && msg.pos.length === 3) {
    for (const a of room.actions.values()) {
      if (a.kind === "seat" && a.index === index) return sendJson(p.ws, { type: "social_hint", text: "That seat is taken" });
    }
    const sp = [Number(msg.pos[0]) || 0, 0, Number(msg.pos[2]) || 0];
    if (inClub(sp[0], sp[2])) {
      // Select the floor from the last accepted position, independent of client seat height.
      sp[1] = pos[1] > 5.99 ? 6.94 : 0.64;
      if (Math.hypot(sp[0] - pos[0], sp[1] - pos[1], sp[2] - pos[2]) > 2.15) return;
    }
    const sy = Number(msg.yaw) || 0;
    commitAction(room, id, { kind: "seat", index, start: now, end: 0, pos: sp, yaw: sy, exit: pos, from_yaw: yaw }, sp, sy);
  } else if (cmd === "ride") {
    const d = room.peers.get(index);
    if (!d || index === id || !d.sample[11] || Math.abs(d.sample[15]) > BOARD_SPEED) return;
    let slot = 0;
    for (let s = 1; s < 4; s++) {
      let used = false;
      for (const a of room.actions.values()) if (a.kind === "ride" && a.driver === index && a.index === s) used = true;
      if (!used) { slot = s; break; }
    }
    if (!slot) return sendJson(p.ws, { type: "social_hint", text: "All four seats are taken" });
    const cp = [d.sample[12], 0, d.sample[13]];
    commitAction(room, id, { kind: "ride", driver: index, index: slot, start: now, end: 0, pos: cp, yaw: d.sample[14] }, cp, d.sample[14]);
  } else if (cmd === "pair") {
    const tp = room.peers.get(target);
    if (!tp || target === id || index < 0 || index >= PAIRS.length || dist3(p.sample, tp.sample) > REACH) return;
    if (room.invitations.has(id) || room.invitations.has(target)) return;
    const ticket = ++room.ticket;
    const info = { sender: id, target, index, expires: now + 10000, ticket };
    room.invitations.set(id, info);
    room.invitations.set(target, info);
    sendJson(p.ws, { type: "social_prompt", info });
    sendJson(tp.ws, { type: "social_prompt", info });
  }
}

const server = http.createServer((req, res) => {
  res.setHeader("Access-Control-Allow-Origin", "*");
  if (req.url === "/health") {
    let players = 0;
    for (const r of rooms.values()) players += r.peers.size;
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({
      ok: true,
      version: VERSION,
      uptime_s: Math.floor(process.uptime()),
      rooms: rooms.size,
      players,
      maxPlayersPerRoom: config.maxPlayersPerRoom,
      maxRooms: config.maxRooms,
      tickHz: Math.round(1000 / config.tickMs),
      locked: config.locked,
    }));
    return;
  }
  if (req.url === "/rooms") {
    const list = [];
    for (const r of rooms.values()) list.push({ title: r.title, players: r.peers.size, limit: config.maxPlayersPerRoom });
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ rooms: list }));
    return;
  }
  res.writeHead(200, { "Content-Type": "text/plain" });
  res.end("Intropia Dedicated Server online.\n");
});

const wss = new WebSocketServer({ server, perMessageDeflate: false, maxPayload: 32768 });

wss.on("connection", (ws, req) => {
  if (req.socket) {
    if (req.socket.setNoDelay) req.socket.setNoDelay(true);
    if (req.socket.setKeepAlive) req.socket.setKeepAlive(true, 15000);
  }
  let myRoom = null;
  let myId = 0;

  ws.on("message", (data, isBinary) => {
    rxBytes += data.byteLength || data.length || 0;
    rxPkts += 1;
    if (isBinary) {
      if (!myRoom || !myId) return;
      const peer = myRoom.peers.get(myId);
      if (!peer) return;
      const parsed = validateSample(data);
      if (!parsed) return;
      const rev = myRoom.revisions.get(myId) || 0;
      if (parsed.rev !== rev) return;
      const src = parsed.arr;
      if (src[0] !== peer.key || src[1] <= peer.sample[1]) return;
      const wasDriving = peer.sample[11] === 1;
      const dst = peer.sample;
      for (let i = 0; i < STATE_WIDTH; i++) dst[i] = src[i];
      if (myRoom.actions.has(myId)) {
        const a = myRoom.actions.get(myId);
        if (a.kind === "ride") {
          const d = myRoom.peers.get(a.driver);
          if (d) pinSample(dst, [d.sample[12], 0, d.sample[13]], d.sample[14]);
        } else {
          pinSample(dst, a.pos, a.yaw);
        }
      }
      if (wasDriving && dst[11] === 0) {
        unloadRiders(myRoom, myId);
        const cid = driverCarId(myRoom, myId);
        if (cid >= 0) {
          const cv = myRoom.vehicles[cid];
          releaseVehicle(myRoom, cid, cv.x, cv.z, cv.yaw);
        }
      } else if (dst[11] === 1) {
        const cid = driverCarId(myRoom, myId);
        if (cid >= 0) {
          myRoom.vehicles[cid].x = dst[12];
          myRoom.vehicles[cid].z = dst[13];
          myRoom.vehicles[cid].yaw = dst[14];
        }
      }
      return;
    }

    let msg;
    try { msg = JSON.parse(data.toString("utf8")); } catch { return; }
    if (!msg || typeof msg !== "object") return;

    if (msg.type === "join" && !myRoom) {
      if (config.locked) {
        return sendJson(ws, { type: "denied", reason: "Server is in maintenance mode." });
      }
      if (Number(msg.version) !== VERSION) {
        return sendJson(ws, { type: "denied", reason: "Different game version. Update your game." });
      }
      const rawNick = clean(msg.nick, 16);
      if (!rawNick) return sendJson(ws, { type: "denied", reason: "Invalid display name." });
      if (hasPrivateInfo(rawNick)) return sendJson(ws, { type: "denied", reason: "Display name cannot contain phone, email, or IP." });
      const look = msg.look;
      if (!validLook(look)) return sendJson(ws, { type: "denied", reason: "Invalid avatar selection." });
      const selected = msg.character ?? 0;
      if (![0, 1, 2].includes(selected)) {
        return sendJson(ws, { type: "denied", reason: "Invalid character." });
      }
      const character = selected === 1 && msg.model === 2 ? 2 : selected;
      const hairstyle = character === 0 ? (msg.hairstyle ?? 0) : 0;
      if (!Number.isInteger(hairstyle) || hairstyle < 0 || hairstyle >= 6) {
        return sendJson(ws, { type: "denied", reason: "Invalid hairstyle." });
      }
      const roomTitleCand = sanitizePrivacy(clean(msg.room || "Dublin", 26)) || "Dublin";
      const roomKeyCand = roomTitleCand.toLowerCase().replace(/[^a-z0-9_-]/g, "").slice(0, 24) || "dublin";
      if (!rooms.has(roomKeyCand) && rooms.size >= config.maxRooms) {
        return sendJson(ws, { type: "denied", reason: "Server room limit reached. Try an active room." });
      }
      const room = getOrCreateRoom(msg.room || "Dublin");
      if (room.peers.size >= config.maxPlayersPerRoom) {
        return sendJson(ws, { type: "denied", reason: `Room full. All ${config.maxPlayersPerRoom} places are taken.` });
      }
      const taken = new Set();
      const names = new Set();
      for (const p of room.peers.values()) { taken.add(p.slot); names.add(p.nick.toLowerCase()); }
      let slot = 0;
      while (taken.has(slot)) slot++;
      let nick = rawNick;
      const base = rawNick.slice(0, 12);
      let suffix = 2;
      while (names.has(nick.toLowerCase())) nick = `${base} #${suffix++}`;
      const id = globalPeerId++;
      const key = (++room.serial) * KEY_STRIDE + slot;
      const peer = {
        ws, nick, slot, look, character, hairstyle, key,
        sample: initialSample(slot, key),
        ping: 0, lastChat: 0, lastCmd: 0, lastReport: 0, born: Date.now(),
      };
      room.peers.set(id, peer);
      if (!room.hostId) room.hostId = id;
      myRoom = room;
      myId = id;
      logEvent(`Join: ${nick} -> ${room.title} (${room.peers.size}/${config.maxPlayersPerRoom})`);
      const actionsObj = {}; for (const [k, v] of room.actions) actionsObj[k] = v;
      const revsObj = {}; for (const [k, v] of room.revisions) revsObj[k] = v;
      const statesObj = {}; for (const [k, v] of room.peerStates) statesObj[k] = v;
      sendJson(ws, {
        type: "welcome",
        me: id,
        key,
        title: room.title,
        max_players: config.maxPlayersPerRoom,
        host_id: room.hostId,
        running: room.running,
        members: membersPayload(room),
        actions: actionsObj,
        revisions: revsObj,
        peer_states: statesObj,
        vehicles: room.vehicles,
        ...serializeGroups(room),
        now: Date.now(),
      });
      broadcastRoster(room);
      return;
    }

    if (!myRoom || !myId) return;
    const peer = myRoom.peers.get(myId);
    if (!peer) return;

    if (msg.type === "ping") {
      const rtt = Math.max(0, Math.min(2000, Number(msg.last_rtt || peer.ping || 0)));
      if (Number.isFinite(rtt)) peer.ping = Math.round(peer.ping ? peer.ping * 0.67 + rtt * 0.33 : rtt);
      sendJson(ws, { type: "pong", t: Number(msg.t || 0), pings: pingsPayload(myRoom), now: Date.now() });
    } else if (msg.type === "spawn") {
      if (Date.now() - peer.born < 800) return;
      unloadRiders(myRoom, myId);
      releaseDriverVehicles(myRoom, myId);
      if (myRoom.actions.has(myId)) releaseAction(myRoom, myId, true);
      peer.key = (++myRoom.serial) * KEY_STRIDE + peer.slot;
      peer.sample = initialSample(peer.slot, peer.key);
      broadcastRoster(myRoom);
    } else if (msg.type === "car_claim") {
      const cid = Number(msg.car_id);
      if (!Number.isInteger(cid) || cid < 0 || cid >= myRoom.vehicles.length) {
        return sendJson(ws, { type: "car_claim_res", car_id: cid, ok: false, reason: "Invalid vehicle" });
      }
      if (myRoom.actions.has(myId)) {
        return sendJson(ws, { type: "car_claim_res", car_id: cid, ok: false, reason: "Finish your current action first" });
      }
      const v = myRoom.vehicles[cid];
      if (v.driver !== 0 && v.driver !== myId) {
        return sendJson(ws, { type: "car_claim_res", car_id: cid, ok: false, reason: "Someone is already driving this Kamraz" });
      }
      const dist = Math.hypot(peer.sample[2] - v.x, peer.sample[4] - v.z);
      if (dist > 7.5) {
        return sendJson(ws, { type: "car_claim_res", car_id: cid, ok: false, reason: "Move closer to this Kamraz" });
      }
      const prev = driverCarId(myRoom, myId);
      if (prev >= 0 && prev !== cid) {
        releaseVehicle(myRoom, prev, myRoom.vehicles[prev].x, myRoom.vehicles[prev].z, myRoom.vehicles[prev].yaw);
      }
      v.driver = myId;
      peer.sample[12] = v.x; peer.sample[13] = v.z; peer.sample[14] = v.yaw;
      broadcastJson(myRoom, { type: "car_state", car_id: cid, ...v });
      sendJson(ws, { type: "car_claim_res", car_id: cid, ok: true, reason: "" });
    } else if (msg.type === "car_release") {
      const cid = Number(msg.car_id);
      if (!Number.isInteger(cid) || cid < 0 || cid >= myRoom.vehicles.length) return;
      const v = myRoom.vehicles[cid];
      if (v.driver !== myId) return;
      const x = Number(msg.x), z = Number(msg.z), yaw = Number(msg.yaw);
      const valid = Number.isFinite(x) && Number.isFinite(z) && Number.isFinite(yaw) && Math.hypot(x - v.x, z - v.z) <= 12.0;
      releaseVehicle(myRoom, cid, valid ? x : v.x, valid ? z : v.z, valid ? yaw : v.yaw);
    } else if (msg.type === "chat") {
      const now = Date.now();
      if (now - peer.lastChat < 550) return;
      const text = sanitizePrivacy(clean(msg.text, 96));
      if (!text) return;
      peer.lastChat = now;
      broadcastJson(myRoom, { type: "chat", id: myId, text });
    } else if (msg.type === "social") {
      handleSocialCmd(myRoom, myId, msg);
    } else if (msg.type === "voice_state") {
      handleVoiceState(myRoom, myId, msg);
    } else if (msg.type === "voice_cmd") {
      handleVoiceCmd(myRoom, myId, msg);
    } else if (msg.type === "report") {
      const now = Date.now();
      if (now - peer.lastReport < 3000) return sendJson(ws, { type: "safety_hint", text: "Please wait before sending another report" });
      const target = Number(msg.target || 0);
      const rIdx = Number(msg.reason || 0);
      const tp = myRoom.peers.get(target);
      if (!tp || target === myId || rIdx < 0 || rIdx >= REPORT_REASONS.length) return;
      peer.lastReport = now;
      const entry = {
        time: new Date().toISOString(),
        room: myRoom.title,
        reporter: peer.nick,
        target: tp.nick,
        reason: REPORT_REASONS[rIdx],
        note: sanitizePrivacy(clean(msg.note, 96)),
      };
      myRoom.reports.push(entry);
      if (myRoom.reports.length > 200) myRoom.reports.shift();
      allReports.unshift(entry);
      if (allReports.length > 200) allReports.pop();
      logEvent(`REPORT ${entry.room}: ${entry.target} — ${entry.reason} (by ${entry.reporter})`);
      sendJson(ws, { type: "safety_hint", text: "Report submitted" });
      const host = myRoom.peers.get(myRoom.hostId);
      if (host && myRoom.hostId !== myId) sendJson(host.ws, { type: "safety_hint", text: `Report: ${entry.target} — ${entry.reason}` });
    } else if (msg.type === "leave") {
      ws.close();
    }
  });

  ws.on("close", () => {
    if (myRoom && myId) removePeer(myRoom, myId);
  });
  ws.on("error", () => {
    if (myRoom && myId) removePeer(myRoom, myId);
  });
});

// Dynamic-rate low-latency binary state fan-out & expired action cleanup
let tickTimer = null;
function runTick() {
  const now = Date.now();
  for (const room of rooms.values()) {
    for (const [id, a] of Array.from(room.actions.entries())) {
      if (a.end && now >= a.end) releaseAction(room, id);
    }
    for (const [id, inv] of Array.from(room.invitations.entries())) {
      if (now >= inv.expires) {
        for (const pid of [inv.sender, inv.target]) {
          room.invitations.delete(pid);
          const pp = room.peers.get(pid);
          if (pp) sendJson(pp.ws, { type: "social_prompt", info: {} });
        }
      }
    }
    const count = room.peers.size;
    if (count < 2) continue;
    if (count <= 16) {
      let offset = 0;
      for (const p of room.peers.values()) {
        const s = p.sample;
        for (let i = 0; i < STATE_WIDTH; i++) TX_FLOATS[offset + i] = s[i];
        offset += STATE_WIDTH;
      }
      const bytes = offset * 4;
      const packet = Buffer.allocUnsafe(bytes);
      packet.set(new Uint8Array(TX_FLOATS.buffer, 0, bytes));
      for (const p of room.peers.values()) {
        if (p.ws.readyState === 1 && p.ws.bufferedAmount <= WS_BACKPRESSURE_MAX) {
          wsSend(p.ws, packet, { binary: true });
        }
      }
    } else {
      // AOI culling for large 17-150 player rooms: skip self and players > 110 m away.
      // Also emit a compact ~1 Hz radar update with all players for the minimap tracker.
      room.radarTick = (room.radarTick + 1) % 12;
      const sendRadar = room.radarTick === 0;
      const entries = Array.from(room.peers.entries());
      const radarPayload = sendRadar ? JSON.stringify({
        type: "radar",
        p: entries.map(([oid, op]) => {
          const os = op.sample;
          const drv = os[11] === 1;
          return [
            oid,
            Math.round((drv ? os[12] : os[2]) * 10) / 10,
            Math.round((drv ? os[13] : os[4]) * 10) / 10,
            Math.round((drv ? os[14] : os[5]) * 100) / 100,
            drv ? 1 : 0,
          ];
        }),
      }) : null;
      for (let a = 0; a < entries.length; a++) {
        const [id, p] = entries[a];
        if (p.ws.readyState !== 1 || p.ws.bufferedAmount > WS_BACKPRESSURE_MAX) continue;
        if (radarPayload) wsSend(p.ws, radarPayload);
        const px = p.sample[2], pz = p.sample[4];
        const act = room.actions.get(id);
        let offset = 0;
        for (let b = 0; b < entries.length; b++) {
          if (a === b) continue;
          const [oid, op] = entries[b];
          const os = op.sample;
          const dx = os[2] - px, dz = os[4] - pz;
          if (dx * dx + dz * dz <= AOI_DIST_SQ || (act && (act.driver === oid || act.partner === oid))) {
            for (let i = 0; i < STATE_WIDTH; i++) TX_FLOATS[offset + i] = os[i];
            offset += STATE_WIDTH;
            if (offset + STATE_WIDTH > TX_FLOATS.length) break;
          }
        }
        if (offset > 0) {
          const bytes = offset * 4;
          const packet = Buffer.allocUnsafe(bytes);
          packet.set(new Uint8Array(TX_FLOATS.buffer, 0, bytes));
          wsSend(p.ws, packet, { binary: true });
        }
      }
    }
  }
}

function startTickLoop() {
  if (tickTimer) clearInterval(tickTimer);
  tickTimer = setInterval(runTick, config.tickMs);
}
startTickLoop();

const dashboardCtx = {
  getSnapshot() {
    let players = 0;
    const roomList = [];
    for (const r of rooms.values()) {
      players += r.peers.size;
      const list = [];
      for (const [id, p] of r.peers) {
        list.push({ id, nick: p.nick, ping: p.ping, character: p.character });
      }
      roomList.push({ key: r.key, title: r.title, players: r.peers.size, groups: r.groups.size, list });
    }
    return {
      players,
      rooms: roomList,
      config: { ...config },
      reports: allReports.slice(0, 50),
      logs: eventLogs.slice(-60),
      rxBps, txBps, rxPps, txPps,
    };
  },
  updateConfig(body = {}) {
    if (body.maxPlayersPerRoom !== undefined) {
      const v = Math.floor(Number(body.maxPlayersPerRoom));
      if (Number.isFinite(v)) config.maxPlayersPerRoom = Math.max(2, Math.min(150, v));
    }
    if (body.maxRooms !== undefined) {
      const v = Math.floor(Number(body.maxRooms));
      if (Number.isFinite(v)) config.maxRooms = Math.max(1, Math.min(100, v));
    }
    if (body.tickMs !== undefined) {
      const v = Number(body.tickMs);
      if ([33, 50, 66, 100].includes(v) && v !== config.tickMs) {
        config.tickMs = v;
        startTickLoop();
      }
    }
    if (body.locked !== undefined) {
      config.locked = Boolean(body.locked);
    }
    logEvent(`Config updated: ${config.maxPlayersPerRoom}/room, ${config.maxRooms} rooms, ${Math.round(1000 / config.tickMs)} Hz, locked=${config.locked}`);
    return { ...config };
  },
  kickPlayer(roomKey, peerId) {
    const r = rooms.get(roomKey);
    if (!r) return false;
    const p = r.peers.get(peerId);
    if (!p) return false;
    logEvent(`Admin kicked ${p.nick} from ${r.title}`);
    sendJson(p.ws, { type: "safety_hint", text: "Removed by server admin." });
    try { p.ws.close(4001, "Kicked by admin"); } catch {}
    removePeer(r, peerId);
    return true;
  },
  closeRoom(roomKey) {
    const r = rooms.get(roomKey);
    if (!r) return false;
    logEvent(`Admin closed room ${r.title} (${r.peers.size} players)`);
    for (const [id, p] of Array.from(r.peers.entries())) {
      sendJson(p.ws, { type: "safety_hint", text: "Room closed by server admin." });
      try { p.ws.close(4002, "Room closed by admin"); } catch {}
      r.peers.delete(id);
    }
    rooms.delete(roomKey);
    return true;
  },
  announce(text) {
    const msg = sanitizePrivacy(clean(text, 160));
    if (!msg) return 0;
    let count = 0;
    for (const r of rooms.values()) {
      for (const p of r.peers.values()) {
        if (p.ws.readyState === 1) {
          sendJson(p.ws, { type: "safety_hint", text: `[SERVER] ${msg}` });
          count++;
        }
      }
    }
    logEvent(`Broadcast (${count}): ${msg}`);
    return count;
  },
  pruneRooms() {
    let n = 0;
    for (const [key, r] of Array.from(rooms.entries())) {
      if (r.peers.size === 0) {
        rooms.delete(key);
        n++;
      }
    }
    if (n) logEvent(`Pruned ${n} empty room(s)`);
    return n;
  },
  clearReports() {
    allReports.length = 0;
    for (const r of rooms.values()) r.reports = [];
    logEvent("Admin cleared reports");
  },
};

createDashboard(dashboardCtx);

server.listen(PORT, "0.0.0.0", () => {
  logEvent(`Intropia Dedicated Server v${VERSION} listening on :${PORT} (${config.maxPlayersPerRoom}/room x ${config.maxRooms} rooms, ${Math.round(1000 / config.tickMs)} Hz)`);
});
