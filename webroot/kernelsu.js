/**
 * Minimal KernelSU WebUI bridge.
 * Uses the native injected `ksu` object exactly as the official kernelsu npm package does:
 *   ksu.exec(command, JSON.stringify(options), callbackName)
 */
(function (global) {
  let counter = 0;

  function uniqueName(prefix) {
    counter += 1;
    return prefix + '_callback_' + Date.now() + '_' + counter;
  }

  function hasNative() {
    return !!(global.ksu && typeof global.ksu.exec === 'function');
  }

  function exec(command, options) {
    if (!hasNative()) {
      return Promise.reject(new Error('KernelSU API unavailable'));
    }

    const opts = options || {};
    return new Promise((resolve, reject) => {
      const callbackName = uniqueName('exec');
      global[callbackName] = function (errno, stdout, stderr) {
        try { delete global[callbackName]; } catch (e) { global[callbackName] = undefined; }
        resolve({
          errno: typeof errno === 'number' ? errno : 0,
          stdout: stdout || '',
          stderr: stderr || ''
        });
      };

      try {
        global.ksu.exec(command, JSON.stringify(opts), callbackName);
      } catch (error) {
        try { delete global[callbackName]; } catch (e) { global[callbackName] = undefined; }
        reject(error);
      }
    });
  }

  function toast(message) {
    try {
      if (global.ksu && typeof global.ksu.toast === 'function') {
        global.ksu.toast(String(message));
        return;
      }
    } catch (e) { /* ignore */ }
    console.log(message);
  }

  function moduleInfo() {
    try {
      if (global.ksu && typeof global.ksu.moduleInfo === 'function') {
        return JSON.parse(global.ksu.moduleInfo() || '{}');
      }
    } catch (e) { /* ignore */ }
    return {};
  }

  global.KSU = {
    available: hasNative(),
    exec: exec,
    toast: toast,
    moduleInfo: moduleInfo
  };
})(window);
