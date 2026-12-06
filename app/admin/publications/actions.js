'use server';
import {requireAdmin,api} from '../lib';
import {uuid} from '../../builder/lib';
import {redirect} from 'next/navigation';
export async function testAccess(f){const {token}=await requireAdmin();const id=String(f.get('id')||'');if(!uuid(id))redirect('/admin/publications?status=invalid');let ok=false;try{const r=await api('/rest/v1/rpc/grant_invitation_test',{token,method:'POST',body:{p_id:id,p_enable:f.get('action')==='grant'}});ok=r.ok&&await r.json()===true;}catch{}redirect('/admin/publications?status='+(ok?'saved':'failed'));}