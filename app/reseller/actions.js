'use server';
import {requireCustomer,uuid} from '../builder/lib';
import {api} from '../admin/lib';
import {redirect} from 'next/navigation';
async function rpc(name,body){const {token}=await requireCustomer();try{const r=await api('/rest/v1/rpc/'+name,{token,method:'POST',body});return r.ok?await r.json():false;}catch{return false;}}
export async function applyReseller(f){const name=String(f.get('name')||'').trim();if(name.length<2||name.length>100)redirect('/reseller?status=invalid');const ok=await rpc('reseller_apply',{p_name:name});redirect('/reseller?status='+(ok===true?'applied':'failed'));}
export async function saveClient(f){const id=String(f.get('invitation')||''),name=String(f.get('name')||'').trim(),price=Number(f.get('price'));if(!uuid(id)||!name||name.length>100||!Number.isInteger(price)||price<0||price>1e9)redirect('/reseller?status=invalid#clients');const ok=await rpc('reseller_client_save',{p_invitation:id,p_name:name,p_price:price});redirect('/reseller?status='+(ok===true?'saved':'failed')+'#clients');}
export async function redeem(f){const id=String(f.get('invitation')||'');if(!uuid(id))redirect('/reseller?status=invalid');const r=await rpc('reseller_redeem',{p_invitation:id});redirect('/reseller?status='+(['redeemed','already_redeemed','disabled','insufficient','conflict'].includes(r)?r:'failed')+'#clients');}