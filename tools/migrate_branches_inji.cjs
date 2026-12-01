// One-time migration. Run with --prepare or --import-inji after reviewing output.
const {readFileSync, writeFileSync, mkdirSync} = require('node:fs');
const {randomUUID} = require('node:crypto');
const path = require('node:path');
const auth = require('../.npm-cache/_npx/7750544ccf494d8b/node_modules/firebase-tools/lib/auth');

const project = 'thaqwahive-17f56';
const root = `projects/${project}/databases/(default)/documents`;
const base = `https://firestore.googleapis.com/v1/${root}`;
const branches = [
  ['balakong','Balakong','BLK'], ['subang_ara_damansara','Subang-Ara Damansara','SAD'],
  ['bandar_saujana_putra','Bandar Saujana Putra','BSP'], ['bandar_seri_putra','Bandar Seri Putra','BSRP'],
  ['taman_setia_balakong','Taman Setia Balakong','TSB'], ['semenyih','Semenyih','SMY'],
  ['shah_alam_seksyen_7','Shah Alam Seksyen 7','SA7'], ['shah_alam_seksyen_19','Shah Alam Seksyen 19','SA19'],
  ['cheras_traders_square','Cheras Traders Square','CTS'], ['bandar_sri_permaisuri','Bandar Sri Permaisuri','BSPM'],
  ['inji','Inji','INJI'],
];
const str = value => ({stringValue: value});
const boolean = value => ({booleanValue: value});
const id = doc => doc.name.split('/').pop();

async function main() {
  const account = auth.getGlobalDefaultAccount();
  if (!account?.tokens?.refresh_token) throw Error('Sign in to the workspace Firebase CLI first.');
  const token = await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform']);
  const headers = {authorization:`Bearer ${token.access_token}`, 'content-type':'application/json'};
  async function request(url, options = {}) {
    const response = await fetch(url, {...options, headers});
    const data = await response.json();
    if (!response.ok) throw Error(`${response.status}: ${data.error?.message || JSON.stringify(data)}`);
    return data;
  }
  async function list(collection) {
    let token = '', result = [];
    do {
      const url = new URL(`${base}/${collection}`);
      url.searchParams.set('pageSize','300');
      if (token) url.searchParams.set('pageToken',token);
      const data = await request(url);
      result.push(...(data.documents || []));
      token = data.nextPageToken || '';
    } while (token);
    return result;
  }
  async function commit(writes) {
    if (writes.length > 450) throw Error('Migration exceeds 450 writes; split and review it first.');
    return request(`${base}:commit`, {method:'POST', body:JSON.stringify({writes})});
  }
  const deleteDoc = doc => ({delete:doc.name, currentDocument:{updateTime:doc.updateTime}});
  const patch = (doc, fields) => ({update:{name:doc.name,fields},updateMask:{fieldPaths:Object.keys(fields)},currentDocument:{updateTime:doc.updateTime}});
  const create = (collection, docId, fields) => ({update:{name:`${root}/${collection}/${docId}`,fields},currentDocument:{exists:false}});
  if (process.argv.includes('--prepare')) {
    const [oldBranches, users, orders, lines, items, submissions] = await Promise.all(
      ['branches','users','branch_orders','order_items','items','order_submissions'].map(list));
    if (submissions.length) throw Error('Existing staged submissions need review before this migration.');
    const related = [];
    for (const order of orders) {
      const children = await request(`https://firestore.googleapis.com/v1/${order.name}:listCollectionIds`, {method:'POST',body:JSON.stringify({pageSize:100})});
      for (const group of children.collectionIds || []) {
        if (!['events','issues'].includes(group)) throw Error(`Order ${id(order)} has an unexpected ${group} collection; review it first.`);
        related.push(...await list(`branch_orders/${id(order)}/${group}`));
      }
    }
    const oldIds = new Set(oldBranches.map(id));
    const affected = users.filter(d=>d.fields?.role?.stringValue==='SV' && oldIds.has(d.fields?.branch_id?.stringValue));
    const general = items.filter(d=>d.fields?.supplier?.stringValue==='Admin Store' && !d.fields?.admin_store_section?.stringValue);
    const writes = [
      ...branches.map(([key,name,short],i)=>create('branches',`location_${key}`,{
        name:str(name),short_name:str(short),number:str(String(i+1).padStart(2,'0')),
        active:boolean(true),admin_store_section:str(key==='inji'?'Inji Store':'Thaqwa Store'),
      })),
      ...oldBranches.map(d=>create('archived_branches',id(d),d.fields || {})),
      ...general.map(d=>patch(d,{admin_store_section:str('Thaqwa Store')})),
      ...affected.map(d=>patch(d,{branch_id:str(''),active:boolean(false)})),
      ...related.map(deleteDoc),...lines.map(deleteDoc),...orders.map(deleteDoc),...oldBranches.map(deleteDoc),
    ];
    const backup = {created_at:new Date().toISOString(),project,oldBranches,affected,orders,lines,related,general};
    const dir = path.join(process.cwd(),'.firebase');
    mkdirSync(dir,{recursive:true});
    const file = path.join(dir,`branch-reset-backup-${Date.now()}.json`);
    writeFileSync(file,JSON.stringify(backup,null,2),{flag:'wx'});
    console.log(`Backup: ${file}`);
    console.log(`Plan: ${branches.length} new branches; remove ${oldBranches.length} old branches, ${orders.length} test orders, ${lines.length} order lines and ${related.length} order events/issues; unassign ${affected.length} SV accounts; label ${general.length} general items.`);
    if (!process.argv.includes('--apply')) return console.log('Dry run only.');
    await commit(writes);
    console.log(`Migration committed (${writes.length} writes). Daily transactions and unrelated accounts were not changed.`);
  } else if (process.argv.includes('--import-inji')) {
    const rows = JSON.parse(readFileSync(0,'utf8'));
    if (!Array.isArray(rows) || rows.length !== 48) throw Error('Expected the 48-row Inji workbook.');
    const units = {gm:'g',btl:'bottle',qty:'unit',bungkus:'pack'};
    const seen = new Set(), items = await list('items'), existing = items.filter(d=>d.fields?.supplier?.stringValue==='Admin Store' && d.fields?.admin_store_section?.stringValue==='Inji Store');
    const writes = [];
    for (const row of rows) {
      const name=String(row.name || '').trim(), original=String(row.scale || '').trim().toLowerCase(), unit=units[original] || original, key=name.toLowerCase().replace(/\s+/g,' ');
      if (!name || !unit || seen.has(key)) throw Error(`Invalid or duplicate workbook item: ${name}`);
      seen.add(key);
      const matches=existing.filter(d=>(d.fields?.name?.stringValue || '').trim().toLowerCase().replace(/\s+/g,' ')===key);
      if (matches.length>1 || (matches.length && matches[0].fields?.unit_type?.stringValue!==unit)) throw Error(`Conflicting existing Inji item: ${name}`);
      if (!matches.length) writes.push(create('items',randomUUID(),{name:str(name),unit_type:str(unit),source_unit:str(String(row.scale)),category:str('Uncategorized'),supplier:str('Admin Store'),admin_store_section:str('Inji Store'),active:boolean(true),catalog_custom:boolean(true)}));
    }
    console.log(`Inji workbook: ${rows.length} items, ${writes.length} new, ${rows.length-writes.length} already present.`);
    if (!process.argv.includes('--apply')) return console.log('Dry run only.');
    if (writes.length) await commit(writes);
    console.log('Inji items imported.');
  } else throw Error('Use --prepare or --import-inji (add --apply to write).');
}
main().catch(error=>{console.error(error.message);process.exitCode=1;});
