// Expires TestFlight builds of Scout for one version (e.g. 1.1), through the App Store Connect API.
// An expired build can no longer be installed or submitted; App Store Connect has no way to delete one.
// Usage: ASC_KEY_ID=… ASC_ISSUER_ID=… ASC_PRIVATE_KEY=… node expire-build.mjs <version> [build]
import crypto from 'node:crypto';

const [version, build] = process.argv.slice(2);
if (!version) { console.error('Give a version, e.g. 1.1'); process.exit(1); }
const BUNDLE = 'com.ralphgeb.scout';
const trim = (s) => (s || '').trim();

function token() {
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const head = b64({ alg: 'ES256', kid: trim(process.env.ASC_KEY_ID), typ: 'JWT' });
  const now = Math.floor(Date.now() / 1000);
  const body = b64({ iss: trim(process.env.ASC_ISSUER_ID), iat: now, exp: now + 15 * 60, aud: 'appstoreconnect-v1' });
  const sig = crypto.sign('sha256', Buffer.from(`${head}.${body}`), { key: process.env.ASC_PRIVATE_KEY, dsaEncoding: 'ieee-p1363' });
  return `${head}.${body}.${sig.toString('base64url')}`;
}

const auth = { Authorization: `Bearer ${token()}`, 'Content-Type': 'application/json' };
async function api(path, opt = {}) {
  const r = await fetch(`https://api.appstoreconnect.apple.com${path}`, { headers: auth, ...opt });
  const text = await r.text();
  if (!r.ok) throw new Error(`${opt.method || 'GET'} ${path.split('?')[0]}: ${r.status} ${text.slice(0, 400)}`);
  return text ? JSON.parse(text) : {};
}

const app = (await api(`/v1/apps?filter[bundleId]=${BUNDLE}`)).data?.[0];
if (!app) throw new Error(`No app with bundle id ${BUNDLE}`);
const q = `/v1/builds?filter[app]=${app.id}&filter[preReleaseVersion.version]=${encodeURIComponent(version)}${build ? `&filter[version]=${build}` : ''}&limit=50`;
const builds = (await api(q)).data || [];
console.log(`Version ${version}: ${builds.length} build(s): ${builds.map((b) => `${b.attributes.version}${b.attributes.expired ? ' (already expired)' : ''}`).join(', ') || 'none'}`);
for (const b of builds.filter((b) => !b.attributes.expired)) {
  await api(`/v1/builds/${b.id}`, { method: 'PATCH', body: JSON.stringify({ data: { type: 'builds', id: b.id, attributes: { expired: true } } }) });
  console.log(`Expired build ${b.attributes.version} (${version}).`);
}
