const MOD = '/data/adb/modules/joyose_unleash';

const DEFAULTS = {
  mode: 'default',
  unlockFps: false,
  clearDynamicFps: false,
  disableQFPS: false,
  relaxTgameThresh: false,
  freezeCloud: false,
  telemetryOff: false,
  predownloadOff: false,
  vendorThermalOverlay: false,
  advanced: {
    backgroundFreezeOff: false,
    qsyncOn: false,
    migtBoost: false,
    gpuTunerHigh: false,
    resolutionScale: false,
    novatekParams: false,
    customFields: []
  }
};

const SWITCH_KEYS = [
  'unlockFps', 'clearDynamicFps', 'disableQFPS', 'relaxTgameThresh',
  'freezeCloud', 'telemetryOff', 'predownloadOff'
];

const MODE_PRESETS = {
  default: {
    unlockFps: false,
    clearDynamicFps: false,
    disableQFPS: false,
    relaxTgameThresh: false,
    freezeCloud: false,
    telemetryOff: false,
    predownloadOff: false
  },
  balanced: {
    unlockFps: true,
    clearDynamicFps: true,
    disableQFPS: true,
    relaxTgameThresh: true,
    freezeCloud: true,
    telemetryOff: false,
    predownloadOff: false
  },
  performance: {
    unlockFps: true,
    clearDynamicFps: true,
    disableQFPS: true,
    relaxTgameThresh: true,
    freezeCloud: true,
    telemetryOff: true,
    predownloadOff: true
  }
};

let state = clone(DEFAULTS);
let applied = clone(DEFAULTS);
let busy = false;

function $(id) {
  return document.getElementById(id);
}

function clone(obj) {
  return JSON.parse(JSON.stringify(obj));
}

function same(a, b) {
  return JSON.stringify(a) === JSON.stringify(b);
}

function modeLabel(mode) {
  return { default: '默认', balanced: '均衡', performance: '性能' }[mode] || mode || '未知';
}

function haptic() {
  try {
    if (navigator.vibrate) navigator.vibrate(8);
  } catch (e) { /* ignore */ }
}

function setApi(kind, text) {
  const dot = $('apiDot');
  const label = $('apiText');
  if (!dot || !label) return;
  dot.className = 'dot ' + kind;
  label.textContent = text;
}

function setFeedback(text) {
  const box = $('feedbackBody');
  if (box) box.textContent = text;
}

function setBusy(flag) {
  busy = flag;
  ['applyBtn', 'restoreBtn', 'restartBtn', 'logBtn'].forEach(id => {
    const el = $(id);
    if (el) el.disabled = flag;
  });
}

function applyModePreset(mode) {
  const preset = MODE_PRESETS[mode] || MODE_PRESETS.default;
  SWITCH_KEYS.forEach(key => {
    state[key] = preset[key];
  });
}

function isPresetState() {
  const preset = MODE_PRESETS[state.mode] || MODE_PRESETS.default;
  return SWITCH_KEYS.every(key => state[key] === preset[key]);
}

function render() {
  const pending = !same(state, applied);
  const customized = !isPresetState();

  document.querySelectorAll('.mode-card').forEach(el => {
    el.classList.toggle('active', el.dataset.mode === state.mode);
    el.setAttribute('aria-pressed', el.dataset.mode === state.mode ? 'true' : 'false');
  });

  SWITCH_KEYS.forEach(key => {
    const el = $(key);
    if (el) el.checked = state[key] !== false;
  });

  const side = $('modeSideText');
  if (side) {
    let suffix = ' · 已同步';
    if (customized) suffix = ' · 自定义';
    else if (pending) suffix = ' · 待应用';
    side.textContent = modeLabel(state.mode) + suffix;
  }

  const applyBtn = $('applyBtn');
  if (applyBtn) applyBtn.textContent = pending ? '应用当前设置（有未应用更改）' : '应用当前设置';
}

function toBase64(text) {
  return btoa(unescape(encodeURIComponent(text)));
}

async function readConfig() {
  const r = await KSU.exec('cat ' + MOD + '/config.json 2>/dev/null');
  const text = (r.stdout || '').trim();
  if (!text) return null;
  try {
    return JSON.parse(text);
  } catch (e) {
    return null;
  }
}

async function loadRemote() {
  const remote = await readConfig();
  if (remote) {
    state = Object.assign(clone(DEFAULTS), remote);
    state.advanced = Object.assign(clone(DEFAULTS.advanced), remote.advanced || {});
    applyModePreset(state.mode);
    applied = clone(state);
    render();
    setFeedback('已读取配置，并按' + modeLabel(state.mode) + '模式设置开关。');
    return true;
  }
  applyModePreset(state.mode);
  applied = clone(state);
  render();
  setFeedback('未读取到配置文件，使用默认模式。');
  return false;
}

async function saveConfig() {
  const text = JSON.stringify(state, null, 2);
  const b64 = toBase64(text);
  return KSU.exec("printf '%s' '" + b64 + "' | base64 -d > " + MOD + "/config.json");
}

async function applyConfig(label) {
  if (busy) return;
  setBusy(true);
  haptic();
  setFeedback((label ? label + '：' : '') + '正在保存并应用…');
  try {
    const saved = await saveConfig();
    if (saved.errno !== 0) {
      setFeedback('保存失败：' + (saved.stderr || saved.stdout || '未知错误'));
      setApi('bad', '配置写入失败');
      return;
    }

    const appliedResult = await KSU.exec(MOD + '/scripts/joyose.sh apply 2>&1');
    if (appliedResult.errno === 0) {
      applied = clone(state);
      render();
      setFeedback((label ? label + '：' : '') + '已应用，Joyose 已重启。');
      setApi('ok', 'KernelSU API 已连接');
      KSU.toast('已应用');
    } else {
      setFeedback('应用失败：' + (appliedResult.stderr || appliedResult.stdout || '请查看日志'));
      setApi('bad', '脚本执行失败');
    }
  } catch (e) {
    setFeedback('执行异常：' + String(e));
    setApi('bad', 'KernelSU API 异常');
  } finally {
    setBusy(false);
    render();
  }
}

async function apiSelfCheck() {
  if (!window.KSU || typeof KSU.exec !== 'function') {
    setApi('bad', 'KernelSU API 不可用');
    setFeedback('KernelSU API 不可用，请用 KernelSU / MMRL 管理器打开 WebUI。');
    return;
  }
  try {
    const r = await KSU.exec('echo ksu_ok');
    if (r.errno === 0 && (r.stdout || '').indexOf('ksu_ok') >= 0) {
      setApi('ok', 'KernelSU API 已连接');
    } else {
      setApi('bad', 'API 返回异常');
      setFeedback('API 自检异常：' + (r.stderr || r.stdout || '无输出'));
    }
  } catch (e) {
    setApi('bad', 'KernelSU API 不可用');
    setFeedback('API 自检失败：' + String(e));
  }
}

function bindEvents() {
  document.querySelectorAll('.mode-card').forEach(el => {
    el.addEventListener('click', () => {
      haptic();
      state.mode = el.dataset.mode;
      applyModePreset(state.mode);
      render();
      setFeedback('已按' + modeLabel(state.mode) + '模式设置开关，正在应用…');
      applyConfig('切换到' + modeLabel(state.mode) + '模式');
    });
  });

  document.querySelectorAll('.switch').forEach(el => {
    el.addEventListener('change', async () => {
      if (busy) {
        el.checked = state[el.id] !== false;
        return;
      }
      haptic();
      const oldValue = state[el.id];
      state[el.id] = el.checked;
      render();
      setFeedback('正在保存开关：' + el.id);
      try {
        const saved = await saveConfig();
        if (saved.errno !== 0) {
          state[el.id] = oldValue;
          el.checked = oldValue !== false;
          render();
          setFeedback('保存失败，已还原开关：' + (saved.stderr || saved.stdout || ''));
          setApi('bad', '配置写入失败');
          return;
        }
        setFeedback('已保存开关：' + el.id + '。点击“应用当前设置”生效。');
      } catch (e) {
        state[el.id] = oldValue;
        el.checked = oldValue !== false;
        render();
        setFeedback('保存异常，已还原开关：' + String(e));
      }
    });
  });

  $('applyBtn').addEventListener('click', () => applyConfig('应用当前设置'));

  $('restoreBtn').addEventListener('click', async () => {
    if (busy) return;
    if (!window.confirm('恢复官方默认？将还原原始配置并恢复云控下发。')) return;
    setBusy(true);
    haptic();
    setFeedback('正在恢复官方默认…');
    try {
      await KSU.exec(MOD + '/scripts/joyose.sh restore 2>&1');
      state = clone(DEFAULTS);
      applyModePreset(state.mode);
      applied = clone(state);
      render();
      setFeedback('已恢复官方默认。');
      KSU.toast('已恢复默认');
    } catch (e) {
      setFeedback('恢复失败：' + String(e));
    } finally {
      setBusy(false);
    }
  });

  $('restartBtn').addEventListener('click', async () => {
    if (busy) return;
    setBusy(true);
    haptic();
    setFeedback('正在重启 Joyose…');
    try {
      await KSU.exec(MOD + '/scripts/joyose.sh restart 2>&1');
      setFeedback('Joyose 已重启。');
      KSU.toast('Joyose 已重启');
    } catch (e) {
      setFeedback('重启失败：' + String(e));
    } finally {
      setBusy(false);
    }
  });

  $('logBtn').addEventListener('click', async () => {
    const box = $('logBox');
    if (!box) return;
    if (!box.hidden) {
      box.hidden = true;
      return;
    }
    try {
      const r = await KSU.exec('tail -n 80 ' + MOD + '/log.txt 2>/dev/null');
      box.textContent = r.stdout || '（日志为空）';
      box.hidden = false;
      setFeedback('已显示最近日志。');
    } catch (e) {
      box.textContent = '读取日志失败：' + String(e);
      box.hidden = false;
    }
  });
}

bindEvents();
render();
apiSelfCheck();
loadRemote();
