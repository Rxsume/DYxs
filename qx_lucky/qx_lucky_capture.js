// qx_lucky_capture.js — Quantumult X rewrite 脚本：打开 App 自动抓新鲜票据，存本地
//
// 用途：饿了么幸运星任务跑在手机上（qx_lucky_task.js）时，请求要带新鲜票据：
//   - x5sec：滑块验证通过后才下发，有效期约 30 分钟（Max-Age 1745–1792 秒），离线算不出
//   - _m_h5_tk：mtop 签名 token，存在 Cookie 里，服务端会通过 Set-Cookie 刷新
//   - x-mini-wua / mini-janus：支付宝小程序每请求一个新值，旧值几十分钟过期，离线算不出
//   - x-ele-check / bx_et：页面会话的安全值，运行时生成，离线算不出
// 这个脚本在 App 发请求的那一刻把这些值抓下来，只存进 QX 本地 $prefs，
// 不改请求、不发任何东西给任何服务器（没有 $task.fetch，没有 POST）。
// 任务脚本（qx_lucky_task.js）定时运行时直接读本地存的值，票据过期就提示开 App 刷新。
//
// 规则（见 qx_config.txt）：
//   [rewrite_local]
//   ^https://(waimai-guide\.ele\.me|tb\.ele\.me)/.* url script-request-header <本文件 URL>
//   ^https://waimai-guide\.ele\.me/.* url script-response-header <本文件 URL>
// 同一个文件处理两种触发：$request 存在时是请求头抓取，$response 存在时是响应头抓取。
//
// 前提：QX 开启、MITM 开启（hostname 含 waimai-guide.ele.me、tb.ele.me）、
// 证书已安装并信任；打开过一次淘宝/饿了么 App 里的闪购幸运星活动页或支付宝饿了么小程序，
// 有请求发出才会触发抓取。
//
// 安全：只读不改；日志只记长度与时间，不打印任何值本身。

var PREFIX = "elm_qx_";

// ---------- 小工具 ----------
function getHeader(headers, name) {
  if (!headers) return "";
  var lower = name.toLowerCase();
  for (var k in headers) {
    if (k.toLowerCase() === lower) return headers[k] || "";
  }
  return "";
}

function storeIfChanged(key, value, tsKey) {
  if (!value) return false;
  var old = $prefs.valueForKey(key) || "";
  if (value === old) return false;
  $prefs.setValueForKey(value, key);
  if (tsKey) $prefs.setValueForKey(String(Date.now()), tsKey);
  return true;
}

function logLen(tag, value) {
  console.log("[qx-capture] " + tag + " len=" + (value || "").length);
}

// 从 URL query 里取单个参数（不解码值本身，只读 bx_et / ttid 这种短标识）
function queryParam(url, name) {
  var q = (url || "").split("?")[1] || "";
  var re = new RegExp("(?:^|&)" + name + "=([^&]*)");
  var m = q.match(re);
  return m ? decodeURIComponent(m[1]) : "";
}

// ---------- 请求头抓取 ----------
function captureRequest() {
  var headers = $request.headers || {};
  var url = $request.url || "";
  var changed = [];

  var cookie = getHeader(headers, "Cookie");
  var ua = getHeader(headers, "User-Agent");
  var referer = getHeader(headers, "Referer");
  var xec = getHeader(headers, "x-ele-check");
  var wua = getHeader(headers, "x-mini-wua");
  var janus = getHeader(headers, "mini-janus");
  var bxet = queryParam(url, "bx_et");
  var ttid = queryParam(url, "ttid");

  // 渠道判定：有 x-mini-wua 或 ttid 含 alipay → 支付宝小程序；否则 H5/淘宝页
  var channel = "";
  if (wua || ttid.indexOf("alipay") !== -1) channel = "alipay";
  else if (cookie || ttid.indexOf("H5@") !== -1) channel = "h5";

  if (cookie && storeIfChanged(PREFIX + "cookie", cookie, PREFIX + "cookie_ts")) {
    changed.push("cookie");
    logLen("cookie updated", cookie);
  }
  if (ua && storeIfChanged(PREFIX + "ua", ua, "")) { changed.push("ua"); }
  if (referer && storeIfChanged(PREFIX + "referer", referer, "")) { changed.push("referer"); }
  if (channel && storeIfChanged(PREFIX + "channel", channel, "")) { changed.push("channel"); }
  if (xec && storeIfChanged(PREFIX + "x_ele_check", xec, PREFIX + "x_ele_check_ts")) {
    changed.push("x-ele-check");
    logLen("x-ele-check updated", xec);
  }
  if (bxet && storeIfChanged(PREFIX + "bx_et", bxet, PREFIX + "bx_et_ts")) {
    changed.push("bx_et");
    logLen("bx_et updated", bxet);
  }
  if (wua && storeIfChanged(PREFIX + "wua", wua, PREFIX + "wua_ts")) {
    changed.push("x-mini-wua");
    logLen("x-mini-wua updated", wua);
  }
  if (janus && storeIfChanged(PREFIX + "janus", janus, PREFIX + "janus_ts")) {
    changed.push("mini-janus");
    logLen("mini-janus updated", janus);
  }

  if (changed.length > 0) {
    console.log("[qx-capture] request stored: " + changed.join(","));
  }
  $done({});
}

// ---------- 响应头抓取：newslidevalidate 下发新 x5sec / 刷新 _m_h5_tk ----------
// Set-Cookie 可能多条拼成一个字符串；只按名提取 x5sec / _m_h5_tk / _m_h5_tk_enc，
// 合并进已存的 Cookie（有则替换该段，无则追加），并刷新 Cookie 时间戳。
function mergeCookieField(cookie, name, value) {
  var re = new RegExp("(^|;\\s*)" + name + "=[^;]*");
  if (re.test(cookie)) return cookie.replace(re, "$1" + name + "=" + value);
  return cookie.replace(/;\s*$/, "") + "; " + name + "=" + value;
}

function captureResponse() {
  var headers = $response.headers || {};
  var setCookie = getHeader(headers, "Set-Cookie");
  if (!setCookie) { $done({}); return; }

  function pick(name) {
    var m = setCookie.match(new RegExp("(?:^|,\\s*)" + name + "=([^;,\\s]+)"));
    return m ? m[1] : "";
  }

  var x5sec = pick("x5sec");
  var tk = pick("_m_h5_tk");
  var tkEnc = pick("_m_h5_tk_enc");
  if (!x5sec && !tk && !tkEnc) { $done({}); return; }

  var cookie = $prefs.valueForKey(PREFIX + "cookie") || "";
  var changed = false;
  if (x5sec) { cookie = mergeCookieField(cookie, "x5sec", x5sec); changed = true; logLen("x5sec refreshed", x5sec); }
  if (tk) { cookie = mergeCookieField(cookie, "_m_h5_tk", tk); changed = true; logLen("_m_h5_tk refreshed", tk); }
  if (tkEnc) { cookie = mergeCookieField(cookie, "_m_h5_tk_enc", tkEnc); changed = true; }

  if (changed) {
    $prefs.setValueForKey(cookie, PREFIX + "cookie");
    $prefs.setValueForKey(String(Date.now()), PREFIX + "cookie_ts");
    console.log("[qx-capture] response stored: cookie updated");
  }
  $done({});
}

// ---------- 入口：按触发类型分流 ----------
if (typeof $response !== "undefined" && $response) {
  captureResponse();
} else if (typeof $request !== "undefined" && $request) {
  captureRequest();
} else {
  $done({});
}
