// Attach a build to version 1.0, queue the 4 one-time purchases and the 2 pass subscriptions, submit for App Review.
//   node tools/asc/submit.mjs <buildNumber>
import { asc } from './client.mjs';
const APP = '6850791130';
const buildNo = process.argv[2];
if (!buildNo) throw new Error('usage: submit.mjs <buildNumber>');

const v = (await asc('GET', `/apps/${APP}/appStoreVersions?filter[platform]=IOS&limit=5`)).data.find(x => x.attributes.versionString === '1.0');
console.log('version', v.id, v.attributes.appStoreState);
const b = (await asc('GET', `/builds?filter[app]=${APP}&filter[version]=${buildNo}&limit=1`)).data[0];
if (b?.attributes.processingState !== 'VALID') throw new Error(`build ${buildNo}: ${b?.attributes.processingState}`);
if (b.attributes.usesNonExemptEncryption === null) {
  await asc('PATCH', `/builds/${b.id}`, { data: { type: 'builds', id: b.id, attributes: { usesNonExemptEncryption: false } } });
}
await asc('PATCH', `/appStoreVersions/${v.id}/relationships/build`, { data: { type: 'builds', id: b.id } });
console.log('attached build', buildNo);

for (const p of (await asc('GET', `/apps/${APP}/inAppPurchasesV2?limit=20`)).data) {
  try {
    await asc('POST', '/inAppPurchaseSubmissions', { data: { type: 'inAppPurchaseSubmissions',
      relationships: { inAppPurchaseV2: { data: { type: 'inAppPurchases', id: p.id } } } } });
    console.log('iap queued', p.attributes.productId);
  } catch (e) { console.log('iap', p.attributes.productId, 'ERR', String(e.message).slice(0, 300)); }
}
for (const id of ['6850892222', '6850894011']) {
  try {
    await asc('POST', '/subscriptionSubmissions', { data: { type: 'subscriptionSubmissions',
      relationships: { subscription: { data: { type: 'subscriptions', id } } } } });
    console.log('subscription queued', id);
  } catch (e) { console.log('subscription', id, 'ERR', String(e.message).slice(0, 300)); }
}

const open = await asc('GET', `/reviewSubmissions?filter[app]=${APP}&filter[state]=READY_FOR_REVIEW,WAITING_FOR_REVIEW,IN_REVIEW&limit=5`);
let subId = open.data.find(s => s.attributes.state === 'READY_FOR_REVIEW')?.id;
if (open.data.some(s => s.attributes.state !== 'READY_FOR_REVIEW')) { console.log('already submitted', open.data.map(s => s.id + ' ' + s.attributes.state)); process.exit(0); }
if (!subId) subId = (await asc('POST', '/reviewSubmissions', { data: { type: 'reviewSubmissions', attributes: { platform: 'IOS' },
  relationships: { app: { data: { type: 'apps', id: APP } } } } })).data.id;
try {
  await asc('POST', '/reviewSubmissionItems', { data: { type: 'reviewSubmissionItems', relationships: {
    reviewSubmission: { data: { type: 'reviewSubmissions', id: subId } },
    appStoreVersion: { data: { type: 'appStoreVersions', id: v.id } } } } });
} catch (e) { console.log('item', String(e.message).slice(0, 300)); }
const done = await asc('PATCH', `/reviewSubmissions/${subId}`, { data: { type: 'reviewSubmissions', id: subId, attributes: { submitted: true } } });
console.log('submitted', done.data.attributes.state);
