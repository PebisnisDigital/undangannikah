'use server';
import {requireCustomer} from '../../builder/lib';
import {api} from '../../admin/lib';
import {redirect} from 'next/navigation';
async function rpc(name,body){const {token}=await requireCustomer('/affiliate/withdrawals');try{const r=await api('/rest/v1/rpc/'+name,{token,method:'POST',body});if(r.ok)return await r.json();}catch{}return false;}
export async function saveBank(f){const bank=String(f.get('bank')||'').trim(),number=String(f.get('number')||'').trim(),holder=String(f.get('holder')||'').trim();const ok=bank.length>=2&&bank.length<=60&&/^\d{5,30}$/.test(number)&&holder.length>=2&&holder.length<=100&&await rpc('withdrawal_bank',{p_bank:bank,p_number:number,p_holder:holder})===true;redirect('/affiliate/withdrawals?status='+(ok?'bank_saved':'failed'));}
export async function requestWithdrawal(f){if(f.get('confirm')!=='on')redirect('/affiliate/withdrawals?status=failed');const r=await rpc('withdrawal_request',{});redirect('/affiliate/withdrawals?status='+(['saved','disabled','blocked','bank','minimum','denied'].includes(r)?r:'failed'));}