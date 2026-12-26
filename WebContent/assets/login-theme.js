// Read before the browser resolves the login background. Keep the default when storage is disabled.
'use strict';
try {
  if (localStorage.getItem('scsTheme') === 'dark') document.documentElement.dataset.theme = 'dark';
} catch (_) { /* Default light palette. */ }
