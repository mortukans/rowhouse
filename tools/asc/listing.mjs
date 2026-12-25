// App Store listing for Rowhouse 1.0 (idempotent: PATCHes whatever exists).   node tools/asc/listing.mjs
// Texts from handoff/07_APP_STORE/listing.md; description in tools/asc/description.txt.
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { asc } from './client.mjs';

const APP = '6850791130';
const VERSION = '1.0';
const SITE = 'https://mortukans.github.io/rowhouse';
const LOCALE = 'en-US';
const here = path.dirname(fileURLToPath(import.meta.url));
const DESCRIPTION = readFileSync(path.join(here, 'description.txt'), 'utf8').trim();
const SUBTITLE = 'Light up a cozy little town';
const PROMO = 'No timer, no rush. Fill a row with tiny houses and watch every window light up. A new Daily Block waits each morning, the same board for everyone.';
const KEYWORDS = 'relaxing,offline,cat,house,wood,brain,logic,grid,line,city,night,casual,calm,brick,daily,fit,drag';
const REVIEW_NOTES = `Rowhouse is a block puzzle. No account or login: open the app, follow the 3 short "how to play" boards, then tap "Level 1" on the Street.

Modes: street levels (Play button on the Street), Classic (endless) and Daily Block (one board a day), all from the Street screen.

Ads: Google AdMob (banner on the play screen, a full-screen ad between games at most every 5 levels, rewarded ads only when the player taps "Watch an ad"). The tracking question (App Tracking Transparency) and the Google consent form come after level 3, never before the result of a level.

In-app purchases: Shop tab (Remove Ads Forever, three coin packs) and the No-Ads Pass (auto-renewable, yearly with a 7-day free trial, or monthly) from the "No-Ads Pass" button on the Street or the Shop. Restore purchases: Settings (gear on the Street) and on the pass screen. Every level can be finished without paying; there are no loot boxes.`;

const ver = (await asc('GET', `/apps/${APP}/appStoreVersions?filter[platform]=IOS&limit=5`)).data.find(v => v.attributes.appStoreState === 'PREPARE_FOR_SUBMISSION');
if (ver.attributes.versionString !== VERSION) throw new Error('version is ' + ver.attributes.versionString);
await asc('PATCH', `/appStoreVersions/${ver.id}`, { data: { type: 'appStoreVersions', id: ver.id,
  attributes: { copyright: '2026 Mārtiņš Mortukāns', releaseType: 'AFTER_APPROVAL' } } });

const vl = (await asc('GET', `/appStoreVersions/${ver.id}/appStoreVersionLocalizations`)).data.find(l => l.attributes.locale === LOCALE);
await asc('PATCH', `/appStoreVersionLocalizations/${vl.id}`, { data: { type: 'appStoreVersionLocalizations', id: vl.id, attributes: {
  description: DESCRIPTION, keywords: KEYWORDS, promotionalText: PROMO, supportUrl: `${SITE}/support.html`, marketingUrl: `${SITE}/` } } });
console.log('version text set:', KEYWORDS.length, 'keyword chars,', DESCRIPTION.length, 'description chars');

const info = (await asc('GET', `/apps/${APP}/appInfos`)).data.find(i => (i.attributes.appStoreState ?? i.attributes.state) !== 'READY_FOR_DISTRIBUTION');
const il = (await asc('GET', `/appInfos/${info.id}/appInfoLocalizations`)).data.find(l => l.attributes.locale === LOCALE);
await asc('PATCH', `/appInfoLocalizations/${il.id}`, { data: { type: 'appInfoLocalizations', id: il.id,
  attributes: { subtitle: SUBTITLE, privacyPolicyUrl: `${SITE}/privacy.html` } } });
await asc('PATCH', `/appInfos/${info.id}`, { data: { type: 'appInfos', id: info.id, relationships: {
  primaryCategory: { data: { type: 'appCategories', id: 'GAMES' } },
  primarySubcategoryOne: { data: { type: 'appCategories', id: 'GAMES_PUZZLE' } },
  primarySubcategoryTwo: { data: { type: 'appCategories', id: 'GAMES_CASUAL' } },
  secondaryCategory: { data: { type: 'appCategories', id: 'ENTERTAINMENT' } } } } });
console.log('subtitle, privacy URL, categories set');

// Age rating: nothing objectionable; advertising = yes (AdMob). Answer every field ("NONE" / false by type).
{
  const decl = (await asc('GET', `/appInfos/${info.id}/ageRatingDeclaration`)).data;
  const skip = ['kidsAgeBand', 'ageRatingOverride', 'ageRatingOverrideV2', 'koreaAgeRatingOverride', 'developerAgeRatingInfoUrl', 'gracRatingClassificationNumber'];
  const attrs = Object.fromEntries(Object.keys(decl.attributes).filter(k => !skip.includes(k)).map(k => [k, 'NONE']));
  for (let t = 0; t < 40; t++) {
    try { await asc('PATCH', `/ageRatingDeclarations/${decl.id}`, { data: { type: 'ageRatingDeclarations', id: decl.id, attributes: attrs } }); console.log('age rating answered'); break; }
    catch (e) {
      const bools = [...e.message.matchAll(/attribute '(\w+)'\. Expected a BOOLEAN/g)].map(m => m[1]);
      if (!bools.length) { console.log('age rating:', e.message.slice(0, 400)); break; }
      for (const k of bools) attrs[k] = k === 'advertising';
    }
  }
}

try { await asc('PATCH', `/apps/${APP}`, { data: { type: 'apps', id: APP, attributes: { contentRightsDeclaration: 'DOES_NOT_USE_THIRD_PARTY_CONTENT' } } }); console.log('content rights set'); }
catch (e) { console.log('content rights:', e.message.slice(0, 200)); }

const uz = (await asc('GET', '/apps/6816056345/appStoreVersions?limit=1')).data[0];
const contact = (await asc('GET', `/appStoreVersions/${uz.id}/appStoreReviewDetail`)).data.attributes;
const rAttrs = { contactFirstName: contact.contactFirstName, contactLastName: contact.contactLastName, contactPhone: contact.contactPhone,
  contactEmail: contact.contactEmail, demoAccountRequired: false, notes: REVIEW_NOTES };
let rd = null;
try { rd = (await asc('GET', `/appStoreVersions/${ver.id}/appStoreReviewDetail`)).data; } catch { /* none yet */ }
if (rd) await asc('PATCH', `/appStoreReviewDetails/${rd.id}`, { data: { type: 'appStoreReviewDetails', id: rd.id, attributes: rAttrs } });
else await asc('POST', '/appStoreReviewDetails', { data: { type: 'appStoreReviewDetails', attributes: rAttrs, relationships: { appStoreVersion: { data: { type: 'appStoreVersions', id: ver.id } } } } });
console.log('review details + notes set');
