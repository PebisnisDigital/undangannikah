'use server';
import {requireAdmin,api} from '../lib';
import {uuid} from '../../builder/lib';
import {redirect} from 'next/navigation';
export async function review(f){const {token}=await requireAdmin();const id=String(f.get('reseller')||''),action=String(f.get('action')||'');if(!uuid(id)||!['approve','reject','unpublish'].includes(action))redirect('/admin/brands?status=invalid');let ok=false;try{const r=await api('/rest/v1/rpc/review_brand',{token,method:'POST',body:{p_reseller:id,p_action:action}});ok=r.ok&&await r.json()===true;}catch{}redirect('/admin/brands?status='+(ok?'saved':'failed'));}