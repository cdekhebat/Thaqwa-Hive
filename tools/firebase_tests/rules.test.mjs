import {readFileSync} from 'node:fs';
import {before,after,beforeEach,test} from 'node:test';
import {initializeTestEnvironment,assertSucceeds,assertFails} from '@firebase/rules-unit-testing';
import {doc,getDoc,setDoc,updateDoc,writeBatch,serverTimestamp} from 'firebase/firestore';
let env;
before(async()=>{env=await initializeTestEnvironment({projectId:'demo-thaqwahive',firestore:{host:'127.0.0.1',port:8087,rules:readFileSync('../../firestore.rules','utf8')}});});
after(async()=>{await env?.cleanup();});
beforeEach(async()=>{
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async context=>{
    const db=context.firestore();
    for(const [id,role,branch] of [['sv','SV','b1'],['other','SV','b2'],['pm','PM',''],['driver','Driver',''],['owner','Owner','']])await setDoc(doc(db,'users',id),{role,branch_id:branch,active:true});
    await setDoc(doc(db,'branch_orders','o1'),{status:'pending',branch_id:'b1',supervisor_id:'sv',revision:0});
    await setDoc(doc(db,'order_items','i1'),{branch_order_id:'o1',branch_id:'b1',requested_qty:3,approved_qty:0,collected_qty:0,delivered_qty:0,unit_type:'kg',rejection_reason:''});
  });
});
const client=id=>env.authenticatedContext(id).firestore();
function edit(db,uid,{status='pending',field='requested_qty',value=4,revision=1}={}){
  const batch=writeBatch(db);
  batch.update(doc(db,'branch_orders','o1'),{status,revision,updated_by:uid,updated_at:serverTimestamp()});
  batch.update(doc(db,'order_items','i1'),{[field]:value,...(field==='approved_qty'?{rejection_reason:''}:{}),updated_by:uid,updated_at:serverTimestamp()});
  return batch.commit();
}
test('SV can read a missing document for idempotent creation',async()=>{await assertSucceeds(getDoc(doc(client('sv'),'branch_orders','new')));await assertSucceeds(getDoc(doc(client('sv'),'daily_transactions','new')));});
test('legacy item with no optional identity fields can be edited',async()=>{await assertSucceeds(edit(client('sv'),'sv'));});
test('other branch cannot read or edit',async()=>{await assertFails(getDoc(doc(client('other'),'order_items','i1')));await assertFails(edit(client('other'),'other'));});
test('SV cannot approve or change role',async()=>{await assertFails(edit(client('sv'),'sv',{status:'verified',field:'approved_qty'}));await assertFails(updateDoc(doc(client('sv'),'users','sv'),{role:'Owner'}));});
test('PM verifies then SV edit is denied',async()=>{await assertSucceeds(edit(client('pm'),'pm',{status:'verified',field:'approved_qty'}));await assertFails(edit(client('sv'),'sv',{revision:2}));});
test('PM can edit quantity and unit after completion without reopening SV access',async()=>{
  await env.withSecurityRulesDisabled(async c=>{await updateDoc(doc(c.firestore(),'branch_orders','o1'),{status:'completed',revision:4,pm_edit_count:0});});
  const db=client('pm'),batch=writeBatch(db);
  batch.update(doc(db,'branch_orders','o1'),{status:'completed',revision:5,note:'Final correction',pm_edited:true,pm_edited_by:'pm',pm_edited_at:serverTimestamp(),pm_edit_count:1,updated_by:'pm',updated_at:serverTimestamp()});
  batch.update(doc(db,'order_items','i1'),{approved_qty:8,unit_type:'carton',rejection_reason:'',updated_by:'pm',updated_at:serverTimestamp()});
  await assertSucceeds(batch.commit());
  await assertFails(edit(client('sv'),'sv',{revision:6,value:7}));
});
test('PM can reject with a reason but not without one',async()=>{
  await assertFails(updateDoc(doc(client('pm'),'branch_orders','o1'),{status:'rejected',revision:1,updated_by:'pm',updated_at:serverTimestamp()}));
  await assertSucceeds(updateDoc(doc(client('pm'),'branch_orders','o1'),{status:'rejected',revision:1,note:'Duplicate request',rejection_reason:'Duplicate request',updated_by:'pm',updated_at:serverTimestamp()}));
});
test('only PM can assign a verified order to an active driver',async()=>{
  await assertSucceeds(edit(client('pm'),'pm',{status:'verified',field:'approved_qty'}));
  await assertFails(getDoc(doc(client('sv'),'users','driver')));
  await assertFails(updateDoc(doc(client('sv'),'branch_orders','o1'),{status:'assigned',driver_id:'driver',revision:2,updated_by:'sv',updated_at:serverTimestamp()}));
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
  purchase.update(doc(purchaseDb,'branch_orders','o1'),{status:'collected',revision:1,payment:0,note:'Purchase checklist confirmed',updated_by:'driver',updated_at:serverTimestamp()});
  purchase.update(doc(purchaseDb,'order_items','i1'),{collected_qty:5,collected_unit:'bag',purchase_confirmed:true,updated_by:'driver',updated_at:serverTimestamp()});
  await assertSucceeds(purchase.commit());
  const deliveryDb=client('driver'),delivery=writeBatch(deliveryDb);
  delivery.update(doc(deliveryDb,'branch_orders','o1'),{status:'completed',revision:2,note:'Branch delivery checklist confirmed',updated_by:'driver',updated_at:serverTimestamp()});
  delivery.update(doc(deliveryDb,'order_items','i1'),{delivered_qty:6,delivered_unit:'box',delivery_confirmed:true,updated_by:'driver',updated_at:serverTimestamp()});
  await assertSucceeds(delivery.commit());
});
test('daily report is one document containing all shifts',async()=>{
  await assertSucceeds(setDoc(doc(client('sv'),'daily_transactions','b1_2026-09-21'),{branch_id:'b1',supervisor_id:'sv',date:'2026-09-21',total_sales:100,shifts:{Morning:{total_sales:40},Afternoon:{total_sales:35},Night:{total_sales:25}},filled_at:serverTimestamp()}));
  await assertFails(setDoc(doc(client('sv'),'daily_transactions','b1_2026-09-21_Morning'),{branch_id:'b1',supervisor_id:'sv',date:'2026-09-21',total_sales:40,shifts:{Morning:{},Afternoon:{},Night:{}},filled_at:serverTimestamp()}));
});
