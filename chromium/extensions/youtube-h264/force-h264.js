// Forces YouTube to negotiate H.264 (avc1) instead of AV1 or VP9.
// Allwinner H618 (Orange Pi Zero 3) Cedrus VPU decodes H.264 in hardware and
// even software H.264 uses far less CPU than AV1/VP9 on Cortex-A53 cores.
(() => {
  const BLOCKED_CODECS = /\b(av01|vp0?9|vp8)\b/i;

  const isBlocked = (type) => typeof type === "string" && BLOCKED_CODECS.test(type);

  if (typeof window.MediaSource !== "undefined" && typeof window.MediaSource.isTypeSupported === "function") {
    const origIsTypeSupported = window.MediaSource.isTypeSupported.bind(window.MediaSource);
    window.MediaSource.isTypeSupported = (type) => (isBlocked(type) ? false : origIsTypeSupported(type));
  }

  if (typeof HTMLMediaElement !== "undefined" && typeof HTMLMediaElement.prototype.canPlayType === "function") {
    const origCanPlayType = HTMLMediaElement.prototype.canPlayType;
    HTMLMediaElement.prototype.canPlayType = function (type) {
      if (isBlocked(type)) return "";
      return origCanPlayType.call(this, type);
    };
  }
})();
