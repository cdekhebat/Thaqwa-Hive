import {readFileSync} from 'node:fs';
import {before,after,beforeEach,test} from 'node:test';
import {initializeTestEnvironment,assertSucceeds,assertFails} from '@firebase/rules-unit-testing';
import {doc,getDoc,getDocs,collection,query,where,setDoc,updateDoc,writeBatch,serverTimestamp} from 'firebase/firestore';
let env;
before(async()=>{env=await initializeTestEnvironment({projectId:'demo-thaqwahive',firestore:{host:'127.0.0.1',port:8087,rules:readFileSync('../../firestore.rules','utf8')}});});
after(async()=>{await env?.cleanup();});
beforeEach(async()=>{
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async context=>{
    const db=context.firestore();
    for(const [id,role,branch] of [['sv','SV','b1'],['other','SV','b2'],['pm','PM',''],['driver','Driver',''],['owner','Owner','']])await setDoc(doc(db,'users',id),{role,branch_id:branch,active:true});
    await setDoc(doc(db,'branches','b1'),{active:true,admin_store_section:'Thaqwa Store'});
    await setDoc(doc(db,'branches','b2'),{active:true,admin_store_section:'Inji Store'});
    await setDoc(doc(db,'items','pasar'),{supplier:'Pasar',active:true});
    await setDoc(doc(db,'items','general'),{supplier:'Admin Store',admin_store_section:'Thaqwa Store',active:true});
    await setDoc(doc(db,'items','inji'),{supplier:'Admin Store',admin_store_section:'Inji Store',active:true});
    await setDoc(doc(db,'branch_orders','o1'),{status:'pending',branch_id:'b1',supervisor_id:'sv',revision:0});
    await setDoc(doc(db,'order_items','i1'),{branch_order_id:'o1',branch_id:'b1',requested_qty:3,approved_qty:0,collected_qty:0,delivered_qty:0,unit_type:'kg',rejection_reason:''});
  });
});
const client=id=>env.authenticatedContext(id).firestore();
test('SV can add permitted items only while their order is pending',async()=>{
  await env.withSecurityRulesDisabled(c=>updateDoc(doc(c.firestore(),'branch_orders','o1'),{destination:'Pasar'}));
  const add=(uid,supplier,itemId,id)=>{const db=client(uid),batch=writeBatch(db);
    batch.update(doc(db,'branch_orders','o1'),{revision:1,updated_by:uid,updated_at:serverTimestamp(),quantity_adjusted:true});
    batch.set(doc(db,'order_items',id),{branch_order_id:'o1',branch_id:'b1',item_id:itemId,supplier,requested_qty:1,approved_qty:0,collected_qty:0,delivered_qty:0});
    batch.set(doc(db,'branch_orders','o1','events',id),{actor:uid,name:'SV',role:'SV',action:'add item',change_reason:'Needed',revision:1,at:serverTimestamp()});
    return batch.commit();};
  await assertFails(add('other','Pasar','pasar','other-item'));
  await assertFails(add('sv','Admin Store','general','wrong-supplier'));
  await assertSucceeds(add('sv','Pasar','pasar','new-item'));
  await env.withSecurityRulesDisabled(c=>updateDoc(doc(c.firestore(),'branch_orders','o1'),{status:'verified',revision:0}));
  await assertFails(add('sv','Pasar','pasar','late-item'));
});
test('SV confirms collected receipt and can later correct it with a reason',async()=>{
  await env.withSecurityRulesDisabled(async c=>{const db=c.firestore();await updateDoc(doc(db,'branch_orders','o1'),{status:'collected',driver_id:'driver'});await updateDoc(doc(db,'order_items','i1'),{collected_qty:10,collected_unit:'kg'});});
  const db=client('sv'),confirm=writeBatch(db);
  confirm.update(doc(db,'branch_orders','o1'),{revision:1,updated_by:'sv',updated_at:serverTimestamp(),sv_receipt_confirmed:true,sv_receipt_confirmed_by:'sv',sv_receipt_confirmed_at:serverTimestamp()});
  confirm.set(doc(db,'branch_orders','o1','events','confirmation'),{actor:'sv',name:'SV',role:'SV',action:'confirm receipt',change_reason:'Quantities confirmed as received',revision:1,at:serverTimestamp()});
  await assertSucceeds(confirm.commit());
  const adjust=writeBatch(db);
  adjust.update(doc(db,'branch_orders','o1'),{revision:2,updated_by:'sv',updated_at:serverTimestamp(),quantity_adjusted:true,sv_adjustment_count:1,sv_adjustment_reason:'Two missing',sv_receipt_confirmed:true,sv_receipt_confirmed_by:'sv',sv_receipt_confirmed_at:serverTimestamp()});
  adjust.update(doc(db,'order_items','i1'),{sv_received_qty:8,sv_received_unit:'kg',final_source:'sv',updated_by:'sv',updated_at:serverTimestamp()});
  adjust.set(doc(db,'branch_orders','o1','events','adjusted'),{actor:'sv',name:'SV',role:'SV',action:'received correction',change_reason:'Two missing',revision:2,at:serverTimestamp()});
  adjust.set(doc(db,'manager_alerts','alert'),{order_id:'o1',branch_id:'b1',actor:'sv',revision:2,reason:'Two missing',created_at:serverTimestamp(),read_by:{}});
  await assertSucceeds(adjust.commit());
  const item=(await assertSucceeds(getDoc(doc(db,'order_items','i1')))).data();
  if(item.collected_qty!==10 || item.sv_received_qty!==8)throw Error('Collected and confirmed quantities must be preserved');
});
test('SV corrects collected delivery with reason, audit and PM alert',async()=>{
  await env.withSecurityRulesDisabled(async c=>{const db=c.firestore();await updateDoc(doc(db,'branch_orders','o1'),{status:'collected'});await updateDoc(doc(db,'order_items','i1'),{collected_qty:10,collected_unit:'kg',delivered_qty:10,delivered_unit:'kg'});});
  const make=(uid,reason,unit='kg')=>{const db=client(uid),batch=writeBatch(db);
    batch.update(doc(db,'branch_orders','o1'),{revision:1,updated_by:uid,updated_at:serverTimestamp(),quantity_adjusted:true,sv_adjustment_count:1,sv_adjustment_reason:reason,sv_receipt_confirmed:true,sv_receipt_confirmed_by:uid,sv_receipt_confirmed_at:serverTimestamp()});
    batch.update(doc(db,'order_items','i1'),{sv_received_qty:8,sv_received_unit:unit,final_source:'sv',updated_by:uid,updated_at:serverTimestamp()});
    batch.set(doc(db,'branch_orders','o1','events','e1'),{actor:uid,name:'SV',role:'SV',action:'received correction',change_reason:reason,revision:1,at:serverTimestamp()});
    batch.set(doc(db,'manager_alerts','a1'),{order_id:'o1',branch_id:'b1',actor:uid,revision:1,reason,created_at:serverTimestamp(),read_by:{}});
    return batch.commit();};
  await assertFails(make('other','Wrong branch'));
  await assertFails(make('sv',''));
  await assertFails(make('sv','Short delivery','box'));
  await assertSucceeds(make('sv','Short delivery'));
  const item=(await assertSucceeds(getDoc(doc(client('sv'),'order_items','i1')))).data();
  if(item.delivered_qty!==10 || item.sv_received_qty!==8)throw Error('Original delivery or correction was lost');
  await assertFails(getDoc(doc(client('other'),'manager_alerts','a1')));
  await assertSucceeds(getDoc(doc(client('pm'),'manager_alerts','a1')));
  await assertSucceeds(updateDoc(doc(client('pm'),'manager_alerts','a1'),{'read_by.pm':serverTimestamp()}));
  await assertFails(updateDoc(doc(client('pm'),'manager_alerts','a1'),{'read_by.other':serverTimestamp()}));
  await env.withSecurityRulesDisabled(c=>updateDoc(doc(c.firestore(),'branch_orders','o1'),{status:'completed'}));
  const pmDb=client('pm'), pmUpdate=writeBatch(pmDb);
  pmUpdate.update(doc(pmDb,'branch_orders','o1'),{revision:2,status:'completed',updated_by:'pm',updated_at:serverTimestamp(),note:'',pm_edited:true,pm_edited_by:'pm',pm_edited_at:serverTimestamp(),pm_edit_count:1,pm_change_reason:'Restore original',pm_adjusted_at:serverTimestamp(),pm_adjusted_by:'pm'});
  pmUpdate.update(doc(pmDb,'order_items','i1'),{approved_qty:10,unit_type:'kg',rejection_reason:'',post_delivery_edited:true,final_source:'pm',updated_by:'pm',updated_at:serverTimestamp()});
  pmUpdate.set(doc(pmDb,'branch_orders','o1','events','pm-correction'),{actor:'pm',name:'PM',role:'PM',action:'manager_edit',change_reason:'Restore original',revision:2,at:serverTimestamp()});
  await assertSucceeds(pmUpdate.commit());
});
test('SV can correct 25 collected items in one audited update',async()=>{
  await env.withSecurityRulesDisabled(async c=>{const db=c.firestore();await updateDoc(doc(db,'branch_orders','o1'),{status:'collected'});for(let i=0;i<25;i++)await setDoc(doc(db,'order_items',`correction${i}`),{branch_order_id:'o1',branch_id:'b1',collected_qty:10,collected_unit:'kg',unit_type:'kg'});});
  const db=client('sv'),batch=writeBatch(db);
  batch.update(doc(db,'branch_orders','o1'),{revision:1,updated_by:'sv',updated_at:serverTimestamp(),quantity_adjusted:true,sv_adjustment_count:1,sv_adjustment_reason:'Stock recount',sv_receipt_confirmed:true,sv_receipt_confirmed_by:'sv',sv_receipt_confirmed_at:serverTimestamp()});
  for(let i=0;i<25;i++)batch.update(doc(db,'order_items',`correction${i}`),{sv_received_qty:8,sv_received_unit:'kg',final_source:'sv',updated_by:'sv',updated_at:serverTimestamp()});
  batch.set(doc(db,'branch_orders','o1','events','bulk'),{actor:'sv',name:'SV',role:'SV',action:'received correction',change_reason:'Stock recount',revision:1,at:serverTimestamp()});
  batch.set(doc(db,'manager_alerts','bulk'),{order_id:'o1',branch_id:'b1',actor:'sv',revision:1,reason:'Stock recount',created_at:serverTimestamp(),read_by:{}});
  await assertSucceeds(batch.commit());
});
test('SV cannot confirm or correct a completed order',async()=>{
  await env.withSecurityRulesDisabled(async c=>{const db=c.firestore();await updateDoc(doc(db,'branch_orders','o1'),{status:'completed'});await updateDoc(doc(db,'order_items','i1'),{delivered_qty:10,delivered_unit:'kg'});});
  const db=client('sv'),batch=writeBatch(db);
  batch.update(doc(db,'branch_orders','o1'),{revision:1,updated_by:'sv',updated_at:serverTimestamp(),quantity_adjusted:true,sv_adjustment_count:1,sv_adjustment_reason:'Too late',sv_receipt_confirmed:true,sv_receipt_confirmed_by:'sv',sv_receipt_confirmed_at:serverTimestamp()});
  batch.update(doc(db,'order_items','i1'),{sv_received_qty:8,sv_received_unit:'kg',final_source:'sv',updated_by:'sv',updated_at:serverTimestamp()});
  await assertFails(batch.commit());
});
test('registration requires a name and phone and remains inactive',async()=>{
  const db=env.authenticatedContext('new',{email:'new@example.test'}).firestore();
  const profile={email:'new@example.test',name:'New Staff',phone:'0123456789',role:'SV',active:false,branch_id:''};
  await assertFails(setDoc(doc(db,'users','new'),{...profile,phone:''}));
  await assertFails(setDoc(doc(db,'users','new'),{...profile,active:true}));
  await assertSucceeds(setDoc(doc(db,'users','new'),profile));
});
test('only an owner can remove non-owner access',async()=>{
  await assertFails(updateDoc(doc(client('sv'),'users','sv'),{active:false,deleted:true}));
  await assertFails(updateDoc(doc(client('owner'),'users','owner'),{active:false,deleted:true}));
  await assertFails(updateDoc(doc(client('owner'),'users','sv'),{deleted:true,active:true}));
  await assertSucceeds(updateDoc(doc(client('owner'),'users','sv'),{deleted:true,active:false}));
  await assertFails(getDoc(doc(client('sv'),'items','pasar')));
  await assertFails(setDoc(doc(client('sv'),'users','sv'),{email:'sv@example.test',name:'SV',phone:'0123456789',role:'SV',active:false,branch_id:''}));
});
test('only managers can assign valid suppliers to active Pasar items',async()=>{
  const item={name:'Sawi',supplier:'Pasar',active:true,pasar_supplier:'Outside Supplier'};
  await assertFails(setDoc(doc(client('sv'),'items','sawi'),item));
  await assertFails(setDoc(doc(client('pm'),'items','sawi'),{...item,pasar_supplier:''}));
  await assertSucceeds(setDoc(doc(client('pm'),'items','sawi'),item));
  await assertSucceeds(updateDoc(doc(client('pm'),'items','sawi'),{pasar_supplier:'CTG'}));
  await env.withSecurityRulesDisabled(async c=>{await setDoc(doc(c.firestore(),'items','old'),{name:'Old',supplier:'Pasar',active:true});});
  await assertSucceeds(updateDoc(doc(client('pm'),'items','old'),{active:false}));
});
function edit(db,uid,{status='pending',field='requested_qty',value=4,revision=1}={}){
  const batch=writeBatch(db);
  batch.update(doc(db,'branch_orders','o1'),{status,revision,updated_by:uid,updated_at:serverTimestamp(),...(field==='approved_qty'?{pm_change_reason:'Review adjustment',pm_adjusted_at:serverTimestamp(),pm_adjusted_by:uid}:{})});
  batch.update(doc(db,'order_items','i1'),{[field]:value,...(field==='approved_qty'?{rejection_reason:''}:{}),updated_by:uid,updated_at:serverTimestamp()});
  return batch.commit();
}
test('SV can read a missing document for idempotent creation',async()=>{await assertSucceeds(getDoc(doc(client('sv'),'branch_orders','new')));await assertSucceeds(getDoc(doc(client('sv'),'daily_transactions','new')));});
test('legacy item with no optional identity fields can be edited',async()=>{await assertSucceeds(edit(client('sv'),'sv'));});
test('new destination orders accept only matching supplier items',async()=>{
  const db=client('sv');
  await assertSucceeds(setDoc(doc(db,'order_submissions','separate'),{branch_id:'b1',supervisor_id:'sv',status:'preparing',root_destination:'Pasar',fingerprint:'test'}));
  const item={submission_id:'separate',branch_order_id:'separate',branch_id:'b1',item_id:'pasar',supplier:'Pasar',requested_qty:1,approved_qty:0,collected_qty:0,delivered_qty:0};
  await assertFails(setDoc(doc(db,'order_items','separate__pasar'),{...item,supplier:'Balaji'}));
  await assertSucceeds(setDoc(doc(db,'order_items','separate__pasar'),item));
  const batch=writeBatch(db);
  batch.set(doc(db,'branch_orders','separate'),{branch_id:'b1',supervisor_id:'sv',status:'pending',revision:0,destination:'Pasar',submission_id:'separate'});
  batch.set(doc(db,'branch_orders','separate','events','submitted'),{actor:'sv',name:'SV',role:'SV',action:'submit order',revision:0,at:serverTimestamp()});
  batch.update(doc(db,'order_submissions','separate'),{status:'submitted'});
  await assertSucceeds(batch.commit());
});
test('branch catalogue access and spoofed orders are denied',async()=>{
  await assertSucceeds(getDoc(doc(client('sv'),'items','general')));
  await assertFails(getDoc(doc(client('sv'),'items','inji')));
  await assertSucceeds(getDoc(doc(client('other'),'items','inji')));
  await assertFails(getDoc(doc(client('other'),'items','general')));
  await assertSucceeds(getDocs(query(collection(client('sv'),'items'),where('supplier','==','Admin Store'),where('admin_store_section','==','Thaqwa Store'))));
  await assertSucceeds(getDocs(query(collection(client('sv'),'items'),where('supplier','in',['Pasar','PASAR','Balaji']))));
  await assertFails(getDocs(query(collection(client('sv'),'items'),where('supplier','==','Admin Store'),where('admin_store_section','==','Inji Store'))));
  const db=client('sv');
  await assertSucceeds(setDoc(doc(db,'order_submissions','s'),{branch_id:'b1',supervisor_id:'sv',status:'preparing',root_destination:'Admin Store',fingerprint:'test'}));
  const item={submission_id:'s',branch_order_id:'s',branch_id:'b1',item_id:'inji',supplier:'Admin Store',requested_qty:1,approved_qty:0,collected_qty:0,delivered_qty:0};
  await assertFails(setDoc(doc(db,'order_items','s__inji'),item));
  await assertFails(setDoc(doc(db,'order_items','s__inji'),{...item,supplier:'Pasar'}));
});
test('25-item order can be staged in small batches then published',async()=>{
  await env.withSecurityRulesDisabled(async c=>{for(let i=0;i<25;i++)await setDoc(doc(c.firestore(),'items',`p${i}`),{supplier:'Pasar',active:true});});
  const db=client('sv');
  await assertSucceeds(setDoc(doc(db,'order_submissions','large'),{branch_id:'b1',supervisor_id:'sv',status:'preparing',root_destination:'Pasar',fingerprint:'test'}));
  for(let start=0;start<25;start+=8){const batch=writeBatch(db);for(let i=start;i<Math.min(start+8,25);i++)batch.set(doc(db,'order_items',`large__p${i}`),{submission_id:'large',branch_order_id:'large',branch_id:'b1',item_id:`p${i}`,supplier:'Pasar',requested_qty:1,approved_qty:0,collected_qty:0,delivered_qty:0});await assertSucceeds(batch.commit());}
  const publish=writeBatch(db);
  publish.set(doc(db,'branch_orders','large'),{branch_id:'b1',supervisor_id:'sv',status:'pending',revision:0,destination:'Pasar',submission_id:'large'});
  publish.update(doc(db,'order_submissions','large'),{status:'submitted'});
  await assertSucceeds(publish.commit());
});
test('other branch cannot read or edit',async()=>{await assertFails(getDoc(doc(client('other'),'order_items','i1')));await assertFails(edit(client('other'),'other'));});
test('SV cannot approve or change role',async()=>{await assertFails(edit(client('sv'),'sv',{status:'verified',field:'approved_qty'}));await assertFails(updateDoc(doc(client('sv'),'users','sv'),{role:'Owner'}));});
test('PM verifies then SV edit is denied',async()=>{await assertSucceeds(edit(client('pm'),'pm',{status:'verified',field:'approved_qty'}));await assertFails(edit(client('sv'),'sv',{revision:2}));});
test('PM can edit quantity and unit after completion without reopening SV access',async()=>{
  await env.withSecurityRulesDisabled(async c=>{await updateDoc(doc(c.firestore(),'branch_orders','o1'),{status:'completed',revision:4,pm_edit_count:0});});
  const db=client('pm'),batch=writeBatch(db);
  batch.update(doc(db,'branch_orders','o1'),{status:'completed',revision:5,note:'Final correction',pm_edited:true,pm_edited_by:'pm',pm_edited_at:serverTimestamp(),pm_edit_count:1,pm_change_reason:'Final correction',pm_adjusted_at:serverTimestamp(),pm_adjusted_by:'pm',updated_by:'pm',updated_at:serverTimestamp()});
  batch.update(doc(db,'order_items','i1'),{approved_qty:8,unit_type:'carton',rejection_reason:'',updated_by:'pm',updated_at:serverTimestamp()});
  await assertSucceeds(batch.commit());
  await assertFails(edit(client('sv'),'sv',{revision:6,value:7}));
});
test('PM verification adjustments require a reason and timestamp',async()=>{
  const db=client('pm');
  const verify=(metadata,quantity=4)=>{const batch=writeBatch(db);
    batch.update(doc(db,'branch_orders','o1'),{status:'verified',revision:1,updated_by:'pm',updated_at:serverTimestamp(),...metadata});
    batch.update(doc(db,'order_items','i1'),{approved_qty:quantity,unit_type:'kg',rejection_reason:'',updated_by:'pm',updated_at:serverTimestamp()});
    return batch.commit();};
  await assertFails(verify({}));
  await assertFails(verify({pm_change_reason:'Stock changed'}));
  await assertSucceeds(verify({pm_change_reason:'Stock changed',pm_adjusted_at:serverTimestamp(),pm_adjusted_by:'pm'}));
});
test('PM can verify an unchanged quantity without an adjustment reason',async()=>{
  const db=client('pm'),batch=writeBatch(db);
  batch.update(doc(db,'branch_orders','o1'),{status:'verified',revision:1,updated_by:'pm',updated_at:serverTimestamp()});
  batch.update(doc(db,'order_items','i1'),{approved_qty:3,unit_type:'kg',rejection_reason:'',updated_by:'pm',updated_at:serverTimestamp()});
  await assertSucceeds(batch.commit());
});
test('PM can reject with a reason but not without one',async()=>{
  await assertFails(updateDoc(doc(client('pm'),'branch_orders','o1'),{status:'rejected',revision:1,updated_by:'pm',updated_at:serverTimestamp()}));
  await assertSucceeds(updateDoc(doc(client('pm'),'branch_orders','o1'),{status:'rejected',revision:1,note:'Duplicate request',rejection_reason:'Duplicate request',updated_by:'pm',updated_at:serverTimestamp()}));
});
test('only PM can assign a verified order to an active driver',async()=>{
  await assertSucceeds(edit(client('pm'),'pm',{status:'verified',field:'approved_qty'}));
  await assertFails(getDoc(doc(client('sv'),'users','driver')));
  await assertFails(updateDoc(doc(client('sv'),'branch_orders','o1'),{status:'assigned',driver_id:'driver',revision:2,updated_by:'sv',updated_at:serverTimestamp()}));
  await assertFails(updateDoc(doc(client('owner'),'branch_orders','o1'),{status:'assigned',driver_id:'driver',revision:2,updated_by:'owner',updated_at:serverTimestamp()}));
  await assertFails(updateDoc(doc(client('owner'),'branch_orders','o1'),{status:'verified',driver_id:'driver',revision:2,pm_edited:true,pm_edited_by:'owner',pm_edited_at:serverTimestamp(),pm_edit_count:1,updated_by:'owner',updated_at:serverTimestamp()}));
  await assertSucceeds(getDoc(doc(client('pm'),'users','driver')));
  await assertSucceeds(updateDoc(doc(client('pm'),'branch_orders','o1'),{status:'assigned',driver_id:'driver',revision:2,updated_by:'pm',updated_at:serverTimestamp()}));
});
test('negative quantity and missing revision update denied',async()=>{await assertFails(edit(client('sv'),'sv',{value:-1}));await assertFails(updateDoc(doc(client('sv'),'order_items','i1'),{requested_qty:8,updated_by:'sv',updated_at:serverTimestamp()}));});
test('inactive user cannot read orders',async()=>{await env.withSecurityRulesDisabled(c=>updateDoc(doc(c.firestore(),'users','sv'),{active:false}));await assertFails(getDoc(doc(client('sv'),'branch_orders','o1')));});
test('users can register only their own notification device',async()=>{
  await assertSucceeds(setDoc(doc(client('sv'),'device_tokens','token1'),{uid:'sv',token:'registration-token',platform:'web',active:true,updated_at:serverTimestamp()}));
  await assertSucceeds(getDoc(doc(client('sv'),'device_tokens','token1')));
  await assertFails(getDoc(doc(client('pm'),'device_tokens','token1')));
  await assertFails(setDoc(doc(client('sv'),'device_tokens','token2'),{uid:'pm',token:'another-token',platform:'web',active:true,updated_at:serverTimestamp()}));
});
test('notifications are private and recipients can only mark them read',async()=>{
  await env.withSecurityRulesDisabled(async c=>{await setDoc(doc(c.firestore(),'notifications','n1'),{recipient_uid:'sv',title:'Order verified',body:'Open the order',type:'order_verified',order_id:'o1',read_at:null,created_at:serverTimestamp()});});
  await assertSucceeds(getDoc(doc(client('sv'),'notifications','n1')));
  await assertFails(getDoc(doc(client('pm'),'notifications','n1')));
  await assertSucceeds(updateDoc(doc(client('sv'),'notifications','n1'),{read_at:serverTimestamp()}));
  await assertFails(updateDoc(doc(client('sv'),'notifications','n1'),{body:'Changed'}));
  await assertFails(setDoc(doc(client('sv'),'notifications','n2'),{recipient_uid:'sv',title:'Fake',body:'Fake',read_at:null,created_at:serverTimestamp()}));
});
test('only assigned driver can read and collect',async()=>{
  await env.withSecurityRulesDisabled(async c=>{await updateDoc(doc(c.firestore(),'branch_orders','o1'),{status:'assigned',driver_id:'driver'});await updateDoc(doc(c.firestore(),'order_items','i1'),{approved_qty:4});});
  await assertSucceeds(getDoc(doc(client('driver'),'order_items','i1')));
  const deniedDb=client('driver'),denied=writeBatch(deniedDb);
  denied.update(doc(deniedDb,'branch_orders','o1'),{status:'collected',revision:1,payment:10,updated_by:'driver',updated_at:serverTimestamp()});
  denied.update(doc(deniedDb,'order_items','i1'),{collected_qty:3,updated_by:'driver',updated_at:serverTimestamp()});
  await assertFails(denied.commit());
  const db=client('driver'),exact=writeBatch(db);
  exact.update(doc(db,'branch_orders','o1'),{status:'collected',revision:1,payment:10,updated_by:'driver',updated_at:serverTimestamp()});
  exact.update(doc(db,'order_items','i1'),{collected_qty:4,updated_by:'driver',updated_at:serverTimestamp()});
  await assertSucceeds(exact.commit());
});
test('assigned driver can report a problem without changing quantities',async()=>{
  await env.withSecurityRulesDisabled(async c=>{await updateDoc(doc(c.firestore(),'branch_orders','o1'),{status:'assigned',driver_id:'driver'});});
  await assertSucceeds(setDoc(doc(client('driver'),'branch_orders','o1','issues','problem1'),{order_id:'o1',branch_id:'b1',reported_by:'driver',reporter_name:'Driver',type:'Shortage',details:'One unit unavailable',item_id:'i1',item_name:'Item',supplier:'Pasar',affected_quantity:1,status:'open',created_at:serverTimestamp()}));
});
test('driver can exceed prior quantities and choose a new unit at each stage',async()=>{
  await env.withSecurityRulesDisabled(async c=>{await updateDoc(doc(c.firestore(),'branch_orders','o1'),{status:'assigned',driver_id:'driver'});await updateDoc(doc(c.firestore(),'order_items','i1'),{approved_qty:4,purchase_confirmed:false,delivery_confirmed:false});});
  const purchaseDb=client('driver'),purchase=writeBatch(purchaseDb);
  purchase.update(doc(purchaseDb,'branch_orders','o1'),{status:'collected',revision:1,payment:0,note:'Purchase checklist confirmed',driver_change_reason:'Supplier packaging changed',updated_by:'driver',updated_at:serverTimestamp()});
  purchase.update(doc(purchaseDb,'order_items','i1'),{collected_qty:5,collected_unit:'bag',purchase_confirmed:true,updated_by:'driver',updated_at:serverTimestamp()});
  purchase.set(doc(purchaseDb,'branch_orders','o1','events','purchase'),{actor:'driver',name:'Driver',role:'Driver',action:'confirm purchases',change_reason:'Supplier packaging changed',revision:1,at:serverTimestamp()});
  await assertSucceeds(purchase.commit());
  const deliveryDb=client('driver'),delivery=writeBatch(deliveryDb);
  delivery.update(doc(deliveryDb,'branch_orders','o1'),{status:'completed',revision:2,note:'Branch delivery checklist confirmed',driver_change_reason:'Extra delivery',updated_by:'driver',updated_at:serverTimestamp()});
  delivery.update(doc(deliveryDb,'order_items','i1'),{delivered_qty:6,delivered_unit:'box',delivery_confirmed:true,updated_by:'driver',updated_at:serverTimestamp()});
  delivery.set(doc(deliveryDb,'branch_orders','o1','events','delivery'),{actor:'driver',name:'Driver',role:'Driver',action:'confirm delivery',change_reason:'Extra delivery',revision:2,at:serverTimestamp()});
  await assertSucceeds(delivery.commit());
});
test('driver checks Pasar quantities without changing quantity or unit',async()=>{
  await env.withSecurityRulesDisabled(async c=>{await updateDoc(doc(c.firestore(),'branch_orders','o1'),{status:'assigned',driver_id:'driver'});await updateDoc(doc(c.firestore(),'order_items','i1'),{supplier:'Pasar',approved_qty:4});});
  const db=client('driver');
  const purchase=(qty,unit)=>{const batch=writeBatch(db);batch.update(doc(db,'branch_orders','o1'),{status:'collected',revision:1,payment:0,updated_by:'driver',updated_at:serverTimestamp()});batch.update(doc(db,'order_items','i1'),{collected_qty:qty,collected_unit:unit,purchase_confirmed:true,updated_by:'driver',updated_at:serverTimestamp()});return batch.commit();};
  await assertFails(purchase(5,'kg'));
  await assertFails(purchase(4,'g'));
  await assertSucceeds(purchase(4,'kg'));
  const delivery=(qty,unit)=>{const batch=writeBatch(db);batch.update(doc(db,'branch_orders','o1'),{status:'completed',revision:2,payment:0,updated_by:'driver',updated_at:serverTimestamp()});batch.update(doc(db,'order_items','i1'),{delivered_qty:qty,delivered_unit:unit,delivery_confirmed:true,post_delivery_edited:false,updated_by:'driver',updated_at:serverTimestamp()});return batch.commit();};
  await assertFails(delivery(5,'kg'));
  await assertFails(delivery(4,'g'));
  await assertSucceeds(delivery(4,'kg'));
});
test('driver can confirm one shop of a mixed order and finish the other later',async()=>{
  await env.withSecurityRulesDisabled(async c=>{const db=c.firestore();await updateDoc(doc(db,'branch_orders','o1'),{status:'assigned',driver_id:'driver'});await updateDoc(doc(db,'order_items','i1'),{supplier:'Pasar',approved_qty:3});await setDoc(doc(db,'order_items','i2'),{branch_order_id:'o1',branch_id:'b1',supplier:'Admin Store',unit_type:'bag',approved_qty:2,collected_qty:0,delivered_qty:0});});
  const db=client('driver'),first=writeBatch(db);
  first.update(doc(db,'branch_orders','o1'),{status:'assigned',revision:1,payment:0,note:'Purchase checklist confirmed',updated_by:'driver',updated_at:serverTimestamp()});
  first.update(doc(db,'order_items','i1'),{collected_qty:3,collected_unit:'kg',purchase_confirmed:true,updated_by:'driver',updated_at:serverTimestamp()});
  await assertSucceeds(first.commit());
  const second=writeBatch(db);
  second.update(doc(db,'branch_orders','o1'),{status:'collected',revision:2,payment:0,note:'Purchase checklist confirmed',updated_by:'driver',updated_at:serverTimestamp()});
  second.update(doc(db,'order_items','i2'),{collected_qty:2,collected_unit:'bag',purchase_confirmed:true,updated_by:'driver',updated_at:serverTimestamp()});
  await assertSucceeds(second.commit());
});
test('daily report is one document containing all shifts',async()=>{
  const db=client('sv'), draft=doc(db,'daily_transaction_drafts','b1_2026-09-21'), report=doc(db,'daily_transactions','b1_2026-09-21');
  const morning={total_sales:40}, afternoon={total_sales:35}, night={total_sales:25};
  const base={branch_id:'b1',date:'2026-09-21',status:'open',updated_by:'sv',updated_at:serverTimestamp()};
  await assertFails(setDoc(report,{branch_id:'b1',supervisor_id:'sv',date:'2026-09-21',total_sales:100,shifts:{Morning:morning,Afternoon:afternoon,Night:night},filled_at:serverTimestamp()}));
  await assertSucceeds(setDoc(draft,{...base,stage:1,shifts:{Morning:morning}}));
  await assertFails(setDoc(draft,{...base,stage:2,shifts:{Morning:{total_sales:99},Afternoon:afternoon}}));
  await assertSucceeds(setDoc(draft,{...base,stage:2,shifts:{Morning:morning,Afternoon:afternoon}}));
  await assertSucceeds(setDoc(draft,{...base,stage:3,shifts:{Morning:morning,Afternoon:afternoon,Night:night}}));
  const batch=writeBatch(db);
  batch.set(report,{branch_id:'b1',supervisor_id:'sv',date:'2026-09-21',total_sales:100,shifts:{Morning:morning,Afternoon:afternoon,Night:night},filled_at:serverTimestamp()});
  batch.update(draft,{status:'submitted',updated_by:'sv',updated_at:serverTimestamp()});
  await assertSucceeds(batch.commit());
  await assertFails(setDoc(doc(client('sv'),'daily_transactions','b1_2026-09-21_Morning'),{branch_id:'b1',supervisor_id:'sv',date:'2026-09-21',total_sales:40,shifts:{Morning:{},Afternoon:{},Night:{}},filled_at:serverTimestamp()}));
});
