'use server';
import {redirect} from 'next/navigation';
import {requireCustomer} from '../builder/lib';
import {api} from '../admin/lib';
export async function enroll(){const {token}=await requireCustomer();let ok=false;try{const r=await api('/rest/v1/rpc/enroll_affiliate',{token,method:'POST',body:{}});ok=r.ok;}catch{}redirect('/affiliate?status='+(ok?'saved':'failed'));}