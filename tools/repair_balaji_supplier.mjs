import { readFile } from 'node:fs/promises';

const email = process.env.THAQWA_EMAIL;
const password = process.env.THAQWA_PASSWORD;
const apply = process.argv.includes('--apply');

if (!email || !password) {
  throw new Error('Set THAQWA_EMAIL and THAQWA_PASSWORD first.');
}

const config = JSON.parse(
  await readFile(new URL('../android/app/google-services.json', import.meta.url)),
);
const projectId = config.project_info.project_id;
const apiKey = config.client[0].api_key[0].current_key;
const signIn = await fetch(
  `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${apiKey}`,
  {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  },
);
const auth = await signIn.json();
if (!signIn.ok) {
  throw new Error(auth.error?.message ?? `Sign-in failed (${signIn.status})`);
}

const base = `https://firestore.googleapis.com/v1/projects/${projectId}/databases/(default)/documents`;
const headers = { authorization: `Bearer ${auth.idToken}` };
const documents = [];
let pageToken = '';
do {
  const url = new URL(`${base}/items`);
  url.searchParams.set('pageSize', '300');
  if (pageToken) url.searchParams.set('pageToken', pageToken);
  const response = await fetch(url, { headers });
  const body = await response.json();
  if (!response.ok) {
    throw new Error(body.error?.message ?? `Read failed (${response.status})`);
  }
  documents.push(...(body.documents ?? []));
  pageToken = body.nextPageToken ?? '';
} while (pageToken);

const stale = documents.filter(
  (document) => document.fields?.supplier?.stringValue === 'Balaji',
);
console.log(`Found ${stale.length} Balaji item(s).`);
for (const document of stale) {
  console.log(`- ${document.fields?.name?.stringValue ?? document.name}`);
}

if (!apply || stale.length === 0) process.exit(0);

for (const document of stale) {
  const url = new URL(`https://firestore.googleapis.com/v1/${document.name}`);
  url.searchParams.append('updateMask.fieldPaths', 'supplier');
  const response = await fetch(url, {
    method: 'PATCH',
    headers: { ...headers, 'content-type': 'application/json' },
    body: JSON.stringify({
      fields: { supplier: { stringValue: 'Admin Store' } },
    }),
  });
  const body = await response.json();
  if (!response.ok) {
    throw new Error(body.error?.message ?? `Update failed (${response.status})`);
  }
}

console.log(`Moved ${stale.length} item(s) from Balaji to Admin Store.`);
