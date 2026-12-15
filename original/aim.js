/*
 * aim.js — 8 Ball Pool 台面读取 + 几何瞄准 agent (Frida)
 *
 * 依据 gameplay_metadata.txt (5.7.3) 的运行时布局:
 *   GameManager.mTable(0x430) -> Table.mBalls(0x498) / mTableCollisionBounds(0x5d0)
 *   Ball._physicsProperties(0x20) -> position / velocity / radius / spin
 *   VisualCue: getAngleFromPoint: / setAimAngle: / setPower:
 *
 * 用法:
 *   frida -U -f com.miniclip.8ballpoolmult -l aim.js --no-pause
 *   控制台: aim.enable(true) / aim.disable() / aim.recon() / aim.aim() / aim.config.power
 */
'use strict';

var CONFIG = {
    enabled: false,
    snapOnRelease: true,     // 松手瞬间修正角度
    snapContinuous: false,   // 持续把角度吸到最优(会更"机械",容易被看出来)
    power: 0.62,             // 0..1,松手时写入的力量(取决于游戏 mPower 量程)
    setPowerOnRelease: false,
    cutLimit: 82,            // 超过此切角放弃
    intervalMs: 80
};

var OFF = {
    gm_table: 0x430,
    gm_visualCue: 0x500,
    gm_cueCtl: 0x518,
    t_balls: 0x498,
    t_pockets: 0x798,
    t_bounds: 0x5d0,
    t_origin: 0x618,
    b_phys: 0x20,
    b_class: 0xa8,
    b_state: 0xac,
    b_number: 0xb0,
    vc_power: 0x3f0
};

/* ---------- 低层工具 ---------- */
function ptrAdd(p, off) { return p.add(off); }
function readDouble(p, off) { return Memory.readDouble(ptrAdd(p, off)); }
function readU8(p, off) { return Memory.readU8(ptrAdd(p, off)); }
function readU32(p, off) { return Memory.readU32(ptrAdd(p, off)); }
function readS32(p, off) { return Memory.readS32(ptrAdd(p, off)); }
function objField(obj, off) {
    if (!obj) return null;
    var p = Memory.readPointer(ptrAdd(obj.handle, off));
    return p.isNull() ? null : new ObjC.Object(p);
}

var sendPtr = Module.getExportByName(null, 'objc_msgSend');
var selReg = new NativeFunction(Module.getExportByName(null, 'sel_registerName'),
    'pointer', ['pointer']);
var _selCache = {};
function sel(name) {
    if (!_selCache[name]) _selCache[name] = selReg(Memory.allocUtf8String(name));
    return _selCache[name];
}

/* struct 参数/返回必须走 C 编译桩,否则拿不到 d0/d1 之外的结果 */
var C_SRC = [
    'typedef struct { double x, y; } vec2;',
    'double call_d_dd(void *send, void *self, void *s, double a, double b) {',
    '  return ((double(*)(void*,void*,double,double))send)(self, s, a, b);',
    '}',
    'void call_v_d(void *send, void *self, void *s, double a) {',
    '  ((void(*)(void*,void*,double))send)(self, s, a);',
    '}',
    'void get_pocket(double *out, void *send, void *self, void *s, unsigned long long i) {',
    '  vec2 p = ((vec2(*)(void*,void*,unsigned long long))send)(self, s, i);',
    '  out[0] = p.x; out[1] = p.y;',
    '}'
].join('\n');

var cm = null, f_dd = null, f_vd = null, f_pocket = null;
try {
    cm = new CModule(C_SRC, { objc_msgSend: sendPtr });
    f_dd = new NativeFunction(cm.call_d_dd, 'double',
        ['pointer', 'pointer', 'pointer', 'double', 'double']);
    f_vd = new NativeFunction(cm.call_v_d, 'void', ['pointer', 'pointer', 'pointer', 'double']);
    f_pocket = new NativeFunction(cm.get_pocket, 'void',
        ['pointer', 'pointer', 'pointer', 'pointer', 'uint64']);
} catch (e) {
    console.log('[aim] CModule 不可用,回退到纯 double 调用: ' + e);
    f_dd = new NativeFunction(sendPtr, 'double',
        ['pointer', 'pointer', 'double', 'double']);
    f_vd = new NativeFunction(sendPtr, 'void', ['pointer', 'pointer', 'double']);
}

/* ---------- 游戏对象定位 ---------- */
function findGameManager() {
    try {
        var arr = ObjC.chooseSync(ObjC.classes.GameManager);
        if (arr && arr.length) return arr[arr.length - 1];
    } catch (e) { }
    return null;
}

function tableOf(gm) { return gm ? objField(gm, OFF.gm_table) : null; }
function cueOf(gm) { return gm ? objField(gm, OFF.gm_visualCue) : null; }

/* ---------- 台面读取 ---------- */
function boundsOf(table) {
    var b = ptrAdd(table.handle, OFF.t_bounds);
    return { x0: readDouble(b, 0), y0: readDouble(b, 8), x1: readDouble(b, 16), y1: readDouble(b, 16 + 8) };
}

function ballsOf(table) {
    var arr = objField(table, OFF.t_balls);
    var out = [], i, n = 0;
    if (!arr) return out;
    n = arr.count();
    for (i = 0; i < n; i++) {
        var b = arr.objectAtIndex_(i);
        var phys = ptrAdd(b.handle, OFF.b_phys);
        var onTable = 1;
        try { onTable = b.onTable() ? 1 : 0; } catch (e) { onTable = readS32(b.handle, OFF.b_state) === 0 ? 1 : 0; }
        out.push({
            handle: b,
            number: readU32(b.handle, OFF.b_number),
            classification: readS32(b.handle, OFF.b_class),
            on_table: onTable,
            x: readDouble(phys, 0),
            y: readDouble(phys, 8),
            radius: readDouble(phys, 0x20)
        });
    }
    return out;
}

function pocketsOf(table) {
    var arr = objField(table, OFF.t_pockets);
    var out = [], i, n = 0, buf;
    if (f_pocket && arr) {
        n = arr.count();
        buf = Memory.alloc(16);
        for (i = 0; i < n; i++) {
            f_pocket(buf, sendPtr, table.handle, sel('getPositionForPocket:'), i);
            out.push({ x: Memory.readDouble(buf), y: Memory.readDouble(buf.add(8)) });
        }
        return out;
    }
    /* 回退:按碰撞边界推 6 个袋口 */
    var bb = boundsOf(table);
    var cx = (bb.x0 + bb.x1) / 2;
    return [
        { x: bb.x0, y: bb.y0 }, { x: cx, y: bb.y0 }, { x: bb.x1, y: bb.y0 },
        { x: bb.x0, y: bb.y1 }, { x: cx, y: bb.y1 }, { x: bb.x1, y: bb.y1 }
    ];
}

/* ---------- 几何(与 aim_core.c 等价) ---------- */
function segPointDist2(p, q, c) {
    var vx = q.x - p.x, vy = q.y - p.y, wx = c.x - p.x, wy = c.y - p.y;
    var vv = vx * vx + vy * vy, t = 0;
    if (vv > 1e-9) {
        t = (wx * vx + wy * vy) / vv;
        if (t < 0) t = 0; if (t > 1) t = 1;
    }
    var dx = c.x - (p.x + t * vx), dy = c.y - (p.y + t * vy);
    return dx * dx + dy * dy;
}

function blocked(p, q, balls, skipA, skipB) {
    for (var i = 0; i < balls.length; i++) {
        var b = balls[i];
        if (!b.on_table || i === skipA || i === skipB) continue;
        var r = b.radius + b.radius;
        if (segPointDist2(p, q, b) < r * r * 0.94) return true;
    }
    return false;
}

function bestAim(cue, balls, pockets) {
    var best = null, R = cue.radius > 1e-6 ? cue.radius : 1;
    for (var i = 0; i < balls.length; i++) {
        var b = balls[i];
        if (!b.on_table || b.number === 0) continue;
        for (var p = 0; p < pockets.length; p++) {
            var dx = pockets[p].x - b.x, dy = pockets[p].y - b.y;
            var dl = Math.hypot(dx, dy);
            if (dl < 1e-9) continue;
            var ux = dx / dl, uy = dy / dl;
            var gx = b.x - ux * 2 * R, gy = b.y - uy * 2 * R;
            var ax = gx - cue.x, ay = gy - cue.y;
            var al = Math.hypot(ax, ay);
            if (al < 1e-9) continue;
            if (blocked(cue, { x: gx, y: gy }, balls, -1, i)) continue;
            var dot = (ax / al) * ux + (ay / al) * uy;
            if (dot > 1) dot = 1; if (dot < -1) dot = -1;
            var cut = Math.acos(dot) * 180 / Math.PI;
            if (cut > CONFIG.cutLimit) continue;
            var score = cut + al / 900 + dl / 2600;
            if (!best || score < best.score) {
                best = {
                    target: b.number, pocket: p, ghost: { x: gx, y: gy },
                    dir: { x: ax / al, y: ay / al }, cut: cut, travel: al, score: score
                };
            }
        }
    }
    return best;
}

/* ---------- 写入瞄准 ---------- */
function applyAim(vc, shot) {
    if (!vc || !shot) return false;
    var ang;
    if (f_dd) {
        /* 让游戏自己把"幽灵球坐标"换算成它内部的 aimAngle 单位 */
        ang = f_dd(sendPtr, vc.handle, sel('getAngleFromPoint:'), shot.ghost.x, shot.ghost.y);
    } else return false;
    if (!isFinite(ang)) return false;
    f_vd(sendPtr, vc.handle, sel('setAimAngle:'), ang);
    if (CONFIG.setPowerOnRelease && f_vd) {
        f_vd(sendPtr, vc.handle, sel('setPower:'), CONFIG.power);
    }
    return true;
}

/* ---------- 主循环 / hooks ---------- */
var gm = null, lastShot = null, timer = null;

function tick() {
    if (!CONFIG.enabled) return;
    if (!gm || !(gm.handle instanceof NativePointer)) gm = findGameManager();
    if (!gm) return;
    var table = tableOf(gm);
    var vc = cueOf(gm);
    if (!table || !vc) return;

    var balls = ballsOf(table);
    var cueBall = null;
    try { cueBall = table.getCueBall(); } catch (e) { }
    if (!cueBall) return;
    var phys = ptrAdd(cueBall.handle, OFF.b_phys);
    var cue = { x: readDouble(phys, 0), y: readDouble(phys, 8), radius: readDouble(phys, 0x20) };

    var pockets = pocketsOf(table);
    var shot = bestAim(cue, balls, pockets);
    lastShot = shot;
    if (!shot) return;

    var aiming = false;
    try { aiming = vc.inputStart() ? true : false; } catch (e) { }
    if (CONFIG.snapContinuous && aiming) applyAim(vc, shot);
}

function installHooks() {
    var cls = ObjC.classes.VisualCue;
    if (!cls) { console.log('[aim] 未找到 VisualCue 类'); return; }
    var m = cls['- touchesEnded:withEvent:'];
    if (!m) { console.log('[aim] touchesEnded: 不存在'); return; }
    Interceptor.attach(m.implementation, {
        onEnter: function (args) {
            if (!CONFIG.enabled || !CONFIG.snapOnRelease) return;
            try {
                var vc = new ObjC.Object(args[0]);
                if (lastShot) applyAim(vc, lastShot);
            } catch (e) { console.log('[aim] hook err: ' + e); }
        }
    });
    console.log('[aim] hook 已挂载: -[VisualCue touchesEnded:withEvent:]');
}

rpc.exports = {
    recon: function () {
        gm = findGameManager();
        if (!gm) return { error: 'GameManager 未找到(是否已在牌局中?)' };
        var table = tableOf(gm);
        if (!table) return { error: 'mTable 为空' };
        var balls = ballsOf(table);
        return {
            bounds: boundsOf(table),
            pockets: pocketsOf(table),
            balls: balls.map(function (b) {
                return { n: b.number, cls: b.classification, onTable: b.on_table, x: b.x, y: b.y, r: b.radius };
            })
        };
    },
    aim: function () {
        CONFIG.enabled = true;
        tick();
        return lastShot;
    },
    enable: function (v) { CONFIG.enabled = !!v; return CONFIG.enabled; },
    setConfig: function (patch) {
        for (var k in patch) CONFIG[k] = patch[k];
        return CONFIG;
    }
};

if (ObjC.available) {
    installHooks();
    timer = setInterval(tick, CONFIG.intervalMs);
    console.log('[aim] 已加载。先运行 aim.enable(true),再看 aim.recon()');
} else {
    console.log('[aim] 当前进程没有 ObjC 运行时');
                }
