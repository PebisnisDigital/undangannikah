import 'server-only';
import {cookies} from 'next/headers';
import {redirect} from 'next/navigation';
import {api} from '../admin/lib';
import {safeNext} from './navigation';
export const COOKIE='undangan_customer_session';
export async function customer(){const token=(await cookies()).get(COOKIE)?.value;if(!token)return null;try{const r=await api('/auth/v1/user',{token});if(r.ok){const user=await r.json();if(user.email_confirmed_at)return {token,user};}}catch{}return null;}
export async function requireCustomer(next='/dashboard'){const session=await customer();if(!session)redirect('/builder/login?next='+encodeURIComponent(safeNext(next)));return session;}
export async function storage(path,token,options={}){return fetch(new URL('/storage/v1/object/'+path,process.env.NEXT_PUBLIC_SUPABASE_URL),{...options,headers:{apikey:process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,Authorization:'Bearer '+token,...options.headers},cache:'no-store',signal:AbortSignal.timeout(10000)});}
export const uuid=s=>/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(s);
export const photoPath=(p,user)=>typeof p==='string'&&p.startsWith(user+'/')&&/^[0-9a-f-]{36}\.(jpg|png|webp)$/.test(p.slice(user.length+1));
