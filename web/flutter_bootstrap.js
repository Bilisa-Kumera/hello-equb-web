{{flutter_js}}
{{flutter_build_config}}

/**
 * Hello Equb web bootstrap (iOS / Safari safe).
 *
 * Important:
 * - Build with local CanvasKit so iOS does not depend on gstatic CDN:
 *     flutter build web --release --no-web-resources-cdn
 * - On WebKit, a failed/wrong-MIME canvaskit.wasm can leave initializeEngine()
 *   pending forever — we use a watchdog + Retry UI for that case.
 */
(function () {
  "use strict";

  var loadingEl = document.getElementById("flutter-loading");
  var statusEl = document.getElementById("flutter-loading-status");
  var retryEl = document.getElementById("flutter-loading-retry");
  var detailEl = document.getElementById("flutter-loading-detail");
  var watchdogId = null;
  var finished = false;

  function setStatus(text) {
    if (statusEl) statusEl.textContent = text;
  }

  function setDetail(text) {
    if (detailEl) detailEl.textContent = text || "";
  }

  function clearWatchdog() {
    if (watchdogId != null) {
      window.clearTimeout(watchdogId);
      watchdogId = null;
    }
  }

  function hideLoading() {
    finished = true;
    clearWatchdog();
    if (!loadingEl) return;
    loadingEl.classList.add("is-hidden");
    window.setTimeout(function () {
      if (loadingEl && loadingEl.parentNode) {
        loadingEl.parentNode.removeChild(loadingEl);
      }
    }, 350);
  }

  function showRetry(message) {
    finished = true;
    clearWatchdog();
    setStatus("Could not start Hello Equb");
    setDetail(message || "Check your connection and try again.");
    if (retryEl) retryEl.style.display = "inline-flex";
  }

  function armWatchdog(ms, message) {
    clearWatchdog();
    watchdogId = window.setTimeout(function () {
      if (finished) return;
      showRetry(message);
    }, ms);
  }

  function isAppleWebKitEngine() {
    var ua = navigator.userAgent || "";
    var vendor = navigator.vendor || "";
    if (/iPhone|iPad|iPod/i.test(ua)) return true;
    if (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1) {
      return true;
    }
    if (vendor.indexOf("Apple") === 0 && /AppleWebKit/i.test(ua)) {
      if (!/Chrome\/|Chromium\/|Edg\//i.test(ua) || /CriOS|FxiOS|EdgiOS/i.test(ua)) {
        return true;
      }
    }
    return false;
  }

  /** Local canvaskit/ next to index.html (requires --no-web-resources-cdn). */
  function resolveCanvasKitBaseUrl() {
    var base = document.querySelector("base");
    var href = base && base.href ? base.href : window.location.href;
    try {
      return new URL("canvaskit/", href).toString();
    } catch (_) {
      return "canvaskit/";
    }
  }

  // Mark that bootstrap JS actually executed (helps debug blank/stuck loaders).
  window.__HELLO_EQUB_BOOTSTRAP_STARTED = Date.now();
  setStatus("Downloading app…");
  setDetail("Loading Flutter runtime…");

  if (typeof _flutter === "undefined" || !_flutter.loader) {
    showRetry("Flutter loader failed to initialize. Hard-refresh and try again.");
    return;
  }

  var onWebKit = isAppleWebKitEngine();
  var flutterConfig = {
    // Full variant works on Safari / all iOS browsers (WebKit).
    canvasKitVariant: "full",
    // Prefer self-hosted CanvasKit (not gstatic CDN) — critical on iOS.
    canvasKitBaseUrl: resolveCanvasKitBaseUrl(),
  };

  if (onWebKit) {
    // Fewer overlay surfaces = less WebGL pressure on iOS.
    flutterConfig.canvasKitMaximumSurfaces = 1;
  }

  setStatus("Downloading graphics engine…");
  setDetail(
    onWebKit
      ? "iPhone / Safari: fetching CanvasKit (this can take a moment)…"
      : "Fetching CanvasKit — first load may take a few seconds…"
  );

  // If main.dart.js never arrives, surface an error instead of spinning forever.
  armWatchdog(
    150000,
    "Timed out while downloading the app. Check network, then tap Retry. If this keeps happening, the server may not be serving canvaskit.wasm correctly."
  );

  try {
    var loadResult = _flutter.loader.load({
      config: flutterConfig,
      onEntrypointLoaded: function (engineInitializer) {
        setStatus("Starting engine…");
        setDetail("Compiling graphics engine…");
        // initializeEngine can hang forever if .wasm MIME/download fails (Flutter #195983).
        armWatchdog(
          120000,
          "Graphics engine did not finish loading. On iPhone this is often a CanvasKit (.wasm) download or MIME-type problem. Tap Retry, or ask the host to serve *.wasm as application/wasm."
        );

        return Promise.resolve()
          .then(function () {
            return engineInitializer.initializeEngine(flutterConfig);
          })
          .then(function (appRunner) {
            setStatus("Opening Hello Equb…");
            setDetail("Almost ready…");
            return appRunner.runApp();
          })
          .then(function () {
            hideLoading();
          })
          .catch(function (err) {
            console.error("[flutter_bootstrap] engine start failed", err);
            showRetry(
              (err && (err.message || String(err))) ||
                "Engine failed to start on this browser."
            );
          });
      },
    });

    // load() may or may not return a Promise depending on Flutter version.
    if (loadResult && typeof loadResult.then === "function") {
      loadResult.catch(function (err) {
        console.error("[flutter_bootstrap] load failed", err);
        showRetry(
          (err && (err.message || String(err))) ||
            "Failed to download app resources."
        );
      });
    }
  } catch (err) {
    console.error("[flutter_bootstrap] load threw", err);
    showRetry((err && err.message) || String(err));
  }
})();
