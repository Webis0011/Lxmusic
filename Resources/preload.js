// 洛雪音源脚本的宿主环境（LX userApi 兼容层）
// 跑在 JavaScriptCore 里，只依赖 Swift 侧注入的 __native 桥
(function () {
  'use strict';

  var handlers = {};
  var timers = [];
  var pendingHttp = {};
  var httpSeq = 0;

  // ---- console ----
  globalThis.console = {
    log: function () { try { __native.log(Array.prototype.join.call(arguments, ' ')); } catch (e) {} },
    info: function () { this.log.apply(this, arguments); },
    warn: function () { this.log.apply(this, arguments); },
    error: function () { this.log.apply(this, arguments); },
    debug: function () { this.log.apply(this, arguments); }
  };

  // ---- 定时器（JSCore 没有，靠 Swift 每 50ms 调一次 __tick）----
  globalThis.setTimeout = function (fn, ms) {
    timers.push({ at: Date.now() + (ms || 0), fn: fn });
    return timers.length - 1;
  };
  globalThis.clearTimeout = function (id) { if (timers[id]) timers[id].fn = null; };
  globalThis.__tick = function () {
    var now = Date.now();
    for (var i = 0; i < timers.length; i++) {
      var t = timers[i];
      if (t && t.fn && t.at <= now) {
        var fn = t.fn;
        t.fn = null;
        try { fn(); } catch (e) { console.error(e); }
      }
    }
  };

  // ---- base64（JSCore 无 atob/btoa）----
  var B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  function b64encode(bytes) {
    var out = '';
    for (var i = 0; i < bytes.length; i += 3) {
      var b1 = bytes[i], b2 = bytes[i + 1], b3 = bytes[i + 2];
      out += B64[b1 >> 2];
      out += B64[((b1 & 3) << 4) | ((b2 === undefined ? 0 : b2) >> 4)];
      out += b2 === undefined ? '=' : B64[((b2 & 15) << 2) | ((b3 === undefined ? 0 : b3) >> 6)];
      out += b3 === undefined ? '=' : B64[b3 & 63];
    }
    return out;
  }
  function b64decode(str) {
    str = String(str).replace(/[^A-Za-z0-9+/]/g, '');
    var out = [], buf = 0, bits = 0;
    for (var i = 0; i < str.length; i++) {
      buf = (buf << 6) | B64.indexOf(str[i]);
      bits += 6;
      if (bits >= 8) { bits -= 8; out.push((buf >> bits) & 0xff); }
    }
    return out;
  }

  function toBytes(data, enc) {
    if (typeof data === 'string') {
      if (enc === 'base64') return b64decode(data);
      if (enc === 'hex') {
        var r = [];
        for (var i = 0; i < data.length; i += 2) r.push(parseInt(data.substr(i, 2), 16));
        return r;
      }
      // utf8
      var utf8 = unescape(encodeURIComponent(data)), arr = [];
      for (var j = 0; j < utf8.length; j++) arr.push(utf8.charCodeAt(j));
      return arr;
    }
    if (data && data.bytes) return data.bytes;
    return Array.prototype.slice.call(data || []);
  }

  var bufferUtils = {
    from: function (data, enc) {
      var bytes = toBytes(data, enc);
      return {
        bytes: bytes,
        length: bytes.length,
        toString: function (e) {
          if (e === 'base64') return b64encode(bytes);
          if (e === 'hex') {
            return bytes.map(function (b) { return ('0' + b.toString(16)).slice(-2); }).join('');
          }
          var s = '';
          for (var i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i]);
          try { return decodeURIComponent(escape(s)); } catch (err) { return s; }
        }
      };
    },
    bufToString: function (data, enc) { return bufferUtils.from(data, 'binary').toString(enc); },
    concat: function () {
      var all = [];
      for (var i = 0; i < arguments.length; i++) all = all.concat(toBytes(arguments[i]));
      return bufferUtils.from(all);
    }
  };

  // ---- lx 对象 ----
  var EVENT_NAMES = {
    request: 'request',
    inited: 'inited',
    updateAlert: 'updateAlert',
    musicUrl: 'musicUrl',
    lyric: 'lyric',
    pic: 'pic',
    downloadInfo: 'downloadInfo'
  };

  var lx = {
    EVENT_NAMES: EVENT_NAMES,
    env: 'mobile',
    version: '2.0.0',
    currentScriptInfo: { name: '', description: '', version: '', author: '', homepage: '', rawScript: '' },
    on: function (name, handler) { handlers[name] = handler; },
    send: function (name, data) {
      if (name === EVENT_NAMES.inited) globalThis.__inited = data;
    },
    request: function (url, options, callback) {
      var id = 'http_' + (++httpSeq);
      if (typeof callback === 'function') pendingHttp[id] = callback;
      try {
        __native.request(String(url), JSON.stringify(options || {}), id);
      } catch (e) {
        delete pendingHttp[id];
        if (typeof callback === 'function') callback(e, null);
      }
    },
    utils: {
      buffer: bufferUtils,
      crypto: {} // TODO: 部分音源需要 AES/RSA，v0.2 补
    }
  };

  globalThis.lx = lx;

  // Swift 侧 HTTP 返回
  globalThis.__deliver = function (id, errText, bodyJson) {
    var cb = pendingHttp[id];
    delete pendingHttp[id];
    if (typeof cb !== 'function') return;
    if (errText) return cb(new Error(errText), null);
    var resp = null;
    try { resp = JSON.parse(bodyJson || 'null'); } catch (e) { resp = null; }
    cb(null, resp || { statusCode: 0, headers: {}, body: '' });
  };

  // Swift 侧统一调用入口
  globalThis.__lxCall = function (payloadJson, reqId) {
    function done(ok, val) {
      try {
        if (ok) __native.resolve(reqId, JSON.stringify(val === undefined ? null : val));
        else __native.reject(reqId, String((val && val.message) || val));
      } catch (e) {}
    }
    var handler = handlers[EVENT_NAMES.request];
    if (typeof handler !== 'function') return done(false, '音源脚本没有注册 request 处理器');
    try {
      var ret = handler(JSON.parse(payloadJson));
      if (ret && typeof ret.then === 'function') ret.then(function (v) { done(true, v); }, function (e) { done(false, e); });
      else done(true, ret);
    } catch (e) {
      done(false, e);
    }
  };
})();