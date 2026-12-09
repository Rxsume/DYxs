// qx_lucky_task.js — Quantumult X cron 脚本：饿了么幸运星任务，直接在手机上跑
//
// 用法：配合 qx_lucky_capture.js 使用。先打开一次淘宝/饿了么 App 里的闪购幸运星
// 活动页（或支付宝饿了么小程序），让抓取脚本把新鲜票据存进 QX 本地 $prefs，
// 再由 QX 定时（0:10 / 9:10 / 18:10）跑本脚本。
//
// 流程：读本地票据 → 验新鲜度（过期就通知并直接结束，不发业务请求）
//   → homepage（取任务集合 id、签到信息、余额；无 _m_h5_tk 时顺带申领）
//   → 签到（今日已签则跳过）→ querytask 列任务
//   → 只对「无需回调 token 的 THIRD 任务」做 receivetask 接取
//   → 等 5 秒重查一次 → 对已完成（FINISH）的阶段做 receiveprize，单轮领奖封顶 3 个
//   → 末尾重拉首页取余额，$notify 汇总。
// 撞 FAIL_SYS_USER_VALIDATE / FAIL_BIZ_USER_RISK / 登录失效 / 405 / 417 立即停手，
// 不连环重试。PAGEVIEW、ORDER、P2P/邀请、需回调 token 的任务一律不做。
//
// 限制（先说明白）：这是首次验证版，未在真机 QX 上跑过，能不能过 VALIDATE 未知——
// QX 的请求仍是独立客户端，只是同手机、同 IP、同 Cookie、加新鲜票据；
// QX cron 依赖 iOS 后台刷新，锁屏时不一定准点跑；票据短命（x5sec 约 30 分钟）；
// 405 行为额度是服务端的，换 QX 也绕不过。
// 日志与通知只含 ret 码与计数，不含任何凭据值。

// ================= 可改配置 =================
var CFG = {
  lat: 31.2304,            // 纬度：改成你所在地的实际纬度（不要填 0）
  lng: 121.4737,            // 经度：改成你所在地的实际经度
  claimCap: 3,              // 单轮领奖封顶 3 个阶段
  maxTake: 5,               // 单轮最多接取 5 个任务
  x5secMaxAgeMin: 25,       // Cookie 里有 x5sec 时，抓取超过 25 分钟视为过期
  wuaMaxAgeMin: 20,         // x-mini-wua 超过 20 分钟视为过期
  cookieMaxAgeMin: 60,      // Cookie 里无 x5sec 时，抓取超过 60 分钟视为过期
  xecMaxAgeMin: 10,         // x-ele-check / bx_et 超过 10 分钟不复用（只用新鲜的）
  spPageId: "",             // 支付宝通道用：填你的 spPageId（不知道就留空，会自动省略）
  instance: "INNER",        // 支付宝通道 instance，默认 INNER
};

// ================= 常量（对照 engage-hub 1.5.0 页面 JS 与 HAR 地面实况） =================
var APP_KEY = "12574478";
var TTID = "H5@Web_iphone_1.5.0";       // 活动页当前 ttid（HAR query）
var JSV = "2.7.2";                       // lib-mtop 版本（HAR query）
var PAGE_VERSION = "1.5.0";
var GATEWAY = "https://waimai-guide.ele.me/h5/";
var BIZ_SCENE = "interact_center";
var ACCOUNT_PLAN = "HAVANA_COMMON";
var ALIPAY_TTID = "2021005151656223@alipay_iphone_10.13.0";
var ALIPAY_JSV = "2.4.12";
var ASAC = {
  SIGNIN: "alsc3Lhy681SA5TT4iHgL3",
  PRIZE: "alscadOjfleDPawx9zVoT0",
};
var API = {
  homepage: "mtop.alsc.interact.et.interact.center.homepage",
  querytask: "mtop.ele.biz.growth.task.core.querytask",
  receivetask: "mtop.ele.biz.growth.task.core.receivetask",
  receiveprize: "mtop.ele.biz.growth.task.core.receiveprize",
  signin: "mtop.alsc.interact.playapp.signin.component.signinandreceive",
  recordsignin: "mtop.alsc.interact.playapp.signin.component.recordsignin",
};
var CPN_CODES = [
  "PLAY_NOTICE_CPN", "INTERACT_RESOURCE_CPN", "MORE_MENU_CPN",
  "STAR_MSG_CONTENT_CPN", "PLAY_RESOURCE_CPN", "INTERACT_CENTER_SKIN_COMPONENT",
  "INTERACT_CENTER_BUBBLE", "INTERACT_CENTER_LOTTERY", "INTERACT_CENTER_DRAW_BUBBLE",
  "INTERACT_CENTER_CDP_CONFIG", "INTERACT_CENTER_MODAL_TASK",
];
var DEFAULT_UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1";
var DEFAULT_REFERER = "https://tb.ele.me/app/TBTakeout/engage-hub/home";
var ALIPAY_UA = "AlipayClient/12.12.60.6000";
var ALIPAY_REFERER = "https://2021005151656223.hybrid.alipay-eco.com/";
var ALIPAY_ELE_UA = "channel/mini_app subChannel/miniapp.alipay subSubChannel/miniapp.alipay.et";
var P = "elm_qx_";   // $prefs 键前缀（与抓取脚本一致）

// ================= MD5（纯 JS，无依赖；K 表按 RFC 1321 由 sin 现算） =================
var MD5_S = [7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
             5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
             4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
             6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21];
function md5K(i) { return Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296); }
function rotl(x, c) { return (x << c) | (x >>> (32 - c)); }

function md5Bytes(bytes) {
  var bitLen = bytes.length * 8;
  bytes.push(0x80);
  while (bytes.length % 64 !== 56) bytes.push(0);
  for (var i = 0; i < 8; i++) bytes.push((bitLen / Math.pow(2, i * 8)) & 0xFF);
  var a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
  for (var off = 0; off < bytes.length; off += 64) {
    var M = [];
    for (var j = 0; j < 16; j++) {
      M[j] = bytes[off + j * 4] | (bytes[off + j * 4 + 1] << 8) |
             (bytes[off + j * 4 + 2] << 16) | (bytes[off + j * 4 + 3] << 24);
    }
    var a = a0, b = b0, c = c0, d = d0;
    for (var k = 0; k < 64; k++) {
      var f, g;
      if (k < 16) { f = (b & c) | (~b & d); g = k; }
      else if (k < 32) { f = (d & b) | (~d & c); g = (5 * k + 1) % 16; }
      else if (k < 48) { f = b ^ c ^ d; g = (3 * k + 5) % 16; }
      else { f = c ^ (b | ~d); g = (7 * k) % 16; }
      var tmp = (a + f + md5K(k) + M[g]) | 0;
      tmp = rotl(tmp, MD5_S[k]);
      var na = d, nd = c, nc = b, nb = (b + tmp) | 0;
      a = na; b = nb; c = nc; d = nd;
    }
    a0 = (a0 + a) | 0; b0 = (b0 + b) | 0; c0 = (c0 + c) | 0; d0 = (d0 + d) | 0;
  }
  function hexWord(w) {
    var s = "";
    for (var i = 0; i < 4; i++) {
      var byte = (w >>> (i * 8)) & 0xFF;
      s += "0123456789abcdef"[byte >> 4] + "0123456789abcdef"[byte & 15];
    }
    return s;
  }
  return hexWord(a0) + hexWord(b0) + hexWord(c0) + hexWord(d0);
}

function md5(s) {
  var utf8 = unescape(encodeURIComponent(s || ""));
  var bytes = [];
  for (var i = 0; i < utf8.length; i++) bytes.push(utf8.charCodeAt(i) & 0xFF);
  return md5Bytes(bytes);
}

function buildSign(token, t, appKey, payload) {
  return md5((token || "") + "&" + t + "&" + appKey + "&" + payload);
}

// ================= 小工具 =================
function sleep(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
function fmt6(v) { return Number(v).toFixed(6); }
function locInfos(lng, lat) {
  return JSON.stringify([JSON.stringify({ lng: fmt6(lng), lat: fmt6(lat) })]);
}
function cookieGet(cookie, key) {
  var m = (cookie || "").match(new RegExp("(?:^|;\\s*)" + key + "=([^;]*)"));
  return m ? m[1] : "";
}
function tokenFromCookie(cookie) {
  var tk = cookieGet(cookie, "_m_h5_tk");
  return tk ? tk.split("_")[0] : "";
}
function hasX5sec(cookie) { return /(?:^|;\s*)x5sec=/.test(cookie || ""); }
function ageMin(ts) { return (Date.now() - Number(ts || 0)) / 60000; }
function log(msg) { console.log("[qx-task] " + msg); }

// ================= mtop 请求构造（纯函数；data 只放 POST body，query 里不放 data） =================
function buildMtopRequest(api, version, data, ctx) {
  var payload = JSON.stringify(data);
  var t = String(Date.now());
  var sign = buildSign(ctx.token || "", t, APP_KEY, payload);
  var query = {};
  var url;
  if (ctx.channel === "alipay") {
    query = {
      jsv: ALIPAY_JSV, appKey: APP_KEY, t: t, sign: sign, api: api, v: version,
      type: "originaljson", dataType: "json", method: "POST",
      ttid: ALIPAY_TTID, mpHost: "waimai-guide.ele.me", accountSite: "eleme",
      enableCookie: "true", "_bx-m": "0.0.15", timeout: "10000", prefetchTimeout: "10000",
    };
    url = GATEWAY + api + "/" + version + "/2.0/?" + encodeQuery(query);
  } else {
    query = {
      H5Request: "true", SV: "5.0", api: api, appKey: APP_KEY, dataType: "json",
      jsv: JSV, mainDomain: "ele.me", method: "POST", pageDomain: "ele.me",
      sign: sign, subDomain: "waimai-guide", syncCookieMode: "true", t: t,
      timeout: "20000", ttid: TTID, type: "originaljson", v: version,
    };
    if (ctx.bxet) query.bx_et = ctx.bxet;
    url = GATEWAY + api + "/" + version + "/5.0/?" + encodeQuery(query);
  }
  var headers = {
    "Content-Type": "application/x-www-form-urlencoded",
    "Accept": "application/json",
    "Accept-Language": "zh-CN,zh-Hans;q=0.9",
    "Cookie": ctx.cookie,
  };
  if (ctx.channel === "alipay") {
    headers["User-Agent"] = ctx.ua || ALIPAY_UA;
    headers["Referer"] = ctx.referer || ALIPAY_REFERER;
    headers["x-ele-ua"] = ALIPAY_ELE_UA;
    if (ctx.wua) headers["x-mini-wua"] = ctx.wua;
    if (ctx.janus) headers["mini-janus"] = ctx.janus;
    if (ctx.asac) headers["asac"] = ctx.asac;
  } else {
    headers["User-Agent"] = ctx.ua || DEFAULT_UA;
    headers["Referer"] = ctx.referer || DEFAULT_REFERER;
    headers["Origin"] = "https://tb.ele.me";
    if (ctx.xec) headers["x-ele-check"] = ctx.xec;
    if (ctx.asac) headers["asac"] = ctx.asac;
  }
  return { url: url, headers: headers, body: "data=" + encodeURIComponent(payload) };
}

function encodeQuery(obj) {
  var parts = [];
  for (var k in obj) {
    if (obj[k] === undefined || obj[k] === null || obj[k] === "") continue;
    parts.push(encodeURIComponent(k) + "=" + encodeURIComponent(String(obj[k])));
  }
  return parts.join("&");
}

// ret 分类：ok / validate / risk / expired / 405 / 417 / other
function classifyRet(ret0) {
  var s = ret0 || "";
  if (s.indexOf("FAIL_SYS_USER_VALIDATE") !== -1) return "validate";
  if (/FAIL_BIZ_USER_RISK|USER_RISK/.test(s)) return "risk";
  if (/SESSION_EXPIRED|USER_NOT_LOGIN|TOKEN_EXPIRED|TOKEN_EMPTY|ILLEGAL_ACCESS|NOT_LOGIN/.test(s)) return "expired";
  if (s.indexOf("405") === 0 || s.indexOf("::405") !== -1 || s.indexOf("405::") !== -1) return "405";
  if (s.indexOf("417") === 0 || s.indexOf("::417") !== -1 || s.indexOf("417::") !== -1) return "417";
  if (s.indexOf("BIZPARAM_MISSED") !== -1) return "ok";
  if (s.indexOf("SUCCESS") === 0) return "ok";
  return "other";
}

function parseRet(js) {
  if (!js || typeof js !== "object") return { ok: false, msg: "空响应", data: {} };
  var ret = js.ret;
  var ret0 = (ret instanceof Array && ret.length) ? String(ret[0]) : String(ret || "");
  var raw = js.data || {};
  var data = (raw && typeof raw === "object" && raw.data) ? raw.data : raw;
  return { ok: ret0.indexOf("SUCCESS") === 0, msg: ret0, data: data || {}, cls: classifyRet(ret0) };
}

// ================= 任务分类（与 Python 脚本 task_state / task_plan / reward_stage_index 同款） =================
function asDict(v) {
  if (v && typeof v === "object") return v;
  if (typeof v === "string") { try { var p = JSON.parse(v); return (p && typeof p === "object") ? p : {}; } catch (e) { return {}; } }
  return {};
}
function taskParts(task) {
  var action = asDict(task.actionConfig);
  return { action: action, value: asDict(action.actionValue) };
}
function actionTypeOf(task) {
  return String(taskParts(task).action.actionType || "").toUpperCase();
}
function taskTitle(task) {
  return String(task.missionName || task.showTitle || task.taskName || task.name ||
                task.missionDefId || task.missionId || "未知任务");
}
function rewardStageIndex(task) {
  var stages = task.missionStageDTOS || [];
  for (var i = 0; i < stages.length; i++) {
    var st = stages[i] || {};
    var sa = st.sourceAction || {};
    if (st.status === "FINISH" && st.rewardStatus !== "SUCCESS" &&
        sa.actionSubtype !== "NO_REWARD" &&
        sa.actionSubSubType !== "REWARD_SEND_AUTO" &&
        sa.actionSubSubType !== "NOTIFY_REACH_STAGE") return i;
  }
  return -1;
}
function taskState(task) {
  if (task.receiveType === "RECEIVE" && task.receiveStatus === "TORECEIVE") return "take";
  var stages = task.missionStageDTOS;
  if (stages instanceof Array && stages.length) {
    if (rewardStageIndex(task) >= 0) return "reward";
    var anyRunning = false, allFinish = true;
    for (var i = 0; i < stages.length; i++) {
      var s = stages[i] || {};
      if (s.status === "RUNNING") anyRunning = true;
      if (s.status !== "FINISH") allFinish = false;
    }
    if (anyRunning) return (asDict(task.extInfo).todayDone ? "cyclefinish" : "todo");
    if (allFinish) return "finish";
  }
  if (task.status === "FINISH") return "finish";
  return "unknown";
}
function taskCategory(task) {
  var kind = actionTypeOf(task);
  var title = taskTitle(task).replace(/\s+/g, "");
  if (kind === "ORDER" || kind === "PAY" || kind === "PURCHASE" ||
      /下单|实付|订单/.test(title)) return "order";
  if (kind === "P2P" || kind === "INVITE" || kind === "SHARE" ||
      /邀请|助力|好友/.test(title)) return "invite";
  return "other";
}
// 从任务跳转链接里取回调要的 token（反复解码 3 次，找 token= / flashSaleToken=）。
// 有 token = 需回调 token 的任务，本脚本不做。
function extractActionToken(task) {
  var ev = asDict(asDict(task.ext).extValue);
  var keys = ["missionActionUrl", "alipayActionLink", "elemeActionLink", "taobaoActionLink"];
  for (var i = 0; i < keys.length; i++) {
    var u = ev[keys[i]];
    if (!u) continue;
    u = String(u);
    for (var j = 0; j < 3; j++) {
      var u2 = u;
      try { u2 = decodeURIComponent(u); } catch (e) { break; }
      if (u2 === u) break;
      u = u2;
    }
    var m = u.match(/[?&](?:token|flashSaleToken)=([^&]+)/);
    if (m) return m[1];
  }
  return null;
}

// ================= 业务 data（页面 1.5.0 形态：经纬度均为 6 位小数字符串） =================
function commonData(channel) {
  var lng = fmt6(CFG.lng), lat = fmt6(CFG.lat);
  var d = {
    bizScene: BIZ_SCENE, accountPlan: ACCOUNT_PLAN,
    longitude: lng, latitude: lat, locationInfos: locInfos(CFG.lng, CFG.lat),
  };
  if (channel === "alipay") {
    if (CFG.spPageId) d.spPageId = CFG.spPageId;
    d.instance = CFG.instance;
  }
  return d;
}
function querytaskData(channel, collectionId) {
  if (channel === "alipay") {
    return {
      missionCollectionId: collectionId, bizScene: BIZ_SCENE, launchChannels: "[]",
      accountPlan: ACCOUNT_PLAN, longitude: fmt6(CFG.lng), latitude: fmt6(CFG.lat),
      locationInfos: locInfos(CFG.lng, CFG.lat),
      spPageId: CFG.spPageId || undefined, instance: CFG.instance,
    };
  }
  return {
    missionCollectionId: collectionId, bizScene: BIZ_SCENE, launchChannels: "[]",
    accountPlan: ACCOUNT_PLAN, longitude: fmt6(CFG.lng), latitude: fmt6(CFG.lat),
    locationInfos: locInfos(CFG.lng, CFG.lat),
  };
}

// ================= QX 发送层（只在 QX 环境调用） =================
function storeGet(key) { return $prefs.valueForKey(key) || ""; }
function storeSet(key, value) { $prefs.setValueForKey(value, key); }

// 从响应 Set-Cookie 里刷新 _m_h5_tk / x5sec 并写回本地存储（不打印值）
function updateStoredCookie(setCookie) {
  if (!setCookie) return;
  function pick(name) {
    var m = String(setCookie).match(new RegExp("(?:^|,\\s*)" + name + "=([^;,\\s]+)"));
    return m ? m[1] : "";
  }
  var x5sec = pick("x5sec"), tk = pick("_m_h5_tk"), tkEnc = pick("_m_h5_tk_enc");
  if (!x5sec && !tk && !tkEnc) return;
  var cookie = storeGet(P + "cookie");
  function merge(name, value) {
    var re = new RegExp("(^|;\\s*)" + name + "=[^;]*");
    cookie = re.test(cookie) ? cookie.replace(re, "$1" + name + "=" + value)
                             : cookie.replace(/;\s*$/, "") + "; " + name + "=" + value;
  }
  if (x5sec) { merge("x5sec", x5sec); log("x5sec refreshed len=" + x5sec.length); }
  if (tk) { merge("_m_h5_tk", tk); log("_m_h5_tk refreshed len=" + tk.length); }
  if (tkEnc) merge("_m_h5_tk_enc", tkEnc);
  storeSet(P + "cookie", cookie);
  storeSet(P + "cookie_ts", String(Date.now()));
}

function httpPost(req) {
  return $task.fetch({
    url: req.url, method: "POST", headers: req.headers, body: req.body, timeout: 15,
  }).then(function (resp) {
    var headers = resp.headers || {};
    var setCookie = headers["Set-Cookie"] || headers["set-cookie"] || "";
    return { status: resp.statusCode, body: resp.body || "", setCookie: setCookie };
  });
}

function StopError(reason) { this.reason = reason; this.isStop = true; }
StopError.prototype = Object.create(Error.prototype);

// 发一次 mtop：构造 → 发送 → 刷新 Cookie → 解析 ret；命中风控/行为限制即抛 StopError
async function mtop(api, version, data, ctx, asac) {
  var reqCtx = {
    channel: ctx.channel, token: ctx.token, cookie: ctx.cookie,
    ua: ctx.ua, referer: ctx.referer,
    xec: ctx.xec, bxet: ctx.bxet, wua: ctx.wua, janus: ctx.janus,
    asac: asac || "",
  };
  var req = buildMtopRequest(api, version, data, reqCtx);
  var resp;
  try {
    resp = await httpPost(req);
  } catch (e) {
    throw new Error("网络请求失败: " + (e && e.message ? e.message : e));
  }
  if (resp.setCookie) updateStoredCookie(resp.setCookie);
  var js = {};
  try { js = JSON.parse(resp.body); } catch (e) {
    throw new Error("响应非JSON status=" + resp.status);
  }
  var r = parseRet(js);
  log(api + " ret=" + r.msg.slice(0, 60) + " cls=" + r.cls);
  if (r.cls === "validate") throw new StopError("FAIL_SYS_USER_VALIDATE（需用户验证）");
  if (r.cls === "risk") throw new StopError("账号被平台限制（BIZ_RISK）");
  if (r.cls === "expired") throw new StopError("登录已失效（" + r.msg.slice(0, 40) + "）");
  if (r.cls === "405") throw new StopError("行为受限 405");
  if (r.cls === "417") throw new StopError("行为受限 417");
  return r;
}

// ================= 主流程 =================
async function main() {
  var summary = { signin: "未跑", take: 0, claimed: 0, balance: null, todayGain: null, stop: "" };
  var stopReason = "";
  try {
    // ---- 1. 读本地票据 + 验新鲜度 ----
    var cookie = storeGet(P + "cookie");
    var cookieTs = storeGet(P + "cookie_ts");
    var ua = storeGet(P + "ua");
    var referer = storeGet(P + "referer");
    var xec = storeGet(P + "x_ele_check"), xecTs = storeGet(P + "x_ele_check_ts");
    var bxet = storeGet(P + "bx_et"), bxetTs = storeGet(P + "bx_et_ts");
    var wua = storeGet(P + "wua"), wuaTs = storeGet(P + "wua_ts");
    var janus = storeGet(P + "janus"), janusTs = storeGet(P + "janus_ts");
    if (!cookie) {
      stopReason = "本地没有 Cookie：先打开一次淘宝/饿了么 App 里的幸运星活动页（或支付宝饿了么小程序），让抓取脚本存下新鲜值再跑";
      throw new StopError(stopReason);
    }
    var token = tokenFromCookie(cookie);
    var channel = "";
    if (token) channel = "h5";
    else if (wua && janus) channel = "alipay";
    else {
      stopReason = "Cookie 里没有 _m_h5_tk、也没有新鲜 wua：先打开一次 App 里的活动页刷新再跑";
      throw new StopError(stopReason);
    }
    if (channel === "h5") {
      if (hasX5sec(cookie)) {
        if (ageMin(cookieTs) > CFG.x5secMaxAgeMin) {
          stopReason = "x5sec 已过期（抓取超过 " + CFG.x5secMaxAgeMin + " 分钟）：打开 App 里的活动页刷新一下再跑";
          throw new StopError(stopReason);
        }
      } else if (ageMin(cookieTs) > CFG.cookieMaxAgeMin) {
        stopReason = "Cookie 抓取超过 " + CFG.cookieMaxAgeMin + " 分钟：打开 App 里的活动页刷新一下再跑";
        throw new StopError(stopReason);
      }
    } else {
      if (ageMin(wuaTs) > CFG.wuaMaxAgeMin || ageMin(janusTs) > CFG.wuaMaxAgeMin) {
        stopReason = "wua/janus 已过期（超过 " + CFG.wuaMaxAgeMin + " 分钟）：打开支付宝饿了么小程序刷新一下再跑";
        throw new StopError(stopReason);
      }
    }
    // x-ele-check / bx_et 只复用 10 分钟内的
    var freshXec = (xec && ageMin(xecTs) <= CFG.xecMaxAgeMin) ? xec : "";
    var freshBxet = (bxet && ageMin(bxetTs) <= CFG.xecMaxAgeMin) ? bxet : "";
    var ctx = {
      channel: channel, token: token, cookie: cookie, ua: ua, referer: referer,
      xec: freshXec, bxet: freshBxet, wua: wua, janus: janus,
    };
    log("channel=" + channel + " cookie_age_min=" + ageMin(cookieTs).toFixed(1));

    // ---- 2. homepage：取任务集合 id、签到信息、余额 ----
    var hp = await mtop(API.homepage, "1.0", {
      bizScene: BIZ_SCENE, version: PAGE_VERSION,
      cpnCodes: JSON.stringify(CPN_CODES),
      latitude: fmt6(CFG.lat), longitude: fmt6(CFG.lng),
    }, ctx);
    if (!hp.ok) throw new StopError("首页失败：" + hp.msg.slice(0, 60));
    // homepage 响应可能刷新 token，重新读本地 Cookie
    ctx.cookie = storeGet(P + "cookie") || ctx.cookie;
    ctx.token = tokenFromCookie(ctx.cookie) || ctx.token;
    var hpd = hp.data || {};
    var collectionId = "";
    try {
      var cpns = (((hpd.resource || {}).data || {}).INTERACT_RESOURCE_CPN) || [];
      collectionId = (cpns[0] || {}).missionCollectionId || "";
    } catch (e) { collectionId = ""; }
    collectionId = collectionId || "3112";
    var star = null;
    try {
      var prop = (((hpd.property || {}).data || {}).STAR || {}).amount;
      if (prop !== undefined && prop !== null && prop !== "") star = parseInt(prop, 10);
    } catch (e) { star = null; }
    summary.balance = star;
    log("homepage ok collection=" + collectionId + " balance=" + star);

    // ---- 3. 签到 ----
    var signInData = ((hpd.signIn || {}).data) || {};
    var dtos = signInData.signInQueryPrizeDTOS || [];
    var today = null;
    for (var i = 0; i < dtos.length; i++) { if (dtos[i] && dtos[i].today) { today = dtos[i]; break; } }
    today = today || {};
    var signedToday = !!today.signIn;
    var copyId = (((today.extInfo || {}).copyId) || ((signInData.extInfo || {}).copyId) || "");
    var strategy = signInData.signInRewardStrategy || "";
    var awards = (((today.extInfo || {}).stageAward) || []);
    var award = awards[0] || {};
    if (signedToday) {
      summary.signin = "今日已签";
      log("signin skipped: already signed today");
    } else {
      var siData = { bizScene: BIZ_SCENE, latitude: fmt6(CFG.lat), longitude: fmt6(CFG.lng) };
      if (copyId) siData.copyId = copyId;
      ["actCode", "sceneCode", "prizeMark", "signInDay"].forEach(function (k) {
        if (award[k] !== undefined && award[k] !== null && award[k] !== "") siData[k] = award[k];
      });
      var order = (strategy === "SIGNIN_AND_RECEIVE")
        ? [API.signin, API.recordsignin] : [API.recordsignin, API.signin];
      var siOk = false, siMsg = "";
      for (var s = 0; s < order.length; s++) {
        var sr = await mtop(order[s], "1.0", siData, ctx, ASAC.SIGNIN);
        siMsg = sr.msg;
        if (sr.ok) { siOk = true; break; }
        if (/已签到|REPEAT|ALREADY/i.test(sr.msg)) { siOk = true; siMsg = "今日已签"; break; }
      }
      if (siOk) {
        summary.signin = "已签（" + siMsg.slice(0, 30) + "）";
      } else {
        summary.signin = "失败：" + siMsg.slice(0, 40);
        log("signin failed: " + siMsg.slice(0, 60));
      }
      await sleep(800);
    }

    // ---- 4. querytask 列任务 ----
    var qr = await mtop(API.querytask, "1.0", querytaskData(channel, collectionId), ctx);
    if (!qr.ok) throw new StopError("查任务失败：" + qr.msg.slice(0, 60));
    var tasks = (qr.data && qr.data.mlist) || [];
    log("querytask ok tasks=" + tasks.length);

    // ---- 5. 接取：只做无需回调 token 的 THIRD（take 态） ----
    var took = 0;
    for (var t = 0; t < tasks.length && took < CFG.maxTake; t++) {
      var task = tasks[t] || {};
      if (actionTypeOf(task) !== "THIRD") continue;
      if (taskCategory(task) !== "other") continue;
      if (/累计/.test(taskTitle(task))) continue;
      if (taskState(task) !== "take") continue;
      if (extractActionToken(task)) { log("skip take (needs callback token): " + taskTitle(task).slice(0, 20)); continue; }
      var takeData = commonData(channel);
      takeData.missionCollectionId = task.missionCollectionId || task.missionCollectId || collectionId;
      takeData.missionId = task.missionDefId || task.missionId || "";
      takeData.missionXId = task.missionXId || "";
      var tr = await mtop(API.receivetask, "1.0", takeData, ctx);
      if (tr.ok) { took++; log("take ok: " + taskTitle(task).slice(0, 20)); }
      else { log("take fail: " + taskTitle(task).slice(0, 20) + " " + tr.msg.slice(0, 40)); }
      await sleep(800);
    }
    summary.take = took;

    // ---- 6. 等 5 秒重查，领已完成阶段（单轮封顶 3 个） ----
    if (took > 0) await sleep(5000);
    var claimed = 0;
    var qr2 = await mtop(API.querytask, "1.0", querytaskData(channel, collectionId), ctx);
    if (qr2.ok) {
      var tasks2 = (qr2.data && qr2.data.mlist) || [];
      for (var c = 0; c < tasks2.length && claimed < CFG.claimCap; c++) {
        var tk2 = tasks2[c] || {};
        if (actionTypeOf(tk2) !== "THIRD") continue;
        var idx = rewardStageIndex(tk2);
        if (idx < 0) continue;
        var stages = tk2.missionStageDTOS || [];
        var st = stages[idx] || {};
        var pzData = commonData(channel);
        pzData.missionCollectionId = tk2.missionCollectionId || tk2.missionCollectId || collectionId;
        pzData.missionId = tk2.missionId || tk2.missionDefId || "";
        pzData.missionXId = tk2.missionXId || "";
        pzData.extInfo = JSON.stringify({ triggerScene: "MISSION_LIST" });
        if (tk2.instanceId || tk2.id) pzData.instanceId = tk2.instanceId || tk2.id;
        pzData.count = st.stageCount || (idx + 1);
        if (st.stageSum !== undefined && st.stageSum !== null) pzData.sum = st.stageSum;
        if (channel === "alipay") { delete pzData.instanceId; delete pzData.sum; }
        var pr = await mtop(API.receiveprize, "1.0", pzData, ctx, ASAC.PRIZE);
        if (pr.ok) { claimed++; log("claim ok: " + taskTitle(tk2).slice(0, 20)); }
        else { log("claim fail: " + taskTitle(tk2).slice(0, 20) + " " + pr.msg.slice(0, 40)); }
        await sleep(800);
      }
    }
    summary.claimed = claimed;

    // ---- 7. 末尾重拉首页取余额 ----
    try {
      var hp2 = await mtop(API.homepage, "1.0", {
        bizScene: BIZ_SCENE, version: PAGE_VERSION,
        cpnCodes: JSON.stringify(CPN_CODES),
        latitude: fmt6(CFG.lat), longitude: fmt6(CFG.lng),
      }, ctx);
      if (hp2.ok) {
        var end = null;
        try {
          var p2 = (((hp2.data.property || {}).data || {}).STAR || {}).amount;
          if (p2 !== undefined && p2 !== null && p2 !== "") end = parseInt(p2, 10);
        } catch (e) { end = null; }
        if (end !== null) {
          summary.todayGain = (summary.balance !== null) ? (end - summary.balance) : null;
          summary.balance = end;
        }
      }
    } catch (e) { log("final homepage failed (ignored): " + String(e && e.message ? e.message : e).slice(0, 40)); }
  } catch (e) {
    if (e && e.isStop) {
      stopReason = e.reason;
      summary.stop = stopReason;
      log("STOP: " + stopReason);
    } else {
      stopReason = "异常：" + String(e && e.message ? e.message : e).slice(0, 60);
      summary.stop = stopReason;
      log("ERROR: " + stopReason);
    }
  }

  var sub = "余额 " + (summary.balance === null ? "未知" : summary.balance + " 星");
  if (summary.todayGain !== null && summary.todayGain !== undefined) sub += " · 本轮 +" + summary.todayGain;
  var msg = "签到：" + summary.signin + "；接取：" + summary.take + "；领奖：" + summary.claimed + " 份" +
            (summary.stop ? "；停止：" + summary.stop : "");
  log("done. " + sub + " | " + msg);
  if (typeof $notify !== "undefined") {
    $notify("饿了么幸运星", sub, msg);
  }
  if (typeof $done !== "undefined") $done();
}

// ================= 入口 =================
// 只在 QX 环境自动跑；node 下导出纯函数供离线测试（不自动跑 main）。
if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    md5: md5, buildSign: buildSign, buildMtopRequest: buildMtopRequest,
    classifyRet: classifyRet, parseRet: parseRet, taskState: taskState,
    rewardStageIndex: rewardStageIndex, extractActionToken: extractActionToken,
    actionTypeOf: actionTypeOf, commonData: commonData, querytaskData: querytaskData,
  };
}
if (typeof $task !== "undefined" && typeof $prefs !== "undefined") {
  main();
}
