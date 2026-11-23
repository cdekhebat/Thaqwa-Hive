importScripts(
  'https://www.gstatic.com/firebasejs/12.18.0/firebase-app-compat.js',
);
importScripts(
  'https://www.gstatic.com/firebasejs/12.18.0/firebase-messaging-compat.js',
);

firebase.initializeApp({
  apiKey: 'AIzaSyDalhRO-0ZkE4s46pmRS5UlIek_9FrsXLw',
  appId: '1:306307819014:web:57e29b376605da7e4e0587',
  messagingSenderId: '306307819014',
  projectId: 'thaqwahive-17f56',
  authDomain: 'thaqwahive-17f56.firebaseapp.com',
});

firebase.messaging();
