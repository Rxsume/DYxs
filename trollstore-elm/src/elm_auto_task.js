/* ElmTroll 自动任务脚本 v0.2.0 —— 在淘宝 App 内 engage-hub 页的页面上下文里运行。
 *
 * 调用方式：宿主 tweak（src/Tweak.xm）在页面加载完成后把本文件内容
 * evaluateJavaScript 进 WKWebView。所有网络请求都走页面自带
 * window.lib.mtop.request，签名、x-ele-check、心跳、token 全部由页面
 * 自己生成；本脚本只拼业务 data，不碰任何 Cookie / token / 票据值，
 * 也不写任何凭据到日志（日志只记任务 ID、数量、ret 码）。
 *
 * 关键设计（与 VM 侧 B2 桥的区别）：
 * - 不改 lib.mtop.config。B2 桥要临时把 subDomain 改成 waimai-guide，
 *   是因为它在浏览器里冒充页面；这里就是真页面，页面的 config 已是
 *   淘宝渠道（miniapp.taobao）的正确值，改它反而会坏事。
 * - data 里不带 platform / product / prodVersion / ttid。H5 脚本版
 *   elmxyx 拼这些字段是因为它在脚本里冒充 H5 身份；页内调用时这些
 *   由页面中间件按当前渠道补。真机验证第一项就是核对本页自有调用的
 *   data 形态（见 docs/AUTO_TASK.md），不对就按实测改这里。
 * - launchChannels 固定传字符串 "[]"（2026-12-01 H5 实抓与 VM 实测
 *   一致；传数组 [] 会报 FAIL_SYS_BIZPARAM_MISSED）。
 *
 * 流程：等 mtop 就绪（30s 超时）→ querytask 只读拿清单并记数 →
 * 签到（recordsignin 为主，失败再试 signinandreceive）→ 只跑
 * THIRD 任务（PAGEVIEW / ORDER / P2P 全跳过）：trigger → callback，
 * 回调接受后等 5 秒立即 receiveprize 领奖（即领，不做轮末重查）→
 * 任务之间随机 3–8 秒；单轮最多 ElmTrollMaxTasks 个（默认 3）。
 *
 * 停止条件（任一即停整轮，native 侧写当日停止锁）：
 * - 任一返回含 FAIL_SYS_USER_VALIDATE 或 FAIL_BIZ_USER_RISK
 * - 连续 2 次 405（行为受限）
 * 其余错误只记日志、跳过当前任务继续。
 *
 * 注入点（tweak 在注入前做字符串替换，见 Tweak.xm）：
 * - __ELM_MAX_TASKS__  单轮最多任务数（数字，默认 3）
 * - __ELM_LAT__ / __ELM_LNG__  定位（数字，来自偏好 ElmTrollLat/Lng；
 *   未填时 tweak 拒绝启动本脚本，不会发缺定位的请求）
 */

(function () {
  'use strict';

  var MAX_TASKS = (typeof __ELM_MAX_TASKS__ === 'number') ? __ELM_MAX_TASKS__ : 3;
  var LAT = (typeof __ELM_LAT__ === 'number') ? __ELM_LAT__ : 0;
  var LNG = (typeof __ELM_LNG__ === 'number') ? __ELM_LNG__ : 0;

  var API = {
    querytask: 'mtop.ele.biz.growth.task.core.querytask',
    receiveprize: 'mtop.ele.biz.growth.task.core.receiveprize',
    trigger: 'mtop.ele.biz.growth.task.event.trigger',
    callback: 'mtop.ele.biz.growth.task.event.new.callback',
    recordsignin: 'mtop.alsc.interact.playapp.signin.component.recordsignin',
    signin: 'mtop.alsc.interact.playapp.signin.component.signinandreceive'
  };

  var STOP_RES = /FAIL_SYS_USER_VALIDATE|FAIL_BIZ_USER_RISK/;

  /* ---------- 小工具 ---------- */

  function log(msg) {
    try {
      window.webkit.messageHandlers.elmTroll.postMessage({ type: 'log', msg: String(msg) });
    } catch (e) { /* 无 handler 时静默（只读探针页不注册 handler 也不报错） */ }
  }

  function done(summary) {
    try {
      window.webkit.messageHandlers.elmTroll.postMessage({ type: 'done', summary: summary });
    } catch (e) {}
  }

  function sleep(ms) {
    return new Promise(function (r) { setTimeout(r, ms); });
  }

  function randGapMs() {
    return 3000 + Math.floor(Math.random() * 5000); // 3–8 秒
  }

  function retString(retJson) {
    if (!retJson) return '';
    if (typeof retJson === 'string') return retJson;
    var parts = [];
    if (retJson.ret) parts.push(String(retJson.ret));
    if (retJson.retType) parts.push(String(retJson.retType));
    if (retJson.msg) parts.push(String(retJson.msg));
    if (retJson.message) parts.push(String(retJson.message));
    return parts.join(' ');
  }

  function isSuccess(retJson) {
    if (!retJson) return false;
    var ret = (retJson.ret || retJson.retType || '');
    return String(ret).indexOf('SUCCESS') !== -1;
  }

  function isStopRet(retJson) {
    return STOP_RES.test(retString(retJson));
  }

  function is405(retJson) {
    return /(^|[^0-9])405([^0-9]|$)/.test(retString(retJson)) ||
      /行为受限/.test(retString(retJson));
  }

  /* ---------- mtop 调用（页面自带 SDK，超时 30 秒） ---------- */

  function mtop(api, v, data) {
    return new Promise(function (resolve, reject) {
      var m = window.lib && window.lib.mtop;
      if (!m || typeof m.request !== 'function') {
        reject(new Error('NO_MTOP'));
        return;
      }
      var p;
      try {
        p = m.request({ api: api, v: v, ecode: 0, needEcodeSign: false, data: data });
      } catch (e) {
        reject(e);
        return;
      }
      var timer = setTimeout(function () { reject(new Error('MTOP_TIMEOUT')); }, 30000);
      Promise.resolve(p).then(function (r) {
        clearTimeout(timer);
        resolve(r);
      }, function (e) {
        clearTimeout(timer);
        // 真 lib.mtop 在非 SUCCESS 时 reject(retJson 对象)，把 retJson 原样传出
        reject(e);
      });
    });
  }

  /* 以 retJson 形态统一返回：{ ok, retJson }，不抛错（NO_MTOP / 超时除外） */
  function call(api, v, data) {
    return mtop(api, v, data).then(function (r) {
      return { ok: isSuccess(r), retJson: r };
    }, function (e) {
      var rj = (e && typeof e === 'object' && (e.ret || e.retType)) ? e : null;
      return { ok: false, retJson: rj, error: String((e && e.message) || e) };
    });
  }

  /* ---------- 业务 data ---------- */

  function commonData() {
    var loc = JSON.stringify({ lng: LNG, lat: LAT });
    return {
      bizScene: 'interact_center',
      accountPlan: 'HAVANA_COMMON',
      longitude: LNG,
      latitude: LAT,
      locationInfos: JSON.stringify([loc])
    };
  }

  function queryData(missionIds) {
    var d = commonData();
    d.missionCollectionId = '3112';
    d.launchChannels = '[]';
    if (missionIds) d.missionIds = missionIds;
    return d;
  }

  /* ---------- 回调 token：只从本轮 querytask 下发的任务 ext 跳转链接里取 ---------- */

  function extractToken(task) {
    var ext = (task && task.ext && task.ext.extValue) || {};
    var links = [ext.taobaoActionLink, ext.alipayActionLink, ext.elemeActionLink];
    for (var i = 0; i < links.length; i++) {
      var s = links[i];
      if (!s) continue;
      for (var k = 0; k < 3; k++) {
        try {
          var d = decodeURIComponent(s);
          if (d === s) break;
          s = d;
        } catch (e) { break; }
      }
      var m = /[?&]token=([^&]+)/.exec(s);
      if (m) return m[1];
    }
    return null;
  }

  function extractTagPlat(task) {
    var ext = (task && task.ext && task.ext.extValue) || {};
    var links = [ext.taobaoActionLink, ext.alipayActionLink, ext.elemeActionLink];
    for (var i = 0; i < links.length; i++) {
      var s = links[i];
      if (!s) continue;
      for (var k = 0; k < 3; k++) {
        try {
          var d = decodeURIComponent(s);
          if (d === s) break;
          s = d;
        } catch (e) { break; }
      }
      var m = /[?&]tagType=([A-Za-z0-9_]+)/.exec(s);
      if (m) return m[1];
    }
    return null;
  }

  function taskTitle(task) {
    return String((task && (task.showTitle || task.missionName || task.taskName)) || task.missionDefId || '?');
  }

  function taskType(task) {
    var a = (task && task.actionConfig) || {};
    return String(a.actionType || task.actionType || task.taskType || '').toUpperCase();
  }

  function firstClaimableStage(task) {
    var stages = (task && task.missionStageDTOS) || [];
    for (var i = 0; i < stages.length; i++) {
      var st = stages[i];
      if (st && st.status === 'FINISH' && st.rewardStatus === 'TODO') return st;
    }
    return null;
  }

  /* ---------- 主流程 ---------- */

  function waitMtopReady(deadlineMs) {
    return new Promise(function (resolve) {
      var t0 = Date.now();
      (function poll() {
        var m = window.lib && window.lib.mtop;
        if (m && typeof m.request === 'function') { resolve(true); return; }
        if (Date.now() - t0 > deadlineMs) { resolve(false); return; }
        setTimeout(poll, 500);
      })();
    });
  }

  async function run() {
    var summary = {
      started: true, signin: 'skip', tasksTotal: 0, tasksTried: 0,
      tasksAccepted: 0, claimed: 0, skippedNoToken: 0,
      stopReason: '', error: ''
    };

    var ready = await waitMtopReady(30000);
    if (!ready) {
      log('auto-task stop: mtop-not-ready timeout=30s');
      // 非风控停手：不写 stopReason（native 侧不写停止锁、不记当日已跑，可重试）
      summary.error = 'mtop-not-ready';
      done(summary);
      return;
    }
    log('auto-task mtop-ready');

    var stop405 = 0; // 连续 405 计数

    function note405(retJson) {
      if (is405(retJson)) {
        stop405++;
        if (stop405 >= 2) {
          summary.stopReason = '405x2';
          return true;
        }
      } else {
        stop405 = 0;
      }
      return false;
    }

    /* 1. 只读 querytask，先拿清单 */
    var q = await call(API.querytask, '1.0', queryData());
    if (!q.ok) {
      log('auto-task querytask fail ret=' + retString(q.retJson) + ' err=' + (q.error || ''));
      if (isStopRet(q.retJson)) summary.stopReason = 'stop-ret';
      else summary.error = 'querytask-fail';
      done(summary);
      return;
    }
    var list = ((q.retJson && q.retJson.data) || {}).mlist || [];
    summary.tasksTotal = list.length;
    log('auto-task querytask ok tasks=' + list.length);

    /* 2. 签到（recordsignin 为主；报奖励模式错再试 signinandreceive） */
    var signData = { bizScene: 'interact_center', latitude: LAT, longitude: LNG };
    var s = await call(API.recordsignin, '1.0', signData);
    if (s.ok) {
      summary.signin = 'ok';
      log('auto-task signin ok');
    } else {
      var sRet = retString(s.retJson);
      if (/已签|REPEAT|ALREADY/i.test(sRet)) {
        summary.signin = 'already';
        log('auto-task signin already');
      } else if (isStopRet(s.retJson)) {
        log('auto-task signin stop-ret ret=' + sRet);
        summary.stopReason = 'stop-ret';
        done(summary);
        return;
      } else {
        var s2 = await call(API.signin, '1.0', signData);
        if (s2.ok) {
          summary.signin = 'ok';
          log('auto-task signin ok (signin-and-receive)');
        } else if (/已签|REPEAT|ALREADY/i.test(retString(s2.retJson))) {
          summary.signin = 'already';
          log('auto-task signin already');
        } else if (isStopRet(s2.retJson)) {
          log('auto-task signin stop-ret ret=' + retString(s2.retJson));
          summary.stopReason = 'stop-ret';
          done(summary);
          return;
        } else {
          summary.signin = 'fail';
          log('auto-task signin fail ret=' + retString(s2.retJson));
          // 签到失败不停轮（可能只是今日已签的另一种回法），继续做任务
        }
      }
    }

    /* 3. THIRD-only 任务：trigger → callback → 立即 receiveprize */
    var now = Date.now();
    for (var i = 0; i < list.length; i++) {
      if (summary.tasksTried >= MAX_TASKS) break;
      var task = list[i];
      var did = String(task.missionDefId || task.missionId || '');
      var type = taskType(task);
      if (type !== 'THIRD') continue; // PAGEVIEW / ORDER / P2P 全跳过
      var stages = task.missionStageDTOS || [];
      var running = stages.some(function (st) { return st && st.status === 'RUNNING'; });
      if (!running) continue;

      summary.tasksTried++;
      var t = Date.now();
      var triggerData = {
        latitude: LAT, longitude: LNG, riskScene: 'duobao_external',
        bizScene: did, eventType: 'THIRD', eventSubType: 'EVENT_FINISH',
        eventId: t, eventIdemPotent: t, eventTime: t, triggerType: 'SYNC',
        collectionId: String(task.missionCollectionId || '3112'),
        missionId: did, missionXId: task.missionXId || ''
      };
      var tr = await call(API.trigger, '1.1', triggerData);
      if (!tr.ok) {
        log('auto-task task=' + did + ' trigger fail ret=' + retString(tr.retJson));
        if (isStopRet(tr.retJson)) { summary.stopReason = 'stop-ret'; break; }
        if (note405(tr.retJson)) { log('auto-task stop: 405x2'); break; }
        continue;
      }

      /* 回调 token：先取本轮清单里的 ext 链接，取不到再定向查一次 */
      var token = extractToken(task);
      if (!token) {
        var dq = await call(API.querytask, '1.0', queryData([did]));
        if (dq.ok) {
          var dl = ((dq.retJson && dq.retJson.data) || {}).mlist || [];
          for (var j = 0; j < dl.length; j++) {
            if (String(dl[j].missionDefId || dl[j].missionId || '') === did) {
              token = extractToken(dl[j]);
              break;
            }
          }
        } else if (isStopRet(dq.retJson)) {
          summary.stopReason = 'stop-ret';
          break;
        }
      }
      if (!token) {
        // 当前会话取不到 token：不发回调（发了也只会报缺 token 且不翻阶段），
        // 记一次跳过，继续下一个任务
        summary.skippedNoToken++;
        log('auto-task task=' + did + ' skip: no-callback-token');
        continue;
      }

      var source = task.interchangeBizType ||
        (((task.ext || {}).extValue || {}).interchangeBizType) || 'inter_change';
      var sceneCode = ((task.actionConfig || {}).actionValue || {}).scenceCode || 'inter_change';
      var tagPlat = extractTagPlat(task);
      var plats = [];
      [tagPlat, 'alipay_task', 'secondfish'].forEach(function (p) {
        if (p && plats.indexOf(p) === -1) plats.push(p);
      });
      var cb = null;
      var cbAccepted = false;
      for (var pi = 0; pi < plats.length; pi++) {
        var callbackData = {
          bizScene: 'INTERACT_CENTER', token: token, source: source,
          plat: plats[pi], key1: source, key2: sceneCode, key3: 'THIRD'
        };
        cb = await call(API.callback, '1.0', callbackData);
        if (cb.ok) { cbAccepted = true; break; }
        // 只有错 plat 的 400/500 才换下一个试；停轮码与 405 直接出循环
        if (isStopRet(cb.retJson) || is405(cb.retJson)) break;
      }
      if (!cbAccepted) {
        log('auto-task task=' + did + ' callback fail ret=' + retString(cb.retJson));
        if (isStopRet(cb.retJson)) { summary.stopReason = 'stop-ret'; break; }
        if (note405(cb.retJson)) { log('auto-task stop: 405x2'); break; }
        continue;
      }
      summary.tasksAccepted++;
      log('auto-task task=' + did + ' callback accepted');

      /* 即领：回调接受后等 5 秒（服务端翻阶段），立即领一次，不做轮末重查 */
      await sleep(5000);
      var stage = firstClaimableStage(task);
      // 注意：本轮清单里的 stage 还是触发前快照；FINISH 判定以领奖返回为准，
      // count 先用第 1 个 RUNNING 阶段的 stageCount，服务端以 stageCount 定位
      var count = 1;
      for (var k = 0; k < stages.length; k++) {
        if (stages[k] && stages[k].status === 'RUNNING') { count = stages[k].stageCount || 1; break; }
      }
      if (stage) count = stage.stageCount || count;
      var prizeData = commonData();
      prizeData.missionCollectionId = String(task.missionCollectionId || '3112');
      prizeData.missionId = did;
      prizeData.missionXId = task.missionXId || '';
      prizeData.extInfo = JSON.stringify({ triggerScene: 'MISSION_LIST' });
      prizeData.count = count;
      var st0 = stages[0] || {};
      if (st0.stageSum !== undefined && st0.stageSum !== null) prizeData.sum = st0.stageSum;
      if (task.instanceId || task.id) prizeData.instanceId = task.instanceId || task.id;

      var pr = await call(API.receiveprize, '1.0', prizeData);
      if (pr.ok) {
        summary.claimed++;
        log('auto-task task=' + did + ' claim ok');
      } else {
        log('auto-task task=' + did + ' claim fail ret=' + retString(pr.retJson));
        if (isStopRet(pr.retJson)) { summary.stopReason = 'stop-ret'; break; }
        if (note405(pr.retJson)) { log('auto-task stop: 405x2'); break; }
        // STAGE_NOT_FINISH 等只记日志，不重试、不崩轮
      }

      if (summary.tasksTried >= MAX_TASKS) break;
      await sleep(randGapMs());
      if (Date.now() - now > 10 * 60 * 1000) {
        log('auto-task stop: 10min budget reached');
        break;
      }
    }

    log('auto-task done signin=' + summary.signin +
      ' total=' + summary.tasksTotal +
      ' tried=' + summary.tasksTried +
      ' accepted=' + summary.tasksAccepted +
      ' claimed=' + summary.claimed +
      ' no-token-skip=' + summary.skippedNoToken +
      ' stop=' + (summary.stopReason || 'none'));
    done(summary);
  }

  run().catch(function (e) {
    log('auto-task fatal err=' + String((e && e.message) || e));
    done({ started: true, signin: 'skip', tasksTotal: 0, tasksTried: 0,
      tasksAccepted: 0, claimed: 0, skippedNoToken: 0,
      stopReason: '', error: String((e && e.message) || e) });
  });
})();
