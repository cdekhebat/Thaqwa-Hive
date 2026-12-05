{{flutter_js}}
{{flutter_build_config}}

// Use a distinct URL so an older Flutter service worker cannot serve stale app code.
for (const build of _flutter.buildConfig.builds) {
  if (build.mainJsPath) build.mainJsPath += '?release=admin-night-cash-20261202';
}

_flutter.loader.load({
  serviceWorkerSettings: {
    serviceWorkerVersion: {{flutter_service_worker_version}}
  }
});
