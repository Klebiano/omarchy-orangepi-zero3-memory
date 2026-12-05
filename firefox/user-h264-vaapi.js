// Orange Pi Zero 3 (Allwinner H618) — Force H.264 (avc1) + VA-API on Firefox.
// Disables AV1 and VP9/WebM so YouTube serves H.264 for the Cedrus VPU.
user_pref("media.av1.enabled", false);
user_pref("media.mediasource.webm.enabled", false);
user_pref("media.webm.enabled", false);
user_pref("media.ffmpeg.vaapi.enabled", true);
user_pref("media.hardware-video-decoding.force-enabled", true);
// Allow Firefox RDD process to access /dev/video0 and /dev/media0 for V4L2-request VA-API
user_pref("security.sandbox.rdd.read_path_whitelist", "/dev/video0,/dev/media0");
