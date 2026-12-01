{{flutter_js}}
{{flutter_build_config}}

// Use a distinct URL so an older Flutter service worker cannot serve stale app code.
for (const build of _flutter.buildConfig.builds) {
  if (build.mainJsPath) build.mainJsPath += '?release=amber-adjustment-20261201';
}

_flutter.loader.load({
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}}
  }
});
